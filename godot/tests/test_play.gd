extends SceneTree
## Plays the game without a window: builds, pulls levers, fights. Prints what happened.
## Run: godot --headless --path godot --script res://tests/test_play.gd

const F := preload("res://scripts/fighter.gd")
const M := preload("res://scripts/machine.gd")
const R := preload("res://scripts/rules.gd")
const S := preload("res://scripts/solver.gd")
var g
var bad := 0
var dt := 1.0 / 60.0


func _initialize() -> void:
	seed(5)
	F.Builds.only = "" # the numbers below were measured on the first body
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	seed(5)
	var only := OS.get_cmdline_user_args()
	for t in ["build", "shape", "gears", "break", "blocks", "aim", "throw", "rocks", "stick", "maim", "dummy", "flow", "carve", "drops", "machines", "falls", "fights", "speed"]:
		if only.is_empty() or only.has(t):
			print("\n== ", t)
			call("_" + t)
	print("\n%s" % ("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad))
	quit(mini(1, bad))


func check(ok: bool, t: String) -> void:
	print("  ", "ok     " if ok else "WRONG  ", t)
	if not ok:
		bad += 1


func ticks(s: float, f := Callable()) -> void:
	for i in int(s * 60.0):
		if f.is_valid():
			f.call()
		g.tick(dt)


## stands you at a place, looking at a point
func stand(at: Vector3, to: Vector3) -> void:
	g.me.root.p = at
	g.me.y = at.y
	look(to)


func look(to: Vector3) -> void:
	var d: Vector3 = to - (g.me.pos() + Vector3(0, 1.5, 0))
	g.yaw = atan2(-d.x, -d.z)
	g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	g.cam.global_position = g.me.pos() + Vector3(0, 1.5, 0) - g.look_dir() * .01


func _build() -> void:
	var e = g.ed
	e.load_named("Empty ground")
	e.opt.beam.t = 24
	e.opt.beam.t2 = 24
	for x in [-2.0, 2.0]:
		e.make("beam", Vector3(x, 0, 0), Vector3(x, 4, 0))
	var top: Dictionary = e.make("beam", Vector3(-2.2, 3.9, 0), Vector3(2.2, 3.9, 0))
	check(g.mach.links.size() == 2, "a beam laid on two posts is nailed to both by itself (%d nails)" % g.mach.links.size())
	e.opt.log.t = 34
	e.opt.log.sharp = 90
	var ram: Dictionary = e.make("log", Vector3(0, 1.4, -1.5), Vector3(0, 1.4, 1.5))
	e.opt.rope.kind = "Chain"
	for z in [-1.0, 1.0]:
		e.make_rope("rope", [{p = top.id, at = [0, 3.9, 0]}, {p = ram.id, at = [0, 1.4, z]}])
	check(g.mach.live_links.size() == 4, "the log hangs on two chains")
	print("  strength test says: ", e.test())
	g.play()
	ticks(3.0)
	var b = g.mach.body_of(ram.id)
	check(absf(b.p.y - 1.4) < .1, "the log hangs still at %.2f m" % b.p.y)
	g.sim.vpush(b, Vector3.ZERO, Vector3(0, 0, 900))
	var most := 0.0
	for i in 120:
		g.tick(dt)
		most = maxf(most, absf(b.p.z))
	check(most > .4, "pushed, it swings %.2f m" % most)
	g.stop()
	check(g.mach.parts.size() == 4 and g.mach.links.size() == 4, "back in building, the plan is as it was")
	var n0: int = g.mach.parts.size()
	e.turn(int(ram.id), Vector3.UP, .5)
	e.copy(int(ram.id))
	e.remove(int(ram.id))
	e.back(e.undo, e.redo)
	e.back(e.undo, e.redo)
	check(g.mach.parts.size() == n0, "turn, copy, remove and undo work")
	e.make("platform", Vector3(-6, 2.4, -6), Vector3(-3, 2.4, -3))
	check(g.mach.parts.size() == n0 + 5, "a platform gets its four legs")
	var w: Dictionary = e.make("winch", Vector3(5, 0, 0))
	e.opt.rope.kind = "Rope"
	e.opt.stone.size = 45
	e.make("stone", Vector3(5, .25, 3))
	var st: Dictionary = g.mach.parts[-1]
	var beam_: Dictionary = e.make("beam", Vector3(5, 0, 5), Vector3(5, 4, 5))
	var arm_: Dictionary = e.make("beam", Vector3(5, 3.8, 5.2), Vector3(5, 3.8, 2.6))
	var pu: Dictionary = e.make_pulley(int(arm_.id), Vector3(5, 3.6, 3))
	e.make_rope("rope", [{p = st.id, at = [5, .5, 3]}, {p = pu.id, at = pu.a}, {p = w.id, at = [5, .9, 0]}])
	g.play()
	stand(Vector3(5, 0, -1.2), Vector3(5, 1, 0))
	ticks(.3)
	g.crank_start()
	check(not g.cranking.is_empty(), "you can reach the crank of the winch")
	ticks(9.0)
	var sb = g.mach.body_of(st.id)
	check(sb.p.y > 1.2, "turning it for 9 s lifts a %d kg stone to %.1f m" % [int(sb.m), sb.p.y])
	g.crank_stop()
	var y0: float = sb.p.y
	ticks(1.5)
	check(absf(sb.p.y - y0) < .15, "let go, the ratchet holds it")
	g.crank_start()
	g.crank_back = true
	var fast := 0.0
	for i in 90:
		g.tick(1.0 / 60.0)
		fast = maxf(fast, -sb.v.y)
	g.crank_stop()
	g.crank_back = false
	var y1: float = sb.p.y
	ticks(1.5)
	check(y1 < y0 - .3 and fast < 2.0 and absf(sb.p.y - y1) < .15, "turned back it comes down slowly, from %.1f to %.1f m, %.1f m/s at most, and holds again" % [y0, y1, fast])
	g.stop()


## moving, turning, resizing: what is nailed on follows
func _shape() -> void:
	var e = g.ed
	var m = g.mach
	e.load_named("Empty ground")
	e.opt.beam.t = 24
	e.opt.beam.t2 = 24
	var l: Dictionary = e.make("beam", Vector3(-2, 0, 0), Vector3(-2, 3, 0))
	e.make("beam", Vector3(2, 0, 0), Vector3(2, 3, 0))
	var top: Dictionary = e.make("beam", Vector3(-2.2, 3, 0), Vector3(2.2, 3, 0))
	var id := int(top.id)
	var was: Array = m.parts.duplicate(true)
	e.Sh.settle(m, e.Sh.move_set(m, [id], Vector3(0, 1, 0)), was)
	e.commit()
	check(absf(m.part(id).a[1] - 4.0) < .01 and absf(m.part(l.id).b[1] - 4.0) < .06 and absf(m.part(l.id).a[1]) < .01, "moved up 1 m, the posts below stretch along: %.2f" % m.part(l.id).b[1])
	check(m.links.size() == 2, "and stay nailed to it")
	e.back(e.undo, e.redo)
	check(absf(m.part(id).a[1] - 3.0) < .01, "undo puts it back")
	for k in ["beam", "log", "stone", "platform", "wall", "stairs", "pit", "gear"]:
		var p: Dictionary = e.make(k, Vector3(6, 2.4 if k == "platform" else 0.0 if k != "log" else 1.0, 0), Vector3(9, 2.4 if k == "platform" else 1.0 if k in ["log", "beam"] else 0.0, 2)) if k != "gear" else e.make_gear(Vector3(2, 2, 4), Vector3(0, 0, -1))
		var hs: Array = e.Sh.handles(p) if not p.is_empty() else []
		var good := 0
		for h in hs:
			var a := str(p)
			var q := p.duplicate(true)
			h.f.call(q, h.fine if h.fine > 0.0 else .3)
			good += int(str(q) != a)
		check(good == hs.size() and good > 0, "%s: %d cubes, all change its size" % [k, hs.size()])
	e.turn(id, Vector3.UP, PI / 2)
	check(absf(m.part(id).a[2] - m.part(id).b[2]) > 4.0, "a quarter turn puts the beam across")


## turns a crank for some seconds, says how far the stone went up
func _lift(teeth: Array, stone: float) -> float:
	var e = g.ed
	g.stop()
	e.load_named("Empty ground")
	e.opt.wall.h = 4.0
	e.opt.wall.th = .3
	e.make("wall", Vector3(-3, 0, 0), Vector3(3, 0, 0))
	e.opt.gear.face = "auto"
	e.opt.gear.mat = "Iron"
	var x := -1.5
	var last := 0.0
	var made := []
	for i in teeth.size():
		e.opt.gear.teeth = teeth[i]
		e.opt.gear.crank = i == 0
		x += (last + teeth[i]) * .014 if i > 0 else 0.0
		made.append(e.make_gear(Vector3(x, 1.4, 5), Vector3(0, 0, -1)))
		last = teeth[i]
	e.opt.gear.crank = false
	var drum: Dictionary = made[-1]
	if made.any(func(p): return p.is_empty()):
		return -1.0
	var at: Vector3 = M.drum_at(drum)
	e.opt.beam.t = 30
	e.opt.beam.t2 = 30
	var arm: Dictionary = e.make("beam", Vector3(at.x, 3.8, 0), Vector3(at.x, 3.8, 2.4))
	var pu: Dictionary = e.make_pulley(int(arm.id), Vector3(at.x, 3.6, 2.0))
	e.opt.stone.size = stone
	var st: Dictionary = e.make("stone", Vector3(at.x, 0, 2.0))
	e.opt.rope.kind = "Chain"
	e.make_rope("rope", [{p = st.id, at = [at.x, stone / 100.0, 2.0]}, {p = pu.id, at = pu.a}, {p = drum.id, at = M.arr(at)}])
	g.play()
	stand(Vector3(made[0].a[0], 0, 1.3), Vector3(made[0].a[0], 1, 0))
	ticks(.4)
	g.crank_start()
	if g.cranking.is_empty():
		return -2.0
	var b = g.mach.body_of(st.id)
	var y0: float = b.p.y
	ticks(12.0)
	g.crank_stop()
	return b.p.y - y0


func _gears() -> void:
	var e = g.ed
	e.load_named("Empty ground")
	e.make("wall", Vector3(-3, 0, 0), Vector3(3, 0, 0))
	e.opt.gear.teeth = 24
	var a: Dictionary = e.make_gear(Vector3(0, 1.2, 5), Vector3(0, 0, -1))
	e.opt.gear.teeth = 10
	var b: Dictionary = e.make_gear(Vector3(0, 1.2, 5), Vector3(0, 0, -1))
	check(not b.is_empty() and b.get("shaft") == a.id and b.a[2] > a.a[2], "a 10-tooth gear stacks on the axle of a 24-tooth gear")
	e.opt.gear.teeth = 40
	var c: Dictionary = e.make_gear(Vector3(.32, 1.2, 5), Vector3(0, 0, -1))
	check(not c.is_empty() and e.Sh.meshes(a, c) > 1.0, "pointing beside it, a 40-tooth gear meshes with it")
	var same := _lift([12, 12], 60.0)
	var more := _lift([12, 48], 60.0)
	print("  a 60 cm stone of 290 kg: 1:1 lifts it %.2f m, 1:4 lifts it %.2f m, 1:1 lifts a 30 cm stone %.2f m" % [same, more, _lift([12, 12], 30.0)])
	check(same < .1 and more > .3, "a big gear on a small crank lifts what two equal gears cannot")


## everything you can build can be broken, by blows and by things flying into it
func _break() -> void:
	g.stop()
	g.ed.load_ready("Swinging log")
	g.play()
	for r in g.sim.ropes.duplicate():
		g.cut_rope(r)
		r.dead = true
	ticks(3.0)
	g.frame(1.0)
	check(g._ropes.size() == g.strands.size(), "cut chains are drawn once each (%d ends, %d drawn)" % [g.strands.size(), g._ropes.size()])
	ticks(12.0)
	var still: int = g.strands.filter(func(s): return s.rest > 20).size()
	print("  after 15 s %d of %d ends hang still" % [still, g.strands.size()])
	for way in ["axe", "stone"]:
		for k in ["beam", "log", "stone", "platform", "wall", "stairs", "gear", "winch", "pulley", "lever", "plate", "Rope", "Chain", "spring"]:
			g.stop()
			var e = g.ed
			e.load_named("Empty ground")
			for o in ["beam", "log"]:
				e.opt[o].t = 16
			e.opt.beam.t2 = 16
			e.opt.log.dig = true
			e.opt.stone.size = 60
			e.opt.wall.h = 2.0
			e.opt.wall.th = .1
			e.opt.gear.teeth = 24
			e.opt.gear.mat = "Oak"
			e.opt.platform.legs = true
			var p := {}
			var aim := Vector3(0, 1.2, 0)
			match k:
				"beam", "log": p = e.make(k, Vector3(0, 0, 0), Vector3(0, 2.6, 0))
				"stone":
					p = e.make(k, Vector3.ZERO)
					aim.y = .35
				"platform":
					p = e.make(k, Vector3(-.8, 1.2, -.8), Vector3(.8, 1.2, .8))
				"wall": p = e.make(k, Vector3(0, 0, -1.5), Vector3(0, 0, 1.5))
				"stairs":
					p = e.make(k, Vector3(0, 0, 0), Vector3(2.4, 0, 0))
					aim = Vector3(.35, .25, 0)
				"gear", "pulley":
					var w: Dictionary = e.make("beam", Vector3(0, 0, 0), Vector3(0, 2.6, 0))
					p = e.make_gear(Vector3(-4, 1.2, 0), Vector3.RIGHT) if k == "gear" else e.make_pulley(int(w.id), Vector3(-.15, 1.2, 0))
					aim = M.v(p.a)
				"winch", "lever", "plate":
					p = e.make(k, Vector3.ZERO)
					aim.y = {winch = .5, lever = .8, plate = .1}[k]
				_:
					var w: Dictionary = e.make("beam", Vector3(0, 0, 1.2), Vector3(0, 2.8, 1.2))
					var x: Dictionary = e.make("beam", Vector3(0, 2.6, 1.3), Vector3(0, 2.6, -1))
					e.opt.rope.kind = k
					e.make_rope("spring" if k == "spring" else "rope", [{p = x.id, at = [0, 2.5, 0]}, {p = 0, at = [0, 0, 0]}])
			g.play()
			g.me.will = 20.0
			var gone := func() -> bool: return g.sim.ropes.all(func(r): return r.dead) if p.is_empty() else not g.mach.live.has(int(p.id))
			var n := 0
			g.me.give_shield("")
			if way == "axe":
				g.me.str = 3.0
				g.me.give_arm("mace" if k == "stone" else "axe") # an axe only scratches stone
				while not gone.call() and n < 40:
					n += 1
					g.me.st = 100.0
					var lb = null if p.is_empty() else g.mach.body_of(p.id)
					if k in ["stone", "log"] and lb: # it rolls away from your blows
						aim = lb.p
					stand(Vector3(aim.x - (.75 if aim.y > .6 else .85), 0, aim.z), aim)
					ticks(.1, func(): look(aim))
					g.drag = Vector2(-60 if p.is_empty() else 60, 0) if aim.y > .6 else Vector2(0, 60) # a rope hangs beside a post
					g.me.arm_dam = 0.0 # stone would blunt and break the axe first
					g.attack()
					ticks(1.1, func(): look(aim))
			else:
				stand(Vector3(-8, 0, 6), aim)
				while not gone.call() and n < 12:
					n += 1
					if k == "stone":
						aim = g.mach.body_of(p.id).p
					var b = g.make_loose({k = "stone", size = 45.0}, Vector3(aim.x - 1.5, maxf(aim.y, .25), aim.z))
					b.shy = 0.0
					b.v = Vector3(13, 1.0 if k != "plate" else -1.0, 0)
					ticks(.8)
					g.sim.drop(b)
			check(gone.call(), "%s breaks after %d %s" % [k, n, "blows of %s (strength 3)" % g.me.arm if way == "axe" else "hits by a flying stone"])
			var nan: bool = g.sim.bodies.any(func(b): return not b.p.is_finite())
			if nan:
				check(false, k + " went mad")
	g.stop()


func _fresh(n := "Empty ground") -> void:
	g.stop()
	g.ed.load_named(n)
	g.play()
	g.me.will = 1.0


## what is in the way of the blow stops it, and only that. A shield or blade held elsewhere does not
func _blocks() -> void:
	for sh in ["round", ""]:
		var good := 0
		var open := 0
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(.7, .7), Vector2(-.7, .7)]:
			for same in [true, false]:
				_fresh()
				var me = g.me
				g.dress_me("none")
				me.give_shield(sh)
				me.give_arm("sword" if sh == "" else "")
				stand(Vector3.ZERO, Vector3(3, 1.2, 0))
				var f = g.call_man("raider")
				for s in f.worn.keys():
					f.strip(s)
				f.give_shield("")
				f.give_arm("sword")
				f.brain.foe = false
				f.root.p = Vector3(1.6, 0, 0)
				f.yaw = PI
				g.guard_on = same or sh != ""
				var v: Vector3 = F.dir_of(d.x, d.y)
				for i in 65:
					look(f.pos() + Vector3(0, 1.3, 0))
					f.aim = me.P.chest.tf.origin if d.y < .9 else me.P.head.tf.origin
					g.guard_p = me.cover(f.aim, f.right() * v.x + Vector3(0, v.y, 0)) if same else Vector2(0, -1)
					if i == 20:
						f.start_blow("sword", v, R.WEAPONS.sword)
					g.tick(dt)
				g.guard_on = false
				var hit: bool = me.P.values().any(func(p): return p.dmg > 0.0)
				good += int(same and not hit)
				open += int(not same and hit)
		check(good >= (5 if sh else 3), "%s in the way stopped %d of 5 cuts" % ["a shield" if sh else "a sword", good])
		check(open >= 3, "%s %d of 5 cuts landed" % ["with the shield held low" if sh else "without a guard", open])


## you hit what you point at
func _aim() -> void:
	for t in ["head", "chest", "thigh_L", "thigh_R", "upperarm_L", "upperarm_R"]:
		var right := 0
		var any := 0
		var other := {}
		for i in 6:
			_fresh()
			var f = g.call_man("vagrant", true)
			for s in f.worn.keys():
				f.strip(s)
			stand(Vector3.ZERO, Vector3(1.4, 1.2, 0))
			f.root.p = Vector3(1.45, 0, 0)
			f.yaw = PI
			g.me.give_arm(["sword", "spear"][i % 2])
			g.tick(dt)
			g.attack(true)
			for k in 50:
				if k < 20:
					look(f.P[t].tf.origin)
				g.tick(dt)
			var hurt: Array = f.P.values().filter(func(p): return p.dmg > 0.0).map(func(p): return p.n)
			any += int(not hurt.is_empty())
			right += int(hurt.has(t))
			for x in hurt:
				if x != t:
					other[x] = true
		# he moves while you strike, so now and then the other leg takes it
		check(right >= 3 and any == 6, "thrust at the %s: %d of 6 hit it, %d hit something %s" % [R.label(t), right, any, other.keys()])


func _throw() -> void:
	for k in ["spear", "axe", "knife"]:
		var n := 0
		var stuck := 0
		var full := 0
		for i in 6:
			_fresh()
			g.me.give_shield("")
			var f = g.call_man("vagrant", true)
			stand(Vector3.ZERO, Vector3(7, 1.2, 0))
			f.root.p = Vector3(7, 0, 0)
			f.yaw = PI
			g.me.give_arm(k)
			ticks(.2)
			look(f.P.chest.tf.origin)
			g.throwing = true
			ticks(1.0, func(): look(f.P.chest.tf.origin))
			full += int(g.charge > .99)
			g.throw_()
			ticks(1.5)
			n += int(f.P.values().any(func(p): return p.dmg > 0.0))
			stuck += int(g.sim.bodies.any(func(b): return b.stick.has("part")))
		check(n >= 4, "a %s thrown over 7 m hit %d of 6 times, stuck %d times" % [k, n, stuck])
		check(full == 6, "holding G charges the %s" % k)
	# a beam and a log snapped in two: carried and thrown, the splinters go first
	for k in ["beam", "log", "shard"]:
		for sg in ["hi", "lo"]:
			var n := 0
			var deep := 0
			for i in 4:
				_fresh()
				var f = g.call_man("vagrant", true)
				for s in f.worn.keys():
					f.strip(s)
				# a heavy beam flies only as far as your strength allows
				var far: float = [2.4, 6.0][i % 2]
				g.me.str = [1.15, 4.0][i % 2]
				stand(Vector3.ZERO, Vector3(far, 1.2, 0))
				f.root.p = Vector3(far, 0, 0)
				f.yaw = PI
				var brk := {ax = 0, lo = null, hi = null}
				brk[sg] = 5.0
				var p := {k = k, mat = "Oak", t = 12, a = [0, 0, 0], b = [1.4, 0, 0], brk = brk}
				if k == "shard":
					p.box = Vector3(.45, .035, .06)
					p.kg = 3.0
				var b = g.make_loose(p, Vector3(.8, .3, 0))
				ticks(.4)
				g.use()
				check(g.hold.get("b") == b, "") if g.hold.get("b") != b else null
				g.throwing = true
				ticks(2.2, func(): look(f.P.chest.tf.origin))
				g.throw_()
				ticks(1.2)
				n += int(f.P.values().any(func(q): return q.dmg > 0.0))
				deep += int(f.bleed > 0.0 or f.dead)
			check(n >= 3 and deep >= 3, "a broken %s thrown 2.4 m and, when strong, 6 m, splinters at the %s end: hit %d of 4, pierced %d" % [k, sg, n, deep])
	for s in [1.0, 20.0]:
		_fresh()
		g.me.str = s
		stand(Vector3.ZERO, Vector3(20, 3, 0))
		var b = g.make_loose({k = "stone", size = 80.0}, Vector3(1.0, .45, 0))
		ticks(.4)
		g.use()
		var how: String = g.hold.get("how", "nothing")
		g.throwing = true
		ticks(3.0, func(): look(Vector3(20, 6, 0)))
		g.throw_()
		ticks(2.5)
		print("  strength %d with a %d kg stone: %s, it ends %.1f m away" % [s, int(b.m), how, Vector2(b.p.x, b.p.z).length()])
		if s > 1.0:
			check(b.p.x > 5.0, "super strength throws it")


## big stones thrown in first person and from behind: they have to fly where you look
func _rocks() -> void:
	for eyes in [true, false]:
		for size in [35.0, 60.0, 90.0, 110.0]:
			var l := []
			var worst := 99.0
			for up in [-.15, 0.0, .3]:
				for early in [false, true]: # let go before it is fully lifted
					_fresh()
					if g.first != eyes:
						g.eyes()
					g.me.str = 20.0
					stand(Vector3.ZERO, Vector3(20, 1.5, 0))
					var b = g.make_loose({k = "stone", size = size}, Vector3(.6 + size / 200.0, size / 200.0, 0))
					ticks(.3)
					g.use()
					var f := func():
						g.pitch = up
						g._process(dt)
					if not early:
						ticks(1.6, f)
					g.throwing = true
					ticks(.1 if early else 1.0, f)
					g.throw_()
					var k := 0
					while not g.hold.is_empty() and k < 120: # it goes off as soon as it is up
						k += 1
						ticks(.02, f)
					ticks(.5, f)
					var far: float = b.p.x
					l.append("%.1f" % far)
					worst = minf(worst, far)
			check(worst > (2.5 if size < 80.0 else 1.8), "%s, stone of %d cm: half a second later it is %s m away" % ["first person" if eyes else "from behind", size, ", ".join(l)])
	if g.first:
		g.eyes()


## thrown weapons stay in wood, damage it, ride along with it and can be pulled out
func _stick() -> void:
	for k in ["spear", "axe", "knife", "sword", "mace"]:
		for what in ["beam", "wall", "log", "swing"]:
			var n := 0
			var dam := 0.0
			for i in 3:
				g.stop()
				g.ed.load_named("Empty ground")
				g.ed.opt.beam.mat = "Oak"
				g.ed.opt.beam.t = 30
				g.ed.opt.beam.t2 = 30
				g.ed.opt.log.t = 40
				g.ed.opt.log.dig = true
				g.ed.opt.wall.th = .16
				var p: Dictionary
				if what == "swing":
					var top: Dictionary = g.ed.make("beam", Vector3(4, 4, -2), Vector3(4, 4, 2))
					for z in [-1.9, 1.9]:
						g.ed.make("beam", Vector3(4, 0, z), Vector3(4, 4, z))
					p = g.ed.make("log", Vector3(4, 1.4, -1), Vector3(4, 1.4, 1))
					g.ed.opt.rope.kind = "Chain"
					for z in [-.7, .7]:
						g.ed.make_rope("rope", [{p = top.id, at = [4, 4, z]}, {p = p.id, at = [4, 1.4, z]}])
				else:
					p = g.ed.make(what, Vector3(4, 0, -1.5 if what == "wall" else 0), Vector3(4, 0 if what == "wall" else 3, 1.5 if what == "wall" else 0))
				g.play()
				g.me.give_shield("")
				g.me.give_arm(k)
				var at := Vector3(4, 1.45, 0)
				stand(Vector3.ZERO, at)
				ticks(.3, func(): look(at))
				g.throwing = true
				ticks(1.0, func(): look(at))
				g.throw_()
				ticks(1.2)
				var l = g.mach.live.get(int(p.id))
				if l:
					dam = maxf(dam, l.dam)
				for b in g.sim.bodies:
					if b.stick.has("body") and l and b.stick.body == l.body and S.closest(l.body, b.p).d < 1.0:
						n += 1
						if i == 2:
							stand(Vector3(3, 0, 0), at)
							ticks(.2, func(): look(at))
							g.use()
							check(g.me.arm == k, "you pull the %s out again (tip: %s, b %s)" % [k, g.hud._tip.text, b.p]) if g.me.arm != k else null
			check(n == 0 if k == "mace" else n == 3 and dam > 0.0, "%s thrown at a %s: stuck %d of 3, damage %.1f%%" % [k, what, n, dam * 100.0])


## what falls out of your hands must not hurt anybody
## broken weapons, burst bodies, and picking up what comes off them
func _maim() -> void:
	for k in ["spear", "axe", "mace", "sword", "knife"]:
		_fresh()
		var me = g.me
		me.give_shield("")
		me.give_arm(k)
		var whole: Dictionary = me.gun()
		var n0: int = g.sim.bodies.size()
		me.wear(1e5, Vector3.RIGHT)
		ticks(.5)
		var stump_: String = me.arm
		var off = g.sim.bodies.filter(func(b): return b.pt.has("cut") or b.pt.get("k", "") == "stick")
		check((stump_ == "" or me.gun().len < whole.len * .75) and off.size() >= 1, "a %s breaks: %s of %.2f m stays, %s falls" % [k, me.arm_p.get("name", "nothing"), me.gun().len, off.map(func(b): return M.name_of(b.pt))])
		var hit := 0
		for i in 4:
			var f = g.call_man("vagrant", true)
			for s in f.worn.keys():
				f.strip(s)
			stand(Vector3(0, 0, 3), Vector3(.95, 1.2, 3))
			f.root.p = Vector3(.7 if k == "knife" else .9, 0, 3)
			f.yaw = PI
			me.act = {}
			me.stun = 0.0
			look(f.P.chest.tf.origin)
			me.aim = f.P.chest.tf.origin
			g.attack(i % 2 == 0)
			for j in 70:
				g.tick(dt)
				look(f.P.chest.tf.origin)
			hit += int(f.P.values().any(func(p): return p.dmg > 0.0) or f.pain > 0.0)
			f.remove()
			g.foes.erase(f)
		check(hit >= 1, "  you can still strike with what is left: %d of 4 hurt" % hit)
		# the other piece goes into the hand
		if not off.is_empty() and not off[0].gone:
			stand(off[0].p * Vector3(1, 0, 1) + Vector3(.4, 0, 0), off[0].p)
			ticks(.1)
			g.use()
			check(me.arm_p.get("cut") == off[0].pt.get("cut") or not g.hold.is_empty() or off.size() > 1, "  E takes the other piece (%s)" % me.arm_p.get("name", me.arm))
	for n in ["head", "chest", "belly"]:
		_fresh()
		var f = g.call_man("vagrant", true)
		f.root.p = Vector3(2, 0, 0)
		ticks(.2)
		f.burst(f.P[n], Vector3.RIGHT, "stone")
		f.dead = true
		ticks(3.0)
		var bits = g.sim.bodies.filter(func(b): return b.pt.get("k", "") == "gore")
		check(bits.size() >= 4 and bits.all(func(b): return b.p.y > -.1 and b.p.length() < 12.0), "a burst %s leaves %d pieces: %s" % [n, bits.size(), bits.map(func(b): return M.name_of(b.pt))])
	for n in ["head", "upperarm_R", "forearm_L", "thigh_L"]:
		_fresh()
		var f = g.call_man("vagrant", true)
		f.root.p = Vector3(3, 0, 0)
		ticks(.2)
		f.sever(n, Vector3(1, 2, 0))
		f.dead = true
		f.limp(Vector3.ZERO)
		ticks(6.0) # he lies still and sleeps
		var b = f.P[n].b
		stand(b.p * Vector3(1, 0, 1) - Vector3(.6, 0, 0), b.p)
		ticks(.1)
		check(g._loose(b), "a severed %s can be taken" % n)
		var r = g.reach()
		g.use()
		check(not g.hold.is_empty(), "  E takes it (%s, %.1f kg)" % [g.hold.get("name", "nothing"), g.hold.get("kg", 0.0)])
		if g.hold.is_empty():
			continue
		var it = g.hold.b
		ticks(1.2)
		check(it.p.y > .6 or g.hold.get("how", "") == "drag", "  you hold it %.2f m high" % it.p.y)
		g.look_dir()
		look(g.me.pos() + Vector3(-6, 1.5, 0))
		var p0: Vector3 = it.p
		g.charge = 1.0
		g.throw_()
		ticks(2.0)
		check(it.p.distance_to(p0) > 2.0, "  and throw it %.1f m" % it.p.distance_to(p0))
	# a whole corpse is dragged
	_fresh()
	var f = g.call_man("vagrant", true)
	f.root.p = Vector3(3, 0, 0)
	ticks(.2)
	f.dead = true
	f.limp(Vector3.ZERO)
	ticks(6.0)
	var b = f.P.chest.b
	stand(b.p * Vector3(1, 0, 1) - Vector3(.8, 0, 0), b.p)
	ticks(.1)
	g.use()
	var p0: Vector3 = b.p
	check(g.hold.get("name", "") == "corpse", "E takes hold of a corpse (%s, %.0f kg)" % [g.hold.get("how", ""), g.hold.get("kg", 0.0)])
	for i in 150:
		g.move = Vector2(0, -1)
		g.tick(dt)
	g.move = Vector2.ZERO
	check(b.p.distance_to(p0) > .5, "you drag it %.1f m" % b.p.distance_to(p0))
	# a blade stays in the wound and comes out again
	var stuck := 0
	var free_ := 0
	for i in 6:
		_fresh()
		var t = g.call_man("vagrant", true)
		for s in t.worn.keys():
			t.strip(s)
		stand(Vector3.ZERO, Vector3(1, 1.2, 0))
		t.root.p = Vector3(1.25, 0, 0)
		t.yaw = PI
		g.me.give_arm(["axe", "sword", "spear"][i % 3])
		ticks(.1)
		look(t.P.chest.tf.origin)
		g.attack(i % 3 == 2)
		var was := false
		for j in 120:
			g.tick(dt)
			was = was or g.me.act.has("grip")
		stuck += int(was)
		free_ += int(not g.me.act.has("grip"))
	check(stuck >= 2 and free_ == 6, "the blade stuck in the body %d of 6 times and came free %d of 6" % [stuck, free_])


## a dummy only stands there, whatever you do to it
func _dummy() -> void:
	var blows := 0
	var hits := 0
	var turned := 0
	for i in 5:
		_fresh()
		var f = g.call_man("raider", true)
		f.will = 50.0
		stand(Vector3.ZERO, Vector3(1.4, 1.2, 0))
		f.root.p = Vector3(1.1, 0, 0)
		f.yaw = PI
		g.me.give_arm(["sword", "mace", "axe", "knife", "spear"][i])
		var at: Vector3 = f.root.p
		for k in 400:
			look(f.P.chest.tf.origin)
			if k % 40 == 0:
				g.attack()
				g.let_fly()
			g.tick(dt)
			blows += int(not f.act.is_empty() or not f.guard.is_empty())
			if not f.rag:
				at = f.root.p
		hits += int(f.P.values().any(func(p): return p.dmg > 0.0))
		turned += int(f.brain.foe)
	check(hits == 5 and blows == 0 and turned == 0, "5 dummies were beaten (%d hurt): they struck or guarded in %d moments" % [hits, blows])


## clicks are not lost, blows run into each other, and a guard comes straight out of a blow
func _flow() -> void:
	_fresh()
	stand(Vector3.ZERO, Vector3(3, 1.3, 0))
	g.me.give_arm("sword")
	ticks(.5)
	g.attack()
	ticks(.4)
	var first: Dictionary = g.me.act
	g.attack() # too early
	check(is_same(g.me.act, first) and not g.want.is_empty(), "a click in the middle of a blow is kept")
	ticks(.25)
	check(g.me.act.has("W") and not is_same(g.me.act, first), "and the next blow follows by itself")
	check(signf(g.me.act.dir.x) != signf(first.dir.x), "back from the other side")
	check(g.me.act.W.wind < R.WEAPONS.sword.wind * .8, "with a shorter way: %.2f s instead of %.2f" % [g.me.act.W.wind, R.WEAPONS.sword.wind])
	while g.me.act.t < g.me.act.W.hit + .1:
		g.tick(dt)
	g.guard_on = true
	ticks(.05)
	check(not g.me.guard.is_empty(), "the guard is up before the blow has run out")
	g.guard_on = false
	# a broken arm hangs: heavy, and soon still
	_fresh()
	g.me.bad.arm_L = true
	g.me.dangle(g.me.P.upperarm_L)
	var fast := 0.0
	g.move = Vector2(0, 1)
	for i in 150:
		g.yaw += .03 if i > 60 and i < 110 else 0.0
		g.tick(dt)
		fast = maxf(fast, g.me.P.forearm_L.b.w.length())
	g.move = Vector2.ZERO
	ticks(1.2)
	var w: float = g.me.P.forearm_L.b.w.length()
	check(fast > .5 and fast < 20.0 and w < 1.0, "a broken arm swings with %.1f rad/s at most, %.2f after you stop" % [fast, w])


## dents and cuts with a real shape: the fast version and the script version must agree, and no surface may tear
func _carve() -> void:
	const Mo := preload("res://scripts/models.gd")
	var head: Mesh = Mo.loft([[-.235, .092, .135, 0], [-.16, .1, .142, .004], [-.06, .118, .168, .012], [.04, .13, .19, .014], [.11, .13, .212, .006], [.165, .108, .215, -.006], [.205, .078, .13, -.014], [.235, .056, .07, -.02], [.25, .05, .06, -.022]], 16)
	for cut in [false, true]:
		var w := {tf = Transform3D(Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0)), Vector3(.125, .02, 0)), L = .08, W = .015 if cut else .07, D = .025, back = .1, lip = .004, rough = .4, sd = 2.0, cut = cut, inner = true, bone = true}
		var r := []
		for slow in [false, true]:
			S.plain = slow
			var c := Mo.carve(head, Transform3D.IDENTITY, w)
			var raw := Mo.raw_of(c[0])
			var least := 9.0
			for q in raw[0]:
				if absf(q.y - .02) < .015 and absf(q.z) < .015 and q.x > 0.0:
					least = minf(least, q.x)
			r.append([raw[0].size(), raw[2].size() / 3, Mo.raw_of(c[1])[0].size() if c[1] else 0, snappedf(least, .001)])
		S.plain = false
		check(r[0][1] > 520 and str(r[0]) == str(r[1]), "%s: points, triangles, flesh, and how far in: %s, by script %s" % ["a cut" if cut else "a dent", r[0], r[1]])
	_fresh()
	var f = g.call_man("knight", true)
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	for i in 60:
		var p = f.P[["chest", "head", "belly", "thigh_L", "upperarm_R"][i % 5]]
		if p.gone or not p.b:
			continue
		var t1 := Time.get_ticks_usec()
		f._reshape(p, p.tf * Vector3(p.h.x, randf_range(-.05, .05), 0), -(p.tf.basis.x as Vector3), {pierced = i % 2 == 0, edged = i % 4 == 0, depth = .08, raw = 300.0, out = []}, Vector3(0, .5, .7), i % 3 == 0, 0.0)
		worst = maxf(worst, (Time.get_ticks_usec() - t1) / 1000.0)
	check(f.P.chest.carved == 8 and worst < 12.0, "60 wounds on a knight take %.1f ms each, the slowest %.1f, at most 8 on one part" % [(Time.get_ticks_usec() - t0) / 60000.0, worst])


