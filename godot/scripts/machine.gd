extends RefCounted
## The blueprint (plain data you edit and save, the same format as the browser version) and how it turns into bodies and joints.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")


class Live: ## one part while the machine exists
	var p := {}
	var body: S.Body = null
	var frame: S.Body = null
	var node: Node3D = null
	var node2: Node3D = null
	var host: S.Body = null ## pulleys ride on something
	var loc := Vector3.ZERO
	var used := false
	var dam := 0.0
	var prised := 0.0 ## how far a goblin has got with pulling it off
	var shown_p := Vector3.INF
	var shown_q := Quaternion.IDENTITY


class LiveLink:
	var l := {}
	var j: S.Joint = null
	var r: S.Rope = null
	var a: S.Body = null
	var local := Vector3.ZERO
	var node: Node3D = null


var parts: Array = []
var links: Array = []
var next := 1
var sim: S
var live := {}
var live_links: Array[LiveLink] = []
var made := Callable() ## (Live) called for every new part, so the game can draw it
var lost := Callable() ## (Live)
var parted := Callable() ## (Rope, Body): a rope loses its hold because this body is gone
var _piece := 1000000
var turning: Array = [] ## groups of bodies that turn as one: axles with the gears and wheels on them


# ---------------------------------------------------------------- plain data

static func v(a) -> Vector3:
	return a if a is Vector3 else Vector3(a[0], a[1], a[2])


static func arr(x: Vector3) -> Array:
	return [snappedf(x.x, .001), snappedf(x.y, .001), snappedf(x.z, .001)]


func part(id) -> Dictionary:
	for p in parts:
		if int(p.id) == int(id):
			return p
	return {}


## mine: only what you built, not the camp
func to_text(mine := false) -> String:
	if mine:
		var theirs := {}
		for p in parts:
			if p.get("camp", false):
				theirs[int(p.id)] = true
		if not theirs.is_empty():
			return JSON.stringify({parts = parts.filter(func(p): return not theirs.has(int(p.id))), links = links.filter(func(l): return l.has("nodes") or not theirs.has(int(l.p)) and not theirs.has(int(l.q))), next = next})
	return JSON.stringify({parts = parts, links = links, next = next})


func from_text(s: String) -> bool:
	var d = JSON.parse_string(s)
	if not (d is Dictionary and d.has("parts") and d.has("links")):
		return false
	parts = d.parts
	links = d.links
	next = 1
	for p in parts:
		p.id = int(p.id)
		if not p.get("camp", false):
			next = maxi(next, p.id + 1)
	return true


static func flat(p: Dictionary) -> bool:
	return p.k == "platform" or p.k == "wall" or p.k == "stairs"


static func boxy(p: Dictionary) -> bool:
	return flat(p) or (p.k == "beam" and p.get("t2", p.get("t", 0)) != p.get("t", 0))


static func solid(p: Dictionary) -> bool:
	return p.k in ["beam", "log", "stone", "platform", "wall", "stairs"]


static func gear_r(p: Dictionary) -> float:
	return .34 if p.get("k") == "winch" else p.rad if p.has("rad") else p.teeth * .014


## how thick it is along its axle
static func gear_w(p: Dictionary) -> float:
	return p.get("wide", .1)


static func is_wheel(p: Dictionary) -> bool:
	return p.get("wheel", false)


## which way its axle points. A wheel with a crank always drives forward: to the right, or away from you
static func gear_n(p: Dictionary) -> Vector3:
	var n := v(p.n)
	if not is_wheel(p):
		return n
	var go := n.cross(Vector3.UP)
	return n if (go.x + go.z * .01 > 0.0) != p.get("back", false) else -n


static func turn_q(n: Vector3) -> Quaternion:
	return Quaternion(Vector3.BACK, n) if n.z > -.999 else Quaternion(Vector3.UP, PI)


static func axle_n(p: Dictionary) -> Vector3:
	return (v(p.b) - v(p.a)).normalized()


## does this gear, wheel or other axle sit on the axle and turn with it?
static func on_axle(ax: Dictionary, p: Dictionary) -> bool:
	var n := axle_n(ax)
	var long := v(ax.a).distance_to(v(ax.b))
	if p.k == "axle":
		var s := (v(p.a) - v(ax.a)).dot(n)
		var e := (v(p.b) - v(ax.a)).dot(n)
		var off := v(p.a) - v(ax.a) - n * s
		return absf(axle_n(p).dot(n)) > .995 and off.length() < .05 and maxf(s, e) > -.05 and minf(s, e) < long + .05
	if p.k != "gear" or absf(v(p.n).dot(n)) < .995:
		return false
	var d := v(p.a) - v(ax.a)
	var at := d.dot(n)
	var spare := gear_w(p) * .5 + (.5 if int(p.get("on", 0)) == int(ax.id) else .05)
	return (d - n * at).length() < .05 and at > -spare and at < long + spare


## what an axle turns in: [[part, where]]. An empty part is the ground, for an axle that stands upright
func bearings(ax: Dictionary) -> Array:
	var out := []
	var a := v(ax.a)
	var n := axle_n(ax)
	var long := a.distance_to(v(ax.b))
	for q in parts:
		if q.k in ["beam", "log", "wall", "platform"]:
			var at = touching(ax, q)
			if at != null:
				out.append([q, a + n * clampf((at - a).dot(n), 0.0, long)])
	if absf(n.y) > .8:
		var low := a if a.y < ax.b[1] else v(ax.b)
		if low.y < pit_floor(low) + .08:
			out.append([{}, low])
	return out


static func ax_q(p: Dictionary) -> Quaternion:
	var d := (v(p.b) - v(p.a)).normalized()
	if p.get("q") != null:
		var o := Quaternion(p.q[0], p.q[1], p.q[2], p.q[3])
		return Quaternion((o * Vector3.RIGHT).normalized(), d) * o
	return Quaternion(Vector3.RIGHT, d) if d.x > -.99999 else Quaternion(Vector3.UP, PI)


static func rot_q(p: Dictionary) -> Quaternion:
	var r = p.get("rot")
	return Quaternion(r[0], r[1], r[2], r[3]) if r != null else Quaternion.IDENTITY


