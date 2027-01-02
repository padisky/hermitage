extends RefCounted
## What people hold in their hands: weapons and shields as real things with weight, speed and spin.
## The pose says where the hand wants them. The arm pushes them there, as hard as it can and no harder.
## Whatever they touch on the way stops them, turns them or is hurt by them, and how badly depends on their true speed.

const Ma := preload("res://scripts/machine.gd")
const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")

const HAND := 1.6 ## kg of hand and forearm that move along with what you hold
const THICK := .022 ## half a blade and half a shield
## An arm puts more into a blow than the loose weight of the weapon. Measured on a clean blow, so that it does what the table in rules.gd says
const DRIVE := {fist = .62, knife = .36, sword = .85, axe = 2.05, mace = .9, hammer = .9, crowbar = .8, spear = .3, stick = .8, torch = .9}
const THRUST := .5 ## a thrust with a sword


class Tool:
	var who = null
	var shield := false
	var k := ""
	var p := Vector3.ZERO ## the balance point
	var q := Quaternion.IDENTITY
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var m := 2.0
	var i := .2
	var com := .3 ## from the hand to the balance point
	var length := .9 ## from the hand to the tip
	var ry := .3 ## a shield: half its height and half its width
	var rz := .3
	var force := 500.0
	var torque := 60.0
	var brace := 1.0 ## how firmly it is held: loose at rest, with the whole body behind it in a guard
	var side := 1
	var want := Transform3D.IDENTITY ## where the pose wants it, measured at the hand
	var from_p := Vector3.ZERO
	var from_q := Quaternion.IDENTITY
	var to_p := Vector3.ZERO
	var to_q := Quaternion.IDENTITY
	var vt := Vector3.ZERO
	var wt := Vector3.ZERO
	var live := false
	var az := .4 ## how far round the body the hand is
	var c0 := Transform3D.IDENTITY ## the breast before and after this moment
	var c1 := Transform3D.IDENTITY
	var pin := {} ## stuck in somebody: part, l
	var seen := {} ## on which side of the others it is
	var rang := {} ## when it last struck something, so that one blow sounds once
	var fast := 0.0
	var heavy := false ## the arm or the club of a troll: it has to carry the weight as well, and the weight drags at it

	func hand() -> Vector3:
		return p - q * Vector3(com, 0, 0)

	func tip() -> Vector3:
		return p + q * Vector3(length - com, 0, 0)

	func grip() -> Transform3D:
		return Transform3D(Basis(q), hand())

	## how fast this spot of it moves
	func at(x: Vector3) -> Vector3:
		return v + w.cross(x - p)

	## how easily it gives way when it is pushed there
	func give(x: Vector3, n: Vector3) -> float:
		return (1.0 / m + (x - p).cross(n).length_squared() / i) / brace

	func push(x: Vector3, j: Vector3) -> void:
		v += j / (m * brace)
		w = (w + (x - p).cross(j) / (i * brace)).limit_length(45.0)

	func rest_on(t: Transform3D) -> void:
		q = t.basis.get_rotation_quaternion()
		p = t.origin + q * Vector3(com, 0, 0)
		v = Vector3.ZERO
		w = Vector3.ZERO
		from_p = p
		from_q = q
		seen.clear()
		live = true


## a weapon in this hand. gr: from the hand to its middle
static func weapon(f, gr: float) -> Tool:
	var t := Tool.new()
	t.who = f
	var g: Dictionary = f.gun()
	t.k = f.arm if f.arm != "" else "fist"
	if t.k == "fist":
		t.m = 3.2
		t.i = .06
		t.com = 0.0
		t.length = .07
		return t
	weigh(t, g, gr)
	return t


static func weigh(t: Tool, g: Dictionary, gr: float) -> void:
	var kg: float = g.kg
	var L: float = g.len
	t.length = gr + L * .5
	# a sword is balanced near the hand, an axe near its head
	var c: float = {sword = .3, knife = .35, axe = .62, mace = .66, hammer = .72}.get(t.k, .5) * L - (L * .5 - gr)
	t.m = kg + HAND
	t.com = kg * c / t.m
	t.i = maxf(.02, kg * L * L * (.05 if t.k in ["axe", "mace", "hammer"] else .08) + kg * HAND / t.m * c * c)


