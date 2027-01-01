extends SceneTree
## Fire: what burns, what does not, what falls, who is hurt. tests/fire.gd -- [beam house rain man torch rope guard troll]

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")
var g
var bad := 0


func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	_run.call_deferred()


func ok(t: String, x: bool) -> void:
	printerr("  ok     " if x else "  WRONG  ", t)
	if not x:
		bad += 1


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


## only wood and fire, without people: much faster
func quick(n: int) -> void:
	for i in n:
		g.fire.tick(1.0 / 60.0)
		g.sim.simulate(1.0 / 60.0)


func plan(parts: Array, links := []) -> void:
	if g.mode == "play":
		g.stop()
	g.mach.from_text(JSON.stringify({parts = parts, links = links}))
	g.play()
	g.set_physics_process(false)
	g.look.now.rain = 0.0
	g.look.now.wind = 0.0
	g.look.now.wet = 0.0
	g.look.set_process(false)
	g.me.root.p = Vector3(9, 0, 9)


func _run() -> void:
	for i in 8:
		await process_frame
	var all := OS.get_cmdline_user_args()
	for n in (all if all.size() else PackedStringArray(["beam", "house", "rain", "man", "torch", "rope", "guard", "troll"])):
		printerr("== ", n)
		await call("_" + n)
	printerr("ALL GOOD" if bad == 0 else "%d WRONG" % bad)
	quit()


func _beam() -> void:
	plan([{id = 1, k = "beam", mat = "Oak", t = 16, w = 16, a = [0, .1, 0], b = [4, .1, 0]},
		{id = 2, k = "beam", mat = "Stone", t = 30, w = 30, a = [0, .15, .5], b = [4, .15, .5]}])
	ok("only wood can burn: %s" % str(g.fire.things.keys()), g.fire.things.has(1) and not g.fire.things.has(2))
	g.fire.torch_it(1, Vector3(0, 0, 0))
	var t0 := 0
	while t0 < 200 and g.fire.things.has(1) and g.fire.things[1].spots.any(func(s): return not s.on):
		quick(60)
		t0 += 1
	printerr("     all of the beam burns after %d s" % t0)
	ok("fire runs along a beam", t0 < 100)
	while t0 < 400 and g.fire.things.has(1):
		quick(60)
		t0 += 1
	ok("it burns through after %d s" % t0, t0 > 45 and t0 < 300)
	while t0 < 600 and not g.fire.burning.is_empty():
		quick(60)
		t0 += 1
	ok("and nothing burns any more after %d s, %d pieces left" % [t0, g.fire.things.size()], g.fire.burning.is_empty())


## the hut nearest to the middle of the camp burns down
func _house() -> void:
	if g.mode == "play":
		g.stop()
	g.go_to("valley")
	g.play()
	g.set_physics_process(false)
	g.look.set_process(false)
	g.look.now.rain = 0.0
	g.look.now.wet = 0.0
	for f in g.foes:
		f.remove()
	g.foes.clear()
	g.people.clear()
	g.me.root.p = g.land.on(60, 0)
	# the hut nearest to the middle of the camp
	var roof = null
	for l in g.mach.live.values():
		if l.p.k == "platform" and (not roof or l.body.p.distance_to(Vector3(-16, 2, 0)) < roof.body.p.distance_to(Vector3(-16, 2, 0))):
			roof = l
	ticks(30)
	var top: float = roof.body.p.y
	var best := -1
	var d := 99.0
	for t in g.fire.things.values():
		if t.l.p.k == "wall" and t.b.p.distance_to(roof.body.p) < d:
			d = t.b.p.distance_to(roof.body.p)
			best = t.id
	printerr("     %d wooden things, %d spots" % [g.fire.things.size(), g.fire.things.values().reduce(func(a, t): return a + t.spots.size(), 0)])
	g.fire.torch_it(best)
	var rid := int(roof.p.id)
	var fell := -1
	var most := 0
	var worst := 0.0
	for s in 300:
		var a := Time.get_ticks_usec()
		quick(60)
		worst = maxf(worst, (Time.get_ticks_usec() - a) / 60000.0)
		most = maxi(most, g.fire.burning.size())
		if fell < 0 and (not g.mach.live.has(rid) or g.mach.live[rid].body.p.y < top - .5):
			fell = s
		if s % 30 == 0:
			printerr("     %3d s: %d spots burn, %d things, slowest second %.1f ms a tick" % [s, g.fire.burning.size(), g.fire.things.size(), worst])
			worst = 0.0
		if fell > 0 and s > fell + 60:
			break
	ok("the roof comes down after %d s, at most %d spots burnt at once" % [fell, most], fell > 15)
	g.stop()
	g.go_to("clearing")


