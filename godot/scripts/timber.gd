extends RefCounted
## Hurt wood, only drawn: ends torn along the grain, notches, dents and cracks, walls and platforms with holes in them.
## What is left of a part, and how heavy it is, machine.gd knows.

const M := preload("res://scripts/machine.gd")
const Mo := preload("res://scripts/models.gd")
const R := preload("res://scripts/rules.gd")

const PALE := 0xcfb07c ## fresh wood
const PALE2 := 0xa98450
const CRACK := 0x24170e


## triangles, sorted by colour
class Heap:
	var v := {}
	var n := {}

	func put(c: int, vs: PackedVector3Array, ns: PackedVector3Array, tf: Transform3D) -> void:
		if vs.is_empty():
			return
		if not v.has(c):
			v[c] = []
			n[c] = []
		v[c].append(tf * vs)
		n[c].append(Transform3D(tf.basis, Vector3.ZERO) * ns)

	func done(g: Node3D, kind: String) -> void:
		for c in v:
			var vs := PackedVector3Array()
			var ns := PackedVector3Array()
			for x in v[c]:
				vs.append_array(x)
			for x in n[c]:
				ns.append_array(x)
			Mo.add(g, Mo.soup_mesh(vs, ns), Mo.mat(c, kind))


static func _q(x: float) -> float:
	return fposmod(sin(x * 127.1) * 43758.5, 1.0)


## how far a torn end stands out at one fibre
static func _tear(e: Dictionary, a: float, b: float) -> float:
	var s: float = e.sd
	var slant := (_q(s + 1.3) - .5) * (b - .5) + (_q(s + 2.9) - .5) * (a - .5)
	var spike := _q(s + 5.1 + a * 39.7 + b * 17.3)
	return e.j * clampf(slant * .9 + (_q(s + 3.7 + b * 11.9) - .5) * .35 + (spike * spike - .33) * .85, -.6, .7)


