extends RefCounted
## How much weight is behind a blow. The one rule for everything that strikes and everything that is struck: machines, loose
## things, blades, the troll's club against a wall, your foot against a cart.
##
## Push something at one spot and it gives way, the lighter it is the faster. How many kg it seems to weigh there is what the blow
## has behind it: all that is nailed together counts, a long beam weighs less at its end than in its middle, and an arm on an
## axle takes the gears along that turn with it. What stands in the earth does not give way at all. But nothing comes through a
## nail that the nail cannot pass on, so a thin stick on a heavy cart hits like a stick and breaks.

const S := preload("res://scripts/solver.gd")
const Wi := preload("res://scripts/wield.gd")

const SEC := .01 ## s: so long two hard things touch when they meet
const STILL := 1e7 ## kg: what does not give way
const ROUNDS := 40


## what is nailed together and moves as one
class Lump:
	var all: Array[S.Body] = []
	var im := 0.0 ## 0: it stands in the earth
	var c := Vector3.ZERO
	var ii := Basis() ## how easily it turns, in the world
	var out: Array = [] ## the joints it can move in: [joint, the other lump]
	var v := Vector3.ZERO ## how it moves when it is pushed with 1 kg m/s
	var w := Vector3.ZERO

	func at(x: Vector3) -> Vector3:
		return v + w.cross(x - c)

	func push(x: Vector3, j: Vector3) -> void:
		if im > 0.0:
			v += j * im
			w += ii * (x - c).cross(j)

	func twist(t: Vector3) -> void:
		if im > 0.0:
			w += ii * t


## the answer: how many kg, and who moves along
class Behind:
	var kg := 1.0
	var whole := 1.0 ## the same, if no nail ever gave way
	var n := Vector3.ZERO
	var who: Array[Lump] = []
	var moves := [] ## [v, w] of each for a push of 1 kg m/s

	## A push of j kg m/s against that spot, along n, and everything behind it feels it
	func push(j: float) -> void:
		for i in who.size():
			for b in who[i].all:
				if not b.gone and b.im > 0.0:
					b.v += (moves[i][0] + (moves[i][1] as Vector3).cross(b.p - who[i].c)) * j
					b.w += moves[i][1] * j

	## Something of m kg hits this spot at v m/s. The body that was hit gets its own share at once, so that it is torn at, the rest of
	## the push goes into all of it. force, sec: who strikes goes on pushing so hard, for so long
	func knock(sim, b: S.Body, pt: Vector3, m: float, v: float, force := 0.0, sec := 0.0) -> float:
		if b.im == 0.0:
			return 0.0
		var j := Wi.passes(m, kg, v, force, sec)
		var own := minf(j, Wi.passes(m, 1.0 / S.w_at(b, pt - b.p, n), v, force, sec))
		sim.vpush(b, pt - b.p, n * own)
		push(j - own)
		return j

	## some of the force that is in it is used up: it goes on slower. v: how fast that spot was along n
	func spend(e: float, v: float) -> void:
		push(-whole * (v - sqrt(maxf(0.0, v * v - 2.0 * e / whole))))


# ---------------------------------------------------------------- what hangs together

static func _fits(b: S.Body) -> bool:
	return not b.part and not b.held and b.stick.is_empty()


## every joint by the bodies it holds. Worked out once in every moment in which somebody asks
static func _joints(sim) -> Dictionary:
	var key := Vector2(sim.time, sim.joints.size())
	if sim.heft.get("key") != key:
		var of := {}
		for j in sim.joints:
			if not j.dead and _fits(j.a) and _fits(j.b):
				for b in [j.a, j.b]:
					if of.has(b):
						of[b].append(j)
					else:
						of[b] = [j]
		sim.heft = {key = key, of = of, lumps = {}, holds = {}}
	return sim.heft.of


