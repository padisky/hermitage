extends Node3D
## Ties it together: the machine, you, the others, hands, throwing, the camera and the keys.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Mo := preload("res://scripts/models.gd")
const F := preload("res://scripts/fighter.gd")
const Mind := preload("res://scripts/mind.gd")
const Troll := preload("res://scripts/troll.gd")
const Wi := preload("res://scripts/wield.gd")
const Heft := preload("res://scripts/heft.gd")
const Mend := preload("res://scripts/mend.gd")
const Land := preload("res://scripts/land.gd")
const Vale := preload("res://scripts/vale.gd")
const Camp := preload("res://scripts/camp.gd")
const Look := preload("res://scripts/look.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Fx := preload("res://scripts/fx.gd")
const Hud := preload("res://scripts/hud.gd")
const Ui := preload("res://scripts/ui.gd")
const Editor := preload("res://scripts/editor.gd")
const Fire := preload("res://scripts/fire.gd")
const Burns := preload("res://scripts/burns.gd")
const Scraps := preload("res://scripts/scraps.gd")

var sim := S.new()
var mach := M.new()
var world := Node3D.new()
var land: Land
var map := "clearing" ## or "valley"
var lands := {} ## each place is made once, and kept
var plans := {} ## what you built in each of them
var begin := "machine" ## where you start: beside your machine, or at the mouth of the valley
var people: Array = [] ## those who live in the valley and have not been met yet
var noises: Array[Dictionary] = [] ## what makes a noise now: who, side, at, r, much, prey
var heard: Array[Dictionary] = [] ## and what everybody hears this moment, so that nobody misses it
var fires: Array[Vector3] = []
var chests: Array[Dictionary] = []
var fallen := false ## the king is dead
var look: Look
var sfx: Sfx
var fx: Fx
var fire: Fire
var dig_on := false ## you throw earth on a fire
var hud: Hud
var ed: Editor
var cam := Camera3D.new()
var mode := "build"
var me: F = null
var foes: Array[F] = []
var before := ""
var shake := 0.0
var spent := false

var yaw := 0.0
var pitch := -.15
var first := false
var drag := Vector2.ZERO
var hold := {} ## what you carry: b, how, t, need, long, gp
var throw_soon := false ## you let go before it was fully lifted: it flies as soon as it is up
var charge := 0.0
var throwing := false
var throw_off := false ## it is the shield that you are about to throw
var tuck := 0.0 ## for how long your hand has been at the belt, to put the weapon away or to draw it
var cranking := {}
var crank_msg := ""
var crank_back := false ## Shift: the other way round
var crank_fast := 1.0 ## for testing: how many times faster you crank
var felt := {} ## the last blow that landed, for the tests
var guard_on := false
var guard_p := Vector2.ZERO ## where you hold your shield: right and up, from -1 to 1
var kick_t := 0.0
var bands := 3
var splints := 1
var duck_ := false
var run_ := false
var move := Vector2.ZERO
var push_on := false
var pushes := false ## your hands are on something: you walk no faster than you can push
var keys_on := true ## off in tests
var gear := "leather"
const STEPS := .06 ## how loud a footstep is, 0 is silent
const MY_STEPS := .14 ## and your own
var foe_skill := 1.0
var foe_will := 1.0
## your body, 1 is an ordinary human
var my_str := 1.15
var my_end := 1.0
var my_will := 1.0
var strands: Array[Dictionary] = []
var _strand_id := 0
var between := false ## drawing a moment between two steps of the game
var _was := {}
var _ropes := {}
var _creak := 0.0
var xray := false ## loads in colour, and you see through skin
var slow_on := false ## the box "Slow motion after a heavy hit"
var slow := 0.0
var _tint := {} ## part id: [[mesh, its own material], ...]


func _ready() -> void:
	Mo.troll_skin() # unpacked now, or the game stumbles when the first of them comes
	Mo.man("chest")
	randomize()
	add_child(world)
	land = Land.new()
	lands.clearing = land
	add_child(land)
	sfx = Sfx.new()
	add_child(sfx)
	fx = Fx.new()
	fx.sim = sim
	add_child(fx)
	fire = Fire.new()
	fire.g = self
	fire.sim = sim
	add_child(fire)
	add_child(cam)
	cam.fov = 70.0
	cam.far = 300.0
	look = Look.new()
	look.g = self
	add_child(look)
	hud = Hud.new()
	hud.g = self
	add_child(hud)
	var top := CanvasLayer.new()
	top.layer = 20
	add_child(top)
	_fps = Ui.text("", Color(1, 1, 1, .85), 13)
	_fps.autowrap_mode = TextServer.AUTOWRAP_OFF
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.offset_right = -8
	_fps.offset_top = 2
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps.add_theme_constant_override("outline_size", 4)
	_fps.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
	top.add_child(_fps)
	mach.sim = sim
	mach.made = _made
	mach.lost = _lost
	mach.parted = cut_rope
	sim.on_hit = func(a, b, at, n, s): return b.part.who.contact(a, b.part, at, n, s)
	sim.on_break = _broke
	sim.on_snap = _snapped
	ed = Editor.new()
	ed.g = self
	add_child(ed)
	ed.load_ready("Swinging log")
	var w := Mo.warm()
	F.Skull.warm(F.MAN.parts.head[2], F.TROLL.parts.head[2], F.Goblin.body().parts.head[2])
	cam.add_child(w)
	w.add_child(fire.look.warm())
	w.position = Vector3(0, 0, -3)
	w.scale = Vector3.ONE * .02
	for i in 3:
		await get_tree().process_frame
	w.queue_free()


# ---------------------------------------------------------------- places

## the clearing, or the valley. What you built stays where you built it
func go_to(where: String, seed_ := 0) -> void:
	if where == map and seed_ == 0:
		return
	if mode == "play":
		stop()
	plans[map] = mach.to_text(true)
	remove_child(land)
	if seed_ and lands.has(where):
		lands[where].queue_free()
		lands.erase(where)
	if not lands.has(where):
		if where == "valley":
			var v := Vale.new()
			v.sd = seed_ if seed_ else 7
			lands.valley = v
	land = lands[where]
	add_child(land)
	move_child(land, 1)
	map = where
	sim.hills = land if where == "valley" else null
	if where == "valley":
		fires = [Camp.C, land.on(land.stream_x(land.trail_z(70.0)) + 13.0, land.trail_z(land.stream_x(land.trail_z(70.0)) + 13.0) + 2.4)]
	else:
		fires = [Look.FIRE]
	look.light_fires(fires)
	mach.from_text(plans.get(where, '{"parts":[],"links":[]}'))
	ed.moved()


## the camp belongs to the plan, but it is not yours: it is not saved, and you cannot take it apart while you build
func add_camp() -> void:
	if map != "valley" or mach.parts.any(func(p): return p.get("camp", false)):
		return
	var c := Camp.plan(land)
	var n := mach.next
	mach.parts.append_array(c.parts)
	mach.links.append_array(c.links)
	mach.next = n


func _settle() -> void:
	people = Camp.people(land)
	for c in Camp.chests(land):
		var g := Node3D.new()
		Mo.add(g, Mo.box(.8, .36, .46), Mo.mat(0x4a3626, "wood"), Vector3(0, .18, 0))
		for x in [-.28, .28]:
			Mo.add(g, Mo.box(.07, .38, .48), Mo.mat(0x3c3c3e, "metal"), Vector3(x, .18, 0))
		var lid := Node3D.new()
		lid.position = Vector3(0, .36, -.23)
		g.add_child(lid)
		Mo.add(lid, Mo.box(.84, .1, .5), Mo.mat(0x54402c, "wood"), Vector3(0, .05, .23))
		g.position = c.at
		g.rotation.y = c.yaw
		world.add_child(g)
		c.node = g
		c.lid = lid
		chests.append(c)
	for a in Camp.ARMS:
		make_loose(item(a[0]), a[1], Quaternion(Vector3.UP, randf() * 3.0))


## they are only there when you come near. One at a time, so that nothing stutters
var _next_p := 0.0


func _arrive(dt: float) -> void:
	_next_p -= dt
	if people.is_empty() or _next_p > 0.0:
		return
	for p in people:
		if p.at.distance_to(me.pos()) < 88.0:
			_next_p = .12
			people.erase(p)
			settle_one(p)
			return


func settle_one(p: Dictionary) -> F:
	var f: F
	if p.who == "troll":
		f = F.new(self, "troll")
		f.title = "The troll"
		f.brain = {sleeps = true}
		Troll.give_club(f)
	else:
		f = F.new(self, "man")
		f.title = p.get("name", "The " + p.who)
		f.brain = {}
		_outfit(f, p.who)
	f.will = foe_will * (3.0 if p.who == "king" else 1.0)
	f.brain.merge({foe = true, rest = .8, home = p, mood = "calm", know = 0.0, lost_t = 0.0, seen_at = p.at, nerve = Mind.NERVE[p.who]})
	f.place(p.at, p.yaw)
	if p.who == "king":
		f.crown()
	foes.append(f)
	return f


## clothes, weapon, strength and skill of one of the four kinds, or of the king
func _outfit(f: F, outfit: String, armed := true) -> void:
	var o: Dictionary = R.OUTFITS[outfit]
	f.skill = clampf(randf_range(o.skill[0], o.skill[1]) * foe_skill, 0.0, 1.0)
	f.str = randf_range(o.str[0], o.str[1]) * f.C.get("might", 1.0)
	for s in R.SLOTS:
		var q := randf()
		for k in o.wear:
			q -= o.wear[k]
			if q < 0.0:
				f.dress(s, k)
				break
	if not armed:
		return
	f.give_arm(R.draws(o.arms))
	f.give_shield(R.draws(o.shield), [0x7a2428, 0x2f4a3a, 0x3a3f56, 0x6b5a2a].pick_random())


## something that can be heard. prey: it is a call, and says who the enemy is
func noise(f: F, r: float, much: float, prey: F = null, at := Vector3.INF) -> void:
	if map != "valley":
		return
	var n := {who = f, side = f.side(), at = f.pos() if at == Vector3.INF else at, r = r, much = much}
	if prey:
		n.prey = prey
	noises.append(n)


func _open(c: Dictionary) -> void:
	c.open = true
	c.lid.rotation.x = -1.9
	sfx.play("lever", .6, c.at, .7)
	match c.give:
		"cloth":
			bands += 3
			splints += 2
			hud.tip("Clean cloth and straight sticks: 3 bandages, 2 splints")
		"mail", "plate":
			var k: String = "chain" if c.give == "mail" else "plate"
			for s in ["chest", "legs", "hands"] if k == "chain" else ["head", "chest"]:
				if not (s == "head" and first):
					me.dress(s, k)
			hud.tip("A mail shirt with gloves and leg armour. You put it on" if k == "chain" else "Plate for the head and the breast. You put it on")


# ---------------------------------------------------------------- the machine on screen

func _made(l: M.Live) -> void:
	l.node = Mo.part(l.p, l.cuts)
	world.add_child(l.node)
	if l.segs.is_empty():
		if l.bent:
			Mo.supple(l)
	elif sim.time > 0.0: # both halves of what snapped at once would make the picture stumble
		_soon.append(l)
	else:
		Mo.supple(l)
	if l.p.k == "winch":
		l.node2 = Mo.winch_frame()
		world.add_child(l.node2)
		l.node2.position = M.v(l.p.a)
		l.node2.rotation.y = l.p.get("yaw", 0.0)
	_show(l)
	fire.made(l)


var _soon: Array = [] ## bends, but its picture cannot yet. One a moment


func _limber() -> void:
	while not _soon.is_empty():
		var l: M.Live = _soon.pop_front()
		if mach.live.get(int(l.p.id)) == l and not l.segs.is_empty() and not l.bones:
			Mo.supple(l)
			_tint.erase(int(l.p.id))
			fire.redrawn(l)
			return _show(l)


## it has new notches
func _redraw(l: M.Live) -> void:
	l.stale = false
	_tint.erase(int(l.p.id))
	var old := l.node
	l.node = Mo.part(l.p, l.cuts)
	world.add_child(l.node)
	l.node.transform = old.transform
	old.queue_free()
	l.bones = null
	if not l.segs.is_empty() or l.bent:
		Mo.supple(l)
	fire.redrawn(l)


func _lost(l: M.Live) -> void:
	_tint.erase(int(l.p.id))
	fire.lost(l)
	if l.node:
		l.node.queue_free()
	if l.node2:
		l.node2.queue_free()


func _show(l: M.Live) -> void:
	if l.p.k == "pulley" and l.host:
		var solid: bool = between and l.host != sim.ground
		l.node.position = (l.host.sq * l.loc + l.host.sp) if solid else l.host.to_w(l.loc)
		l.node.quaternion = Quaternion.IDENTITY if l.host == sim.ground else l.host.sq if solid else l.host.q
	elif l.body:
		l.node.transform = (Transform3D(Basis(l.body.sq), l.body.sp) if between else Transform3D(Basis(l.body.q), l.body.p)).translated_local(-l.body.off)
		if l.bones:
			Mo.sway(l, between)
	elif l.p.k == "pit":
		l.node.position = (M.v(l.p.a) + M.v(l.p.b)) * .5 * Vector3(1, 0, 1)
	else:
		l.node.position = M.v(l.p.a)
		l.node.rotation.y = l.p.get("yaw", 0.0)


## green carries little, red is about to break
static func load_colour(x: float) -> Color:
	var ok := Color(.345, .76, .415)
	var warm := Color(1, .76, .23)
	return ok.lerp(warm, x * 2.0) if x < .5 else warm.lerp(Color(1, .165, .11), minf(1.0, x * 2.0 - 1.0))


func tint() -> void:
	for id in mach.live:
		var l: M.Live = mach.live[id]
		var v := -1.0
		if xray and mode == "build" and ed.tr.strain.has(id):
			v = ed.tr.strain[id].own
		elif xray and mode == "play" and l.body and l.body.bend:
			v = M.load_of(l)
		if v < 0.0:
			if _tint.has(id):
				for k in _tint[id]:
					k[0].material_override = k[1]
				_tint.erase(id)
			continue
		if not _tint.has(id):
			_tint[id] = l.node.find_children("*", "MeshInstance3D", true, false).map(func(m): return [m, m.material_override])
		for k in _tint[id]:
			k[0].material_override = Mo.tinted(k[1], load_colour(v), roundi(clampf(v, 0.0, 1.0) * 24.0))


func rebuild() -> void:
	mach.limber = mode == "play"
	for l in mach.live.values():
		_lost(l)
	for r in _ropes.values():
		r.queue_free()
	_ropes.clear()
	strands.clear()
	mach.compile(sim)
	land.set_pits(sim.pits)
	draw_ropes()


## ropes, chains and springs are drawn as one tube of short pieces each
func draw_ropes() -> void:
	var seen := {}
	for r in sim.ropes:
		if r.dead or r.open:
			continue
		seen[r] = true
		var pts := PackedVector3Array()
		for i in r.bodies.size():
			var b: S.Body = r.bodies[i]
			pts.append(b.sq * r.locals[i] + b.sp if between and b != sim.ground and b.lp != Vector3.INF else b.to_w(r.locals[i]))
		if r.kind != "spring":
			var slack := r.length - r.now
			if slack > .02 and pts.size() == 2:
				var a := pts[0]
				var b := pts[1]
				pts = PackedVector3Array()
				for i in 9:
					var u := i / 8.0
					pts.append(a.lerp(b, u) - Vector3(0, sin(PI * u) * sqrt(slack) * .5, 0))
		var ld := clampf(r.load, 0.0, 1.0)
		if mode == "build":
			ld = clampf(ed.link_strain(r.link), -1.0, 1.0) if xray else 0.0
		_line(r, pts, r.kind, ld)
	for s in strands:
		# never use s itself as the key: a Dictionary counts as a new one each time it changes
		seen[s.id] = true
		if s.rest > 20 and _ropes.has(s.id):
			continue
		_line(s.id, s.pts, s.kind, 0.0)
	for k in _ropes.keys():
		if not seen.has(k):
			_ropes[k].queue_free()
			_ropes.erase(k)


func _line(key, pts: PackedVector3Array, kind: String, load_: float) -> void:
	var mi: MultiMeshInstance3D = _ropes.get(key)
	var chain := kind == "Chain"
	var spring := kind == "spring"
	var gap := .11 if chain else .05 if spring else .25
	var c: int = R.ROPES[kind].c if R.ROPES.has(kind) else 0x8f9499
	if not mi:
		mi = MultiMeshInstance3D.new()
		mi.multimesh = MultiMesh.new()
		mi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		if chain:
			var t := TorusMesh.new()
			t.inner_radius = .028
			t.outer_radius = .052
			t.rings = 8
			t.ring_segments = 6
			mi.multimesh.mesh = t
		else:
			mi.multimesh.mesh = Mo.cyl(.028 if not spring else .012, .028 if not spring else .012, 1.0, 7)
		mi.material_override = Mo.mat(c, "metal" if chain or spring else "cloth").duplicate()
		world.add_child(mi)
		_ropes[key] = mi
	mi.material_override.albedo_color = load_colour(load_) if xray and load_ >= 0.0 else Color.hex((c << 8) | 255).lerp(Color(.8, .1, .05), smoothstep(.6, 1.0, load_))
	var at: Array[Transform3D] = []
	for i in pts.size() - 1:
		var a := pts[i]
		var d := pts[i + 1] - a
		var l := d.length()
		if l < .005:
			continue
		var u := d / l
		var x := u.cross(Vector3.UP if absf(u.y) < .95 else Vector3.RIGHT).normalized()
		var z := x.cross(u)
		if spring:
			var n := clampi(int(l * 40.0), 12, 220)
			var last := a + x * .07
			for k in range(1, n):
				var w := k * .8
				var p := a + d * k / n + (x * cos(w) + z * sin(w)) * .07
				var e := p - last
				at.append(_rod(last, e))
				last = p
			continue
		var n := maxi(1, int(l / gap))
		for k in n:
			var b := Basis(x, u, z)
			if chain:
				b = b * Basis(Vector3.UP, PI / 2 * (k % 2)) * Basis(Vector3.RIGHT, PI / 2)
				at.append(Transform3D(b * Basis.from_scale(Vector3(1, 1, 1.35)), a + d * (k + .5) / n))
			else:
				at.append(Transform3D(b * Basis.from_scale(Vector3(1, l / n * 1.05, 1)), a + d * (k + .5) / n))
	mi.multimesh.instance_count = at.size()
	for i in at.size():
		mi.multimesh.set_instance_transform(i, at[i])


static func _rod(a: Vector3, d: Vector3) -> Transform3D:
	var l := maxf(.0001, d.length())
	var u := d / l
	var x := u.cross(Vector3.UP if absf(u.y) < .95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, u * l, x.cross(u)), a + d * .5)


