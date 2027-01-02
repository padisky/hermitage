extends SceneTree
## Beams, logs, stones, platforms and walls that are fixed to gears, wheels and axles, and turn with them.
## godot --headless --path . --script res://tests/spokes.gd -- [arm] [axle] [mill] [kinds] [tools] [rod] [move] [jam] [tear] [hit]
## -- make  writes the ready-made "Whirling beams" again

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")
const Sh := preload("res://scripts/shaping.gd")
const DT := 1.0 / 60.0
var g
var m: M
var bad := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var what := OS.get_cmdline_user_args()
	if what.size() and what[0] == "make":
		m = M.new()
		_whirl()
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://machines/ready_made.json"))
		d["Whirling beams"] = JSON.parse_string(m.to_text())
		FileAccess.open("res://machines/ready_made.json", FileAccess.WRITE).store_string(JSON.stringify(d))
		return quit()
	seed(3)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 6:
		await process_frame
	g.set_physics_process(false)
	m = g.mach
	create_timer(50.0).timeout.connect(func(): print("BAD  out of time"); quit(3))
	for w in what if what.size() else ["arm", "axle", "mill", "kinds", "tools", "rod", "move", "jam", "tear", "hit"]:
		seed(3)
		if g.mode == "play":
			g.stop()
		m.from_text('{"parts":[],"links":[]}')
		call("_" + w)
	print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit(bad)


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func ticks(n: int) -> void:
	for i in n:
		g.tick(DT)


func bar(a: Vector3, b: Vector3, t := 14, more := {}) -> Dictionary:
	var p := {k = "beam", mat = "Oak", t = t, dig = false, a = M.arr(a), b = M.arr(b)}
	p.merge(more, true)
	return m.add_part(p)


func gear(at: Vector3, on: Dictionary, teeth := 24, more := {}) -> Dictionary:
	var p := {k = "gear", mat = "Oak", teeth = teeth, crank = false, smooth = false, a = M.arr(at), n = [0, 0, 1], on = on.id, odd = false}
	p.merge(more, true)
	return m.add_part(p, false)


func body(p: Dictionary) -> S.Body:
	return m.live[int(p.id)].body


func post(x := 0.0, z := 0.0, high := 2.4) -> Dictionary:
	return bar(Vector3(x, 0, z), Vector3(x, high, z), 24, {dig = true})


func play(at := Vector3(6, 0, 6)) -> void:
	g.play()
	g.slow_on = false
	g.me.place(at, 0.0)


## has nothing of it broken?
func whole() -> bool:
	return m.parts.all(func(p): return m.live.has(int(p.id))) and m.live_links.all(func(o): return not o.j or not o.j.dead)


## how far two bodies are turned against each other, compared with the plan
func slip(a: S.Body, b: S.Body, was: Quaternion) -> float:
	return rad_to_deg((was.inverse() * (a.q.inverse() * b.q)).get_angle())


func turned(b: S.Body, was: Quaternion) -> float:
	return rad_to_deg((was.inverse() * b.q).get_angle())


## an arm that starts in the middle of a cranked gear
func _arm() -> void:
	var p := post()
	var c := gear(Vector3(0, 1.6, .24), p, 24, {crank = true})
	var a := bar(Vector3(0, 1.6, .36), Vector3(1.5, 1.6, .36), 10)
	var b := bar(Vector3(0, 1.6, .36), Vector3(-1.5, 1.6, .36), 10)
	ok("what starts on a gear is nailed to it, not to the post", m.linked(a.id, c.id) and m.linked(b.id, c.id) and not m.linked(a.id, p.id) and not m.jammed(c.id), str(m.links.map(func(l): return [l.p, l.q])))
	play(Vector3(0, 0, 1.5))
	ticks(30)
	var was := body(c).q.inverse() * body(a).q
	var th := body(c).th
	g.crank_start()
	var most := 0.0
	for i in 240:
		ticks(1)
		most = maxf(most, slip(body(c), body(a), was))
	ok("you turn it with the crank, and both arms go round", absf(body(c).th - th) > TAU and whole() and most < 4.0, "%.1f turns, the arm is never more than %.1f° off" % [(body(c).th - th) / TAU, most])