static func _weigh(l: Lump) -> void:
	var m := 0.0
	for b in l.all:
		if b.im == 0.0:
			l.c = b.p
			l.ii = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
			return
		m += 1.0 / b.im
		l.c += b.p / b.im
	l.c /= m
	l.im = 1.0 / m
	var t := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for b in l.all:
		var q := Basis(b.q)
		var r := b.p - l.c
		var k := 1.0 / b.im
		var d := Basis(q.x / b.ii.x, q.y / b.ii.y, q.z / b.ii.z) * q.transposed()
		for i in 3:
			var e := Vector3.ZERO
			e[i] = r.length_squared()
			t[i] += d[i] + (e - r * r[i]) * k
	l.ii = t.inverse()


## everything that is nailed to this body
static func lump(sim, b: S.Body) -> Lump:
	var of := _joints(sim)
	var l: Lump = sim.heft.lumps.get(b)
	if l:
		return l
	l = Lump.new()
	l.all = [b]
	sim.heft.lumps[b] = l
	var has := {b: true}
	var i := 0
	while i < l.all.size():
		if l.all[i].im > 0.0: # not on through the earth, or all that stands in it would be one
			for j in of.get(l.all[i], []):
				var o: S.Body = j.b if j.a == l.all[i] else j.a
				if j.kind == "nail" or j.kind == "stab":
					if not has.has(o):
						has[o] = true
						l.all.append(o)
						if o.im > 0.0:
							sim.heft.lumps[o] = l
				elif not j.grain >= 0.0:
					l.out.append([j, o])
		i += 1
	_weigh(l)
	return l


# ---------------------------------------------------------------- how it gives way

## Pushes at one spot and lets the axles, hinges and gears pass it on
static func _give(sim, b: S.Body, pt: Vector3, n: Vector3) -> Behind:
	var o := Behind.new()
	o.n = n
	var all: Array[Lump] = [lump(sim, b)]
	var ties := [] ## [joint, lump, lump]
	var i := 0
	while i < all.size():
		for x in all[i].out if all[i].im > 0.0 else []:
			var k := lump(sim, x[1])
			if not all.has(k):
				all.append(k)
			if k == all[i]: # it turns in itself: nothing to solve
				continue
			if not ties.any(func(t): return t[0] == x[0]):
				ties.append([x[0], lump(sim, x[0].a), lump(sim, x[0].b)])
		i += 1
	for l in all:
		l.v = Vector3.ZERO
		l.w = Vector3.ZERO
	all[0].push(pt, n)
	if not ties.is_empty():
		var gears := []
		for m in sim.meshes:
			if m.a.par and m.b.par and not m.a.gone and not m.b.gone:
				var a := lump(sim, m.a)
				var c := lump(sim, m.b)
				if all.has(a) and all.has(c) and a != c:
					gears.append([m, a, lump(sim, m.a.par), c, lump(sim, m.b.par)])
		var last := 0.0
		for r in ROUNDS:
			for t in ties:
				_tie(t[0], t[1], t[2])
			for q in gears:
				_mesh(q[0], q[1], q[2], q[3], q[4])
			var now := all[0].at(pt).dot(n)
			if r > 3 and absf(now - last) < .002 * now:
				break
			last = now
	o.who = all
	for l in all:
		o.moves.append([l.v, l.w])
	var k := all[0].at(pt).dot(n)
	o.kg = minf(STILL, 1.0 / maxf(1e-9, k))
	return o


## what one push at x does to both, as something that can be turned round
static func _soft(a: Lump, b: Lump, x: Vector3) -> Basis:
	var t := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for i in 3:
		var e := Vector3.ZERO
		e[i] = 1.0
		for l in [a, b]:
			if l.im > 0.0:
				var r: Vector3 = x - l.c
				t[i] += e * l.im + (l.ii * r.cross(e)).cross(r)
	return t


