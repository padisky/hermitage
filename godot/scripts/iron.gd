extends RefCounted
## Iron does not snap like wood: it gives way and stays bent. Beams, rods, blades and plates of iron are rows of pieces like bending
## wood (flex.gd), but the joints between them are almost stiff, and what is more than they can take stays in them for good
## (`yield_` of S.Joint, worked out in every small step of the solver). Every bend makes the place harder, and only what has been
## bent a long way, or to and fro, tears apart. Blows leave dents, gears and wheels warp.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Mo := preload("res://scripts/models.gd")

const SOFT := .7 ## iron starts to give way at this share of what `bend` in rules.gd says
const HARD := .8 ## so much stronger a place becomes for the first radian it was bent
const TEAR := 2.7 ## rad: bent so far, all to and fro added up, it tears
const SPRING := .002 ## how far its outermost fibres stretch before that
const SLIP := 3e-7 ## m for every N that pulls at it, for a beam of 10 cm. What is thicker gives less, by as much as it is thicker
const SOLID := [.07, .25] ## m: a plate as thin as the first is sheets on a frame, one as thick as the second is one solid block
const PUSH := 2.5
const HOLD := 50.0 ## the solver itself never snaps it
const MOST := 120 ## so many parts of iron can bend at once


static func is_(p: Dictionary) -> bool:
	return p.get("mat", "") == "Iron"


static func can(p: Dictionary) -> bool:
	return is_(p) and p.k in ["beam", "log", "platform"] and not p.has("gone") and not p.get("camp", false) and M.Flex.length_of(p) >= .7


## 0: a thin plate. A blow on the one side is a bulge on the other. 1: so thick that it only gets a dent where it was hit
static func solid(th: float) -> float:
	return smoothstep(SOLID[0], SOLID[1], th)


## in how many pieces it bends
static func pieces(length: float) -> int:
	return clampi(roundi(length / .5) | 1, 3, 7)


## two pieces become neighbours. sig: the stress at which it gives way
static func tie(m: M, a: S.Body, b: S.Body, sig: float) -> void:
	var o := Vector3.ZERO
	o[a.bx] = a.bl * .5
	var j := m.sim.joint("nail", a, b, a.to_w(o))
	var ln := ((a.bl if a.im > 0.0 else 0.0) + (b.bl if b.im > 0.0 else 0.0)) * .5
	var y := Vector3.ONE * sig * minf(a.bcap_s[0], a.bcap_s[1]) * 1.2
	j.grain = 1.0
	var size: Vector3 = a.bh[0] * 2.0 if a.bo.size() > 0 else Vector3.ONE * a.cr[0] * 1.77
	var area := size[(a.bx + 1) % 3] * size[(a.bx + 2) % 3]
	for k in 2:
		y[a.bcap_i[k]] = sig * a.bcap_s[k]
		var h: Vector3 = a.bh[0] if a.bo.size() > 0 else Vector3.ONE * a.cr[0]
		j.grain = minf(j.grain, ln * SPRING / maxf(.005, h[3 - a.bx - a.bcap_i[k]]) / y[a.bcap_i[k]])
	j.bend = j.grain
	j.give = SLIP * minf(1.0, .01 / area)
	j.yield_ = y
	j.hard = HARD


## once every tick: who gave way, and who tears
static func step(m: M) -> void:
	var torn := []
	for j in m.sim.joints:
		if j.worn <= j.seen or j.dead:
			continue
		var l: M.Live = m.live.get(int(j.a.pt.get("id", -1)))
		if l:
			l.gave += j.worn - j.seen
			l.gave_at = j.a.to_w(j.la)
			if j.worn > TEAR:
				torn.append([l, j])
		j.seen = j.worn
	for x in torn:
		if m.live.get(int(x[0].p.id)) == x[0] and m.sim.on_snap.is_valid():
			x[0].tears = true
			m.sim.on_snap.call(x[1].a, x[1].a.bl * .5)
			x[0].tears = false


## A blow. Whether it bends the piece is up to the solver, the push does that. Here it only leaves its dent
static func struck(m: M, l: M.Live, e: float, pt: Vector3, dir: Vector3, by: Dictionary) -> String:
	var f := e * M.tool_k(by, l.p) / M.need_j(l.p)
	if f < .012:
		return ""
	m.bit = minf(f, 1.0)
	m._notch(l, f, 0.0, pt, dir, by)
	return "hurt"


## A blow of e joules on the piece b pushes it and its neighbours, and what does not spring back stays bent. `PUSH`: who strikes
## goes on pushing, and a bend you cannot see is no fun
static func shove(m: M, l: M.Live, b: S.Body, pt: Vector3, d: Vector3, e: float) -> void:
	var i := l.segs.find(b)
	var kg := 0.0
	for k in l.segs.size():
		kg += l.segs[k].m * pow(maxf(0.0, 1.0 - absf(k - i) * .5), 2)
	var v := minf(sqrt(2.0 * e * PUSH / maxf(kg, .1)), 22.0)
	for k in l.segs.size():
		var s := l.segs[k]
		var share := maxf(0.0, 1.0 - absf(k - i) * .5)
		if share > 0.0 and s.im > 0.0:
			m.sim.vpush(s, pt - s.p if s == b else Vector3.ZERO, d * v * s.m * share)