func _axle() -> void:
	post(0, -1)
	post(0, 1)
	var x: Dictionary = m.add_part({k = "axle", mat = "Oak", t = 10, a = [0, 1.9, -1.4], b = [0, 1.9, 1.4]})
	var a := bar(Vector3(0, 1.9, 0), Vector3(1.4, 1.9, 0), 20)
	ok("what starts on an axle is nailed to it", m.linked(a.id, x.id) and m.bearings(x).size() == 2)
	play()
	var b := body(a)
	var was := body(x).q.inverse() * b.q
	var low := 9.0
	var most := 0.0
	for i in 300:
		ticks(1)
		low = minf(low, (b.q * Vector3.RIGHT).y)
		most = maxf(most, slip(body(x), b, was))
	ok("its weight turns the axle, and it swings there", low < -.98 and most < 4.0 and whole() and absf(body(x).p.y - 1.9) < .03, "lowest %.2f, %.1f° off" % [low, most])


## four heavy arms on an axle, driven by a small gear on a big one. The ready-made machine is this one
func _whirl() -> Array:
	post(0, -.5)
	var p := post(0, .5)
	var x: Dictionary = m.add_part({k = "axle", mat = "Oak", t = 12, a = [0, 1.9, -1.3], b = [0, 1.9, .9]})
	gear(Vector3(0, 1.9, .74), x, 48)
	var c := gear(Vector3(0, 1.06, .74), p, 12, {crank = true})
	var arms := []
	for d in [Vector3.RIGHT, Vector3.UP, Vector3.LEFT, Vector3.DOWN]:
		arms.append(bar(Vector3(0, 1.9, -1.1), Vector3(0, 1.9, -1.1) + d * 1.7, 14))
	return [x, c, arms]


func _mill() -> void:
	var all := _whirl()
	var x: Dictionary = all[0]
	var c: Dictionary = all[1]
	var arms: Array = all[2]
	ok("the big gear meshes with the small one", Sh.meshes(c, m.parts[3]) > 3.9 and not m.jammed(x.id))
	for fast in [1.0, 20.0]:
		play(Vector3(.2, 0, 2.0))
		ticks(30)
		var was: Array = arms.map(func(a): return body(x).q.inverse() * body(a).q)
		var th := body(c).th
		g.crank_fast = fast
		g.crank_start()
		var most := 0.0
		var w := 0.0
		for i in 400:
			ticks(1)
			w = maxf(w, body(x).w.length())
			for k in 4:
				most = maxf(most, slip(body(x), body(arms[k]), was[k]))
		ok("four arms of %d kg turn with it" % int(M.mass_of(arms[0])), w > 1.0 and whole() and most < 6.0, "crank x%d: %.1f turns, up to %.1f rad/s, %.1f° off" % [fast, (body(c).th - th) / TAU, w, most])
		g.crank_stop()
		g.crank_fast = 1.0
		g.stop()


