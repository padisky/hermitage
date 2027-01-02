extends RefCounted
## Blades you build: long ones and axe heads (beams with `blade`), and saws (gears with `saw`). They cut when the machine moves
## them: an edge that meets somebody is a sword cut or an axe blow with the speed and weight the machine gives it, the flat of a
## blade only bruises. A saw eats its way into flesh, wood and ropes, the deeper the faster its rim goes.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Mo := preload("res://scripts/models.gd")
const Scraps := preload("res://scripts/scraps.gd")
const Mind := preload("res://scripts/mind.gd")
const Wi := preload("res://scripts/wield.gd")

const RIM := 2.0 ## m/s: a saw slower than this does not cut
const FEED := .016 ## so many m it gets into oak for every m its rim goes
const TOUGH := {Pine = .7, Oak = 1.0, Ironwood = 1.9}
const PLATE := .008 ## m: how thick a saw is


static func is_(p: Dictionary) -> bool:
	return p.has("blade") or p.get("saw", false)


## how fast the rim of this saw goes, with its sign
static func rim(b: S.Body) -> float:
	return b.w.dot(b.q * Vector3.BACK) * M.gear_r(b.pt)


## What a blade is at the spot where it meets something: a sword, an axe or a point. v: how this spot moves against the other.
## Empty when only its flat or its back hits
static func tool(b: S.Body, pt: Vector3, v: Vector3) -> Dictionary:
	var kind: String = b.pt.get("blade", "")
	if kind == "" or v.length() < .8:
		return {}
	var u := b.q.inverse() * v.normalized()
	var x := b.to_l(pt) + b.off
	var half := M.Flex.length_of(b.pt) * .5
	var o := {mat = "Iron", name = M.name_of(b.pt), axis = b.q * Vector3.BACK}
	if kind == "axe":
		if u.x < .5 or x.x < 0.0:
			return {}
		o.k = "axe"
	elif u.x > .75 and x.x > half - .12:
		o.k = "spear"
		o.axis = v.normalized()
	elif absf(u.z) > .4:
		o.k = "sword"
		o.axis = b.q * Vector3.RIGHT
	else:
		return {}
	return o


## How a tool cuts flesh. deep: no deeper than this
static func _edge(by: Dictionary, f, deep: float) -> Dictionary:
	var w: Dictionary = (R.STAB if by.k == "spear" else R.WEAPONS[by.k]).w.duplicate()
	w.M = f.C.M
	w.tough = f.tough
	w.max = deep
	return w


## everything that is nailed to this part and moves along with it: the log behind the blade, the axle, the other arms
static func _ram(g, l: M.Live) -> Array:
	var all: Array = M.solids(l).duplicate()
	var i := 0
	while i < all.size():
		for j in g.sim.joints:
			if j.kind == "nail" and not j.dead and (j.a == all[i] or j.b == all[i]):
				var o: S.Body = j.b if j.a == all[i] else j.a
				if o.im > 0.0 and not o.part and not all.has(o):
					all.append(o)
		i += 1
	return all


## twice the force that is in all this, J
static func _swing(all: Array) -> float:
	var e := 0.0
	for b: S.Body in all:
		if b.im > 0.0:
			e += b.v.length_squared() / b.im
			var w := b.q.inverse() * b.w
			for i in 3:
				if b.ii[i] > 0.0:
					e += w[i] * w[i] / b.ii[i]
	return e


## what went into him is gone from everything that hangs on the blade. In the middle of a step the solver would not listen
static func _brake(f, all: Array, e: float) -> void:
	var k := sqrt(maxf(0.0, 1.0 - 2.0 * e / maxf(1.0, _swing(all))))
	f.soon.append({t = 0.0, f = func():
		for b in all:
			if not b.gone:
				b.v *= k
				b.w *= k})


