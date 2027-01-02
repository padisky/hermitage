extends RefCounted
## The repair hammer. A blow with it mends one thing: the one that was hit, or the broken one nearest to it. What stands comes
## first, so a wreck grows back from the ground up. Bent iron gets straighter with every blow.
##
## The plan the machine was started from is built a second time beside the world, whole and at rest (`_twin`). Comparing the two says
## what is wrong, and what is missing is taken over from there with its nails, axles and ropes. A cart that has rolled away is
## mended where it stands now.

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")

const REACH := 12.0 ## m: what is broken farther off is left alone
const NEAR := .12 ## m: two things this close to their places can be nailed together again
const BENT := .03 ## rad: iron that was bent less is straight

static var _whole: M = null ## the twin of the whole plan
static var _of := "" ## and the plan it was made from
static var _near := {} ## part -> [[other part, kind, its body in the twin]]
static var _firm := {} ## what stands in the earth, or is nailed to what does
static var _tries := {}


# ---------------------------------------------------------------- the machine as it was built

static func _twin(g, only := {}) -> M:
	S.plain = true
	var s := S.new()
	S.plain = false
	s.hills = g.sim.hills
	var m := M.new()
	m.from_text(g.before)
	for i in m.links.size():
		m.links[i].ix = i
	if not only.is_empty():
		m.parts = m.parts.filter(func(p): return p.k == "pit" or only.has(int(p.id)))
		m.links = m.links.filter(func(l): return l.nodes.all(func(n): return only.has(int(n.p))) if l.has("nodes") else (only.has(int(l.p)) or int(l.p) == 0) and (only.has(int(l.q)) or int(l.q) == 0))
	m.limber = true
	m.compile(s)
	return m


static func _id(b: S.Body) -> int:
	return int(b.pt.get("id", 0))


static func _look(g) -> void:
	if _of == g.before and _whole and is_same(_whole.sim.hills, g.sim.hills):
		return
	_of = g.before
	_whole = _twin(g)
	_near = {}
	_firm = {}
	_tries = {}
	var add := func(a: S.Body, b: S.Body, kind: String):
		if _id(a) != _id(b) and _id(a) > 0:
			if not _near.has(_id(a)):
				_near[_id(a)] = []
			_near[_id(a)].append([_id(b), kind, b])
	for j in _whole.sim.joints:
		add.call(j.a, j.b, j.kind)
		add.call(j.b, j.a, j.kind)
	for r in _whole.sim.ropes:
		for i in r.bodies.size() - 1:
			add.call(r.bodies[i], r.bodies[i + 1], "rope")
			add.call(r.bodies[i + 1], r.bodies[i], "rope")
	for l in _whole.live.values():
		if l.host:
			if not _near.has(int(l.p.id)):
				_near[int(l.p.id)] = []
			_near[int(l.p.id)].append([_id(l.host), "nail", l.host])
	var todo := []
	for id in _whole.live:
		var l: M.Live = _whole.live[id]
		if not l.body and not l.host or l.frame or l.body and M.solids(l).any(func(b): return b.im == 0.0) or _near.get(id, []).any(func(x): return x[0] == 0 and x[1] == "nail"):
			todo.append(id)
	while not todo.is_empty():
		var id: int = todo.pop_back()
		if _firm.has(id):
			continue
		_firm[id] = true
		for x in _near.get(id, []):
			if x[1] == "nail" and x[0] > 0:
				todo.append(x[0])


## everything that hangs together with this part, however loosely
static func _kin(id: int) -> Dictionary:
	var out := {}
	var todo := [id]
	while not todo.is_empty():
		var k: int = todo.pop_back()
		if k <= 0 or out.has(k):
			continue
		out[k] = true
		for x in _near.get(k, []):
			todo.append(x[0])
		for p in _whole.parts:
			if int(p.get("on", -1)) == k or int(p.get("shaft", -1)) == k:
				todo.append(int(p.id))
			elif int(p.id) == k:
				todo.append(int(p.get("on", 0)))
				todo.append(int(p.get("shaft", 0)))
	return out


# ---------------------------------------------------------------- what is wrong

static func _live(g, id: int) -> M.Live:
	return g.mach.live.get(id)