## a cut rope hangs down in pieces from both ends
func cut_rope(r: S.Rope, gone: S.Body = null) -> void:
	var pts := []
	for i in r.bodies.size():
		pts.append(r.bodies[i].to_w(r.locals[i]))
	if r.bodies[0] != gone:
		_strand(r, 0, pts)
	pts.reverse()
	if r.bodies[-1] != gone:
		_strand(r, r.bodies.size() - 1, pts)


func _strand(r: S.Rope, i: int, pts: Array) -> void:
	if r.kind == "spring":
		return
	var length := 0.0
	for k in pts.size() - 1:
		length += pts[k].distance_to(pts[k + 1])
	length *= .5
	var n := clampi(roundi(length / .28), 3, 14)
	var out := PackedVector3Array()
	for k in n + 1:
		var d := length * k / n
		var j := 0
		while j < pts.size() - 2 and d > pts[j].distance_to(pts[j + 1]):
			d -= pts[j].distance_to(pts[j + 1])
			j += 1
		out.append(pts[j].move_toward(pts[j + 1], d))
	_strand_id += 1
	strands.append({id = _strand_id, kind = r.kind, b = r.bodies[i], l = r.locals[i], pts = out, old = out.duplicate(), seg = length / n, rest = 0, hung = Vector3.INF})


func _strand_step(dt: float) -> void:
	for s in strands:
		var p: PackedVector3Array = s.pts
		var o: PackedVector3Array = s.old
		var top: Vector3 = s.b.to_w(s.l)
		if top.distance_squared_to(s.hung) > 1e-6:
			s.rest = 0
			s.hung = top
		if s.rest > 20: # it hangs still: nothing to work out
			continue
		var tip := p[-1]
		var mid := p[p.size() / 2]
		for k in 2:
			p[0] = s.b.to_w(s.l)
			for i in range(1, p.size()):
				var v := (p[i] - o[i]) * (.99 if p[i].y > .06 else .5)
				o[i] = p[i]
				p[i] += v + Vector3(0, -R.GRAV * dt * dt * .25, 0)
				p[i].y = maxf(p[i].y, sim.ground_at(p[i].x, p[i].z) + .035)
			for q in 8:
				for i in range(1, p.size()):
					var d := p[i] - p[i - 1]
					var l := maxf(.0001, d.length())
					d *= (l - s.seg) / l
					if i == 1:
						p[i] -= d
					else:
						p[i - 1] += d * .5
						p[i] -= d * .5
		s.pts = p
		s.old = o
		s.rest = s.rest + 1 if tip.distance_to(p[-1]) + mid.distance_to(p[p.size() / 2]) < .0006 else 0


func _broke(j) -> void:
	var rope: bool = j is S.Rope
	var at: Vector3 = j.bodies[0].to_w(j.locals[0]) if rope else j.b.to_w(j.lb)
	if mode != "play":
		return
	if rope:
		cut_rope(j)
		rope_goes(j, at)
		say("The %s snaps at %d kN." % [j.kind.to_lower(), int(j.f / 1000.0)])
	elif j.kind != "ball" or j.bent:
		if j.kind == "hinge" and not j.link and (j.b.par == j.a or mach.turning.any(func(x): return x.has(j.b))):
			mach.come_off(j.b)
		sfx.play("snapwood", minf(1.5, .75 + j.f / 60000.0), at, 1.25)
		fx.chips(at, 14, Color(.6, .45, .28))
		var n: Array = j.names.map(M.name_of)
		say("The joint between %s and %s tears apart." % n if n.size() == 2 else "A joint tears apart.")


## the sound of a rope, chain or spring that parts. A tight rope goes with a crack and whips back, a slack one only tears
func rope_goes(r: S.Rope, at: Vector3) -> void:
	if r.kind != "Rope":
		return sfx.play("spring" if r.kind == "spring" else "snapchain", 1.05, at)
	var tight := r.load > .12
	sfx.play("ropesnap" if tight else "ropepart", lerpf(.7, 1.3, clampf(r.load, 0.0, 1.0)) if tight else .8, at, rope_tone(r) * randf_range(.96, 1.04))


## how high a rope sounds: 1 is a rope of 4 m, a long one is deeper
static func rope_tone(r: S.Rope) -> float:
	return clampf(pow(4.0 / maxf(.5, r.now), .25), .7, 1.4)


func _snapped(b: S.Body, at: float) -> void:
	var o := Vector3.ZERO
	o[b.bx] = at
	var p := b.to_w(o)
	var n := M.name_of(b.pt)
	if mach.snap(b, at) and mode == "play":
		sfx.play("rubble" if b.pt.mat == "Stone" else "irontear" if b.pt.mat == "Iron" else "snapwood", minf(1.5, .8 + sqrt(maxf(b.m, 20.0)) / 22.0), p)
		var c := Color.hex((R.MATS[b.pt.mat].c << 8) | 255)
		if b.pt.mat == "Stone" or b.pt.mat == "Iron":
			fx.chips(p, 34, c)
		else:
			fx.slivers(p, 34, Vector3.UP * .4, 3.2, .16, c)
			fx.dust(p, 4, .3)
		shake = maxf(shake, .12)
		say("The %s %s in two." % [n, "tears" if b.pt.mat == "Iron" else "snaps"])


# ---------------------------------------------------------------- going in and out

func play() -> void:
	if mode == "play":
		return
	before = mach.to_text()
	_stems.clear()
	mode = "play"
	fx.clear()
	fire.clear()
	rebuild()
	_met.clear()
	sim.watch = true
	hold = {}
	cranking = {}
	tuck = 0.0
	throwing = false
	throw_off = false
	bands = 3
	splints = 1
	_was_arm = {}
	fallen = false
	noises = []
	heard = []
	me = F.new(self, "man", true)
	me.str = my_str
	me.will = my_will
	me.title = "You"
	var at := Vector3(-5, 0, 6)
	for p in mach.parts:
		if p.k == "lever":
			at = M.v(p.a) + Vector3(-.3, 0, .9)
	slow = 0.0
	var turn := atan2(-(0.0 - at.z), 0.0 - at.x)
	if map == "valley" and begin == "mouth":
		at = land.on(Vale.MOUTH, land.trail_z(Vale.MOUTH))
		turn = PI
	me.place(at, turn)
	yaw = turn - PI / 2
	pitch = -.12
	me.give_arm("sword")
	me.give_shield("round")
	dress_me(gear)
	if map == "valley":
		_settle()
	else:
		_scatter()
	ed.close()
	hud.clear()
	if keys_on:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if map == "valley":
		say("Tab frees the mouse for these panels. Hold Ctrl to sneak.")
		hud.story("The king of this valley sits in his camp, at the end of the path.\nKill him, and his hold on the land ends.", 9.0)
	else:
		say("Tab frees the mouse for these panels. Call a foe with 1, 2, 4 or 5, or pull the lever with E.")


func stop() -> void:
	if mode != "play":
		return
	mode = "build"
	sfx.quiet()
	if look.later != "":
		look.later = ""
		look.changed(true)
	sim.watch = false
	for f in foes + [me]:
		f.remove()
	foes.clear()
	people.clear()
	for c in chests:
		c.node.queue_free()
	chests.clear()
	me = null
	slow = 0.0
	hold = {}
	_was.clear()
	fx.clear()
	fire.clear()
	mach.from_text(before)
	rebuild()
	ed.open()
	hud.clear()
	if keys_on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func dress_me(k: String) -> void:
	gear = k
	if me:
		for s in R.SLOTS:
			me.dress(s, "" if k == "none" or (s == "head" and first) else k)


func item(k: String) -> Dictionary:
	return R.arm_item(k)


func make_loose(p: Dictionary, at: Vector3, q := Quaternion.IDENTITY) -> S.Body:
	var b := mach.loose(p, at, q)
	b.shy = sim.time + .2
	# what comes loose inside or against a body must not be shot out of it
	for f in foes + ([me] if me else []):
		for n in f.P:
			if f.P[n].b:
				sim.let_part(b, f.P[n].b)
	return b


func drop_thing(b: S.Body) -> void:
	var l: M.Live = mach.live.get(int(b.pt.get("id", -1)))
	sim.drop(b)
	if l and l.body == b:
		for x in l.segs:
			if x != b:
				sim.drop(x)
		mach._gone(l)


func _scatter() -> void:
	var x := -4.5
	for k in ["spear", "spear", "spear", "axe", "axe", "mace", "knife", "torch"]:
		make_loose(item(k), Vector3(x, .1, 8.5), Quaternion(Vector3.UP, PI / 2))
		x += .55
	var i := 0
	for kg in [4.0, 9.0, 25.0, 60.0, 140.0]:
		make_loose({k = "stone", size = 200.0 * pow(kg / (4.19 * 2600.0), 1.0 / 3.0)}, Vector3(1.0 + i * .9, .4, 8.6))
		i += 1
	for d in [[18, 1.8, 0], [24, 2.4, 0], [9, 2.2, 95]]:
		make_loose({k = "log", mat = "Oak", t = d[0], sharp = d[2], a = [0, 0, 0], b = [d[1], 0, 0]}, Vector3(-1.0 + i * .7, .3, 10.5), Quaternion(Vector3.UP, .4))
		i += 1


func _free_spot(from: Vector3, a: float, d: float, pad: float) -> Vector3:
	for i in 24:
		var w := a + (1 if i % 2 else -1) * ceilf(i / 2.0) * .3
		var p := from + Vector3(cos(w), 0, -sin(w)) * d
		if Vector2(p.x, p.z).length() > (40.0 if map != "valley" else 170.0) or not sim.pit_at(p.x, p.z, .8).is_empty():
			continue
		if sim.bodies.any(func(b): return not b.part and b.br > .2 and Vector2(b.p.x - p.x, b.p.z - p.z).length() < b.br + pad):
			continue
		if foes.any(func(f): return f.on and f.root.p.distance_to(p) < 1.2 + pad):
			continue
		return p
	return from + Vector3(cos(a), 0, -sin(a)) * d


## outfit: vagrant, raider, soldier, knight, or "" for any. dummy: only stands there
func call_man(outfit := "", dummy := false) -> F:
	if mode != "play" or foes.filter(func(f): return f.on and not f.dead and not f.crip).size() >= 5:
		return null
	_clean_up()
	if outfit == "":
		outfit = R.draws(R.OUTFITS.keys().map(func(k): return [k, R.OUTFITS[k].w]))
	var o: Dictionary = R.OUTFITS[outfit]
	var f := F.new(self, "man")
	f.title = "The " + (outfit if not dummy else "man")
	f.brain = {foe = not dummy, dummy = dummy, rest = .8}
	f.will = foe_will
	var at := _free_spot(me.pos() * Vector3(1, 0, 1), me.yaw, 2.4 if dummy else 7.0, .5)
	at.y = sim.ground_at(at.x, at.z)
	f.place(at, atan2(at.z - me.root.p.z, me.root.p.x - at.x))
	_outfit(f, outfit, not dummy)
	if not dummy:
		say("%s%s comes for you." % [o.say, " with %s" % f.arm if f.arm != "" else ""])
	foes.append(f)
	return f


func call_troll() -> F:
	if mode != "play" or foes.any(func(f): return f.on and f.kind == "troll" and not f.dead and not f.crip):
		return null
	_clean_up()
	var f := F.new(self, "troll")
	f.title = "The troll"
	f.will = foe_will
	f.brain = {rest = 1.0}
	if randf() < .6:
		Troll.give_club(f)
	var a := 0.0 if absf(me.root.p.x) < 9.0 and me.root.p.x < 3.0 else PI
	var at := Vector3(14.0 * cos(a), 0, 0)
	if map == "valley":
		at = _free_spot(me.pos() * Vector3(1, 0, 1), me.yaw, 13.0, 1.5)
		at.y = sim.ground_at(at.x, at.z)
	f.place(at, atan2(at.z - me.root.p.z, me.root.p.x - at.x))
	foes.append(f)
	sfx.play("roar", 1.3, at + Vector3(0, 2.4, 0))
	say("The troll has seen you.")
	return f


## a skeleton with whatever it holds, or with nothing. Nothing else is different from calling a man
func call_bones() -> F:
	if mode != "play" or foes.filter(func(f): return f.on and not f.dead and not f.crip).size() >= 5:
		return null
	_clean_up()
	var f := F.new(self, "bones")
	f.brain = {rest = .8}
	f.skill = clampf(randf_range(.1, .5) * foe_skill, 0.0, 1.0)
	f.str = randf_range(.75, 1.05)
	f.give_arm(R.draws(F.Bones.ARMS))
	f.give_shield(R.draws(F.Bones.SHIELDS), 0x3a352c)
	var at := _free_spot(me.pos() * Vector3(1, 0, 1), me.yaw, 7.0, .5)
	at.y = sim.ground_at(at.x, at.z)
	f.place(at, atan2(at.z - me.root.p.z, me.root.p.x - at.x))
	foes.append(f)
	F.Bones.cry(f, 1)
	say("A skeleton comes for you%s." % (" with %s" % f.arm if f.arm != "" else ""))
	return f