## Looks one step ahead where an edge or a point will be. Once a thin blade touches somebody it is too late: the solver pushes
## it out sideways, where it is thinnest, and it slides off him instead of going in
static func ahead(g, all: Array, dt: float) -> void:
	for l: M.Live in g.mach.live.values():
		if not l.p.has("blade") or not l.body or l.body.im == 0.0:
			continue
		var half := M.Flex.length_of(l.p) * .5
		for f in all:
			if not f.on or f.blend > 0.0 or l.body.p.distance_to(f.pos() + Vector3(0, f.C.hip, 0)) > half + f.C.size * 2.2:
				continue
			if not _point(g, f, l, half, dt):
				_edges(g, f, l, dt)


static func _past(f, p, s: S.Body, at: Vector3) -> Vector3:
	return s.vel_at(at - s.p) - (p.b.v if f.rag or not p.b.root else f.root.v)


static func _open(f, p, s: S.Body) -> bool:
	return p.b and not p.gone and not p.loose and p.cool <= f.sim.time and f.been.get(s, 0.0) <= f.sim.time


## the point of a long blade goes in like a spear
static func _point(g, f, l: M.Live, half: float, dt: float) -> bool:
	if l.p.blade != "long":
		return false
	var s: S.Body = M.solids(l)[-1]
	var tip := s.to_w(Vector3(half, 0, 0) - s.off)
	var best := {}
	for p in f.P.values():
		if not _open(f, p, s):
			continue
		var v := _past(f, p, s, tip)
		if v.length() < 1.5 or (s.q.inverse() * v.normalized()).x < .75:
			continue
		for i in p.b.ca.size():
			var a: Vector3 = p.b.to_w(p.b.ca[i])
			var b: Vector3 = p.b.to_w(p.b.cb[i])
			var to := tip + v * dt * 1.25
			var st := S.seg_seg(tip, to, a, b)
			var q := tip + (to - tip) * st.x
			var off := q.distance_to(a + (b - a) * st.y)
			if off < p.b.cr[i] and (best.is_empty() or off < best.off):
				best = {off = off, p = p, v = v, pt = q}
	if best.is_empty() or f._shield_stops(s, best.pt):
		return false
	return stab(g, f, l, s, best.p, best.pt, best.v)


static func stab(g, f, l: M.Live, s: S.Body, p, pt: Vector3, rel: Vector3) -> bool:
	var v := rel.length()
	var way := rel / v
	var ram := _ram(g, l)
	var m := maxf(minf(M.weight(l), 25.0), _swing(ram) / (v * v))
	if .5 * m * v * v < f.C.min * .4:
		return false
	var w: Dictionary = R.STAB.w.duplicate()
	w.M = f.C.M
	w.tough = f.tough
	w.max = M.Flex.length_of(l.p) * .9
	w.R = sqrt(l.p.t * l.p.t2 * .55 / PI) / 100.0
	Mind.hit_by(f, s, g)
	var h: Dictionary = f.strike_at(p, pt, w, m, v, p.b.to_l(pt).z, (p.b.q * Vector3.RIGHT).dot(way) > .2)
	h.edged = false
	h.stuck = h.pierced and h.depth > .1
	f.land(p, s, l.p, pt, way, m, v, h, {full = false, sharp = true, by_hand = false, way = way, r = w.R})
	for b in M.solids(l):
		f.been[b] = g.sim.time + .4
		f._ignore_all(b)
	f.soon.append({t = g.sim.time + .5, f = func(): M.Blades.part_ways(g, f, l)})
	if not h.stuck:
		_brake(f, ram, h.E0 - h.left)
	return true


## as long as it sticks in him it does not push him away, and afterwards only once it is out of him
static func part_ways(g, f, l: M.Live) -> void:
	var all: Array = M.solids(l)
	if g.sim.joints.any(func(j): return j.kind == "stab" and not j.dead and j.a in all and j.b.part and j.b.part.who == f):
		f.soon.append({t = g.sim.time + .5, f = func(): M.Blades.part_ways(g, f, l)})
		return
	for b in all:
		for q in f.P.values():
			if q.b and not b.gone:
				g.sim.meet_again(b, q.b)


