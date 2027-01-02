extends RefCounted
## The dead and what was torn off them take the same blows as the living: wounds, broken bones, limbs cut off at the next
## joint, heads that burst. What has no joint left is chopped in two, and the halves into bits.
## On the dead blunt blows add up (`pulp`). The living are not touched by any of this.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const Mo := preload("res://scripts/models.gd")
const Ma := preload("res://scripts/machine.gd")
const Bones := preload("res://scripts/bones.gd")
const Skull := preload("res://scripts/skull.gd")
const Pierce := preload("res://scripts/pierce.gd")


## all torn off parts around this spot
static func near(g, at: Vector3, far: float) -> Array:
	var l := []
	for f in g.foes + [g.me]:
		if not f.on:
			continue
		for n in f.P:
			var p = f.P[n]
			if p.loose and not p.gone and p.b and not p.b.held and p.b.p.distance_to(at) < far + p.b.br:
				l.append(p)
	return l


## what stands behind it when it is hit: the ground, or only its own weight
static func behind(p) -> float:
	var f = p.who
	return f.C.M if p.b.p.y - f.sim.ground_at(p.b.p.x, p.b.p.z) < p.b.br + .1 else p.m * 2.0


## is this the blow that bursts it? A part whose bone is broken already needs half as much
static func gives(p, h: Dictionary, need: float) -> bool:
	var share: float = h.E0 / need
	if share < .05 or p.smashed >= 11:
		return false
	p.pulp += share * (2.0 if p.broke else 1.0)
	if p.pulp < 1.0:
		return false
	p.pulp = 0.0
	return true


## how far one cut goes through a bone that lies on the ground. It cannot give way there, and a broken one is half off
static func chops(q: Dictionary) -> float:
	return 1.0 if q.state == "broken" else clampf(q.f * 2.0, .45, .9)


## a blow on a part that hangs on nobody any more. w: what hits it, as for R.strike(), cut: the way the edge lies
static func hit(p, by: Dictionary, pt: Vector3, n: Vector3, m: float, v: float, w: Dictionary, edged := false, cut := Vector3.ZERO) -> Dictionary:
	var f = p.who
	var g = f.g
	f.wake()
	var h: Dictionary = f.strike_at(p, pt, w, m, v, p.b.to_l(pt).z, (p.b.q * Vector3.RIGHT).dot(n) > .2)
	h.edged = edged
	p.cool = f.sim.time + .12
	if h.E0 < 5.0:
		return h
	if f.bony:
		Bones.scrap(f, p, pt, n, h)
		return h
	var sharp: bool = w.sharp > 0.0
	var need: float = R.BURST[f.kind].get(p.n, R.BURST[f.kind].limb) * (f.C.size * f.C.size if f.gob else 1.0)
	var bursts: bool = not sharp and gives(p, h, need)
	f._hit_sound(p, pt, h, bursts)
	if h.has("fell"):
		f.strip(h.fell.slot)
	if bursts:
		burst(p, n, Ma.name_of(by), pt, h.E0 / need)
		return h
	var broken := false
	for q in h.out:
		if q.q.bone and q.q.brk < 1e6 and q.state in ["cracked", "broken"]:
			p.crk += chops(q) if edged else clampf(q.f, .2, .8) if q.f > 0.0 else .5
			if p.crk >= 1.0:
				q.state = "broken"
		broken = broken or (q.q.bone and q.state == "broken")
	if edged and p.crk >= 1.7:
		h.severed = true
	p.broke = p.broke or broken
	p.dmg = minf(1.0, p.dmg + .3)
	f._mark(p, pt, n, h, cut, broken)
	if h.through and not h.severed and not edged:
		var run := Pierce.line(f, p, pt, n)
		if run:
			Pierce.show(f, p, run, h, 0.0)
	if h.pierced:
		g.fx.spray(pt, int(8 + minf(20.0, h.depth * 90.0)), 1.5, -n)
	if h.severed:
		cut_off(p, pt, n, cut)
	return h


## the blade goes through: the joint above it, the joint below it, or right across
static func cut_off(p, pt: Vector3, n: Vector3, cut: Vector3) -> void:
	p.crk = 0.0
	if p.j2:
		return split(p, n)
	for k in p.kids:
		var q = p.who.P[k]
		if q.j2 and not q.gone:
			return split(q, n)
	halve(p, pt, n, cut)