static func shield(f) -> Tool:
	var t := Tool.new()
	t.who = f
	t.shield = true
	t.k = "shield"
	var d: Dictionary = R.SHIELD[f.shd.kind]
	t.ry = .39 if f.shd.kind == "heater" else d.R
	t.rz = .265 if f.shd.kind == "heater" else d.R
	t.m = d.kg + 2.6
	t.i = t.m * d.R * d.R * .3 + .06
	t.com = .07
	t.length = .07
	return t


static func _turn(a: Quaternion) -> Vector3:
	if a.w < 0.0:
		a = -a
	var v := Vector3(a.x, a.y, a.z)
	var l := v.length()
	return v * (2.0 * atan2(l, a.w) / l) if l > 1e-6 else Vector3.ZERO


static func _rot(v: Vector3) -> Quaternion:
	var l := v.length()
	return Quaternion(v / l, l) if l > 1e-6 else Quaternion.IDENTITY


# ---------------------------------------------------------------- one moment

static func step(g, dt: float) -> void:
	var all: Array = (g.foes + [g.me]).filter(func(f): return f.on)
	var tools: Array[Tool] = []
	var most := 0.0
	for f in all:
		for t: Tool in f.tools():
			var to: Transform3D = t.want
			t.to_q = to.basis.get_rotation_quaternion()
			t.to_p = to.origin + t.to_q * Vector3(t.com, 0, 0)
			t.c0 = t.c1
			t.c1 = f.P.chest.tf
			if not t.live or f.blend > 0.0 or t.p.distance_squared_to(t.to_p) > (16.0 if t.heavy else 2.2):
				t.rest_on(to)
				t.c0 = t.c1
				t.az = f.arm_az.get(t.side, .4)
			t.vt = (t.to_p - t.from_p) / dt
			t.wt = _turn(t.to_q * t.from_q.inverse()) / dt
			if t.heavy:
				most = maxf(most, t.v.length() + t.w.length() * maxf(.3, t.length - t.com))
				t.fast = most
				tools.append(t)
				continue
			# strength moves the weapon, wounds and tiredness slow it down
			var s: float = pow(f.str, .8) * f.weak * (.45 if f.stun > 0.0 else 1.0)
			var sd: String = "R" if t.side > 0 else "L"
			if f.P["upperarm_" + sd].splint or f.P["forearm_" + sd].splint:
				s *= .55
			t.force = (430.0 if t.shield else 900.0 if t.k in ["fist", "knife"] and f.striking() else 560.0) * s
			t.torque = (48.0 if t.shield else 72.0) * s
			var up: bool = not f.guard.is_empty()
			t.brace = (1.7 if up else .75) if t.shield else 1.0 if f.striking() else (2.0 if f.shd.is_empty() else 1.3) if up else .35
			t.fast = t.v.length() + t.w.length() * maxf(t.length - t.com, t.ry if t.shield else 0.0)
			most = maxf(most, maxf(t.fast, t.vt.length() + t.wt.length() * (t.length - t.com)))
			tools.append(t)
	var near := []
	for a in tools:
		if a.shield or a.who.rag:
			continue
		var l := []
		var o := []
		if a.heavy:
			near.append([a, g.Troll.reach_of(g, a), o, []])
			continue
		for f in all:
			if f != a.who and f.root.p.distance_to(a.who.root.p) < a.length + 1.9 * f.C.size + .6:
				l.append(f)
				for b in tools:
					if b.who == f and b.k != "fist" and not b.heavy:
						o.append(b)
		# only you chop at what lies about, the others are busy with the living
		near.append([a, l, o, g.Scraps.near(g, a.who.root.p, a.length + 2.0) if a.who == g.me and a.who.striking() else []])
	var n := clampi(ceili(most * dt / .045), 2, 14)
	var h := dt / n
	for s in n:
		for t in tools:
			_drive(t, (s + 1) / float(n), h)
		for x in near:
			if x[0].heavy:
				g.Troll.touch(g, x[0], x[1])
			else:
				_touch(g, x[0], x[1], x[2], x[3])
	for t in tools:
		t.from_p = t.to_p
		t.from_q = t.to_q
	for f in all:
		f.follow()