## the edges of a long blade, or the one of an axe, that come at him sideways
static func _edges(g, f, l: M.Live, dt: float) -> void:
	for s: S.Body in M.solids(l):
		if s.bo.is_empty() and s.ca.is_empty():
			continue
		var h: Vector3 = s.bh[0] if s.bo.size() > 0 else Vector3(.1, .02, .05)
		var long: bool = l.p.blade == "long"
		var a := s.to_w(Vector3(-h.x, 0, 0) if long else Vector3(h.x, 0, -h.z))
		var b := s.to_w(Vector3(h.x, 0, 0) if long else Vector3(h.x, 0, h.z))
		for p in f.P.values():
			if not _open(f, p, s):
				continue
			for i in p.b.ca.size():
				var c: Vector3 = p.b.to_w(p.b.ca[i])
				var st := S.seg_seg(a, b, c, p.b.to_w(p.b.cb[i]))
				var x := a + (b - a) * st.x
				var to: Vector3 = c + (p.b.to_w(p.b.cb[i]) - c) * st.y - x
				var gap: float = to.length() - p.b.cr[i] - (h.z if long else .01)
				var v := _past(f, p, s, x)
				if gap > v.length() * dt * 1.25 or v.dot(to.normalized()) < maxf(1.0, gap / dt * .8):
					continue
				var pt: Vector3 = x + to.normalized() * maxf(0.0, to.length() - p.b.cr[i])
				var by := tool(s, pt, v)
				if by and by.k != "spear" and not f._shield_stops(s, pt) and cut(f, s, p, pt, by, v):
					return


## A blade of a machine meets this part of somebody. Returns true: it goes on through, it does not push him like a beam
static func cut(f, a: S.Body, p, pt: Vector3, by: Dictionary, rel: Vector3) -> bool:
	var d := rel.normalized()
	var l: M.Live = f.g.mach.live.get(int(a.pt.get("id", -1)))
	if by.k == "spear" and l and l.p.blade == "long":
		return stab(f.g, f, l, M.solids(l)[-1], p, pt, rel)
	var m := minf(M.weight(l) * .8 if l and a.sub else 1.0 / S.w_at(a, pt - a.p, d), 25.0) if a.im > 0.0 else 25.0
	var v := rel.length()
	var ram := _ram(f.g, l) if l and a.im > 0.0 else []
	m = maxf(m, _swing(ram) / (v * v))
	var e := .5 * m * v * v
	if e < 14.0:
		return false
	Mind.hit_by(f, a, f.g)
	var h: Dictionary = strike(f, p, pt, by, d, m, v, .1 + M.part_r(a.pt) * 2.0, d * Wi.passes(m, f.C.M, v) * (.5 if p.limb else 1.0))
	# the whole blade is through now, not only this piece of it. A strong one goes on, a weak one is stopped
	var all: Array = M.solids(l) if l else [a]
	for s in all:
		f.been[s] = f.sim.time + .3
	if h.E0 > 90.0:
		var each := func(how: Callable):
			for s in all:
				for q in f.P.values():
					if q.b and not s.gone:
						how.call(s, q.b)
		f.soon.append({t = 0.0, f = func(): each.call(f.sim.pass_through)})
		f.soon.append({t = f.sim.time + .35, f = func(): each.call(f.sim.meet_again)})
	_brake(f, ram, h.E0 - h.left)
	return true


static func strike(f, p, pt: Vector3, by: Dictionary, d: Vector3, m: float, v: float, deep: float, j: Vector3) -> Dictionary:
	var w := _edge(by, f, deep)
	var edged: bool = by.k != "spear"
	if p.loose:
		w.M = 1e7
		return Scraps.hit(p, by, pt, d, m, v, w, edged, by.axis)
	var h: Dictionary = f.strike_at(p, pt, w, m, v, p.b.to_l(pt).z, (p.b.q * Vector3.RIGHT).dot(d) > .2)
	h.edged = edged
	var was: bool = f.rag
	f.land(p, null, by, pt, d, m, v, h, {sharp = true, by_hand = false, melee = true, j = j, cut = by.axis})
	f.carry(j, pt, was)
	return h


# ---------------------------------------------------------------- once every tick

static func step(g, dt: float) -> void:
	for l in g.mach.live.values():
		if not l.body or not is_(l.p):
			continue
		if l.p.has("blade"):
			if not g.sim.ropes.is_empty():
				for s in M.solids(l):
					_ropes(g, l, s)
		elif g.mach.live.has(int(l.p.id)):
			_saw(g, l, dt)


