extends SceneTree
## Iron gives way and stays bent, and the blades you can build cut.
## godot --headless --path . --script res://tests/iron.gd -- [load] [stone] [post] [tear] [blow] [hold] [sheet] [gear] [tools] [blade] [axe] [saw] [flesh] [rope] [wall] [bench] [whirl] [foes] [ram] [thick]
## -- make  writes the ready-made "Saw bench" and "Whirling blades" again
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
	load("res://scripts/builds.gd").only = "" # everybody gets the ordinary body, or the numbers are not comparable
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	if what.size() and what[0] == "make":
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://machines/ready_made.json"))
		_bench_plan()
		d["Saw bench"] = JSON.parse_string(g.mach.to_text())
		_whirl_plan()
		d["Whirling blades"] = JSON.parse_string(g.mach.to_text())
		FileAccess.open("res://machines/ready_made.json", FileAccess.WRITE).store_string(JSON.stringify(d))
		return quit()
	if what.size() and what[0] == "pics":
		await _pics(what[1], what.slice(2))
		return quit()
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	for w in what if what.size() else ["load", "stone", "post", "tear", "blow", "hold", "sheet", "gear", "tools", "blade", "axe", "saw", "flesh", "rope", "wall", "bench", "whirl", "foes", "ram", "thick"]:
		call("_" + w)
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


func crook(id := 9) -> float:
	return M.Flex.crook(live(id))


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
	ok("under more it bends, and stays bent", out[2][2] > .05 and out[3][2] > .05)
	ok("it groans while it gives way", g.sfx._last.has("ironbend"))
	# the editor says so before you run it
	g.stop()
	g.mach.from_text('{"parts":[{"id":1,"k":"wall","mat":"Stone","a":[-4,0,-0.6],"b":[-4,0,0.6],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"wall","mat":"Stone","a":[4,0,-0.6],"b":[4,0,0.6],"h":2.0,"th":0.3,"dug":true},{"id":9,"k":"beam","mat":"Iron","t":4,"a":[-4.1,2.02,0],"b":[4.1,2.02,0],"dug":false}],"links":[{"k":"nail","p":9,"q":1,"at":[-4,2,0],"col":"none"},{"k":"nail","p":9,"q":2,"at":[4,2,0],"col":"none"}]}')
	var said: String = str(g.ed.test())
	ok("and the editor warns of it", "bend" in said, said.left(160))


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


## a box of thick iron with a stone of 37 t on it, as in the owner's picture
func thick_box(th: float) -> void:
	g.stop()
	g.mach.from_text('{"parts":[],"links":[]}')
	for x in [-1.4, 1.4]:
		for z in [-1.4, 1.4]:
			bar(Vector3(x, 0, z), Vector3(x, 1.5, z), 20, {mat = "Iron", dig = true})
	g.mach.add_part({k = "platform", mat = "Iron", th = th, a = [-1.7, 1.5 + th, -1.7], b = [1.7, 1.5 + th, 1.7]})
	g.mach.add_part({k = "stone", size = 300, a = [0, 3.02 + th, 0]})
	go()
	ticks(240)


