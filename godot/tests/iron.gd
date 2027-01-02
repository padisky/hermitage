extends SceneTree
## Iron gives way and stays bent, and the blades you can build cut.
## godot --headless --path . --script res://tests/iron.gd -- [load] [stone] [post] [tear] [blow] [hold] [sheet] [gear]
## Pictures, with a window: -- pics <folder> [names]

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")
const R := preload("res://scripts/rules.gd")
const DT := 1.0 / 60.0
const TWO := '{"id":1,"k":"wall","mat":"Stone","a":[-2.1,0,-0.6],"b":[-2.1,0,0.6],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"wall","mat":"Stone","a":[2.1,0,-0.6],"b":[2.1,0,0.6],"h":2.0,"th":0.3,"dug":true}'
var g
var bad := 0


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func start(parts: String, links := "") -> void:
	g.stop()
	if not g.mach.from_text('{"parts":[%s],"links":[%s]}' % [parts, links]):
		print("BAD  the plan of this test is broken")
	g.play()
	g.slow_on = false
	g.me.will = 50.0
	g.me.root.p = Vector3(0, 0, 12)


func ticks(n: int) -> void:
	for i in n:
		g.tick(DT)


func beam(t: int, more := "", kind := "beam") -> String:
	return '{"id":9,"k":"%s","mat":"Iron","t":%d,"a":[-2.3,%f,0],"b":[2.3,%f,0],"dug":false%s}' % [kind, t, 2.0 + t / 200.0, 2.0 + t / 200.0, more]


func live(id := 9) -> M.Live:
	for l in g.mach.live.values():
		if int(l.p.id) == id or int(l.p.get("was", 0)) == id and l.p.has("gone"):
			return l
	return null


func stone(kg: float, at: Vector3) -> S.Body:
	return g.make_loose({k = "stone", size = 200.0 * pow(kg / (4.19 * 2600.0), 1.0 / 3.0)}, at)


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	seed(3)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	if what.size() and what[0] == "pics":
		await _pics(what[1], what.slice(2))
		return quit()
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	for w in what if what.size() else ["load", "stone", "post", "tear", "blow", "hold", "sheet", "gear"]:
		call("_" + w)
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


func crook() -> float:
	return M.Flex.crook(live())


## it carries a heavy thing without a sign, under a heavier one it sinks, and stays sunk when that is gone
func _load() -> void:
	var out := []
	for kg in [0.0, 600.0, 2200.0, 5000.0]:
		start(TWO + "," + beam(10))
		ticks(30)
		var b := stone(maxf(kg, 20.0), Vector3(0, 2.1 + pow(maxf(kg, 20.0) / (4.19 * 2600.0), 1.0 / 3.0), 0))
		if kg == 0.0:
			g.drop_thing(b)
		b.damp = 3.0
		var held := 0.0
		for i in 240:
			ticks(1)
			held = crook() if live() else 9.0
		if kg > 0.0:
			g.drop_thing(b)
		ticks(120)
		out.append([kg, held, crook() if live() else 9.0, live().segs.reduce(func(a, x): return maxf(a, x.v.length()), 0.0)])
	ok("a thick beam carries 600 kg and is straight again", out[1][2] < .02, str(out))
	ok("under more it bends, and stays bent", out[2][2] > .05 and out[3][2] > out[2][2])


func _stone() -> void:
	for t in [6, 10, 20]:
		start(TWO + "," + beam(t))
		ticks(30)
		var b := stone(400.0, Vector3(.1, 6.5, 0))
		var fast := 0.0
		for i in 200:
			ticks(1)
			for x in g.sim.bodies:
				if x.im > 0.0 and not x.part and x != b:
					fast = maxf(fast, x.v.length())
		print("     %d cm: crook %.2f m, fastest %.1f, worn %s" % [t, crook() if live() else -1.0, fast, worn()])


func worn() -> Array:
	return g.sim.joints.filter(func(j): return j.yield_.x > 0.0).map(func(j): return snappedf(j.worn, .01))