## One piece of wood along x. h: half its height (y) and width (z), or twice its radius.
## lo, hi: {} for a sawn end, or {sd: what makes its teeth, j: how deep it is torn}. Two ends with the same sd fit each other.
## cuts: [{x, n: which way it faces (y, z), d: depth, w: half width, c: length of its cracks, dent}]
## col: [bark, sawn end, fresh, fresh but darker]. rag: how uneven the long sides are, where it was torn from its neighbours
static func piece(out: Heap, tf: Transform3D, x0: float, x1: float, h: Vector2, trunk: bool, lo: Dictionary, hi: Dictionary, cuts: Array, col: Array, rag := 0.0, sd := 0.0) -> void:
	var fine := not (lo.is_empty() and hi.is_empty())
	var ny := clampi(roundi(h.x * 2.0 / .06), 1, 4) if fine else 1
	var nz := clampi(roundi(h.y * 2.0 / .05), 2, 7) if fine else 2 if not cuts.is_empty() else 1
	if trunk:
		ny = 3 if h.x < .2 else 4
		nz = ny
	# the fibres: a grid across the piece
	var base := PackedVector2Array()
	for i in ny + 1:
		for j in nz + 1:
			var a := float(i) / ny * 2.0 - 1.0
			var b := float(j) / nz * 2.0 - 1.0
			if trunk:
				var ring := maxf(absf(a), absf(b))
				var t := 0.0
				if ring > .001:
					t = (0.0 if a > 0.0 else PI) + b / a * PI / 4 if absf(a) >= absf(b) else (PI / 2 if b > 0.0 else -PI / 2) - a / b * PI / 4
				base.append(Vector2(cos(t), sin(t)) * ring * h)
			else:
				base.append(Vector2(a * h.x, b * h.y))
	var rim := PackedInt32Array()
	for j in nz:
		rim.append(j)
	for i in ny:
		rim.append(i * (nz + 1) + nz)
	for j in nz:
		rim.append(ny * (nz + 1) + nz - j)
	for i in ny:
		rim.append((ny - i) * (nz + 1))
	var nr := rim.size()
	var flat := h.x > h.y and not trunk # a board on its edge: its narrow sides were torn from the neighbours
	# where along the piece something changes
	var in0: float = x0 + (lo.j * .72 if not lo.is_empty() else .002)
	var in1: float = x1 - (hi.j * .62 if not hi.is_empty() else .002)
	var xs := []
	var mine := []
	for c in cuts:
		if c.x > in0 and c.x < in1:
			mine.append(c)
			for x in [c.x - c.w, c.x, c.x + c.w]:
				xs.append(clampf(x, in0, in1))
	if rag > 0.0 and in1 > in0:
		var m := clampi(roundi((in1 - in0) / .18), 1, 5)
		for i in m:
			xs.append(in0 + (in1 - in0) * (i + .5) / m)
	xs.sort()
	var st := PackedFloat32Array([x0])
	for x in xs:
		if x - st[-1] > .004:
			st.append(x)
	st.append(x1)
	var size := (h.x + h.y) * .5
	# the rings of corners along it
	var rings: Array[PackedVector3Array] = []
	var deep: Array[PackedByteArray] = []
	var ends: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for k in st.size():
		var x := st[k]
		var e: Dictionary = lo if k == 0 else hi if k == st.size() - 1 else {}
		var f := _width(k, rag, sd, flat)
		var r := PackedVector3Array()
		var s := PackedByteArray()
		if k == 0 or k == st.size() - 1:
			var all := PackedVector3Array()
			for i in base.size():
				var p := base[i]
				p = Vector2(p.x * (f.x if p.x > 0.0 else f.y), p.y * (f.z if p.y > 0.0 else f.w))
				all.append(Vector3(x + (_tear(e, float(i / (nz + 1)) / ny, float(i % (nz + 1)) / nz) if not e.is_empty() else 0.0), p.x, p.y))
			ends[0 if k == 0 else 1] = all
			for i in rim:
				r.append(all[i])
				s.append(0)
		else:
			for i in rim:
				var p := base[i]
				p = Vector2(p.x * (f.x if p.x > 0.0 else f.y), p.y * (f.z if p.y > 0.0 else f.w))
				var cut := 0
				for c in mine:
					if absf(x - c.x) < c.w:
						var far: float = h.x if trunk else absf(c.n.x) * h.x + absf(c.n.y) * h.y
						var t: float = p.dot(c.n) - far + c.d * (1.0 - absf(x - c.x) / c.w)
						if t > .002:
							p -= c.n * t
							cut = maxi(cut, 2 if c.get("dent", false) else 1)
				r.append(Vector3(x, p.x, p.y))
				s.append(cut)
		rings.append(r)
		deep.append(s)
	# the long sides
	var vs := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var ns := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for k in rings.size() - 1:
		for i in nr:
			var j := (i + 1) % nr
			var a := rings[k][i]
			var b := rings[k][j]
			var c := rings[k + 1][j]
			var d := rings[k + 1][i]
			var was := mini(deep[k][i], deep[k][j])
			var will := mini(deep[k + 1][i], deep[k + 1][j])
			var m := 0
			if was or will:
				m = 4 if maxi(was, will) == 2 else 2 if will else 3
			elif rag > 0.0 and not trunk and absf((base[rim[i]] - base[rim[j]]).x if flat else (base[rim[i]] - base[rim[j]]).y) < .001:
				m = 3 if i % 3 == 1 else 2
			var out_ := base[rim[i]] + base[rim[j]]
			var o := Vector3(0, out_.x, out_.y)
			if trunk and m == 0:
				var na := Vector3(0, a.y, a.z).normalized()
				var nb := Vector3(0, b.y, b.z).normalized()
				var n := (c - a).cross(b - a)
				if n.dot(o) >= 0.0:
					vs[0].append_array(PackedVector3Array([a, b, c, a, c, d]))
					ns[0].append_array(PackedVector3Array([na, nb, nb, na, nb, na]))
				else:
					vs[0].append_array(PackedVector3Array([a, c, b, a, d, c]))
					ns[0].append_array(PackedVector3Array([na, nb, nb, na, na, nb]))
				continue
			_tri(vs[m], ns[m], a, b, c, o)
			_tri(vs[m], ns[m], a, c, d, o)
	# the two ends
	for k in 2:
		var e: Dictionary = hi if k else lo
		var o := Vector3(1.0 if k else -1.0, 0, 0)
		var all := ends[k]
		if e.is_empty():
			var r := rings[-1] if k else rings[0]
			for i in range(1, nr - 1):
				_tri(vs[1], ns[1], r[0], r[i], r[i + 1], o)
			continue
		for i in ny:
			for j in nz:
				var n := i * (nz + 1) + j
				var m := 3 if (i * 2 + j) % 3 == 0 else 2
				if (i + j) % 2:
					_tri(vs[m], ns[m], all[n], all[n + 1], all[n + nz + 2], o)
					_tri(vs[m], ns[m], all[n], all[n + nz + 2], all[n + nz + 1], o)
				else:
					_tri(vs[m], ns[m], all[n], all[n + 1], all[n + nz + 1], o)
					_tri(vs[m], ns[m], all[n + 1], all[n + nz + 2], all[n + nz + 1], o)
	var dark := PackedVector3Array()
	var dn := PackedVector3Array()
	for c in mine:
		_cracks(c, h, trunk, in0, in1, dark, dn, vs, ns)
	for m in 4:
		out.put(col[m], vs[m], ns[m], tf)
	out.put(Mo._shade(col[0], .5), vs[4], ns[4], tf)
	out.put(CRACK, dark, dn, tf)