static func _ready(l: M.Live, k, t: float, wait: float) -> bool:
	if l.felt_by.get(k, 0.0) > t:
		return false
	if l.felt_by.size() > 60:
		l.felt_by.clear()
	l.felt_by[k] = t + wait
	return true


## the edges of a long blade or an axe against every rope
static func _ropes(g, l: M.Live, b: S.Body) -> void:
	if b.v.length_squared() + b.w.length_squared() < .5:
		return
	var h := b.bh[0] if b.bo.size() > 0 else Vector3(.1, .02, .05)
	var long: bool = l.p.blade == "long"
	var a := b.to_w(Vector3(-h.x, 0, 0) if long else Vector3(h.x, 0, -h.z))
	var e := b.to_w(Vector3(h.x, 0, 0) if long else Vector3(h.x, 0, h.z))
	for r in g.sim.ropes:
		if r.dead or r.open or r.bodies.any(func(x): return x.pt.get("id", -1) == l.p.id):
			continue
		for i in r.bodies.size() - 1:
			var x: Vector3 = r.bodies[i].to_w(r.locals[i])
			var y: Vector3 = r.bodies[i + 1].to_w(r.locals[i + 1])
			var st := S.seg_seg(a, e, x, y)
			var at := x + (y - x) * st.y
			if (a + (e - a) * st.x).distance_to(at) > (h.z if long else .03) + .05:
				continue
			var with: Vector3 = r.bodies[i].vel_at(x - r.bodies[i].p).lerp(r.bodies[i + 1].vel_at(y - r.bodies[i + 1].p), st.y)
			var v := b.vel_at(at - b.p) - with
			var by := tool(b, at, v)
			if by and v.length() > 1.5 and _ready(l, r, g.sim.time, .2):
				g.cut_line(r, .5 * minf(M.weight(l), 12.0) * v.length_squared(), by, at)
			break


# ---------------------------------------------------------------- the saw

static func _saw(g, l: M.Live, dt: float) -> void:
	var b := l.body
	var v := rim(b)
	var fast := absf(v)
	var r := M.gear_r(l.p)
	var k := b.q * Vector3.BACK
	var t: float = g.sim.time
	if fast > RIM:
		for o: S.Body in g.sim.bodies.duplicate():
			if o.part and not o.gone and o.p.distance_to(b.p) < r + o.br:
				_flesh(g, l, o, k, r, v)
		for q in g.sim.ropes:
			if q.dead or q.open or q.bodies.has(b):
				continue
			for i in q.bodies.size() - 1:
				var near := _near(b.p, k, r, q.bodies[i].to_w(q.locals[i]), q.bodies[i + 1].to_w(q.locals[i + 1]))
				if near[0].distance_to(near[1]) < .05 and _ready(l, q, t, .1):
					g.cut_line(q, 2.0 * fast * fast, {k = "axe", name = "saw blade", mat = "Iron"}, near[0])
					break
	for x in g.mach.live.values():
		if x == l or not M.solid(x.p) and x.p.k != "shard" or not x.body:
			continue
		if x.p.get("what", "") == "half":
			continue
		var best := {}
		for s: S.Body in M.solids(x):
			if s.gone or s == b or (s.im == 0.0 and b.im == 0.0) or (b.grp >= 0 and b.grp == s.grp) or s.p.distance_to(b.p) > s.br + r:
				continue
			if x.kerfs.is_empty() and g.sim.ignore.has(S.key(b, s)) or S.closest(s, b.p).d > r:
				continue
			var iq := s.q.inverse()
			var hit := _reach(s, iq * (b.p - s.p), iq * k, r)
			if hit.u != Vector3.ZERO and (best.is_empty() or hit.deep > best.deep):
				best = hit
				best.s = s
		if best and _wood(g, l, x, best.s, best, k, r, v, dt):
			return # something was cut through: who is who changes


