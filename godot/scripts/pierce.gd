extends RefCounted
## What goes right through somebody. line() finds where it comes out, drive() how far it goes on: it sticks out of the other
## side, or it is gone. Thin things leave a torn wound there, thick ones a hole you can look through (`WIDE`).

const R := preload("res://scripts/rules.gd")
const Mo := preload("res://scripts/models.gd")
const S := preload("res://scripts/solver.gd")

const DRAG := 6000.0 ## how flesh holds back what slides through it, N for a square metre
const MEAT := 3e5 ## what the way costs that R.strike() does not know about, Pa
const WIDE := .045 ## what is half as thick as this or more leaves a hole you can look through
const N := 36 ## corners of such a hole


## the trunk is made of two parts, and a hole can go through both
static func _trunk(f, p) -> Array:
	var l := [p]
	if p.n in ["chest", "belly"] and not p.loose:
		var q = f.P["belly" if p.n == "chest" else "chest"]
		if q.node and not q.gone and not q.loose:
			l.append(q)
	return l


## half as wide as the part is, seen along d (in its own space)
static func narrow(p, d: Vector3) -> float:
	var b := Basis(p.who._up_to(d))
	return minf((b.x * p.h).length(), (b.z * p.h).length())


## is this thicker than what it goes through? Then no hole is left, but nothing at all
static func too_big(p, way: Vector3, r: float) -> bool:
	return r > narrow(p, (p.tf.basis.inverse() * way).normalized()) * .95


## from pt along the way until it is outside again. long: how far that is, part: which one it leaves, out: where.
## Empty when it only brushes him
static func line(f, p, pt: Vector3, way: Vector3) -> Dictionary:
	var far := 1.5 * maxf(1.0, f.C.size)
	var d := way.normalized()
	var run := {}
	for q in _trunk(f, p):
		for x in f._hides(q):
			if x[0].has_meta("skin"):
				var l := Mo.meets(x[0].mesh, q.tf * x[1], pt + d * far, -d)
				if l >= 0.0 and far - l > run.get("long", 0.0):
					run = {long = far - l, part = q}
	if run.is_empty() or run.long < minf(p.h.x, p.h.z) * .25:
		return {}
	var to: Transform3D = p.tf.affine_inverse()
	run.way = d
	run.at = to * pt
	run.d = (to.basis * d).normalized()
	run.out = run.part.tf.affine_inverse() * (pt + d * run.long)
	run.of = {} # where the other half of the trunk was at that moment
	for q in _trunk(f, p):
		run.of[q.n] = to * q.tf
	return run


## what is left of its force when the point comes out. over: so much further it goes, clean: that is more than it is long,
## keep: then this share of its speed is left. False when it did not get through after all
static func drive(run: Dictionary, h: Dictionary, a: S.Body, m: float, v: float, r: float) -> bool:
	var left: float = h.left
	var size := a.br * 2.0
	var hold := 0.0
	if not h.get("edged", false):
		left -= maxf(0.0, run.long - h.depth) * PI * r * r * MEAT
		hold = DRAG * TAU * r * run.long
	if left <= 0.0:
		return false
	run.over = left / hold if hold > 0.0 else INF
	run.clean = run.long + run.over >= size
	run.over = clampf(run.over, .04, maxf(.04, size - run.long - .1))
	if run.clean:
		run.keep = sqrt(maxf(0.0, 1.0 - (h.E0 - left + hold * size) / (.5 * m * v * v)))
		run.gone = (run.long + size) / maxf(1.0, v * run.keep)
	return true


## so wide a hole takes along whatever lies in its way, in a man at least. A troll is thick enough to have its heart beside it
static func takes(f, p, run: Dictionary, h: Dictionary, r: float) -> void:
	var at: Vector3 = run.at / f.C.size
	r /= f.C.size
	if p.n == "chest" and absf(at.z + .025) < r + .03 and absf(at.y) < r + .08:
		_lost(h, "Heart", R._l("Heart", .06, 4e5, 2.5), "pierced")
	if not p.limb and absf(at.z) < r:
		_lost(h, "Spine", R._l("Spine", .04, 9e6, 0, 9e9), "broken")


static func _lost(h: Dictionary, n: String, q: Dictionary, state: String) -> void:
	for o in h.out:
		if o.n == n:
			o.f = 1.0
			o.state = state
			return
	h.out.append({n = n, f = 1.0, state = state, q = q})