static func thick(p: Dictionary) -> float:
	return p.get("th", .16 if p.k == "platform" else .4 if p.mat == "Stone" else .2)


## where a flat or square part is: {c, q, o: [middles], h: [half sizes]}
static func shape(p: Dictionary) -> Dictionary:
	var a := v(p.a)
	var b := v(p.b)
	var c := (a + b) * .5
	if p.k == "beam":
		return {c = c, q = ax_q(p), o = [Vector3.ZERO], h = [Vector3(a.distance_to(b) * .5, p.t / 200.0, p.get("t2", p.t) / 200.0)]}
	var d := b - a
	var length := maxf(.1, Vector2(d.x, d.z).length())
	var yaw := 0.0 if p.k == "platform" else atan2(-d.z, d.x)
	var th := thick(p)
	if p.k == "platform":
		return {c = Vector3(c.x, a.y - th * .5, c.z), q = rot_q(p), o = [Vector3.ZERO], h = [Vector3(maxf(.1, absf(d.x) * .5), th * .5, maxf(.1, absf(d.z) * .5))]}
	if p.k == "wall":
		return {c = Vector3(c.x, a.y + p.h * .5, c.z), q = rot_q(p) * Quaternion(Vector3.UP, yaw), o = [Vector3.ZERO], h = [Vector3(length * .5, p.h * .5, th * .5)]}
	var n := maxi(1, roundi(p.h / .24))
	var o := []
	var h := []
	for i in n:
		var y: float = (i + 1) * p.h / n
		o.append(Vector3(-length * .5 + (i + .5) * length / n, y * .5, 0))
		h.append(Vector3(length / n * .5, y * .5, p.w * .5))
	return {c = Vector3(c.x, a.y, c.z), q = Quaternion(Vector3.UP, yaw), o = o, h = h}


static func part_r(p: Dictionary) -> float:
	match p.k:
		"winch": return .34
		"pit": return .3
		"pulley": return .16
		"stone": return p.size / 200.0
		"gear": return gear_r(p)
		"plate": return .6
		"lever": return .25
	if flat(p):
		return .12
	return minf(p.t, p.get("t2", p.t)) / 200.0


static func seg(p: Dictionary) -> Array:
	var a := v(p.a)
	if p.k == "winch":
		return [a, a + Vector3.UP]
	if p.has("b"):
		return [a, v(p.b)]
	return [a, a + Vector3(0, 1.3, 0)] if p.k == "lever" else [a, a]


static func drum_at(p: Dictionary) -> Vector3:
	return v(p.a) + Vector3(0, .9, 0) if p.k == "winch" else v(p.a)


static func is_drum(p: Dictionary) -> bool:
	return not p.is_empty() and (p.k == "gear" or p.k == "winch")


static func centre(p: Dictionary) -> Vector3:
	if flat(p):
		return shape(p).c + (Vector3(0, p.h * .5, 0) if p.k == "stairs" else Vector3.ZERO)
	return (v(p.a) + v(p.b)) * .5 if p.has("b") else drum_at(p)


static func name_of(p: Dictionary) -> String:
	if p.is_empty():
		return "ground"
	if p.has("name"):
		return p.name
	if p.k in ["beam", "log", "wall", "platform", "axle"]:
		return p.mat.to_lower() + " " + p.k
	return "wheel" if is_wheel(p) else "disc" if p.k == "gear" and p.get("smooth", false) else p.k


static func mass_of(p: Dictionary) -> float:
	if p.has("kg"):
		return p.kg
	match p.k:
		"pit": return 0.0
		"winch": return 60.0
		"pulley": return 5.0
		"stone": return R.MATS.Stone.rho * 4.19 * pow(p.size / 200.0, 3)
		"lever", "plate": return 20.0
	var rho: float = R.MATS[p.mat].rho
	if flat(p):
		var t := 0.0
		for h in shape(p).h:
			t += 8.0 * h.x * h.y * h.z
		return rho * t * (.3 if p.k == "stairs" else .45 if p.k == "platform" and p.mat != "Stone" else 1.0)
	var r := part_r(p)
	if p.k == "gear":
		return maxf(4.0, rho * PI * r * r * (gear_w(p) * (.5 if p.mat != "Stone" else 1.0) if is_wheel(p) else .1))
	var length := v(p.a).distance_to(v(p.b))
	return rho * length * (p.t * p.get("t2", p.t) / 1e4 if p.k == "beam" else PI * r * r)


static func _box_near(sh: Dictionary, a: Vector3, b: Vector3, r: float) -> Dictionary:
	var best := {}
	var iq: Quaternion = sh.q.inverse()
	var la: Vector3 = iq * (a - sh.c)
	var lb: Vector3 = iq * (b - sh.c)
	for k in sh.o.size():
		var x := la + (lb - la) * S.seg_box(sh.o[k], sh.h[k], la, lb)
		var d := S.box_d(sh.o[k], sh.h[k], x)
		if d < r + .07 and (best.is_empty() or d - r < best.d):
			best = {d = d - r, at = sh.q * (x - S.box_n(sh.o[k], sh.h[k], x) * maxf(0.0, d)) + sh.c}
	return best


## the spot where two parts touch, or null
static func touching(p: Dictionary, q: Dictionary) -> Variant:
	if p.is_empty() or q.is_empty():
		return null
	if boxy(p) or boxy(q):
		var best := {}
		if boxy(p) and boxy(q):
			for k in 2:
				var x := shape(p if k == 0 else q)
				var y := shape(q if k == 0 else p)
				for i in y.o.size():
					var c := []
					for n in 8:
						c.append(y.q * (y.o[i] + y.h[i] * Vector3(1 if n & 4 else -1, 1 if n & 2 else -1, 1 if n & 1 else -1)) + y.c)
					for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
						var t := _box_near(x, c[e[0]], c[e[1]], 0.0)
						if not t.is_empty() and (best.is_empty() or t.d < best.d):
							best = t
		else:
			var x := p if boxy(p) else q
			var y := q if boxy(p) else p
			var s := seg(y)
			best = _box_near(shape(x), s[0], s[1], part_r(y))
		return null if best.is_empty() else best.at
	var a := seg(p)
	var b := seg(q)
	var st := S.seg_seg(a[0], a[1], b[0], b[1])
	var x: Vector3 = a[0] + (a[1] - a[0]) * st.x
	var y: Vector3 = b[0] + (b[1] - b[0]) * st.y
	return (x + y) * .5 if x.distance_to(y) < part_r(p) + part_r(q) + .04 else null