## where a line from x to y comes closest to the disc: [on the line, on the disc]
static func _near(c: Vector3, k: Vector3, r: float, x: Vector3, y: Vector3) -> Array:
	var p := x + (y - x) * S.seg_seg(c, c, x, y).y
	var d := c
	for i in 6:
		d = S.on_disc(c, k, r, p)
		p = x + (y - x) * S.seg_seg(d, d, x, y).y
	return [p, d]


static func _flesh(g, l: M.Live, o: S.Body, k: Vector3, r: float, v: float) -> void:
	var p = o.part
	if p.gone or o.held:
		return
	var b := l.body
	var c: Vector3
	var d: Vector3
	var rad := .08
	if o.ca.size() > 0:
		rad = o.cr[0]
		var q := _near(b.p, k, r, o.to_w(o.ca[0]), o.to_w(o.cb[0]))
		c = q[0]
		d = q[1]
	else:
		if o.bh.size() > 0:
			rad = minf(o.bh[0].x, minf(o.bh[0].y, o.bh[0].z))
		c = S.closest(o, b.p).at
		d = S.on_disc(b.p, k, r, c)
	if c.distance_to(d) > rad + .03:
		return
	g.sim.let_part(b, o) # he is not pushed off, it goes into him
	if p.cool > g.sim.time or c.distance_to(d) > rad + .005:
		return
	var u := c - b.p
	u -= k * u.dot(k)
	var far := u.length()
	u = u / far if far > .01 else Vector3.UP
	var deep := clampf(r - far + rad, .015, rad * 2.0 + .05)
	var pt := c - u * rad * .95
	var run := k.cross(u) * signf(v)
	var wait := .16
	p.cool = 0.0
	var h := strike(p.who, p, pt, {k = "axe", name = "saw blade", mat = "Iron", axis = run}, (u + run * .5).normalized(), 8.0, minf(absf(v), 18.0), deep, run * minf(absf(v), 18.0) * .8)
	p.cool = maxf(p.cool, g.sim.time + wait)
	g.fx.spray(pt, 14, 2.4, run)
	g.sfx.play("sawflesh", .7, pt, randf_range(.9, 1.1))
	b.w -= k * b.w.dot(k) * (.02 if h.severed else .06)


## is this spot, in the frame of the body, inside it?
static func _in(s: S.Body, x: Vector3) -> bool:
	for i in s.bo.size():
		var q := (x - s.bo[i]).abs() - s.bh[i]
		if q.x < 0.0 and q.y < 0.0 and q.z < 0.0:
			return true
	for i in s.ca.size():
		var w := s.cb[i] - s.ca[i]
		var f := clampf((x - s.ca[i]).dot(w) / maxf(1e-9, w.length_squared()), 0.0, 1.0)
		if x.distance_to(s.ca[i] + w * f) < s.cr[i]:
			return true
	return false


## how far the saw reaches into a body: {deep, u: which way, in the frame of the body}
static func _reach(s: S.Body, c: Vector3, k: Vector3, r: float) -> Dictionary:
	var e := k.cross(Vector3.UP if absf(k.y) < .8 else Vector3.RIGHT).normalized()
	var f := k.cross(e)
	var best := r
	var u := Vector3.ZERO
	for i in 24:
		var d := e * cos(i * TAU / 24.0) + f * sin(i * TAU / 24.0)
		for n in range(0, 8):
			var q := r * (1.0 - n / 8.0) - .002
			if q > best + r / 8.0:
				continue
			if not _in(s, c + d * q):
				break
			if q <= best:
				var lo := q - r / 8.0
				var hi := q
				for j in 5:
					var mid := (lo + hi) * .5
					if _in(s, c + d * mid):
						hi = mid
					else:
						lo = mid
				if hi < best:
					best = hi
					u = d
	return {deep = r - best, u = u}