## the arm pushes it to where the pose wants it
static func _drive(t: Tool, u: float, h: float) -> void:
	if not t.pin.is_empty():
		var x: Transform3D = t.pin.part.tf * t.pin.l
		if t.pin.part.gone or x.origin.distance_to(t.who.shoulder(t.side)) > t.who.C.arm + t.who.C.fore + t.com + .2:
			t.pin = {}
			if t.who.act.has("frz"):
				t.who.act.frz = minf(t.who.act.frz, .01)
			return
		t.q = x.basis.get_rotation_quaternion()
		t.p = x.origin
		t.v = Vector3.ZERO
		t.w = Vector3.ZERO
		return
	var hard := 1.0 - exp(-h * 160.0)
	var k := minf(38.0, .8 / h)
	var goal := t.from_p.lerp(t.to_p, u)
	if t.heavy: # the muscles hold up the weight first, what is left moves it
		var g := Vector3(0, -R.GRAV * h, 0)
		t.v += ((t.vt + (goal - t.p) * minf(k, 14.0) - t.v) * hard - g).limit_length(t.force / t.m * h) + g
	else:
		t.v += ((t.vt + (goal - t.p) * k - t.v) * hard).limit_length(t.force / t.m * h)
	var e := _turn(t.from_q.slerp(t.to_q, u) * t.q.inverse())
	if t.heavy: # only where it points matters, not how it is rolled
		e = _turn(Quaternion(t.q * Vector3.RIGHT, (t.from_q.slerp(t.to_q, u) * Vector3.RIGHT).normalized()))
		t.w -= (t.q * Vector3.RIGHT) * t.w.dot(t.q * Vector3.RIGHT)
	t.w += ((t.wt + e * (minf(k, 14.0) if t.heavy else k) - t.w) * hard).limit_length(t.torque / t.i * h)
	t.p += t.v * h
	t.q = (_rot(t.w * h) * t.q).normalized()
	# no arm is longer than it is
	var sh: Vector3 = t.who.shoulder(t.side)
	var d := t.hand() - sh
	var most: float = t.who.C.arm + t.who.C.fore + .03
	if d.length() > most:
		var o := d.normalized()
		t.p -= o * (d.length() - most)
		var pull := maxf(0.0, (t.v - t.who.root.v).dot(o))
		t.v -= o * pull
		if t.heavy: # what he cannot stop drags him along
			t.who.root.v += o * Vector3(1, 0, 1) * pull * t.m / t.who.C.M
	if t.heavy:
		return t.who.Troll.bounds(t, t.c0.interpolate_with(t.c1, u))
	# and none goes through its own body or round behind it: the body takes it along when it turns
	var c := t.c0.interpolate_with(t.c1, u)
	var was := t.hand()
	var r: Array = t.who.arm_room(t.who.mirror(c.affine_inverse() * was, t.side), t.az)
	t.az = r[1]
	var off: Vector3 = c * (t.who.mirror(r[0], t.side) as Vector3) - was
	if off.length_squared() > 1e-8:
		t.p += off
		var n := off.normalized()
		t.v -= n * minf(0.0, (t.v - t.who.root.v).dot(n))


