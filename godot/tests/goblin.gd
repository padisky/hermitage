extends SceneTree
## Goblins: they come from behind, run when one of them dies, bleed like men, cut ropes and springs, and pull off gears, wheels and axles' gears.
## godot --headless --path . --script res://tests/goblin.gd -- [sneak] [body] [rope] [spring] [chain] [high] [gear] [axle] [wagon] [fall] [caught]

const F := preload("res://scripts/fighter.gd")
var g
var bad := 0


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


## a machine, and you far away from it with your back turned
func start(parts: String, links := "", far := -14.0) -> void:
	g.stop()
	g.mach.from_text('{"parts":[%s],"links":[%s]}' % [parts, links])
	g.play()
	g.slow_on = false
	g.me.will = 50.0
	for i in 20:
		g.tick(1.0 / 60.0)
	g.me.root.p = Vector3(far, 0, 0)
	g.me.yaw = PI
	g.yaw = PI * .5


const POST := '{"id":1,"k":"beam","mat":"Oak","a":[0,0,0],"b":[0,2.6,0],"t":20,"dug":true}'
const GEAR := '{"id":%d,"back":false,"crank":false,"dug":false,"k":"gear","mat":"Oak","n":[0,0,1],"odd":false,"on":%d,"rad":%f,"teeth":12,"smooth":%s,"wheel":%s,"wide":0.14,"a":[%f,%f,%f]}'


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	seed(4)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	for w in what if what.size() else ["sneak", "body", "rope", "spring", "chain", "high", "gear", "axle", "wagon", "fall", "caught"]:
		match w:
			"sneak":
				_sneak()
			"body":
				_body()
			"rope":
				start(POST + ',{"id":3,"k":"beam","mat":"Oak","a":[0,2.5,0],"b":[1.6,2.5,0],"t":16}',
					'{"k":"nail","p":1,"q":3,"at":[0,2.5,0],"col":"none"},{"k":"rope","kind":"Rope","slack":0,"nodes":[{"p":1,"at":[0.1,1.9,0]},{"p":0,"at":[2.4,0,0]}]}')
				_job(w, func(): return g.sim.ropes.all(func(r): return r.dead))
			"spring", "chain":
				start(POST, ('{"k":"spring","rest":80,"power":4,"nodes":[{"p":1,"at":[0.1,1.9,0]},{"p":0,"at":[2.4,0,0]}]}' if w == "spring"
					else '{"k":"rope","kind":"Chain","slack":0,"nodes":[{"p":1,"at":[0.1,1.9,0]},{"p":0,"at":[2.4,0,0]}]}'))
				_job(w, func(): return g.sim.ropes.all(func(r): return r.dead))
			"high":
				start(POST, '{"k":"rope","kind":"Rope","slack":0,"nodes":[{"p":1,"at":[0.1,2.5,0]},{"p":0,"at":[0.1,2.5,0]}]}'.replace("[0.1,2.5,0]}]", "[1.6,2.3,0]}]"))
				_job(w, func(): return g.sim.ropes.all(func(r): return r.dead))
			"gear":
				start(POST + "," + GEAR % [2, 1, .5, "false", "false", 0, 1.1, .2])
				_job(w, func(): return not g.sim.joints.any(func(j): return j.kind == "hinge" and not j.dead))
			"axle":
				start(POST + ',{"id":3,"k":"axle","mat":"Oak","a":[0,1.1,-0.4],"b":[0,1.1,0.8],"t":8},' + GEAR % [2, 3, .5, "false", "false", 0, 1.1, .6])
				_job(w, func(): return not g.sim.joints.any(func(j): return j.kind == "hinge" and not j.dead and j.b.pt.get("k") == "gear"))
			"wagon":
				var l := '{"id":1,"k":"platform","mat":"Oak","a":[-1,0.6,-0.6],"b":[1,0.6,0.6],"t":8}'
				l = '{"id":1,"k":"beam","mat":"Oak","a":[-1.3,0.5,0],"b":[1.3,0.5,0],"t":14}'
				var i := 2
				var n := []
				for x in [-1.3, 1.3]:
					l += ',{"id":%d,"k":"beam","mat":"Oak","a":[%f,0.5,-1],"b":[%f,0.5,1],"t":14}' % [i, x, x]
					n.append('{"at":[%f,0.5,0],"col":"none","k":"nail","p":1,"q":%d}' % [x, i])
					for z in [-1.16, 1.16]:
						l += "," + GEAR % [i + (1 if z < 0 else 2), i, .5, "true", "true", x, .5, z]
					i += 3
				start(l, ",".join(n))
				_job(w, func(): return g.sim.joints.filter(func(j): return j.kind == "hinge" and not j.dead).size() < 4)
			"fall":
				_shot_down()
			"caught":
				start(POST, '{"k":"rope","kind":"Rope","slack":0,"nodes":[{"p":1,"at":[0.1,1.9,0]},{"p":0,"at":[2.4,0,0]}]}')
				_caught()
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


## a gang finds the machine and takes it apart behind your back
func _job(w: String, done: Callable) -> void:
	var l: Array = g.call_goblins()
	for i in l.size():
		l[i].root.p = Vector3(6.0 + i, 0, 3.0 - i * 2.0)
		l[i].brain.gang.next = 99.0 # nobody jumps you meanwhile
	var t := 0.0
	var at_it := 0.0
	var who := ""
	var off := 0.0
	while t < 40.0 and not done.call():
		g.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		for f in l:
			if not f.job.is_empty():
				at_it += 1.0 / 60.0
				who = f.arm
				off = maxf(off, _gap(f) if f.main_t and f.job.t > .6 else 0.0)
	var top := 0.0
	for i in 90:
		g.tick(1.0 / 60.0)
		for b in g.sim.bodies:
			if not b.part and b.im > 0.0:
				top = maxf(top, b.v.length())
	if w == "chain":
		return ok("a chain is too hard for them", not done.call())
	ok(w + " gone", done.call(), "after %.1f s, %.1f s of work with a %s, tool at most %.2f m off. Fastest thing afterwards %.1f m/s" % [t, at_it, who, off, top])