# ---------------------------------------------------------------- editing

func pit_floor(x: Vector3) -> float:
	for p in parts:
		if p.k == "pit":
			var a := v(p.a)
			var b := v(p.b)
			if x.x > minf(a.x, b.x) and x.x < maxf(a.x, b.x) and x.z > minf(a.z, b.z) and x.z < maxf(a.z, b.z):
				return -p.depth
	return 0.0


func is_dug(p: Dictionary) -> bool:
	if p.k == "stairs":
		return true
	if not p.get("dig", false):
		return false
	if p.k == "wall":
		return p.a[1] <= .06
	if p.k == "beam" or p.k == "log":
		return p.a[1] <= pit_floor(v(p.a)) + .06 or p.b[1] <= pit_floor(v(p.b)) + .06
	return false


func linked(a, b) -> bool:
	for l in links:
		if not l.has("nodes") and ((int(l.p) == int(a) and int(l.q) == int(b)) or (int(l.p) == int(b) and int(l.q) == int(a))):
			return true
	return false


func auto_nail(p: Dictionary) -> void:
	if not solid(p):
		return
	for q in parts:
		if q == p or not solid(q) or linked(p.id, q.id) or (p.get("dug", false) and q.get("dug", false)):
			continue
		var at = touching(p, q)
		if at != null:
			links.append({k = "nail", p = p.id, q = q.id, at = arr(at), col = "none"})


func add_part(o: Dictionary, nail := true, mirror := false) -> Dictionary:
	var p := o.duplicate(true)
	p.id = next
	next += 1
	p.dug = is_dug(p)
	parts.append(p)
	if nail:
		auto_nail(p)
	# the same part once more on the other side of the middle line
	if mirror and (solid(p) or p.k == "axle") and (absf(p.a[2]) > .05 or (p.has("b") and absf(p.b[2]) > .05)):
		var far: Array = p.b if p.has("b") else p.a
		if v(p.a).distance_to(flip(far)) < .05 and p.has("b") or (p.k == "platform" and absf(p.a[2] + p.b[2]) < .05):
			return p
		var q := o.duplicate(true)
		q.a = arr(flip(p.a))
		if q.has("b"):
			q.b = arr(flip(p.b))
		q = add_part(q, nail)
		q.m = p.id
		p.m = q.id
	return p


static func flip(a) -> Vector3:
	return v(a) * Vector3(1, 1, -1)


func remove_part(id) -> void:
	var g := {int(id): true}
	for n in 4:
		for p in parts:
			if g.has(int(p.get("on", -1))) or g.has(int(p.get("shaft", -1))):
				g[int(p.id)] = true
	parts = parts.filter(func(p): return not g.has(int(p.id)))
	links = links.filter(func(l):
		if l.has("nodes"):
			return not l.nodes.any(func(n): return g.has(int(n.p)))
		return not g.has(int(l.p)) and not g.has(int(l.q)))


# ---------------------------------------------------------------- strength

static func section(p: Dictionary) -> Vector2:
	if flat(p):
		return Vector2(.4 if p.k == "stairs" else thick(p), .8)
	if p.k == "log":
		return Vector2(p.t, p.t) * .0086
	if p.k == "beam":
		return Vector2(p.t, p.get("t2", p.t)) * .01
	return Vector2(.3, .3)


## [pull in N, twist in Nm] a nailed joint holds
static func joint_of(p: Dictionary) -> Vector2:
	var s := section(p)
	var m: Dictionary = R.MATS[p.mat]
	var lo := minf(s.x, s.y)
	return Vector2(m.shear * s.x * s.y * .35, m.bend * maxf(s.x, s.y) * lo * lo / 6.0 * .4 * (.6 if flat(p) else 1.0))


func _bend_of(p: Dictionary, b: S.Body, length: float, fix: int) -> void:
	if not (p.k in ["beam", "log", "platform"]) or length < .7:
		return
	var s: float = R.MATS[p.mat].bend
	if p.k == "platform":
		var h := b.bh[0]
		var th := h.y * 2.0
		var ax := 0 if h.x >= h.z else 2
		var w := 2.0 * (h.z if ax == 0 else h.x)
		sim.track(b, ax, 2.0 * (h.x if ax == 0 else h.z), [[2 if ax == 0 else 0, w * th * th / 6.0], [1, th * w * w / 6.0]], s * (.12 if p.mat == "Stone" else .08))
	elif p.k == "log":
		var c: float = PI * pow(p.t / 100.0, 3) / 32.0
		sim.track(b, 0, length, [[1, c], [2, c]], s * .75, fix)
	else:
		var t: float = p.t / 100.0
		var w: float = p.get("t2", p.t) / 100.0
		sim.track(b, 0, length, [[2, w * t * t / 6.0], [1, t * w * w / 6.0]], s * .75, fix)


static func box_inertia(m: float, h: Vector3) -> Vector3:
	return Vector3(h.y * h.y + h.z * h.z, h.x * h.x + h.z * h.z, h.x * h.x + h.y * h.y) * (m / 3.0)


func _weigh(p: Dictionary, b: S.Body, length: float) -> void:
	var m := mass_of(p)
	if b.bo.size() > 0 and p.k != "gear":
		b.set_mass(m, box_inertia(m, b.bh[0]))
		return
	var r := part_r(p)
	match p.k:
		"stone": b.set_mass(m, Vector3.ONE * (.4 * m * r * r))
		"axle": b.set_mass(m, Vector3(m * length * length / 12.0, m * length * length / 12.0, .5 * m * r * r))
		"gear": b.set_mass(m, Vector3(m * (3.0 * r * r + .01) / 12.0 + .05, m * (3.0 * r * r + .01) / 12.0 + .05, m * r * r * .5 + .05))
		_:
			var i := m * (3.0 * r * r + length * length) / 12.0
			b.set_mass(m, Vector3(.5 * m * r * r * (1.33 if p.k == "beam" else 1.0), i, i))