## the body of the real machine that stands where this one of the twin does
static func _real(g, t: M, b: S.Body) -> S.Body:
	if b == t.sim.ground:
		return g.sim.ground
	var l := _live(g, _id(b))
	if not l or not l.body:
		return null
	var tl: M.Live = t.live.get(_id(b))
	if tl and tl.frame == b:
		return l.frame
	var best: S.Body = null
	for o in M.solids(l):
		if not best or o.off.distance_to(b.off) < best.off.distance_to(b.off):
			best = o
	return best


static func _tf(b: S.Body) -> Transform3D:
	return Transform3D(Basis(b.q), b.p)


static func _home(g, id: int) -> bool:
	var l := _live(g, id)
	var t: M.Live = _whole.live.get(id)
	return l != null and (not l.body or l.body.p.distance_to(t.body.p) < .15)


static func _spot(id: int) -> Vector3:
	var t: M.Live = _whole.live[id]
	return t.body.p if t.body else M.v(t.p.a)


## the parts of the plan that hang together with this one and do not stand in the earth, nearest first
static func _island(id: int) -> Array:
	var out := [id]
	var i := 0
	while i < out.size():
		for x in _near.get(out[i], []):
			if x[1] != "rope" and x[0] > 0 and not _firm.has(x[0]) and not out.has(x[0]):
				out.append(x[0])
		i += 1
	return out


## every body that is still fastened to this one
static func _gang(g, b: S.Body) -> Dictionary:
	var of := {}
	for j in g.sim.joints:
		if j.dead or j.a.part or j.b.part:
			continue
		for x in [[j.a, j.b], [j.b, j.a]]:
			if not of.has(x[0]):
				of[x[0]] = []
			of[x[0]].append(x[1])
	var has := {b: true}
	var todo := [b]
	while not todo.is_empty():
		for o in of.get(todo.pop_back(), []):
			if not has.has(o):
				has[o] = true
				if o.im > 0.0:
					todo.append(o)
	return has


## the part of a loose machine (a cart) that all others are set right by: the heaviest that is left
static func _anchor(g, all: Array) -> M.Live:
	var best: M.Live = null
	for k in all:
		var l := _live(g, k)
		if l and l.body and (not best or M.mass_of(l.p) > M.mass_of(best.p)):
			best = l
	return best


## Where the part belongs now: [how far the machine has moved since it was built, what moves along there, whether there is
## anything to hold it, the heaviest part of a loose machine]
static func _place(g, id: int) -> Array:
	var here := Transform3D.IDENTITY
	if _firm.has(id):
		var t: M.Live = _whole.live[id]
		var dug: bool = not t.body or t.frame != null or M.solids(t).any(func(b): return b.im == 0.0)
		return [here, null, dug or _near.get(id, []).any(func(x): return x[1] != "rope" and (x[0] == 0 or _firm.has(x[0]) and _home(g, x[0]))), null]
	var all := _island(id)
	var hangs := false ## it turns or hangs on something that stands
	var held := false ## and that is there
	for k in all:
		for x in _near.get(k, []):
			if x[0] == 0 or _firm.has(x[0]):
				hangs = true
				held = held or x[0] == 0 or _home(g, x[0])
	if hangs:
		for k in all: # the nearest one that still turns where it should
			var l := _live(g, k)
			if k != id and l and l.body and _stands(g, l.body):
				return [_tf(l.body) * _tf(_whole.live[k].body).affine_inverse(), l.body, true, null]
		return [here, null, held, null]
	var a := _anchor(g, all)
	if not a:
		return [here, null, true, null]
	# a cart is mended standing upright, where it is now
	var t0 := _tf(_whole.live[int(a.p.id)].body)
	var d := Basis(a.body.q) * t0.basis.inverse()
	var f := d * Vector3.RIGHT
	if Vector2(f.x, f.z).length() < .3:
		f = (d * Vector3.BACK).cross(Vector3.UP) * -1.0
	var turn := Basis(Vector3.UP, atan2(-f.z, f.x))
	here = Transform3D(turn, a.body.p - turn * t0.origin)
	here.origin.y = 0.0
	if g.sim.hills:
		here.origin.y = -INF
		for k in all:
			if _whole.live[k].body:
				var p: Vector3 = _whole.live[k].body.p
				var q := here.basis * p + here.origin
				here.origin.y = maxf(here.origin.y, g.sim.hills.h(a.body.p.x if is_inf(q.y) else q.x, q.z) - g.sim.hills.h(p.x, p.z))
	return [here, null, true, a]


