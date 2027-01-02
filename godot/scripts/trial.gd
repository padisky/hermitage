extends RefCounted
## Tries out a copy of the plan, a little every picture, so that building never stutters.
## First how much every part has to carry, then (if asked) where everything would move.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Sh := preload("res://scripts/shaping.gd")

var strain := {} ## part id: {own, you, troll}, 1 is where it snaps
var links := [] ## the same for every joint and rope, in the order of the plan
var warn: Array[String] = []
var wind := {} ## part id: the path while the cranks turn
var go := {} ## part id: the path once every lever is open
var said := ""
var done := true
var _m := M.new()
var _s := S.new()
var _i := 0
var _movie := false
var _dead := []
var _y0 := {}
var _peaks := []
var _broke := 0
var _still := 0.0
var _th := {}
var _why := ""


func start(plan: String, movie := false) -> void:
	_m = M.new()
	_m.from_text(plan)
	_s = S.new()
	_m.limber = movie # the loads are worked out on stiff wood, the movement on wood that bends
	_m.compile(_s)
	_movie = movie
	_i = 0
	_dead = []
	_peaks = []
	_y0 = {}
	_broke = 0
	_still = 0.0
	_th = {}
	_why = ""
	done = _m.parts.is_empty() or _m.parts.size() > 120
	if movie:
		wind = {}
		go = {}
		said = ""
		_s.on_break = func(_j): _broke += 1
		_s.on_snap = func(b, at): _broke += int(_m.snap(b, at))
		return
	strain = {}
	links = []
	warn = []
	_s.no_snap = true
	_s.no_rest = true
	_s.on_break = func(j): _dead.append(j)
	for l in _m.live.values():
		if l.body and l.body.bend:
			_y0[int(l.p.id)] = l.body.p.y


## works for some milliseconds. True once it is finished
func step(ms: float) -> bool:
	var t := Time.get_ticks_usec()
	while not done and (Time.get_ticks_usec() - t) < ms * 1000.0:
		if _movie:
			_film()
		else:
			_test()
	return done


func _peak() -> Dictionary:
	var out := {}
	for l in _m.live.values():
		if l.body and l.body.bend and absf(l.body.p.y - _y0.get(int(l.p.id), 0.0)) < .25:
			out[int(l.p.id)] = l.body.bpeak
	return out


func _test() -> void:
	if _i == 34:
		for o in _m.live_links:
			links.append(0.0 if not o.j and not o.r else 1.01 if (o.j.dead if o.j else o.r.dead) else o.j.peak if o.j else o.r.peak)
		_peaks.append(_peak())
		_broke = _dead.size()
	elif _i == 50:
		_peaks.append(_peak())
	elif _i == 72:
		_peaks.append(_peak())
		return _judge()
	var kg := 0.0 if _i < 34 else 80.0 if _i < 50 else 1100.0
	for b in _s.bodies:
		b.press_f = 0.0
		if kg > 0.0 and b.im > 0.0 and b.pt.get("k", "") == "platform":
			b.press = b.p
			b.press_f = kg * R.GRAV
	_s.simulate(1.0 / 60.0)
	_i += 1