func dug_end(p: Dictionary) -> int:
	return 1 if p.b[1] - pit_floor(v(p.b)) <= .06 and p.a[1] - pit_floor(v(p.a)) > .06 else -1


## a beam, log or board of a given length, in its own frame
func _body_for(p: Dictionary, length: float) -> S.Body:
	var b := S.Body.new()
	b.pt = p
	if boxy(p):
		b.bo = PackedVector3Array([Vector3.ZERO])
		b.bh = PackedVector3Array([p.half if p.k == "platform" else Vector3(length * .5, p.t / 200.0, p.get("t2", p.t) / 200.0)])
		b.walk = p.k == "platform"
	else:
		var r := part_r(p)
		var h := maxf(0.0, length * .5 - r)
		b.ca = PackedVector3Array([Vector3(-h, 0, 0)])
		b.cb = PackedVector3Array([Vector3(h, 0, 0)])
		b.cr = PackedFloat32Array([r])
	return b


## something loose: a stone, a log, a splinter, a weapon
func loose(p: Dictionary, at: Vector3, q := Quaternion.IDENTITY) -> S.Body:
	var length := v(p.a).distance_to(v(p.b)) if p.has("b") else 0.0
	var b: S.Body
	if p.has("box"):
		b = S.Body.new()
		b.pt = p
		b.bo = PackedVector3Array([Vector3.ZERO])
		b.bh = PackedVector3Array([p.box])
	elif p.has("b"):
		b = _body_for(p, length)
	else:
		b = S.Body.new()
		b.pt = p
		b.ca = PackedVector3Array([Vector3.ZERO])
		b.cb = b.ca
		b.cr = PackedFloat32Array([part_r(p)])
	_piece += 1
	p.id = _piece
	b.p = at
	b.q = q
	_weigh(p, b, length)
	sim.add(b)
	b.damp = 1.6
	_live(p, b)
	return b


func _live(p: Dictionary, b: S.Body) -> Live:
	var l := Live.new()
	l.p = p
	l.body = b
	live[int(p.id)] = l
	if made.is_valid():
		made.call(l)
	return l


# ---------------------------------------------------------------- blueprint to physics

func body_of(id) -> S.Body:
	var l: Live = live.get(int(id))
	if l and l.p.k == "pulley":
		l = live.get(int(l.p.on))
	return l.body if l and l.body else sim.ground


func compile(s: S) -> void:
	sim = s
	sim.clear()
	live = {}
	live_links.clear()
	turning.clear()
	for p in parts:
		if p.k == "pit":
			var a := v(p.a)
			var b := v(p.b)
			sim.pits.append({x0 = minf(a.x, b.x), x1 = maxf(a.x, b.x), z0 = minf(a.z, b.z), z1 = maxf(a.z, b.z), d = p.depth})
	for p in parts:
		var dug: bool = p.get("dug", false)
		if p.k in ["pit", "pulley", "lever", "plate"]:
			_live(p, null)
			continue
		var b := S.Body.new()
		b.pt = p
		if p.k == "winch":
			var yq := Quaternion(Vector3.UP, p.get("yaw", 0.0))
			var fr := S.Body.new()
			fr.pt = p
			fr.p = drum_at(p)
			fr.q = yq
			fr.ca = PackedVector3Array([Vector3(0, -.6, 0)])
			fr.cb = PackedVector3Array([Vector3.ZERO])
			fr.cr = PackedFloat32Array([.4])
			sim.add(fr)
			b.p = fr.p
			b.q = yq
			b.ghost = true
			b.crank = true
			b.ratio = p.power
			b.sense = 1
			b.par = fr
			b.set_mass(50.0, Vector3(2, 2, 2))
			sim.add(b)
			sim.joint("hinge", fr, b, fr.p, yq * Vector3.BACK)
			_live(p, b).frame = fr
			continue
		var length := v(p.a).distance_to(v(p.b)) if p.has("b") else 0.0
		if boxy(p):
			var sh := shape(p)
			b.p = sh.c
			b.q = sh.q
			b.bo = PackedVector3Array(sh.o)
			b.bh = PackedVector3Array(sh.h)
			b.walk = p.k != "wall" and p.k != "beam"
		elif p.k == "gear":
			var r := gear_r(p)
			b.p = v(p.a)
			var n := gear_n(p)
			b.q = turn_q(n)
			if is_wheel(p): # round all the way: it rolls over ground, floors and bodies
				b.ca = PackedVector3Array([Vector3.ZERO])
				b.cb = b.ca
				b.cr = PackedFloat32Array([minf(gear_w(p) * .5, r * .4)])
				b.damp = .22 # the axle rubs
			else:
				b.bo = PackedVector3Array([Vector3.ZERO])
				b.bh = PackedVector3Array([Vector3(r * .76, r * .76, .05)])
			b.ghost = true
			b.disc = r
			b.crank = p.get("crank", false)
		elif p.k == "axle": # it lies along z, like the axis of a gear
			var half := maxf(0.0, length * .5 - part_r(p))
			b.p = (v(p.a) + v(p.b)) * .5
			b.q = turn_q(axle_n(p))
			b.ca = PackedVector3Array([Vector3(0, 0, -half)])
			b.cb = PackedVector3Array([Vector3(0, 0, half)])
			b.cr = PackedFloat32Array([part_r(p)])
			b.damp = .22
			b.ghost = true
		elif p.has("b"):
			b = _body_for(p, length)
			b.p = (v(p.a) + v(p.b)) * .5
			b.q = ax_q(p)
		else:
			b.p = v(p.a)
			b.ca = PackedVector3Array([Vector3.ZERO])
			b.cb = b.ca
			b.cr = PackedFloat32Array([part_r(p)])
		sim.add(b)
		_bend_of(p, b, 2.0 * maxf(b.bh[0].x, b.bh[0].z) if p.k == "platform" else length, dug_end(p) if dug else 0)
		if not dug:
			_weigh(p, b, length)
		_live(p, b)
	for l in live.values():
		if l.p.k == "pulley":
			l.host = body_of(l.p.id)
			l.loc = l.host.to_l(v(l.p.a))
	_gears()
	for l in links:
		_link(l)
	_groups()
	var sol := parts.filter(solid)
	for i in sol.size():
		for j in range(i + 1, sol.size()):
			if sol[i].get("camp", false) and sol[j].get("camp", false) and (absf(sol[i].a[0] - sol[j].a[0]) > 6.0 or absf(sol[i].a[2] - sol[j].a[2]) > 6.0 or sol[i].dug and sol[j].dug):
				continue
			if touching(sol[i], sol[j]) != null:
				sim.pass_through(body_of(sol[i].id), body_of(sol[j].id))


