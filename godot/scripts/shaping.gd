extends RefCounted
## Changing a plan that already exists: moving, turning, resizing, copying, and where a gear sits.
## The same rules as in the browser version (machine.js). Everything here works on the plan only, never on the screen.

const S := preload("res://scripts/solver.gd")
const M := preload("res://scripts/machine.gd")

const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const FACE := {side = Vector3.BACK, front = Vector3.RIGHT, flat = Vector3.UP}


static func num(p: Dictionary, k: String) -> int:
	var x = p.get(k)
	return int(x) if x != null else -1


## the corners and ends that matter
static func key_pts(p: Dictionary) -> Array:
	var a := M.v(p.a)
	if p.get("rot") != null and M.flat(p):
		var s := M.shape(p)
		var h: Vector3 = s.h[0]
		var out := []
		for x in [-1, 1]:
			for z in [-1, 1]:
				out.append(s.c + s.q * Vector3(x * h.x, h.y, z * h.z))
				if p.k == "wall":
					out.append(s.c + s.q * Vector3(x * h.x, -h.y, z * h.z))
		return out
	if not p.has("b"):
		return [M.drum_at(p)]
	var b := M.v(p.b)
	match p.k:
		"platform", "pit": return [a, b, Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, a.z)]
		"wall": return [a, b, a + Vector3(0, p.h, 0), b + Vector3(0, p.h, 0)]
		"stairs": return [a, b + Vector3(0, p.h, 0)]
	return [a, b, (a + b) * .5]


static func bounds(m: M, ids: Array) -> AABB:
	var lo := Vector3.ONE * 1e9
	var hi := -lo
	for id in ids:
		var p := m.part(id)
		if p.is_empty():
			continue
		for k in key_pts(p) + ([] if p.get("rot") != null else M.seg(p)):
			lo = Vector3(minf(lo.x, k.x), minf(lo.y, k.y), minf(lo.z, k.z))
			hi = Vector3(maxf(hi.x, k.x), maxf(hi.y, k.y), maxf(hi.z, k.z))
	return AABB(lo, hi - lo) if lo.x < 1e8 else AABB()


static func middle(m: M, ids: Array) -> Vector3:
	if ids.size() == 1:
		var p := m.part(ids[0])
		if not p.is_empty():
			return M.centre(p)
	return bounds(m, ids).get_center()


## what sits on these parts comes along, and what turns with a gear or axle among them. The legs of a platform do not: they stretch
static func kids(m: M, ids: Array) -> Dictionary:
	var g := {}
	for i in ids:
		g[int(i)] = true
	var hubs := {}
	for l in m.links:
		if not l.has("nodes"):
			for i in [int(l.p), int(l.q)]:
				if M.spins(m.part(i)):
					hubs[i] = true
	for n in 5:
		for i in hubs:
			if g.has(i) and not m.jammed(i):
				for x in m.riders(i):
					if M.solid(m.part(x)):
						g[x] = true
		for p in m.parts:
			if not p.get("leg", false) and (g.has(num(p, "on")) or g.has(num(p, "shaft"))):
				g[int(p.id)] = true
			elif p.k == "axle" and not g.has(int(p.id)): # an axle goes along when everything that holds it does
				var by := holders(m, p)
				if not by.is_empty() and by.all(func(x): return g.has(x)):
					g[int(p.id)] = true
	return g


## what holds an axle up: the parts it turns in, otherwise gears on it that have a beam of their own
static func holders(m: M, p: Dictionary) -> Array:
	var out := m.bearings(p).map(func(x): return int(x[0].get("id", 0)))
	if out.is_empty():
		out = m.parts.filter(func(x): return x.k == "gear" and M.on_axle(p, x) and m.part(num(x, "on")).get("k", "axle") != "axle").map(func(x): return int(x.id))
	return out


static func _other(l: Dictionary, id: int) -> int:
	return int(l.q) if int(l.p) == id else int(l.p)