## how much of its width an uneven piece still has at ring k: +y, -y, +z, -z
static func _width(k: int, rag: float, sd: float, flat: bool) -> Vector4:
	if rag <= 0.0:
		return Vector4.ONE
	var a := Vector2(1.0 - rag * .5 * _q(sd + k * 3.3), 1.0 - rag * .5 * _q(sd + k * 5.9 + 1.0))
	var b := Vector2(1.0 - rag * _q(sd + k * 7.7 + 2.0), 1.0 - rag * _q(sd + k * 2.3 + 3.0))
	return Vector4(b.x, b.y, a.x, a.y) if flat else Vector4(a.x, a.y, b.x, b.y)


## a triangle that faces the side of o
static func _tri(vs: PackedVector3Array, ns: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, o: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		return
	if n.dot(o) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	n = n.normalized()
	vs.append(a)
	vs.append(b)
	vs.append(c)
	ns.append(n)
	ns.append(n)
	ns.append(n)


## dark lines along the grain that start at a notch, and splinters that stand off its rim
static func _cracks(c: Dictionary, h: Vector2, trunk: bool, in0: float, in1: float, vs: PackedVector3Array, ns: PackedVector3Array, vw: Array, nw: Array) -> void:
	var n := Vector3(0, c.n.x, c.n.y)
	var side := Vector3(0, -c.n.y, c.n.x)
	var far: float = h.x if trunk else absf(c.n.x) * h.x + absf(c.n.y) * h.y
	var wide: float = h.x * .6 if trunk else absf(c.n.y) * h.x + absf(c.n.x) * h.y
	var sd: float = c.get("sd", 0.0)
	if c.c > .05:
		for i in 1 + int(c.c > .25) + int(c.c > .5):
			var u := (_q(sd + i * 3.1) * 1.5 - .75) * wide
			var l: float = c.c * (.6 + .6 * _q(sd + i * 7.7))
			var a := maxf(in0, c.x - l * (.2 + .7 * _q(sd + i * 1.9)))
			var b := minf(in1, a + l)
			if b - a < .05:
				continue
			var top := (sqrt(maxf(0.0, far * far - u * u)) if trunk else far) + .003
			var w: float = .003 + .007 * c.c
			var m := (a + b) * .5
			var bow := (_q(sd + i * 9.1) - .5) * .05
			var p0 := Vector3(a, 0, 0) + n * top + side * u
			var p1 := Vector3(m, 0, 0) + n * top + side * (u + bow - w)
			var p2 := Vector3(b, 0, 0) + n * top + side * u
			var p3 := Vector3(m, 0, 0) + n * top + side * (u + bow + w)
			_tri(vs, ns, p0, p1, p2, n)
			_tri(vs, ns, p0, p2, p3, n)
	if c.get("dent", false) or c.d < .02:
		return
	for i in 2 + int(c.d > .05):
		var u := (_q(sd + i * 5.3 + 1.0) * 1.6 - .8) * wide
		var way := 1.0 if _q(sd + i * 2.7) > .5 else -1.0
		var l: float = .03 + minf(.11, c.d * 1.6) * _q(sd + i * 4.9)
		var at := Vector3(c.x + way * c.w * .85, 0, 0) + n * (far - .006) + side * u
		var tip := at + Vector3(-way * l, 0, 0) + n * l * .55
		var w := .008 + l * .07
		_tri(vw[2], nw[2], at - side * w, at + side * w, tip, n)
		_tri(vw[3], nw[3], at - side * w, at + side * w, tip, -n)


# ---------------------------------------------------------------- whole parts

static func _cols(mt: String, c: int, end := -1) -> Array:
	if mt == "Iron":
		return [c, 0x9a9da2, 0x9a9da2, 0x74777c]
	if mt == "Stone":
		return [c, 0x9a958a, 0x9a958a, 0x7c776d]
	return [c, PALE if end < 0 else end, PALE, PALE2]


static func _torn(mt: String, sd: float, j: float) -> Dictionary:
	return {sd = sd, j = j * (.3 if mt in ["Iron", "Stone"] else 1.0)}


## a beam or a log that broke or was struck
static func hewn(g: Node3D, p: Dictionary, cuts: Array) -> void:
	var mt: String = p.mat
	var c: int = R.MATS[mt].c
	var half := M.v(p.a).distance_to(M.v(p.b)) * .5
	var trunk: bool = p.k == "log"
	var h := Vector2(p.t, p.t if trunk else p.get("t2", p.t)) / 200.0
	var b: Dictionary = p.get("brk", {})
	var j := minf(half * .7, clampf(maxf(h.x, h.y) * 5.0, .2, .8))
	var lo := _torn(mt, b.lo, j) if b.get("lo") != null else {}
	var hi := _torn(mt, b.hi, j) if b.get("hi") != null else {}
	var x1 := half
	if trunk and hi.is_empty(): # it still has its point
		var s: float = p.get("sharp", 0) / 100.0
		var n: float = minf(half, .08 + s * .85)
		x1 = half - n
		Mo.add(g, Mo.cyl(h.x * (1.0 - s) + .012, h.x, n), Mo.mat(PALE if mt != "Iron" else 0x9a9da2, Mo.kind_of(mt)), Vector3(half - n * .5, 0, 0), Mo.LIE)
	var mine := cuts.map(func(k): return _cut(k, k.p.x, Vector2(k.n.y, k.n.z)))
	var out := Heap.new()
	piece(out, Transform3D.IDENTITY, -half, x1, h, trunk, lo, hi, mine, _cols(mt, c))
	out.done(g, Mo.kind_of(mt))


static func _cut(k: Dictionary, x: float, n: Vector2) -> Dictionary:
	return {x = x, n = n.normalized(), d = k.d, w = k.w, c = k.c, dent = k.dent, sd = k.sd}


## a splinter as long as an arm
static func shard(g: Node3D, p: Dictionary) -> void:
	var h: Vector3 = p.box
	var mt: String = p.get("mat", "Oak")
	var b: Dictionary = p.get("brk", {})
	var j := clampf(h.x * .8, .05, .32)
	var sd: float = b.hi if b.get("hi") != null else 1.0
	var out := Heap.new()
	piece(out, Transform3D.IDENTITY, -h.x, h.x, Vector2(h.y, h.z), false, _torn(mt, b.lo, j) if b.get("lo") != null else {}, _torn(mt, sd, j), [], _cols(mt, R.MATS[mt].c), .12 if mt == "Iron" else .42, sd)
	out.done(g, Mo.kind_of(mt))


## a wall or a platform, board by board, with what is missing left out
static func planks(g: Node3D, p: Dictionary, cuts: Array) -> void:
	var gr := M.grid(p)
	var h: Vector3 = gr.h
	var gone: Dictionary = p.get("gone", {})
	var mt: String = p.mat
	var c: int = R.MATS[mt].c
	var kind := Mo.kind_of(mt)
	var o := Node3D.new()
	o.position = M.v(p.get("off", [0, 0, 0]))
	g.add_child(o)
	if gr.blocks:
		return _blocks(o, gr, gone, c)
	var b: Dictionary = p.get("brk", {})
	var wall: bool = p.k == "wall"
	var stakes: bool = p.get("stakes", false)
	var v: int = gr.v
	var u: int = gr.u
	var w: float = h[u] * 2.0 / gr.nu
	var step: float = h[v] * 2.0 / gr.nv
	var out := Heap.new()
	for i in gr.nu:
		var r := _q_board(i, h.x, stakes)
		var col := Mo._shade(c, .5 + r * .2) if stakes else Mo._shade(c, .82 + r * .22) if wall else c if i % 2 else Mo._shade(c, .88)
		var at: float = -h[u] + (i + .5) * w
		# along the board: x of the piece is the way of the grain
		var tf := Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(at, 0, (r - .5) * .07 if stakes else 0.0)) if wall else Transform3D(Basis.IDENTITY, Vector3(0, 0, at))
		var size := Vector2(w * .5 - .0075, h.z * (.92 + r * .08)) if wall else Vector2(h.y, w * .5 - .01)
		if stakes:
			size = Vector2.ONE * w * .51
		var mine := []
		for k in cuts:
			var q: Vector3 = k.p - o.position
			if absf(q[u] - at) < w * .5 + k.r:
				mine.append(_cut(k, q[v], Vector2(-k.n.x, k.n.z) if wall else Vector2(k.n.y, k.n.z)))
		var j := 0
		while j < gr.nv:
			if gone.has(i * gr.nv + j):
				j += 1
				continue
			var j0 := j
			while j < gr.nv and not gone.has(i * gr.nv + j):
				j += 1
			var x0: float = -h[v] + j0 * step
			var x1: float = -h[v] + j * step
			var lo := {}
			var hi := {}
			# no two boards break off at the same height
			if j0 > 0:
				var sd: float = i * 7.3 + j0 * 3.1 + h.x
				x0 += (_q(sd) - .6) * .2
				lo = _torn(mt, sd, .16 + .22 * _q(sd + .7))
			elif b.get("lo") != null and int(b.ax) == v:
				lo = _torn(mt, b.lo + i * 3.7, .34)
			if j < gr.nv:
				var sd: float = i * 7.3 + j * 3.1 + h.x + 50.0
				x1 += (.6 - _q(sd)) * .2
				hi = _torn(mt, sd, .16 + .22 * _q(sd + .7))
			elif b.get("hi") != null and int(b.ax) == v:
				hi = _torn(mt, b.hi + i * 3.7, .34)
			if stakes and j == gr.nv: # the point of the stake
				x1 = h[v] - .34 - r * .3
				Mo.add(o, Mo.cyl(.015, size.x, .34, 8), Mo.mat(Mo._shade(c, .8 + r * .15), "wood"), Vector3(at, x1 + .17, tf.origin.z))
			var edge: bool = b.has("ax") and int(b.ax) == u and (i == 0 and b.get("lo") != null or i == gr.nu - 1 and b.get("hi") != null)
			if x1 - x0 > .03:
				piece(out, tf, x0, x1, size, stakes, lo, hi, mine, _cols(mt, col, col), .3 if edge else 0.0, i + h.x)
	# the rails across the boards break where a board is missing
	if wall:
		for y in [-.35, .45] if stakes else [-.55, .55]:
			var row := clampi(int((y * .5 + .5) * gr.nv), 0, gr.nv - 1)
			var i := 0
			while i < gr.nu:
				if gone.has(i * gr.nv + row):
					i += 1
					continue
				var i0 := i
				while i < gr.nu and not gone.has(i * gr.nv + row):
					i += 1
				var rail := Transform3D(Basis.IDENTITY, Vector3(0, y * h.y, -h.z - .03 if stakes else 0.0))
				piece(out, rail, -h.x + i0 * w, -h.x + i * w, Vector2.ONE * .06 if stakes else Vector2(.08, h.z + .04), stakes, _torn(mt, i0 * 5.1 + y, .2) if i0 > 0 else {}, _torn(mt, i * 5.1 + y, .2) if i < gr.nu else {}, [], _cols(mt, Mo._shade(c, .5) if stakes else c, c))
	out.done(o, kind)


