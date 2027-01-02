extends SceneTree
## Wood bends before it breaks, springs back, and shoots.
## godot --headless --path . --script res://tests/flex.gd -- [load] [kinds] [snap] [blow] [post] [loose] [hold] [stone] [fire] [groan] [rope] [ballista] [catapult]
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
	for w in what if what.size() else ["load", "kinds", "snap", "blow", "post", "loose", "hold", "stone", "fire", "groan", "rope", "ballista", "catapult"]:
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


## a stone that hangs from it gets heavier and heavier: it groans before it breaks, louder and louder, and is silent while it holds still
func _groan() -> void:
	start(TWO + "," + beam(14), NAIL)
	ticks(90)
	var l := live()
	var b := stone(150.0, Vector3(0, 1.7, 0))
	g.sim.joint("ball", l.body, b, l.body.p)
	var kg := 150.0
	var wait := 0
	var heard := []
	var high := 0.0
	var still := true
	while live() and kg < 4000.0:
		if M.load_of(l) < .65 or wait > 240:
			kg += 2.0
			b.set_mass(kg, Vector3.ONE * kg * .03)
		else:
			wait += 1
			b.v *= .8 # or it would bob up and down for a long time
		ticks(1)
		var p: AudioStreamPlayer3D = g.sfx._groans.get(l)
		if wait == 240:
			still = p == null
		if p and live():
			heard.append([M.load_of(l), p.volume_db])
			high = p.pitch_scale
	ok("bent wood groans before it snaps", heard.size() > 30 and heard[0][0] < .7 and heard[-1][0] > .9 and not live(), "from load %.2f and %.0f dB to %.2f and %.0f dB" % (heard[0] + heard[-1]) if heard else "never")
	ok("and is silent while it holds still", still)
	var tones := {}
	for x in [[6, 1.5], [14, 4.0], [24, 4.0], [24, 8.0], [60, 8.0]]:
		tones["%d cm, %.1f m" % x] = snappedf(M.Flex.tone({k = "beam", mat = "Oak", t = x[0], a = [0, 0, 0], b = [x[1], 0, 0]}), .01)
	tones["floor 3 x 4 m"] = snappedf(M.Flex.tone({k = "platform", mat = "Oak", th = .16, a = [0, 2, 0], b = [4, 2, 3]}), .01)
	var v: Array = tones.values()
	ok("thick and long wood groans deeper", v[0] > v[1] and v[1] > v[2] and v[2] > v[3] and v[3] > v[4] and absf(high / M.Flex.tone(l.p) - 1.0) < .05, "%s, heard %.2f" % [tones, high])
	ticks(30)
	ok("the groan ends when it breaks", not g.sfx.groaning().has(l))


## a stone that gets heavier and heavier hangs on a rope. The sounds are read from the players themselves
func _rope() -> void:
	var hang := func(high: float, slack: int):
		start('{"id":9,"k":"stone","a":[0,%f,0],"size":30,"dug":false}' % (high - 3.0), '{"k":"rope","kind":"Rope","slack":%d,"col":"none","nodes":[{"p":0,"at":[0,%f,0]},{"p":9,"at":[0,%f,0]}]}' % [slack, high, high - 2.85])
		ticks(60)
	var heard := func(k: String) -> int:
		return g.sfx._pool.filter(func(p): return p.playing and g.sfx._bank[k].has(p.stream)).size()
	hang.call(6.0, 0)
	var r: S.Rope = g.sim.ropes[0]
	var b: S.Body = live().body
	ok("a light load hangs without a sound", r.load > 0.0 and r.load < .25 and not g.sfx.groaning().has(r), "load %.2f" % r.load)
	var kg := b.m
	var first := []
	var last := []
	var pops := 0
	var was := 0
	var snap := 0
	var quiet := false
	for i in 4000:
		if r.felt < .5 or quiet:
			kg += 2.0
			b.set_mass(kg, Vector3.ONE * kg * .03)
		else: # held still for a while in the middle
			b.v *= .8
			was += 1
			quiet = was > 240
			ok("held still, it is silent", not g.sfx.groaning().has(r)) if quiet else null
		ticks(1)
		pops = maxi(pops, r.frayed)
		var p: AudioStreamPlayer3D = g.sfx._groans.get(r)
		if p and not r.dead:
			last = [r.load, p.volume_db, p.pitch_scale]
			first = last if first.is_empty() else first
		if r.dead:
			snap = heard.call("ropesnap")
			break
	ok("it creaks higher and louder the tighter it gets", first.size() and last[0] > .9 and last[1] > first[1] + 4.0 and last[2] > first[2] * 1.1, "load, dB, pitch: %.2f %.0f %.2f to %.2f %.0f %.2f" % (first + last) if first else "never")
	ok("its strands pop, then it snaps", r.dead and pops == 4 and snap == 1, "%d strands, at %d kg" % [pops, kg])
	ticks(20)
	ok("the creaking ends with it", not g.sfx.groaning().has(r))
	hang.call(3.1, 30)
	r = g.sim.ropes[0]
	for p in g.sfx._pool: # no real time passes in a test: the old ones would play on
		p.stop()
	g.cut_line(r, 5000.0, {k = "axe"}, Vector3(0, 2, 0))
	ok("a slack rope only tears when it is cut", r.dead and r.load < .12 and heard.call("ropepart") == 1 and heard.call("ropesnap") == 0, "load %.2f" % r.load)
	hang.call(6.0, 0)
	r = g.sim.ropes[0]
	r.load = .5
	g.cut_line(r, 5000.0, {k = "axe"}, Vector3(0, 5, 0))
	ok("a tight one snaps", heard.call("ropesnap") == 1)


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
		x.v.z -= 6.0
	ticks(260)
	var l := live()
	if not l:
		return ok(how + "falls off without breaking", false, str(g.hud.last()))
	ok(how + "that lies on the ground can be picked up", l.segs.is_empty() and g._loose(l.body) and l.body.p.y < .3, "%d pieces, %d kg, y %.2f" % [l.segs.size(), int(l.body.m), l.body.p.y])
	g.frame(1.0)
	l.body.p.y += 1.0
	l.body.lp = l.body.p
	g.frame(1.0)
	ok("and its picture comes along", l.node.position.distance_to(l.body.p) < .01 and l.bones != null and absf(l.bones.get_bone_pose_position(0).y) < .001)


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