## the wound on the other side. r: half as thick as what made it
static func show(f, p, run: Dictionary, h: Dictionary, r: float, cut := Vector3.ZERO) -> void:
	var q = run.part
	if p.gone or q.gone or not p.node or not q.node or p.smashed >= 8 or q.smashed >= 8:
		return
	var h2 := h.duplicate()
	h2.exit = true
	h2.erase("piece")
	var wide: bool = r >= WIDE and not h.get("edged", false)
	var big: float = 1.0 if f.kind == "man" else 2.0
	if wide:
		h2.bored = bore(f, p, run, r)
	var at: Vector3 = q.tf * run.out
	var way: Vector3 = (p.tf.basis * run.d).normalized()
	f._mark(q, at, -way, h2, cut, false, r)
	if not h2.get("bored", false):
		_shreds(f, q, q.tf.affine_inverse() * at, (q.tf.basis.inverse() * way).normalized(), clampf(r, .008, .06) * 1.3 * big, 5)
	f.g.fx.spray(at, 40 if wide else 20, (3.4 if wide else 2.8) * (1.0 if big == 1.0 else 1.4), way)
	if wide:
		f.g.fx.crumbs(at, 24, 3.6, way)
		f.g.fx.pool(at, .3 * big)
		f._splash(at, 1.2)
		f._tear(at, .92 if f.kind == "man" else .6, .9)


## torn bits of flesh round the spot where it came out, all pointing outwards
static func _shreds(f, q, at: Vector3, u: Vector3, r: float, n: int) -> void:
	var b := Basis(f._up_to(u))
	for i in n:
		var a := (i + randf() * .7) * TAU / n
		var side := b * Vector3(cos(a), 0, sin(a))
		var d := (u * randf_range(.5, 1.1) + side * .6).normalized()
		_lump(f, q, Mo.rock(i), Mo.flesh(i), Transform3D(Basis(f._up_to(d)) * Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(.3, .55, .16) * r * randf_range(.7, 1.3)), at + side * r * .85 + u * r * .12))


static func _lump(f, q, mesh: Mesh, m: Material, tf: Transform3D) -> void:
	var i := Mo.add(q.node, mesh, m)
	i.transform = tf
	f._skin_layer(i)


# ---------------------------------------------------------------- a hole you can look through

## how far its rim is from the middle in this direction. Nothing tears in a perfect circle
static func _rim(r: float, sd: float, a: float) -> float:
	return r * (1.0 + .06 * sin(a * 3.0 + sd) + .045 * sin(a * 5.0 - sd * 2.0) + .03 * sin(a * 9.0 + sd * 3.0))


## where the skin begins and ends, for every corner of the hole. to: from each skin to the space of the hole, y is the way.
## Gives back the corners that are beside the body as well
static func _ends(skins: Array, r: float, sd: float, far: float) -> Array:
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	var beside := []
	for j in N:
		var a := j * TAU / N
		var o := Vector3(cos(a), 0, sin(a)) * _rim(r, sd, a)
		var l := INF
		var k := -INF
		for s in skins:
			var x := Mo.meets(s[0], s[1], o - Vector3(0, far, 0), Vector3.UP)
			if x >= 0.0:
				l = minf(l, x - far)
				x = Mo.meets(s[0], s[1], o + Vector3(0, far, 0), Vector3.DOWN)
				k = maxf(k, far - x if x >= 0.0 else l)
		if l == INF or k - l < .01:
			beside.append(a)
			l = INF
		lo.append(l)
		hi.append(k)
	return [lo, hi, beside]


