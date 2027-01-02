extends SceneTree
## Wood bends before it breaks, springs back, and shoots.
## godot --headless --path . --script res://tests/flex.gd -- [load] [kinds] [snap] [blow] [post] [loose] [hold] [stone]
## Pictures, with a window: -- pics <folder> [names]

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")
const R := preload("res://scripts/rules.gd")
const DT := 1.0 / 60.0
const TWO := '{"id":1,"k":"wall","mat":"Oak","a":[-3.1,0,-0.6],"b":[-3.1,0,0.6],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"wall","mat":"Oak","a":[3.1,0,-0.6],"b":[3.1,0,0.6],"h":2.0,"th":0.3,"dug":true}'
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


## a beam lies across two walls, nailed at one end, free to slide at the other
func beam(t: int, mat := "Oak", flex := 100, more := "", kind := "beam") -> String:
	return '{"id":9,"k":"%s","mat":"%s","t":%d,"flex":%d,"a":[-3.3,%f,0],"b":[3.3,%f,0],"dug":false%s}' % [kind, mat, t, flex, 2.0 + t / 200.0, 2.0 + t / 200.0, more]


const NAIL := '{"k":"hinge","p":9,"q":1,"at":[-3.1,2.0,0],"ax":[0,0,1],"col":"none"},{"k":"hinge","p":9,"q":2,"at":[3.1,2.0,0],"ax":[0,0,1],"col":"none"}'


func live(id := 9) -> M.Live:
	for l in g.mach.live.values():
		if int(l.p.id) == id:
			return l
	return null


func from_(id := 9) -> Array:
	return g.mach.live.values().filter(func(l): return int(l.p.get("was", -1)) == id)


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
	for w in what if what.size() else ["load", "kinds", "snap", "blow", "post", "loose", "hold", "stone"]:
		call("_" + w)
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


func _load() -> void:
	start(TWO + "," + beam(20), NAIL)
	var l := live()
	ok("a long beam is made of pieces", l.segs.size() >= 3, "%d" % l.segs.size())
	ticks(150)
	var y0 := l.body.p.y
	var w: float = M.load_of(l)
	var cap: float = l.body.bcap_s[0] * M.strong(l.p)
	var F := cap * 4.0 / 6.2 * .5
	press(l, F, 200)
	var down := y0 - l.body.p.y
	var want: float = .5 * M.Flex.sag(l.p) * 36.0 / 39.7
	ok("half of what it can carry bends it half as far as it can go", absf(down - want) < want * .3, "%.3f m, theory %.3f m, load %.2f of which its own weight %.2f" % [down, want, M.load_of(l), w])
	ok("and it does not break", live() != null)
	ticks(240)
	ok("without the load it is straight again", absf(l.body.p.y - y0) < .01, "%.4f m" % (l.body.p.y - y0))


## somebody leans on its middle, harder and harder
func press(l: M.Live, F: float, n: int) -> void:
	for i in n:
		for b in g.sim.bodies:
			b.press_f = 0.0
		l.body.press = l.body.p
		l.body.press_f = F * minf(1.0, i / 60.0)
		M.Flex.step(g.mach, DT)
		g.sim.simulate(DT)


func _kinds() -> void:
	var out := []
	for x in [["Pine", 100], ["Oak", 100], ["Ironwood", 100], ["Oak", 300], ["Oak", 0]]:
		start(TWO + "," + beam(20, x[0], x[1]), NAIL)
		ticks(90)
		var l := live()
		press(l, 6000.0, 150)
		out.append([x[0], x[1], snappedf(2.1 - l.body.p.y, .001), l.segs.size()])
	ok("pine bends more than oak, oak more than ironwood, a higher number more, 0 not at all", out[0][2] > out[1][2] and out[1][2] > out[2][2] and out[3][2] > out[1][2] * 1.8 and out[4][2] < .01, str(out))


func _snap() -> void:
	start(TWO + "," + beam(12), NAIL)
	ticks(90)
	var far := 0.0
	var kg := 0.0
	var b := stone(1500.0, Vector3(0, 2.75, 0))
	var n := 0
	while live() and n < 300:
		far = maxf(far, 2.06 - live().body.p.y)
		n += 1
		ticks(1)
	ok("too much weight: it bends, then snaps in two", live() == null and far > .1 and from_().size() == 2, "after %.2f s, %.2f m down, pieces %s" % [n * DT, far, from_().map(func(l): return [snappedf(l.p.b[0], .01), l.segs.size()])])
	var fast := 0.0
	for i in 200:
		ticks(1)
		for x in g.sim.bodies:
			if x.im > 0.0 and not x.part and x != b:
				fast = maxf(fast, x.v.length())
	ok("the halves stay sane", fast < 25.0, "%.1f m/s at most" % fast)


func _blow() -> void:
	start(TWO + "," + beam(20), NAIL)
	ticks(90)
	var b := stone(700.0, Vector3(.2, 7.5, 0))
	b.v = Vector3(0, -11, 0)
	ticks(60)
	ok("a great stone that falls on it breaks it", live() == null, str(g.hud.last()))
	start(TWO + "," + beam(20), NAIL)
	ticks(90)
	b = stone(25.0, Vector3(.2, 3.5, 0))
	ticks(200)
	ok("a small one does not", live() != null, "load %.2f" % (M.load_of(live()) if live() else 9.9))
	var l := live()
	var n := 0
	while live() and n < 40:
		n += 1
		g._hurt_part(l, 900.0, Vector3(1.0, 2.1, .1), Vector3(0, 0, -1), {k = "axe", mat = "Iron"})
		ticks(2)
	var cut := from_().map(func(x): return snappedf(x.p.b[0], .01))
	ok("an axe cuts it through where it hits", cut.size() == 2 and (absf(cut[0] - 4.3) < .12 or absf(cut[1] - 4.3) < .12), "after %d blows, %s" % [n, cut])
	ticks(120)