## moves parts by d. Beams that hold them stretch to follow. Returns every part that changed
static func move_set(m: M, ids: Array, d: Vector3, stretch := true) -> Array:
	var g := kids(m, ids)
	var pull := {}
	var joints := m.links.filter(func(l): return not l.has("nodes"))
	var again := stretch
	while again:
		again = false
		for l in joints:
			var a := g.has(int(l.p))
			if a == g.has(int(l.q)):
				continue
			var o := m.part(l.q if a else l.p)
			var x := m.part(l.p if a else l.q)
			if o.is_empty() or x.is_empty():
				continue
			var id := int(o.id)
			var out := joints.filter(func(k): return (int(k.p) == id or int(k.q) == id) and not g.has(_other(k, id)))
			if not o.get("dug", false) and out.is_empty():
				if x.k == "platform" and not M.spins(o) and M.centre(o).y > M.v(x.a).y:
					g[id] = true
					g = kids(m, g.keys())
					again = true
				continue
			if o.k != "beam":
				continue
			var oa := M.v(o.a)
			var ob := M.v(o.b)
			var at := M.v(l.at)
			var e := "a" if at.distance_to(oa) < at.distance_to(ob) else "b"
			var length := oa.distance_to(ob)
			if at.distance_to(M.v(o[e])) > maxf(.6, length * .15):
				continue
			var s: Dictionary = pull.get(id, {})
			s[e] = true
			s.whole = o.get("dug", false) and absf(ob.y - oa.y) / length > .95 and out.is_empty()
			pull[id] = s
	for id in g:
		pull.erase(id)
	# how far a point on each part went
	var went := {}
	for id in g:
		went[id] = func(_at: Vector3) -> Vector3: return d
	for id in pull:
		var o := m.part(id)
		var s: Dictionary = pull[id]
		var a := M.v(o.a)
		var b := M.v(o.b)
		var na := a
		var nb := b
		var up := d
		if s.whole:
			up = Vector3(0, d.y, 0)
			na += Vector3(d.x, 0, d.z)
			nb += Vector3(d.x, 0, d.z)
		if s.has("a"):
			na += up
		if s.has("b"):
			nb += up
		if na.distance_to(nb) < .3:
			continue
		o.a = M.arr(na)
		o.b = M.arr(nb)
		var l2 := maxf(.0001, a.distance_squared_to(b))
		var f := func(at: Vector3) -> Vector3: return (na - a).lerp(nb - b, clampf((at - a).dot(b - a) / l2, 0.0, 1.0))
		went[id] = f
		for q in m.parts:
			var on := num(q, "on")
			var sh := num(q, "shaft")
			if (on == id or (sh > 0 and num(m.part(sh), "on") == id)) and not went.has(int(q.id)) and not q.get("leg", false):
				var k: Vector3 = f.call(M.v(q.a))
				q.a = M.arr(M.v(q.a) + k)
				went[int(q.id)] = func(_at: Vector3) -> Vector3: return k
	for id in g:
		var p := m.part(id)
		if p.is_empty():
			continue
		p.a = M.arr(M.v(p.a) + d)
		if p.has("b"):
			p.b = M.arr(M.v(p.b) + d)
	for l in m.links:
		if l.has("nodes"):
			for n in l.nodes:
				if went.has(int(n.p)):
					n.at = M.arr(M.v(n.at) + went[int(n.p)].call(M.v(n.at)))
			continue
		for id in [int(l.p) if g.has(int(l.p)) else 0, int(l.q) if g.has(int(l.q)) else 0, int(l.p), int(l.q)]:
			if went.has(id):
				l.at = M.arr(M.v(l.at) + went[id].call(M.v(l.at)))
				break
	return _dug(m, went.keys())


static func _dug(m: M, ids: Array) -> Array:
	for id in ids:
		var p := m.part(id)
		if not p.is_empty():
			p.dug = m.is_dug(p)
	return ids


## after a drag: joints that no longer touch are gone, what newly touches is nailed. What you un-nailed yourself stays so
static func settle(m: M, ids: Array, was: Array, nail := true) -> void:
	var g := {}
	for i in ids:
		g[int(i)] = true
	var old := {}
	for p in was:
		old[int(p.id)] = p
	m.links = m.links.filter(func(l):
		if l.has("nodes") or not int(l.p) or not int(l.q) or not (g.has(int(l.p)) or g.has(int(l.q))):
			return true
		var at = M.join_at(m.part(l.p), m.part(l.q))
		if at == null:
			return false
		if l.k == "nail":
			l.at = M.arr(at)
		return true)
	if not nail:
		return
	for id in g:
		var p := m.part(id)
		if p.is_empty() or not M.solid(p):
			continue
		for q in m.parts:
			if q == p or not M.solid(q) or m.linked(p.id, q.id) or (p.get("dug", false) and q.get("dug", false)):
				continue
			var at = M.touching(p, q)
			if at == null:
				continue
			if old.has(id) and old.has(int(q.id)) and M.touching(old[id], old[int(q.id)]) != null:
				continue
			m.links.append({k = "nail", p = id, q = int(q.id), at = M.arr(at), col = "none"})
		var hub := m.hub_for(p, false)
		if not hub.is_empty() and not (old.has(id) and old.has(hub.id) and M.touching(old[id], old[hub.id]) != null):
			m.links.append({k = "nail", p = id, q = hub.id, at = M.arr(hub.at), col = "none"})


