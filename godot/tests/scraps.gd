extends SceneTree
## Corpses and torn off parts can be cut, crushed and chopped in two, with real swings.
## godot --headless --path . --script res://tests/scraps.gd -- [limbs] [skull] [loose] [kinds] [stone] [living] [places]
## Pictures (needs a window): godot --path . --script res://tests/scraps.gd -- pics <folder> [man goblin troll] [heads] [half] [blast] [grimy]

const F := preload("res://scripts/fighter.gd")
const S := preload("res://scripts/solver.gd")
const Scraps := preload("res://scripts/scraps.gd")
const DT := 1.0 / 60.0
var g
var bad := 0
var eye := Vector3.ZERO
var to := Vector3.ZERO


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func ticks(n: int) -> void:
	for i in n:
		g.tick(DT)


func fresh() -> void:
	g.stop()
	g.ed.load_named("Empty ground")
	g.play()
	g.slow_on = false
	g.my_end = 99.0
	g.me.will = 50.0
	g.me.root.p = Vector3(0, 0, 6)


## a dead man, goblin, troll or skeleton that lies still
func corpse(k := "man") -> F:
	fresh()
	var f: F = g.call_man("vagrant", true) if k == "man" else g.call_troll() if k == "troll" else g.call_bones() if k == "bones" else g.call_goblins()[0]
	for o in g.foes.duplicate():
		if o != f:
			o.remove()
			g.foes.erase(o)
	for s in f.worn.keys():
		f.strip(s)
	f.brain.foe = false
	f.root.p = Vector3.ZERO
	ticks(5)
	if k == "bones":
		F.Bones.die(f, "It falls apart.")
	else:
		f.dead = true
		f.mute = true
		f.limp(Vector3.ZERO)
	ticks(90)
	return f


## you walk up to it and swing until it is done, or so many times. Gives back how many blows it took
func swing(arm: String, at: Callable, done: Callable, most := 12, want = null) -> int:
	g.me.give_arm(arm)
	for i in most:
		if done.call():
			return i
		var p: Vector3 = at.call()
		var side: Vector3 = ((p - g.foes[0].P.belly.tf.origin) * Vector3(1, 0, 1)).normalized()
		# from a side where you can see it
		for k in 9:
			g.me.root.p = Vector3(p.x, 0, p.z) + side.rotated(Vector3.UP, [0.0, .7, -.7, 1.4, -1.4, 2.1, -2.1, 2.8, -2.8][(i + k) % 9]) * .95
			look(p)
			g.aim_point()
			if want == null or g.aimed == want:
				break
		g.me.root.v = Vector3.ZERO
		g.me.st = 100.0
		for t in 58:
			look(at.call())
			if t == 12:
				g.drag = Vector2(0, 60)
				g.attack()
			g.tick(DT)
	return most if done.call() else 99


func seen(p) -> bool:
	for k in 8:
		var at: Vector3 = p.tf.origin
		g.me.root.p = Vector3(at.x, 0, at.z) + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * .95
		look(at)
		g.aim_point()
		if g.aimed == p:
			return true
	return false


func look(p: Vector3) -> void:
	var e: Vector3 = g.me.pos() + Vector3(0, 1.6, 0)
	var d := p - e
	g.yaw = atan2(-d.x, -d.z)
	g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	g.cam.global_position = e


## clear of the corpse, or it may roll under it, where nobody can hit it
func apart(l: Array, by: Vector3) -> void:
	for p in l:
		p.b.p += by