func _post() -> void:
	start('{"id":9,"k":"beam","mat":"Oak","t":14,"flex":100,"a":[0,0,0],"b":[0,4.4,0],"dug":true,"dig":true}')
	ticks(90)
	var l := live()
	ok("a post bends too", l.segs.size() >= 3 and l.segs[0].im == 0.0, "%d pieces" % l.segs.size())
	var top: S.Body = l.segs[-1]
	var x0 := top.p.x
	var F: float = l.body.bcap_s[0] * M.strong(l.p) / 4.2 * .6
	for i in 120:
		g.sim.vpush(top, Vector3(0, top.bl * .5, 0), Vector3(F * DT * minf(1.0, i / 80.0), 0, 0))
		ticks(1)
	var out_ := top.p.x - x0
	var fast := 0.0
	var back := 0.0
	for i in 200:
		ticks(1)
		fast = maxf(fast, top.v.length())
		back = minf(back, top.p.x - x0)
	ok("pulled aside it springs back", out_ > .2 and fast > 1.5 and back < -.03 and absf(top.p.x - x0) < .05, "%.2f m aside, back at %.1f m/s, %.2f beyond, at rest %.3f" % [out_, fast, back, top.p.x - x0])


func _loose() -> void:
	for flex in [0, 100]:
		_drop(flex)


func _drop(flex: int) -> void:
	var how := "a beam (%d) " % flex
	# low walls: from two metres up even a stiff beam breaks when it falls
	start(TWO.replace('"h":2.0', '"h":0.7') + "," + beam(12, "Oak", flex).replace("2.06", "0.76"), NAIL.replace("2.0", "0.7"))
	ticks(90)
	for j in g.sim.joints:
		if j.link:
			j.dead = true
	var fast := 0.0
	for i in 60:
		ticks(1)
		for x in M.solids(live()) if live() else []:
			fast = maxf(fast, x.v.length())
	ok(how + "whose nails are gone stays on its walls", live() != null and fast < 3.0 and live().body.p.y > .6, "%.1f m/s" % fast)
	if not live():
		return
	if flex:
		ok("it still sags", live().segs.size() > 0 and M.Flex.crook(live()) > .03, "%.3f m" % M.Flex.crook(live()))
		g.me.root.p = Vector3(0, 0, .9)
		ok("and you could take it", g._loose(live().segs[1]))
	if not flex:
		return
	for x in M.solids(live()):
		x.v.z -= 3.0
	ticks(260)
	var l := live()
	if not l:
		return ok(how + "falls off without breaking", false, str(g.hud.last()))
	ok(how + "that lies on the ground can be picked up", l.segs.is_empty() and g._loose(l.body) and l.body.p.y < .3, "%d pieces, %d kg, y %.2f" % [l.segs.size(), int(l.body.m), l.body.p.y])


## you stand on a plank
func _hold() -> void:
	start(TWO + "," + '{"id":9,"k":"beam","mat":"Oak","t":6,"t2":40,"flex":150,"a":[-3.3,2.03,0],"b":[3.3,2.03,0],"dug":false}', NAIL)
	ticks(90)
	var l := live()
	var y0 := l.body.p.y
	g.me.root.p = Vector3(0, 0, 0)
	g.me.y = 2.1
	ticks(200)
	ok("a plank gives under your feet and holds you", live() != null and y0 - l.body.p.y > .05 and g.me.y > 1.2, "%.2f m, you stand at %.2f, load %.2f" % [y0 - l.body.p.y, g.me.y, M.load_of(l)])


func _stone() -> void:
	# a floor of boards
	start('{"id":1,"k":"wall","mat":"Oak","a":[-2,0,-1.2],"b":[-2,0,1.2],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"wall","mat":"Oak","a":[2,0,-1.2],"b":[2,0,1.2],"h":2.0,"th":0.3,"dug":true},{"id":9,"k":"platform","mat":"Oak","th":0.12,"flex":100,"a":[-2.2,2.12,-1],"b":[2.2,2.12,1],"dug":false}',
		'{"k":"nail","p":9,"q":1,"at":[-2,2.0,0],"col":"none"},{"k":"nail","p":9,"q":2,"at":[2,2.0,0],"col":"none"}')
	ticks(90)
	var l := live()
	var y0 := l.body.p.y
	stone(250.0, Vector3(0, 2.5, 0))
	ticks(200)
	ok("a floor sinks under a stone", live() != null and y0 - l.body.p.y > .01, "%.3f m, %d pieces, load %.2f" % [y0 - l.body.p.y if live() else 0.0, l.segs.size(), M.load_of(l)])
	g._hurt_part(l, 4000.0, Vector3(1.0, 2.1, .3), Vector3(0, -1, 0), {k = "log", mat = "Oak"})
	var f: Array = g.mach.live.values().filter(func(x): return x.p.k == "platform")
	var fast := 0.0
	for i in 120:
		ticks(1)
		for x in f:
			if x.body and not x.body.gone:
				fast = maxf(fast, x.body.v.length())
	ok("a hole in it, and the rest stays where it is", f.size() == 1 and f[0].p.has("gone") and fast < 4.0, "%d pieces, %.1f m/s" % [f.size(), fast])


# ---------------------------------------------------------------- pictures

func shot(to: String, eye: Vector3, at: Vector3) -> void:
	g.cam.global_position = eye
	g.cam.look_at(at)
	g.set_process(false)
	g.frame(1.0)
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(to)


func _pics(_dir: String, _names: Array) -> void:
	pass
