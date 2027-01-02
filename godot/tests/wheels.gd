extends SceneTree
## Wheels: a cart rolls, can be pushed, carries you, runs down a hill, loses a wheel. Both solvers must agree.
## Run: godot --headless --path godot --script res://tests/wheels.gd   (-- make  writes the ready-made carts)

const M := preload("res://scripts/machine.gd")
const S := preload("res://scripts/solver.gd")
var g
var bad := 0


static func wheel(m, on: Dictionary, at: Vector3, n: Vector3, rad: float, more := {}) -> Dictionary:
	var p := {k = "gear", wheel = true, smooth = true, mat = "Oak", rad = rad, wide = .14, crank = false, back = false, a = M.arr(at), n = M.arr(n), on = on.id, odd = false}
	p.merge(more, true)
	return m.add_part(p, false)


static func beam(m, a: Vector3, b: Vector3, t := 14, k := "beam", more := {}) -> Dictionary:
	var p := {k = k, mat = "Oak", t = t, dig = false, a = M.arr(a), b = M.arr(b)}
	p.merge(more, true)
	return m.add_part(p)


static func cart(crank := false):
	var m := M.new()
	m.add_part({k = "platform", mat = "Oak", th = .1, a = [-1.4, .67, -.7], b = [1.4, .67, .7]})
	for x in [-.95, .95]:
		var ax := beam(m, Vector3(x, .5, -.8), Vector3(x, .5, .8))
		for z in [-1.0, 1.0]:
			wheel(m, ax, Vector3(x, .5, z * .94), Vector3(0, 0, z), .5, {crank = crank and x > 0.0 and z > 0.0})
	for z in [-.5, .5]:
		beam(m, Vector3(-1.2, .72, z), Vector3(-2.2, 1.0, z), 9)
	beam(m, Vector3(-2.2, 1.0, -.65), Vector3(-2.2, 1.0, .65), 8)
	return m


static func ram():
	var m := M.new()
	for z in [-.9, .9]:
		beam(m, Vector3(-2.1, .62, z), Vector3(2.1, .62, z), 18)
	for x in [-1.95, 1.95]:
		beam(m, Vector3(x, .78, -1.0), Vector3(x, .78, 1.0), 14)
	for x in [-1.3, 1.3]:
		for z in [-.9, .9]:
			beam(m, Vector3(x, .68, z), Vector3(x, 2.9, z), 16)
		beam(m, Vector3(x, 2.95, -1.05), Vector3(x, 2.95, 1.05), 18)
	for z in [-.9, .9]: # so that the swing does not fold the frame
		beam(m, Vector3(-1.3, 2.75, z), Vector3(1.3, 2.75, z), 12)
		beam(m, Vector3(-1.9, .72, z), Vector3(-1.3, 1.9, z), 10)
		beam(m, Vector3(1.9, .72, z), Vector3(1.3, 1.9, z), 10)
	for i in 4:
		var x := -1.65 if i < 2 else 1.65
		var z := -1.0 if i % 2 else 1.0
		wheel(m, m.parts[0 if z < 0.0 else 1], Vector3(x, .62, z * 1.13), Vector3(0, 0, z), .58, {wide = .16})
	var l := beam(m, Vector3(-2.3, 1.35, 0), Vector3(2.7, 1.35, 0), 36, "log", {sharp = 60})
	preload("res://scripts/shaping.gd").hang(m, l)
	return m


## a crank turns a small gear, that turns a big one on the axle, and the axle turns both wheels
static func geared():
	var m := M.new()
	m.add_part({k = "platform", mat = "Oak", th = .1, a = [-1.5, .67, -.6], b = [1.5, .67, .6]})
	for z in [-.5, .5]:
		beam(m, Vector3(-1.5, .5, z), Vector3(1.5, .5, z))
	for x in [-.95, .95]:
		var ax: Dictionary = m.add_part({k = "axle", mat = "Oak", t = 10, a = [x, .5, -1.0], b = [x, .5, 1.0]})
		for z in [-1.0, 1.0]:
			wheel(m, ax, Vector3(x, .5, z * .87), Vector3(0, 0, z), .5)
		if x > 0.0:
			m.add_part({k = "gear", mat = "Oak", teeth = 24, crank = false, smooth = false, a = [x, .5, .68], n = [0, 0, 1], on = ax.id, odd = true}, false)
	var post := beam(m, Vector3(.95, .6, .53), Vector3(.95, 1.15, .53), 10)
	m.add_part({k = "gear", mat = "Oak", teeth = 12, crank = true, smooth = false, a = [.95, 1.004, .68], n = [0, 0, 1], on = post.id, odd = false}, false)
	return m