## four posts under a platform, and more under long sides if you want
static func fix_legs(m: M, p: Dictionary) -> void:
	if p.k != "platform":
		return
	for q in m.parts.filter(func(q): return q.get("leg", false) and num(q, "on") == int(p.id)):
		m.remove_part(q.id)
	if not p.get("legs", false) or p.a[1] < .5:
		return
	var s := M.shape(p)
	var h: Vector3 = s.h[0]
	var row := func(x: float) -> Array:
		var n: int = maxi(1, ceili((2.0 * x - .24) / 4.5)) if p.get("mid", false) else 1
		return range(n + 1).map(func(i): return -x + .12 + i * (2.0 * x - .24) / n)
	for x in row.call(h.x):
		for z in row.call(h.z):
			var w: Vector3 = s.c + s.q * Vector3(x, -h.y - .01, z)
			var f := m.pit_floor(w)
			if w.y - f >= .4:
				m.add_part({k = "beam", mat = "Oak" if p.mat == "Stone" else p.mat, t = 26, dig = true, leg = true, on = p.id, a = M.arr(Vector3(w.x, f, w.z)), b = M.arr(w)})


static func renail(m: M, p: Dictionary) -> void:
	var id := int(p.id)
	m.links = m.links.filter(func(l): return l.has("nodes") or (int(l.p) != id and int(l.q) != id) or not int(l.p) or not int(l.q) or M.join_at(m.part(l.p), m.part(l.q)) != null)
	m.auto_nail(p)


# ---------------------------------------------------------------- resizing

