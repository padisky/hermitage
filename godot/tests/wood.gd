extends SceneTree
## Walls and platforms break plank by plank, and what is left behaves like what is left.
## godot --headless --path . --script res://tests/wood.gd -- [axe] [club] [foot] [deck] [rope] [fire] [fly] [speed]

const M := preload("res://scripts/machine.gd")
var g
var bad := 0
const DT := 1.0 / 60.0
const WALL := '{"id":1,"k":"wall","mat":"%s","a":[-1.5,0,0],"b":[1.5,0,0],"h":2.4,"th":%f,"dug":true}'


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func start(parts: String, links := "", nails := false) -> void:
	g.stop()
	if not g.mach.from_text('{"parts":[%s],"links":[%s]}' % [parts, links]):
		print("BAD  the plan of this test is broken")
	if nails:
		for p in g.mach.parts.slice(1):
			g.mach.auto_nail(p)
	g.play()
	g.slow_on = false
	g.me.will = 50.0
	g.me.root.p = Vector3(0, 0, 8)
	for i in 5:
		g.tick(DT)


func walls() -> Array:
	return g.mach.live.values().filter(func(l): return l.p.k in ["wall", "platform"])


func gone() -> int:
	var w := walls()
	return w[0].p.get("gone", {}).size() if w.size() else -1


func hit(l: M.Live, e: float, at: Vector3, by := "log", d := Vector3(0, 0, -1)) -> String:
	return g._hurt_part(l, e, at, d, {k = by, mat = "Oak"}, false)


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	seed(5)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	if "Oak" in what or "Pine" in what: # one kind of wood only
		_axe(what)
		what = PackedStringArray(["foot"])
	for w in what if what.size() else ["axe", "club", "foot", "deck", "rope", "fire", "fly", "speed"]:
		call("_" + w)
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


## you chop a hole into a pine wall and walk through it
func _axe(only := PackedStringArray()) -> void:
	for mat in ["Pine", "Oak"]:
		if only.size() and not mat in only:
			continue
		start(WALL % [mat, .12 if mat == "Pine" else .2])
		g.me.give_arm("axe")
		var n := 0
		var first := 0
		var per := []
		for x in [-.3, 0.0, .3]:
			for spot in [1.2, .4, 2.0]:
				per.append(n)
				for k in 9:
					if walls().all(func(w): return g.S.closest(w.body, Vector3(x, spot, 0)).d > .02) or n > 80:
						break
					n += 1
					g.me.st = 100.0
					g.me.arm_dam = 0.0
					g.me.root.p = Vector3(x - .16, 0, .95)
					g.me.root.v = Vector3.ZERO
					g.drag = Vector2(0, 60) if spot > .6 else Vector2(0, -60)
					_look(Vector3(x, spot, 0))
					g.attack()
					for i in 62:
						_look(Vector3(x, spot, 0))
						g.tick(DT)
					if first == 0 and gone() > 0:
						first = n
		ok("%s: the first plank breaks" % mat, first > 0 and first < 14, "after %d blows, a hole for a man after %d, %d of 30 pieces gone" % [first, n, gone()])
		print("     per spot: ", per)
		g.me.root.p = Vector3(0, 0, 1.0)
		g.yaw = 0.0
		g.move = Vector2(0, 1)
		for i in 150:
			g.tick(DT)
		g.move = Vector2.ZERO
		ok("you walk through the hole", g.me.pos().z < -.5, "z %.1f, %s" % [g.me.pos().z, g.mach.live.values().filter(func(l): return l.body and g.S.closest(l.body, g.me.pos() + Vector3(0, .5, -.3)).d < .3).map(func(l): return M.name_of(l.p))])


func _look(to: Vector3) -> void:
	var d: Vector3 = (to - (g.me.pos() + Vector3(0, 1.5, 0))).normalized()
	g.yaw = atan2(-d.x, -d.z)
	g.pitch = asin(d.y)
	g.cam.global_position = g.me.pos() + Vector3(0, 1.5, 0) - g.look_dir() * .01 # the blow goes where the camera looks


## one heavy blow tears a hole, a very heavy one takes it all
func _club() -> void:
	start(WALL % ["Oak", .2])
	hit(walls()[0], 9000.0, Vector3(.3, 1.2, .1))
	var n := gone()
	ok("a club tears a hole", n > 1 and n < 20, "%d of 30 pieces" % n)
	for i in 60:
		g.tick(DT)
	ok("the rest stands", walls().size() == 1 and walls()[0].body.im == 0.0 and walls()[0].body.bo.size() > 1, "%d boxes" % walls()[0].body.bo.size())
	hit(walls()[0], 2e6, Vector3(.3, 2.2, .1), "stone")
	ok("a great stone takes it all", walls().is_empty())
	g.stop()
	g.play()
	ok("the next time it is whole again", walls().size() == 1 and not walls()[0].p.has("gone"))


## all planks cut through at the bottom
func _foot() -> void:
	start(WALL % ["Oak", .2])
	for i in 10:
		for w in walls():
			if w.body.im == 0.0:
				hit(w, 1800.0, Vector3(-1.35 + i * .3, .3, .1), "axe")
	var kg := 0.0
	for w in walls():
		if w.body.im > 0.0:
			kg = maxf(kg, w.body.m)
	for i in 150:
		g.tick(DT)
	var high := 0.0
	for w in walls():
		if w.body.im > 0.0:
			high = maxf(high, w.body.p.y)
	ok("cut off below, the wall falls over", kg > 200.0 and high < 1.0, "%d kg, now %.1f m high" % [kg, high])