## a gang of goblins, somewhere behind you. They come when they think you do not look
func call_goblins() -> Array:
	var l := []
	var n: int = mini(3 + int(randf() < .4), 5 - foes.filter(func(f): return f.on and not f.dead and not f.crip).size())
	if mode != "play" or n < 1:
		return l
	_clean_up()
	var gang := F.Goblin.new_gang()
	var a := me.yaw + PI + randf_range(-.6, .6)
	for i in n:
		var f := F.new(self, "goblin")
		f.will = foe_will
		F.Goblin.join(f, gang, i == 0)
		var at := _free_spot(me.pos() * Vector3(1, 0, 1), a + (i - n * .5) * .3, randf_range(16.0, 20.0), .4)
		at.y = sim.ground_at(at.x, at.z)
		f.place(at, atan2(at.z - me.root.p.z, me.root.p.x - at.x))
		foes.append(f)
		l.append(f)
	F.Goblin._laugh(l[0])
	say("Something giggles behind you.")
	return l


## old bodies go when there are many
func _clean_up() -> void:
	var l := foes.filter(func(f): return f.dead or f.crip)
	while l.size() > 10:
		l[0].remove()
		foes.erase(l[0])
		l.pop_front()


func say(t: String) -> void:
	hud.say(t)


func down(f: F, t: String) -> void:
	say(t)
	if f.brain.has("home") and f.brain.home.who == "king" and not fallen:
		fallen = true
		hud.story("The king is dead. His hold on the valley is broken.", 12.0)
		sfx.play("thunder", .5, f.pos())
	if f == me:
		hud.end("You are dead. R starts again, Esc goes back to building.")
		guard_on = false
		_let_go()


func me_hit(e: float) -> void:
	shake = maxf(shake, minf(.25, .06 + e / 4000.0))
	hud.hurt = minf(1.0, hud.hurt + .35 + e / 900.0)


## a blow worth looking at: time slows down and you see what it did inside
func heavy(f: F, sec := 1.2) -> void:
	if f != me and slow_on:
		slow = maxf(slow, sec)
	if f != me:
		look.terrible()


func footstep(f: F, at: Vector3) -> void:
	if f == me or f.kind == "troll":
		var v := f.root.v.length()
		noise(f, 30.0 if f.kind == "troll" else lerpf(4.0 + maxf(0.0, v - 1.0) * 2.4, 1.6, f.duck), .3)
	if f.kind == "troll":
		sfx.play("bigstep", .7, at)
	elif f.bony:
		sfx.play("bonestep", .5, at, f.pitch * randf_range(.9, 1.1))
	elif f.gob: # bare feet, and hardly to be heard when it sneaks
		sfx.play("tread", STEPS * .7 * (1.0 - .85 * f.duck), at, randf_range(1.25, 1.45))
	else:
		# louder when you sprint, softer when you sneak
		sfx.play("tread", (MY_STEPS if f == me else STEPS) * (1.0 - .6 * f.duck) * clampf(f.root.v.length() / 3.4, .5, 1.7), at, randf_range(.85, 1.1), f == me)
	if f.kind == "troll" and me:
		shake = maxf(shake, .05 / (1.0 + at.distance_to(me.pos()) * .3))


func landed(f: F, v: float) -> void:
	if v > 2.0:
		sfx.play("body", minf(.9, v * .1), f.pos())
	f.fall_hurt(v)


# ---------------------------------------------------------------- one moment

func _physics_process(dt: float) -> void:
	if mode != "play":
		return
	if keys_on:
		_read_keys()
	if not slow_on:
		slow = 0.0
	if slow > 0.0:
		slow -= dt
		dt *= .18
	tick(dt)


func tick(dt: float) -> void:
	for b in sim.bodies:
		b.press_f = 0.0
		if b.resting and b.lp == b.p:
			continue
		b.drive = false
		b.back = false
		b.lp = b.p
		b.lq = b.q
	_arrive(dt)
	_limber()
	_trees(dt)
	# whoever is far away and knows nothing stands still until you come near
	var near := foes.filter(func(f): return not f.brain.has("home") or f.brain.mood != "calm" or absf(f.root.p.x - me.root.p.x) + absf(f.root.p.z - me.root.p.z) < 120.0)
	for f in near + [me]:
		f.mark()
	_you(dt)
	fire.tick(dt)
	heard = noises
	noises = []
	for f in near:
		f.vitals(dt)
		f.hold_l = null
		f.hold_r = null
		var go = Burns.panic(fire, f, dt) # whoever burns thinks of nothing else
		if go == null:
			go = Mind.think(f, self, dt)
		if f.ready():
			go = fire.shy(f, go)
		f.step(dt, go)
		f.root.p = land.solid(f.root.p, .3 if f.kind == "man" else .7)
		f.bleed_out(dt)
	var all := near + [me]
	for f in all:
		var was := f.blade as Dictionary
		_was[f] = was
		f.pose(dt)
		f.apply()
	_bite(dt)
	Mend.step(self)
	M.Flex.step(mach, dt)
	M.Blades.ahead(self, all, dt)
	sim.simulate(dt)
	for f in all:
		if not f.rag:
			for n in f.P:
				var p = f.P[n]
				if p.b and p.b.root:
					p.tf.origin = p.b.p
		f.apply()
	Wi.step(self, dt)
	for f in all:
		if f.kind == "troll":
			Troll.hits(self, f, dt)
		_plates(f)
	_ride()
	_impacts()
	_fast_things(dt)
	M.Blades.step(self, dt)
	_fly()
	_strand_step(dt)
	_noises(dt)
	for f in all:
		f.measure(dt)
	shake = maxf(0.0, shake - dt * .5)


## draws the moment between the last two. k: 0 the one before, 1 the newest
func frame(k: float) -> void:
	for f in foes + [me]:
		f.show_between(k)
	for b in sim.bodies:
		if b.root or (b.resting and b.sp == b.p):
			continue
		if b.lp == Vector3.INF or b.lp.distance_squared_to(b.p) > 4.0:
			b.sp = b.p
			b.sq = b.q
		elif b.lp == b.p and b.lq == b.q:
			b.sp = b.p
			b.sq = b.q
		else:
			b.sp = b.lp.lerp(b.p, k)
			b.sq = b.lq.slerp(b.q, k)
	between = true
	for l in mach.live.values():
		if l.body and l.p.k != "pulley":
			var b: S.Body = l.body
			if l.bones or not l.segs.is_empty():
				if l.shown_p == Vector3.INF or b.sp != l.shown_p or b.sq != l.shown_q or l.segs.any(func(x): return x.sp != x.p or x.lp != x.p):
					l.shown_p = b.sp
					l.shown_q = b.sq
					_show(l)
			elif b.sp != l.shown_p or b.sq != l.shown_q: # what lies still stays as it was drawn
				l.shown_p = b.sp
				l.shown_q = b.sq
				l.node.transform = Transform3D(Basis(b.sq), b.sp)
		elif l.host:
			_show(l)
	draw_ropes()
	between = false


var _stems := {} ## trees that a cart could run into: real things only while it is near them


func _trees(dt: float) -> void:
	_stem_t -= dt
	if _stem_t > 0.0:
		return
	_stem_t = .2
	var near := {}
	for b in sim.bodies:
		if b.im == 0.0 or b.part or b.held or b.m < (5.0 if b.sub else 20.0) or b.v.length_squared() < .25:
			continue
		for t in land.around(b.p):
			if Vector2(b.p.x - t.x, b.p.z - t.y).length() < t.z + b.br + .6 + b.v.length() * .4:
				near[t] = true
	for t in near:
		if not _stems.has(t):
			var b := S.Body.new()
			b.pt = {k = "log", mat = "Pine", name = "tree", t = t.z * 200.0}
			b.p = land.on(t.x, t.y) if land.has_method("on") else Vector3(t.x, 0, t.y)
			b.ca = PackedVector3Array([Vector3(0, -1, 0)])
			b.cb = PackedVector3Array([Vector3(0, 5, 0)])
			b.cr = PackedFloat32Array([t.z])
			_stems[t] = sim.add(b)
			for f in foes + [me]:
				for n in f.P:
					if f.P[n].b:
						sim.pass_through(b, f.P[n].b)
	for t in _stems.keys():
		if not near.has(t):
			sim.drop(_stems[t])
			_stems.erase(t)


var _stem_t := 0.0


func _ride() -> void:
	for b in sim.bodies:
		var s := b.stick
		if s.has("body"):
			_ride_wood(b)
			continue
		if s.is_empty() or not s.has("part") or not s.part:
			continue
		if not s.part.b:
			pluck(b)
			continue
		b.p = s.part.b.to_w(s.l)
		b.q = s.part.b.q * s.q


## a weapon in wood goes where the wood goes, and quivers for a moment
func _ride_wood(b: S.Body) -> void:
	var s := b.stick
	if s.body != sim.ground and (s.body.gone or not sim.bodies.has(s.body)):
		# the beam broke: it stays in the piece it is in
		var at: Vector3 = b.to_w(s.tip)
		for l in mach.live.values():
			var o := M.near(l, at)
			if o and o != b and _wooden(l) and S.closest(o, at).d < .04:
				s.body = o
				s.l = o.to_l(b.p)
				s.q = o.q.inverse() * b.q
				break
		if s.body.gone or not sim.bodies.has(s.body):
			return pluck(b)
	var o: S.Body = s.body
	b.p = o.to_w(s.l)
	b.q = o.q * s.q
	var t: float = sim.time - s.t0
	if t < .7:
		var tip: Vector3 = b.to_w(s.tip)
		b.q = b.q * Quaternion(Vector3.BACK, sin(t * 95.0) * .045 * exp(-t * 6.5))
		b.p = tip - b.q * s.tip


func _wooden(l: M.Live) -> bool:
	return l.p.get("mat", "Oak" if l.p.k in ["winch", "plate"] else "") in ["Pine", "Oak", "Ironwood"] and not R.ARMJ.has(l.p.k)


## a thrown blade that meets wood goes in and stays there. Looks ahead, before the solver lets it bounce off
func _bite(dt: float) -> void:
	for b: S.Body in sim.bodies.duplicate():
		if not b.fly or b.held or not b.stick.is_empty() or b.gone or b.m > 15.0:
			continue
		var k: String = b.pt.k
		var axe := k == "axe"
		var sg := F.tip(b.pt)
		if (sg == 0 and not axe) or k in R.IRONS or not (b.pt.get("mat", "") == "Iron" or k == "shard"):
			continue
		var n := b.v.length()
		if n < 5.0:
			continue
		var d := b.v / n
		var ax := b.q * Vector3.RIGHT * sg
		var half: float = F.long_half(b) + (b.cr[0] if b.cr.size() > 0 else 0.0)
		if not axe and ax.dot(d) < .75:
			continue
		var o := b.p if axe else b.p + ax * half - d * .12
		var far := n * dt + (.24 if axe else .12)
		var best := {}
		for l in mach.live.values():
			if l.body and l.body != b and not l.body.held and l.body.stick.is_empty() and _wooden(l):
				var h := M.hit(l, o, d, far)
				if h[0] >= 0.0 and (best.is_empty() or h[0] < best.t):
					best = {t = h[0], l = l, on = h[1]}
		for t in land.around(b.p):
			var c := Vector3(t.x, sim.ground_at(t.x, t.y), t.y)
			if Vector2(b.p.x - t.x, b.p.z - t.y).length() > far + 1.5:
				continue
			var st := S.seg_seg(o, o + d * far, c, c + Vector3(0, 7, 0))
			var gap: float = (o + d * far * st.x).distance_to(c + Vector3(0, 7.0 * st.y, 0))
			if gap < t.z:
				var s := maxf(0.0, st.x * far - sqrt(t.z * t.z - gap * gap))
				if best.is_empty() or s < best.t:
					best = {t = s, tree = c}
		if best.is_empty():
			continue
		if foes.any(func(f): return f.on and f.P.values().any(func(p): return p.b and S.ray(p.b, o, d, best.t) >= 0.0)):
			continue
		var pt: Vector3 = o + d * best.t
		var l: M.Live = best.get("l")
		var on: S.Body = best.get("on")
		var into: Vector3 = _face(on, pt, d) if l else -((pt - best.tree) * Vector3(1, 0, 1)).normalized()
		var square := d.dot(into)
		if square < .35:
			continue # it glances off
		var e := .5 * b.m * n * n * square * square
		var tough: float = R.TOUGH.get(l.p.get("mat", "Oak"), 1.0) if l else .8
		var deep: float = e / ({axe = 3800.0, spear = 2500.0, sword = 2500.0, knife = 1500.0}.get(k, 5000.0) * tough)
		if deep < .012:
			continue
		deep = minf(deep, {axe = .085, spear = .26, sword = .24, knife = .11}.get(k, .15))
		b.dam = sim.time + .3
		if l:
			if on.im > 0.0:
				sim.vpush(on, pt - on.p, b.v * b.m)
			var much := e * (1.0 if l.p.k in ["wall", "platform"] else 4.0) # a wall breaks plank by plank anyway
			var how := _hurt_part(l, much, pt, d, b.pt, false)
			if how == "broke":
				b.v *= .4
				continue
			if how == "": # too little to weaken it at once, but it adds up
				mach.nibble(l, much * M.tool_k(b.pt, l.p) / maxf(1.0, M.need_j(l.p)), pt)
				fx.chips(pt, 5, Color.hex((R.MATS[l.p.get("mat", "Oak")].c << 8) | 255), 1.8)
		else:
			fx.chips(pt, 6, Color(.35, .27, .2), 1.8)
		var tip := Vector3(sg * half, 0, 0)
		if axe:
			# the edge goes in, the handle hangs down behind it
			var up := Vector3.UP - d * d.y
			up = up.normalized() if up.length() > .1 else (me.fwd() - d * me.fwd().dot(d)).normalized()
			b.q = Basis(up, d, up.cross(d)).get_rotation_quaternion() * Quaternion(Vector3.BACK, randf_range(-.1, .3))
			tip = Vector3(.19, .205, 0)
		b.p = pt + d * deep - b.q * tip
		var host: S.Body = on if l else sim.ground
		b.stick = {im = b.im, ii = b.ii, body = host, l = host.to_l(b.p), q = host.q.inverse() * b.q, tip = tip, t0 = sim.time}
		b.im = 0.0
		b.ii = Vector3.ZERO
		b.v = Vector3.ZERO
		b.w = Vector3.ZERO
		b.fly = false
		b.damp = 1.6
		sfx.play("woodstick", clampf(.6 + e / 500.0, .6, 1.2), pt, clampf(1.15 - b.m * .06, .85, 1.15))
		hud.tip("The %s sticks in the %s" % [M.name_of(b.pt), M.name_of(l.p) if l else "tree"])


## the way into a part at this spot
func _face(b: S.Body, pt: Vector3, d: Vector3) -> Vector3:
	if b.bo.size() > 0:
		var x := b.to_l(pt)
		var i := 0
		for k in b.bo.size():
			if S.box_d(b.bo[k], b.bh[k], x) < S.box_d(b.bo[i], b.bh[i], x):
				i = k
		var n := b.q * S.box_n(b.bo[i], b.bh[i], x)
		return -n if n.dot(d) < 0.0 else d # through an edge or an end: straight in
	if b.ca.size() > 0:
		var a := b.to_w(b.ca[0])
		var e := b.to_w(b.cb[0])
		return ((a + (e - a) * S.seg_seg(pt, pt, a, e).y) - pt).normalized()
	return d


func pluck(b: S.Body) -> void:
	if b.stick.is_empty():
		return
	b.im = b.stick.im
	sim.stir = true
	b.ii = b.stick.ii
	if b.stick.get("part") and b.stick.part.who:
		b.stick.part.who.bleed *= 1.15
		fx.spray(b.p, 10, 1.6)
	b.stick = {}
	b.rest()


# ---------------------------------------------------------------- blows: the blade itself has to touch


## joules of a blow: the true speed of that spot of the weapon, and the weight and strength behind it
func energy(tl: Wi.Tool, pt: Vector3, v: Vector3) -> float:
	return Wi.joules(tl, pt, v) * (randf_range(.85, 1.15) if tl.who != me else 1.0)