## winds the winch of a ready-made machine as far as it goes, like a player who holds F
func draw(n := "") -> void:
	if n:
		g.stop()
		g.ed.load_ready(n)
		g.play()
		g.slow_on = false
		g.my_end = 999.0
		ticks(60)
	var w: M.Live = g.mach.live.values().filter(func(l): return l.p.k == "winch")[0]
	g.me.place(Vector3(w.p.a[0] - .9, 0, .9), 0.0)
	g.crank_start()
	var full := 0
	for i in 800:
		ticks(1)
		full = full + 1 if g.cranking.is_empty() or g.cranking.get("full") or g.cranking.still > .7 else 0
		if full > 20:
			break
	g.crank_stop()
	ticks(20)


## both draw, hold, shoot, stay whole and can be drawn again
func _shooter(n: String, least: float, far: float) -> void:
	draw(n)
	var bow: M.Live = g.mach.live.values().filter(func(l): return l.p.get("flex", 0) == 300)[0]
	var held := M.load_of(bow)
	ok("%s is drawn and holds" % n, held > .5 and held < .9 and M.Flex.crook(bow) > .2, "load %.2f, bent by %.2f m" % [held, M.Flex.crook(bow)])
	var s: S.Body = g.mach.live.values().filter(func(l): return l.p.k == "stone" or l.p.get("sharp", 0) == 90)[0].body
	var x0 := s.p.x
	g.trip(g.mach.live.values().filter(func(l): return l.p.k == "lever")[0])
	var fast := 0.0
	var to := 0.0
	for i in 240:
		ticks(1)
		fast = maxf(fast, s.v.length())
		if to == 0.0 and i > 15 and s.p.y < .3:
			to = s.p.x
	ok("it shoots", fast > least and to - x0 > far, "%.0f kg at %.1f m/s, %.1f m far, %.0f J" % [s.m, fast, to - x0, .5 * s.m * fast * fast])
	ok("the wood stays whole", g.mach.live.values().has(bow) and bow.segs.size() > 2)
	draw()
	ok("and can be drawn again", absf(M.load_of(bow) - held) < .12, "load %.2f" % M.load_of(bow))


## a bent beam can burn along its whole length, and breaks when the fire has eaten enough
func _fire() -> void:
	start(TWO + "," + beam(12, "Pine", 0), NAIL)
	var n: int = g.fire.things[9].spots.size()
	start(TWO + "," + beam(12, "Pine", 150), NAIL)
	ticks(90)
	var t = g.fire.things[9]
	ok("all of a bent beam can burn", t.spots.size() == n and n > 8, "%d places, stiff %d" % [t.spots.size(), n])
	for s in t.spots:
		if absf(s.l.x) < 1.3:
			s.left = .6
			g.fire.light(s, 1.0)
	var i := 0
	while live() and i < 3000:
		ticks(1)
		i += 1
	ok("it breaks when the fire has eaten enough", live() == null and i > 120, "after %d s" % (i / 60))