func _rain() -> void:
	var b := [{id = 1, k = "beam", mat = "Oak", t = 16, w = 16, a = [0, .1, 0], b = [4, .1, 0]}]
	plan(b)
	g.fire.torch_it(1)
	g.look.now.rain = 1.0
	g.look.now.wet = 1.0
	var t := 0
	while t < 120 and not g.fire.burning.is_empty():
		quick(60)
		t += 1
	ok("rain puts it out after %d s" % t, t < 90)
	plan(b)
	g.fire.torch_it(1)
	quick(240)
	g.me.root.p = Vector3(2, 0, 1.1)
	g.me.yaw = PI / 2
	t = 0
	while t < 40 and not g.fire.burning.is_empty():
		g.yaw = 0.0
		g.dig_on = true
		ticks(30)
		t += 1
	g.dig_on = false
	ok("earth puts a small fire out after %.1f s" % (t * .5), t < 30)


func _man() -> void:
	plan([])
	var t := 0
	var lived := 0
	var fled := 0
	for who in 6:
		var f = g.call_man(["raider", "vagrant", "soldier"][who % 3])
		ticks(30)
		f.brain.foe = false
		g.Burns.catch(g.fire, f, "belly")
		t = 0
		var ran := 0.0
		var rolled := false
		var most := 0
		while t < 160 and not f.flames.is_empty():
			ticks(15)
			t += 1
			ran = maxf(ran, f.root.v.length())
			rolled = rolled or f.rag
			most = maxi(most, f.flames.size())
		lived += 0 if f.dead else 1
		fled += 1 if ran > 1.5 and rolled else 0
		printerr("     %s: ran %.1f m/s, out after %.1f s, %d parts at once, %d blistered, pain %.0f, %s" % [f.title, ran, t * .25, most, f.charred.values().filter(func(x): return x > 2.2).size(), f.pain, "dead" if f.dead else "alive"])
		f.remove()
		g.foes.erase(f)
	ok("they run and roll: %d of 6" % fled, fled >= 5)
	ok("most who roll live: %d of 6" % lived, lived >= 3)
	# pinned in a great fire he dies
	g.fire.clear()
	var h = g.call_man("vagrant", true)
	ticks(20)
	t = 0
	while t < 240 and not h.dead and not h.crip:
		for n in ["thigh_L", "thigh_R", "belly", "chest"]:
			g.Burns.sear(g.fire, h, h.P[n], .25 * .8)
		ticks(15)
		t += 1
	ok("who stays in a fire dies or is done for after %.1f s" % (t * .25), t > 8 and t < 120)
	# you, and your hands
	g.Burns.catch(g.fire, g.me, "chest")
	t = 0
	g.duck_ = true
	while t < 80 and not g.me.flames.is_empty():
		ticks(15)
		t += 1
	g.duck_ = false
	ok("you beat it out in %.1f s, pain %.0f" % [t * .25, g.me.pain], t < 24 and not g.me.dead)