static func _touch(g, a: Tool, people: Array, others: Array, scraps: Array) -> void:
	if not a.pin.is_empty() or a.who.rag:
		return
	for b: Tool in others:
		if not b.pin.is_empty() or b.who.rag:
			continue
		var c := _on_shield(a, b) if b.shield else _on_weapon(a, b)
		if not c.is_empty():
			_meet(g, a, b, c)
	var f = a.who
	var o := a.hand()
	var u := a.tip() - o
	var blow: bool = f.striking()
	var fist := a.k == "fist"
	if fist:
		o -= u.normalized() * .25
		u = a.tip() - o
	var l := u.length()
	u /= l
	if blow or a.fast > 3.0:
		var pad := .05 if fist else .01
		var best := {}
		# a corpse has no height to speak of: on its way down the blade would always catch on what lies behind the spot
		# you aim at. So of the dead you hit the part you look at, as long as it is within reach
		var mark = null
		if blow and f == g.me:
			if not f.act.has("mark"):
				var p = g.aimed
				f.act.mark = p if p and p.b and (p.loose or p.who.dead) and p.b.p.distance_to(f.P.chest.tf.origin) < a.length + 1.0 else null
			mark = f.act.mark
			if mark and (not mark.b or f.act.done.has(mark.who) or f.act.done.has(mark)):
				mark = null
		for t in people:
			if blow and f.act.done.has(t) or not blow and a.rang.get(t, -9.0) > g.sim.time - .6:
				continue
			if mark and t.dead and mark.who != t:
				continue
			for n in t.P:
				var p = t.P[n]
				if not p.b or p.loose or mark and t.dead and p != mark:
					continue
				var s := S.ray(p.b, o, u, l, pad + (.03 if t.dead and blow else 0.0))
				if s >= 0.0 and (best.is_empty() or s < best.s):
					best = {s = s, t = t, p = p}
		for p in scraps:
			if not blow or not p.b or f.act.done.has(p) or mark and p != mark:
				continue
			var s := S.ray(p.b, o, u, l, pad + .04)
			if s >= 0.0 and (best.is_empty() or s < best.s):
				best = {s = s, t = p.who, p = p}
		if blow:
			if f == g.me and g._hit_lines(f, a, o, o + u * l):
				return
			for m in g.mach.live.values():
				var b: S.Body = m.body
				if not b or b.held or f.act.done.has(m) or not b.stick.is_empty() or (b.im > 0.0 and b.m < 2.5 and not b.sub and m.p.get("what", "") != "half"):
					continue
				var s: float = S.ray(m.frame, o, u, l, pad) if m.frame else Ma.hit(m, o, u, l, pad)[0]
				if s >= 0.0 and (best.is_empty() or s < best.s):
					best = {s = s, l = m}
		if best.is_empty():
			if not blow:
				_lean(a, people, o, u, l)
			return
		var pt: Vector3 = o + u * best.s
		if best.has("l"):
			g._hit_thing(f, a, best.l, pt, u)
		else:
			g._hit_body(f, a, best.t, best.p, pt, u, best.s / l)
	else:
		_lean(a, people, o, u, l)


## a weapon that is only held does not hang inside people: it slides off them
static func _lean(a: Tool, people: Array, o: Vector3, u: Vector3, l: float) -> void:
	if a.k == "fist" or a.who.act.has("W"):
		return
	for t in people:
		for n in ["chest", "belly", "head"]:
			var p = t.P[n]
			if not p.b or p.loose:
				continue
			var s := S.ray(p.b, o, u, l)
			if s < 0.0:
				continue
			var off: Vector3 = o + u * clampf((p.b.p - o).dot(u), 0.0, l) - p.b.p
			off -= u * off.dot(u)
			var way := off.normalized() if off.length() > .01 else Vector3.UP
			var pt := o + u * minf(l, s + .1)
			var v := a.at(pt).dot(way)
			if v < 1.2:
				a.push(pt, way * (1.2 - v) / a.give(pt, way))
			return


## what a spot of the weapon carries when it lands: its real speed, and all the weight behind that spot
static func joules(a: Tool, pt: Vector3, v: Vector3) -> float:
	var l := v.length()
	if l < .01:
		return 0.0
	var f = a.who
	var e: float = .5 * l * l / (a.give(pt, v / l) * a.brace)
	if not f.striking(): # nobody stands behind it
		return e * .2
	e *= (THRUST if a.k == "sword" and f.act.has("W") and f.act.dir.z > 0.0 else DRIVE.get(a.k, 1.4)) * pow(f.str, 1.25) * f.weak * (1.0 + .06 * clampf(f.root.v.dot(f.fwd()), 0.0, 4.0))
	return e * (f.act.left if f.act.has("left") else 1.0)


## how many kg of it arrive at this spot
static func weight(a: Tool, pt: Vector3, n: Vector3) -> float:
	return 1.0 / (a.give(pt, n) * a.brace)


## two weights meet at this speed. What the struck one carries away, in kg m/s: nothing of it is lost.
## push: how hard the arm goes on pushing, for so long. A light thing is gone before that
static func passes(m: float, other: float, v: float, push := 0.0, sec := 0.0) -> float:
	return minf(m * other / (m + other) * v * 1.15 + push * sec, other * v * 1.3)


# ---------------------------------------------------------------- blade on shield, blade on blade

