extends RefCounted
## How a head breaks. A hole where it was hit, as big as the blow was hard, and every one has its own shape. What you see in
## it depends on the place: brain in the crown, meat and teeth in the face. A great force leaves nothing at all.
## In a head x points forward, y up. `caved` of a part keeps every hole it has.

const R := preload("res://scripts/rules.gd")
const Mo := preload("res://scripts/models.gd")

const BLAST := 3.0 ## so many times what it takes to burst it, in one blow, and the whole head is gone
const MOST := 2 ## so many holes, the next one is the end of it


static var _whole := {}


## a head as it was when it was whole: what its ears grow on, how far the skin is from the middle, the bone under it, and
## again the ears. Every hole is measured on that. It takes long, so all heads are done while the game loads
static func whole(mesh: Mesh, h: Vector3) -> Array:
	if not _whole.has(mesh):
		var all := Mo.round_of(mesh, h)
		var bone := Mo.sunk(mesh, h.y * .05)
		_whole[mesh] = [Mo.roots_of(mesh, all, mesh), all, bone, Mo.roots_of(mesh, all, bone)]
	return _whole[mesh]


static func warm(man: Vector3, troll: Vector3, goblin: Vector3) -> void:
	for k in Mo.HEADS:
		whole(Mo.man("head_" + k), man)
	whole(Mo.troll("head"), troll)
	whole(Mo.goblin("head"), goblin)


## hard: the blow, counted in what it takes to burst a head. pt: where, or null. True when nothing is left
static func blow(p, pt, n: Vector3, hard: float) -> bool:
	p.who.strip("head")
	if hard >= BLAST or p.caved.size() >= MOST:
		explode(p, n, hard)
		return true
	crack(p, pt, n, hard)
	return false


# ---------------------------------------------------------------- a hole

static func crack(p, pt, n: Vector3, hard: float) -> void:
	var f = p.who
	var hides: Array = f._hides(p)
	var was := whole(p.node.get_meta("whole"), p.h)
	var o := _hole(p, was[1], pt, n, hard)
	for q in hides:
		var m: MeshInstance3D = q[0]
		var cut := Mo.bite(m.mesh, o.s * (q[1] as Transform3D), o.at, o.r, o.sd, o.rag, 0.0, was[0] if m.has_meta("skin") else {})
		if not cut:
			m.visible = false
			m.set_meta("open", true)
			continue
		m.mesh = cut
		if m.material_override is StandardMaterial3D and not m.has_meta("skin"): # hair is seen from behind now
			m.material_override = Mo.both(m.material_override)
	for x in p.node.get_children():
		if x.has_meta("shell"):
			var cut := Mo.bite(x.mesh, o.s * x.transform, o.at, o.r * .88, o.sd, o.rag)
			if cut:
				x.mesh = cut
			else:
				x.queue_free()
		elif (x is Decal or x.has_meta("open")) and _in(o, x.position):
			x.queue_free()
	# what you see in it, and the broken edge of the bone round it
	var back: Transform3D = o.s.affine_inverse()
	var raw := Mo.bowl(was[1], o.at, o.r, o.sd, o.rag, o.u, back, p.h)
	var rim: PackedVector3Array = raw.get_meta("rim") if raw else PackedVector3Array()
	var bed: PackedVector3Array = raw.get_meta("bed") if raw else PackedVector3Array()
	_put(p, raw, back, Mo.raw_meat(true))
	_put(p, Mo.bite(was[2], o.s, o.at, o.r * .955, o.sd, o.rag, 1.25, was[3]), Transform3D.IDENTITY, Mo.shadeless(Mo.both(Mo.mat(0xb9a380, "bone"))))
	p.caved.append(o)
	_bits(p, o, rim, bed)


## where the hole is and what shape it has. s: squeezes the head so that a long hole becomes a round one
static func _hole(p, all: PackedFloat32Array, pt, n: Vector3, hard: float) -> Dictionary:
	var h: Vector3 = p.h
	var into: Vector3 = (p.tf.basis.inverse() * n).normalized()
	var l: Vector3 = p.tf.affine_inverse() * pt if pt != null else -into * h
	var u := (l / h).normalized() * .75 - into * .25
	u += Vector3(randf() - .5, randf() - .5, randf() - .5) * .3
	u.y = maxf(u.y, -.3) # below that is the neck
	u = u.normalized()
	var ls: float = Mo.under(all, u * .001) + .001 # how far the skin is from the middle
	# how deep it goes: 1 is to the middle. A second blow on the same spot goes deeper
	var big := clampf((hard - .8) / (BLAST - .8), 0.0, 1.0)
	var k := lerpf(.58, .98, big) + randf_range(-.08, .1)
	for o in p.caved:
		if o.u.dot(u) > .7:
			k = maxf(k, o.k + .22)
	k = clampf(k, .5, 1.15)
	# wide and flat, or narrow like a pit
	var most := (1.0 - (1.0 - k) * (1.0 - k)) / (2.0 * maxf(1.0 - k, .05)) * .95
	var r := ls * clampf(k * randf_range(1.08, 1.7), k * 1.06, maxf(k * 1.06, minf(most, 1.6)))
	var long := randf_range(1.0, 1.5)
	var b := Basis(p.who._up_to(u)) * Basis(Vector3.UP, randf() * PI)
	var sq := b * Basis.from_scale(Vector3(1.0 / long, 1.0, pow(long, .6))) * b.inverse()
	var top := u * ls
	return {u = u, k = k, ls = ls, at = top + u * (r - ls * k), r = r, sd = randf() * 9.0, rag = randf_range(.16, .5), s = Transform3D(sq, top - sq * top)}


static func _in(o: Dictionary, at: Vector3) -> bool:
	return (o.s * at).distance_to(o.at) < o.r