func _gears() -> void:
	_axles()
	var gs := []
	for p in parts:
		if p.k == "gear" and not part(p.get("on", 0)).is_empty():
			var g := body_of(p.id)
			var on := body_of(p.on)
			if part(p.on).k != "axle" or not on_axle(part(p.on), p): # one on an axle already hangs on it
				g.par = on
				g.rel0i = (on.q.inverse() * g.q).inverse()
				_turns_on(on, g, v(p.a), gear_n(p), p, part(p.on))
			if not p.get("smooth", false):
				gs.append(p)
	for i in gs.size():
		for k in range(i + 1, gs.size()):
			var a: Dictionary = gs[i]
			var b: Dictionary = gs[k]
			if int(a.get("shaft", a.id)) == int(b.get("shaft", b.id)):
				continue
			var na := v(a.n)
			var nb := v(b.n)
			var d := v(b.a) - v(a.a)
			var s := na.dot(nb)
			if absf(s) < .05: # round the corner
				var x := d.dot(nb)
				var y := d.dot(na)
				if absf(d.dot(na.cross(nb))) < .09 and absf(absf(x) - gear_r(a)) < .09 and absf(absf(y) - gear_r(b)) < .09:
					_mesh(a, b, gear_r(a), gear_r(b), -signf(x * y))
				continue
			var off := d.dot(na)
			if absf(s) > .9 and absf(off) < .12 and absf((d - na * off).length() - gear_r(a) - gear_r(b)) < .07:
				_mesh(a, b, gear_r(a), gear_r(b), signf(s))
	var all := parts.filter(func(p): return p.k == "gear")
	for p in all:
		if p.has("shaft") and body_of(p.shaft).par and body_of(p.id).par:
			_mesh(part(p.shaft), p, 1.0, 1.0, -signf(gear_n(part(p.shaft)).dot(gear_n(p))))
		if p.get("crank", false):
			body_of(p.id).sense = 1
	_regroup()
	for n in all.size() + turning.size():
		for m in sim.meshes:
			if m.a.sense and not m.b.sense:
				m.b.sense = int(-m.s * m.a.sense)
			if m.b.sense and not m.a.sense:
				m.a.sense = int(-m.s * m.b.sense)


func _turns_on(on: S.Body, b: S.Body, at: Vector3, n: Vector3, p: Dictionary, host: Dictionary) -> void:
	var j := sim.joint("hinge", on, b, at, n)
	j.fmax = 160000.0 if p.mat == "Iron" else 60000.0
	j.mmax = 30000.0 if p.mat == "Iron" else 9000.0
	j.names = [p, host]


## every axle turns in what it touches, and takes along the gears and wheels that sit on it
func _axles() -> void:
	var all := parts.filter(func(p): return p.k == "axle")
	for i in all.size():
		var p: Dictionary = all[i]
		var b := body_of(p.id)
		var n := axle_n(p)
		for x in bearings(p):
			_turns_on(body_of(x[0].get("id", 0)), b, x[1], n, p, x[0])
		var has := [b]
		for q in parts.filter(func(x): return x.k == "gear") + all.slice(i + 1):
			if not on_axle(p, q):
				continue
			var c := body_of(q.id)
			var at := v(p.a) + n * clampf((v(q.a) - v(p.a)).dot(n), 0.0, v(p.a).distance_to(v(p.b)))
			var qn := axle_n(q) if q.k == "axle" else gear_n(q)
			_turns_on(b, c, at, n, q, p)
			_mesh(p, q, 1.0, 1.0, -signf(qn.dot(n)))
			has.append(c)
		for o in turning.duplicate(): # two axles in one line are one group
			if o.any(func(x): return has.has(x)):
				has += o.filter(func(x): return not has.has(x))
				turning.erase(o)
		turning.append(has)


## works out again what holds every axle. Whatever lost its last bearing falls, with everything that is stuck on it
func _regroup() -> void:
	var was := turning
	turning = []
	for all in was:
		var left: Array = all.filter(func(b): return not b.gone)
		while not left.is_empty():
			var one := [left.pop_back()]
			var held := []
			var inner := []
			var i := 0
			while i < one.size():
				for j in sim.joints:
					if j.dead or j.kind == "stab" or (j.a != one[i] and j.b != one[i]):
						continue
					var o: S.Body = j.b if j.a == one[i] else j.a
					if all.has(o):
						if not inner.has(j):
							inner.append(j)
						if not one.has(o):
							one.append(o)
							left.erase(o)
					elif j.kind == "hinge" and not held.has(o):
						held.append(o)
				i += 1
			# what came off no longer turns along
			sim.meshes = sim.meshes.filter(func(x): return x.ra != 1.0 or x.rb != 1.0 or one.has(x.a) == one.has(x.b) or not (all.has(x.a) and all.has(x.b)))
			for b in one:
				if held.is_empty():
					_free(b)
				elif not held.has(b.par):
					_measure_from(b, held[0])
			if held.is_empty():
				for j in inner:
					j.rel = j.a.q.inverse() * j.b.q
					j.kind = "nail"
			if one.size() > 1:
				turning.append(one)