func halves() -> Array:
	return g.sim.bodies.filter(func(b): return b.pt.get("what", "") == "half")


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	create_timer(55.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	seed(5)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	if a.size() > 1 and a[0] == "pics":
		await _pics(a[1], a.slice(2))
	else:
		for t in ["limbs", "skull", "loose", "kinds", "stone", "living", "places"]:
			if a.is_empty() or a.has(t):
				call("_" + t)
	print("bad: ", bad)
	quit(1 if bad else 0)


func _limbs() -> void:
	for b in F.Builds.KINDS:
		_limbs_of(b)


func _limbs_of(build: String) -> void:
	print("%s body:" % (build if build else "first"))
	F.Builds.only = build
	var f := corpse()
	F.Builds.only = "any"
	var p = f.P.shin_L
	var n := swing("axe", func(): return p.tf.origin, func(): return p.loose, 12, p)
	ok("axe takes the shin off a corpse", p.loose, "%d blows" % n)
	# one that does not lie under the body
	for k in ["forearm_R", "forearm_L", "shin_R", "upperarm_R", "upperarm_L"]:
		p = f.P[k]
		if seen(p):
			break
	n = swing("mace", func(): return p.tf.origin if not p.gone else Vector3.ZERO, func(): return p.smashed >= 9, 12, p)
	ok("mace crushes the %s of a corpse" % p.n, p.smashed >= 9, "%d blows" % n)


func _skull() -> void:
	var f := corpse()
	var p = f.P.head
	var n := swing("mace", func(): return p.tf.origin, func(): return p.gone, 20, p)
	ok("mace bursts the head of a corpse", p.gone, "%d blows" % n)


func _loose() -> void:
	for b in F.Builds.KINDS:
		_loose_of(b)


func _loose_of(build: String) -> void:
	print("%s body:" % (build if build else "first"))
	F.Builds.only = build
	var f := corpse()
	F.Builds.only = "any"
	f.wake()
	f.sever("upperarm_L", Vector3(0, 1, 0))
	f.sever("head", Vector3(0, 1, 0))
	var up = f.P.upperarm_L
	var fore = f.P.forearm_L
	apart([up, fore], Vector3(2.5, 0, 0))
	apart([f.P.head], Vector3(-2.5, 0, 0))
	ticks(90)
	var n := swing("axe", func(): return fore.tf.origin, func(): return not fore.j2, 12, fore)
	ok("a torn off arm comes apart at the elbow", not fore.j2, "%d blows" % n)
	n = swing("axe", func(): return up.tf.origin, func(): return up.gone, 12, up)
	ok("the upper arm is cut in two", up.gone and halves().size() == 2, "%d blows, %d halves" % [n, halves().size()])
	var was := halves().size()
	if was:
		var b: S.Body = halves()[0]
		n = swing("axe", func(): return b.p, func(): return b.gone)
		ok("and half of it into bits", b.gone, "%d blows" % n)
	var hd = f.P.head
	n = swing("mace", func(): return hd.tf.origin, func(): return hd.smashed >= 9)
	ok("a torn off head bursts", hd.smashed >= 9 and not hd.gone, "%d blows" % n)
	n = swing("mace", func(): return hd.tf.origin, func(): return hd.gone, 16)
	ok("and then nothing is left of it", hd.gone, "%d blows" % n)


func _kinds() -> void:
	for k in ["goblin", "bones", "troll"]:
		var f := corpse(k)
		if k != "bones":
			f.wake()
			f.sever("forearm_L", Vector3(0, 1, 0))
			apart([f.P.forearm_L], Vector3(3.5, 0, 0))
			ticks(90)
		var p = f.P.forearm_L
		g.me.str = 4.0 if k == "troll" else 1.0
		var n := swing("axe", func(): return p.tf.origin, func(): return p.gone, 9, p)
		ok("%s: the forearm on the ground is destroyed" % k, p.gone, "%d blows, %d halves" % [n, halves().size()])
		if k == "troll":
			var q = f.P.head
			Scraps.burst(f.P.shin_L, Vector3.DOWN, "stone") if f.P.shin_L.loose else f.burst(f.P.shin_L, Vector3.DOWN, "stone")
			f.burst(q, Vector3.DOWN, "stone")
			ticks(60)
			ok("troll: its head breaks open", q.smashed >= 9 and q.caved.size() == 1)


func _stone() -> void:
	var f := corpse()
	f.wake()
	f.sever("head", Vector3(0, 1, 0))
	ticks(90)
	var p = f.P.head
	var b: S.Body = g.make_loose({k = "stone", size = 60.0, mat = "Stone"}, p.b.p + Vector3(0, 3.5, 0))
	b.v = Vector3(0, -3, 0)
	ticks(90)
	ok("a big stone that falls on a loose head leaves nothing of it", p.gone, "dmg %.1f pulp %.2f, stone %d kg" % [p.dmg, p.pulp, b.m])
	f = corpse()
	f.wake()
	f.sever("head", Vector3(0, 1, 0))
	ticks(90)
	p = f.P.head
	var was: Vector3 = p.b.p
	g.me.root.p = Vector3(was.x - .8, 0, was.z)
	g.me.yaw = 0.0
	ticks(20)
	g.kick()
	ticks(90)
	ok("a kick sends a loose head away", p.b and p.b.p.distance_to(was) > 1.0, "%.1f m" % (p.b.p.distance_to(was) if p.b else -1.0))


## nothing of this may change what the living can take
func _living() -> void:
	fresh()
	var f: F = g.call_man("vagrant", true)
	f.root.p = Vector3.ZERO
	f.will = 500.0
	ticks(10)
	for i in 6:
		var p = f.P.thigh_L
		var w := {R = .05, sharp = 0.0, hard = .9, blunt = 1.0, M = f.C.M, tough = f.tough}
		var h := f.strike_at(p, p.b.p, w, 3.0, 18.0, 0.0)
		f.land(p, null, {k = "mace", name = "mace"}, p.b.p, Vector3.RIGHT, 3.0, 18.0, h, {by_hand = true, melee = true})
	ok("blows do not add up on the living", f.P.thigh_L.smashed < 9 and f.P.thigh_L.pulp == 0.0)


## a head breaks where it was hit, never twice the same, and a great force takes it off whole
func _places() -> void:
	var was := []
	for q in [["face", Vector3(1, 0, 0)], ["back", Vector3(-1, .2, 0)], ["side", Vector3(0, .1, 1)], ["top", Vector3(0, 1, 0)], ["top", Vector3(0, 1, 0)]]:
		fresh()
		var f: F = g.call_man("vagrant", true)
		for k in f.worn.keys(): # a helmet would take the edge off it
			f.strip(k)
		f.root.p = Vector3.ZERO
		ticks(5)
		var p = f.P.head
		var n: Vector3 = -(p.tf.basis * q[1]).normalized()
		var w := {R = .05, sharp = 0.0, hard = .9, blunt = 1.0, M = f.C.M, tough = f.tough}
		var pt: Vector3 = p.tf * (q[1] * p.h)
		var h := f.strike_at(p, pt, w, 10.0, 15.0, 0.0)
		f.land(p, null, {k = "mace", name = "mace"}, pt, n, 10.0, 15.0, h, {by_hand = true, melee = true})
		ticks(60)
		var o: Dictionary = p.caved[0] if p.caved.size() else {u = Vector3.ZERO, r = 0.0}
		ok("%s: the hole is there" % q[0], f.dead and not p.gone and o.u.dot(q[1].normalized()) > .75, "%.0f J, %.2f, radius %.3f" % [h.E0, o.u.dot(q[1].normalized()), o.r])
		was.append(o)
	ok("two blows on the top look different", was[3].u.angle_to(was[4].u) > .02 and absf(was[3].r - was[4].r) > .0005)
	fresh()
	var f: F = g.call_man("vagrant", true)
	f.brain.foe = false
	f.root.p = Vector3.ZERO
	ticks(5)
	var b: S.Body = g.make_loose({k = "stone", size = 90.0, mat = "Stone"}, Vector3(f.P.head.tf.origin.x, 5.0, f.P.head.tf.origin.z))
	b.v = Vector3(0, -4, 0)
	ticks(90)
	ok("a giant stone on his head leaves nothing of it", f.dead and f.P.head.gone, "%.0f kg" % b.m)


# ---------------------------------------------------------------- pictures

func shot(file: String, from: Vector3, at: Vector3) -> void:
	g.hud.visible = false
	g.set_process(true)
	await process_frame
	for i in 3:
		await process_frame
		g.set_process(false)
		g.frame(1.0)
		g.cam.global_position = from
		g.cam.look_at(at)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(file)


## twelve heads on one sheet: where they were hit, and how hard
func _heads(dir: String, k: String) -> void:
	var all := [[Vector3(0, 1, 0), 1.0], [Vector3(0, 1, 0), 2.5], [Vector3(-1, .2, 0), 1.0], [Vector3(-.8, .5, .3), 2.5],
		[Vector3(0, .2, 1), 1.0], [Vector3(.2, .3, -1), 2.5], [Vector3(.3, .5, 1), 1.5], [Vector3(.8, .8, 0), 1.0],
		[Vector3(1, 0, 0), 1.0], [Vector3(1, 0, .3), 2.5], [Vector3(.9, -.5, 0), 1.0], [Vector3(.5, -.4, .9), 1.5]]
	var took := 0.0
	var sheet := Image.create(1600, 900, false, Image.FORMAT_RGB8)
	for i in all.size():
		var f := corpse(k)
		f.wake()
		f.sever("head", Vector3.ZERO)
		var p = f.P.head
		p.b.p = Vector3(0, 3.0, 0)
		p.b.q = Quaternion.IDENTITY
		p.tf = Transform3D(Basis.IDENTITY, p.b.p)
		var d: Vector3 = all[i][0].normalized()
		var t := Time.get_ticks_usec()
		Scraps.burst(p, -d, "stone", p.b.p + d * p.h, all[i][1])
		took = maxf(took, (Time.get_ticks_usec() - t) / 1000.0) if i else 0.0
		if i == 3: # and once more from the other side
			Scraps.burst(p, Vector3(0, 0, 1), "stone", p.b.p - Vector3(0, 0, p.h.z), 1.0)
		g.fx.clear()
		for b in g.sim.bodies.duplicate():
			if b.pt.get("k", "") == "gore":
				g.drop_thing(b)
		p.b.v = Vector3.ZERO
		var cam: Vector3 = (d + Vector3(.25, .25, .45)).normalized() * p.h.y * 4.6
		await shot(dir + "/one.png", p.b.p + cam, p.b.p)
		var im := Image.load_from_file(dir + "/one.png")
		im.convert(Image.FORMAT_RGB8)
		im = im.get_region(Rect2i(im.get_width() / 2 - im.get_height() / 3, im.get_height() / 4, im.get_height() * 2 / 3, im.get_height() / 2))
		im.resize(400, 300)
		sheet.blit_rect(im, Rect2i(0, 0, 400, 300), Vector2i(i % 4 * 400, i / 4 * 300))
	sheet.save_png("%s/heads_%s.png" % [dir, k])
	print("%s: a break takes at most %.0f ms" % [k, took])


func _pics(dir: String, names: Array) -> void:
	g.look.set_.strike = false
	if "grimy" in names:
		if not g.look.set_.grim:
			g.look.swap()
		g.look.set_.strike = false
		g.look.changed(true)
	else:
		for k in ["outline", "hatch", "drain", "lens"]:
			g.look.set_[k] = false
		g.look.set_.pixels = 1
		g.look.set_.hour = "Bright day"
		g.look.set_.sky = "Clear"
		g.look.changed(true)
	if "blast" in names:
		for i in 2:
			fresh()
			var f: F = g.call_man("vagrant", true)
			f.brain.foe = false
			f.root.p = Vector3.ZERO
			ticks(20)
			var p = f.P.head
			var at: Vector3 = p.tf.origin
			f.burst(p, (p.tf.basis * Vector3(-1, -.3, .5)).normalized() if i else Vector3.DOWN, "stone", null, 1.6 if i else 9.0)
			ticks(40 if i else 7)
			await shot("%s/%s.png" % [dir, "face" if i else "blast"], at + f.fwd() * (1.1 if i else 2.2) + Vector3(.3, .2, .6), p.tf.origin if i else at)
	for k in ["man", "goblin", "troll"]:
		if "heads" in names and k in names:
			await _heads(dir, k)
			continue
		if not k in names:
			continue
		var f := corpse(k)
		var z: float = f.C.size
		f.wake()
		var p = f.P.head
		var t := Time.get_ticks_usec()
		f.burst(p, Vector3(.6, 0, .4).normalized(), "stone")
		print(k, " burst takes ms ", (Time.get_ticks_usec() - t) / 1000.0)
		ticks(100)
		g.fx.clear()
		var at: Vector3 = p.tf.origin
		var out: Vector3 = f.P.chest.tf.basis.y
		await shot("%s/%s_a.png" % [dir, k], at + (out * .45 + Vector3(0, .3, 0)) * z, at)
		await shot("%s/%s_b.png" % [dir, k], at + (Vector3(0, .5, 0) + out * .15 + f.P.chest.tf.basis.z * .1) * z, at)
	if "half" in names:
		var f := corpse()
		f.wake()
		f.sever("head", Vector3(-.5, 1, 0))
		f.sever("thigh_L", Vector3(.5, 1, 0))
		f.sever("shin_L", Vector3(.5, 1, 0))
		Scraps.split(f.P.shin_L, Vector3.UP)
		ticks(90)
		var at: Vector3 = f.P.head.tf.origin
		Scraps.halve(f.P.head, at, Vector3.DOWN, f.P.head.tf.basis.y)
		var at2: Vector3 = f.P.thigh_L.tf.origin
		Scraps.halve(f.P.thigh_L, at2, Vector3.DOWN, Vector3.RIGHT)
		ticks(90)
		var h := halves()
		await shot(dir + "/half_head.png", (h[0].p + h[1].p) * .5 + Vector3(.1, .6, .35), (h[0].p + h[1].p) * .5)
		await shot(dir + "/half_leg.png", (h[2].p + h[3].p) * .5 + Vector3(.1, .7, .45), (h[2].p + h[3].p) * .5)