func _initialize() -> void:
	if "make" in OS.get_cmdline_user_args():
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://machines/ready_made.json"))
		for x in [["Cart", cart()], ["Crank wagon", cart(true)], ["Ram on wheels", ram()], ["Geared wagon", geared()]]:
			d[x[0]] = JSON.parse_string(x[1].to_text())
		FileAccess.open("res://machines/ready_made.json", FileAccess.WRITE).store_string(JSON.stringify(d))
		quit()
		return
	seed(3)
	var only := OS.get_cmdline_user_args()
	var want := func(n: String) -> bool: return only.is_empty() or n in only
	if want.call("flat"):
		_flat()
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	for t in ["push", "ride", "ram_", "lose", "place", "axle", "spin", "draw"]:
		if not want.call(t):
			continue
		print("== ", t)
		seed(3) # so that each part gives the same on its own
		call("_" + t)
		if g.mode == "play":
			g.stop()
	if want.call("hill") or want.call("tree"):
		g.go_to("valley")
		g.begin = "mouth"
	if want.call("hill"):
		print("== hill")
		seed(3)
		_hill()
		g.stop()
	if want.call("tree"):
		print("== tree")
		seed(3)
		_tree()
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(1, bad))


func check(ok: bool, t: String) -> void:
	print("  ", "ok     " if ok else "WRONG  ", t)
	bad += int(not ok)


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func body(k: String, i := 0) -> S.Body:
	var l: Array = g.mach.parts.filter(func(p): return p.k == k)
	return g.mach.live[int(l[i].id)].body


## a bare cart in both solvers: pushed off, over a beam on the ground, against a wall
func _flat() -> void:
	print("== the two solvers")
	var ends := []
	for slow in [true, false]:
		S.plain = slow
		var s := S.new()
		var m = cart()
		m.add_part({k = "platform", mat = "Oak", th = .08, a = [4.0, .08, -2], b = [7.0, .08, 2]}, false)
		m.compile(s)
		var b: S.Body = m.live[1].body
		for i in 60:
			s.simulate(1.0 / 60.0)
		var y0 := b.p.y
		var low := 9.0
		for x in s.bodies:
			if x.grp == b.grp:
				x.v.x += 5.0
				if x.disc > 0.0:
					x.w.z -= 5.0 / x.disc
		for i in 150 if slow else 300:
			s.simulate(1.0 / 60.0)
			low = minf(low, b.p.y)
			if i == 149:
				ends.append(b.p)
		if slow:
			check(absf(y0 - .62) < .03, "stands on its wheels, floor at %.2f m" % y0)
		print("     ", "script" if slow else "fast  ", " after 2.5 s at ", ends[-1].snapped(Vector3.ONE * .01), " lowest ", snappedf(low, .01))
	S.plain = false
	check(ends[0].distance_to(ends[1]) < .25, "both do the same")
	check(ends[1].x > 5.0, "it rolls on, and up onto a floor of 8 cm: %.1f m" % ends[1].x)


func start(name_: String) -> void:
	g.ed.load_ready(name_)
	g.play()


func _push() -> void:
	start("Cart")
	g.me.place(Vector3(-2.85, 0, 0), 0.0)
	g.yaw = -PI / 2
	ticks(30)
	var b := body("platform")
	var x0 := b.p.x
	g.push_on = true
	g.move = Vector2(0, 1)
	for i in 240:
		g.yaw = -PI / 2
		ticks(1)
	g.push_on = false
	g.move = Vector2.ZERO
	check(b.p.x - x0 > 2.5, "you push the cart %.1f m in 4 s" % (b.p.x - x0))


func _ride() -> void:
	start("Crank wagon")
	g.me.place(Vector3(.4, .68, 0), 0.0)
	ticks(30)
	var b := body("platform")
	check(g.me.y > .6, "you stand on it at %.2f m" % g.me.y)
	var x0 := b.p.x
	g.crank_start()
	check(not g.cranking.is_empty(), "you reach the crank")
	for i in 300:
		ticks(1)
	check(b.p.x - x0 > 3.0, "the crank drives it %.1f m in 5 s" % (b.p.x - x0))
	check(absf(g.me.root.p.x - b.p.x) < 1.6 and g.me.y > .6, "you ride along, %.1f m from its middle" % (g.me.root.p.x - b.p.x))
	g.crank_back = true
	for i in 480: # it has to brake first
		ticks(1)
	check(b.v.x < -1.0, "turned the other way it brakes and drives back, %.1f m/s" % b.v.x)
	g.crank_back = false
	g.crank_stop()