static func _stands(g, b: S.Body) -> bool:
	return _gang(g, b).keys().any(func(o): return o.im == 0.0 or _firm.has(_id(o)) and _home(g, _id(o)))


## the whole cart is lifted onto its place
static func _lift(g, where: Array) -> void:
	var a: M.Live = where[3]
	if not a:
		return
	var go: Transform3D = where[0] * _tf(_whole.live[int(a.p.id)].body) * _tf(a.body).affine_inverse()
	var turn := go.basis.get_rotation_quaternion()
	for b in _gang(g, a.body):
		if b.im > 0.0:
			b.p = go * b.p
			b.q = (turn * b.q).normalized()
			b.v = Vector3.ZERO
			b.w = Vector3.ZERO
	g.sim.stir = true


## iron that is bent: how far, rad
static func bent(g) -> Dictionary:
	var out := {}
	for j in g.sim.joints:
		if j.grain >= 0.0 and j.worn > BENT and not j.dead:
			out[_id(j.a)] = maxf(out.get(_id(j.a), 0.0), j.worn)
	for l in g.mach.live.values():
		if l.bent:
			out[int(l.p.id)] = 1.0
	return out


static func _marked(l: M.Live) -> bool:
	return l.dam > .02 or not l.cuts.is_empty() or not l.kerfs.is_empty() or l.p.get("warp", 0.0) > 0.0 or Array(l.cells).any(func(c): return c > .02)


## a lever let go of it, it is not broken
static func _let_go(g, link) -> bool:
	return link != null and link.get("col", "none") != "none" and g.mach.live.values().any(func(l): return l.used and l.p.get("col", "") == link.col)


## Everything that is wrong: [{what, id, at}], what: gone, bent, marked, loose (with the joint j of the twin) or rope (r)
static func wrong(g) -> Array:
	_look(g)
	var out := []
	var crooked := bent(g)
	for id in _whole.live:
		var l := _live(g, id)
		if not l:
			if _whole.live[id].p.k != "pit":
				out.append({what = "gone", id = id, at = _place(g, id)[0] * _spot(id)})
		elif crooked.has(id):
			out.append({what = "bent", id = id, at = l.body.p, much = crooked[id]})
		elif _marked(l):
			out.append({what = "marked", id = id, at = l.body.p if l.body else _spot(id)})
	var has := {}
	for j in g.sim.joints:
		if not j.dead and not j.bent and j.grain < 0.0 and not j.a.part and not j.b.part:
			var k := [mini(_id(j.a), _id(j.b)), maxi(_id(j.a), _id(j.b)), j.kind]
			has[k] = has.get(k, 0) + 1
	for j in _whole.sim.joints:
		if j.grain >= 0.0 or _id(j.a) == _id(j.b):
			continue
		var k := [mini(_id(j.a), _id(j.b)), maxi(_id(j.a), _id(j.b)), j.kind]
		has[k] = has.get(k, 0) - 1
		if has[k] < 0 and _real(g, _whole, j.a) and _real(g, _whole, j.b) and not _let_go(g, j.link):
			out.append({what = "loose", id = k[0] if k[0] > 0 else k[1], to = k[1], j = j, at = _real(g, _whole, j.a if _id(j.a) > 0 else j.b).p})
	for r in _whole.sim.ropes:
		if r.bodies.any(func(b): return _real(g, _whole, b) == null) or _let_go(g, r.link):
			continue
		var i := int(r.link.ix)
		if not g.sim.ropes.any(func(o): return not o.dead and is_same(o.link, g.mach.links[i])):
			out.append({what = "rope", id = _id(r.bodies[0]), r = r, at = _real(g, _whole, r.bodies[0]).p})
	return out


# ---------------------------------------------------------------- a blow