## Returns true when it has cut something in two
static func _wood(g, l: M.Live, x: M.Live, s: S.Body, hit: Dictionary, k: Vector3, r: float, v: float, dt: float) -> bool:
	var b := l.body
	var iq := s.q.inverse()
	var k1 := iq * k
	var c := iq * (b.p - s.p)
	var t: float = g.sim.time
	var fast := absf(v)
	var u: Vector3 = s.q * hit.u
	var pt: Vector3 = b.p + u * (r - hit.deep)
	var run := k.cross(u) * signf(v)
	var soft: bool = TOUGH.has(x.p.get("mat", "Stone" if x.p.k == "stone" else "Oak"))
	var allowed := 0.0
	var across: bool = x.p.k in ["beam", "log"] and absf(k1[s.bx if s.bend else 0]) > .5 and s.bend
	if fast > RIM and soft:
		if across:
			var ax := s.bx
			var thick: float = s.cr[0] * 2.0 if s.ca.size() > 0 else 9.0
			if s.bo.size() > 0:
				for i in 3:
					if i != ax and absf(hit.u[i]) > .05:
						thick = minf(thick, 2.0 * s.bh[0][i] / absf(hit.u[i]))
			var at: float = (c + hit.u * (r - hit.deep * .5))[ax]
			var q := {}
			for z in x.kerfs:
				if absf(z.at - at - s.off[ax]) < .03 and z.u.dot(hit.u) > .3:
					q = z
			if q.is_empty():
				q = {at = at + s.off[ax], deep = 0.0, drawn = 0.0, u = hit.u}
				x.kerfs.append(q)
				for o in M.solids(x): # from now on only this here holds the two apart
					g.sim.pass_through(b, o)
			q.deep = minf(maxf(q.deep, hit.deep), q.deep + FEED * fast / TOUGH[x.p.mat] * dt)
			allowed = q.deep
			if q.deep > q.drawn + .015:
				q.drawn = q.deep
				_kerf(x, s, q, iq * pt + Vector3.ZERO - iq * s.p, ax, thick)
				g._redraw(x)
			if q.deep > thick * .86 and _through(g, x, s, at, ax):
				g.fx.slivers(pt, 14, run, 2.0, .05, Color(.8, .62, .38))
				return true
		else:
			allowed = hit.deep
			if _ready(l, x, t, .1):
				if g._hurt_part(x, 1.1 * fast * fast, pt + u * .03, u, {k = "axe", name = "saw blade", mat = "Iron"}, false) == "broke":
					return true
		if _ready(l, "dust", t, .07):
			g.fx.slivers(pt, 2, run * .8 - u * .4, 2.6, .025, Color(.82, .66, .42))
		if _ready(l, "sound", t, .3):
			g.sfx.play("sawwood", clampf(.45 + fast * .03, .5, 1.0), pt, clampf(.8 + fast * .02, .85, 1.25))
	elif fast > RIM and hit.deep > .003 and _ready(l, "spark", t, .12):
		g.fx.chips(pt, 7, Color(1, .75, .3), 3.4, true)
		g.sfx.play("sawiron", clampf(.3 + fast * .03, .35, .9), pt, randf_range(.95, 1.08))
	# what it has not cut yet is in its way, and it drags it along
	var more: float = hit.deep - allowed
	var rel := (b.vel_at(pt - b.p) - s.vel_at(pt - s.p)).dot(u)
	var push := more * 14.0 + rel if more > .004 else 0.0
	if push > 0.0:
		var all := M.weight(x) if s.im > 0.0 else 1e9
		var j := push * minf(.5 * all, .7 / maxf(1e-6, b.im) if s.im == 0.0 else 250.0)
		if s.im > 0.0:
			g.sim.vpush(s, pt - s.p, u * minf(j, s.m * 4.0))
		if b.im > 0.0:
			g.sim.vpush(b, Vector3.ZERO, -u * minf(j, b.m * 2.0))
	if fast > .5:
		if s.im > 0.0:
			g.sim.vpush(s, pt - s.p, run * minf(160.0, s.m * 9.0) * dt)
		b.w -= k * b.w.dot(k) * minf(.3, dt * (1.0 if soft else 2.5))
	return false


