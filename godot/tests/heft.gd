extends SceneTree
## The one rule for weight behind a blow: everything that is fastened behind the spot counts.
## godot --headless --path . --script res://tests/heft.gd -- [true] [man] [slow] [wall] [spin]

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")
const DT := 1.0 / 60.0
var g
var bad := 0


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	seed(3)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	for n in ["true", "man", "slow", "wall", "spin"]:
		if what.is_empty() or n in what:
			call("_" + n)
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(int(bad > 0))


## these parts, everything nailed where it touches
func build(parts: Array) -> void:
	g.stop()
	g.mach.from_text('{"parts":[],"links":[]}')
	for p in parts:
		g.mach.add_part(p)
	g.rebuild()
	g.play()
	g.slow_on = false
	g.me.will = 50.0
	g.me.root.p = Vector3(0, 0, 12)


func beam(a: Array, b: Array, t: int, mat := "Oak", dug := false) -> Dictionary:
	return {k = "beam", mat = mat, t = t, a = a, b = b, dig = dug}


func ram(behind: bool, mat := "Oak") -> Array:
	var l := [beam([-3.0, 1.3, 0.0], [-2.0, 1.3, 0.0], 14, mat)]
	if behind:
		l.append({k = "wall", mat = "Stone", a = [-3.2, .9, -.4], b = [-3.2, .9, .4], h = .8, th = .4})
	return l


func fly(v: Vector3) -> void:
	for b in g.sim.bodies:
		if not b.part and b.im > 0.0:
			b.v = v


func worst(f) -> float:
	return f.P.values().reduce(func(x, p): return maxf(x, p.dmg), 0.0)


## a push at one spot: does the rule say the same as the solver does?
func _true() -> void:
	var tries := {
		"a beam, pushed at its end": [[beam([-1, 3, 0], [1, 3, 0], 16)], Vector3(.9, 3.08, 0), Vector3.DOWN, 0],
		"a beam with a block of stone behind it": [ram(true), Vector3(-2.0, 1.3, 0), Vector3.LEFT, 0],
		"an arm on an axle": [[beam([0, 0, 0], [0, 2, 0], 20, "Oak", true), {k = "axle", mat = "Iron", t = 8, a = [0, 1.6, -.2], b = [0, 1.6, .7]}, beam([0, 1.6, .5], [1.2, 1.6, .5], 12)], Vector3(1.1, 1.6, .5), Vector3.DOWN, 2],
	}
	for n in tries:
		var x: Array = tries[n]
		build(x[0])
		var b: S.Body = g.mach.body_of(g.mach.parts[x[3]].id)
		var l: M.Live = g.mach.live[int(g.mach.parts[x[3]].id)]
		b = M.near(l, x[1])
		g.sim.simulate(DT)
		var was := b.vel_at(x[1] - b.p).dot(x[2])
		var kg: float = g.Heft.at(g.sim, b, x[1], x[2], .2).kg
		g.sim.vpush(b, x[1] - b.p, x[2] * 20.0)
		g.sim.simulate(DT)
		var dv: float = b.vel_at(x[1] - b.p).dot(x[2]) - was + S.GRAV * DT * x[2].y * float(x[3] == 0)
		ok(n, absf(kg * dv / 20.0 - 1.0) < .2, "rule %.1f kg, solver %.1f kg" % [kg, 20.0 / dv])


func _man() -> void:
	var hurt := []
	for behind in [false, true]:
		build(ram(behind))
		var f = g.call_man("", true)
		f.brain = {dummy = true}
		for k in f.worn.keys():
			f.strip(k)
		f.place(Vector3(-1.4, 0, 0), PI)
		fly(Vector3(6, 1.0, 0))
		for i in 30:
			g.tick(DT)
		hurt.append(worst(f))
		print("   ", "with 660 kg of stone behind it" if behind else "the beam alone", ": dmg %.2f, dead %s, thrown %.1f m/s, %s" % [worst(f), f.dead, f.P.chest.b.v.length() if f.P.chest.b else 0.0, g.hud.last().left(140)])
	ok("the same beam hurts more with a stone behind it", hurt[1] > hurt[0] * 1.3, "%.2f and %.2f" % hurt)


## a heavy thing that only rolls against you must not break your bones
func _slow() -> void:
	build(ram(true))
	var f = g.call_man("", true)
	f.brain = {dummy = true}
	for k in f.worn.keys():
		f.strip(k)
	f.place(Vector3(-1.75, 0, 0), PI)
	fly(Vector3(1.8, 1.0, 0))
	for i in 20:
		g.tick(DT)
	ok("at 1.8 m/s it breaks nothing", not f.P.values().any(func(p): return p.broke), "dmg %.2f, %s" % [worst(f), g.hud.last().left(120)])


func _wall() -> void:
	var left := []
	for behind in [false, true]:
		build(ram(behind, "Ironwood") + [{k = "wall", mat = "Oak", a = [0, 0, -1.5], b = [0, 0, 1.5], h = 2.6, th = .12, dig = true}])
		var id := int(g.mach.parts[-1].id)
		fly(Vector3(6, 1.0, 0))
		var seen := 0.0
		for i in 40:
			g.tick(DT)
			for l in g.mach.live.values():
				if int(l.p.id) == id or int(l.p.get("was", 0)) == id:
					for c in l.cells:
						seen = maxf(seen, c)
		var holes: int = g.mach.live.values().reduce(func(x, l): return x + (l.p.gone.size() if l.p.has("gone") else 0), 0)
		left.append(seen)
		var fast := 0.0
		for b in g.sim.bodies:
			if b.pt.get("k", "") in ["beam", "wall"] and b.im > 0.0:
				fast = maxf(fast, b.v.x)
		print("   ", "with stone" if behind else "alone", ": worst plank %.2f, planks gone %d, goes on at %.1f m/s, %s" % [seen, holes, fast, g.hud.last().left(100)])
	ok("with a stone behind it, it gets through the planks", left[1] > .9 and left[1] > left[0], "%.2f and %.2f" % left)


## an arm that turns on an axle hits with the weight of all that turns
func _spin() -> void:
	var r := []
	for heavy in [false, true]:
		var l := [beam([0, 0, 0], [0, 2, 0], 20, "Oak", true), {k = "axle", mat = "Iron", t = 8, a = [0, 1.3, -.2], b = [0, 1.3, .9]}, beam([-1.2, 1.3, .6], [1.2, 1.3, .6], 10)]
		if heavy:
			l.append({k = "wall", mat = "Stone", a = [-1.35, 1.0, .6], b = [-.9, 1.0, .6], h = .6, th = .3})
		build(l)
		var f = g.call_man("", true)
		f.brain = {dummy = true}
		f.place(Vector3(1.1, 0, .6), PI)
		var c := Vector3(0, 1.3, .6)
		for b in g.sim.bodies:
			if not b.part and b.im > 0.0:
				b.w = Vector3(0, 0, -6.0)
				b.v = b.w.cross(b.p - c)
		for i in 40:
			g.tick(DT)
		r.append(worst(f))
		print("   ", "heavy" if heavy else "light", " arm: dmg %.2f, dead %s, %s" % [worst(f), f.dead, g.hud.last().left(140)])
	ok("a heavy arm hurts more than a light one", r[1] >= r[0], "%.2f and %.2f" % r)