func _ram_() -> void:
	start("Ram on wheels")
	g.me.place(Vector3(-9, 0, 0), 0.0)
	ticks(200)
	var n: int = g.mach.live.size()
	var b := body("beam")
	check(absf(b.p.y - .62) < .06 and absf(b.q.x) + absf(b.q.z) < .03, "stands straight, %d parts" % n)
	for x in g.sim.bodies:
		if x.grp == b.grp and x.im > 0.0:
			x.v.x += 3.0
			if x.disc > 0.0:
				x.w.z += 3.0 / x.disc * (-1.0 if (x.q * Vector3.BACK).z > 0.0 else 1.0) * (x.q * Vector3.BACK).z
	ticks(180)
	check(g.mach.live.size() == n, "it rolls %.1f m and stays whole" % b.p.x)


func _lose() -> void:
	start("Cart")
	ticks(20)
	var w := body("gear")
	for j in g.sim.joints:
		if j.b == w:
			j.fmax = 1.0
			j.fresh = true
	ticks(40)
	check(w.par == null and not w.ghost and g._loose(w), "a broken axle sets the wheel free")
	w.p += Vector3(0, .3, 2)
	w.q = Quaternion.IDENTITY
	w.v = Vector3(4, 0, 0)
	w.w = Vector3(0, 0, -8)
	var x0 := w.p.x
	ticks(90)
	check(w.p.x - x0 > 3.0, "and it rolls away by itself: %.1f m" % (w.p.x - x0))


## the tool in the editor: a wheel on the side of a beam, and its twin on the other side
func _place() -> void:
	var ed = g.ed
	g.mach.from_text('{"parts":[],"links":[]}')
	ed.opt.beam.dig = false
	var b: Dictionary = ed.make("beam", Vector3(0, .6, -1), Vector3(0, .6, 1))
	ed.tool = "wheel"
	ed.mirror = true
	g.rebuild()
	var p: Dictionary = ed.make_gear(Vector3(3, 2.6, 3.9), (Vector3(0, .6, .9) - Vector3(3, 2.6, 3.9)).normalized())
	ed.mirror = false
	ed.opt.beam.dig = true
	check(not p.is_empty() and p.get("wheel", false), "the tool puts a wheel on the end of a beam")
	var l: Array = g.mach.parts.filter(func(x): return x.get("wheel", false))
	check(l.size() == 2 and absf(l[0].a[2] + l[1].a[2]) < .01, "mirror puts one on the other side")
	ed.select([int(p.id)])
	check(ed.sel == int(p.id) and ed._about()[0] == "wheel", "its options are those of a wheel")
	ed.tool = "gear"
	var q: Dictionary = ed.make_gear(Vector3(.02, .62, 5), Vector3(0, 0, -1))
	check(q.has("shaft"), "a gear goes on its axle")
	ed.tool = "select"
	ed.load_ready("Cart")


func _axle() -> void:
	var gone := []
	for fast in [1.0, 5.0, 20.0]:
		g.mach.from_text(geared().to_text())
		g.play()
		g.me.place(Vector3(.4, .68, 0), 0.0)
		ticks(30)
		var b := body("platform")
		var n: int = g.mach.live.size()
		var x0 := b.p.x
		g.crank_fast = fast
		g.crank_start()
		ticks(120)
		gone.append(b.p.x - x0)
		var small := body("gear", 5)
		var big := body("gear", 4)
		var w := body("gear", 2)
		var gw := body("gear", 3)
		check(g.mach.live.size() == n and absf(small.th + 2.0 * big.th) < .3 and absf(absf(w.th) - absf(gw.th)) < .1, "%d times as fast: %.1f m in 2 s, crank %.1f turns, big gear %.1f, wheels %.1f and %.1f" % [fast, gone[-1], small.th / TAU, big.th / TAU, w.th / TAU, gw.th / TAU])
		g.crank_stop()
		check(small.ratio == 1.0, "and the crank is normal again")
		if fast < 20.0:
			g.stop()
	g.crank_fast = 1.0
	check(gone[0] > 1.5 and gone[1] > gone[0] * 1.8, "the axle drives the wagon")
	g.stop()
	# what happens when things around the axle break
	g.mach.from_text(geared().to_text())
	g.play()
	g.me.place(Vector3(-6, 0, 0), 0.0)
	ticks(20)
	var ax := body("axle", 1)
	var first: S.Body = ax.par
	g.mach.shatter(g.mach.live[int(first.pt.id)], first.p, Vector3.RIGHT, 10.0)
	check(ax.par != null and ax.par != first and ax.ghost, "one beam breaks: the axle still turns in the other")
	ticks(5)
	while ax.par != null: # the other beam, and the floor that it touches
		var next: S.Body = ax.par
		g.mach.shatter(g.mach.live[int(next.pt.id)], next.p, Vector3.RIGHT, 10.0)
	check(not ax.ghost, "nothing holds it any more: the axle falls, wheels and all")
	ticks(90)
	check(ax.p.is_finite() and ax.p.y > .0 and ax.p.y < 1.0 and ax.p.distance_to(body("gear", 2).p) < 1.1, "and lies at %.2f m, still in one piece" % ax.p.y)