## the cubes you drag: [{dir, at, f(part, metres), fine}]. p is how the part was when the drag began
static func handles(p0: Dictionary) -> Array:
	var p := p0.duplicate(true)
	var out := []
	var add := func(dir: Vector3, at: Vector3, f: Callable, fine := 0.0): out.append({dir = dir, at = at, f = f, fine = fine})
	var c := M.centre(p)
	var a := M.v(p.a)
	var b := M.v(p.b) if p.has("b") else a
	match p.k:
		"beam", "log", "axle":
			var q := M.ax_q(p)
			var u := q * Vector3.RIGHT
			var length := a.distance_to(b)
			var lim := func(d: float) -> float: return clampf(d, -(length - .3), 12.0 - length)
			add.call(u, b, func(o, d): o.b = M.arr(b + u * lim.call(d)))
			add.call(-u, a, func(o, d): o.a = M.arr(a - u * lim.call(d)))
			var t: float = p.t
			var w: float = p.get("t2", p.t)
			var cm := func(x: float, d: float) -> float: return clampf(roundf(x + d * 200.0), 4.0, 200.0)
			for s in [1.0, -1.0]:
				var y: Vector3 = q * Vector3.UP * s
				var z: Vector3 = q * Vector3.BACK * s
				add.call(y, c + y * t / 200.0, func(o, d):
					if p.k == "beam":
						o.t2 = w
					o.t = cm.call(t, d), .01)
				add.call(z, c + z * w / 200.0, func(o, d):
					if p.k == "beam":
						o.t2 = cm.call(w, d)
					else:
						o.t = cm.call(t, d), .01)
		"platform", "pit":
			var th := M.thick(p) if p.k == "platform" else 0.0
			var y := a.y - th * .5 if p.k == "platform" else 0.0
			for i in [0, 2]:
				for s in [1.0, -1.0]:
					var e := "b" if (b[i] - a[i]) * s > 0.0 else "a"
					var here := b if e == "b" else a
					var there := a if e == "b" else b
					var at := Vector3(c.x, y, c.z)
					at[i] = here[i]
					add.call(AXES[i] * s, at, func(o, d):
						var x: Vector3 = here
						x[i] += s * d
						if (x[i] - there[i]) * s < .5:
							x[i] = there[i] + s * .5
						o[e] = M.arr(x))
			if p.k == "pit":
				add.call(Vector3.DOWN, Vector3(c.x, -p.depth, c.z), func(o, d): o.depth = clampf(p.depth + d, .6, 7.0))
			else:
				add.call(Vector3.UP, Vector3(c.x, a.y, c.z), func(o, d):
					var k := clampf(d, .06 - th, 2.0)
					o.th = snappedf(th + k, .001)
					o.a = M.arr(a + Vector3(0, k, 0))
					o.b = M.arr(b + Vector3(0, k, 0)), .02)
				add.call(Vector3.DOWN, Vector3(c.x, a.y - th, c.z), func(o, d): o.th = snappedf(clampf(th + d, .06, 2.0), .001), .02)
		"wall", "stairs":
			var yaw := atan2(-(b.z - a.z), b.x - a.x)
			var q := Quaternion(Vector3.UP, yaw)
			var u := q * Vector3.RIGHT
			var length := a.distance_to(b)
			var mid := (a + b) * .5
			var st: bool = p.k == "stairs"
			var y: float = a.y + p.h * .5
			var w: float = p.w if st else M.thick(p)
			add.call(u, Vector3(b.x, y, b.z), func(o, d): o.b = M.arr(b + u * maxf(.4 - length, d)))
			add.call(-u, Vector3(a.x, a.y + .1 if st else y, a.z), func(o, d): o.a = M.arr(a - u * maxf(.4 - length, d)))
			var top := b if st else mid
			add.call(Vector3.UP, Vector3(top.x, a.y + p.h, top.z), func(o, d): o.h = snappedf(maxf(.2, p.h + d), .001))
			for s in [1.0, -1.0]:
				var n: Vector3 = q * Vector3.BACK * s
				add.call(n, Vector3(mid.x, y, mid.z) + n * w * .5, func(o, d): o["w" if st else "th"] = snappedf(maxf(.4 if st else .06, w + 2.0 * d), .001), 0.0 if st else .01)
		"stone":
			for n in AXES:
				add.call(n, c + n * p.size / 200.0, func(o, d): o.size = clampf(roundf(p.size + d * 200.0), 10.0, 300.0))
		"gear":
			var q := gear_q(M.v(p.n))
			for n in [q * Vector3.RIGHT, q * Vector3.UP]:
				if M.is_wheel(p):
					add.call(n, c + n * M.gear_r(p), func(o, d): o.rad = clampf(snappedf(p.rad + d, .01), .12, 1.5))
					continue
				add.call(n, c + n * M.gear_r(p), func(o, d): o.teeth = clampf(roundf((M.gear_r(p) + d) / .014 / 2.0) * 2.0, 6.0, 90.0))
	if p.get("rot") != null and M.flat(p):
		var r := M.rot_q(p)
		return out.map(func(h): return {dir = r * h.dir, at = c + r * (h.at - c), fine = h.fine, f = func(o, d):
			h.f.call(o, d)
			# the far side stays where it is
			var e := M.centre(o) - c
			var k := r * e - e
			for n in ["a", "b"]:
				o[n] = M.arr(M.v(o[n]) + k)})
	return out


static func gear_q(n: Vector3) -> Quaternion:
	return Quaternion(Vector3.BACK, n) if n.z > -.999 else Quaternion(Vector3.UP, PI)


# ---------------------------------------------------------------- turning, stretching, copying