## how far the tool is from the spot it works at
func _gap(f: F) -> float:
	var a: Vector3 = f.main_t.hand()
	var d: Vector3 = f.main_t.tip() - a
	return (a + d * clampf((f.job.at - a).dot(d) / d.length_squared(), 0.0, 1.0)).distance_to(f.job.at)


func _sneak() -> void:
	start("", "", 0.0)
	var l: Array = g.call_goblins()
	ok("a gang", l.size() >= 3)
	var me: F = g.me
	var t := 0.0
	while t < 40.0 and not l.any(func(f): return f.act.has("W")):
		g.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	var f: F = l.filter(func(x): return x.act.has("W"))[0] if t < 40.0 else l[0]
	ok("the first stab comes from behind", F.Goblin._front(me, f) < .2, "after %.1f s, front %.2f" % [t, F.Goblin._front(me, f)])
	while t < 60.0 and f.brain.mode != "back":
		g.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	for i in 60:
		g.tick(1.0 / 60.0)
	ok("then it is off again", f.pos().distance_to(me.pos()) > 2.6, "%.1f m" % f.pos().distance_to(me.pos()))
	f.sever("head", Vector3(2, 2, 0))
	f.dead = true
	f.finish("x")
	for i in 20:
		g.tick(1.0 / 60.0)
	ok("one dies, others run", l.any(func(x): return x != f and x.brain.mode == "flee"), str(l.map(func(x): return x.brain.mode)))


func _body() -> void:
	start("", "", 0.0)
	var l: Array = g.call_goblins()
	for f in l:
		f.brain.foe = false
	var hit := func(f: F, n: String, k: String, j: float, at := Vector3.ZERO) -> Dictionary:
		var p = f.P[n]
		var w: Dictionary = F.R.WEAPONS[k].w.duplicate()
		w.M = f.C.M
		w.tough = f.tough
		if w.sharp == 0.0:
			w.blunt = .6
		var v := sqrt(2.0 * j / 2.5)
		var h: Dictionary = f.strike_at(p, p.b.to_w(at), w, 2.5, v, at.z)
		f.land(p, null, F.R.arm_item(k), p.b.to_w(at), Vector3(1, 0, 0), 2.5, v, h, {sharp = w.sharp > 0.0, by_hand = true, melee = true, j = Vector3(8, 0, 0)})
		return h
	var h: Dictionary = hit.call(l[0], "forearm_L", "sword", 200.0)
	ok("a sword takes an arm off", l[0].P.forearm_L.loose or l[0].P.forearm_L.gone, str(h.severed))
	h = hit.call(l[1], "head", "sword", 360.0, Vector3(-.08, -.085, 0))
	ok("and a head", l[1].P.head.loose, str(h.out.map(func(o): return "%s %s" % [o.n, o.state])))
	h = hit.call(l[2], "chest", "knife", 40.0, Vector3(-.09, .02, .03))
	ok("a knife in the chest makes it bleed", l[2].bleed > 0.0, "%.3f" % l[2].bleed)
	for i in 60 * 40:
		g.tick(1.0 / 60.0)
	ok("they die like men", l[1].dead and (l[0].dead or l[0].rag or l[0].blood < l[0].C.blood - .2), str(l.map(func(f): return [f.dead, snappedf(f.blood, .1)])))


## struck while it hangs from a rope, it falls down
func _shot_down() -> void:
	start(POST, '{"k":"rope","kind":"Rope","slack":0,"nodes":[{"p":1,"at":[0.1,2.5,0]},{"p":0,"at":[1.6,2.3,0]}]}')
	var f: F = g.call_goblins()[0]
	f.root.p = Vector3(3, 0, 0)
	f.brain.gang.next = 99.0
	var top := 0.0
	for i in 60 * 12:
		g.tick(1.0 / 60.0)
		top = maxf(top, f.y)
		if f.job.get("hang", false) and f.job.t > .5:
			break
	f.carry(Vector3(150, 0, 0), f.pos() + Vector3(0, .8, 0))
	for i in 60:
		g.tick(1.0 / 60.0)
	ok("knocked off a rope, it falls", top > .5 and f.y < .3 and f.job.is_empty() and not g.sim.ropes[0].dead, "%.1f m up, then %.1f" % [top, f.y])


func _caught() -> void:
	var l: Array = g.call_goblins()
	for i in l.size():
		l[i].root.p = Vector3(5.0 + i, 0, 3.0 - i * 2.0)
		l[i].brain.gang.next = 99.0
	var t := 0.0
	while t < 25.0 and not l.any(func(f): return not f.job.is_empty()):
		g.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	var f: F = l.filter(func(x): return not x.job.is_empty())[0]
	g.me.root.p = f.pos() + Vector3(-3, 0, 0)
	g.me.yaw = 0.0
	g.yaw = -PI * .5
	for i in 20:
		g.tick(1.0 / 60.0)
	ok("caught at the rope, it runs", f.brain.mode == "flee" and f.job.is_empty() and not g.sim.ropes[0].dead, f.brain.mode)