## as fast as it goes, without a load: a big gear turns a small one on an axle with a wheel
func _spin() -> void:
	var m = g.mach
	m.from_text('{"parts":[],"links":[]}')
	var post := beam(m, Vector3(0, 0, 0), Vector3(0, 2.4, 0), 24, "beam", {dig = true})
	var ax: Dictionary = m.add_part({k = "axle", mat = "Oak", t = 10, a = [0, 1.504, -1.2], b = [0, 1.504, .6]})
	m.add_part({k = "gear", mat = "Oak", teeth = 24, crank = true, smooth = false, a = [0, 1.0, .25], n = [0, 0, 1], on = post.id, odd = false}, false)
	m.add_part({k = "gear", mat = "Oak", teeth = 12, crank = false, smooth = false, a = [0, 1.504, .25], n = [0, 0, 1], on = ax.id, odd = true}, false)
	wheel(m, ax, Vector3(0, 1.504, -1), Vector3(0, 0, -1), .45)
	g.play()
	g.me.place(Vector3(1.2, 0, 0), 0.0)
	ticks(20)
	g.crank_fast = 20.0
	g.crank_start()
	var c := body("gear", 0)
	var w := body("gear", 2)
	var n: int = m.live.size()
	for i in 150:
		var t0 := c.th
		var t1 := w.th
		ticks(1)
		if i % 25 == 0 or m.live.size() != n or g.cranking.is_empty():
			var l := 0.0
			for j in g.sim.joints:
				l = maxf(l, j.load if j.names.size() == 2 else 0.0)
			print("     %d: crank %.0f, wheel %.0f rad/s, load %.2f, %d of %d parts, cranking %s, %s" % [i, (c.th - t0) * 60.0, (w.th - t1) * 60.0, l, m.live.size(), n, not g.cranking.is_empty(), g.hud._tip.text])
		if m.live.size() != n or g.cranking.is_empty():
			break
	check(m.live.size() == n and absf(absf(w.th) - 2.0 * absf(c.th)) < .5, "everything stays whole and in step")
	g.crank_stop()
	g.crank_fast = 1.0


## the axle tool: out of a gear, through a beam, a wheel and a gear on it, and round a corner
func _draw() -> void:
	var ed = g.ed
	ed.load_ready("Cart")
	g.mach.from_text('{"parts":[],"links":[]}')
	ed.nail_on = false
	var one: Dictionary = ed.make("beam", Vector3(0, 0, 0), Vector3(0, 2, 0))
	var two: Dictionary = ed.make("beam", Vector3(0, 0, 2), Vector3(0, 2, 2))
	ed.nail_on = true
	ed.tool = "gear"
	var a: Dictionary = ed.make_gear(Vector3(0, 1.5, 5), Vector3(0, 0, -1))
	var q: Array = ed.axle_ends({at = M.v(one.a) + Vector3(0, 1.5, 0), id = one.id}, {at = Vector3(0, 1.5, 2), id = two.id})
	check(q.size() == 2 and q[1].z > 2.3, "from beam to beam, and out on the far side")
	var x: Dictionary = ed.make("axle", q[0], q[1])
	check(g.mach.bearings(x).size() == 2 and M.on_axle(x, a), "it turns in both, and takes the gear on that beam along")
	g.rebuild()
	var b: Dictionary = ed.make_gear(Vector3(3, 1.5, 1), Vector3(-1, 0, 0))
	check(int(b.get("on", 0)) == int(x.id) and absf(b.n[2]) > .99, "a gear goes onto the axle")
	ed.tool = "wheel"
	var w: Dictionary = ed.make_gear(Vector3(3, 1.5, .5), Vector3(-1, 0, 0))
	check(int(w.get("on", 0)) == int(x.id), "so does a wheel")
	ed.tool = "select"
	var n: int = g.mach.parts.size()
	ed.remove(int(two.id))
	check(g.mach.parts.size() == n - 1 - int(int(a.on) == int(two.id)), "taking a beam away leaves the axle")
	ed.load_ready("Cart")