## l: what the hammer hit, or null. Returns what it did, "" when nothing is broken near this place
static func blow(g, l, pt: Vector3, far := REACH) -> String:
	var all := wrong(g)
	var id := -1
	if l:
		id = int(g.mach.origin.get(int(l.p.id), l.p.id))
	var best := {}
	var least := INF
	for x in all:
		var d: float = x.at.distance_to(pt)
		if d > far and x.id != id:
			continue
		if x.what == "gone" and not _place(g, x.id)[2]:
			continue # nothing to fix it to yet
		d = d + 20.0 * _tries.get([x.what, x.id, x.get("to", 0)], 0) - (100.0 if x.id == id or x.get("to", -1) == id else 0.0)
		if d < least:
			least = d
			best = x
	if best.is_empty():
		return ""
	var key := [best.what, best.id, best.get("to", 0)]
	_tries[key] = _tries.get(key, 0) + 1
	var n := M.name_of(_whole.live[best.id].p)
	match best.what:
		"marked":
			if _live(g, best.id).p.get("warp", 0.0) > 0.0:
				_bring(g, best.id, _place(g, best.id))
			else:
				_smooth(g, _live(g, best.id), 1.0)
		"bent":
			var it := _live(g, best.id)
			it.beaten += 1
			if not it.segs.is_empty() and it.beaten < clampi(ceili(best.much / .3), 2, 4):
				_smooth(g, it, .5)
				it.beat = 12
				_tries.erase(key)
				return "The %s gets straighter" % n
			_bring(g, best.id, _place(g, best.id))
		"gone":
			_bring(g, best.id, _place(g, best.id))
		"loose":
			if not _nail(g, best.j):
				n = M.name_of(_whole.live[_back(g, best.id, best.to)].p)
		"rope":
			if not _tie(g, best.r, _whole):
				# what hung on it lies somewhere else
				for b in best.r.bodies:
					if _id(b) > 0 and _whole.live[_id(b)].body and not (_firm.has(_id(b)) and _home(g, _id(b))):
						_bring(g, _id(b), _place(g, _id(b)))
						break
			n = best.r.kind.to_lower()
	var left := wrong(g).size()
	if left == 0:
		_tries = {}
	return "The %s is whole again%s" % [n, "" if left == 0 else ", %d more to mend" % left]


## dents and notches go. k: how much of them
static func _smooth(g, l: M.Live, k: float) -> void:
	for c in l.cuts:
		c.d *= 1.0 - k
		c.w *= 1.0 - k
		c.c *= 1.0 - k
	if k >= 1.0:
		l.cuts = []
		l.kerfs = []
		l.cells = PackedFloat32Array()
		l.dam = 0.0
	g._redraw(l)


## bent iron that was struck gives way towards straight, a little every tick
static func step(g) -> void:
	for l: M.Live in g.mach.live.values():
		if l.beat <= 0:
			continue
		l.beat -= 1
		for j in g.sim.joints:
			if j.grain >= 0.0 and j.yield_.x > 0.0 and is_same(j.a.pt, l.p):
				j.rel = j.rel.slerp(Quaternion.IDENTITY, .06)
				j.worn = maxf(j.worn * .95, BENT * 1.5)
				j.seen = j.worn


## Two whole things that have lost their nail. True when they still are where they belong, and hold together again
static func _nail(g, j: S.Joint) -> bool:
	var a := _real(g, _whole, j.a)
	var b := _real(g, _whole, j.b)
	var x := a.to_w(j.la + j.a.off - a.off)
	if x.distance_to(b.to_w(j.lb + j.b.off - b.off)) > NEAR or j.kind == "nail" and ((a.q * j.rel).inverse() * b.q).get_angle() > .25:
		return false
	if M.spins(j.a.pt) or M.spins(j.b.pt): # gears have to mesh again as well
		return false
	for o in g.sim.joints: # what is left of the old one
		if o.bent and (o.a == a and o.b == b or o.a == b and o.b == a):
			o.dead = true
	g.sim.joints = g.sim.joints.filter(func(o): return not o.dead)
	var n: S.Joint = g.sim.joint(j.kind, a, b, x, a.q * j.aa if j.kind == "hinge" else Vector3.ZERO)
	for k in ["fmax", "mmax", "give", "bend", "names", "lim"]:
		n.set(k, j.get(k))
	if j.link:
		_hang(g, j.link, n, null, a, x)
	_group(g, [a])
	return true