static func _put(p, mesh: Mesh, tf: Transform3D, m: Material) -> void:
	for o in p.caved: # a little of both stays where two holes meet, or there would be a gap
		if mesh:
			mesh = Mo.bite(mesh, o.s * tf, o.at, o.r * .88, o.sd, o.rag)
	if not mesh:
		return
	var i := Mo.add(p.node, mesh, m)
	i.transform = tf
	p.who._skin_layer(i)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the skin over it does that
	i.set_meta("shell", true)


## is there brain at this spot, or only the face and the throat?
static func brainy(at: Vector3, h: Vector3) -> float:
	return smoothstep(-.42, -.12, at.y / h.y) * smoothstep(.8, .45, at.x / h.x)


## splinters of bone along the edge, and lumps in the hole: brain, meat, or teeth
static func _bits(p, o: Dictionary, rim: PackedVector3Array, bed: PackedVector3Array) -> void:
	var back: Transform3D = o.s.affine_inverse()
	var bone := Mo.mat(0xb9a380, "bone")
	if rim.size() > 0:
		var flare := randf_range(-.9, .7) # driven in, or standing out
		for i in randi_range(1, 7):
			var at: Vector3 = back * rim[randi() % rim.size()]
			if _gone(p, o, at):
				continue
			var side: Vector3 = at - o.u * at.dot(o.u)
			side = side.normalized()
			var long: float = o.ls * randf_range(.14, .36)
			var d: Vector3 = (o.u * randf_range(.3, 1.0) + side * (flare + randf_range(-.3, .3))).normalized()
			var b := Basis(p.who._up_to(d)) * Basis(Vector3.UP, randf() * TAU)
			_lump(p, Mo.cyl(.1, 1.0, 1.0, 4), bone, Transform3D(b * Basis.from_scale(Vector3(long * randf_range(.2, .4), long, long * .09)), at * .97 + d * long * .3))
	for i in randi_range(2, 7) if bed.size() > 0 else 0:
		var at: Vector3 = back * bed[randi() % bed.size()]
		if _gone(p, o, at):
			continue
		var b := Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
		if randf() < brainy(at, p.h):
			_lump(p, Mo.rock(i % 6), Mo.mat([0x8f544e, 0x7c403b, 0x9c5f58, 0x5e0b10][randi() % 4], "flesh"), Transform3D(b * Basis.from_scale(Vector3(.14, .09, .11) * o.ls * randf_range(.6, 1.4)), at))
		elif at.x > 0.0 and randf() < .6:
			_lump(p, Mo.box(.055, .13, .05), Mo.mat(0xcfc3a0, "bone"), Transform3D(b * Basis.from_scale(Vector3.ONE * o.ls), at + o.u * o.ls * .05))
		else:
			_lump(p, Mo.rock(i % 6), Mo.flesh(i), Transform3D(b * Basis.from_scale(Vector3(.17, .09, .12) * o.ls * randf_range(.6, 1.4)), at))


static func _gone(p, o: Dictionary, at: Vector3) -> bool:
	return p.caved.any(func(x): return x != o and _in(x, at))


static func _lump(p, mesh: Mesh, m: Material, tf: Transform3D) -> void:
	var i := Mo.add(p.node, mesh, m)
	i.transform = tf
	p.who._skin_layer(i)


## what flies out of this hole
static func spill(p) -> Array:
	var u: Vector3 = p.caved.back().u
	var l := []
	if u.x > .45 and u.y < .5: # the face
		l = ["teeth", "meat", "meat", "jaw" if u.y < .05 else "eye"]
		if randf() < .5:
			l.append(["teeth", "eye", "skull"].pick_random())
	else:
		l = ["skull", "brain", "meat"]
		for i in randi_range(0, 2):
			l.append(["skull", "brain", "meat"].pick_random())
	return l


# ---------------------------------------------------------------- nothing left

## the whole head is all over the place
static func explode(p, n: Vector3, hard: float) -> void:
	var f = p.who
	var g = f.g
	var at: Vector3 = p.b.p
	var man: bool = f.kind == "man"
	var z: float = p.h.y / .12
	if not p.loose:
		if p.j2:
			p.j2.dead = true
			p.j2 = null
			f.sim.stir = true
		f._torn(p, false)
	p.loose = true
	p.gone = true
	var l := ["skull", "skull", "brain", "meat", "meat", "teeth", "eye"]
	if randf() < .7:
		l.append("jaw")
	for i in randi_range(3, 7):
		l.append(["skull", "brain", "meat", "meat", "teeth"].pick_random())
	if randf() < .5:
		l.append("eye")
	var far := clampf(sqrt(hard / BLAST), .8, 1.8)
	for w in l: # every piece its own way, but more of them away from the blow
		var d := Vector3(randf() - .5, randf() * .7, randf() - .5).normalized() + Vector3(n.x, 0, n.z) * .5
		f._gib(w, at + Vector3(0, .05, 0) * z, d * far * 1.3, .3, randf_range(.6, 1.15))
	for i in 4:
		var d := Vector3(randf() - .5, randf() * .5, randf() - .5).normalized()
		g.fx.spray(at, 34, (4.2 if man else 6.5) * far, d)
	g.fx.crumbs(at, 90, 5.0 * far, Vector3.UP)
	g.fx.pool(at, .55 if man else 1.3)
	for i in randi_range(3, 6):
		var a := randf() * TAU
		g.fx.pool(at + Vector3(cos(a), 0, sin(a)) * randf_range(.5, 1.5) * z, randf_range(.1, .25) * z)
	p.b.v = Vector3.ZERO
	f.sim.drop(p.b)
	p.b = null
	p.node.visible = false