## one loose part comes off another
static func split(p, n: Vector3) -> void:
	p.j2.dead = true
	p.j2 = null
	p.who.sim.stir = true
	p.who._torn(p, true)
	p.b.v += Vector3(n.x, .8, n.z) * .8
	p.who.say("The %s comes off." % R.label(p.n))


static func burst(p, n: Vector3, what: String, pt = null, hard := 1.0) -> void:
	var f = p.who
	var g = f.g
	var at: Vector3 = p.b.p
	f.say("The %s crushes the %s." % [what, p.b.pt.get("name", R.label(p.n))])
	g.shake = maxf(g.shake, .12)
	if p.smashed >= 8:
		return apart(p, n, pt, hard)
	_mess(f, at, n, 1.0)
	p.smashed = 9
	p.broke = true
	p.dmg = 1.0
	if p.n == "head":
		if not Skull.blow(p, pt, n, hard):
			_bits(f, Skull.spill(p), at, n)
		return
	f._rip(p, n)
	_bits(f, ["meat", "meat"], at, n)


static func _has_open(x: Node) -> bool:
	return x.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.has_meta("open"))


## it was pulp already. A limb is gone now, a head breaks once more, a trunk only loses more of itself
static func apart(p, n: Vector3, pt = null, hard := 1.0) -> void:
	var f = p.who
	if p.n == "head":
		_mess(f, p.b.p, n, 1.3)
		var at: Vector3 = p.b.p
		if not Skull.blow(p, pt, n, hard):
			_bits(f, Skull.spill(p), at, n)
		return
	_mess(f, p.b.p, n, 1.3)
	if not p.limb:
		p.smashed += 1
		f._rip(p, n)
		_bits(f, ["guts" if p.n == "belly" else "ribs", "meat", "meat"], p.b.p, n)
		return
	if not p.loose:
		f.sever(p.n, Vector3.ZERO)
	for k in p.kids:
		if f.P[k].j2 and not f.P[k].gone:
			split(f.P[k], n)
	_bits(f, ["meat", "meat", "meat", "meat"], p.b.p, n)
	_gone(p)


static func _gone(p) -> void:
	p.loose = true
	p.gone = true
	p.who.sim.drop(p.b)
	p.b = null
	p.node.visible = false


static func _mess(f, at: Vector3, n: Vector3, loud: float) -> void:
	f._splash(at, loud)
	f._tear(at, .92 if f.kind == "man" else .6, .7)
	f.g.fx.spray(at, 50, 3.0 if f.kind == "man" else 5.0, _up(n))
	f.g.fx.pool(at, .3 if f.kind == "man" else .9)
	f.g.fx.crumbs(at, 24, 3.2, _up(n))


## whatever lies on the ground can only fly up from there
static func _up(n: Vector3) -> Vector3:
	return Vector3(n.x, maxf(.5, n.y), n.z).normalized()


static func _bits(f, l: Array, at: Vector3, n: Vector3) -> void:
	for w in l:
		f._gib(w, at + Vector3(0, .06, 0), _up(n) * .6, .35, randf_range(.75, 1.05))


# ---------------------------------------------------------------- chopped in two