func _ballista() -> void:
	_shooter("Ballista", 14.0, 7.0)


func _catapult() -> void:
	_shooter("Catapult", 10.0, 8.0)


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
	for n in names if names.size() else ["beam", "plank", "snap", "worn", "post", "ballista", "catapult", "floor"]:
		match n:
			"beam":
				start(TWO + "," + beam(16), NAIL)
				ticks(90)
				press(live(), 9000.0, 130)
				see(Vector3(.5, 2.2, 6.0), Vector3(0, 1.7, 0))
			"plank":
				start(TWO + "," + '{"id":9,"k":"beam","mat":"Pine","t":6,"t2":40,"flex":200,"a":[-3.3,2.03,0],"b":[3.3,2.03,0],"dug":false}', NAIL)
				g.me.root.p = Vector3(0, 0, 0)
				g.me.y = 2.1
				ticks(160)
				see(Vector3(-2, 2.4, 6.0), Vector3(0, 1.9, 0))
			"snap":
				start(TWO + "," + beam(12), NAIL)
				ticks(90)
				stone(1500.0, Vector3(0, 2.75, 0))
				var k := 0
				while live() and k < 200:
					ticks(1)
					k += 1
				see(Vector3(.5, 2.0, 6.0), Vector3(0, 1.3, 0))
				await shot("snap_0")
				ticks(14)
				await shot("snap_1")
				ticks(150)
			"worn":
				start(TWO + "," + beam(18, "Pine", 250), NAIL)
				ticks(60)
				for x in [-1.1, -.9, 1.3]:
					g._hurt_part(live(), 110.0, Vector3(x, live().body.p.y + .1, .02), Vector3.DOWN, {k = "axe"})
				press(live(), 9000.0, 100)
				see(Vector3(.3, 2.6, 2.9), Vector3(0, 1.75, 0))
				await shot("worn_0")
				for s in g.fire.things[9].spots:
					if s.i in [5, 6]:
						s.left = .55
						g.fire.light(s, 1.0)
				ticks(150)
			"post":
				start('{"id":9,"k":"beam","mat":"Oak","t":14,"flex":200,"a":[0,0,0],"b":[0,4.4,0],"dug":true,"dig":true}')
				ticks(60)
				var top: S.Body = live().segs[-1]
				for i in 150:
					g.sim.vpush(top, Vector3(0, top.bl * .5, 0), Vector3(3200.0 * DT * minf(1.0, i / 90.0), 0, 0))
					ticks(1)
				see(Vector3(1.0, 2.2, 7.0), Vector3(.8, 2.0, 0))
			"ballista", "catapult":
				draw(n.capitalize())
				see(Vector3(.8, 3.6, 4.6) if n == "ballista" else Vector3(-2.6, 2.2, 6.0), Vector3(-.8, 1.0, 0) if n == "ballista" else Vector3(-2.6, 1.5, 0))
				await shot(n + "_drawn")
				if n == "ballista":
					see(Vector3(4.2, 2.6, 2.6), Vector3(-.3, 1.1, 0))
					await shot("ballista_front")
				g.trip(g.mach.live.values().filter(func(l): return l.p.k == "lever")[0])
				ticks(7 if n == "ballista" else 16)
				see(Vector3(.8, 3.6, 4.6) if n == "ballista" else Vector3(-2.6, 2.2, 6.0), Vector3(-.8, 1.0, 0) if n == "ballista" else Vector3(-2.6, 1.5, 0))
			"floor":
				start('{"id":1,"k":"wall","mat":"Oak","a":[-2,0,-1.2],"b":[-2,0,1.2],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"wall","mat":"Oak","a":[2,0,-1.2],"b":[2,0,1.2],"h":2.0,"th":0.3,"dug":true},{"id":9,"k":"platform","mat":"Oak","th":0.1,"flex":300,"a":[-2.2,2.1,-1],"b":[2.2,2.1,1],"dug":false}',
					'{"k":"nail","p":9,"q":1,"at":[-2,2.0,0],"col":"none"},{"k":"nail","p":9,"q":2,"at":[2,2.0,0],"col":"none"}')
				stone(900.0, Vector3(0, 2.8, 0))
				ticks(160)
				see(Vector3(1.5, 2.5, 5.0), Vector3(0, 1.9, 0))
		await shot(n)