## the cut in the wood, as you see it: narrow and straight across
static func _kerf(x: M.Live, s: S.Body, q: Dictionary, at: Vector3, ax: int, thick: float) -> void:
	var n: Vector3 = -q.u
	n[ax] = 0.0
	if s.bo.size() > 0:
		var i := n.abs().max_axis_index()
		var one := Vector3.ZERO
		one[i] = signf(n[i])
		n = one
	n = n.normalized()
	if not q.has("cut"):
		q.cut = {p = at + s.off, n = n, d = 0.0, w = .014, c = 0.0, r = 2.0, dent = false, sd = randf() * 99.0}
		q.cut.p[ax] = q.at
		if x.cuts.size() >= 14:
			x.cuts.remove_at(randi() % 7)
		x.cuts.append(q.cut)
	q.cut.d = minf(q.deep, thick * .9)
	x.stale = true


## it is through: two pieces with smooth ends
static func _through(g, x: M.Live, s: S.Body, at: float, ax: int) -> bool:
	var m: M = g.mach
	m.stub = .12
	var was: int = x.p.id
	var did: bool = m.snap(s, at)
	m.stub = .3
	if not did:
		x.kerfs.clear()
		return false
	for h in m.heirs:
		var e: Dictionary = h.p.get("brk", {})
		var side := "hi" if h == m.heirs[0] else "lo"
		if int(h.p.get("was", -1)) == was and not e.is_empty():
			e = e.duplicate()
			e.erase(side)
			h.p.brk = e
			if h.p.k == "log" and side == "hi":
				h.p.sharp = 0
		g._redraw(h)
	g.sfx.play("woodhit", .9, s.p, .9)
	g.say("The %s is sawn through." % M.name_of(x.p))
	return true


# ---------------------------------------------------------------- how they look

const STEEL := 0xa4a8ad
const DARK := 0x4c5054


static func _quads(g: Node3D, rows: Array, c: int) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for q in rows:
		var n: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if n.length() < 1e-9:
			n = (q[2] - q[0]).cross(q[3] - q[0])
		n = n.normalized()
		if n.dot(q[4]) < 0.0:
			n = -n
			q = [q[3], q[2], q[1], q[0]]
		for x in [q[0], q[2], q[1], q[0], q[3], q[2]]:
			vs.append(x)
			ns.append(n)
	Mo.add(g, Mo.soup_mesh(vs, ns), Mo.mat(c, "metal"))


## a long blade, sharp on both sides, with a point at its far end. What tore off has a ragged end instead
static func long(g: Node3D, p: Dictionary) -> void:
	var l := M.v(p.a).distance_to(M.v(p.b))
	var h: float = p.t / 200.0
	var w: float = p.t2 / 200.0
	var brk: Dictionary = p.get("brk", {})
	var whole: bool = brk.get("hi") == null
	var n := maxi(4, ceili(l / .12))
	var xs := []
	for i in n + 1:
		xs.append(-l * .5 + l * i / n)
	var wide := func(x: float) -> float:
		return w * clampf((l * .5 - x) / (w * 3.2), .02, 1.0) if whole else w
	var jag := func(x: float, z: float) -> float: # the torn end
		var s: float = brk.get("hi") if x > 0.0 and not whole else brk.get("lo") if x < 0.0 and brk.get("lo") != null else 0.0
		return (fposmod(sin(z * 311.0 + s) * 437.0, 1.0) - .5) * w if s != 0.0 and absf(absf(x) - l * .5) < .001 else 0.0
	var flat := []
	var edge := []
	for i in n:
		for sy in [-1.0, 1.0]:
			for z in [[-1.0, -.55], [-.55, .55], [.55, 1.0]]:
				var at := func(x: float, k: float) -> Vector3:
					var ww: float = wide.call(x)
					return Vector3(x + jag.call(x, k), sy * h * (.08 if absf(k) > .9 else .8 * minf(1.0, ww / w + .15)), k * ww)
				(flat if absf(z[0]) < .9 and absf(z[1]) < .9 else edge).append([at.call(xs[i], z[0]), at.call(xs[i + 1], z[0]), at.call(xs[i + 1], z[1]), at.call(xs[i], z[1]), Vector3(0, sy, 0)])
	_quads(g, flat, DARK)
	_quads(g, edge, STEEL)
	if brk.get("lo") == null: # where it is bolted on
		Mo.add(g, Mo.box(minf(.22, l * .3), h * 2.4, w * 1.5), Mo.mat(0x2f2a27, "metal"), Vector3(-l * .5 + minf(.11, l * .15), 0, 0))
		for i in 2:
			Mo.add(g, Mo.ball(.016, 6), Mo.mat(STEEL, "metal"), Vector3(-l * .5 + .05 + i * minf(.11, l * .15), h * 1.3, 0))