func _post() -> void:
	start('{"id":9,"k":"beam","mat":"Iron","t":8,"a":[0,0,0],"b":[0,3.5,0],"dug":true}')
	ticks(30)
	var top: S.Body = live().segs[-1]
	for i in 90:
		g.sim.vpush(top, Vector3(0, top.bl * .5, 0), Vector3(4500.0 * DT * minf(1.0, i / 60.0), 0, 0))
		ticks(1)
	ticks(120)
	var p := top.to_w(Vector3(top.bl * .5, 0, 0))
	print("     post: top now at %s, worn %s" % [p, worn()])


## bent to and fro it tears in two, and the halves stay bent
func _tear() -> void:
	start('{"id":9,"k":"beam","mat":"Iron","t":8,"a":[0,0,0],"b":[0,3.5,0],"dug":true}')
	ticks(30)
	var n := 0
	var way := 1.0
	while live() and n < 2400:
		var top: S.Body = live().segs[-1]
		if top.p.x * way > 1.0:
			way = -way
		g.sim.vpush(top, Vector3(0, top.bl * .5, 0), Vector3(way * 5500.0 * DT, 0, 0))
		ticks(1)
		n += 1
	var fast := 0.0
	for i in 120:
		ticks(1)
		for x in g.sim.bodies:
			if x.im > 0.0 and not x.part:
				fast = maxf(fast, x.v.length())
	ok("bent to and fro it tears in the end", live() == null and n > 80, "after %.1f s, pieces %s, at most %.1f m/s" % [n * DT, g.mach.live.values().filter(func(l): return l.p.k == "beam").map(func(l): return l.segs.size()), fast])


## the troll's club, a stone, an axe
func _blow() -> void:
	start('{"id":9,"k":"beam","mat":"Iron","t":8,"a":[0,0,0],"b":[0,3.5,0],"dug":true}')
	ticks(30)
	var at := Vector3(-.05, 2.0, 0)
	var s: S.Body = M.near(live(), at)
	M.Iron.shove(g.mach, live(), s, at, Vector3.RIGHT, 5700.0)
	g._hurt_part(live(), 9000.0, at, Vector3.RIGHT, {k = "log", mat = "Oak"})
	ticks(120)
	ok("the troll's club bends a post and leaves a dent, it does not break", live() != null and live().segs[-1].p.x > .3 and live().cuts.size() == 1, "its top is %.2f m off, worn %s" % [live().segs[-1].p.x if live() else -1.0, worn()])
	for i in 30:
		g._hurt_part(live(), 900.0, Vector3(-.05, 1.2, 0), Vector3.RIGHT, {k = "axe", mat = "Iron"})
	ok("an axe does not get through", live() != null and live().cuts.size() <= 3)


## a bent rod in your hands keeps its shape, and so it does on the ground
func _hold() -> void:
	start('{"id":9,"k":"beam","mat":"Iron","t":5,"a":[-1.2,0.1,0],"b":[1.2,0.1,0],"dug":false}')
	ticks(20)
	for s in live().segs:
		g.sim.vpush(s, Vector3.ZERO, Vector3(0, 0, 30.0 * s.m * (absf(s.off.x) - .3)))
	ticks(90)
	var was := crook()
	M.Flex.stiffen(g.mach, live())
	var b := live().body
	ticks(60)
	ok("a bent rod stays bent in your hands", was > .05 and live().segs.is_empty() and live().bent.size() == 5 and b.ca.size() == 5, "crook %.2f m, %d pieces, lies at %.2f m, %.1f m/s" % [was, live().bent.size(), b.p.y, b.v.length()])