## how far something has turned is counted against what holds it. When that changes, the count goes on
func _measure_from(b: S.Body, on: S.Body) -> void:
	b.par = on
	b.rel0i = Quaternion(Vector3.BACK, b.th) * (on.q.inverse() * b.q).inverse()


func _mesh(a: Dictionary, b: Dictionary, ra: float, rb: float, s: float) -> void:
	var m := S.Mesh_.new()
	m.a = body_of(a.id)
	m.b = body_of(b.id)
	m.ra = ra
	m.rb = rb
	m.s = s
	sim.meshes.append(m)


func _link(l: Dictionary) -> void:
	var o := LiveLink.new()
	o.l = l
	live_links.append(o)
	if l.has("nodes"):
		var r := S.Rope.new()
		o.r = r
		r.link = l
		for i in l.nodes.size():
			var b := body_of(l.nodes[i].p)
			var q := part(l.nodes[i].p)
			var drum: bool = is_drum(q) and l.k == "rope" and (i == 0 or i == l.nodes.size() - 1)
			r.bodies.append(b)
			r.locals.append(Vector3.ZERO if drum else b.to_l(v(l.nodes[i].at)))
			r.drums.append((b.sense if b.sense else 1) if drum else 0)
		var length := rope_len(r)
		if l.k == "spring":
			r.kind = "spring"
			r.length = length * l.rest / 100.0
			r.k = l.power * 1000.0
			r.most = l.power * 3000.0 + 20000.0
		else:
			r.kind = l.get("kind", "Rope")
			r.length = length * (1.0 + l.get("slack", 0) / 100.0)
			r.give = 2e-6 if r.kind == "Chain" else 5e-6
			r.most = R.ROPES[r.kind].max
		sim.ropes.append(r)
		return
	var a := body_of(l.p)
	var b := body_of(l.q)
	o.a = a
	o.local = a.to_l(v(l.at))
	if a.im == 0.0 and b.im == 0.0 and l.k == "nail":
		return
	var f := 1.5e6
	var m := 1.5e6
	for p in [part(l.p), part(l.q)]:
		if not p.is_empty() and p.has("mat"):
			var s := joint_of(p)
			f = minf(f, s.x)
			m = minf(m, s.y)
	if l.k == "hinge" and (a == sim.ground or b == sim.ground):
		(b if a == sim.ground else a).door = true
	var j := sim.joint("nail" if l.k == "lock" else l.k, a, b, v(l.at), v(l.ax) if l.has("ax") else Vector3.ZERO)
	j.fmax = f * (1.0 if l.k == "nail" else 3.0)
	j.mmax = m * (1.0 if l.k == "nail" else 5.0)
	j.names = [part(l.p), part(l.q)]
	j.link = l
	if l.k != "hinge":
		j.give = 1e-7
		j.bend = .015 / m
	o.j = j


static func rope_len(r: S.Rope) -> float:
	var t := 0.0
	for i in range(1, r.bodies.size()):
		t += r.bodies[i - 1].to_w(r.locals[i - 1]).distance_to(r.bodies[i].to_w(r.locals[i]))
	return t


## parts that are fastened together form one group, gears of a group do not hit it
func _groups() -> void:
	var up := {}
	var find := func(b: S.Body) -> S.Body:
		while up.has(b) and up[b] != b:
			b = up[b]
		return b
	for j in sim.joints:
		if j.a != sim.ground and j.b != sim.ground:
			up[find.call(j.a)] = find.call(j.b)
	for l in links:
		if not l.has("nodes"):
			var a := body_of(l.p)
			var b := body_of(l.q)
			if a != sim.ground and b != sim.ground:
				up[find.call(a)] = find.call(b)
	for b in sim.bodies:
		b.grp = find.call(b).id


# ---------------------------------------------------------------- using it

func release(col: String) -> int:
	var n := 0
	if col == "none":
		return 0
	for o in live_links:
		if o.l.get("col", "none") != col:
			continue
		if o.r and not o.r.open:
			o.r.open = true
			n += 1
		elif o.j and not o.j.dead:
			o.j.dead = true
			n += 1
	return n


## hooks an opened rope back on, so it can be wound again
func rehook() -> void:
	for o in live_links:
		var r := o.r
		if not r or not r.open or r.dead:
			continue
		var wound := false
		var length := rope_len(r)
		for i in r.bodies.size():
			if r.drums[i]:
				wound = true
				length += r.drums[i] * S.DRUM * S.theta(r.bodies[i])
		if wound:
			r.length = length
			r.open = false
			r.soft = 2.2
			r.f = 0.0


## pull at the rope of every winding gear, once the gears have done their work: [{r, drum, load, force}]
func winds() -> Array:
	var f := {}
	for b in sim.bodies:
		if b.crank:
			f[b] = sim.hand * S.HANDLE * b.ratio
	for n in 20:
		for m in sim.meshes:
			if f.has(m.a) and not f.has(m.b):
				f[m.b] = f[m.a] * m.rb / m.ra
			if f.has(m.b) and not f.has(m.a):
				f[m.a] = f[m.b] * m.ra / m.rb
	var out := []
	for r in sim.ropes:
		for i in r.bodies.size():
			if r.drums[i]:
				out.append({r = r, drum = r.bodies[i], load = r.bodies[-1 if i == 0 else 0], force = f.get(r.bodies[i], 0.0) / S.DRUM})
	return out