## everything that can be built can be fixed to a gear, a wheel or an axle
func _kinds() -> void:
	for hub in ["gear", "wheel", "axle", "flat gear"]:
		for k in ["beam", "log", "stone", "platform", "wall"]:
			m.from_text('{"parts":[],"links":[]}')
			var c: Dictionary
			var at := Vector3(0, 1.9, .36 if k != "platform" else .32)
			if hub == "axle":
				post(0, -1)
				post(0, 1)
				c = m.add_part({k = "axle", mat = "Oak", t = 10, a = [0, 1.9, -1.4], b = [0, 1.9, 1.4]})
				at.z = 0.0
			elif hub == "flat gear":
				c = gear(Vector3(0, 2.52, 0), post(), 30, {n = [0, 1, 0]})
				at = Vector3(0, 2.64, 0)
			else:
				c = gear(Vector3(0, 1.9, .24), post(), 30, {wheel = true, rad = .45, wide = .14, smooth = true} if hub == "wheel" else {})
			var a := {}
			var up: bool = hub == "flat gear"
			match k:
				"beam": a = bar(at, at + Vector3(1, 0, 0), 12)
				"log": a = bar(at + Vector3(0, .05 if up else 0.0, 0), at + Vector3(1, .05 if up else 0.0, 0), 20, {k = "log", sharp = 20})
				"stone": a = m.add_part({k = "stone", size = 30, a = M.arr(at + (Vector3(.1, .08, 0) if up else Vector3(.2, 0, .08)))})
				"platform": a = m.add_part({k = "platform", mat = "Oak", th = .1, a = M.arr(at + Vector3(-1, .06, -.6 if up else 0.0)), b = M.arr(at + Vector3(1, .06, .6 if up else .8))})
				"wall": a = m.add_part({k = "wall", mat = "Oak", h = 1.0, th = .12, a = M.arr(at + Vector3(-.5, -.07 if up else -.5, 0)), b = M.arr(at + Vector3(.5, -.07 if up else -.5, 0))})
			if hub == "axle" and k in ["platform", "wall"]: # an axle turns in these, until the nail tool fixes them
				g.ed.make_joint("nail", int(a.id), Vector3(0, 1.9, 0))
			var tied := m.linked(a.id, c.id) and not m.jammed(c.id)
			play()
			ticks(10)
			var was := body(c).q.inverse() * body(a).q
			var q0 := body(a).q
			var n := body(c).q * Vector3.BACK
			var most := 0.0
			var fast := 0.0
			for i in 90:
				body(c).w += n * .8
				ticks(1)
				most = maxf(most, slip(body(c), body(a), was))
				fast = maxf(fast, body(a).w.length())
			ok("%s on a %s" % [k, hub], tied and whole() and most < 5.0 and fast > .7, "turns at %.1f rad/s, %.1f° off%s" % [fast, most, "" if tied else ", NOT FIXED"])
			g.stop()


## what the tools do: nail, hinge and lock where a beam and an axle or gear meet
func _tools() -> void:
	var ed = g.ed
	ed.opt.beam.dig = false
	ed.opt.beam.t = 14
	post(0, -1)
	post(0, 1)
	var x: Dictionary = m.add_part({k = "axle", mat = "Oak", t = 10, a = [0, 1.9, -1.4], b = [0, 1.9, 1.4]})
	var a: Dictionary = ed.make("beam", Vector3(-1.2, 1.9, 0), Vector3(1.2, 1.9, 0))
	ok("a beam across an axle: the axle turns in it, as ever", not m.linked(a.id, x.id) and m.bearings(x).size() == 3, g.hud._tip.text if g.hud.get("_tip") else "")
	ed.make_joint("nail", int(a.id), Vector3(.05, 1.95, 0))
	ok("the nail tool on the beam fixes it", m.linked(a.id, x.id) and m.bearings(x).size() == 2 and not m.jammed(x.id))
	var l: Dictionary = m.links.filter(func(k): return int(k.p) == int(a.id) and int(k.q) == int(x.id) or int(k.q) == int(a.id) and int(k.p) == int(x.id))[0]
	ed._as_joint(l, "hinge")
	ok("the hinge tool lets the axle turn in it again", not m.linked(a.id, x.id) and m.bearings(x).size() == 3)
	ed.make_joint("nail", int(x.id), Vector3(0, 1.95, .02))
	ok("the nail tool on the axle does the same", m.linked(a.id, x.id))
	ed.make_joint("nail", int(x.id), Vector3(0, 1.9, 1))
	ok("nailed to a post it is stuck, and the test says so", m.jammed(x.id) and "cannot turn" in ed.test(), ed.tr.warn[0] if ed.tr.warn else "")
	# where a beam goes that is drawn from a gear
	m.from_text('{"parts":[],"links":[]}')
	var c := gear(Vector3(0, 1.6, .24), post(), 24)
	g.rebuild()
	ed.tool = "beam"
	var s: Dictionary = ed._on_hub(c, Vector3(.03, 1.63, .3))
	ok("a beam from the middle of a gear lies flat on its outer side", absf(s.at.x) + absf(s.at.y - 1.6) < .001 and absf(s.at.z - .405) < .01, str(s.at))
	a = ed.make("beam", s.at, s.at + Vector3(1.4, 0, 0))
	ok("and is fixed to it", m.linked(a.id, c.id) and m.links.size() == 1)
	s = ed._on_hub(c, Vector3(-.21, 1.61, .3))
	ok("further out it starts where you click", absf(s.at.x + .2) < .03)
	var lock: bool = ed.make_joint("lock", int(c.id), Vector3(0, 1.6, .2))
	ok("a lock on a gear holds it to the post until the lever opens it", lock and m.linked(c.id, 1) and not m.jammed(c.id))
	play()
	ticks(60)
	var still := absf(S.theta(body(c)))
	m.release("red")
	ticks(60)
	ok("locked it stands still, then the arm falls", still < .05 and absf(S.theta(body(c))) > .8, "%.2f, then %.2f" % [still, S.theta(body(c))])