## nothing hangs on it any more: two pieces are left, each a thing of its own, and you see what was inside
static func halve(p, pt: Vector3, n: Vector3, cut: Vector3) -> void:
	var f = p.who
	var g = f.g
	var to: Transform3D = p.tf.affine_inverse()
	var l := to * pt
	var h: Vector3 = p.h
	var head: bool = p.n == "head"
	var ax := Vector3.UP
	var mid := Vector3(0, clampf(l.y, -.5 * h.y, .5 * h.y), 0)
	if head: # along the blade
		ax = to.basis * cut.cross(n)
		ax = ax.normalized() if ax.length() > .2 else Vector3.BACK
		mid = Vector3(0, .1 * h.y, 0)
		mid += ax * clampf((l - mid).dot(ax), -.3 * h.z, .3 * h.z)
	var hides: Array = f._hides(p).filter(func(q): return q[0].visible)
	var skin := hides.filter(func(q): return q[0].has_meta("skin"))
	var rest: Array = p.node.get_children().filter(func(x): return not x.has_meta("shell") and x.visible and (x is Decal or x.has_meta("open") or _has_open(x)))
	for x in p.node.get_children():
		if x.has_meta("shell"):
			hides.append([x, x.transform])
	var name: String = R.NAMES[R.base(p.n)]
	for s in [1.0, -1.0]:
		var d: Vector3 = ax * s
		var half: float = (.5 * (absf(ax.x) * h.x + absf(ax.y) * h.y + absf(ax.z) * h.z)) if head else (h.y - mid.y * s) * .5
		var c: Vector3 = mid + d * half
		var box: Vector3 = h * .8 * (Vector3.ONE - ax.abs() * .5) if head else Vector3(h.x * .75, half * .95, h.z * .75)
		var b: S.Body = g.make_loose({k = "gore", what = "half", size = 1.0, t = h.x * 150.0, box = box, kg = p.m * (.5 if head else half / h.y), head = head, big = f.kind != "man", name = "half a " + name}, p.tf * c, p.tf.basis.get_rotation_quaternion())
		var node: Node3D = g.mach.live[int(b.pt.id)].node
		var off := Transform3D(Basis.IDENTITY, -c)
		for q in hides:
			var left := Mo.chop(q[0].mesh, q[1], mid, -d)
			if left:
				var m := Mo.add(node, left, q[0].material_override)
				m.transform = off * q[1]
				m.layers = 2
		if not skin.is_empty():
			var face := Mo.slab(skin[0][0].mesh, skin[0][1], mid, -d, head)
			if face:
				var m := Mo.add(node, face, Mo.raw_meat())
				m.transform = off
				m.layers = 2
		for x in rest:
			if (x.position - mid).dot(d) > 0.0:
				var y: Node3D = x.duplicate()
				node.add_child(y)
				y.transform = off * x.transform
		b.v = p.b.v + p.tf.basis * d * .9 + Vector3(0, .7, 0)
		b.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 5.0
		b.damp = 3.0
		g.gib(b)
	g.fx.spray(pt, 26, 2.2, _up(n))
	g.fx.crumbs(pt, 8, 2.0, _up(n))
	f._tear(pt, 1.0 if f.kind == "man" else .7)
	f.say("The %s is cut in two." % p.b.pt.get("name", name))
	_gone(p)


## one of those halves is hit. Once more, and only lumps are left
static func chop(g, l, e: float, pt: Vector3, n: Vector3) -> void:
	var b: S.Body = l.body
	l.dam += e / (35.0 + 30.0 * b.m)
	g.sfx.play("hack" if l.dam >= 1.0 else "smack", minf(1.2, .5 + e / 200.0), pt, 1.1)
	g.fx.spray(pt, 14, 1.8, _up(n))
	if l.dam < 1.0:
		return
	var at := b.p
	var who = g.me # only its size matters here
	for w in (["skull", "brain", "meat"] if b.pt.head else ["meat", "meat"]):
		who._gib(w, at + Vector3(0, .05, 0), _up(n) * .5, .3, randf_range(.8, 1.1) * (2.2 if b.pt.big else 1.0))
	g.fx.crumbs(at, 16, 2.6, _up(n))
	g.fx.pool(at, .2)
	g.sfx.play("splash", .8, at, randf_range(1.0, 1.15))
	g.drop_thing(b)


# ---------------------------------------------------------------- stones, logs, and being thrown against something

## it was knocked by a thing, or flew against one. n: into the part, s: how fast, e: what was in it, kg: what is behind the thing
static func knocked(p, y: S.Body, pt: Vector3, n: Vector3, s: float, e: float, kg: float) -> void:
	if p.gone or not p.b or p.cool > p.who.sim.time:
		return
	# what comes down on it has the ground on the other side
	var m: float = kg if y.im > 0.0 and n.y < -.45 and kg > 12.0 else 2.0 * e / (s * s)
	if .5 * m * s * s < 40.0:
		return
	var w := {R = Ma.part_r(y.pt) if not y.pt.is_empty() else .3, M = 1e7, tough = p.who.tough, sharp = 0.0, hard = R.MATS.get(y.pt.get("mat", "Stone"), R.MATS.Oak).hard, blunt = 1.0}
	var edged: bool = y.fly and y.pt.get("k", "") == "axe"
	if y.pt.has("blade"):
		var t := Ma.Blades.tool(y, pt, y.vel_at(pt - y.p) - p.b.v)
		if t:
			Ma.Blades.strike(p.who, p, pt, t, n, m, s, .3, n)
			return
	if edged:
		w = R.WEAPONS.axe.w.duplicate()
		w.M = 1e7
		w.tough = p.who.tough
	hit(p, y.pt if not y.pt.is_empty() else {k = "ground", name = "ground"}, pt, n, m, s, w, edged, y.q * Vector3.UP if edged else Vector3.ZERO)