## the part becomes two, everything fastened to it stays with the half it was on
func snap(b: S.Body, s: float) -> bool:
	var p := b.pt
	var l: Live = live.get(int(p.get("id", -1)))
	if not l or not b.bend or live.size() > 220:
		return false
	var ax := b.bx
	var length := b.bl
	s = clampf(s, -length * .5 + .3, length * .5 - .3)
	var sd := randf() * 999.0
	var made_: Array[S.Body] = []
	var offs := []
	sim.drop_keep(b)
	for side in 2:
		var ln := length * .5 - s if side else s + length * .5
		var o := Vector3.ZERO
		o[ax] = s + ln * .5 if side else -length * .5 + ln * .5
		var np := p.duplicate()
		_piece += 1
		np.id = _piece
		np.was = p.id
		np.erase("q")
		np.erase("rot")
		var old: Dictionary = p.get("brk", {})
		np.brk = {ax = ax, lo = sd if side else old.get("lo"), hi = old.get("hi") if side else sd}
		if p.k == "platform":
			var h := b.bh[0]
			h[ax] = ln * .5
			np.half = h
			np.a = [-h.x, 0, -h.z]
			np.b = [h.x, 0, h.z]
			np.th = h.y * 2.0
		else:
			np.a = [0, 0, 0]
			np.b = [ln, 0, 0]
			if p.k == "log" and side == 0:
				np.sharp = 30
		var nb := _body_for(np, ln)
		nb.p = b.to_w(o)
		nb.q = b.q
		nb.v = b.vel_at(nb.p - b.p) if b.im != 0.0 else Vector3.ZERO
		nb.w = b.w
		var fixed: bool = b.im == 0.0 and (side == 1 if b.bfix > 0 else side == 0)
		np.dug = fixed
		if not fixed:
			_weigh(np, nb, ln)
		sim.add(nb)
		_bend_of(np, nb, ln, b.bfix if fixed else 0)
		nb.bsig *= 12.0
		nb.damp = 1.1
		nb.shy = sim.time + .2
		made_.append(nb)
		offs.append(o)
		_live(np, nb)
	for j in sim.joints:
		if j.dead:
			continue
		if j.a == b:
			var n := 1 if j.la[ax] > s else 0
			j.la -= offs[n]
			j.a = made_[n]
			_loosen(j)
		if j.b == b:
			var n := 1 if j.lb[ax] > s else 0
			j.lb -= offs[n]
			j.b = made_[n]
			_loosen(j)
		if made_.has(j.a) or made_.has(j.b):
			sim.pass_through(j.a, j.b)
	for r in sim.ropes:
		for i in r.bodies.size():
			if r.bodies[i] == b:
				var n := 1 if r.locals[i][ax] > s else 0
				r.locals[i] -= offs[n]
				r.bodies[i] = made_[n]
	for k in live_links:
		if k.a == b:
			var n := 1 if k.local[ax] > s else 0
			k.local -= offs[n]
			k.a = made_[n]
	for k in live.values():
		if k.host == b:
			var n := 1 if k.loc[ax] > s else 0
			k.loc -= offs[n]
			k.host = made_[n]
		if k.body and k.body.par == b and not turning.any(func(x): return x.has(k.body)):
			k.body.par = made_[1 if b.to_l(k.body.p)[ax] > s else 0]
	for o in sim.bodies:
		if o != b and sim.ignore.has(S.key(o, b)):
			for n in made_:
				if n != o and not sim.ignore.has(S.key(o, n)):
					sim.let_part(o, n)
	sim.let_part(made_[0], made_[1])
	if not turning.is_empty():
		_regroup()
	_gone(l)
	return true


## nails next to a break bend: they hold on, but no longer keep things straight
func _loosen(j: S.Joint) -> void:
	if j.kind == "nail":
		j.kind = "ball"
		j.lim = 1.75
		j.fmax *= 1.6
		j.bent = true


## a gear or wheel whose axle broke: from now on it is a loose thing that rolls where it likes
func come_off(b: S.Body) -> void:
	if turning.any(func(x): return x.has(b)):
		_regroup()
	else:
		_free(b)


func _free(b: S.Body) -> void:
	b.par = null
	b.crank = false
	b.drive = false
	b.ghost = false
	b.grp = -1
	b.rare = true
	sim.meshes = sim.meshes.filter(func(x): return x.a != b and x.b != b)


func _gone(l: Live) -> void:
	live.erase(int(l.p.id))
	if lost.is_valid():
		lost.call(l)


## how many joules it takes to break something
static func need_j(p: Dictionary) -> float:
	if p.is_empty():
		return 0.0
	if R.ARMJ.has(p.k):
		return R.ARMJ[p.k]
	var f: float = R.TOUGH.get(p.get("mat", "Oak"), 1.0)
	match p.k:
		"beam", "log", "axle":
			var a: float = p.t / 100.0
			var b: float = (p.t * .79 if p.k == "log" else p.get("t2", p.t)) / 100.0
			return 1e5 * a * b * sqrt(minf(a, b) / .1) * f
		"platform": return 3e4 * thick(p) * f
		"wall": return 4e4 * thick(p) * f
		"stairs": return 5200.0 * f
		"gear": return 1700.0 * gear_r(p) / .336 * f * (gear_w(p) / .1 if is_wheel(p) else 1.0)
		"winch": return 4200.0
		"pulley": return 520.0
		"lever": return 420.0
		"plate": return 2600.0
		"stone": return 66.0 * mass_of(p) + 40.0
		"shard": return 260.0 * f
	return 0.0


## an axe is made for wood, flesh is soft
static func tool_k(by: Dictionary, on: Dictionary) -> float:
	if by.is_empty():
		return .5
	var wood: bool = on.get("mat", "") in ["Pine", "Oak", "Ironwood"] or on.k in ["winch", "lever", "pulley", "plate"]
	match by.k:
		"axe": return 3.2 if wood else .5
		"sword": return 1.3 if wood else .35
		"knife": return .6 if wood else .15
		"mace": return 1.7
		"hammer", "crowbar": return 1.5
		"spear": return .7
		"stick": return .5
		"limb", "fist", "gore": return .3
	return 1.25 if by.k == "stone" or by.get("mat", "") in ["Stone", "Iron"] else .85


## damage adds up. Returns "" (nothing), "hurt" or "broke"
func harm(l: Live, e: float, pt: Vector3, dir: Vector3, by: Dictionary) -> String:
	var need := need_j(l.p)
	if need <= 0.0 or not live.has(int(l.p.id)):
		return ""
	var f := e * tool_k(by, l.p) / need
	if f < .025:
		return ""
	l.dam += f
	if l.dam < 1.0:
		return "hurt"
	var b := l.body
	if b and b.bend and b.bl > .7 and snap(b, b.to_l(pt)[b.bx]):
		# the blow goes on into both halves
		for x in sim.bodies.slice(-2):
			if x.im > 0.0:
				sim.vpush(x, pt - x.p, dir * minf(x.m * 5.0, sqrt(2.0 * e * minf(x.m, 30.0)) * .5))
		return "broke"
	shatter(l, pt, dir, e)
	return "broke"