func _drops() -> void:
	var hurt := 0
	for i in 30:
		_fresh()
		g.me.give_shield(["buckler", "round", "heater"][i % 3])
		g.me.give_arm(["sword", "axe", "spear"][i % 3])
		g.guard_on = i % 2 == 0
		stand(Vector3.ZERO, Vector3(3, 1, 0))
		var f = g.call_man("vagrant", true)
		f.root.p = Vector3(.6, 0, 0)
		ticks(.3 + i * .02)
		g.guard_on = false
		g.me.drop_shield()
		g.me.disarm()
		if i % 3 == 0:
			g.me.limp(Vector3(1, 1, 0))
			g.me.up = 1.0
		ticks(1.5)
		for o in [g.me, f]:
			if o.P.values().any(func(p): return p.broke or p.dmg > .3): # being fallen on may bruise
				hurt += 1
				print("  ", i, " ", o.title, ": ", g.hud.last())
	check(hurt == 0, "30 times shield and weapon dropped, %d people injured by it" % hurt)


func _machines() -> void:
	for n in g.ed.ready_made:
		_fresh(n)
		var f = g.call_troll()
		f.brain.foe = false
		# put the troll where the machine strikes: the path of the heaviest thing that moves
		var levers: Array = g.mach.live.values().filter(func(l): return l.p.k in ["lever", "plate"])
		var spot := Vector3.ZERO
		f.root.p = spot
		if n == "Pitfall":
			f.root.p = Vector3(-3, 0, 0)
		g.me.root.p = Vector3(0, 0, 11)
		ticks(.5)
		for l in levers:
			g.trip(l)
		var top := 0.0
		for i in 240:
			if n == "Pitfall" and not f.rag:
				f.root.p.x = minf(0.0, f.root.p.x + dt * 2.0)
			g.tick(dt)
			for b in g.sim.bodies:
				if not b.part and b.im > 0.0 and b.m > 60.0:
					top = maxf(top, b.v.length())
		var h: Array = f.P.values().filter(func(p): return p.dmg > .05).map(func(p): return p.n)
		print("  %-20s fastest part %.1f m/s, troll %s, hurt: %s | %s" % [n, top, "dead" if f.dead else "crippled" if f.crip else "down" if f.rag else "stands", ", ".join(h), g.hud.last()])
		var nan: bool = g.sim.bodies.any(func(b): return not b.p.is_finite() or b.p.length() > 300.0)
		check(not nan, n + " stays sane")