func _torch() -> void:
	plan([{id = 1, k = "wall", mat = "Pine", a = [0, 0, 0], b = [3, 0, 0], h = 2.2, w = 12, t = 12}])
	ticks(5)
	g.fire.draw_torch()
	ok("T takes a torch: %s, sword at the belt: %s" % [g.me.arm, g.fire.belt.get("p", {}).get("k", "")], g.me.arm == "torch" and not g.fire.belt.is_empty())
	ticks(150)
	ok("you strike it alight", g.me.arm_p.get("lit", false))
	var w = g.mach.live[1].body
	printerr("     wall ", w.p, " ", w.bh)
	g.me.root.p = w.p * Vector3(1, 0, 1) + Vector3(0, 0, .95)
	g.yaw = 0.0
	g.pitch = -.2
	var t := 0
	while t < 60 and g.fire.burning.is_empty():
		g.yaw = 0.0
		if t == 0:
			g.fire.key(true)
		ticks(20)
		t += 1
	g.fire.key(false)
	ok("held against a wall it lights it after %.1f s" % (t / 3.0), t < 24 and g.me.arm == "torch")
	g.me.root.p = Vector3(9, 0, 9)
	ticks(10)
	g.me.disarm()
	ticks(30)
	ok("a torch you drop burns on: %d" % g.fire.lit_torches().size(), g.fire.lit_torches().size() == 1)
	ok("your sword is back in your hand: " + g.me.arm, g.me.arm == "sword")
	# one that lies on a wooden floor
	g.fire.clear()
	plan([{id = 1, k = "platform", mat = "Pine", th = .1, a = [0, .1, 0], b = [3, .1, 3]}])
	var b = g.make_loose(g.item("torch"), Vector3(1.5, .5, 1.5))
	b.pt.lit = true
	g.fire.dropped(b)
	t = 0
	while t < 40 and g.fire.burning.is_empty():
		ticks(30)
		t += 1
	ok("a torch thrown on a wooden floor lights it after %.1f s" % (t * .5), t < 40)
	# and in somebody's clothes
	var f = g.call_man("vagrant", true)
	ticks(20)
	g.fire.draw_torch()
	g.me.arm_p.lit = true
	for i in 4:
		g.fire.brand(g.me, f, f.P.chest, f.P.chest.tf.origin, 40.0)
	ok("blows with a torch set clothes on fire", not f.flames.is_empty())


func _rope() -> void:
	# a log hangs on a rope from a beam, and a fire is lit under the rope
	plan([{id = 1, k = "beam", mat = "Stone", t = 20, w = 20, dig = true, a = [0, 0, 0], b = [0, 3, 0]}, {id = 2, k = "log", mat = "Oak", t = 20, a = [.6, 1.0, -.5], b = [.6, 1.0, .5]}],
		[{k = "rope", kind = "Rope", slack = 0, nodes = [{p = 1, at = [.1, 2.8, 0]}, {p = 2, at = [.6, 1.1, 0]}]}])
	ticks(30)
	printerr("     ropes: ", g.sim.ropes.size())
	var r = g.sim.ropes[0]
	var t := 0
	g.fire.torch_it(2)
	while t < 40 and not r.dead:
		ticks(30)
		t += 1
	ok("a rope over a fire burns through after %.1f s" % (t * .5), r.dead)


func _guard() -> void:
	g.go_to("valley")
	g.play()
	g.set_physics_process(false)
	g.look.set_process(false)
	g.look.now.rain = 0.0
	g.look.now.wet = 0.0
	g.me.root.p = g.Camp.C + Vector3(25, 0, 30)
	g.me.root.p = g.land.on(g.me.root.p.x, g.me.root.p.z)
	g.me.y = g.me.root.p.y
	ticks(600)
	printerr("     foes ", g.foes.size())
	var best = null
	for t in g.fire.things.values():
		if t.l.p.k == "wall" and (not best or t.b.p.distance_to(g.Camp.C) < best.b.p.distance_to(g.Camp.C)):
			best = t
	g.fire.torch_it(best.id)
	var most := 0
	var dug := false
	var t := 0
	while t < 90 and not g.fire.burning.is_empty():
		ticks(60)
		t += 1
		most = maxi(most, g.foes.filter(func(f): return f.brain.mood == "douse").size())
		dug = dug or g.foes.any(func(f): return f.brain.has("earth_t"))
	ok("%d of them run to the fire, earth flies: %s" % [most, dug], most > 0 and dug)
	printerr("     after %d s %d spots burn; burning people: %d" % [t, g.fire.burning.size(), g.foes.filter(func(f): return not f.flames.is_empty()).size()])
	g.stop()
	g.go_to("clearing")


func _troll() -> void:
	plan([{id = 1, k = "beam", mat = "Oak", t = 16, w = 16, a = [0, .1, 0], b = [4, .1, 0]}])
	g.fire.torch_it(1)
	var f = g.call_troll()
	ticks(20)
	for i in 6:
		g.Burns.touch(g.fire, f, f.P.chest, .8)
	ok("a troll catches fire", not f.flames.is_empty())
	ticks(600)
	ok("and lives: pain %.0f of %.0f" % [f.pain, f.grit()], not f.dead)