## a rod from the rim of a gear pushes a beam to and fro
func _rod() -> void:
	var p := post()
	var c := gear(Vector3(0, 1.6, .24), p, 40, {crank = true})
	var q := post(3.0, .7, 1.6)
	var arm := bar(Vector3(3, 1.6, .5), Vector3(3, .5, .5), 10)
	m.links = []
	m.links.append({k = "hinge", p = int(arm.id), q = int(q.id), at = [3, 1.5, .5], ax = [0, 0, 1], col = "none"})
	var rod := bar(Vector3(.3, 1.6, .36), Vector3(3, .6, .4), 8)
	m.links = m.links.slice(0, 1)
	g.ed.make_joint("hinge", int(rod.id), Vector3(.3, 1.6, .36))
	g.ed.make_joint("hinge", int(rod.id), Vector3(3, .6, .42))
	ok("the hinge tool joins a rod to the rim, its axis is that of the gear", m.links.size() == 3 and m.linked(rod.id, c.id) and m.links[1].ax == [0.0, 0.0, 1.0], str(m.links.map(func(l): return [l.k, l.p, l.q])))
	play(Vector3(0, 0, 1.5))
	ticks(30)
	var lo := 9.0
	var hi := -9.0
	var th := body(c).th
	g.crank_start()
	for i in 300:
		ticks(1)
		var e := (body(arm).q * (Vector3.RIGHT)).x
		lo = minf(lo, e)
		hi = maxf(hi, e)
	ok("turning the gear swings the arm to and fro", hi - lo > .3 and absf(body(c).th - th) > TAU and whole(), "%.2f to %.2f, %.1f turns" % [lo, hi, (body(c).th - th) / TAU])


## moving, copying and turning takes the arms along
func _move() -> void:
	var p := post()
	var c := gear(Vector3(0, 1.6, .24), p)
	var a := bar(Vector3(0, 1.6, .36), Vector3(1.5, 1.6, .36), 10)
	var tip_ := bar(Vector3(1.5, 1.6, .36), Vector3(1.5, 2.2, .36), 10)
	var far := post(5)
	var was: Array = m.parts.duplicate(true)
	Sh.settle(m, Sh.move_set(m, [int(p.id)], Vector3(0, 0, 2)), was)
	ok("the post takes the gear along, and the gear its arm", absf(a.a[2] - 2.36) < .001 and absf(tip_.a[2] - 2.36) < .001 and far.a[2] == 0.0 and m.linked(a.id, c.id) and m.links.size() == 2)
	var n: int = Sh.copy_set(m, [int(p.id)], Vector3(0, 0, 3)).size()
	ok("a copy has all of it", n == 4 and m.links.size() == 4, "%d parts" % n)
	was = m.parts.duplicate(true)
	Sh.settle(m, Sh.move_set(m, [int(a.id)], Vector3(0, 0, 1)), was)
	ok("an arm that is moved away is no longer fixed", not m.linked(a.id, c.id))
	was = m.parts.duplicate(true)
	Sh.settle(m, Sh.move_set(m, [int(a.id)], Vector3(0, 0, -1)), was)
	ok("moved back it is", m.linked(a.id, c.id))