## which of the two went astray? That one comes back
static func _back(g, x: int, y: int) -> int:
	var id := y
	if x == 0 or y == 0:
		id = maxi(x, y)
	elif _firm.has(x) and _firm.has(y):
		id = y if _home(g, x) else x
	elif _firm.has(y):
		id = x
	elif not _firm.has(x):
		var on: M.Live = _place(g, x)[3]
		var right := func(k: int) -> bool: # is it where it should be?
			var b := _live(g, k).body
			return b != null and (_gang(g, on.body).has(b) if on else _stands(g, b))
		if right.call(x) == right.call(y):
			id = x if M.mass_of(_whole.live[x].p) < M.mass_of(_whole.live[y].p) else y
		elif right.call(y):
			id = x
	_bring(g, id, _place(g, id))
	return id


## the link of the plan holds again
static func _hang(g, link: Dictionary, j: S.Joint, r: S.Rope, a: S.Body, at: Vector3) -> void:
	var l: Dictionary = g.mach.links[int(link.ix)]
	g.mach.live_links.assign(g.mach.live_links.filter(func(o): return not is_same(o.l, l)))
	var o := M.LiveLink.new()
	o.l = l
	o.j = j
	o.r = r
	o.a = a
	if a:
		o.local = a.to_l(at)
	if j:
		j.link = l
	if r:
		r.link = l
	g.mach.live_links.append(o)


static func _tie(g, r: S.Rope, t: M) -> bool:
	var n := S.Rope.new()
	for k in ["kind", "length", "k", "give", "most"]:
		n.set(k, r.get(k))
	n.drums = r.drums.duplicate()
	var wound := 0.0
	for i in r.bodies.size():
		var b := _real(g, t, r.bodies[i])
		if not b:
			return false
		n.bodies.append(b)
		n.locals.append(r.locals[i] + (r.bodies[i].off - b.off if r.bodies[i].sub else Vector3.ZERO))
		if r.drums[i]:
			wound += r.drums[i] * S.DRUM * S.theta(b)
	var long := M.rope_len(n)
	if long > n.length - wound + .1 + n.length * .08:
		if wound == 0.0 or long > n.length * 1.08 + .1:
			return false
	n.length = maxf(n.length, long + wound)
	g.sim.ropes = g.sim.ropes.filter(func(o): return not is_same(o.link, g.mach.links[int(r.link.ix)]))
	g.sim.ropes.append(n)
	_hang(g, r.link, null, n, null, Vector3.ZERO)
	return true


# ---------------------------------------------------------------- a part comes back

