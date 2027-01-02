extends RefCounted
## Wood that bends before it breaks. A beam, log or platform that is long enough for its thickness becomes a row of stiff
## pieces (Live.segs) with springs between them (joints with `grain`). Everybody else still sees one part: Live.body is the
## piece in its middle, `off` of a body says where in the part that piece sits. Breaking is left to the solver, as ever.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")

const MOST := 60 ## so many parts bend at once. In a bigger building the stiffest ones stay stiff
const LEAST := .03 ## what would sink less than this (m) before it breaks is not worth the work
const CALM := .08 ## how fast the wood swallows its own swinging: 0 never, 1 at once
const SOFT_IN := 1.2 ## s: everything starts stiff and settles slowly under its load, or every start would be a jolt
const SLIP := 1.5e-6 ## m for every N that pulls at it: so much the wood stretches where two pieces meet
const WOODS := ["Pine", "Oak", "Ironwood"]


## how far the outermost fibres stretch before they tear
static func strain(p: Dictionary) -> float:
	return R.GIVE * R.MATS[p.mat].flex * p.get("flex", 100) / 100.0


## how thick it is the way it bends most easily
static func thin(p: Dictionary) -> float:
	return M.thick(p) if p.k == "platform" else minf(p.t, p.get("t2", p.t)) / 100.0


static func length_of(p: Dictionary) -> float:
	if p.k == "platform":
		var h: Vector3 = p.half if p.has("half") else M.shape(p).h[0]
		return 2.0 * maxf(h.x, h.z)
	return M.v(p.a).distance_to(M.v(p.b))


static func can(p: Dictionary) -> bool:
	return p.k in ["beam", "log", "platform"] and p.get("mat", "") in WOODS and not p.has("gone") and not p.get("camp", false) and p.get("flex", 100) > 0


## How high it groans: 1 is a beam of 20 cm and 4 m. Thick and long is deep, thin and short is high
static func tone(p: Dictionary) -> float:
	var t := thin(p)
	var wide := 0.0
	if p.k == "platform":
		var h: Vector3 = p.half if p.has("half") else M.shape(p).h[0]
		wide = 2.0 * minf(h.x, h.z)
	else:
		wide = maxf(p.t, p.get("t2", p.t)) / 100.0
	var thick := sqrt(t * minf(wide, t * 4.0)) # a broad floor is deeper than a beam as thin as its boards
	return clampf(pow(.2 / thick, .45) * pow(4.0 / maxf(.3, length_of(p)), .3), .55, 1.6)


## how far (m) it gives before it breaks: in the middle between two supports, or at the top of a post
static func sag(p: Dictionary) -> float:
	return 2.0 * strain(p) / thin(p) * pow(length_of(p), 2) / (3.0 if p.get("dug", false) else 12.0) if can(p) else 0.0


## Which parts of a plan bend, iron of every kind too (iron.gd). Wood that nothing holds stays stiff: a log to throw, a ram that only hangs on ropes
static func choose(m: M) -> Dictionary:
	var held := m.fastened()
	var l := []
	var out := {}
	for p in m.parts:
		if M.Iron.can(p):
			if out.size() < M.Iron.MOST and not (p.get("dug", false) and (p.k == "platform" or _buried(m, p, length_of(p)) > length_of(p) * .6)):
				out[int(p.id)] = true
			continue
		if not (held.has(int(p.id)) or p.get("dug", false)) or p.k == "platform" and p.get("dug", false):
			continue
		if p.get("dug", false) and _buried(m, p, length_of(p)) > length_of(p) * .6:
			continue # it lies in the ground, or nearly
		var s := sag(p)
		if s >= LEAST:
			l.append([s * (1.0 if held.has(int(p.id)) else .1), int(p.id)])
	l.sort_custom(func(a, b): return a[0] > b[0])
	for x in l.slice(0, MOST):
		out[x[1]] = true
	return out