## a frame that only comes near a gear is not nailed to it
func _jam() -> void:
	var p := post()
	var c := gear(Vector3(0, 1.6, .24), p)
	var q := post(1.0, .36)
	var a := bar(Vector3(1.0, 1.6, .36), Vector3(.1, 1.6, .36), 10)
	ok("a beam from another post that ends at a gear holds on to the post only", m.linked(a.id, q.id) and not m.linked(a.id, c.id))
	var b := bar(Vector3(0, 1.6, .36), Vector3(1.0, 1.6, .36), 10)
	post(4, -1)
	var r := post(4, 1)
	var x: Dictionary = m.add_part({k = "axle", mat = "Oak", t = 10, a = [4, 1.9, -1.4], b = [4, 1.9, 1.4]})
	var d := bar(Vector3(4, 1.9, 1), Vector3(5, 2.4, 1), 10)
	var e := bar(Vector3(4, 2.0, .6), Vector3(4, 2.6, .6), 10)
	ok("nor do a brace that starts on a post where an axle goes through, or a beam beside the axle", m.linked(d.id, r.id) and not m.linked(d.id, x.id) and not m.linked(e.id, x.id), str(m.links.map(func(l): return [l.p, l.q])))
	ok("neither does one from the gear to that post", not m.linked(b.id, c.id) and m.linked(b.id, q.id))


## too much weight tears the arm off, and the gear goes on turning
func _tear() -> void:
	var p := post(0, 0, 3.4)
	var c := gear(Vector3(0, 2.6, .24), p, 24, {crank = true})
	var a := bar(Vector3(0, 2.6, .36), Vector3(2.0, 2.6, .36), 6, {mat = "Pine"})
	play()
	ticks(30)
	var b := body(a)
	var s: S.Body = g.make_loose({k = "stone", size = 90.0}, Vector3(1.8, 3.6, .36))
	s.v = Vector3(0, -9, 0)
	ticks(90)
	ok("a great stone tears or breaks the arm, the gear stays", (not m.live.has(int(a.id)) or m.live_links.any(func(o): return o.j and o.j.dead)) and M.solids(m.live[int(p.id)]).has(body(c).par) and b.p.is_finite())


## arms hit whoever stands in their way: a bruise at the speed of a hand, far worse when they are fast
func _hit() -> void:
	var all := _whirl()
	for fast in [1.0, 6.0]:
		play()
		var w := 0.0
		for i in 340:
			var b := body(all[1]) # somebody else is at the crank
			if b.w.dot(b.q * Vector3.BACK) < S.CRANKSPEED * fast:
				b.w += b.q * Vector3.BACK * (450.0 * S.HANDLE * fast * b.ii.z * DT)
			ticks(1)
			if i == 250 or i > 250 and i % 15 == 0 and g.me.pain == 0.0:
				w = body(all[0]).w.length()
				g.me.place(Vector3(1.4, 0, -1.1), 0.0)
		var hurt: bool = g.me.pain > 0.0 or g.me.dead
		ok("arms at %.1f rad/s %s" % [w, "throw you down" if fast > 1.0 else "bruise you"], hurt and g.me.dead == (fast > 1.0) or g.me.rag and fast > 1.0, "pain %.0f, fell %s, dead %s, %s" % [g.me.pain, g.me.rag, g.me.dead, g.hud.last()])
		g.stop()