func _judge() -> void:
	done = true
	for id in _peaks[0]:
		var v: float = _peaks[0][id]
		strain[id] = {own = v, you = _peaks[1].get(id, 2.0), troll = _peaks[2].get(id, 2.0)}
		var p := _m.part(id)
		var n := M.name_of(p)
		if v >= 1.0 and M.Iron.is_(p):
			_add("The %s will bend under this load and stay bent. Make it thicker or shorter, or add a post." % n)
		elif v >= 1.0:
			_add("The %s will snap: the gap between its supports is too long. Add a post near the middle, or make it thicker." % n if p.k == "platform" else "The %s will snap under this load. Make it thicker, shorter or of stronger wood." % n)
		elif v > .8:
			_add("The %s is close to %s (%d%%)." % [n, "bending" if M.Iron.is_(p) else "snapping", int(v * 100.0)])
	if _broke > 0:
		_add("%s will tear as soon as you run this. Thicker parts make stronger joints." % ("%d joints or ropes" % _broke if _broke > 1 else "A rope" if _dead[0] is S.Rope else "A joint"))
	for w in _m.winds():
		if w.load.pt.is_empty():
			continue
		var n := M.name_of(w.load.pt)
		if w.force <= 0.0:
			_add("A rope winds onto a gear that nothing turns. Give a gear touching it a hand crank.")
		elif w.load.im > 0.0 and w.load.m * R.GRAV > w.force * 1.05:
			_add("Too weak: this %s can pull %d kg, but the %s weighs %d kg. %s" % [M.name_of(w.drum.pt), int(w.force / R.GRAV), n, int(w.load.m), "Raise its strength." if w.drum.pt.k == "winch" else "Turn it with a smaller cranked gear beside it, or use a winch."])
	var opens := {}
	for p in _m.parts:
		if p.k == "lever" or p.k == "plate":
			opens[p.col] = true
	for l in _m.links:
		var c: String = l.get("col", "none")
		if c != "none" and not opens.has(c):
			_add("Nothing opens %s. Add a %s lever or plate." % [c, c])
	for l in _m.links:
		if not l.has("nodes") and l.k == "nail" and l.get("col", "none") == "none":
			var hub := _m.part(l.p) if M.spins(_m.part(l.p)) else _m.part(l.q)
			if M.spins(hub) and _m.jammed(hub.id):
				_add("The %s cannot turn: it is nailed to something that stands still. Erase that nail, or click it with the Hinge tool." % M.name_of(hub))
	for p in _m.parts:
		if p.k == "axle" and Sh.holders(_m, p).is_empty():
			_add("The %s is not held by anything, so it will fall. Let it pass through a beam or a wall." % M.name_of(p))
		if not M.solid(p) or p.k == "platform" or p.get("dug", false):
			continue
		var id := int(p.id)
		if _m.links.any(func(l): return l.nodes.any(func(n): return int(n.p) == id) if l.has("nodes") else int(l.p) == id or int(l.q) == id):
			continue
		var l: M.Live = _m.live.get(id)
		if l and l.body and l.body.p.y > (p.a[1] + (p.b[1] if p.has("b") else p.a[1])) * .5 - .3:
			continue # it lies on something, and stays there
		if minf(p.a[1], p.b[1] if p.has("b") else p.a[1]) > .8:
			_add("The %s is not attached to anything, so it will fall." % M.name_of(p))


func _add(t: String) -> void:
	if not warn.has(t) and warn.size() < 4:
		warn.append(t)


# ---------------------------------------------------------------- show movement

func _note(to: Dictionary) -> void:
	for l in _m.live.values():
		var b: S.Body = l.body
		if b and b.im > 0.0 and not b.ghost:
			var id := int(l.p.id)
			if not to.has(id):
				to[id] = PackedVector3Array()
			var at := b.p
			if l.p.has("b") and not M.flat(l.p) and b.ca.size() > 0:
				at = b.to_w(b.cb[0]) if l.segs.is_empty() else l.segs[-1].to_w(l.segs[-1].cb[0])
			to[id].append(at)


func _film() -> void:
	const WIND := 1100
	const OPEN := 190
	if _i < 30:
		_note(wind)
	elif _i < WIND:
		var cranks := _s.bodies.filter(func(b): return b.crank)
		var ws := _m.winds().filter(func(w): return w.force > 0.0 and not w.r.dead)
		if cranks.is_empty() or ws.is_empty() and (_i > 300 or not _m.has_arms()):
			_i = WIND
			return
		var ld := 0.0
		for w in ws:
			ld = maxf(ld, w.r.load)
		var turned := 0.0
		for b in cranks:
			b.drive = ld < .6
			turned = maxf(turned, absf(b.th - _th.get(b, 0.0)))
			_th[b] = b.th
		_still = _still + 1.0 / 60.0 if turned < .002 else 0.0
		if _still > 1.2 or ld >= .6:
			_why = "the rope is as tight as it dares to go" if ld >= .6 else "it is stuck"
			for b in cranks:
				b.drive = false
			_i = WIND
			return
		if _i % 4 == 0:
			_note(wind)
	elif _i == WIND:
		for b in _s.bodies:
			b.drive = false
		for c in ["red", "blue", "yellow"]:
			_m.release(c)
		_note(go)
	elif _i < WIND + OPEN:
		if _i % 2 == 0:
			_note(go)
	else:
		done = true
		for d in [wind, go]:
			for id in d.keys():
				var length := 0.0
				for k in range(1, d[id].size()):
					length += d[id][k].distance_to(d[id][k - 1])
				if length < .4:
					d.erase(id)
		said = "Pale lines show winding, red lines show what happens when every lever opens." if wind.size() + go.size() > 0 else "Nothing moves."
		if _why != "":
			said += " The crank stops: %s." % _why
		if _broke > 0:
			said += " %d %s." % [_broke, "things break" if _broke > 1 else "thing breaks"]
		return
	M.Flex.step(_m, 1.0 / 60.0)
	_s.simulate(1.0 / 60.0)
	_i += 1