static func _tie(j: S.Joint, a: Lump, b: Lump) -> void:
	if a.im + b.im == 0.0:
		return
	if j.kind == "hinge": # it turns about its axle and no other way
		var ax := j.a.q * j.aa
		var w := a.w - b.w
		w -= ax * w.dot(ax)
		if w.length_squared() > 1e-18:
			var n := w.normalized()
			var t := n * (w.length() / maxf(1e-12, n.dot((a.ii * n if a.im > 0.0 else Vector3.ZERO) + (b.ii * n if b.im > 0.0 else Vector3.ZERO))))
			a.twist(-t)
			b.twist(t)
	var x := j.a.to_w(j.la)
	var p := _soft(a, b, x).inverse() * (a.at(x) - b.at(x))
	a.push(x, -p)
	b.push(x, p)


static func _mesh(m: S.Mesh_, a: Lump, pa: Lump, b: Lump, pb: Lump) -> void:
	var x := m.a.q * Vector3.BACK * m.ra
	var y := m.b.q * Vector3.BACK * m.rb * m.s
	var k := 0.0
	for o in [[a, x], [pa, x], [b, y], [pb, y]]:
		if o[0].im > 0.0:
			k += (o[1] as Vector3).dot(o[0].ii * o[1])
	if k <= 0.0:
		return
	var t := -((a.w - pa.w).dot(x) + (b.w - pb.w).dot(y)) / k
	a.twist(x * t)
	pa.twist(-x * t)
	b.twist(y * t)
	pb.twist(-y * t)


# ---------------------------------------------------------------- the rule

## How much weight is behind this spot of a body when it meets something along n. v: how fast they meet, m/s
static func at(sim, b: S.Body, pt: Vector3, n: Vector3, v: float) -> Behind:
	if b.im == 0.0 and b.stick.is_empty():
		var o := Behind.new()
		o.kg = STILL
		o.whole = STILL
		o.n = n
		return o
	if not _fits(b) or not _joints(sim).has(b): # a loose thing
		var o := Behind.new()
		var im: float = S.w_at(b, pt - b.p, n) if b.stick.is_empty() else b.stick.im
		o.kg = minf(STILL, 1.0 / maxf(1e-7, im))
		o.whole = o.kg
		var l := Lump.new()
		l.all = [b]
		l.c = b.p
		o.n = n
		if b.stick.is_empty():
			o.who = [l]
			o.moves = [[n * b.im, b.q * (b.q.inverse() * (pt - b.p).cross(n) * b.ii)]]
		return o
	var o := _give(sim, b, pt, n)
	var most := _own(sim, b, pt, n) + _holds(sim, b) * SEC / maxf(.5, v)
	o.whole = o.kg
	o.kg = minf(o.kg, most)
	return o


## the pieces of one part that bends are one thing
static func _same(a: S.Body, b: S.Body) -> bool:
	return a == b or a.sub and b.sub and is_same(a.pt, b.pt)


static func _mine(sim, b: S.Body) -> Lump:
	var l := Lump.new()
	for o in lump(sim, b).all:
		if _same(o, b):
			l.all.append(o)
	return l


## what the part weighs at that spot by itself
static func _own(sim, b: S.Body, pt: Vector3, n: Vector3) -> float:
	if not b.sub:
		return 1.0 / S.w_at(b, pt - b.p, n)
	var l := _mine(sim, b)
	_weigh(l)
	l.push(pt, n)
	return minf(STILL, 1.0 / maxf(1e-9, l.at(pt).dot(n)))


## how hard everything that holds the part can push it, N
static func _holds(sim, b: S.Body) -> float:
	var f: float = sim.heft.holds.get(b, -1.0)
	if f >= 0.0:
		return f
	f = 0.0
	for o in _mine(sim, b).all:
		for j in _joints(sim).get(o, []):
			if not _same(j.a, j.b):
				f += j.fmax if j.fmax > 0.0 else 1e9
	sim.heft.holds[b] = f
	return f