## Makes the pieces. b is the whole part as one body that is not in the solver yet
static func grow(m: M, p: Dictionary, b: S.Body, length: float) -> Array[S.Body]:
	var dug: bool = p.get("dug", false)
	var end := m.dug_end(p) if dug else 0 # 1: its far end is in the ground, -1: its near end
	m._bend_of(p, b, maxf(length, .7), end)
	var ax := b.bx
	var weak := 0 if b.bcap_s[0] <= b.bcap_s[1] else 1
	var iron := M.Iron.is_(p)
	var turn := 0.0 if iron else 2.0 * strain(p) / thin(p) * length # how far its ends turn against each other before it breaks
	var n := M.Iron.pieces(length) if iron else 3 if turn < .9 else 5 if turn < 1.9 else 7
	while n > 3 and length / n < .2:
		n -= 2
	var ls: Array[float] = []
	if dug:
		ls.append(maxf(.12, _buried(m, p, length)))
		for i in n - 1:
			ls.append((length - ls[0]) / (n - 1))
		if end > 0:
			ls.reverse()
	else:
		for i in n:
			ls.append(length / n)
	var kg := M.mass_of(p)
	var segs: Array[S.Body] = []
	var x := -length * .5
	for i in n:
		var s := S.Body.new()
		var o := Vector3.ZERO
		o[ax] = x + ls[i] * .5
		x += ls[i]
		_shape(s, b, ax, ls[i], i == 0, i == n - 1)
		s.pt = p
		s.sub = true
		s.off = o
		s.p = b.to_w(o)
		s.q = b.q
		s.walk = b.walk
		s.bl = ls[i]
		m.sim.add(s)
		var root: bool = dug and i == (n - 1 if end > 0 else 0)
		m.sim.track(s, ax, ls[i], [[b.bcap_i[0], b.bcap_s[0]], [b.bcap_i[1], b.bcap_s[1]]], b.bsig * (M.Iron.HOLD if iron else 1.0), end if root else 0)
		if not root:
			weigh(s, kg * ls[i] / length, kg, length)
		segs.append(s)
	if iron:
		for i in n - 1:
			M.Iron.tie(m, segs[i], segs[i + 1], b.bsig * (2.0 if p.has("blade") else 1.0))
			for k in i + 1:
				m.sim.pass_through(segs[k], segs[i + 1])
		return segs
	var ei := b.bsig * b.bcap_s[weak] / (2.0 * strain(p) / thin(p))
	# between two supports that do not move it could not sink without becoming longer. Real nails slip a little, here the wood
	# stretches instead. Posts do not, or they would sink under a house
	var slip := 0.0
	if not dug and absf((b.q * S._unit(ax)).y) < .5:
		slip = minf(SLIP, pow(sag(p), 2) * length / (2.25 * ei) / (n - 1))
	var beat := (3.5 if dug else 9.9) * sqrt(ei / (kg / length * pow(length, 4))) # so fast it swings, rad/s
	var calm := [] # all springs first, then all that calms them. Mixed, the one works against the other and it sags too far
	for i in n - 1:
		calm.append(tie(m, segs[i], segs[i + 1], ei, b.bcap_i[weak], maxf(b.bcap_s[0], b.bcap_s[1]) > 1.25 * b.bcap_s[weak], slip, 2.0 * CALM / beat))
	for c in calm:
		var d := m.sim.joint("ball", c[0], c[1], c[2])
		d.grain = 0.0
		d.lim = 9.0
		d.give = c[3]
		d.bend = c[4]
	for i in n:
		for k in i:
			m.sim.pass_through(segs[k], segs[i])
	return segs


## how much of a dug part is fixed: all of it that touches earth, also the lower edge of a thick slanted one
static func _buried(m: M, p: Dictionary, length: float) -> float:
	var a := M.v(p.a)
	var b := M.v(p.b)
	if m.dug_end(p) > 0:
		var c := a
		a = b
		b = c
	var u := (b - a) / length
	var low: float = M.part_r(p) # from its middle line to its lowest edge. The solver rounds off the ends of every piece
	if M.boxy(p):
		var sh := M.shape(p)
		low = absf((sh.q * Vector3.UP).y) * sh.h[0].y + absf((sh.q * Vector3.BACK).y) * sh.h[0].z
	var root := .12
	var n := ceili(length / .05)
	for i in n + 1:
		var x := a + u * length * i / n
		var pit := m.pit_floor(x)
		if x.y - low < (pit if pit < 0.0 else m.sim.ground_at(x.x, x.z)) + .02:
			root = length * i / n + .05
	return root