# ---------------------------------------------------------------- bent and stiff: in your hands

## A bent beam becomes one stiff body b, as crooked as it is. p, q: where that body is
static func crooked(l: M.Live, b: S.Body) -> void:
	l.bent = []
	var ca := PackedVector3Array()
	var cb := PackedVector3Array()
	var cr := PackedFloat32Array()
	var back := b.q.inverse()
	for s in l.segs:
		var o := back * (s.p - b.p)
		var q := (back * s.q).normalized()
		l.bent.append({off = s.off[s.bx], bl = s.bl, p = o, q = q})
		_rods(s, o, q, ca, cb, cr)
	b.bo = PackedVector3Array()
	b.bh = PackedVector3Array()
	b.ca = ca
	b.cb = cb
	b.cr = cr
	b.walk = false


## a piece as round rods: a flat one is several side by side
static func _rods(s: S.Body, o: Vector3, q: Quaternion, ca: PackedVector3Array, cb: PackedVector3Array, cr: PackedFloat32Array) -> void:
	var r: float = s.cr[0] if s.ca.size() > 0 else minf(s.bh[0].y, s.bh[0].z)
	var wide: float = 0.0 if s.ca.size() > 0 else maxf(s.bh[0].y, s.bh[0].z) - r
	var side := Vector3.UP if s.bo.size() > 0 and s.bh[0].y > s.bh[0].z else Vector3.BACK
	var n := 1 if wide < r * .3 else clampi(ceili(wide / r) + 1, 2, 4)
	for i in n:
		var c := side * (wide * (2.0 * i / (n - 1) - 1.0) if n > 1 else 0.0)
		var u := Vector3.RIGHT * maxf(0.0, s.bl * .5 - r * .5)
		ca.append(o + q * (c - u))
		cb.append(o + q * (c + u))
		cr.append(r)


## a loose rod with one bend in its middle
static func kinked(l: M.Live) -> void:
	var half := M.Flex.length_of(l.p) * .5
	var a: float = l.p.kink * .5
	l.bent = []
	for s in [-1.0, 1.0]:
		var q := Quaternion(Vector3.BACK, -a * s)
		l.bent.append({off = s * half * .5, bl = half, p = q * Vector3(s * half * .5, 0, 0) + Vector3(0, sin(a) * half * .5, 0), q = q})
	var b := l.body
	var r := M.part_r(l.p)
	b.ca = PackedVector3Array()
	b.cb = PackedVector3Array()
	b.cr = PackedFloat32Array([r, r])
	for x in l.bent:
		var u := Vector3(x.bl * .5 - r * .5, 0, 0)
		b.ca.append(x.p - x.q * u)
		b.cb.append(x.p + x.q * u)


# ---------------------------------------------------------------- how it looks

## how far this spot is pushed in. side: on which face it is, thru: how much of a dent shows as a bulge on the other one
static func _dent(cuts: Array, x: Vector3, v: int, u: int, side := 0.0, thru := 1.0) -> Vector3:
	var o := Vector3.ZERO
	for c in cuts:
		var d: float = Vector2(x[u] - c.p[u], x[v] - c.p[v]).length() / (c.r + c.d * 1.4)
		if d < 1.0:
			o -= c.n * c.d * pow(1.0 - d * d, 2) * (thru if c.n[3 - u - v] * side < 0.0 else 1.0)
	return o