const DECK := '{"id":1,"k":"platform","mat":"Oak","a":[-1.5,1.6,-1.2],"b":[1.5,1.6,1.2]}'


func _deck() -> void:
	var legs := ""
	for i in 4:
		var x := -1.3 if i < 2 else 1.3
		var z := -1.0 if i % 2 else 1.0
		legs += ',{"id":%d,"k":"beam","mat":"Oak","a":[%f,0,%f],"b":[%f,1.5,%f],"t":14,"dug":true}' % [i + 2, x, z, x, z]
	start(DECK + legs, "", true)
	var m: float = walls()[0].body.m
	var nails: int = g.sim.joints.size()
	hit(walls()[0], 6000.0, Vector3(.2, 1.6, .2), "stone", Vector3.DOWN)
	var n := gone()
	for i in 120:
		g.tick(DT)
	var w: M.Live = walls()[0]
	ok("a hole in the floor", n > 0 and absf(w.body.p.y - 1.52) < .1, "%d pieces gone, %d kg of %d left, %.2f m high, %d of %d nails" % [n, w.body.m, m, w.body.p.y, g.sim.joints.size(), nails])
	# a stone falls through it, another one stays on the rest
	var b = g.make_loose({k = "stone", size = 20.0}, Vector3(.2, 2.4, .2))
	var c = g.make_loose({k = "stone", size = 20.0}, Vector3(-1.1, 2.4, -.9))
	for i in 90:
		g.tick(DT)
	ok("things fall through it", b.p.y < 1.0 and c.p.y > 1.5, "%.1f and %.1f m" % [b.p.y, c.p.y])


func _rope() -> void:
	start(WALL % ["Oak", .2], '{"k":"rope","kind":"Rope","slack":0,"nodes":[{"p":1,"at":[0.45,1.2,0]},{"p":0,"at":[0.45,0,2]}]},{"k":"rope","kind":"Rope","slack":0,"nodes":[{"p":1,"at":[-1.3,2.2,0]},{"p":0,"at":[-1.3,0,2]}]}')
	hit(walls()[0], 3000.0, Vector3(.45, 1.2, .1))
	for i in 30:
		g.tick(DT)
	var live: Array = g.sim.ropes.filter(func(r): return not r.dead)
	ok("the rope on the broken plank is loose, the other one holds", live.size() == 1 and live[0].bodies.has(walls()[0].body), "%d hold" % live.size())


func _fire() -> void:
	start(WALL % ["Pine", .12])
	g.fire.ignite(Vector3(-.9, .6, 0)) if g.fire.has_method("ignite") else null
	var t = g.fire.things[1]
	for s in t.spots:
		if s.w.distance_to(Vector3(-.9, .6, 0)) < .9:
			g.fire.light(s, 1.0)
	for i in 120:
		g.tick(DT)
	hit(walls()[0], 2500.0, Vector3(.6, 1.2, .1))
	for i in 120:
		g.tick(DT)
	t = g.fire.things.get(int(walls()[0].p.id))
	ok("what burns goes on burning", t != null and t.hot and g.fire.burning.any(func(s): return s.t == t), "%d spots" % (t.spots.size() if t else 0))


## a boulder at 20 m/s goes through and loses speed
func _fly() -> void:
	for mat in ["Pine", "Stone"]:
		start(WALL % [mat, .12 if mat == "Pine" else .4])
		var b = g.make_loose({k = "stone", size = 50.0}, Vector3(0, 1.3, 4))
		b.shy = 0.0
		b.v = Vector3(0, 1.5, -20)
		b.fly = true
		for i in 60:
			g.tick(DT)
		var l := walls()
		print("     a stone of %d kg at 20 m/s against %s: now at z %.1f, %s" % [b.m, mat, b.p.z, "%d of %d pieces gone" % [gone(), M.grid(l[0].p).nu * M.grid(l[0].p).nv] if l.size() else "nothing stands"])
		ok("it breaks through or not, but hurts it", gone() != 0)


## how long the computer needs for it
func _speed() -> void:
	start(WALL.replace("-1.5", "-4").replace("1.5", "4") % ["Oak", .2])
	var t0 := 0.0
	var t1 := 0.0
	var n := 0
	for i in 20:
		var w: M.Live = walls()[0]
		var at := Vector3(-3.5 + i * .35, 1.2, .1)
		var t := Time.get_ticks_usec()
		var r := hit(w, 250.0, at, "axe")
		t0 = maxf(t0, (Time.get_ticks_usec() - t) / 1000.0)
		t = Time.get_ticks_usec()
		hit(walls()[0], 2500.0, at, "axe")
		t1 = maxf(t1, (Time.get_ticks_usec() - t) / 1000.0)
		n += 1
	var most := 0.0
	var sum := 0.0
	for i in 120:
		var t := Time.get_ticks_usec()
		g.tick(DT)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		most = maxf(most, ms)
		sum += ms / 120.0
	ok("8 m of wall, 20 holes", sum < 8.0 and t1 < 25.0, "a notch %.1f ms, a hole %.1f ms, then %.1f ms a step (at most %.1f)" % [t0, t1, sum, most])