## the same wood, but only this long. Inside the part the pieces overlap, so that nothing slips in between
static func _shape(s: S.Body, b: S.Body, ax: int, length: float, first: bool, last: bool) -> void:
	if b.bo.size() > 0:
		var h := b.bh[0]
		h[ax] = length * .5
		s.bo = PackedVector3Array([Vector3.ZERO])
		s.bh = PackedVector3Array([h])
		return
	var r := b.cr[0]
	var lo := -length * .5 + (r if first else 0.0)
	var hi := length * .5 - (r if last else 0.0)
	if lo > hi:
		lo = (lo + hi) * .5
		hi = lo
	s.ca = PackedVector3Array([Vector3(lo, 0, 0)])
	s.cb = PackedVector3Array([Vector3(hi, 0, 0)])
	s.cr = PackedFloat32Array([r])


## Short pieces turn too easily for the solver to hold them exactly. All pieces together get a fifth more swing than the real
## beam has, and with that it bends as much as theory says
static func weigh(s: S.Body, m: float, all: float, length: float) -> void:
	var h := s.bh[0] if s.bo.size() > 0 else Vector3(s.bl * .5, s.cr[0], s.cr[0])
	var ii := M.box_inertia(m, h)
	var more := .2 * m * length * length / 12.0
	for k in 3: # about its own length too: a row of pieces that roll too easily starts to buzz
		ii[k] = maxf(ii[k], more) if k == (s.bx if s.bend else 0) else ii[k] + more
	s.set_mass(maxf(m, all * .02), ii)


## two pieces become neighbours: a spring, and a hinge for what is much wider than thick. Returns what calms it: [the two,
## where, how far it gives, how much]
static func tie(m: M, a: S.Body, b: S.Body, ei: float, i: int, flat: bool, slip: float, calm: float) -> Array:
	var o := Vector3.ZERO
	o[a.bx] = a.bl * .5
	var at := a.to_w(o)
	var w := a.ii[i] + b.ii[i]
	var h: float = 1.0 / m.sim.rate
	var give := ((a.bl if a.im > 0.0 else 0.0) + (b.bl if b.im > 0.0 else 0.0)) * .5 / ei
	var j := m.sim.joint("nail", a, b, at)
	j.grain = maxf(give * .05, give - w * h * h) # the solver itself yields a little
	j.bend = j.grain * .04 if m.sim.time < .1 else j.grain
	j.give = slip * (3.0 if flat else 2.0)
	if flat:
		var k := m.sim.joint("hinge", a, b, at, a.q * S._unit(i))
		k.grain = 0.0
		k.give = j.give
	return [a, b, at, j.give, minf(.6, calm * w * h / give) / h]


# ---------------------------------------------------------------- while it stands

## once every tick, before the solver runs
static func step(m: M, dt: float) -> void:
	M.Iron.step(m)
	if m.limber_t < SOFT_IN:
		m.limber_t += dt
		var k := lerpf(.04, 1.0, smoothstep(0.0, 1.0, m.limber_t / SOFT_IN))
		for j in m.sim.joints:
			if j.grain > 0.0:
				j.bend = j.grain * k
	m.loose_t -= dt
	if m.loose_t > 0.0:
		return
	m.loose_t = .25
	var tied := {}
	for j in m.sim.joints:
		if j.grain < 0.0 and not j.dead:
			tied[j.a] = true
			tied[j.b] = true
	for r in m.sim.ropes:
		if not r.dead and not r.open:
			for b in r.bodies:
				tied[b] = true
	for l in m.live.values():
		if l.segs.is_empty() or M.Iron.is_(l.p) or l.segs.any(func(b): return b.im == 0.0 or tied.has(b)):
			continue
		# nothing holds it any more and it is straight again: one thing that lies about. One that still sags between two walls
		# goes on sagging until somebody takes it
		var still := crook(l) < .015
		for i in l.segs.size() - 1:
			if (l.segs[i].q.inverse() * l.segs[i + 1].q).get_angle() > .04 or (l.segs[i].w - l.segs[i + 1].w).length() > 1.5:
				still = false
		if still:
			stiffen(m, l)


## how far (m) it is from being straight
static func crook(l: M.Live) -> float:
	var a: S.Body = l.segs[0]
	var e: S.Body = l.segs[-1]
	var way := (e.p - a.p).normalized()
	var d := 0.0
	for s in l.segs:
		d = maxf(d, (s.p - a.p).cross(way).length())
	return d