## Takes the part out of the twin and puts it into the world, with all that sits on it and all that holds it.
## where: from _place()
static func _bring(g, id: int, where: Array) -> void:
	var mach: M = g.mach
	var sim: S = g.sim
	_lift(g, where)
	var t := _twin(g, _kin(id))
	var ids := {id: true}
	for n in 3:
		for p in t.parts:
			if p.k != "pit" and (ids.has(int(p.get("on", -1))) or ids.has(int(p.get("shaft", -1)))):
				ids[int(p.id)] = true
	# what is left of it goes
	for l in mach.live.values():
		if mach.live.get(int(l.p.id)) == l and ids.has(int(mach.origin.get(int(l.p.id), l.p.id))):
			mach.shatter(l, Vector3.ZERO, Vector3.ZERO, 0.0, true)
	var fresh: Array[S.Body] = []
	for b in t.sim.bodies:
		if ids.has(_id(b)):
			fresh.append(b)
	var apart := []
	for b in fresh:
		for o in t.sim.bodies + [t.sim.ground]:
			if o != b and t.sim.ignore.has(S.key(b, o)):
				apart.append([b, o])
	var go: Transform3D = where[0]
	var turn := go.basis.get_rotation_quaternion()
	var old := {} ## the bodies of the twin that are in the world already -> who they are there
	for b in t.sim.bodies + [t.sim.ground]:
		old[b] = b if ids.has(_id(b)) else _real(g, t, b)
	for b in fresh:
		b.p = go * b.p
		b.q = (turn * b.q).normalized()
		if where[1] and where[1].im > 0.0 and b.im > 0.0:
			b.v = where[1].vel_at(b.p - where[1].p)
			b.w = where[1].w
		sim.add(b)
		b.shy = sim.time + .2
	for k in ids:
		var l: M.Live = t.live[k]
		mach.live[k] = l
		if l.host:
			l.host = old[l.host] if old[l.host] else sim.ground
	for x in apart:
		if old[x[1]]:
			sim.pass_through(x[0], old[x[1]])
	for b in fresh: # whoever stands there now is not thrown out of it
		for o in sim.bodies:
			if not fresh.has(o) and o.p.distance_to(b.p) < o.br + b.br and not sim.ignore.has(S.key(o, b)):
				sim.let_part(o, b)
	for j in t.sim.joints:
		var na: bool = ids.has(_id(j.a))
		var nb: bool = ids.has(_id(j.b))
		if not na and not nb or not old[j.a] or not old[j.b]:
			continue
		if j.grain > 0.0:
			j.bend = j.grain
		if na != nb: # the other one may not sit quite where it should: nailed on where it is
			var new_: S.Body = j.a if na else j.b
			var x := new_.to_w(j.la if na else j.lb)
			var ax := new_.q * (j.aa if na else j.ab)
			var was: S.Body = j.b if na else j.a
			var o: S.Body = old[was]
			if x.distance_to(o.to_w((j.lb if na else j.la) + was.off - o.off)) > NEAR:
				continue
			if na:
				j.b = o
				j.lb = o.to_l(x)
				j.ab = o.q.inverse() * ax
			else:
				j.a = o
				j.la = o.to_l(x)
				j.aa = o.q.inverse() * ax
			if j.kind == "nail":
				j.rel = j.a.q.inverse() * j.b.q
		sim.joints.append(j)
		sim.pass_through(j.a, j.b)
		if j.link:
			_hang(g, j.link, j, null, j.a, j.a.to_w(j.la))
	_wheels(g, t, fresh, old)
	for r in t.sim.ropes:
		if r.bodies.any(func(b): return ids.has(_id(b))):
			_tie(g, r, t)
	_group(g, fresh)
	sim.stir = true
	for k in ids:
		if mach.made.is_valid():
			mach.made.call(t.live[k])


## gears, wheels and axles turn with the others again
static func _wheels(g, t: M, fresh: Array[S.Body], old: Dictionary) -> void:
	var mach: M = g.mach
	var sim: S = g.sim
	for b in fresh:
		if b.par:
			b.par = old[b.par]
			if not b.par:
				mach._free(b)
			elif not fresh.has(b.par):
				mach._measure_from(b, b.par)
	for m in t.sim.meshes:
		if not fresh.has(m.a) and not fresh.has(m.b):
			continue
		var a: S.Body = old[m.a]
		var b: S.Body = old[m.b]
		if not a or not b or not a.par or not b.par:
			continue
		if fresh.has(a) != fresh.has(b): # the other one has turned since: this one starts as if it had turned along
			var n := a if fresh.has(a) else b
			n.th = -m.s * m.rb * S.theta(b) / m.ra if n == a else -m.ra * S.theta(a) / (m.s * m.rb)
			n.top = n.th
			mach._measure_from(n, n.par)
		m.a = a
		m.b = b
		sim.meshes.append(m)
	for all in t.turning:
		if not all.any(func(b): return fresh.has(b)):
			continue
		var one: Array = all.map(func(b): return old[b]).filter(func(b): return b != null and b.par != null)
		for o in mach.turning.duplicate():
			if o.any(func(b): return one.has(b)):
				one += o.filter(func(b): return not one.has(b))
				mach.turning.erase(o)
		mach.turning.append(one)
	if not mach.turning.is_empty():
		mach._regroup()


## what hangs together does not bump into itself
static func _group(g, from: Array) -> void:
	var of := {}
	for j in g.sim.joints:
		if j.dead or j.a.part or j.b.part or j.a == g.sim.ground or j.b == g.sim.ground:
			continue
		for x in [[j.a, j.b], [j.b, j.a]]:
			if not of.has(x[0]):
				of[x[0]] = []
			of[x[0]].append(x[1])
	var has := {}
	var todo := from.duplicate()
	while not todo.is_empty():
		var b: S.Body = todo.pop_back()
		if has.has(b):
			continue
		has[b] = true
		b.grp = from[0].id
		todo.append_array(of.get(b, []))