## the part is gone, pieces of it fly. Whatever hung on it loses its hold
func shatter(l: Live, _pt: Vector3, dir: Vector3, e: float, ash := false) -> void:
	var p := l.p
	var b := l.body
	var at := b.p if b else v(p.a)
	var q := b.q if b else Quaternion.IDENTITY
	if p.k == "axle": # splinters lie along x
		q *= Quaternion(Vector3.UP, PI / 2)
	var m := maxf(2.0, mass_of(p))
	var vel := b.v if b and b.im != 0.0 else Vector3.ZERO
	var cut: Array[S.Rope] = []
	for r in sim.ropes:
		if r.dead:
			continue
		if (b and r.bodies.has(b)) or (l.frame and r.bodies.has(l.frame)):
			r.dead = true
		if p.k == "pulley":
			for i in r.bodies.size():
				if r.bodies[i].to_w(r.locals[i]).distance_to(l.host.to_w(l.loc)) < .2:
					r.dead = true
		if r.dead:
			cut.append(r)
	for r in cut:
		if parted.is_valid():
			parted.call(r, b)
	if p.k == "pulley":
		at = l.host.to_w(l.loc)
	if b:
		for j in sim.joints:
			if j.a == b or j.b == b or (l.frame and (j.a == l.frame or j.b == l.frame)):
				j.dead = true
		if not turning.is_empty():
			b.gone = true
			_regroup()
		for o in sim.bodies:
			if o.par == b:
				come_off(o)
		sim.meshes = sim.meshes.filter(func(x): return x.a != b and x.b != b and x.a.par and x.b.par)
		for k in live.values():
			if k.host == b:
				_gone(k)
		sim.drop(b)
		if l.frame:
			sim.drop(l.frame)
	_gone(l)
	var kick := minf(9.0, sqrt(2.0 * e / m) * .6)
	var mt: String = p.get("mat", "Stone" if p.k == "stone" else "Oak")
	if ash or p.k == "shard" or live.size() > 240:
		return
	if R.ARMJ.has(p.k):
		# a weapon breaks in two, and both pieces are still there
		var two := R.halves(p)
		for i in 2:
			var h: Dictionary = two[i]
			if h.is_empty():
				continue
			var far: float = (p.b[0] - h.b[0]) * (.5 if i else -.5)
			var x := loose(h, at + q * Vector3(far, 0, 0), q)
			x.shy = sim.time + .25
			x.v = vel * .5 + dir * kick * randf_range(.2, .6) + Vector3(0, randf() * 2.0, 0)
			x.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 14.0
		return
	# at: where in the part, box: half sizes of a splinter, size: of a piece of stone
	var out := func(o: Vector3, box: Vector3, kg: float, size := 0.0, spin := randf() * TAU):
		if live.size() > 240:
			return
		var x := {k = "stone", size = size}
		if size == 0.0:
			x = {k = "shard", name = "broken " + name_of(p), mat = mt, t = maxf(3.0, minf(box.y, box.z) * 200.0), box = box, kg = maxf(.2, kg), brk = {ax = 0, lo = null, hi = randf() * 99.0}, was = p.id}
		var b2 := loose(x, at + q * o, q * Quaternion(Vector3.BACK, spin if size == 0.0 else 0.0))
		b2.p.y = maxf(b2.p.y, .08 + sim.ground_at(b2.p.x, b2.p.z))
		b2.damp = .6
		b2.shy = sim.time + .25
		b2.v = vel + dir * kick * (.5 + randf() * .7) + Vector3(randf() - .5, randf(), randf() - .5) * 2.4
		b2.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 9.0
	if p.k == "gear":
		# wedges, like a cake
		var r := gear_r(p)
		var n := 3 if r < .16 else 5 if r < .45 else 7
		for i in n:
			var a := i * TAU / n
			out.call(Vector3(cos(a), sin(a), 0) * r * .5, Vector3(r * .47, r * .27, .045), m / n, 0.0, a)
	elif p.k == "stone":
		if p.size > 26:
			var n := 6 if p.size > 70 else 4
			for i in n:
				var a := i * TAU / n
				var r: float = p.size / 400.0
				out.call(Vector3(cos(a) * r, (randf() - .5) * r, sin(a) * r), Vector3.ZERO, 0.0, p.size * randf_range(.42, .58))
	elif b and b.bo.size() > 0:
		# planks or blocks, side by side
		var h := b.bh[0]
		if p.k == "stairs":
			h = Vector3(v(p.a).distance_to(v(p.b)) * .5, p.h * .35, p.w * .5)
		var ax := 0 if h.x >= h.z else 2
		var n := clampi(roundi(h[ax] * 2.0 / .32), 3, 9)
		var tall := h.y > .9 or mt == "Stone"
		for i in n:
			for k in 2 if tall else 1:
				var o := Vector3(0, h.y if p.k == "stairs" else 0.0, 0)
				o[ax] = ((i + .5) / n * 2.0 - 1.0) * h[ax]
				if tall:
					o.y += (k - .5) * h.y
				if mt == "Stone":
					out.call(o, Vector3.ZERO, 0.0, clampf(h[ax] * 2.0 / n * 110.0, 12.0, 60.0))
				else:
					var side := Vector3(maxf(.35, h.y * .95) * .5 if tall else maxf(.3, h[2 - ax] * .8), minf(.06, h[2 - ax] if tall else h.y), h[ax] / n * .85)
					out.call(o, side, minf(40.0, m / n / 2.0), 0.0, PI / 2 if tall else 0.0)
	else:
		var n := 6 if p.k == "winch" else 2 if R.ARMJ.has(p.k) else 3
		var l2 := .7 if p.k == "winch" else v(p.a).distance_to(v(p.b)) * .5 if p.has("b") else .4
		for i in n:
			out.call(Vector3(randf() - .5, randf() - .5, randf() - .5) * .3, Vector3(l2 * .5, .035, .05), minf(9.0, m / n))