## can it be picked up? The piece b belongs to something that bends
static func unheld(m: M, b: S.Body) -> bool:
	var l: M.Live = m.live.get(int(b.pt.get("id", -1)))
	if not l or l.segs.any(func(x): return x.im == 0.0 or x.gone):
		return false
	return not m.sim.joints.any(func(j): return not j.dead and j.grain < 0.0 and (l.segs.has(j.a) or l.segs.has(j.b)))


## the whole part becomes one stiff body, where it is now. What was fastened to it stays fastened in the same place
static func stiffen(m: M, l: M.Live) -> void:
	if l.segs.is_empty():
		return
	var p := l.p
	var ax := l.body.bx
	var long := 0.0
	var mid := Vector3.ZERO
	var v := Vector3.ZERO
	var kg := 0.0
	for s in l.segs:
		long += s.bl
		mid += s.p * s.bl
		v += s.v * s.m
		kg += s.m
	var a: S.Body = l.segs[0]
	var e: S.Body = l.segs[-1]
	var u := S._unit(ax)
	var way := (e.to_w(u * e.bl * .5) - a.to_w(u * -a.bl * .5)).normalized()
	var q := l.body.q
	var from := (q * u).normalized()
	if from.dot(way) > -.9:
		q = (Quaternion(from, way) * q).normalized()
	var plan := p
	if p.k == "platform" and not p.has("half"):
		plan = p.duplicate()
		plan.half = M.shape(p).h[0]
	var b := m._body_for(plan, long)
	b.pt = p
	b.p = mid / long
	b.q = q
	if M.Iron.is_(p) and p.k != "platform" and crook(l) > .015:
		M.Iron.crooked(l, b)
	b.v = v / maxf(kg, .001)
	var d := e.p - a.p
	b.w = d.cross(e.v - a.v) / maxf(.01, d.length_squared()) + way * l.body.w.dot(way)
	var was: Array[S.Body] = l.segs
	m._weigh(p, b, long)
	m.sim.add(b)
	m._bend_of(p, b, long, 0)
	b.bsig = l.body.bsig
	b.damp = l.body.damp
	b.grp = l.body.grp
	b.door = l.body.door
	l.segs = []
	l.body = b
	l.shown_p = Vector3.INF
	for o in m.sim.bodies:
		if o != b and not was.has(o) and was.any(func(s): return m.sim.ignore.has(S.key(o, s))):
			m.sim.let_part(o, b)
	for s in was:
		_move_over(m, s, b)
		m.sim.drop_keep(s)
	for o in m.sim.bodies: # straight again it may reach into what it lay on
		if o != b and not o.gone and o.p.distance_to(b.p) < o.br + b.br:
			m.sim.let_part(o, b)


## everything that holds on to one body now holds on to another, exactly where it is
static func _move_over(m: M, x: S.Body, b: S.Body) -> void:
	for j in m.sim.joints:
		if j.dead or (j.a != x and j.b != x):
			continue
		if j.grain >= 0.0:
			j.dead = true
			continue
		if j.a == x:
			j.la = b.to_l(x.to_w(j.la))
			j.aa = b.q.inverse() * (x.q * j.aa)
			j.a = b
		else:
			j.lb = b.to_l(x.to_w(j.lb))
			j.ab = b.q.inverse() * (x.q * j.ab)
			j.b = b
		j.rel = (j.rel if j.kind == "ball" else j.a.q.inverse() * j.b.q)
		m.sim.pass_through(j.a, j.b)
	for r in m.sim.ropes:
		for i in r.bodies.size():
			if r.bodies[i] == x:
				r.locals[i] = b.to_l(x.to_w(r.locals[i]))
				r.bodies[i] = b
	for k in m.live_links:
		if k.a == x:
			k.local = b.to_l(x.to_w(k.local))
			k.a = b
	for k in m.live.values():
		if k.host == x:
			k.loc = b.to_l(x.to_w(k.loc))
			k.host = b
		if k.body and k.body.par == x:
			m._measure_from(k.body, b)


# ---------------------------------------------------------------- breaking