## how thick it is counts: for what it carries, and for what a blow does to it
func _thick() -> void:
	var l := []
	for th in [.06, .2, 1.0]:
		thick_box(th)
		l.append(crook(5))
	ok("37 t bend a thin plate, a thick one stays straight", l[0] > .3 and l[1] < .03 and l[2] < .02, "%.2f, %.3f and %.3f m" % l)
	start('{"id":1,"k":"wall","mat":"Iron","a":[-1.5,0,0],"b":[1.5,0,0],"h":2.0,"th":0.5,"dug":true}')
	ticks(5)
	for i in 6:
		g._hurt_part(live(1), 6000.0, Vector3(.3, 1.2, .25), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
	var front := M.Iron._dent(live(1).cuts, Vector3(.3, .2, 0), 1, 0, 1.0, 1.0 - M.Iron.solid(.5)).length()
	var back := M.Iron._dent(live(1).cuts, Vector3(.3, .2, 0), 1, 0, -1.0, 1.0 - M.Iron.solid(.5)).length()
	ok("a thick wall is dented where it was hit, and not on the other side", front > .02 and back == 0.0 and not live(1).p.has("gone"), "%.2f and %.2f m" % [front, back])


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


# ---------------------------------------------------------------- blades

func bar(a: Vector3, b: Vector3, t := 14, more := {}) -> Dictionary:
	var p := {k = "beam", mat = "Oak", t = t, dig = false, a = M.arr(a), b = M.arr(b)}
	p.merge(more, true)
	return g.mach.add_part(p)


## two posts, an axle at this height, a gear on it
func shaft(y := 1.9, z := -1.3) -> Dictionary:
	g.stop()
	g.mach.from_text('{"parts":[],"links":[]}')
	for s in [-.5, .5]:
		bar(Vector3(0, 0, s), Vector3(0, y + .15, s), 20, {dig = true})
	return g.mach.add_part({k = "axle", mat = "Oak", t = 10, a = [0, y, z], b = [0, y, .9]})


func go() -> void:
	g.rebuild()
	g.play()
	g.slow_on = false
	g.me.will = 50.0
	g.me.root.p = Vector3(0, 0, 12)


## somebody turns it
func drive(x: Dictionary, w: float, n: int) -> void:
	var all: Dictionary = g.mach.riders(x.id)
	for i in n:
		var b: S.Body = g.mach.live[int(x.id)].body
		var k := b.q * Vector3.BACK
		var more := k * clampf(w - b.w.dot(k), -20.0 * DT, 20.0 * DT)
		for id in all:
			if g.mach.live.has(id):
				for s in M.solids(g.mach.live[id]):
					s.w += more
					s.v += more.cross(s.p - b.p)
		ticks(1)


func spin(p: Dictionary) -> float:
	var b: S.Body = g.mach.live[int(p.id)].body
	return b.w.length()


func _tools() -> void:
	var x := shaft()
	var ed = g.ed
	var a: Dictionary = ed.make("blade", Vector3(0, 1.9, -1.1), Vector3(1.5, 1.9, -1.1))
	var q := M.ax_q(a)
	ok("a blade on an axle is fixed to it, and its edge goes first", g.mach.linked(a.id, x.id) and absf((q * Vector3.UP).z) > .99 and M.name_of(a) == "blade", "%.1f kg" % M.mass_of(a))
	ed.opt.blade.roll = true
	a = ed.make("blade", Vector3(3, 1, 0), Vector3(3, 1, 1))
	ok("R turns it", absf((M.ax_q(a) * Vector3.UP).y) < .01)
	ed.opt.blade.roll = false
	var b := bar(Vector3(-3, 1, 0), Vector3(-3, 1, 2), 16)
	g.rebuild()
	var h := {id = int(b.id), at = Vector3(-2.92, 1.01, 1.3)}
	a = ed.make_axe(h)
	q = M.ax_q(a)
	ok("an axe head sits on the side of a beam, its edge along it", g.mach.linked(a.id, b.id) and (q * Vector3.RIGHT).x > .99 and absf((q * Vector3.BACK).z) > .99, "%s, %.1f kg" % [a.a, M.mass_of(a)])
	ed.tool = "saw"
	a = ed.gear_at(Vector3(3, 1.9, -1.0), Vector3(-1, 0, 0))
	ok("a saw sits on an axle", a.get("how", "") == "axle" and a.o.saw and a.o.smooth, "%.1f kg" % M.mass_of(a.o) if a else "")
	ed.tool = "select"


func _blade() -> void:
	for w in [5.0, 10.0]:
		var x := shaft()
		var bl := []
		for d in [1.0, -1.0]:
			bl.append(g.ed.make("blade", Vector3(0, 1.9, -1.1), Vector3(1.6 * d, 1.9, -1.1)))
		go()
		drive(x, w, 120)
		var f = g.me
		f.place(Vector3(1.0, 0, -1.1), 0.0)
		for i in 12:
			drive(x, w, 8)
		ok("blades at %.0f rad/s (%.1f)" % [w, spin(x)], f.bleed > 0.0 or f.dead, "bleed %.2f, dead %s, lost %s, %s, worn %s" % [f.bleed, f.dead, f.P.values().filter(func(p): return p.gone).map(func(p): return p.n), g.hud.last(), worn()])


func _axe() -> void:
	for kind in ["bare", "axe"]:
		var x := shaft()
		var arm := bar(Vector3(0, 1.9, -1.1), Vector3(1.6, 1.9, -1.1), 14)
		if kind == "axe":
			g.rebuild()
			g.ed.make_axe({id = int(arm.id), at = Vector3(1.35, 1.97, -1.1)})
		var post := bar(Vector3(-1.45, 0, -1.1), Vector3(-1.45, 1.75, -1.1), 16, {dig = true, flex = 0})
		go()
		drive(x, 6.0, 120)
		var l: M.Live = live(int(post.id))
		ok("a beam with %s against a post" % ("an axe head" if kind == "axe" else "nothing on it"), l == null or l.dam > 0.0, "%s, %s, %s" % ["broke" if l == null else "%.2f broken" % l.dam, l.cuts.map(func(c): return [c.dent, snappedf(c.d, .001)]) if l else "", g.hud.last()])


func saw_bench(t := 14, mat := "Oak", kind := "beam") -> Array:
	var x := shaft(1.0, -.8)
	var s: Dictionary = g.mach.add_part({k = "gear", mat = "Iron", saw = true, smooth = true, wide = .04, rad = .4, crank = false, a = [0, 1.0, 0], n = [0, 0, 1], on = x.id, odd = false}, false)
	var h := 1.41 + t / 200.0
	var post := bar(Vector3(0, 0, -2.4), Vector3(0, h, -2.4), 16, {dig = true})
	var w: Dictionary = g.mach.add_part({k = kind, mat = mat, t = t, dig = false, a = [0, h, -2.4], b = [0, h, .9]}, false)
	g.mach.links.append({k = "hinge", p = w.id, q = post.id, at = [0, h, -2.4], col = "none", turn = "x", ax = [1, 0, 0]})
	return [x, s, w]


func _saw() -> void:
	for c in [[14, "Pine", "beam", 25.0], [20, "Oak", "log", 25.0], [14, "Oak", "beam", 3.0]]:
		var all := saw_bench(c[0], c[1], c[2])
		go()
		ticks(20)
		var n := 0
		var was := int(all[2].id)
		while n < 900 and g.mach.live.has(was):
			drive(all[0], c[3], 1)
			n += 1
		var two: Array = g.mach.live.values().filter(func(l): return int(l.p.get("was", 0)) == was)
		var k: Array = live(was).kerfs.map(func(z): return snappedf(z.deep, .001)) if live(was) else []
		if c[3] > 9.0:
			ok("the saw goes through a %s of %d cm, %s" % [c[2], c[0], c[1]], two.size() == 2, "after %.1f s, at %.1f rad/s, pieces %s, ends %s, %s" % [n * DT, spin(all[1]), two.map(func(l): return snappedf(M.Flex.length_of(l.p), .01)), two.map(func(l): return l.p.brk), g.hud.last()])
		else:
			ok("a slow one does not", two.is_empty() and k.is_empty(), str(k))


func _flesh() -> void:
	var all := saw_bench()
	g.mach.links.pop_back()
	g.mach.parts.pop_back()
	go()
	drive(all[0], 22.0, 60)
	var f = g.me
	f.place(Vector3(.3, 0, 0), 0.0)
	var n := 0
	while n < 180 and not f.dead and not f.P.values().any(func(p): return p.gone):
		drive(all[0], 22.0, 1)
		n += 1
	ok("who stands against the saw is cut", f.bleed > 0.0 or f.dead, "after %.1f s: bleed %.2f, dead %s, lost %s, saw %.1f rad/s, %s" % [n * DT, f.bleed, f.dead, f.P.values().filter(func(p): return p.gone).map(func(p): return p.n), spin(all[1]), g.hud.last()])


func _rope() -> void:
	for kind in ["saw", "blade"]:
		var x := shaft(1.6, -1.3)
		if kind == "saw":
			g.mach.add_part({k = "gear", mat = "Iron", saw = true, smooth = true, wide = .04, rad = .4, crank = false, a = [0, 1.6, -1.1], n = [0, 0, 1], on = x.id, odd = false}, false)
		else:
			for d in [.6, -.6]: # a single one is too heavy for whoever turns it
				g.ed.make("blade", Vector3(0, 1.6, -1.1), Vector3(d, 1.6, -1.1))
		var up := bar(Vector3(0.3, 3, -2), Vector3(0.3, 3, 0), 16, {dig = false})
		for z in [-1.9, -.1]:
			bar(Vector3(0.3, 0, z), Vector3(0.3, 3.0, z), 10, {dig = true})
		var st: Dictionary = g.mach.add_part({k = "stone", size = 30, a = [0.35, 0.3, -1.1]}, false)
		g.mach.links.append({k = "rope", kind = "Rope", slack = 0, col = "none", nodes = [{p = up.id, at = [0.3, 2.95, -1.1]}, {p = st.id, at = [0.35, 0.4, -1.1]}]})
		go()
		var cut := false
		var n := 0
		while n < 240 and not cut:
			drive(x, 14.0, 1)
			n += 1
			cut = g.sim.ropes.is_empty() or g.sim.ropes.all(func(r): return r.dead)
		ok("a turning %s cuts a rope" % kind, cut, "after %.2f s, %s" % [n * DT, g.hud.last()])


## the saw stands in a wall of planks
func _wall() -> void:
	for mat in ["Pine", "Iron"]:
		var x: Dictionary = saw_bench()[0]
		g.mach.links.pop_back()
		g.mach.parts.pop_back()
		var w: Dictionary = g.mach.add_part({k = "wall", mat = mat, a = [.38, 0, -1.2], b = [.38, 0, 1.2], h = 2.4, th = .08}, false)
		w.dug = true # or it is only pushed over
		go()
		drive(x, 25.0, 180)
		var l: M.Live = null
		for y in g.mach.live.values():
			if y.p.k == "wall":
				l = y
		var holes: int = l.p.get("gone", []).size() if l else -1
		ok("a saw in a wall of %s" % mat, holes != 0 if mat == "Pine" else holes == 0, "%d planks gone, still turns with %.1f rad/s, %s" % [holes, spin(x), g.hud.last()])


func wheel(at: Vector3, on: int, more: Dictionary) -> Dictionary:
	var p := {k = "gear", mat = "Oak", crank = false, smooth = false, a = M.arr(at), n = [0, 0, 1], on = on, odd = false}
	p.merge(more, true)
	return g.mach.add_part(p, false)


## a log on a hinge that sinks onto a saw, two gears that make it fast
func _bench_plan() -> void:
	var x := shaft(1.0, -.8)
	wheel(Vector3(0, 1.0, 0), x.id, {mat = "Iron", saw = true, smooth = true, wide = .04, rad = .45})
	wheel(Vector3(0, 1.0, .74), x.id, {teeth = 18})
	var side := bar(Vector3(-.756, 0, .5), Vector3(-.756, 1.15, .5), 20, {dig = true})
	wheel(Vector3(-.756, 1.0, .74), side.id, {teeth = 36, crank = true, odd = true})
	var h := 1.56
	var post := bar(Vector3(0, 0, -2.4), Vector3(0, h, -2.4), 16, {dig = true})
	var w: Dictionary = g.mach.add_part({k = "log", mat = "Pine", t = 20, sharp = 0, dig = false, a = [0, h, -2.4], b = [0, h, .5]}, false)
	g.mach.links.append({k = "hinge", p = w.id, q = post.id, at = [0, h, -2.4], col = "none", turn = "x", ax = [1, 0, 0]})


## two long blades and two axes on one axle
func _whirl_plan() -> void:
	var x := shaft()
	wheel(Vector3(0, 1.9, .74), x.id, {teeth = 24})
	wheel(Vector3(0, 1.228, .74), 2, {teeth = 24, crank = true, odd = true})
	for d in [1.0, -1.0]:
		var o := {k = "beam", mat = "Iron", blade = "long", t = 2, t2 = 10, a = [0, 1.9, -1.1], b = [1.5 * d, 1.9, -1.1]}
		g.ed._lay(o, Vector3.BACK)
		g.mach.add_part(o)
		var arm := bar(Vector3(0, 1.9, -1.1), Vector3(0, 1.9 + 1.4 * d, -1.1), 12, {mat = "Ironwood"})
		g.rebuild()
		g.ed.opt.axehead.t2 = 20
		g.ed.make_axe({id = int(arm.id), at = Vector3(.06 * d, 1.9 + 1.3 * d, -1.1)})
		g.ed.opt.axehead.t2 = 30


func load_ready(n: String, at: Vector3) -> void:
	g.stop()
	g.mach.from_text(JSON.stringify(g.ed.ready_made[n]))
	go()
	g.me.place(at, 0.0)
	ticks(5)
	g.crank_start()


func _bench() -> void:
	load_ready("Saw bench", Vector3(-.756, 0, 1.9))
	var s: Dictionary = g.mach.parts.filter(func(p): return p.get("saw", false))[0]
	var w: int = g.mach.parts.filter(func(p): return p.k == "log")[0].id
	var most := 0.0
	var n := 0
	while n < 900 and g.mach.live.has(w):
		ticks(1)
		n += 1
		most = maxf(most, spin(s))
	ok("the saw bench, cranked by hand, cuts its log", not g.mach.live.has(w) and not g.ed.tr.warn.any(func(x): return "cannot turn" in x), "after %.1f s, at most %.1f rad/s, you cranked: %s" % [n * DT, most, not g.cranking.is_empty()])


func _whirl() -> void:
	load_ready("Whirling blades", Vector3(0.4, 0, 2.0))
	var x: Dictionary = g.mach.parts.filter(func(p): return p.k == "axle")[0]
	var at := []
	for i in 6:
		ticks(60)
		at.append(snappedf(spin(x), .1))
	var all: int = g.mach.live.values().filter(func(l): return l.p.has("blade")).size()
	ok("the whirling blades turn by hand and hold together", at[-1] > 5.0 and all == 4, "rad/s every second: %s, %d blades, worn %s" % [at, all, worn()])


## the ready-made log on chains with a blade at its front end, the way the owner built it
func ram_bench(low: float) -> Dictionary:
	g.stop()
	var d: Dictionary = g.ed.ready_made["Swinging log"].duplicate(true)
	d.links.pop_back() # nothing holds it back
	d.parts = d.parts.filter(func(p): return int(p.id) < 9)
	for p in d.parts:
		for e in ["a", "b"]:
			p[e][1] -= low if p[e][1] > 0.0 else 0.0
		if p.k == "log":
			p.sharp = 0
	for q in d.links:
		for x in q.get("nodes", [q]):
			x.at[1] -= low
	g.mach.from_text(JSON.stringify(d))
	g.rebuild()
	var b: Dictionary = g.ed.make("blade", Vector3(-1.8, 4.1 - low, 0), Vector3(-.6, 4.1 - low, 0))
	go()
	return b


func _ram() -> void:
	for who in ["troll", "man", "knight"]:
		var b := ram_bench(0.0 if who == "troll" else 1.15) # for a man it hangs lower
		var f = g.call_troll() if who == "troll" else g.call_man("" if who == "man" else "knight", true)
		if who == "man":
			for k in f.worn.keys():
				f.strip(k)
		f.brain = {dummy = true}
		f.place(Vector3(1.1, 0, 0), PI)
		var most := 0.0
		var said := []
		for i in 110:
			if not f.rag and said.size() < 2: # he stays where he is until it has hit him
				f.root.p = Vector3(1.1, 0, 0)
				f.root.v = Vector3.ZERO
			ticks(1)
			if live(int(b.id)):
				most = maxf(most, crook(int(b.id)))
			if said.is_empty() or said[-1] != g.hud.last():
				said.append(g.hud.last())
		ok("a blade on a swinging log goes into the %s" % who, (f.bleed > .1 or f.dead) and most < .1, "bleed %.2f, dead %s, crook %.2f m, %s" % [f.bleed, f.dead, most if live(int(b.id)) else 9.0, said.slice(1)])


## everybody against the blades and against the saw
func _foes() -> void:
	for kind in ["man", "troll", "skeleton", "goblin"]:
		for with in ["saw"] if kind == "skeleton" else ["blades", "saw"]: # it crawls away below the blades
			var x: Dictionary
			if with == "saw":
				x = saw_bench()[0]
				g.mach.links.pop_back()
				g.mach.parts.pop_back()
				go()
			else:
				_whirl_plan()
				x = g.mach.parts.filter(func(p): return p.k == "axle")[0]
				go()
			drive(x, -9.0 if with == "blades" else 22.0, 60) # the crank only turns one way
			var f = g.call_man("", true) if kind == "man" else g.call_troll() if kind == "troll" else g.call_bones() if kind == "skeleton" else g.call_goblins()[0]
			f.place(Vector3(1.0, 0, -1.1) if with == "blades" else (Vector3(.33, 0, 0) if kind != "troll" else Vector3(.3, 0, -.38)), 0.0)
			drive(x, -9.0 if with == "blades" else 22.0, 100)
			ok("%s against the %s" % [kind, with], f.bleed > 0.0 or f.dead or f.P.values().any(func(p): return p.gone or p.dmg > 0.0) or "Cracked" in g.hud.last() or "Broken" in g.hud.last(), "bleed %.2f, dead %s, lost %s, %.1f rad/s, %s" % [f.bleed, f.dead, f.P.values().filter(func(p): return p.gone).map(func(p): return p.n), spin(x), g.hud.last().left(110)])
			for k in g.foes.duplicate():
				k.dead = true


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
			"thick", "thickback":
				start('{"id":1,"k":"wall","mat":"Iron","a":[-1.8,0,0],"b":[1.8,0,0],"h":2.2,"th":0.5,"dug":true},{"id":2,"k":"beam","mat":"Iron","t":40,"a":[2.6,0,0],"b":[2.6,2.5,0],"dug":true}')
				ticks(5)
				for x in [[.9, 1.5, 2], [-1.1, 1.2, 9], [-.2, .7, 1]]:
					for i in x[2]:
						g._hurt_part(live(1), 9000.0, Vector3(x[0], x[1], .25), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
				for i in 4:
					g._hurt_part(live(2), 9000.0, Vector3(2.6, 1.3, .2), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
				ticks(20)
				see(Vector3(1.5, 2.1, 4.2) if n == "thick" else Vector3(1.5, 2.1, -4.2), Vector3(.3, 1.1, 0))
			"box":
				thick_box(.9)
				see(Vector3(3.2, 2.4, 6.5), Vector3(0, 2.0, 0))
			"gear":
				start('{"id":1,"k":"wall","mat":"Oak","a":[-1.5,0,0],"b":[1.5,0,0],"h":2.0,"th":0.3,"dug":true},{"id":2,"k":"gear","mat":"Iron","teeth":24,"a":[-.6,1.3,0.25],"n":[0,0,1],"on":1},{"id":3,"k":"gear","mat":"Iron","teeth":24,"a":[0.6,1.3,0.25],"n":[0,0,1],"on":1}'.replace("-.6", "-0.6"))
				ticks(5)
				for i in 2:
					g._hurt_part(live(2), 5000.0, Vector3(-.4, 1.4, .3), Vector3(0, 0, -1), {k = "log", mat = "Oak"})
				ticks(10)
				see(Vector3(-.3, 1.7, 2.2), Vector3(0, 1.3, 0))
			"blades":
				var x := shaft()
				for d in [Vector3.RIGHT, Vector3.LEFT]:
					g.ed.make("blade", Vector3(0, 1.9, -1.1), Vector3(0, 1.9, -1.1) + d * 1.5)
				var arm := bar(Vector3(-2.6, 1.6, -1.1), Vector3(-2.6, 1.6, .9), 14)
				bar(Vector3(-2.6, 0, .8), Vector3(-2.6, 1.7, .8), 14, {dig = true})
				g.rebuild()
				g.ed.make_axe({id = int(arm.id), at = Vector3(-2.53, 1.61, -.6)})
				g.mach.add_part({k = "gear", mat = "Iron", saw = true, smooth = true, wide = .04, rad = .5, crank = false, a = [0, 1.9, -.2], n = [0, 0, 1], on = x.id, odd = false}, false)
				go()
				ticks(5)
				see(Vector3(-1.6, 2.3, -3.6), Vector3(-1.0, 1.7, -.8))
			"ram":
				ram_bench(0.0)
				var f = g.call_troll()
				f.brain = {dummy = true}
				f.place(Vector3(1.1, 0, 0), PI)
				var k := 0
				while f.bleed <= 0.0 and k < 110:
					f.root.p = Vector3(1.1, 0, 0)
					f.root.v = Vector3.ZERO
					ticks(1)
					k += 1
				for n_ in ["ram_0", "ram_1", "ram_2"]:
					ticks(9 if n_ != "ram_2" else 90)
					see(f.P.chest.tf.origin + Vector3(.6, .9, 3.4), f.P.chest.tf.origin)
					await shot(n_)
			"ready":
				for x in ["Saw bench", "Whirling blades"]:
					g.stop()
					g.mach.from_text(JSON.stringify(g.ed.ready_made[x]))
					g.rebuild()
					g.ed.pick("saw" if x == "Saw bench" else "axehead")
					see(Vector3(3.2, 2.9, 4.2), Vector3(0, 1.2, -.6))
					await shot(x.to_lower().replace(" ", "_"))
			"saw":
				var all := saw_bench(20, "Oak", "log")
				go()
				ticks(20)
				var k := 0
				while k < 300 and (live(int(all[2].id)).kerfs.is_empty() or live(int(all[2].id)).kerfs[0].deep < .11):
					drive(all[0], 25.0, 1)
					k += 1
				see(Vector3(1.5, 1.9, 1.2), Vector3(0, 1.3, 0))
				await shot("saw_0")
				while k < 500 and live(int(all[2].id)):
					drive(all[0], 25.0, 1)
					k += 1
				drive(all[0], 25.0, 14)
		await shot(n)