## Walls and platforms of iron: plates with riveted seams. They bulge where they were hit, and tear open where pieces are gone.
## Thick ones only get a dent on the side that was hit
static func sheet(g: Node3D, p: Dictionary, cuts: Array) -> void:
	var gr := M.grid(p)
	var h: Vector3 = gr.h
	var u: int = gr.u
	var v: int = gr.v
	var w := 3 - u - v
	var thru := 1.0 - solid(h[w] * 2.0)
	var off := M.v(p.get("off", [0, 0, 0]))
	var gone: Dictionary = p.get("gone", {})
	var c: int = R.MATS.Iron.c
	var ku := maxi(1, roundi(h[u] * 2.0 / gr.nu / (.11 if cuts.size() or gone.size() else 9.0)))
	var kv := maxi(1, roundi(h[v] * 2.0 / gr.nv / (.13 if cuts.size() or gone.size() else 9.0)))
	var nu: int = gr.nu * ku
	var nv: int = gr.nv * kv
	var open := func(i: int, j: int) -> bool: # is there iron at this little square?
		return i >= 0 and j >= 0 and i < nu and j < nv and not gone.has(i / ku * int(gr.nv) + j / kv)
	var at := func(i: int, j: int, side: float) -> Vector3:
		var x := Vector3.ZERO
		x[u] = h[u] * (2.0 * i / nu - 1.0)
		x[v] = h[v] * (2.0 * j / nv - 1.0)
		var d := _dent(cuts, x + off, v, u, side, thru)
		if not gone.is_empty():
			var n := 0
			for k in 4:
				n += int(open.call(i - k % 2, j - k / 2))
			if n < 4 and i > 0 and j > 0 and i < nu and j < nv: # the lip of a hole: jagged, and curled the way the blow went
				var s := fposmod(sin(i * 12.9 + j * 78.2) * 43758.5, 1.0)
				var t := fposmod(sin(i * 39.3 + j * 11.1) * 24634.6, 1.0)
				d[u] += (s - .5) * h[u] / nu * 1.5
				d[v] += (t - .5) * h[v] / nv * 1.5
				d[w] += (.05 + .14 * s) * p.get("torn", 1.0)
		x[w] = side * h[w]
		return x + d + off
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var quad := func(a: Vector3, b: Vector3, e: Vector3, f: Vector3, out: Vector3):
		var n := (b - a).cross(e - a).normalized()
		if n.dot(out) < 0.0:
			n = -n
			var t := b
			b = f
			f = t
		for x in [a, e, b, a, f, e]:
			vs.append(x)
			ns.append(n)
	for i in nu:
		for j in nv:
			if not open.call(i, j):
				continue
			for side in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[w] = side
				quad.call(at.call(i, j, side), at.call(i + 1, j, side), at.call(i + 1, j + 1, side), at.call(i, j + 1, side), out)
			for e in [[-1, 0, i, j, i, j + 1], [1, 0, i + 1, j, i + 1, j + 1], [0, -1, i, j, i + 1, j], [0, 1, i, j + 1, i + 1, j + 1]]:
				if not open.call(i + e[0], j + e[1]):
					var out := Vector3.ZERO
					out[u] = e[0]
					out[v] = e[1]
					quad.call(at.call(e[2], e[3], -1.0), at.call(e[2], e[3], 1.0), at.call(e[4], e[5], 1.0), at.call(e[4], e[5], -1.0), out)
	Mo.add(g, Mo.soup_mesh(vs, ns), Mo.mat(c, "metal"))
	# the seams: a flat band with rivets, about every metre and round the rim
	var dark := Mo.mat(Mo._shade(c, .72), "metal")
	var head := Mo.mat(Mo._shade(c, 1.25), "metal")
	var lines := []
	for ax in [u, v]:
		var n := maxi(1, roundi(h[ax] * 2.0 / 1.1))
		for i in n + 1:
			lines.append([ax, clampf(h[ax] * (2.0 * i / n - 1.0), -h[ax] + .05, h[ax] - .05)])
	for l in lines:
		var along: int = v if l[0] == u else u
		var n := maxi(2, roundi(h[along] * 2.0 / .22))
		for i in n:
			var x := Vector3.ZERO
			x[l[0]] = l[1]
			x[along] = h[along] * (2.0 * (i + .5) / n - 1.0)
			var cell := clampi(int((x[u] / h[u] * .5 + .5) * gr.nu), 0, gr.nu - 1) * int(gr.nv) + clampi(int((x[v] / h[v] * .5 + .5) * gr.nv), 0, gr.nv - 1)
			if gone.has(cell):
				continue
			var size := Vector3.ONE * .09
			size[along] = h[along] * 2.0 / n + .004
			size[w] = h[w] * 2.0 + .016
			if thru == 1.0:
				Mo.add(g, Mo.box(size.x, size.y, size.z), dark, x + _dent(cuts, x + off, v, u) + off)
			for side in [-1.0, 1.0]:
				var r := Vector3.ZERO
				r[w] = side * h[w]
				var o := x + r + off + _dent(cuts, x + off, v, u, side, thru)
				if thru < 1.0: # each face has its own bands, or a dent would show on both
					size[w] = .016
					Mo.add(g, Mo.box(size.x, size.y, size.z), dark, o)
				r[w] = side * .01
				Mo.add(g, Mo.ball(.017, 6), head, o + r)


## a gear or wheel that was hit: warped like a hat. k: 0 flat, 1 as bad as it gets
static func warp(g: Node3D, r: float, k: float, sd: float) -> void:
	for m in g.find_children("*", "MeshInstance3D", true, false):
		var raw := Mo.raw_of(m.mesh)
		var tf: Transform3D = m.transform
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var nb := tf.basis.inverse().transposed()
		for i in raw[2]:
			var x: Vector3 = tf * (raw[0][i] as Vector3)
			var a := atan2(x.y, x.x)
			var d := minf(1.2, Vector2(x.x, x.y).length() / r)
			x.z += r * k * .34 * d * d * (cos(2.0 * a + sd) + .5 * cos(3.0 * a + sd * 2.0))
			x -= Vector3(cos(sd), sin(sd), 0) * k * r * .16 * pow(maxf(0.0, d * cos(a - sd)), 4)
			vs.append(x)
			ns.append((nb * (raw[1][i] as Vector3)).normalized())
		m.mesh = Mo.soup_mesh(vs, ns)
		m.transform = Transform3D.IDENTITY