func _hill() -> void:
	# a slope that goes on for a while
	var best := [0.0, Vector3.ZERO, Vector3.ZERO]
	for i in 900:
		var p: Vector3 = g.land.on(randf_range(-150, 150), randf_range(-150, 150))
		if Vector2(p.x, p.z).length() < 50.0:
			continue
		var n: Vector3 = g.land.normal(p.x, p.z)
		var d := Vector3(n.x, 0, n.z).normalized()
		var q: Vector3 = g.land.on(p.x + d.x * 14.0, p.z + d.z * 14.0)
		var s := (p.y - q.y) / 14.0
		var mid: Vector3 = g.land.on(p.x + d.x * 7.0, p.z + d.z * 7.0)
		var free := true
		for k in 13: # no tree in its way
			var at: Vector3 = p + d * k
			if g.land.around(at).any(func(t): return Vector2(t.x - at.x, t.y - at.z).length() < t.z + 2.0):
				free = false
		if free and s < .3 and s > best[0] and absf(mid.y - (p.y + q.y) * .5) < .4 and absf(n.y - cos(atan(s))) < .02:
			best = [s, p, d]
	var s_: S = g.sim
	# the cart is built on flat ground, so it is carried to the slope in one piece
	g.mach.from_text(cart().to_text())
	g.play()
	g.people.clear()
	g.me.place(g.land.on(best[1].x + 6, best[1].z + 6), 0.0)
	var f: Vector3 = (best[2] - Vector3(0, best[0], 0)).normalized()
	var z := f.cross(Vector3.UP).normalized()
	var q := Basis(f, z.cross(f), z).get_rotation_quaternion()
	for b in s_.bodies:
		if not b.part and b.im > 0.0:
			b.p = best[1] + q * b.p + Vector3(0, .05, 0)
			b.q = q * b.q
			b.rest()
	var b := body("platform")
	var fast := 0.0
	for i in 240:
		ticks(1)
		fast = maxf(fast, b.v.length())
	var far: float = (b.p - best[1]).dot(best[2])
	check(far > 6.0, "on a slope of %d%% it rolls down by itself: %.1f m, up to %.1f m/s" % [int(best[0] * 100), far, fast])


## a rolling cart does not go through a tree
func _tree() -> void:
	var tr = null
	for i in 4000:
		var p: Vector3 = g.land.on(randf_range(-150, 150), randf_range(-150, 150))
		var near: Array = Array(g.land.around(p)).filter(func(t): return t.z > .15 and Vector2(t.x - p.x, t.y - p.z).length() < 1.0)
		if near.is_empty() or g.land.normal(p.x, p.z).y < .995:
			continue
		var t = near[0]
		var free := true
		for k in range(2, 7):
			for o in g.land.around(g.land.on(t.x - k, t.y)):
				if o != t and Vector2(o.x - t.x + k, o.y - t.y).length() < o.z + 1.9:
					free = false
		if free:
			tr = t
			break
	if tr == null:
		return check(false, "no tree found to run into")
	g.mach.from_text(cart().to_text())
	g.play()
	g.people.clear()
	g.me.place(g.land.on(tr.x - 4, tr.y + 6), 0.0)
	var from: Vector3 = g.land.on(tr.x - 4.2, tr.y)
	for b in g.sim.bodies:
		if not b.part and b.im > 0.0:
			b.p += from + Vector3(0, .12, 0)
			b.rest()
	for b in g.sim.bodies:
		if not b.part and b.im > 0.0 and b.p.distance_to(from) < 4.0:
			b.v = Vector3(5, 0, 0)
	var b := body("platform")
	var most := -99.0
	for i in 180:
		ticks(1)
		most = maxf(most, b.p.x - tr.x)
	check(most < -.9 and most > -3.5, "a tree stops a cart: its middle came within %.1f m" % -most)