static func turn_set(m: M, ids: Array, axis: Vector3, t: float, c: Vector3) -> Array:
	var g := kids(m, ids)
	var r := Quaternion(axis.normalized(), t)
	var to := func(x: Vector3) -> Vector3: return c + r * (x - c)
	var up := absf(axis.y) > .99
	for id in g:
		var p := m.part(id)
		if p.is_empty() or p.k == "pit":
			continue
		if p.k == "beam" or p.k == "log":
			var q := r * M.ax_q(p)
			p.q = [q.x, q.y, q.z, q.w]
			p.a = M.arr(to.call(M.v(p.a)))
			p.b = M.arr(to.call(M.v(p.b)))
		elif p.k == "axle" or up and (p.k == "stairs" or (p.k == "wall" and p.get("rot") == null)):
			p.a = M.arr(to.call(M.v(p.a)))
			p.b = M.arr(to.call(M.v(p.b)))
		elif M.flat(p):
			var o := M.centre(p)
			var d: Vector3 = to.call(o) - o
			p.a = M.arr(M.v(p.a) + d)
			p.b = M.arr(M.v(p.b) + d)
			if p.k != "stairs":
				var q := r * M.rot_q(p)
				if absf(q.w) > .99999:
					p.erase("rot")
				else:
					p.rot = [q.x, q.y, q.z, q.w]
		else:
			var o := M.drum_at(p)
			p.a = M.arr(M.v(p.a) + to.call(o) - o)
			if p.has("n"):
				p.n = M.arr(r * M.v(p.n))
			if up and p.k in ["winch", "lever", "plate"]:
				p.yaw = p.get("yaw", 0.0) + t * signf(axis.y)
	for l in m.links:
		if l.has("nodes"):
			for n in l.nodes:
				if g.has(int(n.p)):
					n.at = M.arr(to.call(M.v(n.at)))
		elif g.has(int(l.p)) or g.has(int(l.q)):
			l.at = M.arr(to.call(M.v(l.at)))
			if l.has("ax") and (g.has(int(l.p)) or not int(l.p)) and (g.has(int(l.q)) or not int(l.q)):
				l.ax = M.arr(r * M.v(l.ax))
	return _dug(m, g.keys())


## stretches a whole selection along one axis, away from its far side. Gears, winches and stones keep their size
static func scale_set(m: M, ids: Array, ax: int, s: float, d: float) -> Array:
	var g := kids(m, ids)
	var box := bounds(m, ids)
	var length := box.size[ax]
	if length < .1:
		return g.keys()
	var k := maxf(.2, (length + d) / length)
	var o := box.position[ax] if s > 0.0 else box.end[ax]
	var f := func(x: float) -> float: return snappedf(o + (x - o) * k, .001)
	var by := {}
	var sets := {}
	for id in g:
		var p := m.part(id)
		if not p.is_empty() and p.k in ["gear", "winch", "pulley", "lever", "plate", "stone"]:
			var h := num(p, "on") if num(p, "on") > 0 else int(id)
			if not sets.has(h):
				sets[h] = []
			sets[h].append(p)
	for q in sets.values():
		var mean := 0.0
		for p in q:
			mean += p.a[ax] / q.size()
		for p in q:
			by[int(p.id)] = f.call(mean) - mean
	for id in g:
		var p := m.part(id)
		if p.is_empty():
			continue
		if by.has(id):
			p.a[ax] += by[id]
			continue
		if ax == 1 and (p.k == "wall" or p.k == "stairs"):
			p.h = snappedf(p.h * k, .001)
		p.a[ax] = f.call(p.a[ax])
		if p.has("b"):
			p.b[ax] = f.call(p.b[ax])
	for l in m.links:
		if l.has("nodes"):
			for n in l.nodes:
				if g.has(int(n.p)):
					n.at[ax] = n.at[ax] + by[int(n.p)] if by.has(int(n.p)) else f.call(n.at[ax])
		elif g.has(int(l.p)) or g.has(int(l.q)):
			l.at[ax] = f.call(l.at[ax])
	return _dug(m, g.keys())


static func copy_set(m: M, ids: Array, d: Vector3) -> Array:
	var g := kids(m, ids)
	for p in m.parts:
		if p.get("leg", false) and g.has(num(p, "on")):
			g[int(p.id)] = true
	var to := {}
	for id in g:
		to[id] = m.next
		m.next += 1
	for id in g:
		var q := m.part(id).duplicate(true)
		q.id = to[id]
		for k in ["on", "shaft"]:
			if q.has(k):
				q[k] = to.get(num(q, k), num(q, k))
		q.erase("m")
		q.a = M.arr(M.v(q.a) + d)
		if q.has("b"):
			q.b = M.arr(M.v(q.b) + d)
		m.parts.append(q)
	for l in m.links.duplicate():
		var c: Dictionary = l.duplicate(true)
		if c.has("nodes"):
			if not c.nodes.all(func(n): return not int(n.p) or to.has(int(n.p))) or not c.nodes.any(func(n): return int(n.p) > 0):
				continue
			for n in c.nodes:
				n.p = to.get(int(n.p), 0)
				n.at = M.arr(M.v(n.at) + d)
		else:
			if (int(l.p) and not to.has(int(l.p))) or (int(l.q) and not to.has(int(l.q))) or not (int(l.p) or int(l.q)):
				continue
			c.p = to.get(int(l.p), 0)
			c.q = to.get(int(l.q), 0)
			c.at = M.arr(M.v(c.at) + d)
		m.links.append(c)
	return to.values()