## It snaps at this place of this piece. Both halves stay as bent as they were, and whip back on their own
static func snap(m: M, l: M.Live, b: S.Body, s: float) -> bool:
	var ax := b.bx
	var p := l.p
	var lo := 1e9
	var hi := -1e9
	for x in l.segs:
		lo = minf(lo, x.off[ax] - x.bl * .5)
		hi = maxf(hi, x.off[ax] + x.bl * .5)
	if hi - lo < .7:
		return false
	s = clampf(s + b.off[ax], lo + m.stub, hi - m.stub)
	var k := 0
	while k < l.segs.size() - 1 and s > l.segs[k].off[ax] + l.segs[k].bl * .5:
		k += 1
	b = l.segs[k]
	var here := s - b.off[ax]
	m.heirs = []
	if b.bl * .5 - absf(here) < .1: # so close to where two pieces meet: there
		if here < 0.0:
			k -= 1
			b = l.segs[k]
		s = b.off[ax] + b.bl * .5
		if k < 0 or k >= l.segs.size() - 1:
			return false
		for j in m.sim.joints:
			if j.grain >= 0.0 and (j.a == b and j.b == l.segs[k + 1] or j.b == b and j.a == l.segs[k + 1]):
				j.dead = true
	else:
		_split(m, l, k, here)
	var two := [l.segs.slice(0, k + 1), l.segs.slice(k + 1)]
	var sd := randf() * 999.0
	for side in 2:
		var ends := [lo, s] if side == 0 else [s, hi]
		var ln: float = ends[1] - ends[0]
		var o := Vector3.ZERO
		o[ax] = (ends[0] + ends[1]) * .5
		var segs: Array[S.Body] = []
		segs.assign(two[side])
		var np := m.half_of(p, side, sd, ln, ax, l.segs[0])
		np.dug = segs.any(func(x): return x.im == 0.0)
		for x in segs:
			x.off -= o
			x.pt = np
			x.bsig = maxf(x.bsig, m.strong(np) * 50.0 if M.Iron.is_(np) else m.strong(np) * 12.0) # what is left does not go on breaking by itself
			x.damp = 1.1
			x.rare = true
			if x.im > 0.0:
				x.shy = m.sim.time + .2
		var main: S.Body = segs[0]
		for x in segs:
			if absf(x.off[ax]) < absf(main.off[ax]):
				main = x
		if segs.size() == 1:
			main.sub = false
			main.off = Vector3.ZERO
			segs = []
		m.heirs.append(m._live(np, main, m._cuts_of(l, o, func(x): return (x[ax] > s) == (side == 1)), PackedFloat32Array(), segs))
	for x in two[0]:
		for y in two[1]:
			m.sim.meet_again(x, y)
	m._gone(l)
	return true


## one piece becomes two
static func _split(m: M, l: M.Live, k: int, here: float) -> void:
	var b: S.Body = l.segs[k]
	var ax := b.bx
	var whole := 0.0
	for x in l.segs:
		whole += x.bl
	var made_: Array[S.Body] = []
	var offs := []
	m.sim.drop_keep(b)
	for side in 2:
		var ln := b.bl * .5 - here if side else here + b.bl * .5
		var o := Vector3.ZERO
		o[ax] = here + ln * .5 if side else -b.bl * .5 + ln * .5
		var nb := S.Body.new()
		_shape(nb, b, ax, ln, k == 0 or side == 1, k == l.segs.size() - 1 or side == 0)
		nb.pt = l.p
		nb.sub = true
		nb.off = b.off + o
		nb.walk = b.walk
		nb.door = b.door
		nb.grp = b.grp
		nb.p = b.to_w(o)
		nb.q = b.q
		nb.bl = ln
		if b.im != 0.0:
			nb.v = b.vel_at(nb.p - b.p)
			nb.w = b.w
		m.sim.add(nb)
		var fixed: bool = b.im == 0.0 and (side == 1 if b.bfix > 0 else side == 0)
		m.sim.track(nb, ax, ln, [[b.bcap_i[0], b.bcap_s[0]], [b.bcap_i[1], b.bcap_s[1]]], b.bsig, b.bfix if fixed else 0)
		if not fixed:
			var kg := M.mass_of(l.p)
			weigh(nb, kg * ln / whole, kg, whole)
		made_.append(nb)
		offs.append(o)
	m._hand_over(b, made_, offs, func(x): return 1 if x[ax] > here else 0, true)
	l.segs[k] = made_[0]
	l.segs.insert(k + 1, made_[1])
	for side in 2: # the pieces of one half never hit each other
		for x in l.segs.slice(0, k) if side == 0 else l.segs.slice(k + 2):
			m.sim.pass_through(x, made_[side])