## a weapon meets a shield or another weapon. e: what the first brings along, e2: the second. n: from the second to the first
func _blocked(a: Wi.Tool, b: Wi.Tool, pt: Vector3, n: Vector3, e: float, e2: float, lost: float, met: float) -> void:
	if not a.who.striking() and b.who.striking() and not b.shield:
		_blocked(b, a, pt, -n, e2, e, 1.0 - lost, -met)
		return
	var f: F = a.who
	var t: F = b.who
	felt = {block = b.k, e = e, who = t}
	if not f.striking():
		if e > 6.0:
			sfx.play("shield" if b.shield else "parry", clampf(e / 120.0, .06, .3), pt)
		return
	var weight := 0.0 if a.k == "fist" else clampf(f.act.W.kg / 1.5, .15, 1.2)
	var by: Dictionary = f.arm_p if a.k != "fist" else {k = "fist", name = "fist"}
	if not b.shield and t.striking(): # blade against blade, both in full swing
		t.wear(e * .14, n)
		t.act.frz = .03
		t.halt(0.0)
	var up := not t.guard.is_empty()
	# a guard that goes to meet the blow takes the strength out of it
	var parry: bool = up and (met > 1.5 or sim.time - t.guard.t0 < .16)
	t.soak(e, by, {parry = parry, shield = b.shield, up = up}, pt)
	noise(f, 19.0, .4, null, pt)
	Mind.struck(t, f, self)
	f.wear(e * (.12 if b.shield else .16), n)
	var m := Wi.weight(a, pt, n)
	t.carry(-n * Wi.passes(m, t.C.M, sqrt(2.0 * e / m), a.force, .03 + .045 * weight), pt)
	_punch(f, t, f.act.dir, weight * .7)
	if b.shield or up or lost > .5: # otherwise it is knocked aside and the blow goes on
		f.act.frz = .02 + .025 * weight
		f.halt(0.0)
	if parry:
		f.stun = maxf(f.stun, .4)
		f.tv += Vector3(0, -f.act.dir.x * 5.0, -5.0) if f.act.has("dir") else Vector3.ZERO
	if t == me and parry:
		hud.tip("Perfect block. Strike now")
	elif f == me and up:
		hud.tip("Blocked")


## the weapon runs into somebody. A blow is meant, but a weapon that is only swung around with you hurts too
func _hit_body(f: F, tl: Wi.Tool, t: F, p, pt: Vector3, axis: Vector3, along: float) -> void:
	var blow := f.striking()
	var a := f.act if blow else {k = tl.k, W = f.gun(), dir = Vector3.ZERO, done = [], frz = 0.0, left = 1.0}
	var scrap: bool = p.loose # it was torn off somebody and lies about
	var v0: Vector3 = tl.at(pt) - (p.b.v if scrap else t.root.v)
	var ahead := v0.dot(axis)
	if a.dir.z > 0.0:
		v0 = axis * ahead # a point only hurts forwards
		if ahead < .5:
			return
	else:
		v0 -= axis * ahead * .7
	var e := energy(tl, pt, v0)
	if not blow:
		if e < 12.0 or not f.act.is_empty() or t.brain.get("dummy", false) and f != me:
			return
		tl.rang[t] = sim.time
	a.done.append(p if scrap else t)
	var n := v0.normalized()
	felt = {e = e, v = v0.length(), along = along, who = t, part = p.n}
	# the heavier the weapon, the longer the world holds its breath when it lands
	var weight := 0.0 if a.k == "fist" else clampf(a.W.kg / 1.5, .15, 1.2)
	a.frz = .03 + .045 * weight
	var by: Dictionary = f.arm_p if a.k != "fist" else {k = "fist", name = "fist"}
	var W: Dictionary = a.W
	var m := Wi.weight(tl, pt, n)
	var v := sqrt(2.0 * e / m)
	var w: Dictionary = W.w.duplicate()
	w.M = t.behind(p, n, m)
	w.tough = t.tough
	if w.has("edge") and t.kind == "man" and p.n in ["chest", "belly"]:
		w.max = minf(w.max, .085 * minf(2.4, sqrt(f.str)))
	elif w.has("edge") and t.kind == "troll": # a cut goes through its hide into the flesh. To get at what lies deeper you have to stab
		w.max = minf(w.max, .1 * minf(2.4, sqrt(f.str)))
	if not blow: # a touch only nicks
		w.max = minf(w.get("max", 1.0), .01 + e * .001)
	if w.sharp == 0.0:
		w.blunt = .6 if a.k in R.IRONS else 1.0
	if scrap:
		w.M = Scraps.behind(p)
		var did := Scraps.hit(p, by, pt, n, m, v, w, w.has("edge") and not w.get("thin", false), axis if w.has("edge") else Vector3.ZERO)
		if p.b:
			sim.vpush(p.b, pt - p.b.p, (n * Wi.passes(m, p.m, v)).limit_length(p.m * 2.5))
		noise(f, 11.0, .25, null, pt)
		_punch(f, f, a.dir, weight)
		if did.pierced:
			f.bloody(.1 + did.depth)
		if did.severed:
			a.left *= .55
		else:
			f.halt(0.0)
		return
	var loc: Vector3 = p.b.to_l(pt)
	var h := t.strike_at(p, pt, w, m, v, loc.z, (p.b.q * Vector3.RIGHT).dot(n) > .2)
	h.edged = w.has("edge") and not w.get("thin", false) # a knife takes no limbs off
	var was := t.rag
	var j := n * Wi.passes(m, t.C.M, v, tl.force if blow else 0.0, a.frz)
	t.land(p, null, by, pt, n, m, v, h, {sharp = w.sharp > 0.0, by_hand = true, melee = true, j = j, cut = axis if w.has("edge") else Vector3.ZERO})
	noise(f, 11.0, .25, null, pt)
	Mind.struck(t, f, self)
	fire.brand(f, t, p, pt, e)
	if h.pierced or h.severed:
		f.bloody(.16 + h.depth * 1.6)
		if f.pos().distance_to(pt) < 1.9 * f.C.size:
			for n2 in ["chest", "belly", "head", "forearm_L", "forearm_R", "thigh_L", "thigh_R"]:
				if randf() < .12 + minf(.3, h.bleed * .6) + (.35 if h.severed else 0.0):
					f.stained(n2)
	t.carry(j, pt, was)
	if not t.rag:
		t.tv += Vector3(0, 0, -3.0 * weight) + t.right() * n.dot(t.right()) * 3.0 * weight
		if weight > .5 and t.kind == "man" and e > 90.0:
			t.stun = maxf(t.stun, .1 + .16 * weight)
	_punch(f, t, a.dir, weight)
	if weight > .4:
		sfx.play("thump", .3 * weight + .1, pt, 1.25 - .4 * weight)
	if h.has("piece") and not h.pierced:
		f.wear(e * .1, -n)
	if t.kind == "man" and t != me and f == me and not t.brain.get("dummy", false): # a dummy only takes it
		t.brain.foe = true
	if h.severed:
		a.left *= .55 # the blade goes on with what is left
		a.frz *= .6
		return
	if h.pierced and h.depth > .035 and not p.gone and p.b and f.arm != "" and a.k != "fist":
		# steel in flesh and bone is held fast. It has to be torn out again
		a.frz = clampf(({axe = .3, sword = .17, spear = .24, knife = .12, stick = .2}.get(a.k, .2) + h.depth * .9) * .7 / pow(f.str, .35), .08, .4)
		if not blow:
			return
		tl.pin = {part = p, l = p.tf.affine_inverse() * Transform3D(Basis(tl.q), tl.p)}
		a.grip = {t = t, p = p, l = p.tf.affine_inverse() * pt, at = pt, n = n, k = h.depth}
		f.halt(0.0)
	if not h.pierced:
		tl.push(pt, -v0 * 1.15 / (tl.give(pt, n) + 1.0 / t.C.M))
		if blow:
			f.halt(0.0)


## you feel a blow in your own arms: the view is thrown the way the weapon was going
func _punch(f: F, t: F, dir: Vector3, w: float) -> void:
	if f == me:
		shake = maxf(shake, .03 + .06 * w)
		punch_v += Vector2(-dir.x * 1.1, -dir.y * .9 - dir.z * .5) * (.35 + .9 * w)
	elif t == me:
		shake = maxf(shake, .05 + .08 * w)
		punch_v += Vector2(randf_range(-1, 1), randf_range(.2, 1)) * (.5 + 1.2 * w)


## the blade comes out again, and what it held back comes with it
func pull_out(f: F, q: Dictionary) -> void:
	var t: F = q.t
	if not t.on or q.p.gone or not q.p.node:
		return
	var at: Vector3 = q.p.tf * q.l
	var back := (f.pos() - t.pos()).normalized()
	sfx.play("tear", minf(1.0, .5 + q.k), at, 1.2)
	sfx.play("gush", minf(.3, .12 + q.k * .4), at, .9)
	fx.spray(at, int(14 + q.k * 160.0), 1.7, -q.n + Vector3(0, .25, 0))
	if not t.rag:
		t.root.v += back * Vector3(1, 0, 1) * .9
		t.tv += Vector3(0, 0, -2.5)
	elif q.p.b and q.p.b.im > 0.0:
		t.push(q.p, back * 26.0 + Vector3(0, 14, 0))
	f.tv += Vector3(0, 0, 2.5)
	if f == me:
		punch_v += Vector2(0, .5)


var _gibs: Array[S.Body] = []


## torn off pieces are real things. The oldest go when there are too many
func gib(b: S.Body) -> void:
	_gibs = _gibs.filter(func(x): return not x.gone)
	_gibs.append(b)
	while _gibs.size() > 45:
		var x: S.Body = _gibs.pop_front()
		if x.held:
			_gibs.append(x)
		else:
			drop_thing(x)


# ---------------------------------------------------------------- everything can break

func _hurt_part(l: M.Live, e: float, pt: Vector3, dir: Vector3, by: Dictionary, loud := true) -> String:
	if not mach.live.has(int(l.p.id)):
		return ""
	var c := Color.hex((R.MATS[l.p.get("mat", "Stone")].c << 8) | 255)
	var mt: String = l.p.get("mat", "Stone" if l.p.k == "stone" else "Oak")
	var n := M.name_of(l.p)
	var r := mach.harm(l, e, pt, dir, by)
	if r == "":
		return ""
	if l.stale and r == "hurt":
		_redraw(l)
	var v := minf(1.2, .45 + mach.bit)
	if mt == "Stone" or mt == "Iron":
		sfx.play("rock" if mt == "Stone" else "metal", v, pt)
	elif loud:
		_thump(l.p, v + .3, pt)
		if by.get("k", "") in ["axe", "sword", "knife", "spear"]:
			sfx.play("chop", v * .6, pt)
	if mt == "Stone" or mt == "Iron":
		fx.chips(pt, clampi(int(4 + mach.bit * 22), 4, 24), c, 2.4)
	else:
		# the heavier the blow, the more flies
		var big := clampf(sqrt(e * M.tool_k(by, l.p)) / 90.0, .1, 2.5)
		var n_ := int(4 + minf(1.0, mach.bit) * 12.0) + (int(8 + 16.0 * big) if r == "broke" else 0)
		fx.slivers(pt, n_, -dir * .5 if r == "hurt" else dir, 1.6 + big * 1.6, .06 + .07 * minf(1.5, big) * (1.6 if r == "broke" else 1.0), c)
		fx.dust(pt, 1 if r == "hurt" else 3 + int(big * 2.0), .1 + .14 * big)
	if r == "broke":
		sfx.play("rubble" if mt == "Stone" else ("irontear" if M.flat(l.p) else "snapchain") if mt == "Iron" else "snapwood", 1.2, pt)
		shake = maxf(shake, .1)
		say("The %s %s." % [n, "gives up" if mt == "Iron" and l.p.k == "gear" else "breaks"] if mach.heirs.is_empty() or not mach.heirs[0].p.has("gone") else "A hole in the %s." % n)
	elif mach.cracked:
		say("The %s %s." % [n, "buckles" if mt == "Iron" else "cracks"])
	return r


## a blow on wood: the bigger the piece, the deeper it sounds
func _thump(p: Dictionary, v: float, pt: Vector3) -> void:
	sfx.play("woodhit", minf(1.3, v), pt, clampf(1.35 - sqrt(M.mass_of(p)) / 45.0, .72, 1.3) * randf_range(.96, 1.04))


func _hit_thing(f: F, tl: Wi.Tool, l: M.Live, pt: Vector3, axis: Vector3) -> void:
	var a := f.act
	var v := tl.at(pt)
	var n := axis if a.dir.z > 0.0 or v.length() < .5 else v.normalized()
	var e := energy(tl, pt, v)
	if f == me and f.arm_p.get("mend", false):
		a.done.append(l)
		f.halt(.05)
		a.frz = .05
		tl.push(pt, -v * 1.2 / tl.give(pt, n))
		return _mends(l, pt)
	if l.p.get("what", "") == "half":
		a.done.append(l)
		f.halt(.05)
		return Scraps.chop(self, l, e, pt, n)
	tl.push(pt, -v * (1.0 if _wooden(l) else 1.3) / tl.give(pt, n))
	f.halt(.05 if a.k in ["axe", "sword", "knife", "spear"] and _wooden(l) else .1)
	# an edge bites into wood and has to be torn out again
	var weight := 0.0 if a.k == "fist" else clampf(a.W.kg / 1.5, .15, 1.2)
	a.frz = .16 + .06 * weight if a.k in ["axe", "sword", "knife", "spear"] and _wooden(l) else .05 + .04 * weight
	a.done.append(l)
	var by: Dictionary = f.arm_p if a.k != "fist" else {k = "fist"}
	var mt: String = l.p.get("mat", "Stone")
	_punch(f, f, a.dir, weight)
	f.wear(e * (.35 if mt in ["Stone", "Iron"] else .025), -n)
	if mt == "Stone" or mt == "Iron":
		sfx.play("rock" if mt == "Stone" else "metal", .7, pt, .85)
	else:
		_thump(l.p, .8, pt)
	if l.body:
		var b := M.near(l, pt)
		if b.im > 0.0:
			if b.sub and M.Iron.is_(l.p):
				M.Iron.shove(mach, l, b, pt, n, e)
			else:
				var kg := Wi.weight(tl, pt, n)
				Heft.at(sim, b, pt, n, v.length()).knock(sim, b, pt, kg, sqrt(2.0 * e / kg))
	if a.k == "torch" and f.arm_p.get("lit", false):
		fire.warm(pt, 1.0, .5)
		fire.look.burst(pt, 8)
	var how := _hurt_part(l, e, pt, n, by)
	if how == "broke": # one blow breaks one thing
		a.done.append_array(mach.heirs)
	if how == "" and f == me:
		hud.tip("The %s is far too strong for this" % M.name_of(l.p))
	elif f == me and l.dam < 1.0:
		hud.tip("The %s: %d%% broken" % [M.name_of(l.p), int(l.dam * 100)])


## the repair hammer lands. l: on what, or null when it hit the air where something is missing
func _mends(l: M.Live, pt: Vector3) -> void:
	var t := Mend.blow(self, l, pt, Mend.REACH if l else 4.0)
	if t == "":
		if l:
			sfx.play("metal", .25, pt, 1.4)
			hud.tip("Nothing is broken here")
		return
	sfx.play("metal", .6, pt, randf_range(1.1, 1.3))
	_thump({k = "beam", mat = "Oak", t = 14, a = [0, 0, 0], b = [1, 0, 0]}, .6, pt)
	fx.chips(pt, 8, Color(1, .8, .4), 2.6, true)
	hud.tip(t)


var _was_arm := {} ## what was in your hand before you took the repair hammer

## K: the repair hammer comes into your hand, and goes again
func mender() -> void:
	if me.dead or me.rag or not me.act.is_empty() or throwing:
		return
	if not hold.is_empty() or not cranking.is_empty():
		return hud.tip("Your hands are full")
	if me.arm_p.get("mend", false):
		me.give_arm(_was_arm.get("p", {}))
		me.arm_dam = _was_arm.get("dam", 0.0)
		if _was_arm.get("gore", 0.0) > 0.0:
			me.bloody(_was_arm.gore)
		_was_arm = {}
		return hud.tip("You put the repair hammer away")
	_was_arm = {p = me.arm_p, dam = me.arm_dam, gore = me.gore}
	me.give_arm(R.mender())
	hud.tip("Repair hammer: every blow mends what it hits, or the nearest broken thing")