## straight, equal chains up to whatever is above. Returns how many, 0 if nothing is there
static func hang(m: M, p: Dictionary) -> int:
	var pts := [M.v(p.a)]
	if p.has("b"):
		pts = [M.v(p.a).lerp(M.v(p.b), .22), M.v(p.a).lerp(M.v(p.b), .78)]
	var out := []
	for a: Vector3 in pts:
		var best := {}
		for q in m.parts:
			if q == p or not q.k in ["beam", "log", "platform"]:
				continue
			var far := a + Vector3(0, 12, 0)
			var top := Vector3.ZERO
			if M.flat(q):
				var h := M.shape(q)
				var l: Vector3 = h.q.inverse() * (a - h.c)
				var e: Vector3 = h.q.inverse() * (far - h.c)
				if S.box_d(h.o[0], h.h[0], l + (e - l) * S.seg_box(h.o[0], h.h[0], l, e)) > .2:
					continue
				top = Vector3(a.x, q.a[1] - .16, a.z)
			else:
				var s := M.seg(q)
				var st := S.seg_seg(a, far, s[0], s[1])
				top = s[0] + (s[1] - s[0]) * st.y
				if (a + (far - a) * st.x).distance_to(top) > M.part_r(q) + .35:
					continue
			if top.y > a.y + .4 and (best.is_empty() or top.y < best.at.y):
				best = {p = int(q.id), at = top}
		if best.is_empty():
			return 0
		best.low = a
		out.append(best)
	m.links = m.links.filter(func(l): return not (l.get("hang", false) and int(l.nodes[1].p) == int(p.id)))
	for o in out:
		m.links.append({k = "rope", kind = "Chain", slack = 0, col = "none", hang = true, nodes = [{p = o.p, at = M.arr(o.at)}, {p = int(p.id), at = M.arr(o.low)}]})
	return out.size()


static func pulley_at(at: Vector3, on: Dictionary) -> Vector3:
	var steep := 0.0
	if on.has("b") and not M.flat(on):
		steep = absf(on.b[1] - on.a[1]) / M.v(on.a).distance_to(M.v(on.b))
	var r := M.part_r(on) + .2
	return at + (Vector3((1.0 if at.x >= on.a[0] else -1.0) * r, 0, 0) if steep > .7 else Vector3(0, -.35 if M.flat(on) else -r, 0))


# ---------------------------------------------------------------- gears

static func face_of(n: Vector3) -> String:
	return ["front", "flat", "side"][n.abs().max_axis_index()]


## all gears that share an axle with this one
static func axle(m: M, g: Dictionary) -> Array:
	var id := num(g, "shaft") if num(g, "shaft") > 0 else int(g.id)
	return m.parts.filter(func(x): return x.k == "gear" and (num(x, "shaft") if num(x, "shaft") > 0 else int(x.id)) == id)


## what could hold a gear at this spot
static func gear_host(m: M, c: Vector3) -> Dictionary:
	var on := {}
	var best := 1.3
	for p in m.parts:
		if not p.k in ["beam", "log", "wall", "platform"]:
			continue
		var d := 0.0
		if M.boxy(p):
			var s := M.shape(p)
			d = S.box_d(s.o[0], s.h[0], s.q.inverse() * (c - s.c))
		else:
			var s := M.seg(p)
			d = c.distance_to(s[0] + (s[1] - s[0]) * S.seg_seg(c, c, s[0], s[1]).y) - M.part_r(p)
		if d < best:
			best = d
			on = p
	return on