func _falls() -> void:
	for h in [1.5, 3.0, 6.5]:
		_fresh()
		g.me.y = h
		g.me.root.p = Vector3.ZERO
		g.me.ground = false
		ticks(3.0)
		print("  you fall %.1f m: %s" % [h, "dead" if g.me.dead else "legs broken" if g.me.crawl else "limping" if g.me.limpy > 0.0 else "fine"])
	_fresh()
	g.me.limp(Vector3(3, 2, 0))
	g.me.up = 1.0
	ticks(4.0)
	check(not g.me.rag and g.me.ground, "you get up again after being knocked down")


## a simple automatic player: guards half of the time, strikes when it can
func _fights() -> void:
	for o in ["vagrant", "raider", "soldier", "knight"]:
		var won := 0
		var lost := 0
		var time := 0.0
		var hits := 0
		for i in 8:
			_fresh()
			g.dress_me("chain")
			var f = g.call_man(o)
			var me = g.me
			var t := 0.0
			while t < 60.0 and not f.dead and not f.crip and not me.dead:
				t += dt
				if not f.P.chest.b:
					break
				look(f.P.chest.tf.origin + Vector3(0, .1, 0))
				var d: float = f.root.p.distance_to(me.root.p)
				g.move = Vector2(0, 1.0 if d > 1.5 else -.3 if d < 1.0 else 0.0)
				var a: Dictionary = f.act
				var danger: bool = a.has("W") and a.t < a.W.hit and d < 2.6
				g.guard_on = danger and me.act.is_empty() and hash(int(a.get("t", 0.0) * 3.0) + i) % 10 < 8
				if g.guard_on:
					# as good as a player who sees it coming, but not perfect
					g.guard_p = (me.cover(f.aim, f.right() * a.dir.x + Vector3(0, a.dir.y, 0)) + Vector2.from_angle(i * 2.1) * .25).limit_length(1.0)
				elif d < 1.75 and me.act.is_empty() and me.st > 25.0 and randf() < .12:
					g.drag = Vector2.from_angle(randf() * PI) * 50.0
					g.attack(randf() < .3)
				g.tick(dt)
			g.move = Vector2.ZERO
			g.guard_on = false
			won += int(f.dead or f.crip)
			lost += int(me.dead)
			time += t
			hits += f.P.values().filter(func(p): return p.dmg > 0.0).size()
		check(hits > 5, "%s: won %d, lost %d of 8, %.0f s each, %d parts hurt" % [o, won, lost, time / 8.0, hits])