## ropes, levers and pulleys are thin: your blade is checked against them separately
func _hit_lines(f: F, tl: Wi.Tool, a: Vector3, b: Vector3) -> bool:
	if f.arm_p.get("mend", false):
		return false
	var k: String = f.act.k
	for r in sim.ropes:
		if r.dead or r.open:
			continue
		for i in r.bodies.size() - 1:
			var p := r.bodies[i].to_w(r.locals[i])
			var q := r.bodies[i + 1].to_w(r.locals[i + 1])
			var st := S.seg_seg(a, b, p, q)
			if (a + (b - a) * st.x).distance_to(p + (q - p) * st.y) < .06:
				var e := energy(tl, a + (b - a) * st.x, tl.at(a + (b - a) * st.x))
				f.halt(.15)
				if not cut_line(r, e, {k = k}, p + (q - p) * st.y):
					hud.tip("%d%% through the %s" % [int(r.dam * 100), r.kind.to_lower()])
				return true
	for l in mach.live.values():
		if l.p.k in ["lever", "pulley", "plate"]:
			var c: Vector3 = l.node.position + (Vector3(0, .8, 0) if l.p.k == "lever" else Vector3.ZERO)
			var up := Vector3(0, .5, 0) if l.p.k == "lever" else Vector3.ZERO # a lever counts over its whole length
			var st := S.seg_seg(a, b, c - up, c + up)
			var near := a + (b - a) * st.x
			c += up * (st.y * 2.0 - 1.0)
			if near.distance_to(c) < .3 or (l.p.k == "plate" and absf(b.x - c.x) < .75 and absf(b.z - c.z) < .75 and b.y < c.y + .2):
				var e := energy(tl, near, tl.at(near))
				f.halt(.25)
				_knock(l, e, c, b - a, {k = k})
				if mach.live.has(int(l.p.id)) and l.dam > 0.0:
					hud.tip("The %s: %d%% broken" % [M.name_of(l.p), int(l.dam * 100)])
				return true
	return false


func cut_line(r: S.Rope, e: float, by: Dictionary, pt: Vector3) -> bool:
	var need: float = R.ROPES[r.kind].cut if R.ROPES.has(r.kind) else 950.0
	var k: String = by.get("k", "")
	var c := 7.0 if k in ["axe", "sword", "knife"] else 2.5 if k in ["spear", "shard"] or by.has("brk") else .08 if k == "fist" else 1.0
	r.dam += e * (c if r.kind == "Rope" else 1.5 if k == "axe" or k in R.IRONS else 1.0) / need
	fx.chips(pt, 5, Color(.75, .68, .5), 1.2)
	sfx.play("chop" if r.kind == "Rope" else "metal", .5, pt)
	if r.dam < 1.0:
		return false
	r.dead = true
	cut_rope(r)
	rope_goes(r, pt)
	say("The %s is cut." % r.kind.to_lower())
	return true


func _knock(l: M.Live, e: float, pt: Vector3, dir: Vector3, by: Dictionary) -> void:
	if l.p.k == "lever" and e > 35.0 or l.p.k == "plate" and e > 300.0:
		trip(l)
	_hurt_part(l, e, pt, dir.normalized(), by)


func trip(l: M.Live) -> void:
	if l.used:
		return
	l.used = true
	sfx.play("lever", .8, l.node.position)
	if l.p.k == "lever":
		var arm := l.node.get_node("arm")
		arm.create_tween().tween_property(arm, "rotation:z", -.6, .16)
	else:
		l.node.get_node("pad").position.y = .03
	if mach.release(l.p.col) == 0:
		hud.tip("Nothing is set to open with %s" % l.p.col)


func _plates(f: F) -> void:
	if f.rag:
		return
	for l in mach.live.values():
		if l.p.k == "plate" and not l.used:
			var d := f.pos() - M.v(l.p.a)
			if absf(d.x) < .9 and absf(d.z) < .9 and absf(d.y) < .6:
				trip(l)
				say("%s %s on the plate." % [f.it(), "step" if f == me else "steps"])


## hard knocks were written down while the solver ran, here they do their damage
func _impacts() -> void:
	var l := sim.hits
	sim.hits = []
	if not l.is_empty():
		l = _heavy(_once(l))
	for h in l:
		for k in 2:
			var x: S.Body = h.b if k == 0 else h.a
			var y: S.Body = h.a if k == 0 else h.b
			if x.part and x.part.loose and not x.held and not y.part:
				Scraps.knocked(x.part, y, h.pt, h.n * (1.0 if k == 0 else -1.0), h.v, h.e, h.kg[1 - k])
				continue
			if x.part or x.pt.is_empty() or x.gone or x.held or x.shy > sim.time or y.shy > sim.time or (x.grp >= 0 and x.grp == y.grp):
				continue
			var li: M.Live = mach.live.get(int(x.pt.get("id", -1)))
			if li and li.p.get("what", "") == "half":
				if h.e > 40.0:
					Scraps.chop(self, li, h.e, h.pt, h.n * (1.0 if k == 0 else -1.0))
				continue
			var by: Dictionary = y.pt
			if by.has("blade"):
				var edge := M.Blades.tool(y, h.pt, (h.va - h.vb) * (1.0 if k == 0 else -1.0))
				by = edge if edge else by
			var e: float = h.e
			if li and _wooden(li):
				_thump(li.p, .35 + sqrt(e) / 45.0, h.pt)
			if li and _hurt_part(li, e, h.pt, h.n * (1.0 if k == 0 else -1.0), by) == "broke" and not y.part and y.im > 0.0 and not y.gone:
				# only what it took to break it is gone: the whole machine goes on with the rest
				var d: Vector3 = h.n * (1.0 if k == 0 else -1.0)
				var on: float = ((h.vb if k == 0 else h.va) as Vector3).dot(d) + h.v * sqrt(clampf(1.0 - mach.took / (e * 1.4), 0.0, 1.0)) * .8
				var all := Heft.at(sim, y, h.pt, d, h.v)
				all.push(maxf(0.0, on - y.vel_at(h.pt - y.p).dot(d)) * all.whole)


var _met := {} ## two parts that just met: until when