func _sheet() -> void:
	start('{"id":1,"k":"wall","mat":"Iron","a":[-1.5,0,0],"b":[1.5,0,0],"h":2.0,"th":0.06,"dug":true}')
	ticks(5)
	var n := 0
	while live(1) and not live(1).p.has("gone") and n < 40:
		g._hurt_part(live(1), 700.0, Vector3(.3, 1.2, .03), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
		ticks(2)
		n += 1
		if n == 1:
			ok("a plate bulges first", live(1).cuts.size() == 1 and not live(1).p.has("gone"))
	ok("and tears open in the end", live(1) != null and live(1).p.has("gone"), "after %d blows" % n)


func _gear() -> void:
	start('{"id":1,"k":"wall","mat":"Oak","a":[-1.5,0,0],"b":[1.5,0,0],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"gear","mat":"Iron","teeth":24,"a":[0,1.3,0.25],"n":[0,0,1],"on":1}')
	ticks(5)
	var n := 0
	var most := 0.0
	while live(2) and n < 60:
		most = live(2).p.get("warp", 0.0)
		g._hurt_part(live(2), 6000.0, Vector3(.1, 1.4, .3), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
		ticks(2)
		n += 1
	var left: Array = g.mach.live.values().filter(func(l): return l.p.has("disc"))
	ok("a gear warps, then falls off in one piece", n > 1 and most > 0.0 and left.size() == 1, "after %d blows, warped %.2f before" % [n, most])


# ---------------------------------------------------------------- pictures

var dir := ""
var eye := Vector3.ZERO
var at_ := Vector3.ZERO


func shot(n: String) -> void:
	g.set_process(true)
	await process_frame
	await process_frame
	for i in 3:
		await process_frame
		g.set_process(false)
		g.cam.global_position = eye
		g.cam.look_at(at_)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + n + ".png")


func see(from: Vector3, to: Vector3) -> void:
	eye = from
	at_ = to


func _pics(to: String, names: Array) -> void:
	dir = to
	for n in names:
		match n:
			"beam":
				start(TWO + "," + beam(10, ',"t2":24'))
				ticks(30)
				var b := stone(900.0, Vector3(.1, 5.0, 0))
				ticks(160)
				g.drop_thing(b)
				ticks(30)
				see(Vector3(.5, 2.4, 5.0), Vector3(0, 1.4, 0))
			"post":
				start('{"id":9,"k":"beam","mat":"Iron","t":8,"a":[0,0,0],"b":[0,3.5,0],"dug":true},{"id":8,"k":"log","mat":"Iron","t":8,"a":[1.5,0,0],"b":[1.5,3.5,0],"dug":true}')
				ticks(30)
				for i in [9, 8]:
					for k in 2:
						var at := Vector3(-.05 + (1.5 if i == 8 else 0.0), 2.0 - k, 0)
						M.Iron.shove(g.mach, live(i), M.near(live(i), at), at, Vector3.RIGHT, 5700.0)
						g._hurt_part(live(i), 9000.0, at, Vector3.RIGHT, {k = "log", mat = "Oak"})
						ticks(60)
				see(Vector3(-1.0, 1.9, 4.5), Vector3(1, 1.4, 0))
			"plate":
				start('{"id":1,"k":"wall","mat":"Iron","a":[-1.8,0,0],"b":[1.8,0,0],"h":2.2,"th":0.06,"dug":true}')
				ticks(5)
				for x in [[.9, 1.5, 2], [-1.1, 1.2, 9], [-.2, .7, 1]]:
					for i in x[2]:
						if live(1):
							g._hurt_part(live(1), 700.0, Vector3(x[0], x[1], .03), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
				ticks(60)
				see(Vector3(.9, 1.7, 3.4), Vector3(0, 1.1, 0))
			"gear":
				start('{"id":1,"k":"wall","mat":"Oak","a":[-1.5,0,0],"b":[1.5,0,0],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"gear","mat":"Iron","teeth":24,"a":[-.6,1.3,0.25],"n":[0,0,1],"on":1},{"id":3,"k":"gear","mat":"Iron","teeth":24,"a":[0.6,1.3,0.25],"n":[0,0,1],"on":1}'.replace("-.6", "-0.6"))
				ticks(5)
				for i in 2:
					g._hurt_part(live(2), 5000.0, Vector3(-.4, 1.4, .3), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
				ticks(10)
				see(Vector3(-.3, 1.7, 2.2), Vector3(0, 1.3, 0))
		await shot(n)