## where the blade lies on the shield. A blade that came round behind it is past it
static func _on_shield(a: Tool, b: Tool) -> Dictionary:
	var o := a.hand()
	var u := a.tip() - o
	if o.distance_squared_to(b.p) > 6.0:
		return {}
	var i := b.q.inverse()
	var x := i * (o - b.p)
	var d := i * u
	var ry := b.ry + .01
	var rz := b.rz + .01
	var A := d.y * d.y / (ry * ry) + d.z * d.z / (rz * rz)
	var B := 2.0 * (x.y * d.y / (ry * ry) + x.z * d.z / (rz * rz))
	var C := x.y * x.y / (ry * ry) + x.z * x.z / (rz * rz) - 1.0
	var t0 := 0.0
	var t1 := 1.0
	if A > 1e-6:
		var D := B * B - 4.0 * A * C
		if D <= 0.0:
			a.seen.erase(b)
			return {}
		D = sqrt(D)
		t0 = maxf(0.0, (-B - D) / (2.0 * A))
		t1 = minf(1.0, (-B + D) / (2.0 * A))
	elif C > 0.0:
		t1 = -1.0
	if t0 >= t1:
		a.seen.erase(b)
		return {}
	var h0 := x.x + d.x * t0
	var h1 := x.x + d.x * t1
	var low := minf(h0, h1)
	var through := low < -THICK and maxf(h0, h1) > 0.0
	if not a.seen.has(b):
		a.seen[b] = Vector3.RIGHT if low > -.05 else Vector3.ZERO
	elif a.seen[b] != Vector3.RIGHT and low >= -THICK: # it came round to the front again
		a.seen[b] = Vector3.RIGHT
	if a.seen[b] == Vector3.ZERO and through:
		# it comes in from the side with its point already past the shield: the rim stops it
		var r := Vector3(0, -d.z, d.y).normalized()
		a.seen[b] = r if r.dot(x) > 0.0 else -r
	var way: Vector3 = a.seen[b]
	if way == Vector3.ZERO:
		return {}
	if way == Vector3.RIGHT:
		if low > THICK:
			return {}
		return {pt = o + u * (t0 if h0 < h1 else t1), n = b.q * way, deep = THICK - low, rub = .3}
	if not through:
		return {}
	var deep := Vector2(way.y * ry, way.z * rz).length() - way.dot(x)
	return {pt = o + u * (h0 / (h0 - h1) * (t1 - t0) + t0), n = b.q * way, deep = minf(deep, .05), rub = .3}


static func _on_weapon(a: Tool, b: Tool) -> Dictionary:
	var o := a.hand()
	var u := a.tip() - o
	var x := b.hand()
	var y := b.tip() - x
	if o.distance_to(x) > a.length + b.length:
		return {}
	var c := u.cross(y)
	var cl := c.length()
	if cl < .05 * u.length() * y.length():
		a.seen.erase(b)
		return {}
	c /= cl
	# where the two lines cross when you look along the shortest way between them
	var r := x - o
	var s := r.cross(y).dot(c) / cl
	var t := r.cross(u).dot(c) / cl
	if s < .0 or s > 1.0 or t < .0 or t > 1.0:
		a.seen.erase(b)
		return {}
	var gap := -r.dot(c)
	if not a.seen.has(b):
		a.seen[b] = c * (1.0 if gap >= 0.0 else -1.0)
		if absf(gap) > .02:
			return {}
	var n := c if c.dot(a.seen[b]) > 0.0 else -c
	a.seen[b] = n
	gap = -r.dot(n)
	if gap > .025:
		return {}
	return {pt = o + u * s, n = n, deep = .025 - gap, rub = .15}


## two things in two hands meet: both feel it
static func _meet(g, a: Tool, b: Tool, c: Dictionary) -> void:
	var n: Vector3 = c.n
	var pt: Vector3 = c.pt
	var vr := a.at(pt) - b.at(pt)
	var vn := vr.dot(n)
	var ga := a.give(pt, n)
	var gb := b.give(pt, n)
	var part := ga / (ga + gb)
	a.p += n * c.deep * maxf(part, .5)
	b.p -= n * minf(.03, c.deep * (1.0 - part))
	if vn >= 0.0:
		return
	var own := joules(a, pt, n * vn)
	var met := b.at(pt).dot(n)
	var theirs := 0.0 if b.shield else joules(b, pt, n * vn)
	var j := -vn * (1.22 if vn < -2.0 else 1.0) / (ga + gb)
	var t := vr - n * vn
	var push := n * j - t.normalized() * minf(c.rub * j, t.length() / (ga + gb))
	a.push(pt, push)
	b.push(pt, -push)
	if vn < -2.2 and a.rang.get(b, -9.0) < g.sim.time - .16:
		a.rang[b] = g.sim.time
		b.rang[a] = g.sim.time
		g._blocked(a, b, pt, n, own, theirs, part, met)