## what bends has several pieces. When it falls flat, that is one blow and not five: the hardest counts
func _once(l: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	l.sort_custom(func(x, y): return x.e > y.e)
	for h in l:
		if h.a.sub or h.b.sub:
			var i := int(h.a.pt.get("id", -h.a.id))
			var k := int(h.b.pt.get("id", -h.b.id))
			var w := Vector2i(mini(i, k), maxi(i, k))
			if _met.get(w, 0.0) > sim.time:
				continue
			_met[w] = sim.time + .12
		out.append(h)
	if _met.size() > 200:
		_met.clear()
	return out


## The solver only knows the two pieces that met. Here all that is fastened behind them joins in, see heft.gd. What lands in several
## places at once shares its blow among them
func _heavy(l: Array[Dictionary]) -> Array[Dictionary]:
	var sum := {}
	for h in l:
		h.kg = [Heft.at(sim, h.a, h.pt, h.n, h.v).kg, Heft.at(sim, h.b, h.pt, h.n, h.v).kg]
		h.e = .5 * h.v * h.v * h.kg[0] * h.kg[1] / (h.kg[0] + h.kg[1])
		h.who = [h.a, h.b].filter(func(b): return b.im > 0.0).map(func(b): return Heft.lump(sim, b))
		for k in h.who:
			sum[k] = sum.get(k, 0.0) + h.e
	for h in l:
		h.e *= h.e / maxf(h.e, h.who.reduce(func(x, k): return maxf(x, sum[k]), 0.0))
	return l


func _fast_things(_dt: float) -> void:
	for b: S.Body in sim.bodies.duplicate():
		if b.im == 0.0 or b.root or b.held or not b.stick.is_empty() or b.part or b.v.length() < 4.5:
			continue
		var e := .5 * b.m * b.v.length_squared()
		if e < 20.0 or b.dam > sim.time:
			continue
		var r: float = b.cr[0] if b.cr.size() > 0 else .1
		var p := b.to_w(b.ca[0]) if b.ca.size() > 0 else b.p
		var q := b.to_w(b.cb[0]) if b.cb.size() > 0 else b.p
		for o in sim.ropes:
			if o.dead or o.open or o.bodies.has(b) or b.sub and o.bodies.any(func(x): return x.pt == b.pt):
				continue
			for i in o.bodies.size() - 1:
				var x := o.bodies[i].to_w(o.locals[i])
				var y := o.bodies[i + 1].to_w(o.locals[i + 1])
				var st := S.seg_seg(p, q, x, y)
				if (p + (q - p) * st.x).distance_to(x + (y - x) * st.y) < r + .05 + b.v.length() / 130.0:
					# a rope that flies along is not cut: the string of a bow and its arrow
					var with: Vector3 = o.bodies[i].vel_at(x - o.bodies[i].p).lerp(o.bodies[i + 1].vel_at(y - o.bodies[i + 1].p), st.y)
					var fast := (b.v - with).length()
					if fast < 4.5:
						break
					b.dam = sim.time + .2
					if not cut_line(o, .5 * Heft.at(sim, b, p + (q - p) * st.x, (b.v - with) / fast, fast).kg * fast * fast, b.pt, x + (y - x) * st.y):
						b.v *= .8
					break
		for l in mach.live.values():
			if l.p.k in ["lever", "pulley", "plate"]:
				var c: Vector3 = l.node.position + (Vector3(0, .6, 0) if l.p.k == "lever" else Vector3.ZERO)
				var st := S.seg_seg(p, q, c, c)
				if (p + (q - p) * st.x).distance_to(c) < r + .3:
					b.dam = sim.time + .25
					_knock(l, e, c, b.v, b.pt)
					break


# ---------------------------------------------------------------- you

func say_tip(t: String) -> void:
	hud.tip(t)


func _tired(x: float) -> void:
	me.st = maxf(0.0, me.st - x / pow(my_end, .8))


func _you(dt: float) -> void:
	if me.act.has("W") and me.arm_p.get("mend", false) and me.act.t > me.act.W.hit and me.act.done.is_empty(): # it hit nothing. Is something missing here?
		me.act.done.append(null)
		_mends(null, me.pos() + Vector3(0, 1.1, 0) + look_dir() * 1.2)
	me.vitals(dt)
	me.bleed_out(dt)
	if me.dead:
		me.step(dt, Vector3.ZERO)
		return
	me.st = minf(100.0, me.st + (15.0 if me.act.is_empty() and me.guard.is_empty() else 5.0) * dt)
	if me.st <= 0.0:
		spent = true
	elif me.st > 25.0:
		spent = false
	kick_t = maxf(0.0, kick_t - dt)
	if _kicks and me.kick < F.KICK * .66:
		if me.rag:
			_kicks = false
		else:
			_kick_lands()
	drag *= exp(-dt * 6.0)
	me.hold_r = null
	me.hold_l = null
	me.look = look_dir()
	var near := 99.0
	var near_any := 99.0
	for f in foes:
		if f.ready():
			var far: float = f.root.p.distance_to(me.root.p)
			near_any = minf(near_any, far)
			near = minf(near, far + (0.0 if f.brain.get("foe", true) else 2.6)) # you face a dummy only up close
	me.brain.near = near < 6.0
	var face := first or not me.act.is_empty() or guard_on or charge > 0.0 or near < 6.0 or not hold.is_empty() or push_on
	me.aim = aim_point()
	if guard_on and me.act.has("W") and me.act.frz <= 0.0 and me.act.t - me.act.W.hit > (me.act.W.dur - me.act.W.hit) * .25:
		me.act = {} # out of a blow straight into the guard
	_next_blow()
	if guard_on and me.act.is_empty() and me.stun <= 0.0 and me.arms() > 0:
		if me.guard.is_empty():
			me.guard = {x = guard_p.x, y = guard_p.y, t0 = sim.time}
		me.guard.x = guard_p.x
		me.guard.y = guard_p.y
		_tired(1.6 * dt)
	else:
		me.guard = {}
	var a := me.act
	if a.has("W") and (a.held or a.t < a.W.wind * .8):
		_steer(a)
	# walking
	var f3 := Vector3(-sin(yaw), 0, -cos(yaw))
	var r3 := Vector3(cos(yaw), 0, -sin(yaw))
	var go := (f3 * move.y + r3 * move.x).limit_length(1.0)
	var load_: float = hold.b.m if not hold.is_empty() else 0.0
	var fast := run_ and not duck_ and not spent and me.guard.is_empty() and not me.crawl and load_ < 36.0 and move.y > -.1
	if fast and go.length() > .1:
		_tired(11.0 * dt)
	var sp := 3.4 * (1.6 if fast else 1.0) * (.6 if spent else 1.0) * (1.0 - .45 * minf(1.0, load_ / 70.0)) * (1.0 - .3 * minf(1.0, me.worn_kg() / 70.0))
	sp *= me.weak * (1.0 - me.limpy) * (1.0 - .4 * me.hurt) * (.35 if me.flinch > 0.0 else 1.0) * (.65 if guard_on else .85 if a.has("W") else 1.0) * (.4 if me.stun > 0.0 else 1.0) * (1.0 - .2 * maxf(0.0, -move.y))
	me.duck = move_toward(me.duck, 1.0 if duck_ and not me.crawl and me.ground else 0.0, dt * 4.5)
	sp *= 1.0 - .5 * me.duck
	if pushes:
		sp = minf(sp, 1.9)
	pushes = false
	if me.y < -.3 and sim.hills and sim.pits.is_empty(): # wading
		sp *= .6
	if me.crawl:
		sp = .4 * me.arms() + .2
	if not hold.is_empty() and hold.how == "drag":
		sp *= .4
	go *= sp
	if a.has("W") and a.t > a.W.wind * .6 and a.t < a.W.hit and not a.held and near_any > (1.15 if me.arm in ["", "knife"] else 1.45) and near_any < 3.2: # into the blow
		go += me.fwd() * 1.9
	if face:
		var d := me.aim - me.root.p
		me.turn_to(atan2(-d.z, d.x) if Vector2(d.x, d.z).length() > .7 else yaw + PI / 2, 19.0, 15.0, dt)
	elif go.length() > .2:
		me.turn_to(atan2(-go.z, go.x), 10.0, 9.0, dt)
	else:
		me.turn_to(me.yaw, 10.0, 9.0, dt)
	if push_on:
		_shove(dt)
	if throwing:
		if me.rag or me.arms() == 0 or (me.shd.is_empty() if throw_off else hold.is_empty() and me.arm == "") or (not hold.is_empty() and hold.how == "drag"):
			throwing = false
			charge = 0.0
		elif hold.is_empty() or hold.t >= hold.need:
			charge = minf(1.0, charge + dt / .85)
	if throw_soon and not hold.is_empty() and hold.t >= hold.need:
		charge = maxf(charge, .45)
		throw_()
	_tuck(dt)
	if dig_on and hold.is_empty() and me.act.is_empty():
		fire.throw_earth(me, dt)
		go *= .3
	_crank(dt)
	if not cranking.is_empty():
		go = Vector3.ZERO
	me.step(dt, go)
	me.root.p = land.solid(me.root.p, .3)
	if me.rag:
		_let_go()
		guard_on = false
	else:
		_carry(dt)


func look_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


var aimed = null ## the body part in the middle of the screen


## what the middle of the screen points at
func aim_point() -> Vector3:
	aimed = null
	var o := cam.global_position
	var d := look_dir()
	var best := 14.0
	# from behind, only what lies beyond you counts
	var skip := 0.0 if first else maxf(0.0, (me.pos() + Vector3(0, 1.3, 0) - o).dot(d)) + .25
	for f in foes:
		if not f.on:
			continue
		for n in f.P:
			# what you carry is in front of your eyes, it is not what you aim at
			if f.P[n].b and not (f.P[n].loose and not hold.is_empty()) and not f.P[n].b.held:
				var t := S.ray(f.P[n].b, o, d, best, .03)
				if t > skip and t < best:
					best = t
					aimed = f.P[n]
	for b in sim.bodies:
		if not b.part and not b.held:
			var t := S.ray(b, o, d, best)
			if t > skip and t < best:
				best = t
				aimed = null
	if sim.hills:
		var t := skip
		while t < best:
			var q := o + d * t
			if q.y < sim.ground_at(q.x, q.z):
				best = t
				break
			t += .25
	elif d.y < -.01:
		best = minf(best, maxf(skip, -o.y / d.y))
	return o + d * best


func _pick_dir(k: String, stab: bool) -> Vector3:
	var w: Dictionary = me.gun()
	var d := drag
	if not w.cut or (stab and w.stab):
		return Vector3(0, 0, 1) if d.length() < 9.0 or d.y < -.72 * d.length() else F.dir_of(d.x / d.length(), d.y / d.length(), true)
	if d.length() < 9.0:
		var alt: bool = me.act.dir.x < 0.0 if me.act.has("W") else not me.brain.get("alt", false) # back the way it came
		me.brain.alt = alt
		return F.dir_of(.93 if alt else -.93, .38)
	return F.dir_of(d.x / d.length(), d.y / d.length())


## a drawn back weapon follows the mouse
func _steer(a: Dictionary) -> void:
	if drag.length() < 16.0:
		return
	var d := _pick_dir(a.k, a.dir.z > 0.0)
	if (d - a.dir).length() > .12:
		a.dir = d


## a click that came a little early is not lost: the blow follows as soon as the weapon is free
var want := {}


func _next_blow() -> void:
	if want.is_empty():
		return
	if me.act.has("grip") and me.act.frz > .09:
		me.act.frz = .09 # torn out in a hurry
	if sim.time > want.till or me.rag or not hold.is_empty():
		want = {}
	elif me.open() and me.stun <= 0.0:
		var q := want
		want = {}
		if drag.length() < 9.0:
			drag = q.drag
		attack(q.stab, q.held)


func attack(stab := false, held := false) -> void:
	if me.rag or me.dead or me.blend > 0.0 or me.crawl:
		return
	if me.stun > 0.0 or not me.open():
		want = {stab = stab, held = held, drag = drag, till = sim.time + .5}
		return
	if me.arms() == 0:
		return hud.tip("Your arms do not obey")
	if spent:
		return hud.tip("You are too tired to strike")
	if not hold.is_empty():
		return
	if tuck > 0.0:
		if me.arm == "" or not fire.belt.is_empty(): # the blow comes as soon as the weapon is out
			want = {stab = stab, held = held, drag = drag, till = sim.time + .5}
			return
		tuck = 0.0
	var k := me.arm if me.arm != "" else "fist"
	var d := _pick_dir(k, stab)
	var w: Dictionary = me.gun(d.z > 0.0)
	if not me.arm_p.get("mend", false): # it costs nothing yet
		_tired(w.cost)
	me.start_blow(k, d, w, (1.4 if me.rip > sim.time else 1.0) * (1.0 - .12 * minf(1.0, me.worn_kg() / 40.0)))
	me.act.held = held
	me.rip = 0.0


func let_fly() -> void:
	if not want.is_empty():
		want.held = false
	elif me and me.act.has("held"):
		me.act.held = false


func kick() -> void:
	if me.dead or me.rag or me.crawl or not me.act.is_empty() or spent or kick_t > 0.0:
		return
	kick_t = .9
	me.kick = F.KICK
	_kicks = true
	_tired(8.0)


var _kicks := false


## the foot arrives. It is a real blow: the leg, and behind it as much of the body as follows
const LEG := 32.0
const FOOT := 6.0


func _kick_lands() -> void:
	_kicks = false
	var f := me.fwd()
	var hip := me.pos() + Vector3(0, .9, 0)
	var best := {}
	for o in foes:
		var d := (o.root.p - me.root.p) * Vector3(1, 0, 1)
		if not o.on or d.length() > 1.3 + .5 * o.C.size or d.normalized().dot(f) < .55:
			continue
		var u: Vector3 = (o.P.belly.tf.origin + Vector3(0, .1, 0) - hip).normalized() if o.P.belly.b else f
		for n in o.P:
			var p = o.P[n]
			if p.b and not p.loose and not p.gone:
				var s := S.ray(p.b, hip, u, 1.22, .1)
				if s >= 0.0 and (best.is_empty() or s < best.s):
					best = {s = s, o = o, p = p, u = u}
	for b in sim.bodies:
		if b.part or b.held or b.ghost or not b.stick.is_empty() or b.p.distance_to(hip) > b.br + 1.3:
			continue
		for y in [0.0, -.35]:
			var s := S.ray(b, hip + Vector3(0, y, 0), f, 1.05, .1)
			if s >= 0.0 and (best.is_empty() or s < best.s):
				best = {s = s, b = b, u = f, y = y}
	if (best.is_empty() or best.has("o") and best.o.dead) and _kick_scrap(f) or best.is_empty():
		return
	var v: float = 5.0 * sqrt(me.str) * me.weak + maxf(0.0, me.root.v.dot(f))
	var at: Vector3 = hip + Vector3(0, best.get("y", 0.0), 0) + (best.u as Vector3) * best.s
	var other: float = best.o.C.M if best.has("o") else Heft.at(sim, best.b, at, f, v).kg
	var j := Wi.passes(LEG, other, v, 400.0 * me.str, .08)
	# what does not give way throws you back yourself
	me.root.v -= f * j / me.C.M * clampf((other - 84.0) / 1000.0, 0.0, .5)
	if best.has("b"):
		Heft.at(sim, best.b, at, f, v).knock(sim, best.b, at, LEG, v, 400.0 * me.str, .08)
		sfx.play("thump", .6, at)
		return
	var o: F = best.o
	var was := o.rag
	sfx.play("smack", .9, at)
	var h := o.strike_at(best.p, at, {R = .09, sharp = 0.0, hard = .35, blunt = 1.0, M = o.behind(best.p), tough = o.tough}, FOOT, v, 0.0)
	h.edged = false
	o.land(best.p, null, {k = "limb", name = "foot"}, at, best.u, FOOT, v, h, {by_hand = true, melee = true, j = (best.u as Vector3) * j})
	Mind.struck(o, me, self)
	if o.kind != "man":
		o.carry(best.u * j, at, was)
		return hud.tip("The troll does not even notice")
	o.guard = {}
	o.act = {}
	o.carry(best.u * j, at, was)
	if o.rag:
		return hud.tip("" if was else "Your kick takes him off his feet")
	o.tv += Vector3(0, 0, -6.0)
	o.stun = maxf(o.stun, .75)
	hud.tip("You kick him back. His guard is open")


## nobody in the way who still feels it: a head or an arm in front of your foot flies off
func _kick_scrap(f: Vector3) -> bool:
	var foot := me.pos() + f * .75 + Vector3(0, .15, 0)
	var best := {}
	for p in Scraps.near(self, foot, .35):
		var c := S.closest(p.b, foot)
		if c.d < .35 and (best.is_empty() or c.d < best.d):
			best = {d = c.d, p = p, at = c.at}
	if best.is_empty():
		return false
	var v: float = 5.0 * sqrt(me.str) * me.weak + maxf(0.0, me.root.v.dot(f))
	Scraps.hit(best.p, {k = "limb", name = "foot"}, best.at, f, FOOT, v, {R = .09, sharp = 0.0, hard = .35, blunt = 1.0, M = Scraps.behind(best.p), tough = best.p.who.tough})
	if best.p.b:
		sim.vpush(best.p.b, best.at - best.p.b.p, (f + Vector3(0, .4, 0)) * Wi.passes(LEG, best.p.m, v))
	return true


var struggle := 0.0 ## you twist in the troll's hand


func jump() -> void:
	if me.rag and foes.any(func(f): return f.holds == me):
		struggle += .13 * pow(me.str, .5) * (.5 + .25 * me.arms())
		_tired(2.0)
		return
	if me.dead or me.rag or me.crawl or not me.ground or spent:
		return
	me.vy = 5.1 * minf(1.7, pow(me.str, .22)) * (1.0 - .5 * minf(1.0, (hold.b.m if not hold.is_empty() else 0.0) / (60.0 * pow(me.str, 1.2))))
	me.ground = false
	_tired(7.0)


func bandage() -> void:
	if me.dead or me.rag or bands < 1 or me.bleed < .004:
		return hud.tip("No bandages left" if bands < 1 else "You are not bleeding")
	bands -= 1
	me.bleed *= .22
	me.pain = maxf(me.sore, me.pain - 8.0)
	me.stun = maxf(me.stun, .6)
	hud.tip("You bind the wound. %d left" % bands)


## a broken bone, two sticks and some cloth. A splinter of wood that lies about does it too
func splint() -> void:
	if me.dead or me.rag or me.stun > 0.0:
		return
	var p = me.to_splint()
	if not p:
		return hud.tip("Nothing that a splint would help")
	if me.arms() == 0 and p.leg:
		return hud.tip("You would need a hand for that")
	if splints > 0:
		splints -= 1
	else:
		var stick: S.Body = null
		for b in sim.bodies:
			if b.pt.get("k", "") in ["shard", "stick"] and not b.held and b.stick.is_empty() and b.im > 0.0 and b.p.distance_to(me.pos()) < 2.0 and b.br > .15 and b.br < 1.0:
				stick = b
		if not stick:
			return hud.tip("You need a splint, or a splinter of wood next to you")
		drop_thing(stick)
	me.splint(p)
	me._hurts(9.0)
	me.cry(1)
	me.stun = 1.6
	hud.tip("You bind your %s straight. It holds, but it is weak" % R.NAMES[R.base(p.n)])


## by a fire, when nobody is looking for you: hours go by, and the body mends a little
func sleep() -> void:
	if me.dead or me.rag or not me.ground:
		return
	if not fires.any(func(x): return x.distance_to(me.pos()) < 4.0) or not look.set_.fire:
		return hud.tip("You can only sleep by a fire")
	if foes.any(func(f): return Mind.alive(f) and not f.brain.get("dummy", false) and f.pos().distance_to(me.pos()) < (60.0 if f.brain.get("mood", "fight") in ["fight", "wary"] else 16.0)):
		return hud.tip("Not while they are so near")
	if me.bleed > .03:
		return hud.tip("You would bleed to death in your sleep. Bind the wound first")
	me.bleed = 0.0
	me.blood = minf(me.C.blood, me.blood + 1.6)
	me.sore *= .3
	me.pain = me.sore
	me.hurt = 0.0
	me.st = 100.0
	spent = false
	me.limpy *= .35
	for n in me.P:
		var p = me.P[n]
		p.dmg *= .6
		if p.splint:
			p.mend += 1
			if p.mend >= 2:
				me.unsplint(p)
				p.broke = false
				p.crk = 0
			elif p.leg:
				me.limpy = maxf(me.limpy, .28)
	for f in foes:
		if Mind.alive(f) and f.brain.has("home"):
			f.blood = minf(f.C.blood, f.blood + 1.6)
			f.sore *= .3
			f.pain = f.sore
			f.hurt = 0.0
			f.bleed = 0.0
			f.brain.mood = "calm"
			f.brain.know = 0.0
			f.brain.prey = null
			f.brain.broke = 0
			if not f.rag and f.pos().distance_to(me.pos()) > 25.0 and not f.brain.get("gone", false):
				f.root.p = f.brain.home.at
				f.y = f.brain.home.at.y
		elif f.crip:
			f.dead = true
	hud.sleep(look.sleep())


# ---------------------------------------------------------------- hands: take, carry, drag, throw

func _loose(b: S.Body) -> bool:
	if b.ghost or b.held:
		return false
	if b.part: # an arm with its hand still on it, or a whole corpse that you drag away
		var w: F = b.part.who
		return b.part.loose or (w != me and w.rag and (w.dead or w.crip))
	if b.pt.is_empty():
		return false
	if not b.stick.is_empty():
		return true
	if b.sub:
		return M.Flex.unheld(mach, b)
	return b.im > 0.0 and not sim.joints.any(func(j): return not j.dead and (j.a == b or j.b == b))


## everything of a body that hangs together with this piece
func _chain(b: S.Body) -> Array[S.Body]:
	var l: Array[S.Body] = [b]
	if not b.part:
		return l
	var i := 0
	while i < l.size():
		for j in sim.joints:
			if not j.dead and (j.a == l[i] or j.b == l[i]):
				var o: S.Body = j.b if j.a == l[i] else j.a
				if o.part and not l.has(o):
					l.append(o)
		i += 1
	return l


func reach() -> Dictionary:
	var p := me.pos() + me.fwd() * .5 + Vector3(0, .7, 0)
	var best := {}
	for b in sim.bodies:
		if (b.p - me.pos()).length() > b.br + 2.2 or not _loose(b):
			continue
		var c := S.closest(b, p)
		if c.d >= 1.1: # what lies at your heels is within reach too
			c = S.closest(b, me.pos() + Vector3(0, .6, 0))
		var look: float = (b.p - cam.global_position).normalized().dot(look_dir())
		if F.long_half(b) > 0.0: # of something long any end will do
			for e in [-.8, .8]:
				look = maxf(look, (b.to_w(Vector3(F.long_half(b) * e, 0, 0)) - cam.global_position).normalized().dot(look_dir()))
		var q: float = c.d + (1.0 - look) * 3.0 + (.5 if b.m > 60.0 else 0.0) - (0.0 if b.stick.is_empty() else 1.0) # a weapon that sticks somewhere comes first
		if b.part and not b.part.loose: # things before corpses, corpses before crumbs
			q += 1.2
		elif b.pt.k == "gore":
			q += .35
		if c.d < 1.1 and (best.is_empty() or q < best.q):
			best = {b = b, q = q, at = c.at}
	return best


## E: pull a lever, or take what is there
func use() -> void:
	if me.dead or me.rag:
		return
	for l in mach.live.values():
		if l.p.k == "lever" and not l.used and me.pos().distance_to(l.node.position) < 2.1:
			return trip(l)
	if me.arms() == 0:
		return hud.tip("Your arms do not obey")
	if not hold.is_empty():
		return _let_go()
	for c in chests:
		if not c.has("open") and me.pos().distance_to(c.at) < 1.7:
			return _open(c)
	var r := reach()
	if r.is_empty():
		return
	var b: S.Body = r.b
	if b.sub: # in your hands it is one stiff piece
		var l: M.Live = mach.live[int(b.pt.id)]
		M.Flex.stiffen(mach, l)
		b = l.body
	if b.pt.get("k", "") == "shield":
		var p := b.pt
		drop_thing(b)
		me.drop_shield()
		me.give_shield(p.kind, p.get("col", 0x7a2428))
		me.shd.dam = p.get("dam", 0.0)
		return hud.tip("You take the " + p.name)
	if R.ARMJ.has(b.pt.get("k", "")):
		var k: String = b.pt.get("name", b.pt.k)
		pluck(b)
		me.disarm()
		me.take(b)
		sfx.play("metal", .3, me.pos())
		return hud.tip("You take the " + k)
	if b.part:
		b.part.who.wake()
	var kg := 0.0
	for x in _chain(b):
		kg += x.m
	if kg > 175.0 * pow(me.str, 1.2):
		return hud.tip("%d kg. You cannot even drag this" % int(kg))
	pluck(b)
	var lift := 60.0 * pow(me.str, 1.2)
	var how := "drag" if kg > lift else "hands"
	var half := F.long_half(b)
	var long := half > 0.0
	var gp: Vector3 = b.to_l(r.at)
	if long:
		var e := Vector3(half, 0, 0)
		gp = e if b.to_w(e).distance_to(me.pos()) < b.to_w(-e).distance_to(me.pos()) else -e
	hold = {b = b, how = how, t = 0.0, need = .25 + 1.1 * kg / lift, long = long, gp = gp, max = kg / lift, kg = kg, chain = _chain(b), name = M.name_of(b.pt) if not b.pt.is_empty() else "corpse"}
	b.held = true
	if hold.max > HEAVY:
		me.cry(1, "heave")
	hud.tip("Too heavy to lift, %d kg. You drag it" % int(kg) if how == "drag" else "%d kg. Hold left click to throw" % maxi(1, int(kg)))


## from this part of what you can lift at all, you strain so that it is heard
const HEAVY := .35


func _let_go() -> void:
	if hold.is_empty():
		return
	hold.b.held = false
	hold.b.free_t = sim.time + .35
	if hold.max > HEAVY and hold.t > .4 and not me.dead and not me.rag:
		me.cry(1, "letgo")
	hold = {}
	charge = 0.0
	throw_soon = false


func _carry(dt: float) -> void:
	if hold.is_empty():
		return
	var b: S.Body = hold.b
	if b.gone or me.arms() == 0:
		return _let_go()
	if b.part and b.part.who:
		b.part.who.wake()
		for x in hold.chain: # what dangles from it does not beat your own legs
			x.free_t = sim.time + .4
	hold.t += dt
	var f := me.fwd()
	var s := me.right() * me.hand_side
	if hold.how == "drag":
		var g := b.to_w(hold.gp)
		var d := me.pos() - f * .1 + Vector3(0, .75, 0) - g
		if d.length() > 2.4:
			return _let_go()
		var q := g - b.p
		var j := (d * 7.0 - b.vel_at(q)) / maxf(1e-6, S.w_at(b, q, d.normalized())) * .5
		var strong := pow(me.str, 1.2)
		j = j.limit_length(175.0 * strong * 14.0 * .95 * dt)
		j.y = minf(j.y, 60.0 * strong * 14.0 * dt * 1.5)
		sim.vpush(b, q, j)
		_tired((13.0 if move.length() > .1 else 4.0) * dt)
		if move.length() > .1 and me.cry_t + 1.2 < sim.time: # every pull costs him
			me.cry(1, "heave")
		me.hold_r = g + s * .07
		me.hold_l = g - s * .07
	else:
		var r: float = b.cr[0] if b.cr.size() > 0 else .2
		var k: float = smoothstep(0.0, 1.0, minf(1.0, hold.t / hold.need))
		var up: float = 1.05 + .55 * charge
		var back := .2
		if first and not hold.long: # below your eyes and clear of them, so that you see where you throw
			up = 1.42 - r * .95 + .1 * charge
			back = .05
		var to := me.pos() + (f * (.3 - .25 * charge) + s * .28 if hold.long else f * (.3 + r) - f * back * charge) + Vector3(0, lerpf(r + .1, up, k), 0)
		var d := to - b.p
		if d.length() > 2.2 + r * 2.0:
			return _let_go()
		var c := d * (24.0 if k >= 1.0 else 14.0) + Vector3(me.root.v.x, 0, me.root.v.z) - b.v + Vector3(0, R.GRAV * dt, 0)
		b.v += c.limit_length((60.0 * pow(me.str, 1.2) * 14.0 * 2.4 + 500.0) * dt / b.m + R.GRAV * dt)
		if hold.long:
			var x := b.q * Vector3.RIGHT * (F.tip(b.pt) if F.tip(b.pt) != 0 else 1)
			b.w = b.w.lerp(x.cross(look_dir() if charge > 0.0 else f) * 9.0, minf(1.0, 4.0 / maxf(.6, b.br) * .2))
		else:
			b.w *= .8
		_tired((7.5 if move.length() > .1 else 3.0) * hold.max * hold.max * dt)
		me.hold_r = b.p - f * r * .3 + s * (.04 if hold.long else r * .9) - Vector3(0, r * .4, 0)
		me.hold_l = b.p + (f * .25 if hold.long else -s * r * .9 - f * r * .3) - Vector3(0, r * .4, 0)
	if me.st <= 0.0 and (hold.max > .35 or hold.how == "drag"):
		_let_go()
		return hud.tip("Your arms give out")


## the speed and direction that bring something from here to there, in an arc
func _arc(from: Vector3, goal: Vector3, v: float) -> Vector3:
	var d := goal - from
	if d.length() > 13.0:
		d = look_dir() * 30.0
	# the right height for this distance
	var flat := maxf(.05, Vector2(d.x, d.z).length())
	var q := pow(v, 4) - R.GRAV * (R.GRAV * flat * flat + 2.0 * d.y * v * v)
	var ang := .72 if q < 0.0 else atan((v * v - sqrt(q)) / (R.GRAV * flat))
	if d.length() > 25.0:
		ang = pitch + .06
	return Vector3(d.x, 0, d.z).normalized() * v * cos(ang) + Vector3(0, v * sin(ang), 0)


## the hand that carries the shield
func _off_ok() -> bool:
	return me.arm_ok("L" if me.hand_side > 0 else "R")


## the shield leaves the arm lying flat and spinning. A light one flies faster, a heavy one hits harder
func _throw_shield(c: float) -> void:
	throw_off = false
	if me.shd.is_empty() or not _off_ok():
		return
	var goal := aim_point()
	var b := me.drop_shield(true)
	b.p = me.pos() + Vector3(0, 1.35, 0) + me.fwd() * .5 - me.right() * .2 * me.hand_side
	b.v = _arc(b.p, goal, minf(70.0, sqrt(2.0 * 235.0 * pow(me.str, 1.25) / (b.m + .55))) * (.3 + .7 * c) * .95)
	var way := b.v.normalized()
	var up := (Vector3.UP - way * way.y).normalized()
	b.q = Basis(up, way, up.cross(way)).get_rotation_quaternion()
	b.w = up * -16.0 * me.hand_side
	b.damp = .5
	b.thrown = sim.time + 2.5
	b.free_t = sim.time + .4
	b.rest()
	sfx.play("w_throw", .8, me.pos())
	_tired(9.0)


# ---------------------------------------------------------------- the weapon at your side

var _belt_node: Node3D = null
var _belt_to: RemoteTransform3D = null


## where a weapon hangs: a spear on the back, axe and mace with the head up, a blade down at the other hip
func _belt_place(p: Dictionary) -> Array:
	var s: float = me.hand_side
	var L: float = p.b[0]
	if L > 1.2:
		return ["chest", Transform3D(F.frame3(Vector3(-.05, 1, .3 * s).normalized(), Vector3.RIGHT), Vector3(-.2, .02, 0))]
	var x := Vector3(-.45, -.88, -.06 * s).normalized()
	if p.k in ["axe", "mace", "hammer"]: # the head rests on the belt
		x = Vector3(.12, 1, 0).normalized()
		return ["belly", Transform3D(F.frame3(x, Vector3.LEFT), Vector3(.02, .1, -.23 * s) - x * (L * .5 - .06))]
	return ["belly", Transform3D(F.frame3(x, Vector3(0, 0, 1)), Vector3(.1, .08, -.23 * s) + x * (L * .5 - .14))]


## draws what hangs at your belt, and lets it follow your body
func show_belt() -> void:
	for n in [_belt_node, _belt_to]:
		if is_instance_valid(n):
			n.queue_free()
	_belt_node = null
	_belt_to = null
	if not me or fire.belt.is_empty():
		return
	var at := _belt_place(fire.belt.p)
	var on: Node3D = me.P[at[0]].node
	if not is_instance_valid(on):
		return
	_belt_node = Mo.part(fire.belt.p)
	world.add_child(_belt_node)
	_belt_to = RemoteTransform3D.new()
	_belt_to.update_scale = false
	_belt_to.transform = at[1]
	on.add_child(_belt_to)
	_belt_to.remote_path = _belt_to.get_path_to(_belt_node)


## R: puts the weapon away, or draws the one at your side. With one in the hand and one at the side they change places
func sheathe() -> void:
	if me.dead or me.rag or me.crawl or tuck > 0.0 or throwing or not me.act.is_empty():
		return
	if not hold.is_empty() or not cranking.is_empty():
		return hud.tip("Your hands are full")
	if not me.arm_ok("R" if me.hand_side > 0 else "L"):
		return hud.tip("Your arm does not obey")
	if fire.belt.is_empty() and me.arm in ["", "torch"]:
		return hud.tip("T puts the torch away" if me.arm == "torch" else "You have no weapon to draw")
	if me.arm == "torch":
		fire.draw_torch()
		fire.belt.kept = true
	tuck = .001


func _tuck(dt: float) -> void:
	if tuck <= 0.0:
		return
	if me.rag or me.crawl or me.arm == "torch" or not hold.is_empty() or not me.act.is_empty() or not me.arm_ok("R" if me.hand_side > 0 else "L"):
		tuck = 0.0
		return
	tuck += dt
	var old: Dictionary = fire.belt
	var p: Dictionary = old.p if not old.is_empty() else me.arm_p
	if not p.is_empty(): # the hand goes to where the grip hangs
		var at := _belt_place(p)
		me.hold_r = me.P[at[0]].tf * (at[1] * Vector3(-p.b[0] * .5 + .08, 0, 0))
	if tuck < (.7 if me.arm != "" and not old.is_empty() else .4):
		return
	tuck = 0.0
	fire.belt = {p = me.arm_p, dam = me.arm_dam, gore = me.gore, kept = true} if me.arm != "" else {}
	me.give_arm(old.get("p", ""))
	if not old.is_empty():
		me.arm_dam = old.dam
		if old.gore > 0.0:
			me.bloody(old.gore)
	sfx.play("leather" if old.is_empty() else "metal", .35, me.pos(), 1.2)


## throws what you carry, or the weapon in your hand
func throw_() -> void:
	throwing = false
	var c := charge
	charge = 0.0
	if me.dead or me.rag or me.arms() == 0:
		return
	if throw_off:
		return _throw_shield(c)
	var b: S.Body
	var goal := aim_point() # while you still hold it: afterwards it would be in the way of your own eyes
	var armed := hold.is_empty()
	var push := 1.0
	if armed:
		if me.arm == "":
			return
		b = me.disarm(true)
		me.lost = null
		# its point starts half a metre ahead of you, or a long one would begin behind somebody close
		b.p = me.pos() + Vector3(0, 1.72, 0) + me.fwd() * minf(.45, .5 - F.long_half(b)) + me.right() * .25 * me.hand_side
	else:
		if hold.how == "drag":
			return hud.tip("Too heavy to throw, you can only drag it")
		if hold.t < hold.need:
			throw_soon = true
			charge = c
			return
		b = hold.b
		push += 1.5 * minf(1.0, hold.max) # with something heavy the whole body pushes, not only the arm
		_let_go()
	b.damp = 1.6
	var k: String = b.pt.get("k", "limb")
	var v := minf(70.0, sqrt(2.0 * 235.0 * push * pow(me.str, 1.25) / (b.m + .55))) * (.3 + .7 * c) * (.85 if k in ["axe", "mace", "hammer"] else .75 if k in ["sword", "knife"] else 1.0)
	b.v = _arc(b.p, goal, v)
	var flat := maxf(.05, Vector2(b.v.x, b.v.z).length())
	var h := Vector3(b.v.x, 0, b.v.z).normalized()
	for x in _chain(b):
		x.v = b.v
		x.free_t = sim.time + .4
	b.w = Vector3.ZERO
	b.thrown = sim.time + 2.5
	b.fly = F.long_half(b) > 0.0
	var sg := F.tip(b.pt) if F.tip(b.pt) != 0 else 1
	b.free_t = sim.time + .4
	if k in ["axe", "mace", "hammer"]:
		var far := goal - b.p if goal.distance_to(b.p) <= 13.0 else look_dir() * 30.0
		var t := maxf(.1, (Vector2(far.x, far.z).length() - .3) / flat)
		var z := Vector3.UP.cross(h).normalized()
		b.q = Basis(Vector3.UP, h, Vector3.UP.cross(h)).get_rotation_quaternion()
		b.w = z * (1.0 if t < .2 else (TAU * maxf(1.0, roundf(t * 2.2)) + .15) / t)
		b.damp = .001
	elif b.fly:
		var way := b.v.normalized() * sg
		b.q = Quaternion(Vector3.RIGHT, way) if way.x > -.999 else Quaternion(Vector3.UP, PI)
	else:
		b.w = h.cross(Vector3.UP) * -4.0
	b.rest()
	sfx.play("w_throw", .7, b.p)
	me.tv += Vector3(0, 6.0 * me.hand_side, 4.0)
	_tired(6.0 + 12.0 * c)


## things in the air: a spear follows its point, and what is sharp sticks where it lands
func _fly() -> void:
	for b in sim.bodies:
		if not b.fly or b.held or not b.stick.is_empty():
			continue
		var n := maxf(.01, b.v.length())
		var w := b.v / n
		var spin: bool = b.pt.k in ["axe", "mace", "hammer", "crowbar"]
		var sharp := F.tip(b.pt)
		var a := b.q * Vector3.RIGHT * (sharp if sharp != 0 else 1)
		var g := sim.ground_at(b.p.x, b.p.z)
		var tip := b.p.y + (-.2 if spin else a.y * b.br)
		if b.thrown < sim.time - 2.0 or n < 3.0:
			b.fly = false
			b.damp = 1.6
			continue
		if tip < g + .05 and b.v.y < 0.0:
			b.fly = false
			b.damp = 1.6
			if (not spin and w.y < -.14 and sharp != 0) or (b.pt.k == "axe" and n > 8.0):
				if spin:
					b.q = Quaternion(Vector3.RIGHT, Vector3(w.x * .6, -.35, w.z * .6).normalized()) * Quaternion(Vector3.RIGHT, -PI / 2)
					b.p.y = g + .13
				else:
					b.p.y = g - a.y * b.br + a.y * .1
				b.stick = {im = b.im, ii = b.ii}
				b.im = 0.0
				b.ii = Vector3.ZERO
				b.v = Vector3.ZERO
				b.w = Vector3.ZERO
				sfx.play("thump", .5, b.p)
			continue
		if not spin:
			b.w = a.cross(w) * 25.0


## your arms make the force, but your feet have to hold it
var _shoved := {} ## when you last had your hands on whom


func _shove(dt: float) -> void:
	var f := me.fwd()
	var best := {}
	for y in [.45, .95, 1.35]:
		var p := me.pos() + f * .5 + Vector3(0, y, 0)
		for b in sim.bodies:
			if b.ghost or b.held or (b.part and b.part.who == me) or not b.stick.is_empty() or b.p.distance_to(p) > b.br + .5:
				continue
			var c := S.closest(b, p)
			if c.d < .34 and (best.is_empty() or c.d < best.d):
				best = {b = b, d = c.d, at = c.at}
	if best.is_empty():
		return
	pushes = true
	var b: S.Body = best.b
	var q: Vector3 = best.at - b.p
	var s := b.vel_at(q).dot(f)
	var force := minf(420.0 * me.str, .8 * 84.0 * R.GRAV * 1.6)
	if b.part and not b.part.who.dead:
		# the first shove comes with your whole weight, and with your speed if you ran at him
		var o: F = b.part.who
		var fresh: bool = sim.time - _shoved.get(o, -9.0) > .5
		_shoved[o] = sim.time
		if fresh and not o.rag:
			var v := maxf(0.0, (me.root.v - o.root.v).dot(f))
			var j := Wi.passes(me.C.M, o.C.M, v, 480.0 * me.str, .25)
			me.root.v -= f * me.C.M * o.C.M / (me.C.M + o.C.M) * v / me.C.M
			o.guard = {}
			o.stun = maxf(o.stun, .25)
			o.carry(f * j, best.at)
			Mind.struck(o, me, self)
			sfx.play("thump", clampf(j / 400.0, .3, 1.0), best.at)
			_tired(6.0)
			return
	_tired(9.0 * dt)
	me.hold_r = best.at + me.right() * .18
	me.hold_l = best.at - me.right() * .18
	if (b.im > 0.0 or b.root) and s < 1.9:
		sim.vpush(b, q, f * force * (1.0 - maxf(0.0, s) / 1.9) * dt)
	elif b.im == 0.0 and not b.root:
		hud.tip("It does not move")


func _crank(dt: float) -> void:
	if cranking.is_empty():
		return
	var l: M.Live = cranking.l
	var b := l.body
	if me.dead or me.rag or spent or not mach.live.has(int(l.p.id)) or not b.crank or Vector2(b.p.x - me.root.p.x, b.p.z - me.root.p.z).length() > 2.9:
		return crank_stop()
	var ld := 0.0
	var ws := mach.winds()
	for w in ws:
		if w.force > 0.0 and not w.r.dead and not w.r.open:
			ld = maxf(ld, w.r.load)
	cranking.avg += (ld - cranking.avg) * minf(1.0, dt * 4.0)
	if cranking.avg > .55:
		cranking.full = true
	elif cranking.avg < .35:
		cranking.full = false
	b.back = crank_back
	if crank_back:
		cranking.full = false
	b.drive = crank_back or not (cranking.full or ld > .8)
	# a smaller ratio turns faster. The force grows along, up to three times, or a heavy machine would never get up to speed
	b.ratio = cranking.ratio / crank_fast
	sim.hand = 450.0 * pow(me.str, .8) * crank_fast * minf(3.0, crank_fast)
	for r in sim.ropes:
		if r.soft > 0.0:
			for i in r.bodies.size():
				if r.drums[i] == 0 and r.bodies[i].im > 0.0:
					r.bodies[i].v *= exp(-2.2 * dt)
					r.bodies[i].w *= exp(-2.2 * dt)
	_tired(3.2 * dt)
	var turned := absf(b.th - cranking.th) / dt
	cranking.th = b.th
	cranking.still = cranking.still + dt if turned < 9.0 / cranking.ratio * .06 else 0.0
	cranking.click += turned * dt
	if cranking.click > .7 * crank_fast:
		cranking.click = 0.0
		sfx.play("lever", .22, b.p, 1.5)
	if cranking.still > .7 or cranking.full:
		var why := "Something holds it, it cannot turn" if mach.jammed(l.p.id) else "Too heavy to turn like this. A small gear that drives a big one gives more force" if mach.has_arms() else "Nothing turns" if not sim.ropes.is_empty() and ws.is_empty() or M.is_wheel(l.p) else "No rope is winding onto this"
		for w in ws:
			if w.force > 0.0 and not w.r.open and not w.r.dead:
				why = "The rope is as tight as it dares to go" if cranking.full else "Stuck: you pull with %d kg of force, it weighs %d kg" % [int(w.force / R.GRAV), int(w.load.m)]
				break
		hud.tip(why)
	var t := sim.time * (-9.0 if crank_back else 9.0)
	var at := l.node.position + Vector3(0, 0, 0)
	var hand := at + l.node.global_transform.basis * Vector3(cos(t) * .2, sin(t) * .2, .5)
	me.hold_r = hand
	me.hold_l = hand - me.right() * .15


func crank_start() -> void:
	if not cranking.is_empty() or me.dead or me.rag or not hold.is_empty():
		return
	var best := 2.4
	for l in mach.live.values():
		if l.p.k == "winch" or (l.p.k == "gear" and l.p.get("crank", false)):
			var d := Vector2(l.body.p.x - me.root.p.x, l.body.p.z - me.root.p.z).length()
			if d < best:
				best = d
				cranking = {l = l, avg = 0.0, full = false, th = l.body.th, still = 0.0, click = 0.0, ratio = l.body.ratio}
	if not cranking.is_empty():
		mach.rehook()


func crank_stop() -> void:
	if not cranking.is_empty() and cranking.l.body:
		cranking.l.body.drive = false
		cranking.l.body.back = false
		cranking.l.body.ratio = cranking.ratio
	cranking = {}


# ---------------------------------------------------------------- the noises of things

func _noises(dt: float) -> void:
	var n := 0
	for b in sim.bodies:
		if b.im == 0.0 or b.root or b.held or not b.stick.is_empty():
			_was.erase(b)
			continue
		var was = _was.get(b)
		_was[b] = b.v
		if was == null or n > 4 or (b.part and not b.part.loose) or b.sub and b.off != Vector3.ZERO:
			continue
		var dv: float = (b.v - was + Vector3(0, R.GRAV * dt, 0)).length()
		if dv < 1.2 or dv * b.m < 2.0:
			continue
		n += 1
		var v := clampf(.12 + dv * sqrt(minf(b.m, 900.0)) / 40.0, .1, 1.3)
		var k: String = b.pt.get("k", "")
		var mt: String = b.pt.get("mat", "Stone")
		if not k in ["limb", "gore"] and mt in ["Pine", "Oak", "Ironwood"]:
			_thump(b.pt, v, b.p)
		else:
			sfx.play("boneclack" if b.pt.get("what", "") in ["shell", "rib", "bone"] or b.part and b.part.who and b.part.who.bony else "body" if k == "limb" else "smack" if k == "gore" else "metal" if mt == "Iron" else "rock", v, b.p, clampf(1.3 - b.m / 700.0, .6, 1.2))
		if b.m > 60.0 and dv > 2.5:
			sfx.play("thump", v, b.p)
			shake = maxf(shake, minf(.12, dv * b.m / 60000.0))
	_creak -= dt
	if _creak < 0.0:
		_creak = .35
		for j in sim.joints:
			if j.fmax > 0.0 and j.load > .4 and (j.a.v.length() + j.b.v.length()) > .12 and randf() < .3:
				sfx.play("creak", minf(.7, j.load * .7), j.b.p, randf_range(.75, 1.2))
				break
	_strain_t -= dt
	if _strain_t < 0.0:
		_groan(STRAIN_EVERY - _strain_t)
		_giving(STRAIN_EVERY - _strain_t)
		_strain_t = STRAIN_EVERY


const STRAIN_EVERY := .07
const GROANS := 3 ## so many pieces of wood groan at once: those nearest to breaking
var _strain_t := 0.0


## Wood that carries more than half of what it can take groans while it gives way, louder and louder until it snaps. What
## holds still is silent again, but close to breaking it lets you know every few seconds
func _groan(dt: float) -> void:
	var l: Array[M.Live] = []
	for x: M.Live in mach.live.values():
		if not x.body or not x.p.get("mat", "") in M.Flex.WOODS:
			continue
		x.felt += (M.load_of(x) - x.felt) * .6 # one short blow is not strain
		x.used_to += (x.felt - x.used_to) * .07
		x.tense -= dt
		if x.felt < .45:
			continue
		if absf(x.felt - x.used_to) > .012 or M.solids(x).any(func(b): return b.v.length_squared() > .02):
			x.tense = maxf(x.tense, 1.0)
		elif x.felt > .8 and x.tense < 0.0 and randf() < dt / lerpf(8.0, 2.0, clampf(x.felt * 5.0 - 4.0, 0.0, 1.0)):
			x.tense = 2.6
		if x.tense > 0.0 and (x.felt > .5 or sfx.groaning().has(x)):
			l.append(x)
	l.sort_custom(func(a, b): return a.felt > b.felt)
	l = l.slice(0, GROANS)
	var ropes := _creaking(dt)
	for x in sfx.groaning():
		if not (ropes.has(x) if x is S.Rope else l.has(x)):
			sfx.hush(x, .35 if (not x.dead if x is S.Rope else mach.live.get(int(x.p.id)) == x) else .05) # it has snapped: the crack is louder
	for x in l:
		sfx.groan(x, "tension", lerpf(.25, 1.15, clampf((x.felt - .45) / .5, 0.0, 1.0)), M.Flex.tone(x.p) * randf_range(.96, 1.04), x.body.p)
	for r in ropes:
		var far: float = clampf((r.felt - .25) / .7, 0.0, 1.0)
		sfx.groan(r, "ropestrain", lerpf(.15, 1.0, far), rope_tone(r) * lerpf(.88, 1.25, far), _rope_mid(r), true)


## iron groans while it gives way, louder the faster it bends. It is silent as long as it holds
func _giving(dt: float) -> void:
	for x: M.Live in mach.live.values():
		x.tense -= dt if M.Iron.is_(x.p) else 0.0
		if x.gave < .012:
			continue
		if x.tense < 0.0 and x.body:
			x.tense = .55
			sfx.play("ironbend", clampf(.3 + x.gave * 2.2, .35, 1.1), x.gave_at, M.Flex.tone(x.p) * randf_range(.92, 1.06))
		x.gave = 0.0


const FRAY := [.68, .8, .89, .96] ## at these loads a strand of a rope gives way, each once


## Ropes that creak now, the tightest first. A rope creaks while its pull changes or what hangs on it moves, higher and louder the
## tighter it is. Near its end its strands pop one by one
func _creaking(dt: float) -> Array[S.Rope]:
	var l: Array[S.Rope] = []
	for r in sim.ropes:
		if r.dead or r.open or r.kind != "Rope":
			continue
		r.felt += (r.load - r.felt) * .6
		r.used_to += (r.felt - r.used_to) * .07
		r.tense -= dt
		if r.frayed < FRAY.size() and r.felt > FRAY[r.frayed]:
			r.frayed += 1
			sfx.play("ropestrand", .5 + .15 * r.frayed, _rope_mid(r), rope_tone(r) * randf_range(.92, 1.08))
			r.tense = maxf(r.tense, 1.5)
		if r.felt < .25:
			continue
		if absf(r.felt - r.used_to) > .012 or r.bodies.any(func(b): return b.im > 0.0 and b.v.length_squared() > .03):
			r.tense = maxf(r.tense, .8)
		elif r.felt > .8 and r.tense < 0.0 and randf() < dt / 4.0:
			r.tense = 2.2
		if r.tense > 0.0 and (r.felt > .3 or sfx.groaning().has(r)):
			l.append(r)
	l.sort_custom(func(a, b): return a.felt > b.felt)
	return l.slice(0, 2)


func _rope_mid(r: S.Rope) -> Vector3:
	return (r.bodies[0].to_w(r.locals[0]) + r.bodies[-1].to_w(r.locals[-1])) * .5


# ---------------------------------------------------------------- camera and keys

var _fps: Label
var _f_n := 0
var _f_t := 0.0
var _f_most := 0.0
var punch := Vector2.ZERO ## how far a blow has thrown your view aside
var punch_v := Vector2.ZERO


## pictures a second, and the slowest picture of the last half second: that one is what you feel as lag
func _count(dt: float) -> void:
	_f_n += 1
	_f_t += dt
	_f_most = maxf(_f_most, dt)
	if _f_t > .5:
		_fps.text = "%d fps, slowest %.0f ms" % [roundi(_f_n / _f_t), _f_most * 1000.0]
		_f_n = 0
		_f_t = 0.0
		_f_most = 0.0


var _tremble := 0.0


func _process(dt: float) -> void:
	_count(dt)
	if mode != "play" or not me:
		return
	var part_ := Engine.get_physics_interpolation_fraction() if is_physics_processing() else 1.0
	frame(part_)
	var here := me.between(part_)
	_tremble += dt
	var j := Vector3(sin(_tremble * 71.0), sin(_tremble * 83.0 + 1.3), sin(_tremble * 64.0 + 2.1)) * shake * .19
	var d := look_dir()
	if first and not me.dead:
		var h = me.P.head
		var at: Vector3 = h.node.position + Vector3(0, .04, 0) + Vector3(d.x, 0, d.z).normalized() * .08 if not h.gone else here + Vector3(0, .5, 0)
		cam.global_position = cam.global_position.lerp(at, 1.0 - exp(-dt * 60.0)) + j * .4
	else:
		var o := here + Vector3(0, 1.5 - .5 * me.duck if not me.rag and not me.crawl else .7, 0)
		var r := Vector3(cos(yaw), 0, -sin(yaw))
		o += r * .5
		var back := 2.5
		for b in sim.bodies:
			if not b.part and b.im == 0.0 and b.pt.get("k", "") in ["wall", "platform", "stairs"]:
				var t := S.ray(b, o, -d, back, .15)
				if t >= 0.0:
					back = minf(back, maxf(.4, t))
		var to := o - d * back
		to.y = maxf(to.y, sim.ground_at(to.x, to.z) + .2)
		cam.global_position = cam.global_position.lerp(to, 1.0 - exp(-dt * 26.0)) + j
	punch_v += (-punch * 260.0 - punch_v * 22.0) * minf(dt, .03)
	punch += punch_v * minf(dt, .03)
	d = d.rotated(Vector3.UP, punch.x).rotated(d.cross(Vector3.UP).normalized(), punch.y)
	cam.look_at(cam.global_position + d + j * .1, Vector3.UP.rotated(d.normalized(), punch.x * .6))
	var see := xray or slow > 0.0
	for f in foes + [me]:
		f.glass(see, dt)
	tint()
	for n in ["head", "chest", "belly", "upperarm_L", "upperarm_R"]:
		if not me.P[n].gone:
			me.P[n].node.visible = not first or me.dead


func _read_keys() -> void:
	var open := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var k := func(c: int) -> float: return 1.0 if open and Input.is_physical_key_pressed(c) else 0.0
	move = Vector2(k.call(KEY_D) - k.call(KEY_A), k.call(KEY_W) - k.call(KEY_S))
	run_ = k.call(KEY_SHIFT) > 0.0
	duck_ = k.call(KEY_CTRL) > 0.0
	push_on = k.call(KEY_C) > 0.0 and hold.is_empty() and me.act.is_empty()
	dig_on = k.call(KEY_Z) > 0.0
	crank_back = run_
	if k.call(KEY_F) > 0.0:
		crank_start()
	elif not cranking.is_empty():
		crank_stop()


func _unhandled_input(e: InputEvent) -> void:
	if mode != "play":
		return
	var free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if e is InputEventMouseMotion and not free:
		var by: Vector2 = e.relative
		if guard_on:
			# the mouse moves the shield. Only what goes past its reach turns you around
			var to := guard_p + Vector2(by.x, -by.y) / 190.0
			guard_p = to.limit_length(1.0)
			var over := (to - guard_p) * 190.0
			by = by * .15 + Vector2(over.x, -over.y) * .85
		yaw -= by.x * .0024
		pitch = clampf(pitch - by.y * .0024, -1.35, 1.2)
		drag = (drag + Vector2(e.relative.x, -e.relative.y)).limit_length(80.0)
	elif e is InputEventMouseButton and free:
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT and keys_on:
			hud.menu(false)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				if throwing or not hold.is_empty():
					throw_off = throw_off and throwing
					throwing = true
				else:
					attack(false, true)
			elif throwing and not hold.is_empty():
				throw_()
			else:
				let_fly()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if e.pressed and throwing:
				throwing = false
				charge = 0.0
				return
			guard_on = e.pressed
			guard_p = Vector2.ZERO
			want = {}
			if e.pressed and me.act.has("W") and me.act.t <= me.act.W.wind + .01:
				me.act = {}
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			attack(true)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			drag = Vector2(0, 60)
			attack()
	elif e is InputEventKey and not e.echo:
		var c: int = e.physical_keycode
		if c == KEY_G and not free:
			if e.pressed:
				if e.shift_pressed and (me.shd.is_empty() or not hold.is_empty() or not _off_ok()):
					return hud.tip("You have no shield" if me.shd.is_empty() else "Your hands are full" if not hold.is_empty() else "Your arm does not obey")
				throw_off = e.shift_pressed
				throwing = true
				charge = 0.0
			elif throwing:
				throw_()
			return
		if c == KEY_T and (not free or not e.pressed):
			return fire.key(e.pressed)
		if not e.pressed:
			return
		match c:
			KEY_ESCAPE:
				if hud.menu_open():
					hud.menu(false)
				else:
					stop()
			KEY_TAB: hud.menu(not hud.menu_open())
			KEY_E: use()
			KEY_Q: kick()
			KEY_SPACE: jump()
			KEY_H: bandage()
			KEY_J: splint()
			KEY_K: mender()
			KEY_N: sleep()
			KEY_B: eyes()
			KEY_L: look.put("lamp", not look.set_.lamp)
			KEY_X:
				if e.shift_pressed:
					me.drop_shield()
				else:
					me.disarm()
			KEY_V: see_loads(not xray)
			KEY_1: call_man()
			KEY_2: call_troll()
			KEY_3: call_man("", true)
			KEY_4: call_bones()
			KEY_5: call_goblins()
			KEY_R:
				if me.dead:
					stop()
					play()
				else:
					sheathe()


## through your own eyes, or from behind
func eyes() -> void:
	first = not first
	dress_me(gear)


func see_loads(on: bool) -> void:
	xray = on
	ed.loads_shown()
	hud.loads_shown()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		guard_on = false
		move = Vector2.ZERO