## an axe head: thick where it sits, flaring out to a curved edge at its far end
static func axe(g: Node3D, p: Dictionary) -> void:
	var l := M.v(p.a).distance_to(M.v(p.b))
	var h: float = p.t / 200.0
	var w: float = p.t2 / 200.0
	# along it: where, half as thick, half as wide, how far the edge bulges there
	var cols := [[-.5, 1.0, .5, 0.0], [-.1, .7, .46, 0.0], [.22, .42, .74, .3], [.5, .03, 1.0, 1.0]]
	var at := func(i: int, z: float, sy: float) -> Vector3:
		var c: Array = cols[i]
		return Vector3(l * c[0] - c[3] * l * .16 * z * z, sy * h * c[1], z * w * c[2])
	var body := []
	var edge := []
	for i in 3:
		for j in 8:
			var z := [j / 4.0 - 1.0, (j + 1) / 4.0 - 1.0]
			for sy in [-1.0, 1.0]:
				(edge if i == 2 else body).append([at.call(i, z[0], sy), at.call(i + 1, z[0], sy), at.call(i + 1, z[1], sy), at.call(i, z[1], sy), Vector3(0, sy, 0)])
		for z in [-1.0, 1.0]:
			body.append([at.call(i, z, -1.0), at.call(i + 1, z, -1.0), at.call(i + 1, z, 1.0), at.call(i, z, 1.0), Vector3(0, 0, z)])
	_quads(g, body, DARK)
	_quads(g, edge, STEEL)
	Mo.add(g, Mo.box(.05, h * 2.5, w * 1.15), Mo.mat(0x2f2a27, "metal"), Vector3(-l * .5 + .035, 0, 0))


static func saw(g: Node3D, p: Dictionary) -> void:
	var r := M.gear_r(p)
	var n := clampi(roundi(r * 70.0), 16, 64)
	var z := PLATE * .5
	var disc := []
	var teeth := []
	var at := func(a: float, q: float, s: float) -> Vector3: return Vector3(cos(a) * q, sin(a) * q, s * z)
	for i in n:
		var a := TAU * i / n
		var e := TAU * (i + 1) / n
		var root := r * .9
		for s in [-1.0, 1.0]:
			var out := Vector3(0, 0, s)
			disc.append([at.call(a, .04, s), at.call(a, root * .86, s), at.call(e, root * .86, s), at.call(e, .04, s), out])
			teeth.append([at.call(a, root * .86, s), at.call(a, root, s), at.call(e, root, s), at.call(e, root * .86, s), out])
			teeth.append([at.call(a, root, s), at.call(e - TAU / n * .12, r, s * 1.5), at.call(e, root, s), at.call(a, root, s), out])
		var tip := e - TAU / n * .12
		teeth.append([at.call(a, root, -1.0), at.call(a, root, 1.0), at.call(tip, r, 1.5), at.call(tip, r, -1.5), at.call(a, 1.0, 0.0)])
		teeth.append([at.call(tip, r, -1.5), at.call(tip, r, 1.5), at.call(e, root, 1.0), at.call(e, root, -1.0), at.call(e + PI / 2, 1.0, 0.0)])
	_quads(g, disc, 0x6d7277)
	_quads(g, teeth, STEEL)
	var dark := Mo.mat(0x2f2a27, "metal")
	Mo.add(g, Mo.cyl(r * .26, r * .26, .03, 16), dark, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for i in 4: # so that you see it turn
		Mo.add(g, Mo.cyl(.018, .018, .05, 8), Mo.mat(STEEL, "metal"), Vector3(cos(i * PI / 2), sin(i * PI / 2), 0) * r * .17, Vector3(PI / 2, 0, 0))
	Mo.add(g, Mo.cyl(.04, .04, .24, 8), dark, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	if p.get("crank", false):
		Mo._crank(g, .18)