## where a gear of radius r touches the rim of gear g: in the same plane, or round the corner at a right angle. Nearest first
static func rims(g: Dictionary, n: Vector3, r: float, at: Vector3) -> Array:
	var a := M.v(g.a)
	var na := M.v(g.n)
	var big := M.gear_r(g)
	var c := absf(n.dot(na))
	if c > .95:
		var u := at - a
		u -= na * u.dot(na)
		return [] if u.length() < .02 else [a + u.normalized() * (big + r)]
	if c > .05:
		return []
	var out := []
	for i in [1.0, -1.0]:
		for j in [1.0, -1.0]:
			out.append(a + n * i * big + na * j * r)
	out.sort_custom(func(x, y): return x.distance_to(at) < y.distance_to(at))
	return out


## a gear on a beam, log, wall or platform. hit: the point on its skin, f: which way the skin faces, n: which way the gear faces
static func mount(p: Dictionary, hit: Vector3, f: Vector3, n: Vector3, r: float, eye: Vector3, wide := .1) -> Vector3:
	var gap := .07 + wide * .5
	if absf(f.dot(n)) > .9:
		return hit + n * signf(f.dot(n)) * gap
	if p.has("b") and not M.boxy(p):
		var s := M.seg(p)
		if absf((s[1] - s[0]).normalized().dot(n)) < .7:
			var c: Vector3 = s[0] + (s[1] - s[0]) * S.seg_seg(hit, hit, s[0], s[1]).y
			return c + n * (-1.0 if (eye - hit).dot(n) < 0.0 else 1.0) * (M.part_r(p) + gap)
	return hit + f * (r + .05)


## one more gear on the axle of g, on the side that you look from
static func stack(m: M, g: Dictionary, side: float, wide := .1) -> Vector3:
	var n := M.v(g.n)
	var far := (M.gear_w(g) + wide) * .5 + .04
	while true:
		var c := M.v(g.a) + n * side * far
		if not m.parts.any(func(x): return x.k == "gear" and M.v(x.a).distance_to(c) < (M.gear_w(x) + wide) * .5 - .01):
			return c
		far += .02
	return Vector3.ZERO


## turns a placed gear, and everything on its axle, to face another way. It stays on what holds it
static func reface(m: M, p: Dictionary, face: String, eye: Vector3) -> void:
	if not FACE.has(face) or face_of(M.v(p.n)) == face:
		return
	var n: Vector3 = FACE[face]
	var all := axle(m, p)
	var r: Dictionary = m.part(num(p, "shaft")) if num(p, "shaft") > 0 else p
	if r.is_empty():
		r = p
	var on := m.part(num(r, "on"))
	if on.get("k", "") == "axle": # it faces the way its axle goes
		return
	var n0 := M.v(r.n)
	var ra := M.v(r.a)
	var off := all.map(func(g): return (M.v(g.a) - ra).dot(n0))
	var c := ra
	if not on.is_empty():
		var f := Vector3.UP
		var hit := ra
		if M.boxy(on):
			var s := M.shape(on)
			var l: Vector3 = s.q.inverse() * (ra - s.c)
			f = s.q * S.box_n(s.o[0], s.h[0], l)
			hit = ra - f * S.box_d(s.o[0], s.h[0], l)
		else:
			var s := M.seg(on)
			var q: Vector3 = s[0] + (s[1] - s[0]) * S.seg_seg(ra, ra, s[0], s[1]).y
			f = (ra - q).normalized()
			hit = q + f * M.part_r(on)
		c = mount(on, hit, f, n, M.gear_r(r), eye, M.gear_w(r))
	for i in all.size():
		all[i].a = M.arr(c + n * off[i])
		all[i].n = M.arr(n)


## the ratio between two gears that turn each other, 0 if they do not. Above 1: b turns slower, with more force
static func meshes(a: Dictionary, b: Dictionary) -> float:
	var na := M.v(a.n)
	var nb := M.v(b.n)
	var d := M.v(b.a) - M.v(a.a)
	var ra := M.gear_r(a)
	var rb := M.gear_r(b)
	if a.get("smooth", false) or b.get("smooth", false):
		return 0.0
	if absf(na.dot(nb)) > .9:
		var off := d.dot(na)
		return rb / ra if absf(off) < .12 and absf((d - na * off).length() - ra - rb) < .07 else 0.0
	if absf(na.dot(nb)) < .05 and absf(d.dot(na.cross(nb))) < .09 and absf(absf(d.dot(nb)) - ra) < .09 and absf(absf(d.dot(na)) - rb) < .09:
		return rb / ra
	return 0.0