## skin, clothes, armour and what is inside get a hole from one side to the other, with walls of raw flesh
static func bore(f, p, run: Dictionary, r: float) -> bool:
	var sd := randf() * 9.0
	var far := 1.5 * maxf(1.0, f.C.size)
	r = minf(r * 1.04, narrow(p, run.d) * .74)
	var F := Transform3D(Basis(f._up_to(run.d)), run.at)
	var all := [] # every mesh: node, where it is in the part that was hit
	for n in run.of:
		var q = f.P[n]
		if q.gone or not q.node:
			continue
		for m in q.node.find_children("*", "MeshInstance3D", true, false):
			var tf: Transform3D = m.transform
			var o: Node = m.get_parent()
			while o != q.node:
				tf = o.transform * tf
				o = o.get_parent()
			all.append([m, run.of[n] * tf])
	var skins := func(to: Transform3D) -> Array: return all.filter(func(x): return x[0].has_meta("skin") and x[0].visible).map(func(x): return [x[0].mesh, to * x[1]])
	# it must fit into the body all round
	var e := []
	for i in 8:
		e = _ends(skins.call(F.affine_inverse()), r, sd, far)
		if e[2].is_empty():
			break
		var off := Vector3.ZERO
		for a in e[2]:
			off += Vector3(cos(a), 0, sin(a))
		if e[2].size() == N:
			return false
		F.origin -= F.basis * (off.normalized() * r * .16)
		if i > 2:
			r *= .92
	if not e[2].is_empty():
		return false
	# the rim is bent inwards where it went in, and bursts outwards where it came out
	var lo := 0.0
	var hi := 0.0
	for j in N:
		lo += e[0][j] / N
		hi += e[1][j] / N
	for side in [[lo, -1.0, .5], [hi, 1.0, -1.0]]:
		var u: Vector3 = F.basis.y * side[1]
		var w := {tf = Transform3D(Basis(F.basis.x, u, F.basis.x.cross(u)), F * Vector3(0, side[0], 0)), sd = sd, back = (hi - lo) * .5, lip = 0.0, rough = .8, cut = false, bone = false, L = r * 1.4, W = r * 1.4, D = r * side[2]}
		for x in all:
			if x[0].has_meta("shape") and not x[0].has_meta("bone") and not x[0].has_meta("open"):
				var got := Mo.carve(x[0].mesh, x[1], w)
				if not got.is_empty():
					x[0].mesh = got[0]
	var to := F.affine_inverse()
	var e2 := _ends(skins.call(to), r, sd, far)
	if e2[2].is_empty():
		e = e2
	for x in all:
		var m: MeshInstance3D = x[0]
		var cut := Mo.pipe(m.mesh, to * x[1], func(a: float) -> float: return _rim(r, sd, a), r * 1.2)
		if cut == m.mesh:
			continue
		if cut:
			m.mesh = cut
		else:
			m.visible = false
	var i := Mo.add(p.node, _wall(e, r, sd, p.n == "chest", 1.0 if f.kind == "man" else 2.6), Mo.raw_meat(true))
	i.transform = F
	f._skin_layer(i)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the skin round it does that
	i.set_meta("shell", true)
	i.set_meta("bore", [F, r]) # the tests look through it
	# splinters of bone and torn meat on the rim, most of them behind
	var bone := Mo.mat(0xb9a380, "bone")
	for k in 15:
		var back := k < 10
		var j := randi() % N
		var a := j * TAU / N
		var side := Vector3(cos(a), 0, sin(a))
		var at := side * _rim(r, sd, a) * 1.02 + Vector3(0, e[1][j] - r * .05 if back else e[0][j] + r * .12, 0)
		var d := (side * randf_range(-.1, .5) + Vector3(0, randf_range(.5, 1.0), 0)).normalized()
		var b: Basis = Basis(f._up_to(d)) * Basis(Vector3.UP, randf() * TAU)
		if k % 3 == 0:
			_lump(f, p, Mo.cyl(.1, 1.0, 1.0, 4), bone, F * Transform3D(b * Basis.from_scale(Vector3(.07, randf_range(.2, .45), .03) * r), at))
		else:
			_lump(f, p, Mo.rock(k), Mo.flesh(k), F * Transform3D(b * Basis.from_scale(Vector3(.13, .24, .07) * r * randf_range(.7, 1.3)), at))
	p.carved += 1
	return true


## the inside of the hole: a pale rim of fat, red meat, broken ribs, and dark in the middle
static func _wall(e: Array, r: float, sd: float, ribs: bool, big: float) -> ArrayMesh:
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	var c := range(6).map(Mo._raw_color)
	const ROWS := 22
	for i in ROWS + 1:
		var t := i / float(ROWS)
		t = t * t * (3.0 - 2.0 * t) # closer together at both ends
		for k in N + 1:
			var j := k % N
			var a := j * TAU / N
			var long: float = e[1][j] - e[0][j]
			var deep := minf(t, 1.0 - t) * long / big # how far under the skin
			var lump := sin(a * 4.0 + t * 9.0 + sd) * sin(a * 7.0 - t * 14.0 * long / big + sd * 2.0)
			var inner := smoothstep(0.0, .03, deep)
			vs.append(Vector3(cos(a), 0, sin(a)) * _rim(r, sd, a) * (1.025 - inner * (.02 + .05 * lump)) + Vector3(0, lerpf(e[0][j], e[1][j], t), 0))
			var q: Color = (c[3] as Color).lerp(c[5], smoothstep(.002, .01, deep))
			q = q.lerp(c[0], smoothstep(-.2, .7, lump) * .8)
			if ribs:
				q = q.lerp(c[1], smoothstep(.022, .027, deep) * smoothstep(.046, .04, deep) * smoothstep(-.1, .25, sin(a * 3.0 + sd)))
			q = q.lerp(c[2], smoothstep(.02, .1, deep) * (.65 + .3 * lump))
			cs.append(q * lerpf(.75, .4, smoothstep(0.0, .1, deep))) # hardly any light gets in there
	return Mo._sheet(vs, cs, N + 1, func(v: Vector3) -> Vector3: return -Vector3(v.x, 0, v.z))