static func _q_board(i: int, x: float, stakes: bool) -> float:
	return fposmod(sin((i * 3 + (x * 7.0 if stakes else 0.0)) * 12.9) * 43.7, 1.0)


## stones: those next to a hole sit loose
static func _blocks(g: Node3D, gr: Dictionary, gone: Dictionary, c: int) -> void:
	var h: Vector3 = gr.h
	var ny := maxi(1, roundi(h.y * 2.0 / .36))
	var w: float = h.x * 2.0 / gr.nu
	for j in ny:
		var row := mini(gr.nv - 1, int((j + .5) / ny * gr.nv))
		for i in gr.nu:
			if gone.has(i * gr.nv + row):
				continue
			var k := fposmod(sin((i * 3 + j * 5) * 12.9) * 43.7, 1.0)
			var size := Vector3(w - .015, h.y * 2.0 / ny - .015, h.z * 2.0 * (.92 + k * .08))
			var by: bool = (i > 0 and gone.has((i - 1) * gr.nv + row)) or (i < gr.nu - 1 and gone.has((i + 1) * gr.nv + row)) or (row > 0 and gone.has(i * gr.nv + row - 1)) or (row < gr.nv - 1 and gone.has(i * gr.nv + row + 1))
			var turn := Vector3(k - .5, _q(i + j * 3.3) - .5, _q(i * 2.1 + j) - .5) * (.3 if by else 0.0)
			Mo.add(g, Mo.box(size.x, size.y, size.z), Mo.mat(Mo._shade(c, .82 + k * .22), "stone"), Vector3(-h.x + (i + .5) * w, -h.y + (j + .5) * h.y * 2.0 / ny, 0), turn, Vector3.ONE * (.97 if by else 1.0))