func _speed() -> void:
	for c in [["Empty ground", 0, false], ["Empty ground", 1, false], ["Empty ground", 3, false], ["Lookout", 0, true], ["Swinging log", 3, true]]:
		_fresh(c[0])
		for i in c[1]:
			g.call_man("raider")
		if c[2]:
			g.call_troll()
		ticks(1.0)
		var t := Time.get_ticks_usec()
		var most := 0
		for i in 180:
			var t1 := Time.get_ticks_usec()
			g.tick(dt)
			most = maxi(most, Time.get_ticks_usec() - t1)
		var ms := (Time.get_ticks_usec() - t) / 180.0 / 1000.0
		check(ms < 12.0, "%s, %d men%s: %.1f ms a frame, worst %.1f (16.7 is the limit)" % [c[0], c[1], " and the troll" if c[2] else "", ms, most / 1000.0])
	_fresh()
	g.me.will = 9.0
	for i in 4:
		var f = g.call_man("raider")
		if f:
			f.limp(Vector3(1, 1, 0))
			f.up = 9.0
	var t := Time.get_ticks_usec()
	for i in 60:
		g.tick(dt)
	check((Time.get_ticks_usec() - t) / 60000.0 < 14.0, "four bodies tumbling at once: %.1f ms a frame" % ((Time.get_ticks_usec() - t) / 60000.0))
