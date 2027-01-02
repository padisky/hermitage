extends RefCounted
## One body: you, a man or the troll. Anatomy, wounds, pain, ragdoll, armour, and how it moves.
## The rules come from the browser version. The way it moves is new: feet stay where they are planted,
## the torso is a weight on springs, and a weapon hits whatever its blade really passes through.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const Mo := preload("res://scripts/models.gd")
const Ma := preload("res://scripts/machine.gd")
const Wi := preload("res://scripts/wield.gd")
const Heft := preload("res://scripts/heft.gd")
const Troll := preload("res://scripts/troll.gd")
const Bones := preload("res://scripts/bones.gd")
const Goblin := preload("res://scripts/goblin.gd")
const Builds := preload("res://scripts/builds.gd")
const Pierce := preload("res://scripts/pierce.gd")
const Scraps := preload("res://scripts/scraps.gd")
const Skull := preload("res://scripts/skull.gd")


class Part:
	var n := ""
	var who = null
	var leg := false
	var limb := false
	var h := Vector3.ZERO
	var m := 0.0
	var par := ""
	var kids: Array[String] = []
	var at := Vector3.ZERO
	var tf := Transform3D.IDENTITY
	var fp := Transform3D.IDENTITY
	var last := Transform3D.IDENTITY ## where it was one moment ago: for smooth pictures, and for the swing it keeps when he falls
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var b: S.Body = null
	var j2: S.Joint = null
	var node: Node3D = null
	var foot: Node3D = null
	var loose := false:
		set(x):
			loose = x
			if b:
				b.rare = true
	var gone := false
	var hang := false
	var dyn := false
	var broke := false
	var smashed := 0
	var caved := [] ## a head: where it is broken open, see skull.gd
	var pulp := 0.0 ## dead or torn off: how much of what it takes to burst it has had already
	var splint: Node3D = null ## sticks bound round a broken limb: it holds again, but not like before
	var mend := 0 ## how many nights the bone has had to grow together
	var crk := 0.0 ## how far its bone is cut or cracked through. At 1 it breaks
	var dmg := 0.0
	var holes: Array[Dictionary] = []
	var cool := 0.0:
		set(x):
			cool = x
			if b:
				b.rare = true
	var carved := 0 ## wounds that changed its shape
	var inside := {} ## bones and organs by name: the meshes you see in x-ray
	var hook := Vector3.INF ## a limp limb: where its joint was, and how fast the joint moved
	var hook_v := Vector3.ZERO


class Foot:
	var pos := Vector3.ZERO
	var from := Vector3.ZERO
	var lift := 0.0
	var sw := false
	var u := 0.0
	var y := 0.0
	var yaw := 0.0
	var heel := 0.0 ## how high the heel stands
	var h0 := 0.0
	var pit := 0.0 ## toes up or down
	var u0 := 0.0 ## where in the step it was lifted, and how high it was then
	var l0 := 0.0
	var wait := false


const MAN := {
	M = 84.0, shove = 900.0, blood = 5.0, fatal = 3.1, floor = 1.3, E = 420.0, D = .12, knock = .9, min = 25.0, tough = .035,
	hip = .95, spine = Vector3(0, .2, 0), neck = Vector3(.02, .42, 0), sh = Vector3(0, .35, .25), arm = .3, fore = .32,
	leg = Vector3(0, -.03, .1), thigh = .44, shin = .433, ankle = .045, wide = .1, size = 1.0,
	parts = {
		belly = ["", Vector3(0, .08, 0), Vector3(.12, .13, .17), 22.0], chest = ["belly", Vector3(0, .2, 0), Vector3(.13, .2, .2), 24.0],
		head = ["chest", Vector3(.02, .14, 0), Vector3(.1, .13, .09), 5.0], upperarm = ["chest", Vector3(0, -.14, 0), Vector3(.055, .17, .055), 2.5],
		forearm = ["upperarm", Vector3(0, -.17, 0), Vector3(.05, .2, .05), 2.0], thigh = ["belly", Vector3(0, -.21, 0), Vector3(.085, .24, .085), 8.0],
		shin = ["thigh", Vector3(0, -.23, 0), Vector3(.065, .25, .065), 4.0]},
}
const TROLL := {
	M = 1100.0, shove = 4200.0, blood = 120.0, fatal = 60.0, floor = 24.0, E = 9000.0, D = .4, knock = 1.05, min = 180.0, tough = 1.0,
	hip = 1.45, spine = Vector3(0, .75, 0), neck = Vector3(.38, .98, 0), sh = Vector3(.08, .72, .82), arm = .85, fore = .92,
	leg = Vector3(0, -.05, .34), thigh = .68, shin = .58, ankle = .13, wide = .36, size = 2.1,
	parts = {
		belly = ["", Vector3(.05, .35, 0), Vector3(.48, .45, .55), 300.0], chest = ["belly", Vector3(.05, .42, 0), Vector3(.48, .5, .7), 330.0],
		head = ["chest", Vector3(.16, .22, 0), Vector3(.38, .36, .33), 80.0], upperarm = ["chest", Vector3(0, -.4, 0), Vector3(.22, .45, .22), 50.0],
		forearm = ["upperarm", Vector3(0, -.45, 0), Vector3(.24, .55, .24), 45.0], thigh = ["belly", Vector3(0, -.33, 0), Vector3(.27, .38, .27), 60.0],
		shin = ["thigh", Vector3(0, -.32, 0), Vector3(.24, .38, .24), 45.0]},
}
const TROLL_HEAD := "head" ## the one with the hooked nose. "head_small" is the one that came with the body
const LIMIT := {chest = .3, head = .5, upperarm = 1.4, forearm = 1.5, thigh = 1.0, shin = 1.1}
## a limb that no muscle holds: how far it swings out, and how much the joint, sinews and flesh slow it down
const HANG := {upperarm = 1.0, forearm = 1.2, thigh = .9, shin = 1.2}
const HEAVY := 36.0
const AREA := {axe = .3, sword = .75, knife = .2}

var g # the game
var sim: S
var kind := "man"
var me := false
var on := true
var C := MAN
var P := {}
var root := S.Root.new()
var title := "The man"
var build := "" ## which of the four bodies he has: see builds.gd
var bony := false ## a skeleton: see bones.gd
var gob := false ## a goblin: see goblin.gd
var job := {} ## what a goblin is working at with its hands: at, along
var snap := 0.0 ## it bites: so many seconds are left of it
var tough := .035
# where and how it stands
var yaw := 0.0
var y := 0.0
var vy := 0.0
var ground := true
var look := Vector3.RIGHT
var walk := 0.0
var gait := 0.0
# condition
var blood := 5.0
var bleed := 0.0
var hurt := 0.0
var pain := 0.0
var sore := 0.0
var will := 1.0
var weak := 1.0
var limpy := 0.0
var flinch := 0.0
var bad := {}
var crawl := false
var rag := false
var dead := false
var crip := false
var out := 0.0
var up := 0.0
var dying := 0.0
var pin := false
var knocked := 0
var blend := 0.0
var fell := false
var vmax := 0.0
var trip_t := 0.0
var wound := "chest"
var wound_at := Vector3.ZERO ## where on that part, and which way it faces
var wound_n := Vector3.RIGHT
var flames := {} ## parts that burn: for how many more seconds
var singe := {} ## how close the clothes on a part are to catching
var charred := {} ## how long each part has been in the fire
var soaked := 0.0 ## wet clothes do not catch
var fire_t := 0.0
var warm_t := 0.0
var beat := 0.0 ## the heart: blood comes in pushes
var gore := 0.0 ## how bloody the weapon is
var hand_side := 1
var still := 0.0
var lain := 0.0
var frozen := false
var mute := false
var cry_t := 0.0
var cry_l := 0.0
var cry_s := 0.0 ## until then nothing smaller interrupts it
var moan_t := 0.0
## the cries of a man: how bad it is, how loud, how long nothing smaller interrupts it, how long his mouth stays open
const CRY := {
	man_grunt = [0.0, .45, .25, .15], man_whimper = [.2, .9, .2, 0.0], man_heave = [.6, .6, .3, 0.0], man_letgo = [.6, .7, .15, .4],
	man_gurgle = [1.0, .8, .6, 9.0], man_hurt = [2.0, .75, .35, .35], man_hurtbad = [2.5, .95, .7, 1.2],
	man_scream = [3.0, 1.0, 1.8, 9.0], man_fire = [3.2, 1.05, 2.5, 9.0], man_limb = [3.5, 1.1, 2.5, 9.0], man_dying = [4.0, 1.0, 9.0, 1.2],
}
var pitch := 1.0
# fighting
var arm := ""
var arm_node: Node3D = null
var arm_dam := 0.0
var arm_p := {} ## the weapon itself, whole or what is left of it
var spurts: Array[Dictionary] = [] ## arteries that are open: p, at, n, t, k
var been := {} ## what is going through him already, and until when: it does not hit him a second time
var soon: Array[Dictionary] = [] ## something is on its way through him: what happens (f) when it gets there (t)
var shd := {}
var shd_node: Node3D = null
var worn := {}
var str := 1.0
var skill := 0.4
var act := {}
var guard := {}
var st := 100.0
var stun := 0.0
var shoved := 0.0 ## so long he slides back and cannot stand against it
var rip := 0.0
var kick := 0.0
var aim := Vector3.ZERO
var club: Node3D = null ## the troll's tree
var holds = null ## whom it has in its hand
var paws := {} ## the arms of a troll as real things: 1 the right one, with the club, -1 the left one
var duck := 0.0 ## how far he crouches on purpose: to sneak, or to beg
var stoop := 0.0 ## how far you bend down for a low blow
var blade := {}
var hold_r: Variant = null ## where the hands should be, when they do something else
var hold_l: Variant = null
var lost: S.Body = null
var brain := {}
# what the hands hold, as real things
var main_t: Wi.Tool = null
var off_t: Wi.Tool = null
var slide := 0.0 ## from the hand to the middle of the weapon
var elb := {1: ELBOW, -1: ELBOW * Vector3(1, 1, -1)} ## where the elbows point, seen from the breast
var off_x := -1.0 ## where on the weapon the other hand is, or not at all
var frame_o := Transform3D.IDENTITY
var posed_at := Vector3.ZERO
var goes := 0.0 ## how fast he wants to go
# movement of the body
var feet: Array[Foot] = [Foot.new(), Foot.new()]
var phase := 0.0
var ts := Vector3.ZERO ## torso: roll, twist, lean
var tv := Vector3.ZERO
var hip_y := .92
var hip_v := 0.0
var sway := 0.0
var v0 := Vector3.ZERO
var acc := Vector3.ZERO
var ez := {}
var shift := 0.0 ## weight: behind the back foot when you draw back, over the front foot in the blow
var shift_v := 0.0
var roll := 0.0 ## the pelvis tips to the leg that swings
var breath := 0.0
var idle := randf() * 100.0
var nod := Vector2.ZERO ## the head is thrown back or aside by a hit
var nod_v := Vector2.ZERO
var tone := 0.0 ## how much the muscles still hold in a fall
var head_q := Quaternion.IDENTITY
var arm_was := Transform3D.IDENTITY
var arm_is := Transform3D.IDENTITY
var shd_was := Transform3D.IDENTITY
var shd_is := Transform3D.IDENTITY
var at_was := Vector3.ZERO
var at_is := Vector3.ZERO
var arms_l := {} ## the hands from the shoulder, how fast they go, and what moves them
var arms_v := {}
var arms_o := {}
var arms_by := {}
var yv := 0.0 ## how fast he turns
var yaw_was := 0.0
var rv_was := Vector3.ZERO
var stance := 1.0 ## which foot is in front: 1 the one across from the weapon
var hips := 0.0 ## the hips turn first, the shoulders follow, then the arm
var hips_v := 0.0
var foot_v := Vector3.ZERO
var going := false
var stand := [Vector2(.02, .1), Vector2(.02, .1)]
var landed_ := false
var gap := 0.0 ## how high above the ground
var aim_is := Vector3.INF ## the aim, followed by the hands
var frame_a := 0.0


func _init(game, k: String, mine := false) -> void:
	g = game
	sim = g.sim
	kind = k
	me = mine
	C = TROLL if k == "troll" else MAN
	if k == "bones":
		kind = "man"
		bony = true
		title = "The skeleton"
		C = Bones.body()
	elif k == "goblin":
		kind = "man"
		gob = true
		title = "The goblin"
		C = Goblin.body()
	elif k == "man" and not mine:
		build = Builds.draw()
		C = Builds.body(build)
	blood = C.blood
	tough = C.tough
	hip_y = C.hip
	root.im = 1.0 / C.M
	root.force = C.shove
	root.on = true
	pitch = randf_range(.9, 1.1)
	for n in C.parts:
		var d: Array = C.parts[n]
		for s in (["_L", "_R"] if n in ["upperarm", "forearm", "thigh", "shin"] else [""]):
			var p := Part.new()
			p.n = n + s
			p.who = self
			p.leg = n == "thigh" or n == "shin"
			p.limb = s != ""
			p.par = d[0] + (s if d[0] in ["upperarm", "thigh"] else "")
			p.at = d[1]
			p.h = d[2]
			p.m = d[3]
			P[p.n] = p
	for n in P:
		if P[n].par != "":
			P[P[n].par].kids.append(n)
	_build()


# ---------------------------------------------------------------- bodies

func place(at: Vector3, yw: float) -> void:
	root.p = at
	root.pp = at
	y = at.y
	yaw = yw
	yaw_was = yw
	look = fwd()
	for i in 2:
		stand[i] = _stand(i)
		feet[i].pos = _home(i)
		feet[i].yaw = yaw
	pose(1.0 / 60.0)
	for n in P:
		var p: Part = P[n]
		var h := p.h
		var most := maxf(h.x, maxf(h.y, h.z))
		var mid := h.x + h.y + h.z - most - minf(h.x, minf(h.y, h.z))
		var r := mid * .96
		var k := most - r
		var ax := Vector3(0, k, 0) if most == h.y else Vector3(0, 0, k) if most == h.z else Vector3(k, 0, 0)
		var b := S.Body.new()
		b.part = p
		b.root = root
		b.damp = 2.2
		var c := _middle(p)
		b.ca = PackedVector3Array([c - ax])
		b.cb = PackedVector3Array([c + ax])
		b.cr = PackedFloat32Array([r])
		if gob and n == "head": # its neck comes from behind
			b.ca.append(Vector3(-.125, -.12, 0))
			b.cb.append(Vector3(-.06, -.06, 0))
			b.cr.append(.045)
		elif kind == "man" and n == "head":
			b.ca.append(Vector3(-.03, -.2, 0))
			b.cb.append(Vector3(-.015, -.12, 0))
			b.cr.append(.055)
		p.b = b
		b.p = p.tf.origin
		b.q = p.tf.basis.get_rotation_quaternion()
		sim.add(b)
		root.parts.append(b)
	sim.roots.append(root)


## the middle of a part is not always where its bone is: a belly sticks out to the front
func _middle(p: Part) -> Vector3:
	return C.mid.get(R.base(p.n), Vector3.ZERO) if build != "" else Vector3.ZERO


func remove() -> void:
	for n in P:
		var p: Part = P[n]
		if p.b:
			sim.drop(p.b)
		if p.node:
			p.node.queue_free()
		p.who = null
	sim.roots.erase(root)
	if arm_node:
		arm_node.queue_free()
	if shd_node:
		shd_node.queue_free()
	on = false


func fwd() -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


func right() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


## turns towards a direction: it takes a moment to get going and to stop. rate: how eager, most: rad/s
func turn_to(to: float, rate: float, most: float, dt: float) -> void:
	var want := clampf(angle_difference(yaw, to) * rate, -most, most)
	yv += (want - yv) * (1.0 - exp(-dt * rate * 2.6))
	yaw += yv * dt


## who he stands with
func side() -> String:
	return "me" if me else brain.get("clan", "dead" if bony else "goblins" if gob else "men" if kind == "man" else "troll")


## he wears it over everything else
func crown() -> void:
	var gold := Mo.mat(0xb08a30, "metal")
	var at: Node3D = P.head.node
	var ring := Node3D.new()
	ring.position = Vector3(0, .125, 0)
	ring.rotation.z = .06
	at.add_child(ring)
	Mo.add(ring, _ring(.118, .016), gold)
	for i in 8:
		var a := i * TAU / 8.0
		Mo.add(ring, Mo.cyl(0, .022, .085 if i % 2 else .12, 4), gold, Vector3(cos(a) * .118, .05, sin(a) * .118))


func pos() -> Vector3:
	return Vector3(root.p.x, y, root.p.z)


func arm_ok(s: String) -> bool:
	return not bad.has("arm_" + s) and not P["upperarm_" + s].loose and not P["forearm_" + s].loose


func leg_ok(s: String) -> bool:
	return not bad.has("leg_" + s) and not P["thigh_" + s].loose and not P["shin_" + s].loose


func arms() -> int:
	return int(arm_ok("R")) + int(arm_ok("L"))


func ready() -> bool:
	return on and not dead and not crip and not rag and out <= 0.0


func grit() -> float:
	return 100.0 * pow(will, .6)


func worn_kg() -> float:
	var t: float = shd.get("kg", 0.0)
	for s in worn:
		t += worn[s].kg
	return t


func free_part(p: Part, v: Vector3) -> void:
	var b := p.b
	if not b or not b.root:
		return
	b.root = null
	sim.stir = true
	b.set_mass(p.m, Ma.box_inertia(p.m, p.h))
	b.v = v
	b.w = Vector3.ZERO
	b.rest()


func _tie(p: Part) -> void:
	if p.par == "" or p.loose or p.j2 or not p.b or not P[p.par].b:
		return
	p.j2 = sim.joint("ball", P[p.par].b, p.b, p.b.to_w(-p.at))
	p.j2.lim = _loose_lim(p) if p.hang else LIMIT.get(R.base(p.n), 1.0)
	p.j2.bend = HEAVY


func _loose_lim(p: Part) -> float:
	return HANG.get(R.base(p.n), 1.0) * (1.5 if rag else 1.0)


## a push on one part. A light limb gives way only so far, the rest of the push goes into the trunk
func push(p: Part, j: Vector3) -> void:
	if not p.b or p.b.im <= 0.0:
		return
	var own_ := j.limit_length(p.m * (2.2 if p.limb else 4.0))
	sim.vpush(p.b, Vector3.ZERO, own_)
	var t: Part = P.belly if p.leg else P.chest
	if t != p and not p.loose and t.b and t.b.im > 0.0 and not t.loose:
		sim.vpush(t.b, Vector3.ZERO, j - own_)


## How much weight is behind this part of him when it is struck, kg. A body is not stiff: half of what hangs on it goes along at
## once, a quarter of what comes after that, and so on. n: which way the blow goes, kg: what comes at him
func behind(p: Part, n := Vector3.ZERO, kg := 0.0) -> float:
	if n.y < -.45 and kind != "troll": # from above it presses him against the ground
		if rag or crawl or kg > C.M * .5:
			return Heft.STILL
		return C.M
	var m := 0.0
	var todo := [[p, "", 1.0]]
	while not todo.is_empty():
		var x: Array = todo.pop_back()
		var q: Part = x[0]
		m += q.m * x[2]
		for k in q.kids + ([q.par] if q.par != "" else []):
			if k != x[1] and not P[k].loose and not P[k].gone:
				todo.append([P[k], q.n, x[2] * .5])
	return m


## does he keep his feet when he is pushed like this? High up it topples him sooner
func stands(j: Vector3, pt: Vector3) -> bool:
	var hold_ := (2.35 if kind == "man" else 1.05) * pow(str, .25) * (1.25 if not guard.is_empty() else 1.0) * lerpf(1.25, .9, clampf((pt.y - y) / (1.5 * C.size), 0.0, 1.0))
	return ((j * Vector3(1, 0, 1)).length() + .6 * maxf(0.0, -j.y)) / C.M < hold_


## a push of so many kg m/s at this spot moves the whole body by its weight: nothing of it is lost.
## He slides back, or it takes him off his feet and he flies. was: he already lay there before the blow
func carry(j: Vector3, pt: Vector3, was := false) -> void:
	var dv: Vector3 = j / C.M
	dv.y = maxf(dv.y, -2.0) # the ground is in the way
	if not rag:
		if stands(j, pt):
			root.v += dv * Vector3(1, 0, 1)
			if dv.length() > 1.0:
				shoved = maxf(shoved, .13 * dv.length())
				stun = maxf(stun, .16 * dv.length())
			return
		limp(root.v)
	var l := P.values().filter(func(p): return p.b and p.b.im > 0.0 and not p.loose)
	var m := 0.0
	var o := Vector3.ZERO
	var V := Vector3.ZERO
	for p in l:
		m += p.m
		o += p.b.p * p.m
		V += p.b.v * p.m
	if m <= 0.0:
		return
	o /= m
	if not was: # part of it may be in him already
		dv -= dv.normalized() * maxf(0.0, (V / m).dot(dv.normalized()))
		dv += Vector3(0, (dv * Vector3(1, 0, 1)).length() * .25, 0) # his feet leave the ground
	var spin: Vector3 = ((pt - o).cross(j) / (C.M * .17 * C.size * C.size)).limit_length(5.0)
	for p in l:
		p.b.v += dv + spin.cross(p.b.p - o)
	wake()
	if dv.length() > 2.5:
		fell = true
		vmax = 0.0
		if not dead:
			up = maxf(up, 1.3 + .12 * dv.length())


## limp limbs go along with the joint they hang from. Only what the joint speeds up or slows down swings them,
## otherwise every small twitch of the body would whip them about like paper
func _haul(dt: float) -> void:
	var go := (root.v - rv_was).limit_length(1.5) * Vector3(1, 0, 1) * .7 # most of a start or a stop it takes part in
	rv_was = root.v
	var dy := angle_difference(yaw_was, yaw)
	yaw_was = yaw
	for n in P:
		var p: Part = P[n]
		if not p.dyn or not p.j2 or not p.b or p.b.root or p.loose or p.gone or not p.j2.a.root:
			continue
		var o: Part = P[p.par]
		var at: Vector3 = o.tf * p.j2.la
		var d := at - p.hook # only what the pose does: the solver has already carried it along with the walk
		if d.length() > .6:
			p.hook_v = Vector3.ZERO
			continue
		var q := Quaternion(Vector3.UP, dy * .9)
		var v := d / dt
		var dv := (v - p.hook_v).limit_length(.6)
		p.hook_v = v
		for x in _below(p):
			if x.b and not x.b.root:
				x.b.p = at + q * (x.b.p + d - at)
				x.b.q = (q * x.b.q).normalized()
				x.b.v += go
		var r := p.b.p - at
		p.b.w += r.cross(-dv) * (.25 / maxf(.01, r.length_squared()))


## a broken limb is no longer moved by its muscles: it hangs from the joint and swings
func dangle(p: Part) -> void:
	p.hang = true
	for q in _below(p):
		q.dyn = true
		free_part(q, Vector3(root.v.x, 0, root.v.z))
		if q.j2:
			q.j2.lim = _loose_lim(q) if q.hang else q.j2.lim
		else:
			_tie(q)


## the broken limb that a splint would help: legs first
func to_splint() -> Part:
	for n in ["thigh_L", "thigh_R", "shin_L", "shin_R", "upperarm_R", "upperarm_L", "forearm_R", "forearm_L"]:
		var p: Part = P[n]
		if p.hang and not p.loose and not p.gone and not P[p.par].loose and not P[p.par].hang:
			return p
	return null


## sticks and cloth keep the bone straight. The limb obeys again, weakly
func splint(p: Part) -> void:
	p.hang = false
	p.crk = 1
	p.splint = Node3D.new()
	p.node.add_child(p.splint)
	var r: float = maxf(p.h.x, p.h.z) * 1.05
	for a in [.4, 2.3, 4.4]:
		Mo.add(p.splint, Mo.cyl(.014, .017, p.h.y * 1.7, 6), Mo.mat(0x6a5236, "wood"), Vector3(cos(a) * r, 0, sin(a) * r))
	for y_ in [-.55, 0.0, .55]:
		Mo.add(p.splint, Mo.cyl(r * 1.14, r * 1.14, .05, 10), Mo.mat(0x8d8470, "cloth"), Vector3(0, y_ * p.h.y, 0))
	for q in _below(p):
		if q != p and q.hang:
			break
		q.dyn = false
		if q.j2:
			q.j2.dead = true
			q.j2 = null
		if not rag and q.b:
			q.b.root = root
			q.b.im = 0.0
			q.b.ii = Vector3.ZERO
			q.b.rare = true
	sim.stir = true
	sim.joints = sim.joints.filter(func(j): return not j.dead)
	for s in ["L", "R"]:
		if not P["thigh_" + s].hang and not P["shin_" + s].hang and not P["thigh_" + s].loose and not P["shin_" + s].loose:
			bad.erase("leg_" + s)
		if not P["upperarm_" + s].hang and not P["forearm_" + s].hang:
			bad.erase("arm_" + s)
	hand_side = 1 if arm_ok("R") else -1
	if p.leg:
		limpy = maxf(limpy, .38)
	var was := crawl
	crawl = not leg_ok("L") or not leg_ok("R")
	if was and not crawl and not rag: # up from the ground, slowly
		blend = 1.0
		for n in P:
			P[n].fp = P[n].tf
		for i in 2:
			feet[i].pos = _home(i)
			feet[i].sw = false


func unsplint(p: Part) -> void:
	if p.splint:
		p.splint.queue_free()
	p.splint = null
	p.mend = 0


func _below(p: Part) -> Array[Part]:
	var l: Array[Part] = [p]
	var i := 0
	while i < l.size():
		for k in l[i].kids:
			if not P[k].loose and not P[k].gone:
				l.append(P[k])
		i += 1
	return l


func limp(v: Vector3) -> void:
	job = {}
	if rag:
		return
	if arm != "" and (dead or out > 0.0 or randf() < .5):
		disarm()
	act = {}
	guard = {}
	if not me and not shd.is_empty() and dead:
		drop_shield()
	rag = true
	root.on = false
	tone = .45 if dead else 1.0
	for n in P:
		var p: Part = P[n]
		var held: bool = p.b and p.b.root
		free_part(p, v)
		if held: # an arm in the middle of a blow swings on
			p.b.v += (p.vel - root.v * Vector3(1, 0, 1)).limit_length(5.0)
			p.b.w = p.spin.limit_length(9.0)
			p.b.damp = 2.2 + 5.0 * tone
	for n in P:
		_tie(P[n])
		if P[n].j2:
			P[n].j2.lim = _loose_lim(P[n]) if P[n].hang else P[n].j2.lim * (1.0 - .75 * tone)
			P[n].j2.bend = (14.0 if n.contains("arm") else 6.0) + 26.0 * tone


func sever(n: String, v: Vector3) -> void:
	var p: Part = P[n]
	if p.loose:
		return
	var l := _below(p)
	if P.head in l:
		_silence(.03)
	for q in l:
		free_part(q, v)
	if p.j2:
		p.j2.dead = true
		p.j2 = null
	for q in l:
		if q != p:
			_tie(q)
	for q in l:
		q.loose = true
		_as_thing(q)
	if bony: # a joint without flesh simply lets go
		p.b.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 9.0
		return
	_torn(p, true)
	p.b.w.z = -5.0
	g.fx.spray(p.b.p, 18, 2.6, v * .3)


## both ends of what was torn apart: meat, a bone, and an artery that pumps for a while
func _torn(p: Part, both_: bool) -> void:
	var u: Part = P[p.par]
	var skin: Material = null
	for m in p.node.get_children():
		if m is MeshInstance3D and m.has_meta("shape") and m.material_override is StandardMaterial3D:
			skin = m.material_override
			if skin.has_meta("torn"):
				skin = skin.get_meta("torn")
			break
	var r := minf(p.h.x, p.h.z) * (.62 if p.n == "head" else .95)
	var bone: float = r * (.3 if p.n == "head" else .34)
	var out := (p.tf.basis * p.at).normalized()
	var at := u.tf.affine_inverse() * (p.tf * -p.at)
	if p.n.begins_with("upperarm"): # a shoulder is open to the side, not downwards
		out = u.tf.basis * Vector3(0, .25, signf(at.z)).normalized()
	if not u.gone and u.node:
		var g1 := Mo.stump(r * 1.08, bone, skin)
		var n1 := (u.tf.basis.inverse() * out).normalized()
		g1.transform = Transform3D(_up_to(n1), at - n1 * r * (.9 if p.n.begins_with("upperarm") else 0.0))
		u.node.add_child(g1)
		_skin_layer(g1)
		spurts.append({p = u, at = g1.position, n = n1, t = 3.2, k = 1.0})
	if both_:
		var n2 := -p.at.normalized()
		var g2 := Mo.stump(r * 1.05, bone, skin)
		var end := -p.at - n2 * r * (.0 if p.n == "head" else .35)
		g2.transform = Transform3D(_up_to(n2), end)
		for q in _hides(p):
			var cut := Mo.chop(q[0].mesh, q[1], end, n2)
			if cut:
				q[0].mesh = cut
		p.node.add_child(g2)
		_skin_layer(g2)
		spurts.append({p = p, at = -p.at, n = n2, t = 1.6, k = .5})


## everything you see of a part from outside, clothes and armour too: [mesh, where it is in the part]
func _hides(p: Part) -> Array:
	var l := []
	for m in p.node.find_children("*", "MeshInstance3D", true, false):
		if m.has_meta("bone") or m.has_meta("open"):
			continue
		var tf: Transform3D = m.transform
		var o: Node = m.get_parent()
		while o != p.node:
			tf = o.transform * tf
			o = o.get_parent()
		l.append([m, tf])
	return l


static func _up_to(n: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, n) if n.y > -.999 else Quaternion(Vector3.RIGHT, PI))


static func _skin_layer(n: Node3D) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		m.layers = 2
		m.set_meta("open", true)
	if n is MeshInstance3D:
		n.layers = 2
		n.set_meta("open", true)


## the blow tears the body open: skin and cloth are gone where it hit, and you see what was behind them
func _rip(p: Part, n: Vector3) -> void:
	var u := -(p.tf.basis.inverse() * n)
	u.y *= .4
	u = u.normalized() if u.length() > .05 else Vector3.RIGHT
	var at := u * p.h * .95
	var r: float = minf(maxf(p.h.x, p.h.z), p.h.y) * 1.05
	var sd := randf() * 9.0
	var inner := false
	for q in _hides(p):
		var m: MeshInstance3D = q[0]
		var cut := Mo.bite(m.mesh, q[1], at, r * randf_range(.92, 1.08), sd)
		if not cut:
			m.visible = false
			continue
		if not inner and m.has_meta("shape"): # the raw inside of the hide
			inner = true
			_skin_layer(Mo.add(p.node, cut, Mo.both(Mo.flesh(1)), m.position, m.rotation, m.scale * Vector3(.95, .99, .95)))
		m.mesh = cut
	for w in p.inside:
		for b in p.inside[w]:
			b.visible = true
			if b.has_meta("bone"):
				b.remove_meta("bone")
			b.set_meta("open", true)
			b.material_override = Mo.mat(0xcdb48c, "bone") if w in ["Ribs", "Spine", "Skull"] or w.contains("one") else Mo.mat({Heart = 0x7a1420, Lung = 0x9c5550, Liver = 0x4a1210}.get(w, 0x96544c), "flesh")
	# torn meat around the hole
	var f := Basis(_up_to(u))
	for i in 9:
		var a := i * TAU / 9
		var o := f * Vector3(cos(a), 0, sin(a)) * r * randf_range(.75, 1.0)
		_skin_layer(Mo.add(p.node, Mo.rock(i), Mo.flesh(i), at * .72 + o, Vector3(randf(), randf(), randf()) * 3.0, Vector3(.35, .18, .28) * r * randf_range(.5, .9)))


func _gib(what: String, at: Vector3, n: Vector3, kg: float, size := 1.0) -> void:
	size = snappedf(size * (1.0 if kind == "man" else 2.6), .1)
	var t: float = {brain = 7.0, heart = 7.0, jaw = 5.0, eye = 2.5, teeth = 3.0, skull = 12.0, guts = 10.0, ribs = 14.0}.get(what, 8.0) * size
	var b: S.Body = g.make_loose({k = "gore", what = what, size = size, t = t, kg = kg * pow(size, 3), name = {skull = "piece of a skull", shell = "piece of a skull", meat = "lump of flesh", teeth = "few teeth"}.get(what, what)}, at + Vector3(randf() - .5, randf() - .3, randf() - .5) * .16 * size, Quaternion.from_euler(Vector3(randf(), randf(), randf()) * TAU))
	b.v = n * randf_range(1.0, 4.5) + Vector3(randf() - .5, randf_range(.3, 1.1), randf() - .5) * 3.4
	b.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 16.0
	b.damp = 3.0
	g.gib(b)


func _as_thing(p: Part) -> void:
	if p.b and p.b.pt.is_empty():
		p.b.pt = {k = "limb", name = ("your own " if me else "severed ") + R.NAMES[R.base(p.n)], mat = "Pine", t = p.b.cr[0] * 200.0, kg = p.m, id = -1}


func rise() -> void:
	rag = false
	blend = 1.0
	var c: Vector3 = P.belly.b.p
	y = sim.floor_at(c.x, c.z, maxf(sim.ground_at(c.x, c.z), c.y - .5 * C.size), .6 * C.size)[0]
	root.p = Vector3(c.x, y, c.z)
	root.v = Vector3.ZERO
	root.on = true
	vy = 0.0
	ts = Vector3.ZERO
	tv = Vector3.ZERO
	var f: Vector3 = P.chest.b.p - P.belly.b.p
	if not me and Vector2(f.x, f.z).length() > .1:
		yaw = atan2(-f.z, f.x)
	for i in 2:
		feet[i].pos = _home(i)
		feet[i].sw = false
	for n in P:
		var p: Part = P[n]
		if p.b:
			p.fp = Transform3D(Basis(p.b.q), p.b.p)
		if p.loose or p.dyn or p.gone:
			continue
		if p.j2:
			p.j2.dead = true
			p.j2 = null
		p.b.root = root
		p.b.im = 0.0
		p.b.ii = Vector3.ZERO
	sim.joints = sim.joints.filter(func(j): return not j.dead)


# ---------------------------------------------------------------- pain, blood, will

func own() -> String:
	return "your" if me else "his" if kind == "man" and not bony and not gob else "its"


func it() -> String:
	return "You" if me else title


func say(t: String) -> void:
	g.say(t[0].to_upper() + t.substr(1))


func _hurts(x: float) -> void:
	if bony:
		return
	pain += x
	sore += x * .42


func pass_out(text: String, sec: float) -> void:
	if dead or crip or bony:
		return
	if out <= 0.0:
		if cry_l < 3.0 or cry_t < sim.time:
			cry(2)
		else: # a scream breaks off
			_silence(.35)
	if not rag:
		limp(root.v)
	up = 0.0
	out = maxf(out, sec / sqrt(will))
	if text != "":
		say(text)


func finish(t: String) -> void:
	cry(4)
	act = {}
	guard = {}
	g.down(self, t[0].to_upper() + t.substr(1))


func vitals(dt: float) -> void:
	flinch = maxf(0.0, flinch - dt)
	soaked = 1.0 if sim.hills and y < -.3 and duck > .5 else maxf(0.0, soaked - dt * .03)
	if dead:
		return
	if bony:
		return Bones.live(self, dt)
	if kind == "man":
		_moan(dt)
	pain += (sore - pain) * dt * .045
	hurt = maxf(0.0, hurt - dt * .012)
	var left: float = (blood - C.fatal) / (C.blood - C.fatal)
	weak = clampf(.35 + left * 1.1, .2, 1.0)
	if dying > 0.0:
		dying -= dt
		if dying <= 0.0:
			dead = true
			limp(root.v)
			return finish("%s: the heart stops." % it())
	if crip:
		return
	if crawl and arms() == 0:
		crip = true
		limp(Vector3.ZERO)
		return finish("%s cannot move any more." % it())
	if out <= 0.0:
		if left < .28 / pow(will, .6):
			pass_out("%s %s from loss of blood." % [it(), "faint" if me else "faints"], 60.0)
		elif pain > grit():
			pass_out("%s %s out from the pain." % [it(), "pass" if me else "passes"], 8.0 + randf() * 5.0)
	else:
		out -= dt
		if out <= 0.0:
			out = 0.0
			if sore >= grit() * .92 or left < .28 / pow(will, .6):
				crip = true
				finish("%s will not get up again." % it())
			else:
				pain = minf(pain, grit() * .8)
				up = .2
				say("%s %s to." % [it(), "come" if me else "comes"])


func bleed_out(dt: float) -> void:
	_nap(dt)
	for q in soon.duplicate():
		if q.t <= sim.time:
			soon.erase(q)
			q.f.call()
	for q in spurts:
		q.t -= dt
		if q.p.gone or not q.p.node:
			q.t = 0.0
			continue
		var push: float = maxf(0.0, sin((3.2 - q.t) * 9.0)) * minf(1.0, q.t) * q.k
		if randf() < .25 + push:
			var o: Vector3 = q.p.tf * q.at
			for i in 2:
				g.fx.drop(o, q.p.tf.basis * q.n * (.5 + 2.9 * push) + Vector3(randf() - .5, randf() * .5, randf() - .5) * .6, .005 + randf() * .009)
	if not spurts.is_empty():
		spurts = spurts.filter(func(q): return q.t > 0.0)
	if bleed > 0.0 and blood > C.floor:
		var k := .32 if kind == "man" else 1.0
		blood -= bleed * dt * k
		bleed *= exp(-dt * (.025 if kind == "man" else .03))
		_run(dt, minf(2.0, bleed / R.BLEED * (5.0 if kind == "man" else 1.0)))
	if not dead and blood < C.fatal:
		dead = true
		limp(root.v)
		finish("%s %s bled too much." % [it(), "have" if me else "has"])


## what you see of the bleeding: drops, a jet with every heartbeat when it is bad, and a pool under who lies there
func _run(dt: float, much: float) -> void:
	var p: Part = P[wound]
	if p.gone:
		return
	var at := p.tf * wound_at
	var n := p.tf.basis * wound_n
	beat = fposmod(beat + dt * (1.7 if not dead else 0.0), 1.0)
	if randf() < dt * 7.0 * much:
		g.fx.drop(at, n * .35 + Vector3(randf() - .5, .1, randf() - .5) * .5, .004 + randf() * .007)
	if much > .9 and not dead and beat < .22:
		g.fx.drop(at, n * (1.5 + much * .7) * (1.0 - beat * 2.0) + Vector3(randf() - .5, .8, randf() - .5) * .35, .003 + randf() * .005)
	if rag and at.y - y < .6 * C.size and P[wound].b and P[wound].b.v.length() < .5:
		g.fx.feed(at, dt * .011 * much * (1.0 if kind == "man" else 4.0))


## a finished body that lies still costs nothing. Any real hit wakes it
func _nap(dt: float) -> void:
	if not rag or frozen or not (dead or crip):
		return
	var m := 0.0
	for n in P:
		if P[n].b:
			m = maxf(m, P[n].b.v.length())
	lain += dt
	# the longer he lies, the less a last twitch counts
	still = still + dt if m < minf(1.0, .25 + lain * .1) else 0.0
	if still > .45:
		frozen = true
		for n in P:
			var b: S.Body = P[n].b
			if b and not b.root and b.im > 0.0 and not b.held:
				b.asleep = {im = b.im, ii = b.ii}
				b.im = 0.0
				b.ii = Vector3.ZERO
				b.v = Vector3.ZERO
				b.w = Vector3.ZERO


func wake() -> void:
	still = 0.0
	lain = 0.0
	if not frozen:
		return
	frozen = false
	sim.stir = true
	for n in P:
		var b: S.Body = P[n].b
		if b and not b.asleep.is_empty():
			b.im = b.asleep.im
			b.ii = b.asleep.ii
			b.asleep = {}
			b.rest()


## what: a cry of its own instead of the usual one for this level, see CRY
func cry(lvl: int, what := "") -> void:
	if bony:
		return Bones.cry(self, lvl)
	if kind == "man":
		return _cry_man(lvl, what)
	if mute or P.head.gone or P.head.loose or (out > 0.0 and lvl < 4) or (cry_t > sim.time and lvl <= cry_l):
		return
	var l: Array = [["trollgrunt"], ["trollgrunt"], ["trollhurt"], ["roar"], ["trolldie"]][lvl]
	if dying > 2.5 and lvl > 0:
		l = ["man_gurgle"]
	cry_l = lvl
	cry_t = sim.time + [.25, .5, .7, 1.6, 9.0][lvl]
	mouth_t = sim.time + [.15, .3, .6, 1.4, 1.2][lvl]
	g.sfx.play(l.pick_random(), [.4, .55, .75, 1.0, .9][lvl] * 1.35, P.head.tf.origin, pitch * (.6 if l[0] == "man_gurgle" else 1.0))
	if lvl == 4:
		mute = true


func _cry_man(lvl: int, what: String) -> void:
	if mute or P.head.gone or P.head.loose or (out > 0.0 and lvl < 4):
		return
	var k: String = "man_" + (what if what != "" else ["grunt", "grunt", "hurt", "scream", "dying"][lvl])
	if dying > 2.5 and lvl > 0: # his throat is open, or his lungs are burnt
		k = "man_gurgle"
	var q: Array = CRY[k]
	if lvl < 4 and cry_t > sim.time:
		# a small cry waits for a worse one, and a long one is not begun anew
		if q[0] < cry_l and (q[0] < 1.0 or cry_s > sim.time) or q[0] == cry_l and (q[0] >= 3.0 or cry_s > sim.time):
			return
	cry_l = q[0]
	var n: float = g.sfx.voice(self, Goblin.VOICE[k] if gob else k, q[1], pitch)
	cry_t = sim.time + n
	cry_s = sim.time + minf(n, q[2])
	mouth_t = sim.time + minf(n, q[3])
	moan_t = n + randf_range(1.5, 4.0)
	if lvl == 4:
		mute = true


func _silence(sec := .1) -> void:
	g.sfx.hush(self, sec)
	cry_t = 0.0
	cry_s = 0.0
	mouth_t = minf(mouth_t, sim.time)


## whoever is badly hurt whimpers between his cries, and chokes when his throat is open
func _moan(dt: float) -> void:
	moan_t -= dt
	if moan_t > 0.0:
		return
	moan_t = .6
	if out > 0.0 or crip or act.has("W") or not flames.is_empty():
		return
	if dying > 2.5:
		cry(1)
		moan_t = minf(moan_t, 1.8)
	elif pain > grit() * (.5 if not me else .7) or crawl:
		cry(0, "whimper")
		if me:
			moan_t += 4.0


# ---------------------------------------------------------------- armour, weapons

func dress(slot: String, k: String) -> void:
	strip(slot)
	if k == "":
		return
	var nodes := []
	for n in R.SLOTS[slot]:
		var p: Part = P[n]
		if p.loose or p.gone:
			continue
		var m := Mo.armour(slot, k, n, build)
		p.node.add_child(m)
		nodes.append(m)
	if slot == "head":
		_hair(k == "leather")
	worn[slot] = {kind = k, slot = slot, kg = R.KIND[k].kg[slot], dam = 0.0, tears = [], nodes = nodes,
		name = {leather = "leather ", chain = "mail ", plate = "plate "}[k] + {head = "helmet", chest = "body armour", hands = "gloves", legs = "leg armour", feet = "boots"}[slot]}


func strip(slot: String) -> void:
	if worn.has(slot):
		for m in worn[slot].nodes:
			m.queue_free()
		worn.erase(slot)
		if slot == "head":
			_hair(true)


## hair goes away under a closed helmet, or it would stick out through the iron
func _hair(on: bool) -> void:
	for c in P.head.node.get_children():
		if c.has_meta("hair"):
			c.visible = on


## what he strikes with. Broken weapons are shorter, lighter and weaker
func gun(thrust := false) -> Dictionary:
	return R.weapon(arm, arm_p.get("cut", Vector2(0, 1)), thrust)


func _pole() -> bool:
	return arm == "spear" and gun().len > 1.3


## w: the name of a weapon, or a thing that lay around
func give_arm(w) -> void:
	arm_p = ({} if w == "" else R.arm_item(w)) if w is String else w
	var k: String = arm_p.get("k", "")
	if arm_node:
		arm_node.queue_free()
		arm_node = null
	arm = k
	arm_dam = 0.0
	gore = 0.0
	ez.erase("main")
	blade = {}
	if k != "":
		arm_node = Mo.part(arm_p)
		g.world.add_child(arm_node)


func disarm(thrown := false) -> S.Body:
	if arm == "":
		return null
	var tf := arm_node.global_transform
	var k := arm_p
	var worn_ := arm_dam
	give_arm("")
	var b: S.Body = g.make_loose(k, tf.origin, tf.basis.get_rotation_quaternion())
	g.mach.live[int(k.id)].dam = worn_
	b.v = root.v
	if arm_p.is_empty() and k.k == "torch":
		g.fire.dropped(b)
	_let_go(b, thrown)
	lost = b
	return b


## takes a loose weapon into the hand, as worn as it is
func take(b: S.Body) -> void:
	var l = g.mach.live.get(int(b.pt.id))
	var worn_: float = l.dam if l else 0.0
	var p: Dictionary = b.pt
	g.drop_thing(b)
	give_arm(p)
	arm_dam = worn_


## the weapon breaks where it is weakest. What stays in the hand is shorter, the rest flies off
func break_arm(n := Vector3.ZERO) -> void:
	if arm == "":
		return
	var l := R.halves(arm_p)
	var tf := arm_node.global_transform.orthonormalized()
	var L: float = gun().len
	var x := tf.basis.x
	var end := tf.origin - x * L * .5
	var what: String = arm_p.get("name", arm)
	var wood := R.SHAFT.has(arm) or arm == "stick"
	var at: Vector3 = end + x * (l[0].b[0] if not l[0].is_empty() else L * .4)
	g.sfx.play("snapwood" if wood else "snapchain", 1.1, at, 1.25 if wood else 1.5)
	if not wood:
		g.sfx.play("clang", .8, at, .8)
	g.fx.chips(at, 22, Color(.72, .56, .34) if wood else Color(1, .82, .48), 3.0, not wood)
	var red := gore
	give_arm(l[0] if not l[0].is_empty() else "")
	if red > 0.0:
		bloody(red)
	if not l[1].is_empty():
		var b: S.Body = g.make_loose(l[1], end + x * (L - l[1].b[0] * .5), tf.basis.get_rotation_quaternion())
		b.v = root.v + n * 2.5 + Vector3(randf() - .5, 1.6 + randf(), randf() - .5) * 1.6
		b.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 26.0
		b.shy = sim.time + .3
	say("%s %s breaks%s" % [own(), what, ", but a piece stays in %s hand." % own().to_lower() if arm != "" else "."])
	if not act.is_empty():
		halt(.15)


## every hard stop wears the weapon
func wear(e: float, n := Vector3.ZERO) -> void:
	if arm == "":
		return
	arm_dam += e * 1.8 / R.ARMJ[arm]
	if arm_dam >= 1.0:
		break_arm(n)


func give_shield(k: String, col := 0x7a2428) -> void:
	if shd_node:
		shd_node.queue_free()
		shd_node = null
	shd = {}
	root.shield = k != ""
	off_t = null
	ez.erase("off")
	if k != "":
		shd = {k = "shield", kind = k, name = R.SHIELD[k].name, kg = R.SHIELD[k].kg, mat = R.SHIELD[k].mat, dam = 0.0, col = col}
		shd_node = Mo.part(shd)
		g.world.add_child(shd_node)


## what falls out of a hand falls past whoever stands right there
func _let_go(b: S.Body, thrown := false) -> void:
	for f in [self] if thrown else g.foes + [g.me]:
		if f == self or f.on and f.root.p.distance_to(root.p) < 1.6:
			for n in f.P:
				if f.P[n].b:
					sim.pass_through(b, f.P[n].b)


func drop_shield(thrown := false) -> S.Body:
	if shd.is_empty():
		return null
	var tf := shd_node.global_transform
	var s := shd
	give_shield("")
	var r: float = R.SHIELD[s.kind].R
	s.t = 5
	s.box = Vector3(.025, r, r)
	var b: S.Body = g.make_loose(s, tf.origin, tf.basis.get_rotation_quaternion())
	g.mach.live[int(s.id)].dam = s.dam
	b.v = root.v
	_let_go(b, thrown)
	return b


# ---------------------------------------------------------------- a blow lands

## which piece of armour is in the way at this spot, and if none, through which gap it went
func _armour_at(p: Part, l: Vector3, w: Dictionary) -> Dictionary:
	var sharp: bool = w.sharp > .3
	var edge := w.has("edge")
	var gap := {}
	for s in worn:
		if not R.SLOTS[s].has(p.n):
			continue
		var q: Dictionary = worn[s]
		# where armour opens was measured on the first body
		var c := R.covers(s, q.kind, p.n, l if build == "" else (l - _middle(p)) * (MAN.parts[R.base(p.n)][2] as Vector3) / p.h)
		if c == "":
			continue
		var torn := false
		if sharp:
			for t in q.tears:
				torn = torn or (t.n == p.n and t.l.distance_to(l) < t.r)
		if torn:
			gap = {name = q.name, spot = "tear"}
			continue
		if c != "yes" and ((sharp and not (edge and c == "eye slit")) or (not sharp and (c == "neck" or c == "open face"))):
			gap = {name = q.name, spot = c}
			continue
		return {q = q, gap = gap}
	return {gap = gap}


func strike_at(p: Part, pt: Vector3, w0: Dictionary, m: float, v: float, z: float, behind := false) -> Dictionary:
	var w := w0.duplicate()
	var l := p.b.to_l(pt)
	var man := kind == "man"
	if man:
		var at := l
		if gob:
			at = l * (MAN.parts[R.base(p.n)][2] as Vector3) / p.h
			if p.n == "head": # its neck does not come from below but from behind
				at = Vector3(l.x, l.y * 1.4, l.z)
			z /= C.size
		elif build != "":
			var b := R.base(p.n)
			z /= minf(1.0, p.h.z / MAN.parts[b][2].z)
			if b != "head":
				w.fat = build == "fat"
				w.lean = C.lean
				w.more = (C.flesh if w.fat else C.meat).get(b, 0.0) * (.5 if p.limb else 1.0) # on a limb the flesh gives way
		if not w.sharp > .3 and l.y > -.05 and p.n == "head":
			at.x = 0.0
		w.at = at
		z = clampf(z, -.2, .2)
		if p.n == "head" and l.y < -.118 and w.get("blunt", 0.0) > 0.0:
			w.blunt = 1.0
	var a := _armour_at(p, l, w)
	if a.has("q"):
		w.arm = R.KIND[a.q.kind]
	var old := {}
	if w.sharp > .3:
		for h in p.holes:
			if h.l.distance_to(l) < (.045 if man else .12):
				old = h
		if not old.is_empty():
			w.pre = old.d * .85
	var h := Bones.strike(self, p, w, m, v) if bony else R.strike(p.n, w, m / (C.size * C.size) if gob else m, v, z, behind)
	h.raw = .5 * m * v * v * w.M / (m + w.M)
	h.gap = a.gap
	h.old = not old.is_empty()
	if a.has("q"):
		var q: Dictionary = a.q
		h.piece = q
		q.dam += h.raw / R.KIND[q.kind].tough * (1.6 if h.pierced else 1.0)
		if h.pierced:
			q.tears.append({n = p.n, l = l, r = .05 if w.has("edge") else .032})
		g.fx.chips(pt, 3 if q.kind == "leather" else 7, Color(.44, .28, .19) if q.kind == "leather" else Color(1, .8, .4), 2.4, q.kind != "leather")
		if q.dam >= 1.0:
			h.fell = q
	if h.pierced and w.sharp > .3:
		if not old.is_empty():
			old.d = maxf(old.d, h.depth)
		else:
			p.holes.append({l = l, d = h.depth})
	return h


static func _names(h: Dictionary, states: Array) -> Array:
	var l := []
	for o in h.out:
		if not o.q.arm and states.has(o.state) and not l.has(o.n.to_lower()):
			l.append(o.n.to_lower())
	return l


static func join(l: Array) -> String:
	return "" if l.is_empty() else l[0] if l.size() == 1 else ", ".join(l.slice(0, -1)) + " and " + l[-1]


func describe(p: Part, h: Dictionary, by: Dictionary, sharp: bool) -> void:
	var who := "you" if me else title.to_lower() if title.begins_with("The") else title
	var t := "%s hits %s in the %s" % [Ma.name_of(by).capitalize() if by.has("k") else "It", who, R.label(p.n)]
	if not h.gap.is_empty():
		t += ", through the %s of the %s" % [h.gap.spot, h.gap.name]
	var thru := _names(h, ["pierced", "torn"])
	var brk := _names(h, ["broken"])
	var crk := _names(h, ["cracked"])
	var cru := _names(h, ["crushed"])
	for b in brk:
		thru.erase(b)
	if h.has("piece") and not h.pierced:
		t += ". The %s %s" % [h.piece.name, "stops the edge" if sharp else "takes the worst of it"]
	elif h.pierced:
		t += ", %s: %s" % ["right through" if h.has("run") else "%d cm deep" % maxi(1, roundi(h.depth * 100)), join(thru)]
	if not brk.is_empty():
		t += ". Broken: " + join(brk)
	if not cru.is_empty():
		t += ". Crushed: " + join(cru)
	elif not crk.is_empty():
		t += ". Cracked: " + join(crk)
	elif brk.is_empty() and not h.pierced:
		t += ". A bruise"
	if h.severed:
		t += ". It comes off"
	say(t + ".")
	if h.has("fell"):
		say("%s %s falls apart." % ["Your" if me else "The", h.fell.name])


func _hit_sound(p: Part, pt: Vector3, h: Dictionary, bursts := false) -> void:
	var troll := kind == "troll"
	var v := minf(1.3, .5 + h.raw / 480.0) * (.45 if bursts else 1.0) # burst() has its own sound
	var r := .7 if troll else 1.0
	var brk := false
	var crk := false
	if not bursts and h.out.any(func(o): return o.state == "crushed"):
		_splash(pt, .9)
	for o in h.out:
		if o.q.bone:
			brk = brk or o.state == "broken"
			crk = crk or o.state == "cracked"
	if h.has("piece"):
		var k: String = h.piece.kind
		g.sfx.play("clang" if k == "plate" else k, v * (.6 if h.pierced else .35 if not h.get("edged", false) else 1.0), pt, 1.15 if h.pierced else .92)
	var dull: bool = h.has("piece") and not h.pierced and not h.get("edged", false) and h.piece.kind in ["plate", "chain"]
	if dull:
		g.sfx.play("dullmetal", v, pt, r)
	var edged: bool = h.get("edged", false)
	var deep: bool = h.depth > C.D * .55
	if h.pierced and edged: # every cut is one of the recorded chops. The worse it is, the louder and deeper
		var bad := 3 if h.severed else 2 if brk else 1 if deep or crk else 0
		g.sfx.play("hack", [.95, 1.2, 1.4, 1.7][bad], pt, r * [1.14, 1.0, .95, .9][bad] * randf_range(.94, 1.06))
	elif h.pierced: # a point goes in: a short thud, and flesh that gives way
		g.sfx.play("stabdeep" if deep else "stab", v * .3, pt, r)
		g.sfx.play("tear", .9 if deep or brk else .65, pt, r * randf_range(1.15, 1.35))
	elif not dull and (not h.has("piece") or h.E0 > 60.0):
		g.sfx.play("smackdeep" if h.E0 > (3000.0 if troll else 170.0) else "smack", v, pt, r)
	if brk:
		# under a blade or a point it only adds to the recording
		g.sfx.play("bonebig" if h.E0 > (3200.0 if troll else 230.0) else "bone", minf(1.35, .8 + h.E0 / 500.0) * (.35 if h.pierced or bursts else 1.0), pt, r)
	elif crk:
		g.sfx.play("bone", .25 if h.pierced else .5, pt, r * 1.2)
	if h.severed:
		_tear(pt, r)
	if h.bleed > .2:
		g.sfx.play("gush", minf(.3, .1 + h.bleed * .15), pt, r) # blood runs under the blow, never over it


## a wound does what it does: bleeding, pain, broken limbs, death. Returns true when the thing that hit is done
func land(p: Part, a: S.Body, by: Dictionary, pt: Vector3, n: Vector3, m: float, v: float, h: Dictionary, o := {}) -> bool:
	wake()
	if bony:
		return Bones.land(self, p, a, by, pt, n, m, v, h, o)
	var sharp: bool = o.get("sharp", false)
	var full: bool = o.get("full", false)
	var by_hand: bool = o.get("by_hand", false)
	var melee: bool = o.get("melee", false)
	var man := kind == "man"
	var burst_at: float = R.BURST[kind].get(p.n, R.BURST[kind].limb) * (C.size * C.size if gob else 1.0)
	var bursts: bool = not sharp and (Scraps.gives(p, h, burst_at) if dead else h.E0 > burst_at and p.smashed < 8)
	var way: Vector3 = o.get("way", n)
	var thick: float = o.get("r", 0.0)
	if sharp and h.through and not p.limb and h.E0 > burst_at and p.smashed < 8 and Pierce.too_big(p, way, thick):
		bursts = true # thicker than he is: that leaves no hole
	_hit_sound(p, pt, h, bursts)
	if h.has("fell"):
		strip(h.fell.slot)
	if bursts:
		p.cool = sim.time + .7
		if p.smashed >= 8:
			Scraps.apart(p, n, pt, h.E0 / burst_at)
		else:
			burst(p, n, Ma.name_of(by), pt, h.E0 / burst_at)
		return true
	if melee:
		h.stuck = false
	var broken := false
	var chopped: bool = dead and h.get("edged", false)
	for q in h.out:
		if q.q.bone and q.q.brk < 1e6 and (q.state == "cracked" or chopped and q.state == "broken"):
			p.crk += Scraps.chops(q) if chopped else clampf(q.f, .2, .8) if h.get("edged", false) or q.f > 0.0 else .5
			if p.crk >= 1.0:
				q.state = "broken"
				q.f = 1.0
				if q.n == "Neck bone" and h.get("edged", false): # the second cut finishes what the first began
					p.crk = 2.0
		broken = broken or (q.q.bone and q.state == "broken")
	if p.crk >= 1.7 and h.get("edged", false) and p.limb and (man or dead) and not h.severed:
		h.severed = true
		for q in h.out:
			q.f = 1.0
			q.state = "broken" if q.q.bone else "pierced"
	# right through him, and out on the other side
	var run := {}
	if h.through and h.pierced and not h.severed:
		run = Pierce.line(self, p, pt, way)
		if run and a and not Pierce.drive(run, h, a, m, v, thick):
			run = {}
			h.through = false
			h.out[-1].f = .9
			h.out[-1].state = "torn"
	if run:
		h.run = run
		if a:
			been[a] = sim.time + run.get("gone", 1.0)
		h.bored = a != null and thick >= Pierce.WIDE and not h.get("edged", false)
		if h.bored and man:
			Pierce.takes(self, p, run, h, thick)
	if h.blunt and broken:
		if p.smashed > 0 and h.bleed == 0.0:
			h.bleed = .5 * sqrt(tough) * R.BLEED
		p.smashed = 1
	p.dmg = minf(1.0, p.dmg + (1.0 if h.severed else minf(.75, h.depth / C.D * .6 + .12) if h.pierced else minf(.35, h.E0 / C.E * .55)) + (.35 if broken else 0.0))
	p.broke = p.broke or broken
	p.cool = sim.time + (.12 if melee else .7)
	if h.pierced or h.E0 > 700.0 or man:
		describe(p, h, by, sharp)
	_mark(p, pt, n, h, o.get("cut", Vector3.ZERO), broken, 0.0 if melee or a == null else Ma.part_r(by))
	g.hud.layers(h.out)
	for q in h.out:
		if q.state != "untouched":
			for b in p.inside.get(q.n, []):
				b.material_override = Mo.mat(0xf01525, "flat")
	if h.pierced:
		# out of the wound, back along the way the blade came in
		g.fx.spray(pt, int(16 + minf(40.0, h.bleed * 60.0 + h.depth * 120.0)), 1.9 + minf(1.6, h.E0 / 220.0), -n)
	if run and a:
		h.stuck = not run.clean
	elif full and sharp:
		h.stuck = h.pierced and (not h.through or by.k == "spear") and h.depth > (.02 if by.k == "axe" else .045)
	var state := {}
	for q in h.out:
		if q.state != "untouched":
			state[q.n] = q.state
	var vc: float = m * v / (m + C.M)
	if run.get("clean", false): # the faster it is gone, the less it takes him along
		vc = minf(vc, m * v * (1.0 - run.keep) / C.M)
	var vel := Vector3(root.v.x + n.x * vc * .6, .2, root.v.z + n.z * vc * .6)
	var falls: bool = vc > C.knock and not crawl
	if o.has("j"):
		vel = root.v
		falls = not stands(o.j, pt)
	_reel(p, h, n)
	bleed += h.bleed + .7 * (.25 if man else 1.0) if h.severed else h.bleed * .6 if h.stuck else h.bleed
	hurt = minf(1.0, hurt + h.E0 / C.E)
	if h.pierced or h.severed or p.gone or wound == "":
		wound = p.n
		wound_at = p.tf.affine_inverse() * pt
		wound_n = -(p.tf.basis.inverse() * n)
	if me:
		g.me_hit(h.E0)
	var light: bool = by_hand and m < 20.0
	var end := ""
	if not dead:
		if state.get("Neck bone", "") == "broken":
			end = "The head comes off." if h.severed else "The neck breaks."
		elif p.n == "head" and (h.severed or state.has("Brain")):
			end = "A killing blow to the head."
		elif state.get("Spine", "") == "broken" and p.n == "chest":
			end = "The spine snaps between the shoulders."
		dead = end != ""
	# the heavy hits of machines, and of blades that kill or take something off
	if h.E0 > 900.0 or h.severed or end != "":
		g.heavy(self)
	var down := false if dead or crip else _injure(p, h, state, broken)
	if not rag and (end != "" or down or (h.stuck and not light) or falls):
		limp(vel)
		if down and end == "":
			up = maxf(up, 1.6)
		elif end == "" and not (h.stuck and not light):
			up = 2.4 if man else 3.6
			say("The blow knocks %s down." % ("you" if me else "him" if man and not gob else "it"))
	var through := false
	if h.severed:
		sever(p.n, Vector3(n.x * v * .4, 1, n.z * v * .4))
		if a:
			sim.pass_through(a, p.b)
		through = true
	elif melee or not a:
		pass
	elif run.get("clean", false):
		soon.append({t = 0.0, f = func(): a.v *= run.keep}) # in the middle of a step the solver would not listen
		_ignore_all(a)
		soon.append({t = sim.time + run.gone, f = func():
			been.erase(a)
			if sim.bodies.has(a) and a.stick.is_empty():
				for k in P:
					if P[k].b:
						sim.meet_again(a, P[k].b)})
		through = true
	elif h.through and full and not h.stuck:
		a.v *= sqrt(h.left / maxf(1.0, h.E0))
		_ignore_all(a)
		through = true
	elif h.stuck and full and light:
		# it stays in the wound and rides along
		var d := (a.v.normalized() if a.v.length() > .1 else -n)
		var half := long_half(a)
		if run or (half > 0.0 and by.k != "axe"): # so far in, or out again, as the blow was strong
			if half > 0.0:
				d = way
			var on: float = run.long + run.over if run else h.depth
			var back := Pierce.line(self, p, pt, d) if not run else {}
			if back: # what did not get through must not stand out either
				on = minf(on, back.long - .025)
			a.p += d * ((pt - a.p).dot(d) - half + on)
		else:
			a.p += d * h.depth * .8
		a.stick = {im = a.im, ii = a.ii, part = p, l = p.b.to_l(a.p), q = p.b.q.inverse() * a.q}
		a.im = 0.0
		a.ii = Vector3.ZERO
		a.v = Vector3.ZERO
		a.w = Vector3.ZERO
		a.fly = false
		through = true
	elif h.stuck:
		# held where it went in, and where it came out too, so that it stays in its hole
		for at in [pt, pt + way * run.long] if run else [pt]:
			var j := sim.joint("stab", a, p.b, at)
			j.depth = run.long + run.over if run else h.depth
			j.rate = maxf(2.0, v * .8)
			j.dir = a.q.inverse() * (way if run else n)
		if not light:
			pin = true
		through = true
		_ignore_all(a)
	if run:
		var show := func(): Pierce.show(self, p, run, h, thick, o.get("cut", Vector3.ZERO))
		if a and a.stick.is_empty(): # its point needs a moment to get there
			soon.append({t = sim.time + run.long / maxf(2.0, v), f = show})
		else:
			show.call()
	if h.severed or broken and h.E0 > 60.0 or h.pierced and h.depth > C.D * .9:
		cry(3, "limb" if h.severed and man else "")
	elif h.E0 > 25.0 or h.pierced:
		cry(2, "hurtbad" if man and (h.E0 > 60.0 or h.pierced and h.depth > C.D * .35) else "")
	if end != "":
		if man and p.n == "head": # no last moan from a split skull
			_silence(.06)
			mute = true
		finish(end)
	return through


func _ignore_all(a: S.Body) -> void:
	for n in P:
		if P[n].b:
			sim.pass_through(a, P[n].b)


## a wound interrupts what he was doing, and the blow really throws the torso round
func _reel(p: Part, h: Dictionary, n: Vector3) -> void:
	if dead:
		return
	var deep: float = minf(1.0, h.depth / C.D) if h.pierced else 0.0
	var q: float = minf(1.0, deep * .9 + minf(.6, h.E0 / C.E))
	var f := fwd().dot(n)
	var s := right().dot(n)
	var hi := {head = 1.5, chest = 1.0, belly = .6}.get(p.n, .7 if p.n.contains("arm") else .25) as float
	tv += Vector3(s * 9.0, (f if p.n.ends_with("_R") else -f if p.n.ends_with("_L") else s * .5) * 11.0, f * 10.0) * (.25 + q) * hi * (1.0 if kind == "man" else .35)
	var hd := {head = 1.0, chest = .4}.get(p.n, .15) as float
	nod_v += Vector2(-f, s) * -(3.0 + 13.0 * q) * hd
	hip_v -= (.5 + 2.2 * q) * (1.0 if kind == "man" else .3) * (1.5 if p.leg else 1.0)
	if q < .1:
		return
	flinch = maxf(flinch, (.3 + q * 1.3) * (.6 if kind == "man" else 1.0) / pow(will, .35))
	hurt = minf(1.0, hurt + deep * .18)
	if not act.is_empty() and act.t < act.W.hit and q > .2 and not me:
		act = {}
	if p.leg:
		limpy = minf(.7, limpy + deep * .6)


func _injure(p: Part, h: Dictionary, state: Dictionary, broken: bool) -> bool:
	var deep: float = minf(1.0, h.depth / C.D) if h.pierced else 0.0
	var arm_ := p.n.contains("arm")
	var organ := false
	var crk := false
	for o in h.out:
		organ = organ or (o.n in ["Lung", "Guts", "Heart", "Liver", "Throat", "Eye"] and o.f > .25)
		crk = crk or (o.q.bone and o.state == "cracked")
	_hurts((deep * 20.0 if h.pierced else minf(24.0, h.E0 / C.E * 46.0)) + (42.0 if h.severed else (30.0 if p.limb else 22.0) if broken else 8.0 if crk else 0.0) + (12.0 if organ else 0.0))
	for o in h.out:
		if o.n == "Throat" and o.f > .3 and dying <= 0.0:
			dying = 7.0 * pow(will, .6)
			say("The throat is cut open.")
		if o.n == "Heart" and o.f > .2 and (dying <= 0.0 or dying > 2.3):
			dying = 2.2 * pow(will, .8) * (1.0 if kind == "man" else 2.5)
			say("The heart is hit. %s %s seconds left." % [it(), "have" if me else "has"])
	var down := false
	var side := p.n.right(1)
	if p.leg and (h.severed or broken) and not bad.has("leg_" + side):
		bad["leg_" + side] = true
		down = true
		if not crawl:
			say("%s leg gives way." % own())
	if state.get("Spine", "") == "broken" and p.n == "belly":
		bad.leg_L = true
		bad.leg_R = true
		down = true
		say("The spine snaps at the waist. The legs go dead.")
	if arm_ and (h.severed or broken) and not bad.has("arm_" + side):
		var main := "R" if hand_side > 0 else "L"
		bad["arm_" + side] = true
		if side == main:
			if arm != "":
				disarm()
				say("%s %s the weapon." % [it(), "drop" if me else "drops"])
		elif not shd.is_empty():
			drop_shield()
			say("The shield slips off %s arm." % own())
	if (broken or h.severed) and p.splint:
		unsplint(p)
	if broken and not h.severed and p.limb and not p.hang and not p.loose:
		dangle(p)
	hand_side = 1 if arm_ok("R") else -1
	crawl = crawl or not leg_ok("L") or not leg_ok("R")
	if p.n == "head" and broken:
		down = true
		knocked += 1
		pass_out("The blow to the head knocks %s out." % ("you" if me else "it" if gob else "him"), 14.0 + 8.0 * knocked)
	return down


## the last flesh rips, a moment after the blow
func _tear(at: Vector3, r: float, loud := 1.5) -> void:
	var sfx = g.sfx
	var v := r * randf_range(.9, 1.1)
	g.get_tree().create_timer(.07).timeout.connect(func(): sfx.play("tear", loud, at, v))


## flesh and what is in it, squashed flat
func _splash(at: Vector3, v: float) -> void:
	g.sfx.play("splash", v, at, (1.0 if kind == "man" else .76) * randf_range(.92, 1.08))


## far too much for flesh and bone: the part bursts
## pt: where it was hit, hard: how many times what it takes
func burst(p: Part, n: Vector3, what: String, pt = null, hard := 1.0) -> void:
	var man := kind == "man"
	_splash(p.tf.origin, 1.35 if p.limb else 1.8)
	_tear(p.tf.origin, .92 if man else .6, .7)
	g.fx.spray(p.b.p, 90, 3.6 if man else 5.5, n)
	g.fx.pool(p.b.p, .5 if man else 1.2)
	p.smashed = 9
	g.heavy(self, .9)
	for l in p.inside.values():
		for b in l:
			b.material_override = Mo.mat(0xf01525, "flat")
	p.dmg = 1.0
	p.broke = true
	if not rag and not p.limb:
		limp(Vector3(root.v.x, -.5, root.v.z))
	if p.n == "head":
		_silence(.03)
		mute = true
		var at: Vector3 = p.b.p
		if not Skull.blow(p, pt, n, hard):
			for w in Skull.spill(p):
				_gib(w, at, n, .35, randf_range(.75, 1.05))
			g.fx.crumbs(at, 46, 4.2, n)
	else:
		_rip(p, n)
		var at: Vector3 = p.b.p - n * minf(p.h.x, p.h.z)
		for w in {chest = ["ribs", "heart", "meat", "meat", "meat"], belly = ["guts", "guts", "meat", "meat"]}.get(p.n, ["meat", "meat"]):
			_gib(w, at, -n * .5, .6, randf_range(.8, 1.15))
		g.fx.crumbs(at, 40 if not p.limb else 22, 3.4, -n)
	if p.limb:
		var side := p.n.right(1)
		var arm_ := p.n.contains("arm")
		bad[("arm_" if arm_ else "leg_") + side] = true
		if arm_ and arm != "" and side == ("R" if hand_side > 0 else "L"):
			disarm()
		hand_side = 1 if arm_ok("R") else -1
		if not p.dyn:
			dangle(p)
		_hurts(55.0)
		cry(3, "limb" if man else "")
		bleed += .35 if man else .9
		if not arm_:
			crawl = true
			limp(Vector3(root.v.x, -.3, root.v.z))
			up = maxf(up, 2.0)
		say("The %s crushes the %s to pulp." % [what, R.label(p.n)])
	else:
		var was := dead
		dead = true
		bleed = maxf(bleed, 2.0 if man else 4.0)
		var t := "The %s %s the %s." % [what, "flattens" if p.n != "head" else "bursts" if p.gone else "breaks open", R.label(p.n)]
		if was:
			say(t)
		else:
			finish(t)
	g.shake = maxf(g.shake, .22)


# ---------------------------------------------------------------- things that hit the body

const SPLINT := {Pine = 62.0, Oak = 72.0, Ironwood = 80.0, Iron = 75.0, Stone = 35.0}


static func ends(p: Dictionary) -> Array:
	var e := []
	var b: Dictionary = p.get("brk", {})
	if p.get("k", "") in ["log", "spear", "sword", "knife"] and p.get("sharp", 0) > 40 and b.get("hi") == null:
		e.append({ax = 0, sg = 1, sharp = p.sharp, splint = false})
	if not b.is_empty():
		for q in [["lo", -1], ["hi", 1]]:
			if b.get(q[0]) != null:
				e.append({ax = int(b.ax), sg = q[1], sharp = SPLINT.get(p.get("mat", "Oak"), 60.0), splint = true})
	return e


## the sharp end you would throw first: 1 or -1 along its length, 0 when it has none
static func tip(p: Dictionary) -> int:
	if Ma.flat(p):
		return 0
	var l := ends(p).filter(func(e): return e.sharp > 50 and e.ax == 0)
	for e in l:
		if not e.splint:
			return e.sg
	return l[0].sg if not l.is_empty() else 0


## half its length when it is long and thin, else 0
static func long_half(b: S.Body) -> float:
	if b.ca.size() > 0:
		return absf(b.ca[0].x) if b.ca[0].distance_to(b.cb[0]) > .25 else 0.0
	if b.bo.size() > 0 and b.bh[0].x > .12 and b.bh[0].x > 1.8 * maxf(b.bh[0].y, b.bh[0].z):
		return b.bh[0].x
	return 0.0


## every end that looks sharp is sharp: a carved point, or splinters. Which one is at this spot?
static func point_at(a: S.Body, pt: Vector3, n: Vector3, least: float) -> Dictionary:
	for e in ends(a.pt):
		var u := Vector3.ZERO
		u[e.ax] = e.sg
		var l := a.to_l(pt)
		var length: float = a.bh[0][e.ax] if a.bo.size() > 0 else absf(a.ca[0][e.ax]) + a.cr[0]
		if a.sub: # only the piece at the end of something that bends has the point
			length = Ma.Flex.length_of(a.pt) * .5
			l += a.off
		if l[e.ax] * e.sg > length - maxf(.12, Ma.part_r(a.pt) * 1.3) and (a.q * u).dot(n) > least:
			return e
	return {}


func contact(a: S.Body, p: Part, pt: Vector3, n: Vector3, v: float) -> bool:
	var t := sim.time
	var by := a.pt
	if me and (a.free_t > t or a.thrown > t or a.fly):
		return false
	if (a.door and rag) or by.is_empty() or p.loose or p.cool > t or blend > 0.0 or a.held:
		return false
	if been.get(a, 0.0) > t:
		return true
	if by.get("saw", false) and absf(Ma.Blades.rim(a)) > Ma.Blades.RIM:
		return true # it eats its way in, see blades.gd
	if _shield_stops(a, pt):
		g.Mind.hit_by(self, a, g)
		return true
	if by.has("blade"):
		var rel := a.vel_at(pt - a.p) - (p.b.v if rag or not p.b.root else root.v)
		var edge := Ma.Blades.tool(a, pt, rel)
		if edge and Ma.Blades.cut(self, a, p, pt, edge, rel):
			return true
	var ra := pt - a.p
	var m := 0.0
	var by_hand := a.thrown > t
	if by_hand:
		g.Mind.hit_by(self, a, g) # even a handle in the back is felt
	var mine := not by_hand and a.vel_at(ra).dot(n) < .35 * v
	var po := point_at(a, pt, n, .3 if by_hand and a.fly else .6)
	var pointed := not po.is_empty()
	var man := kind == "man"
	if mine and not rag and not pointed:
		if man and ground and p.leg and pt.y - y < .32 and not crawl and Vector2(root.v.x, root.v.z).length() > 2.3 and trip_t < t:
			trip_t = t + 3.0
			if randf() < .4:
				limp(Vector3(root.v.x * 1.1, .3, root.v.z * 1.1))
				up = 1.3
				say("%s %s over the %s and %s flat on %s face." % [it(), "trip" if me else "trips", Ma.name_of(by), "fall" if me else "falls", own()])
				return true
		return false
	# something heavy coming down crushes you against the ground: you cannot be pushed out of its way
	var bm: float = p.m * 1.6 if mine and rag and not pointed else 0.0
	var full: bool = by_hand and a.fly and (by.k == "axe" or (pointed and po.sharp > 50))
	if not full and .5 * v * v * (bm if bm > 0.0 else behind(p, n, 1e7)) < C.min * .9:
		return false # not even if it weighed tons
	m = Heft.at(sim, a, pt, n, v).kg
	if bm == 0.0:
		bm = behind(p, n, m)
	if not full and .5 * m * v * v * bm / (m + bm) < (minf(25.0, C.min) if by_hand else C.min):
		return false
	var edge: bool = by.k == "axe" and full
	var sharp := edge or pointed
	var way := n
	if pointed: # a point goes where it aims, whichever way the skin lies there
		way = Vector3.ZERO
		way[po.ax] = po.sg
		way = a.q * way
		var along := (a.vel_at(ra) - p.b.vel_at(pt - p.b.p)).dot(way)
		if not mine and a.im > 0.0 and along > v:
			v = along
			m = Heft.at(sim, a, pt, way, v).kg
	if full:
		m = a.m
		v = a.v.length()
	var loc := p.b.to_l(pt)
	var arms_: bool = R.WEAPONS.has(by.k)
	var w := {R = Ma.part_r(by), M = bm, tough = tough, sharp = .95 if edge else po.sharp / 100.0 if pointed else 0.0, hard = R.MATS.get(by.get("mat", "Stone"), R.MATS.Oak).hard}
	if not sharp and (man or by.k == "shield"):
		w.blunt = 1.0
	if pointed and po.splint:
		w.R = minf(.13, .1 if Ma.flat(by) else w.R)
	elif Ma.boxy(by):
		w.R = .4
	elif arms_ and sharp and not edge:
		w.R = R.WEAPONS[by.k].w.R if by.k != "sword" else .02
	if edge:
		w.edge = .1
		w.cut = .11
	elif sharp and arms_:
		w.cut = .07
		w.thin = true
	if sharp and arms_ and AREA.has(by.k):
		w.max = AREA[by.k]
	var h := strike_at(p, pt, w, m, v, loc.z + (0.0 if by_hand else (randf() - .5) * (.15 if man else .3)), (p.b.q * Vector3.RIGHT).dot(n) > .2)
	h.edged = edge
	if not mine:
		g.Mind.hit_by(self, a, g)
	return land(p, a, by, pt, n, m, v, h, {full = full, sharp = sharp, by_hand = by_hand, way = way, r = w.R})


func _shield_stops(a: S.Body, pt: Vector3) -> bool:
	if shd.is_empty() or rag or crawl:
		return false
	var v := a.v.length()
	if v < 2.5:
		return false
	var n := shd_node.global_transform.basis.x.normalized()
	var c := shd_node.global_position
	var dn := a.v.dot(n) / v
	if dn > -.2:
		return false
	var k := (pt - c).dot(n) / dn
	var q := pt - a.v / v * k
	if k < -.1 or k > 1.2 or q.distance_to(c) > R.SHIELD[shd.kind].R + .06:
		return false
	var all := Heft.at(sim, a, q, a.v / v, v)
	var e := .5 * all.kg * v * v
	soak(e, a.pt, {parry = false, shield = true, up = not guard.is_empty()}, q)
	if off_t:
		off_t.push(q, a.v.limit_length(20.0) * minf(all.kg, 6.0))
	if e > 700.0 * pow(str, .8) and all.kg > 6.0:
		return false
	if all.who.size() > 1 or all.who[0].all.size() > 1: # it is part of a machine
		soon.append({t = 0.0, f = func(): all.push(-all.kg * v * 1.18)})
	else:
		a.v = Vector3(a.v.x * -.18, .6, a.v.z * -.18)
	a.fly = false
	a.damp = 1.6
	a.thrown = 0.0
	_ignore_all(a)
	return true


# ---------------------------------------------------------------- fighting with direction

static func dir_of(x: float, y_: float, stab := false) -> Vector3:
	var n := Vector2(x, y_).length()
	if n < .3:
		return Vector3(0, 0, 1)
	return Vector3(x / n, y_ / n, 1.0 if stab else 0.0)


## where a guard has to be to meet a blow at that spot. side: where the weapon comes from, zero for a thrust
func cover(at: Vector3, side: Vector3) -> Vector2:
	var i := frame_o.basis.inverse()
	var p := i * (at - frame_o.origin)
	var d := i * side
	if shd.is_empty():
		return Vector2(d.z * 1.2, d.y * .9 + (p.y + .1) * .9 * (1.0 - absf(d.y))).limit_length(1.0)
	p += d * .2
	return Vector2((p.z + .06 * hand_side) / .42, (p.y + .12) / (.42 if p.y > -.12 else .5)).limit_length(1.0)


## is his shield, or the weapon he holds up, in the way between these two spots?
func covered(a: Vector3, b: Vector3, pad: float) -> bool:
	if off_t and off_t.live:
		var n := off_t.q * Vector3.RIGHT
		var k := (off_t.p - a).dot(n) / minf(-.01, (b - a).dot(n))
		return k > 0.0 and k < 1.0 and (a + (b - a) * k).distance_to(off_t.p) < off_t.ry + pad
	if guard.is_empty() or arm == "" or not main_t or not main_t.live:
		return false
	var s := S.seg_seg(a, b, main_t.hand(), main_t.tip())
	return (a + (b - a) * s.x).distance_to(main_t.hand().lerp(main_t.tip(), s.y)) < pad


## what blocking costs: stamina, and wood or steel
func soak(e: float, by: Dictionary, b: Dictionary, pt: Vector3) -> void:
	var cost: float = minf(45.0, e / 13.0) * (.25 if b.parry else 1.0) * (.7 if b.shield else 1.0)
	var wood: bool = b.shield and shd.mat == "Oak"
	g.sfx.play("shield" if wood else "clang" if b.shield else "parry", clampf(.25 + e / 230.0, .3, 1.1), pt)
	if b.parry:
		g.sfx.play("parry", .45, pt, 1.25)
	g.fx.chips(pt, 6 if wood else 10, Color(.86, .75, .54) if wood else Color(1, .82, .48), 3.0, not wood)
	g.shake = maxf(g.shake, .05 if me else .03)
	tv += Vector3(0, 0, -4.0) * minf(1.0, e / 200.0)
	if b.shield:
		shd.dam += e * Ma.tool_k(by, shd) / R.SHIELD[shd.kind].need
		if shd.dam >= 1.0:
			say("%s %s breaks to pieces." % [own(), shd.name])
			g.fx.chips(pt, 34, Color(.5, .3, .2), 3.4)
			g.sfx.play("snapwood" if wood else "snapchain", 1.0, pt)
			var tf := shd_node.global_transform.orthonormalized()
			var r: float = R.SHIELD[shd.kind].R
			for i in 4:
				var s := {k = "shard", name = "piece of a " + shd.name, mat = shd.mat, t = 3.0, box = Vector3(r * randf_range(.55, .9), .012, r * .23), kg = shd.kg * .22, brk = {ax = 0, lo = null, hi = randf() * 99.0}}
				var b2: S.Body = g.make_loose(s, tf * Vector3(0, (randf() - .5) * r * .4, (i - 1.5) * r * .5), (tf.basis * Basis(Vector3.BACK, PI / 2)).get_rotation_quaternion())
				b2.v = root.v - fwd() * randf() + Vector3(randf() - .5, randf() * 1.5, randf() - .5) * 2.5
				b2.w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 15.0
			give_shield("")
	elif arm != "":
		var shaft := R.SHAFT.has(arm) or arm == "stick"
		wear(e * .25 * (Ma.tool_k(by, {k = "log", mat = "Oak"}) * .6 if shaft and by.has("k") else 1.0) * (.5 if b.parry else 1.0))
	if not b.up: # it only happened to hang there
		return
	st -= cost / str
	if st <= 0.0:
		st = 0.0 if me else 35.0
		guard = {}
		stun = .8 if me else 1.0
		say("%s guard breaks." % own())
	elif b.parry and me:
		rip = sim.time + .9
	elif not me and randf() < .35 + .5 * skill:
		brain.rest = 0.0
		rip = sim.time + 1.0


func start_blow(k: String, d: Vector3, w: Dictionary, sp := 1.0) -> void:
	var flows: bool = act.has("W") and act.t >= act.W.hit
	act = {k = k, W = w, t = 0.0, dir = d, sp = sp, held = false, pw = 0.0, frz = 0.0, stop = false, done = [], left = 1.0, feint = false}
	guard = {}
	if flows and ez.has("main"):
		# one blow runs into the next: the closer the weapon already is to where it starts from, the sooner it comes
		var far: float = mirror(swing(act, k).d, hand_side).angle_to((ez.main.q as Quaternion) * Vector3.RIGHT) / PI
		var less: float = w.wind * lerpf(.42, .08, far)
		act.W = w.duplicate()
		for t in ["wind", "hit", "dur"]:
			act.W[t] -= less


## the weapon is on its way
func striking() -> bool:
	return act.has("W") and kind == "man" and not act.stop and act.frz <= 0.0 and act.t >= act.W.wind and not rag and swing(act, act.k).go


func shoulder(k: int) -> Vector3:
	return P.chest.tf * (Vector3(C.sh.x, C.sh.y, C.sh.z * k) - P.chest.at)


## what he holds that can touch and be touched right now
func tools() -> Array:
	var l := []
	if kind == "troll":
		return Troll.tools(self)
	if rag or crawl or P.chest.gone:
		main_t = null if arm == "" else main_t
		for t in [main_t, off_t]:
			if t:
				t.live = false
				t.pin = {}
		return l
	var on_ := root.p - posed_at # the pose was made before the body moved
	on_.y = 0.0
	if arm != "" or act.has("W"):
		if arm_ok("R" if hand_side > 0 else "L"):
			if not main_t or main_t.k != (arm if arm != "" else "fist"):
				main_t = Wi.weapon(self, slide)
			elif arm != "":
				Wi.weigh(main_t, gun(), slide)
			main_t.side = hand_side
			main_t.want = Transform3D(grip_m.basis, grip_m.origin + on_)
			if not act.has("grip"):
				main_t.pin = {}
			l.append(main_t)
	else:
		main_t = null
	if not shd.is_empty() and arm_ok("L" if hand_side > 0 else "R"):
		if not off_t:
			off_t = Wi.shield(self)
		off_t.side = -hand_side
		off_t.want = Transform3D(grip_o.basis, grip_o.origin + on_)
		l.append(off_t)
	else:
		off_t = null
	return l


## the arms go where the things in the hands really are
func follow() -> void:
	if kind == "troll":
		return Troll.follow(self)
	if rag or crawl:
		return
	var sb: Basis = P.chest.tf.basis
	if main_t and main_t.live:
		var h := main_t.hand()
		var x := main_t.q * Vector3.RIGHT
		if arm_node:
			arm_node.global_transform = Transform3D(Basis(main_t.q), h + x * slide)
		blade = {a = h, b = main_t.tip(), q = main_t.q}
		if hold_r == null or not act.is_empty():
			_reach(hand_side, h, sb)
		if off_x >= 0.0 and hold_l == null and shd.is_empty():
			_reach(-hand_side, _room(-hand_side, h + x * off_x, sb, P.chest.tf.origin), sb)
	if off_t and off_t.live:
		shd_node.global_transform = Transform3D(Basis(off_t.q), off_t.p)
		if hold_l == null:
			_reach(-hand_side, off_t.hand(), sb)


# ---------------------------------------------------------------- where an arm can be

const SPINE := -.09 ## the hand goes round this line, a hand's breadth in front of the back
const ACROSS := -1.05 ## how far it gets round the other side, and how far behind the own shoulder. Never through, never round the back
const BEHIND := 2.35
var arm_az := {} ## where round the body the pose last had each hand


## how far the trunk reaches from the spine in this direction
func _girth(a: float, pad: float) -> float:
	var more: Vector3 = C.girth if build != "" else Vector3.ZERO
	var x := cos(a) / ((.205 + more.x if cos(a) > 0.0 else .035 + more.y) + pad)
	var z := sin(a) / (.17 + more.z + pad)
	return 1.0 / sqrt(x * x + z * z)


## the nearest place for a hand that a shoulder allows. h: seen from the breast, its own side is +z.
## was: how far round it was a moment ago. Above the shoulder the arm is free
func arm_room(h: Vector3, was: float, jump := false) -> Array:
	var sz: float = C.size if gob else 1.0 # all below is measured on a man
	h /= sz
	var free := smoothstep(.2, .4, h.y)
	var over := smoothstep(.45, .7, h.y)
	# reaching across low down the elbow stays bent, a stretched arm would lie inside the breast
	var s := smoothstep(.05, -.15, h.z) * smoothstep(.34, .16, h.x) * (1.0 - free)
	if s > 0.0:
		var from: Vector3 = (C.sh - P.chest.at) / sz
		h = from + (h - from).limit_length((C.arm + C.fore) / sz * lerpf(1.0, .87, s))
	var c := Vector2(h.x - SPINE, h.z)
	var a := c.angle()
	var lo := ACROSS - free * .6 - over * 1.5
	var hi := BEHIND + free * .8
	if over >= 1.0:
		return [h * sz, a]
	var to := was + angle_difference(was, a)
	if jump and a >= lo and a <= hi:
		to = a
		if absf(to - was) > 1.1: # round the front, not through
			to = was + signf(to - was) * .42
	var az := clampf(to, lo, hi)
	var r := c.length()
	var off := absf(angle_difference(az, a))
	if off > .001:
		r = r * maxf(0.0, cos(off)) if not jump or a < lo or a > hi else r
	# reaching across, the forearm has to fit in front of the breast as well
	r = maxf(r, _girth(az, .05 + .09 * smoothstep(.2, -.5, az)) * (1.0 - free))
	return [Vector3(cos(az) * r + SPINE, h.y, sin(az) * r) * sz, az]


## the same for a place in the world. sb, o: the breast
func _room(k: int, h: Vector3, sb: Basis, o: Vector3) -> Vector3:
	if kind != "man" or crawl:
		return h
	var l := mirror(sb.inverse() * (h - o), k)
	var r := arm_room(l, arm_az.get(k, .4), true)
	arm_az[k] = r[1]
	return o + sb * mirror(r[0], k)


## turns the elbow out until neither half of the arm is inside the trunk. Gives back where it points
func _elbow(k: int, sh: Vector3, to: Vector3, sb: Basis, o: Vector3) -> Vector3:
	var pole := sb * (elb[k] as Vector3).normalized()
	if kind != "man":
		return pole
	var sz: float = C.size if gob else 1.0
	for i in 9:
		var l := ik(sh, to, C.arm, C.fore, pole, 1.0)
		var deep := 0.0
		var out := Vector3.ZERO
		for u in [.6, 1.0, 1.25, 1.5, 1.75]:
			var q: Vector3 = sb.inverse() * ((sh.lerp(l[1], u) if u <= 1.0 else (l[1] as Vector3).lerp(l[3], u - 1.0)) - o) / sz
			var c := Vector2(q.x - SPINE, q.z)
			var d := (_girth(c.angle(), .035) - c.length()) * smoothstep(.3, .15, q.y) * smoothstep(-.6, -.45, q.y)
			if d > deep:
				deep = d
				out = Vector3(c.x, 0, c.y).normalized()
		if deep < .004:
			break
		pole = (pole + sb * out * deep * 12.0).normalized()
	return pole


func _reach(k: int, to: Vector3, sb: Basis) -> void:
	var s := "R" if k > 0 else "L"
	if not arm_ok(s):
		return
	var sh := shoulder(k)
	var l := ik(sh, to, C.arm, C.fore, _elbow(k, sh, to, sb, P.chest.tf.origin), 1.0)
	_put("upperarm_" + s, sh, l[0])
	_put("forearm_" + s, l[1], l[2])
	for n in ["upperarm_" + s, "forearm_" + s]:
		var p: Part = P[n]
		if p.b and p.b.root and not p.gone:
			p.b.p = p.tf.origin
			p.b.q = p.tf.basis.get_rotation_quaternion()
			p.node.transform = p.tf


var grip_m := Transform3D.IDENTITY
var grip_o := Transform3D.IDENTITY


## may the next blow start? The weapon first has to come round, or out again
func open() -> bool:
	if act.is_empty():
		return true
	if not act.has("W") or act.frz > 0.0 or act.t < act.W.hit:
		return false
	return act.t - act.W.hit >= (act.W.dur - act.W.hit) * (.3 if act.stop else .5)


## the weapon is stopped where it is: by a guard, by bone, by wood. back: how much of its speed throws it back
func halt(back: float) -> void:
	if not act.has("W") or act.stop:
		return
	var at := _way(act)
	act.p0 = at.x
	act.h0 = at.y
	act.c0 = at.z
	act.stop = true
	act.t = maxf(act.t, act.W.hit)
	if ez.has("main"):
		act.back = [ez.main.v * -back, ez.main.w * -back]


## how far a blow is: the angle of the blade, that of the hand, and how far a thrust is out.
## The hand goes ahead and slows down, the blade comes after and overtakes it, like a whip
static func _way(a: Dictionary) -> Vector3:
	var w: float = a.W.wind
	var h: float = a.W.hit
	var t: float = a.t
	var far: float = FAR + .25 * a.pw
	if t < w:
		return Vector3(far, far, 0)
	if t < h:
		var u := (t - w) / (h - w)
		var s := sin(PI * u)
		return Vector3(far * (1.0 - pow(maxf(0.0, u - .1 * s), 1.6)), far * (1.0 - pow(minf(1.0, u + .13 * s), 1.6)), smoothstep(0.0, 1.0, u))
	var rc := clampf((t - h) / (a.W.dur - h), 0.0, 1.0)
	if a.stop:
		var r := .4 * smoothstep(0.0, .5, rc)
		return Vector3(a.get("p0", 0.0) + r, a.get("h0", 0.0) + r, a.get("c0", .75) * (1.0 - smoothstep(0.0, .7, rc)))
	# it runs out at the speed it had
	var v := 1.6 * far / (h - w)
	return Vector3(-1.9 * (1.0 - pow(1.0 - minf(1.0, (t - h) * v * 1.314 / 3.8), 2.0)), -1.25 * (1.0 - pow(1.0 - minf(1.0, (t - h) * v * .59 / 2.5), 2.0)), 1.0 - smoothstep(.1, .85, rc))


## A cut comes from the whole body: drawn back behind the shoulder, the arm almost straight where it lands, and across the
## body when it runs out. Three places of the hand for a cut from the right, from the left, from above and from below:
## forward, up and right of the breast
const FAR := 2.45 ## how far back the blade goes
const DRAWN := [Vector3(-.34, .2, .56), Vector3(.2, .12, -.32), Vector3(-.16, .56, .24), Vector3(-.2, -.5, .42)]
const RUN_OUT := [Vector3(.42, -.22, -.38), Vector3(.06, -.1, .68), Vector3(.4, -.5, .02), Vector3(.36, .5, .1)]
const LANDS := Vector3(.66, .04, .12)
const MIDST := Vector3(.0, .06, .16) ## the hand goes around this
## and where the elbow points, seen from the breast
const ELBOW := Vector3(-.55, -1.0, .6)
const EL_DRAWN := [Vector3(-.5, -.3, 1.0), Vector3(.6, -.45, .8), Vector3(.35, .05, 1.0), Vector3(-.7, -.3, .7)]
const EL_OUT := [Vector3(.2, -.5, .9), Vector3(-.6, -.8, .1), Vector3(-.2, -.6, .8), Vector3(.2, -.2, 1.0)]


static func _of(l: Array, d: Vector3) -> Vector3:
	var x := d.x * d.x
	var y_ := d.y * d.y
	return (l[0 if d.x > 0.0 else 1] * x + l[2 if d.y > 0.0 else 3] * y_) / maxf(.01, x + y_)


## the hand in a cut. u: 1 drawn back, 0 where it lands, -1 run out. One smooth bow without a corner
static func _bow(d: Vector3, u: float) -> Vector3:
	var a := u * PI * .5
	var s := sin(a)
	var more := 1.0 + .5 * absf(d.x * d.y) # a slanting cut reaches as far as a straight one
	var from := (_of(DRAWN, d) - MIDST) * more
	var to := (MIDST - _of(RUN_OUT, d)) * more
	return MIDST + (LANDS - MIDST) * cos(a) + to.lerp(from, .5 + .5 * s) * s


## where the weapon is in the middle of a blow, in the fighter's own space: forward, up, right
static func swing(a: Dictionary, k: String) -> Dictionary:
	var w: float = a.W.wind
	var h: float = a.W.hit
	var t: float = a.t
	var d: Vector3 = a.dir
	var rc := clampf((t - h) / (a.W.dur - h), 0.0, 1.0)
	var way := _way(a)
	var held: bool = a.stop and a.frz > 0.0 # it sits where it struck
	if d.z > 0.0:
		var c := way.z
		var off := 1.0 - c
		var free := d.x != 0.0 or d.y != 0.0
		# from the other side it starts in front of the breast, not inside it, and the whole body winds up for it
		var left := smoothstep(-.3, -.6, d.x)
		var x0 := lerpf(-.12, -.02, left)
		var p := Vector3(x0 + c * (.74 - x0), (-.2 if k == "spear" else -.1) + d.y * .36 * (.25 + .75 * off) + c * .14, (.12 if d.x < -.3 else .3) - .16 * c + d.x * .24 * (.2 + .8 * off))
		return {H = p, d = Vector3(2.1 - p.x, -p.y * (1.0 if free else .4), -p.z * (1.0 if free else .5)).normalized(), e = Vector3.DOWN, go = held or (not a.stop and t >= w and t < h + .06),
			far = smoothstep(.1, .8, c), el = Vector3(-1, -.35, .7).lerp(Vector3(-.2, -.9, .6), c),
			tw = lerpf(-.75 + c * 1.45, .7 - c * .6, left) * (1.0 - smoothstep(.4, 1.0, rc)), ln = (-.08 + c * .34) * (1.0 - smoothstep(.5, 1.0, rc)), roll = 0.0, out = smoothstep(.45, 1.0, rc)}
	var c := cos(way.x)
	var s := sin(way.x)
	var u := clampf(way.y / FAR if way.y > 0.0 else way.y / 1.25, -1.0, 1.06)
	var hs := sin(u * PI * .5)
	var over := maxf(0.0, d.y)
	var run: float = 3.8 * (h - w) / (2.1 * (FAR + .25 * a.pw)) # how long it takes to run out
	var out := smoothstep(.3, 1.0, rc) if a.stop else smoothstep(minf(.8, run / (a.W.dur - h)), 1.0, rc)
	var up_ := .75 * maxf(0.0, -c) * absf(d.x) # behind the shoulder the blade stands up
	return {H = _bow(d, u), d = Vector3(c, d.y * s + up_, d.x * s).normalized(), e = Vector3(s, -d.y * c, -d.x * c).normalized(),
		far = smoothstep(.95, .3, u) if u > 0.0 else smoothstep(-1.1, -.5, u), el = Vector3(-.25, -.8, .7).lerp(_of(EL_DRAWN if u > 0.0 else EL_OUT, d), smoothstep(0.0, 1.0, absf(u))),
		go = held or (not a.stop and t >= w and t < h + run * .92), tw = -d.x * hs * (1.0 if u > 0.0 else .85) * (1.0 - out), ln = lerpf(-.08 - .16 * over, .24 + .2 * over, smoothstep(1.5, .1, way.y)) * (1.0 - out), roll = d.x * hs * .16 * (1.0 - out), out = out}


static func guard_at(x: float, y_: float, shield: bool) -> Dictionary:
	if shield: # it goes where the mouse goes and faces outwards
		return {H = Vector3(.45 - .1 * absf(x), -.12 + y_ * (.42 if y_ > 0.0 else .5), -.06 + x * .42), d = Vector3(1, y_ * .42, x * .62).normalized(), e = Vector3.UP, go = false}
	# the blade stands upright at the sides, lies across above the head, and hangs across for the legs
	var ay := absf(y_)
	var ax := absf(x)
	return {H = Vector3(.44, -.2 + y_ * (.4 if y_ > 0.0 else .2) - .17 * ax, .06 + x * (.3 if x > 0.0 else .45) + .22 * ay * (1.0 - ax * .5)), d = Vector3(.25, 1.0 - ay * (.92 if y_ > 0.0 else 1.5) * (1.0 - .5 * ax), -(.35 + .75 * ay) * (1.0 - ax)).normalized(), e = Vector3(1, .1, 0), go = false}


static func rest_at(k: String, ready_: bool) -> Dictionary:
	if k == "spear":
		return {H = Vector3(.24, -.3, .27), d = Vector3(1, .16, -.05).normalized(), e = Vector3.DOWN, go = false}
	if ready_:
		return {H = Vector3(.36, -.24, .22), d = Vector3(.62, .78, -.12).normalized(), e = Vector3(.65, -.75, 0).normalized(), go = false}
	return {H = Vector3(.2, -.55, .3), d = Vector3(.8, -.45, .05).normalized(), e = Vector3(-.4, -.9, 0).normalized(), go = false}


static func mirror(v: Vector3, s: int) -> Vector3:
	return v if s > 0 else Vector3(v.x, v.y, -v.z)


static func frame3(x: Vector3, y0: Vector3) -> Basis:
	var y_ := y0 - x * y0.dot(x)
	if y_.length_squared() < 1e-5:
		y_ = Vector3(-x.y, x.x, 0) if absf(x.y) + absf(x.x) > .01 else Vector3.UP
	y_ = y_.normalized()
	return Basis(x, y_, x.cross(y_))


## how he carries his weapon when he does nothing with it
func _rest(near: bool, ff: float) -> Dictionary:
	var w := rest_at(arm if _pole() or arm != "spear" else "sword", near and stun <= 0.0)
	if arm == "":
		return w
	if arm == "torch" and arm_p.get("lit", false): # a flame is held up and away from the face
		if me and g.fire.press > 0.0:
			w.H = Vector3(.3 + .1 * g.fire.press, .02, .16)
			w.d = Vector3(1, .22, -.1).normalized()
			return w
		w.H = Vector3(.36, -.02, .33)
		w.d = Vector3(.4, 1, .12).normalized()
	if near:
		# never quite still in a fight
		w.H += Vector3(sin(idle * 1.9) * .012 - ff * .07 * gait * hand_side, sin(idle * 2.7 + 1.0) * .014, cos(idle * 1.4) * .012)
	elif not _pole():
		# the armed hand swings too, less than the free one, and the blade follows behind it
		var a := -ff * gait * hand_side
		var run := clampf(root.v.length() / 5.0 - .35, 0.0, .65) * gait
		w.H += Vector3(a * .34 - run * .1, absf(a) * .09 + run * (.26 + maxf(0.0, a) * .3), -absf(a) * .04)
		w.d = (w.d + Vector3(0, a * .5 + run * .7, 0)).normalized()
	return w


## the space a blow is measured in: from the breast, turned to what you aim at
func _frame(at: Vector3) -> Transform3D:
	var o := pos() + Vector3(0, (.45 if crawl else 1.37 + (hip_y - C.hip) / C.size) * C.size if kind == "man" else (.45 if crawl else 1.37 + (hip_y - C.hip)) * 1.9, 0)
	var d := at - o
	var a := clampf(atan2(d.y, maxf(.35, Vector2(d.x, d.z).length())), -1.05, .8)
	frame_a = lerpf(frame_a, a, .35)
	a = frame_a
	var f := fwd() * cos(a) + Vector3(0, sin(a), 0)
	return Transform3D(Basis(f, right().cross(f), right()), o)


func _ease(k: String, w: Dictionary, rate: float, dt: float) -> Dictionary:
	var q: Quaternion = w.q if w.has("q") else frame3(w.d, w.e).get_rotation_quaternion()
	if not ez.has(k):
		ez[k] = {H = w.H, q = q, v = Vector3.ZERO, w = Vector3.ZERO, on = false, oh = Vector3.ZERO, oq = Vector3.ZERO}
	# springs: a hand speeds up and slows down, and after a blow the weight of the weapon carries it on
	var c: Dictionary = ez[k]
	if w.go:
		# in the blow the path is fixed. What the hand is still off that path fades, it never jumps
		if not c.on:
			c.on = true
			c.oh = c.H - w.H
			c.oq = _turn_of(c.q * q.inverse())
		var f := exp(-dt * 20.0)
		c.oh *= f
		c.oq *= f
		var h: Vector3 = w.H + c.oh
		var r := (_rot(c.oq) * q).normalized()
		c.v = ((h - c.H) / dt).limit_length(9.0)
		c.w = (_turn_of(r * (c.q as Quaternion).inverse()) / dt).limit_length(28.0)
		c.H = h
		c.q = r
		return c
	c.on = false
	var o := rate * 1.55
	var e := exp(-o * dt)
	var x: Vector3 = c.H - w.H
	var t: Vector3 = (c.v + x * o) * dt
	c.v = (c.v - t * o) * e
	c.H = w.H + (x + t) * e
	x = _turn_of(c.q * q.inverse())
	t = (c.w + x * o) * dt
	c.w = (c.w - t * o) * e
	c.q = (_rot((x + t) * e) * q).normalized()
	return c


static func _rot(v: Vector3) -> Quaternion:
	var l := v.length()
	return Quaternion(v / l, l) if l > 1e-5 else Quaternion.IDENTITY


## a rotation as one arrow: the axis, as long as the angle
static func _turn_of(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var l := v.length()
	return v * (2.0 * atan2(l, q.w) / l) if l > 1e-6 else Vector3.ZERO


# ---------------------------------------------------------------- moving

## moves the figure itself: goal speed, floor, falling. The solver then lets machines push it
func step(dt: float, go: Vector3) -> void:
	goes = go.length()
	var ride := Vector3.ZERO
	if act.has("W"):
		_blow_time(dt)
	stun = maxf(0.0, stun - dt)
	shoved = maxf(0.0, shoved - dt)
	kick = maxf(0.0, kick - dt)
	if rag:
		_lie(dt)
		return
	if blend > 0.0:
		blend -= dt * .85
		go = Vector3.ZERO
	if job.get("hang", false): # a goblin hangs there by its hands
		y = move_toward(y, job.at.y - Goblin.HANG, 5.0 * dt)
		gap = y - sim.ground_at(root.p.x, root.p.z)
		vy = 0.0
		ground = false
		root.v = ((job.at - root.p) * Vector3(1, 0, 1) * 8.0).limit_length(1.5)
		root.goal = root.v
		root.p.y = y
		return
	var step_up := .5 if kind == "man" else .7
	var fl := sim.floor_at(root.p.x, root.p.z, y, step_up)
	if fl[0] < y - .02:
		for d in [Vector3(.14, 0, 0), Vector3(-.14, 0, 0), Vector3(0, 0, .14), Vector3(0, 0, -.14)]:
			var f2 := sim.floor_at(root.p.x + d.x * C.size, root.p.z + d.z * C.size, y, step_up)
			if f2[0] > fl[0]:
				fl = f2
	var f: float = fl[0]
	gap = y - f
	root.aloft = fl[1] != null and gap < .3
	if fl[1] and fl[1].im > 0.0 and y < f + .15:
		fl[1].press = Vector3(root.p.x, f, root.p.z)
		fl[1].press_f = C.M * R.GRAV
		if ground: # a cart takes along who stands on it
			ride = fl[1].vel_at(Vector3(root.p.x, f, root.p.z) - fl[1].p) * Vector3(1, 0, 1)
			if ride.length() < .05:
				ride = Vector3.ZERO
			go += ride.limit_length(9.0)
	if y - f > (.25 if ground else .03) or vy > 0.0:
		ground = false
		vy -= R.GRAV * dt
		y = maxf(f, y + vy * dt)
		if not me and y - f > (.7 if not gob else 2.3): # goblins land on their feet
			fell = true
			vmax = 0.0
			limp(Vector3(root.v.x, vy - 1.0, root.v.z))
			up = 3.0
			return
		if y <= f:
			g.landed(self, -vy)
			hip_v -= clampf(-vy * .5, .5, 3.4)
			tv.z += minf(3.0, -vy * .5)
			vy = 0.0
			ground = true
			if rag:
				return
	else:
		ground = true
		y += clampf(f - y, -5.0 * dt, 3.6 * dt)
		vy = 0.0
	var pit := sim.pit_at(root.p.x, root.p.z)
	if y < -.4 and not pit.is_empty():
		root.p.x = clampf(root.p.x, pit.x0 + .3, pit.x1 - .3)
		root.p.z = clampf(root.p.z, pit.z0 + .3, pit.z1 - .3)
	if act.has("grip"): # nobody walks off with his blade in somebody
		go *= .25
	if shoved > 0.0:
		go = Vector3.ZERO
	root.goal = go
	root.force = C.shove * (1.0 - .4 * hurt) * (.15 if shoved > 0.0 else 1.0)
	if ground: # quick at first, then softer: nobody starts or stops at once
		root.v += (go - root.v) * (1.0 - exp(-dt * (1.6 if shoved > 0.0 else 11.0 if me else 7.5 if kind == "man" else 2.6)))
		root.v = root.v.move_toward(go, 2.0 * dt)
	root.p.y = y
	gait += ((1.0 if goes > .25 else 0.0) - gait) * minf(1.0, dt * 8.0)


var _hit_t := {} ## whom and what he flew into, and when


## he flies through the air and something is in his way: trees and other people. Walls and machines the solver knows by itself
func _crash(_dt: float) -> void:
	var c: S.Body = P.chest.b
	if not c or c.root or c.v.length_squared() < 9.0:
		return
	for t in g.land.around(c.p):
		for n in ["chest", "belly", "head", "thigh_L", "thigh_R"]:
			var p: Part = P[n]
			if not p.b or p.b.im <= 0.0 or p.loose:
				continue
			var d := Vector2(p.b.p.x - t.x, p.b.p.z - t.y)
			if d.length() > t.z + .13 * C.size or d.length() < .001:
				continue
			d = d.normalized()
			var at := Vector3(d.x, 0, d.y)
			var v := -p.b.v.dot(at)
			if v <= 0.0:
				continue
			p.b.v += at * v * 1.2
			if v > 3.0 and sim.time > _hit_t.get(t, -9.0):
				_hit_t[t] = sim.time + .6
				_slams(p, -at, v, "tree")
				# the rest of the body stops as well, as far as it is soft
				for m in P.values():
					if m.b and m.b.im > 0.0 and not m.loose:
						m.b.v += at * maxf(0.0, -m.b.v.dot(at)) * .55
	for f in g.foes + [g.me]:
		if f == self or not f.on or f.holds == self or sim.time < _hit_t.get(f, -9.0) or f.pos().distance_to(c.p) > 2.2 * f.C.size:
			continue
		for n in ["chest", "belly", "thigh_L", "thigh_R"]:
			var q: Part = f.P[n]
			if not q.b or q.loose or q.b.p.distance_to(c.p) > (.34 if f.kind == "man" else .75) + .1 * (C.size - 1.0):
				continue
			var d: Vector3 = (q.b.p - c.p).normalized()
			var v: float = (c.v - (q.b.v if f.rag else f.root.v)).dot(d)
			if v < 2.5:
				continue
			_hit_t[f] = sim.time + .8
			f._hit_t[self] = sim.time + .8
			var j := Wi.passes(C.M, f.C.M, v)
			var was: bool = f.rag
			f._slams(q, d, v, "body")
			f.carry(d * j, c.p, was)
			carry(-d * j, c.p, true)
			_slams(P.chest, -d, v * .8, "body")
			break


## he runs into something hard with part of his weight behind it. n: which way the blow goes into him
func _slams(p: Part, n: Vector3, v: float, what: String) -> void:
	var m := behind(p) * .55 # he folds up, not all of it arrives at once
	var pt: Vector3 = p.b.p - n * .08
	g.sfx.play("thump", minf(1.2, .2 + v * .1), pt, .8)
	if v < 3.5:
		return
	var h := strike_at(p, pt, {R = .14, sharp = 0.0, hard = .5 if what == "tree" else .2, blunt = 1.0, M = 1e5, tough = tough}, m * (1.0 if what == "tree" else .45), v, 0.0)
	h.edged = false
	land(p, null, {k = "limb", name = what, mat = "Pine"}, pt, n, m, v, h, {by_hand = true, melee = true, j = Vector3.ZERO})


func _lie(dt: float) -> void:
	var b: S.Body = P.belly.b
	if not b:
		return
	if tone > 0.0: # the muscles give way little by little, not all at once
		tone = maxf(0.0, tone - dt * 1.5)
		for n in P:
			var p: Part = P[n]
			if p.b and not p.b.root:
				p.b.damp = 2.2 + 5.0 * tone
			if p.j2 and not p.hang:
				p.j2.lim = LIMIT.get(R.base(n), 1.0) * (1.0 - .75 * tone)
				p.j2.bend = (14.0 if n.contains("arm") else 6.0) + 26.0 * tone
	y = maxf(sim.ground_at(b.p.x, b.p.z), b.p.y - .3 * C.size)
	root.p = Vector3(b.p.x, y, b.p.z)
	root.v = Vector3.ZERO
	if fell:
		vmax = maxf(vmax, -b.v.y)
		if vmax > 3.0 and -b.v.y < vmax * .45:
			fell = false
			g.landed(self, vmax)
	if pin and not sim.joints.any(func(j): return j.kind == "stab" and j.b.part and j.b.part.who == self):
		pin = false
		up = 1.5
	_crash(dt)
	if up > 0.0 and not dead and not crip and not pin and out <= 0.0:
		up -= dt
		if up <= 0.0:
			up = 0.0
			rise()


func fall_hurt(v: float) -> void:
	if bony:
		return Bones.fall_hurt(self, v)
	v /= maxf(1.0, pow(str, .2))
	var man := kind == "man"
	if man and v > 12.8:
		dead = true
		limp(Vector3.ZERO)
		return finish("The fall kills %s." % ("you" if me else "it" if gob else "him"))
	if v < (6.6 if man else 6.2) or dead:
		return
	if man and v < 8.2:
		_hurts(16.0)
		limpy = minf(.5, limpy + .25)
		say("%s %s at %.1f m/s. The legs buckle." % [it(), "land" if me else "lands", v])
		return
	bad.leg_L = true
	bad.leg_R = true
	crawl = true
	for s in ["L", "R"]:
		var p: Part = P["shin_" + s]
		p.broke = true
		p.dmg = 1.0
		unsplint(p)
		if not p.hang and not p.loose:
			dangle(p)
	_hurts(48.0)
	g.sfx.play("bonebig", 1.2, pos())
	limp(Vector3(0, -1, 0))
	up = 2.0
	say("%s %s at %.1f m/s. Both shin bones break." % [it(), "land" if me else "lands", v])


func _blow_time(dt: float) -> void:
	var a := act
	if a.has("grip"):
		var gp: Dictionary = a.grip
		if a.frz <= dt or gp.p.gone or not gp.p.b or not gp.t.on or (gp.p.tf * gp.l).distance_to(gp.at) > .55:
			a.erase("grip")
			a.frz = 0.0
			g.pull_out(self, gp)
			return
	if a.frz > 0.0:
		a.frz -= dt
		return
	var was: float = a.t
	a.t += dt * a.sp
	if kind == "man" and a.dir.z == 0.0 and absf(a.dir.x) > .3 and was < a.W.wind * .5 and a.t >= a.W.wind * .5 and shd.is_empty():
		stance = -signf(a.dir.x) # the foot on the side of the blow steps through with it
	if a.held and a.t >= a.W.wind:
		a.t = a.W.wind
		a.pw = minf(1.0, a.pw + dt / .6)
		st = maxf(0.0, st - 3.0 * dt)
	elif was <= a.W.wind and a.t > a.W.wind:
		if kind == "troll":
			g.sfx.play("w_big", 1.0, pos() + Vector3(0, 2, 0))
			cry(1)
		else:
			g.sfx.play("w_" + (a.k if not a.k in ["stick", "torch", "hammer", "crowbar"] else "mace"), .65 + .3 * a.pw, pos() + Vector3(0, 1.3, 0), 1.0 - .12 * a.pw)
			if randf() < .45:
				cry(0)
	if a.t >= a.W.dur:
		act = {}


## how far in front and how wide each foot wants to stand. It changes gently, so a foot in the air is not torn along
func _want_feet(dt: float) -> void:
	for i in 2:
		stand[i] = (stand[i] as Vector2).lerp(_stand(i), 1.0 - exp(-dt * 15.0))


func _home(i: int) -> Vector3:
	var s := -1.0 if i == 0 else 1.0
	return root.p * Vector3(1, 0, 1) + right() * s * stand[i].y + fwd() * stand[i].x + Vector3(0, y, 0)


func _stand(i: int) -> Vector2:
	var s := -1.0 if i == 0 else 1.0
	var fight := 1.0 if (not act.is_empty() or not guard.is_empty() or brain.get("near", false)) and gait < .6 else 0.0
	var lead := -s * hand_side * stance
	var lunge := 0.0
	if act.has("W") and kind == "man" and gait < .6 and act.t > act.W.wind * .55 and act.t < act.W.dur * .72:
		lunge = (.32 if act.dir.z > 0.0 else .22) if lead > 0.0 else -.02
	return Vector2((lead * .19 * fight + lunge) * C.size + .02, C.wide * (1.0 + .5 * fight))


func _step_feet(dt: float) -> void:
	# the feet go by a calm speed: a push or a sudden turn does not tear them along
	foot_v = foot_v.lerp(Vector3(root.v.x, 0, root.v.z), 1.0 - exp(-dt * 14.0))
	_want_feet(dt)
	var v := foot_v
	var sp := v.length()
	var sz: float = C.size
	if not ground:
		# in the air: one leg ahead, both drawn up, and stretched again before they touch
		var up_ := smoothstep(.02, .45, gap) * minf(1.0, .35 + sp / sz * .25)
		for i in 2:
			var f := feet[i]
			var to := _home(i) + fwd() * ((.2 if (i == 0) == (phase < .5) else -.16) * minf(1.0, sp / 2.5) * sz)
			f.pos += root.v * dt
			f.pos = f.pos.lerp(to, 1.0 - exp(-dt * 9.0))
			f.pos.y = y
			f.lift = lerpf(f.lift, up_ * (.2 if i == 0 else .13) * sz, 1.0 - exp(-dt * 13.0))
			f.yaw = lerp_angle(f.yaw, yaw, minf(1.0, dt * 12.0))
			f.sw = true
			f.u = 1.0
			f.h0 = 0.0
		going = false
		landed_ = true
		return
	# when he means to stand he takes one last step and stands, he does not drag his feet
	var moving := sp > .3 * sz and (goes > .2 or sp > 2.6 * sz)
	var stride := (.36 + .2 * sp / sz) * sz * (1.0 - .3 * limpy)
	var duty := clampf(.68 - .085 * sp / sz, .3, .62)
	if moving != going or landed_:
		going = moving
		landed_ = false
		for f in feet:
			if f.sw:
				_lift_off(f, 0.0)
				if moving:
					f.u0 = -1.0 # where in the step it is, shows below
		if moving:
			# the foot that is behind goes first
			var i := 0 if (feet[0].pos - _home(0)).dot(v) <= (feet[1].pos - _home(1)).dot(v) else 1
			if feet[0].sw != feet[1].sw:
				i = 0 if feet[0].sw else 1
			phase = fposmod(duty - i * .5 + .001, 1.0)
	if moving:
		var cyc := 2.0 * stride / sp
		phase = fposmod(phase + dt / cyc, 1.0)
		walk += dt / cyc * 2.0
		for i in 2:
			var f := feet[i]
			var ph := fposmod(phase + i * .5, 1.0)
			if ph < duty:
				f.wait = false
				if f.sw:
					f.sw = false
					g.footstep(self, f.pos)
				f.lift *= exp(-dt * 30.0)
				continue
			var u := (ph - duty) / (1.0 - duty)
			if f.sw and f.u0 < 0.0:
				f.u0 = u
				if u > .6: # nearly down already: it comes down here
					f.sw = false
					g.footstep(self, f.pos)
			if not f.sw:
				f.lift *= exp(-dt * 30.0)
				if u > .6 or f.wait: # too late for this step: it waits for the next one
					f.wait = true
					continue
				_lift_off(f, u)
			f.u = u
			var to := _home(i) + v * ((1.0 - u) * (1.0 - duty) + duty * .5) * cyc
			if u < .3 or f.y == 0.0:
				f.y = sim.floor_at(to.x, to.z, y, .5 * sz)[0]
			to.y = f.y if absf(f.y - y) < .5 * sz else y
			var x := clampf((u - f.u0) / (1.0 - f.u0), 0.0, 1.0)
			var e := x * x * (3.0 - 2.0 * x)
			f.pos = f.from.lerp(to, e)
			f.lift = sin(PI * x) * (.07 + .035 * sp / sz) * sz * (1.0 - .7 * limpy * float(i == 0)) + f.l0 * (1.0 - e)
			f.yaw = lerp_angle(f.yaw, yaw, minf(1.0, dt * 14.0))
	else:
		# the foot that is further off goes first, and the other need not wait until it stands
		var order := [0, 1] if feet[0].pos.distance_squared_to(_home(0)) > feet[1].pos.distance_squared_to(_home(1)) else [1, 0]
		for i in order:
			var f := feet[i]
			var home := _home(i) + v * .1
			if f.sw:
				f.u = minf(1.0, f.u + dt / ((.21 if act.has("W") else .27) * sqrt(sz)))
				var e := smoothstep(0.0, 1.0, f.u)
				f.pos = f.from.lerp(home, e)
				f.lift = sin(PI * f.u) * .065 * sz + f.l0 * (1.0 - e)
				f.yaw = lerp_angle(f.yaw, yaw, minf(1.0, dt * 16.0))
				if f.u >= 1.0:
					f.sw = false
					f.lift = 0.0
			elif (not feet[1 - i].sw or feet[1 - i].u > .5 and f.pos.distance_to(home) > .4 * sz) and (f.pos.distance_to(home) > .13 * sz or absf(angle_difference(f.yaw, yaw)) > .5):
				_lift_off(f, 0.0)
	for i in 2:
		var far := (feet[i].pos - _home(i)) * Vector3(1, 0, 1)
		if far.length() > .95 * sz:
			feet[i].pos -= far - far.limit_length(.95 * sz)
		if not feet[i].sw and absf(feet[i].pos.y - y) > .6 * sz:
			feet[i].pos.y = y


## a foot starts a step from where it is now
static func _lift_off(f: Foot, u: float) -> void:
	f.from = f.pos
	f.l0 = f.lift if f.sw else 0.0
	f.h0 = f.heel
	f.u = u
	f.u0 = u
	f.sw = true


static func ik(a: Vector3, to: Vector3, l1: float, l2: float, pole: Vector3, flip: float) -> Array:
	var v := to - a
	var length := clampf(v.length(), absf(l1 - l2) + .05, l1 + l2 - .004)
	v = v.normalized()
	var x := (l1 * l1 - l2 * l2 + length * length) / (2.0 * length)
	var h := sqrt(maxf(0.0, l1 * l1 - x * x))
	pole = (pole - v * pole.dot(v)).normalized()
	var el := a + v * x + pole * h
	var hand := a + v * length
	var z := pole.cross(v).normalized() * flip
	var y1 := (a - el).normalized()
	var y2 := (el - hand).normalized()
	return [Basis(y1.cross(z), y1, z), el, Basis(y2.cross(z), y2, z), hand]


func _put(n: String, joint: Vector3, b: Basis) -> void:
	var p: Part = P[n]
	p.tf = Transform3D(b, joint + b * p.at)


func pose(dt: float) -> void:
	acc = acc.lerp((root.v - v0) / dt, .12)
	v0 = root.v
	posed_at = root.p
	aim_is = aim if aim_is == Vector3.INF or aim_is == Vector3.ZERO or aim_is.distance_squared_to(aim) > 400.0 else aim_is.lerp(aim, 1.0 - exp(-dt * 28.0))
	if rag:
		yv = 0.0
		yaw_was = yaw
		for n in P:
			var p: Part = P[n]
			if p.b:
				p.tf = Transform3D(Basis(p.b.q), p.b.p)
		_hang_arms(dt)
		return
	var sz: float = C.size
	var f := fwd()
	var r := right()
	# a blow at something near the ground: down into the knees and the back
	var bow := 0.0
	if kind == "man" and act.has("W") and Vector2(aim.x - root.p.x, aim.z - root.p.z).length() < 1.7:
		bow = smoothstep(.75, .15, aim.y - y)
	elif kind == "troll" and act.has("W"):
		bow = Troll.bend(self, act)
	stoop += (bow - stoop) * (1.0 - exp(-dt * 11.0))
	var low := maxf(maxf(stoop, duck * .85), smoothstep(0.0, .7, blend) if blend > 0.0 else 0.0)
	var main := hand_side
	var sw := swing(act, arm if arm != "" else "fist") if act.has("W") and kind == "man" else {}
	# the body is a moment ahead of the arm: the hips first, then the shoulders, the weapon last
	var ahead := sw
	if not sw.is_empty() and act.frz <= 0.0 and not (act.held and act.t >= act.W.wind):
		var t0: float = act.t
		act.t = minf(act.W.dur, t0 + .055)
		ahead = swing(act, arm if arm != "" else "fist")
		act.t = t0
	var slam: float = 0.0
	if act.has("W") and act.k == "slam":
		slam = smoothstep(0.0, 1.0, act.t / act.W.wind) if act.t < act.W.wind else maxf(-.6, 1.0 - (act.t - act.W.wind) / (act.W.hit - act.W.wind) * 1.6) if act.t < act.W.dur * .8 else -.6 * (act.W.dur - act.t) / (act.W.dur * .2)
	# the torso: springs pull it to where it should be, blows throw it around
	var sp := root.v.dot(f) / sz
	var want := Vector3(0, 0, (.022 * sp + .0062 * sp * absf(sp)) * (1.0 if sp > 0.0 else .4) + clampf(acc.dot(f) * .012, -.16, .16) + hurt * .12 + (.12 if stun > 0.0 else 0.0) - slam * .45)
	want.x = clampf(acc.dot(r) * .01, -.12, .12) + (.18 * limpy * float(not feet[1].sw)) - clampf(yv * sp * .011, -.13, .13)
	want.x += .08 * (float(bad.has("arm_R")) - float(bad.has("arm_L"))) # a dead arm pulls the shoulder down
	if kind == "troll" and act.has("W"):
		var tt := Troll.torso(self, act)
		want += Vector3(0, tt.x, tt.y)
	if not sw.is_empty():
		want += Vector3(ahead.roll * main, ahead.tw * main * 1.15, ahead.ln)
	elif not guard.is_empty():
		want += Vector3(guard.x * .08, .12, -guard.y * .06)
	elif kick > 0.0:
		want.z -= .3 * _kick_up()
	elif snap > 0.0:
		want.z += .62 * Bones.lunge(self)
	var stiff := 25.0 if not sw.is_empty() and sw.go else 16.0 if not sw.is_empty() and act.t < act.W.wind else 12.0
	if kind == "troll":
		stiff *= .6
	for i in 2:
		tv += ((want - ts) * stiff * stiff - tv * stiff * 1.25) * dt * .5
		ts += tv * dt * .5
		hips_v += ((want.y * .5 - hips) * stiff * stiff * 1.9 - hips_v * stiff * 1.9) * dt * .5
		hips += hips_v * dt * .5
	ts = ts.clamp(Vector3(-.6, -1.3, -.7), Vector3(.6, 1.3, .9))
	# weight goes back before a blow and forward with it
	var lean := 0.0
	if not sw.is_empty():
		var hard: float = 1.0 + .5 * act.pw
		lean = -.075 * hard if act.t < act.W.wind else (.2 if act.dir.z > 0.0 else .17) * hard if act.t < act.W.hit + .1 else .05
		if act.stop:
			lean = minf(lean, .03)
	elif stun > 0.0:
		lean = -.07
	elif not guard.is_empty():
		lean = -.02
	shift_v += ((lean - shift) * 260.0 - shift_v * 27.0) * dt
	shift = clampf(shift + shift_v * dt, -.16, .3)
	idle += dt
	breath = fposmod(breath + dt * (.24 + .5 * (1.0 - st / 100.0) + .12 * gait), 1.0)
	nod_v += (-nod * 190.0 - nod_v * 15.0) * dt
	nod = (nod + nod_v * dt).clamp(Vector2(-.7, -.7), Vector2(.7, .7))
	if crawl:
		_pose_crawl(dt)
		_blend()
		_haul(dt)
		_hang_arms(dt)
		return
	_step_feet(dt)
	# the hips ride on the legs: as high as the planted feet allow
	var base: float = (C.hip - .02 * sz) * (1.0 - .45 * low) - (.05 * sz if not act.is_empty() or not guard.is_empty() else 0.0)
	var reach: float = (C.thigh + C.shin) * .985
	var top := base
	for ft in feet:
		if not ft.sw:
			var d: float = Vector2(ft.pos.x - root.p.x, ft.pos.z - root.p.z).length() - C.wide * .7
			top = minf(top, sqrt(maxf(.1, reach * reach - maxf(0.0, d) ** 2)) + C.ankle - C.leg.y + (ft.pos.y - y))
	hip_v += ((top - hip_y) * 420.0 - hip_v * 30.0) * dt
	hip_y = clampf(hip_y + hip_v * dt, base * .6, C.hip + .02)
	var on_ := (1.0 if feet[0].sw else 0.0) - (1.0 if feet[1].sw else 0.0)
	roll += (on_ - roll) * (1.0 - exp(-dt * 15.0))
	var still_ := 1.0 - gait
	sway += (on_ * .035 * sz + sin(idle * .83) * .012 * sz * still_ - sway) * minf(1.0, dt * 9.0)
	# up and down with every step: walking highest over the standing leg, running highest in the air
	var fast_ := clampf((sp - 1.8) / 2.6, 0.0, 1.0)
	var bob := -cos(TAU * (fposmod(phase * 2.0, 1.0) - lerpf(.1, .36, fast_))) * lerpf(.011, .03, fast_) * sz * gait
	# standing, the hips follow the feet and the shoulders lead the turn
	var turn := clampf((angle_difference(yaw, feet[0].yaw) + angle_difference(yaw, feet[1].yaw)) * .5, -.7, .7) * still_
	var ff := (feet[1].pos - feet[0].pos).dot(f) / sz
	var yb := Basis(Vector3.UP, yaw)
	var hb := yb * Basis(Vector3.UP, clampf(hips, -.7, .7) + ff * .33 * gait + turn * .75) * Basis(Vector3.BACK, -ts.z * .4) * Basis(Vector3.RIGHT, ts.x * .4 + roll * .06 * gait)
	var hp := Vector3(root.p.x, y + hip_y + bob - (.02 * gait * fast_ + absf(shift) * .22) * sz, root.p.z) + r * sway + f * (shift * sz - low * .1)
	var sb := yb * Basis(Vector3.UP, ts.y - ff * .3 * gait + turn * .25) * Basis(Vector3.BACK, -ts.z - low * .7 + sin(breath * TAU) * (.011 + .03 * (1.0 - st / 100.0))) * Basis(Vector3.RIGHT, ts.x - roll * .035 * gait)
	var pb := Basis(hb.get_rotation_quaternion().slerp(sb.get_rotation_quaternion(), .3))
	_put("belly", hp, pb)
	var spn: Vector3 = hp + pb * C.spine
	_put("chest", spn, sb)
	# the head keeps looking at what matters
	var ld := look.normalized() if look != Vector3.ZERO else f
	var ly := clampf(angle_difference(yaw, atan2(-ld.z, ld.x)), -1.1, 1.1)
	var lb := yb * Basis(Vector3.UP, ly) * Basis(Vector3.BACK, clampf(asin(clampf(ld.y, -1, 1)), -.8, .7) - ts.z * .15)
	# it turns quickly, but it does turn: kept in the space of the shoulders
	var hq := sb.get_rotation_quaternion().inverse() * sb.get_rotation_quaternion().slerp(lb.get_rotation_quaternion(), .8)
	head_q = head_q.slerp(hq, 1.0 - exp(-dt * (40.0 if me else 13.0)))
	_put("head", spn + sb * C.neck, sb * Basis(head_q) * Basis(Vector3.BACK, nod.x) * Basis(Vector3.RIGHT, nod.y))
	for i in 2:
		var s := "L" if i == 0 else "R"
		var k := -1.0 if i == 0 else 1.0
		var ft := feet[i]
		var hj: Vector3 = hp + hb * Vector3(C.leg.x, C.leg.y, C.leg.z * k)
		var back: float = clampf((ft.pos - _home(i)).dot(root.v.normalized() if root.v.length() > .3 else f) / sz, -.6, .6)
		var heel := maxf(0.0, -back) * (.16 + .1 * fast_) * sz if not ft.sw else ft.h0 * (1.0 - smoothstep(0.0, .55, ft.u)) + sin(PI * clampf(ft.u, 0.0, 1.0)) * (.03 + .09 * fast_ * gait) * sz
		heel = lerpf(ft.heel, heel, 1.0 - exp(-dt * 38.0))
		ft.heel = heel
		var an: Vector3 = ft.pos + Vector3(0, C.ankle + ft.lift + heel, 0)
		if kick > 0.0 and i == 1:
			# the knee comes up, the leg shoots out, and comes back the same way
			an = an.lerp(hj + f * .34 + Vector3(0, -.3, 0), _kick_up())
			var x := 1.0 - kick / KICK
			an = an.lerp(hj + f * .87 + Vector3(0, .03, 0), smoothstep(.2, .4, x) * (1.0 - smoothstep(.5, .85, x)))
		var l := ik(hj, an, C.thigh, C.shin, Basis(Vector3.UP, ft.yaw) * Vector3(1, 0, .12 * k), -1.0)
		_put("thigh_" + s, hj, l[0])
		_put("shin_" + s, l[1], l[2])
		var sh: Part = P["shin_" + s]
		if sh.foot:
			var toe := -heel * 3.0 / sz if not ft.sw else lerpf(-.85, .32, smoothstep(0.0, .9, ft.u)) * gait
			ft.pit = lerpf(ft.pit, toe, 1.0 - exp(-dt * 26.0))
			var pit := ft.pit
			sh.foot.basis = (sh.tf.basis.inverse() * Basis(Vector3.UP, ft.yaw - .08 * k) * Basis(Vector3.BACK, pit)).orthonormalized()
	_pose_arms(dt, sb, spn, sw, slam, ff)
	_blend()
	_haul(dt)
	_hang_arms(dt)


const KICK := .46


## how far the knee is up in a kick
func _kick_up() -> float:
	var x := 1.0 - kick / KICK
	return smoothstep(0.0, .25, x) * (1.0 - smoothstep(.65, 1.0, x))


func _blend() -> void:
	if blend <= 0.0:
		return
	# first he gathers himself into a crouch, then he stands up out of it
	# the legs gather under him first, the head lifts early, the body follows
	var k := smoothstep(.2, .95, blend)
	if k <= 0.0:
		return
	var k_leg := smoothstep(.5, 1.0, blend)
	var k_head := smoothstep(.4, 1.0, blend)
	var goal := {}
	for n in P:
		goal[n] = P[n].tf
	for n in ["belly", "chest", "head", "upperarm_L", "upperarm_R", "forearm_L", "forearm_R", "thigh_L", "thigh_R", "shin_L", "shin_R"]:
		var p: Part = P[n]
		var to: Transform3D = goal[n]
		var q := to.basis.get_rotation_quaternion().slerp(p.fp.basis.get_rotation_quaternion(), k_leg if p.leg else k_head if n == "head" else k)
		if p.par == "":
			p.tf = Transform3D(Basis(q), to.origin.lerp(p.fp.origin, k))
		else:
			var up_: Transform3D = goal[p.par]
			var joint := P[p.par].tf * (up_.affine_inverse() * (to * -p.at)) as Vector3
			p.tf = Transform3D(Basis(q), joint + Basis(q) * p.at)


## where the shoulder of a side is
func _shoulder(sb: Basis, spn: Vector3, k: int) -> Vector3:
	return spn + sb * Vector3(C.sh.x, C.sh.y, C.sh.z * k)


func _pose_arms(dt: float, sb: Basis, spn: Vector3, sw: Dictionary, slam: float, ff: float) -> void:
	var sz: float = C.size
	var main := hand_side
	var reach: float = C.arm + C.fore - .02
	var F := _frame(aim_is if act.has("W") or me else (aim_is if aim != Vector3.ZERO else pos() + fwd() * 3.0 + Vector3(0, 1.37 * (sz if gob else 1.0), 0)))
	var near: bool = brain.get("near", false) or not guard.is_empty()
	var ms: float = sz if gob else 1.0 # the places for the hands are measured on a man
	var hand := {}
	var mid: Vector3 = spn + sb * P.chest.at
	frame_o = F
	off_x = -1.0
	if kind == "man" and (arm != "" or not sw.is_empty() or not guard.is_empty() or near):
		var w := sw
		var rate := 10.0
		if not sw.is_empty():
			rate = maxf(9.0, 3.4 / act.W.wind) if act.t < act.W.wind else 11.0
			if act.has("back") and act.frz <= 0.0: # what stopped it throws it back
				ez.main.v = act.back[0]
				ez.main.w = act.back[1]
				act.erase("back")
			if sw.out > 0.0:
				# on the way back it goes straight to where it rests
				var to := _rest(near, ff)
				w = {H = sw.H.lerp(to.H, sw.out), d = Vector3.ZERO, e = Vector3.ZERO, go = false,
					q = frame3(mirror(sw.d, main), mirror(sw.e, main)).get_rotation_quaternion().slerp(frame3(mirror(to.d, main), mirror(to.e, main)).get_rotation_quaternion(), sw.out)}
		elif not guard.is_empty() and shd.is_empty() and arm != "":
			w = guard_at(guard.x * main, guard.y, false)
			rate = 22.0
		elif me and g.charge > 0.0 and not g.throw_off and arm != "" and hold_r == null:
			# drawn back for a throw: a spear lies along your aim, an axe goes over the shoulder
			var c: float = g.charge
			w = {H = Vector3(.1 - .24 * c, .3, .32), d = Vector3(.2 - .6 * c, 1, 0).normalized() if arm in ["axe", "mace", "hammer"] else Vector3(1, .06, -.06).normalized(), e = Vector3.DOWN, go = false}
			rate = 16.0
		elif not job.is_empty():
			w = Goblin.hands(self, F)
			rate = 16.0
		elif hold_r == null:
			w = _rest(near, ff)
		if not w.is_empty():
			var m := {H = mirror(w.H, main), d = mirror(w.d, main), e = mirror(w.e, main), go = w.go}
			if w.has("q"):
				m.q = w.q
			var c := _ease("main", m, rate, dt)
			var sh := _shoulder(sb, spn, main)
			var h := F * (c.H * ms as Vector3)
			if not sw.is_empty() and sw.far > 0.0 and sw.out < 1.0:
				# the shoulder has gone ahead: the arm is stretched from where it really is
				var hl := F.affine_inverse() * h
				var sl := F.affine_inverse() * sh
				var full: float = .985 * (C.arm + C.fore)
				var ahead := sl.x + sqrt(maxf(.04, full * full - (hl.y - sl.y) ** 2 - (hl.z - sl.z) ** 2))
				# somebody close by gets it from a bent arm, or the blade would land with its hilt
				var room: float = (aim_is - F.origin).dot(F.basis.x) - gun().len * (.35 if act.dir.z > 0.0 else .45) + (.2 if act.dir.z > 0.0 else 0.0)
				# a cut lands a little beside where you look, and the blade reaches past it. What lies on the ground is too thin for
				# the one, and behind it lies the next thing: there the end of the weapon comes down right on the spot
				var down: float = smoothstep(.4, .2, aim_is.y - y) if act.dir.z == 0.0 and arm != "" else 0.0
				room -= (gun().len * .55 - .18) * down
				hl.x = lerpf(hl.x, minf(ahead, maxf(.34 * ms, room)), sw.far * (1.0 - sw.out))
				hl.y -= LANDS.y * ms * down * sw.far * (1.0 - sw.out)
				hl.z -= LANDS.z * ms * main * down * sw.far * (1.0 - sw.out)
				h = F * hl
			h = _room(main, sh + (h - sh).limit_length(reach), sb, mid)
			h = sh + (h - sh).limit_length(reach)
			if act.has("grip"): # the blade is held fast: it goes where the wound goes
				var far: Vector3 = act.grip.p.tf * act.grip.l - act.grip.at
				h = sh + (h + far.limit_length(.5) - sh).limit_length(reach)
			hand[main] = h
			if arm != "":
				var q: Quaternion = F.basis.get_rotation_quaternion() * c.q
				if not sw.is_empty() and act.dir.z > 0.0 and h.distance_to(aim_is) > .3:
					# a thrust goes to the very spot you look at
					var x0 := q * Vector3.RIGHT
					var to := (aim_is - h).normalized()
					if x0.dot(to) > .3:
						q = Quaternion.IDENTITY.slerp(Quaternion(x0, to), smoothstep(.5, 1.0, act.t / act.W.wind) * (1.0 - sw.out) * smoothstep(.3, .6, x0.dot(to))) * q
				var L: float = gun().len
				var pole := _pole()
				var gr: float = L * (.1 if not sw.is_empty() and act.dir.z > 0 else .04) if pole else L * .5 - .08
				slide = lerpf(slide, gr, 1.0 - exp(-dt * 14.0)) if pole and main_t else gr # the hand slides along the shaft
				gr = slide
				var x := q * Vector3.RIGHT
				arm_node.global_transform = Transform3D(Basis(q), h + x * gr)
				grip_m = Transform3D(Basis(q), h)
				blade = {a = h, b = h + x * (gr + L * .5), q = q}
				if pole and shd.is_empty():
					off_x = .12 + .28 * (1.0 if sw.is_empty() or act.t < act.W.wind else clampf(absf(act.t - act.W.hit) / .2, 0, 1))
					hand[-main] = h + x * off_x
				elif shd.is_empty() and not guard.is_empty():
					off_x = .3 if L > .6 and guard.y > .5 and absf(guard.x) < .5 else -1.0 # only a blade held across needs both hands
					if off_x > 0.0:
						hand[-main] = h + x * .3
			else:
				grip_m = Transform3D(F.basis, h)
				blade = {a = sh, b = h + F.basis.x * .06, q = Quaternion.IDENTITY}
			if arm == "" and shd.is_empty():
				hand[-main] = F * mirror(ms * Vector3(.34, .04 + (guard.y * .15 if not guard.is_empty() else 0.0), -.15), main)
				if not guard.is_empty():
					hand[main] = F * mirror(ms * Vector3(.36, .08 + guard.y * .2, .1 + guard.x * .2), main)
	# the free hand keeps the balance: up before the chest, pulled back when the other strikes
	if kind == "man" and shd.is_empty() and arm != "" and not _pole() and not hand.has(-main) and (near or not sw.is_empty()) and hold_l == null:
		# it reaches out ahead while the weapon is drawn back, and is torn back when the weapon comes
		var fh := Vector3(.25, -.27, -.2)
		if not sw.is_empty():
			var back: bool = act.dir.x < -.3 and act.dir.z == 0.0
			var u1 := smoothstep(0.0, act.W.wind, act.t)
			var u2 := smoothstep(act.W.wind, act.W.hit, act.t)
			fh = fh.lerp(Vector3(.16, -.3, -.34) if back else Vector3(.44, -.06, -.26), u1).lerp(Vector3(-.1, -.3, -.46) if back else Vector3(-.12, -.22, -.4), u2).lerp(fh, smoothstep(act.W.hit + .1, act.W.dur, act.t))
		var o := _ease("off", {H = mirror(fh, main), d = Vector3.RIGHT, e = Vector3.UP, go = false}, 11.0, dt)
		var s0 := _shoulder(sb, spn, -main)
		hand[-main] = s0 + (F * (o.H * ms as Vector3) - s0).limit_length(reach * .97)
	if kind == "troll" and act.has("W"):
		hand.merge(Troll.hands(self, act, func(k): return _shoulder(sb, spn, k)), true)
		for k in hand:
			hand[k] = mid + sb * mirror(Troll._room(mirror(sb.inverse() * (hand[k] - mid), k)), k)
	if not shd.is_empty() and arm_ok("L" if main > 0 else "R"):
		var w := guard_at(guard.x * main, guard.y, true) if not guard.is_empty() else {H = Vector3(.33, -.2, -.17), d = Vector3(.92, 0, -.38).normalized(), e = Vector3.UP, go = false} if near or not act.is_empty() else {H = Vector3(.1, -.42, -.3), d = Vector3(.35, 0, -.94).normalized(), e = Vector3.UP, go = false}
		if me and g.charge > 0.0 and g.throw_off: # lying flat, and drawn across the body
			w = {H = Vector3(.34 - .12 * g.charge, -.02, -.12 + .3 * g.charge), d = F.basis.inverse() * Vector3.UP, e = Vector3.RIGHT, go = false}
		var c := _ease("off", {H = mirror(w.H, main), d = mirror(w.d, main), e = w.e, go = false}, 24.0 - 1.4 * shd.kg if not guard.is_empty() else 9.0, dt)
		var sh := _shoulder(sb, spn, -main)
		var h := F * (c.H as Vector3)
		h = _room(-main, sh + (h - sh).limit_length(reach), sb, mid)
		h = sh + (h - sh).limit_length(reach)
		hand[-main] = h
		var q: Quaternion = F.basis.get_rotation_quaternion() * c.q
		grip_o = Transform3D(Basis(q), h)
		shd_node.global_transform = Transform3D(Basis(q), h + q * Vector3(.07, 0, 0))
	if hold_r != null and (act.is_empty()):
		hand[main] = hold_r
	if hold_l != null:
		hand[-main] = hold_l
	for k in [-1, 1]:
		var s := "R" if k > 0 else "L"
		var sh := _shoulder(sb, spn, k)
		var to: Vector3
		# who moves this hand. When that changes, it glides over instead of jumping
		var by := "" if not hand.has(k) or not arm_ok(s) else "hold" if (k == main and hold_r != null and act.is_empty()) or (k == -main and hold_l != null) else "pole" if k == -main and _pole() else "arm"
		if by != "":
			var l: Vector3 = sb.inverse() * (hand[k] - sh)
			if arms_by.get(k, "") != by:
				arms_o[k] = arms_l.get(k, l) - l
			arms_o[k] *= exp(-dt * 13.0)
			var now := l + (arms_o[k] as Vector3)
			arms_v[k] = ((now - arms_l.get(k, now)) / dt).limit_length(2.5)
			arms_l[k] = now
			to = sh + sb * now
			if k == -main and shd.is_empty():
				to = _room(k, to, sb, mid)
		else:
			# idle arms swing against the legs, as far as the feet really move
			var run := clampf(root.v.length() / sz / 5.0, 0.0, 1.0) * gait
			var a: float = -ff * k * (.62 - .2 * run) * gait
			var lo := Vector3((.05 + a * .8) * sz + run * .09, (-.56 + absf(a) * .12 + run * (.24 + maxf(0.0, a) * .4)) * sz * (1.45 if kind == "troll" else 1.0), k * (.05 - run * .1) * sz)
			if not arms_l.has(k):
				arms_l[k] = lo
				arms_v[k] = Vector3.ZERO
			# arms have weight: they stay behind when the body starts, and swing on when it stops
			lo -= sb.inverse() * acc.limit_length(14.0) * .008
			arms_v[k] += ((lo - arms_l[k]) * 190.0 - arms_v[k] * 19.0) * dt
			arms_l[k] += arms_v[k] * dt
			to = sh + sb * arms_l[k]
		var el := ELBOW
		if k == main and not sw.is_empty():
			el = (sw.el as Vector3).lerp(ELBOW, sw.out)
		elif kind == "troll" and by == "arm": # across the breast the elbow goes ahead of it, or the arm would lie inside
			var at: Vector3 = mirror(sb.inverse() * ((paws[k].hand() if paws.has(k) and paws[k].live else to) - sh), k)
			el = ELBOW.lerp(Vector3(1.0, -.3, .4), smoothstep(.1, -.7, at.z))
			if act.get("k", "") in ["slam", "hurl"]: # lifted over the head it points out to the side
				el = el.lerp(Vector3(-.1, -.35, 1.0), smoothstep(-1.0, -.3, at.y))
		elif not guard.is_empty() and by == "arm":
			el = Vector3(-.3, -.8, .9)
		elif by == "":
			el = ELBOW.lerp(Vector3(-1.0, -.6, .35), gait)
		el.z *= k
		elb[k] = (elb[k] as Vector3).lerp(el, 1.0 - exp(-dt * 16.0))
		var l := ik(sh, to, C.arm, C.fore, _elbow(k, sh, to, sb, mid) if by != "" else sb * (elb[k] as Vector3), 1.0)
		_put("upperarm_" + s, sh, l[0])
		_put("forearm_" + s, l[1], l[2])
		arms_by[k] = by


func _pose_crawl(dt: float) -> void:
	var sz: float = C.size
	var f := fwd()
	var yb := Basis(Vector3.UP, yaw)
	phase = fposmod(phase + root.v.length() * dt * 1.1 / sz, 1.0)
	var a := sin(phase * TAU)
	var hp := Vector3(root.p.x, y + (.11 if bony else .16 * sz if kind == "man" else .5), root.p.z)
	hip_y = .5 * C.hip
	var hb := yb * Basis(Vector3.RIGHT, a * .1) * Basis(Vector3.BACK, -1.5)
	var sb := yb * Basis(Vector3.RIGHT, -a * .12) * Basis(Vector3.BACK, -1.28 - ts.z * .3 + (.3 * absf(Bones.lunge(self)) if bony else 0.0))
	_put("belly", hp, hb)
	var spn: Vector3 = hp + hb * C.spine
	_put("chest", spn, sb)
	_put("head", spn + sb * C.neck, yb * Basis(Vector3.BACK, -.25))
	for k in [-1, 1]:
		var s := "R" if k > 0 else "L"
		var sh := _shoulder(sb, spn, k)
		var u: float = a * k
		var to: Vector3 = sh + f * (.38 + .16 * u) * sz + right() * k * .06 * sz
		to.y = y + (.05 + maxf(0.0, cos(phase * TAU) * k) * .1) * sz
		var l := ik(sh, to, C.arm, C.fore, right() * k + Vector3(0, .5, 0), 1.0)
		_put("upperarm_" + s, sh, l[0])
		_put("forearm_" + s, l[1], l[2])
		var hj: Vector3 = hp + hb * Vector3(0, C.leg.y, C.leg.z * k)
		var an: Vector3 = hj - f * (.76 + .1 * u) * sz + right() * k * .08
		an.y = y + .07 * sz
		l = ik(hj, an, C.thigh, C.shin, right() * k + Vector3(0, -.4, 0), -1.0)
		_put("thigh_" + s, hj, l[0])
		_put("shin_" + s, l[1], l[2])


func _hang_arms(_dt: float) -> void:
	# weapons and shields of someone who lies or crawls
	if rag or crawl:
		if arm != "":
			var p: Part = P["forearm_" + ("R" if hand_side > 0 else "L")]
			arm_node.global_transform = p.tf * Transform3D(Basis.IDENTITY, Vector3(gun().len * .5 - .08, -.135 if gob else -.17, 0))
			var x := p.tf.basis.x
			var h := p.tf * Vector3(0, -.135 if gob else -.17, 0)
			blade = {a = h, b = h + x * gun().len, q = p.tf.basis.get_rotation_quaternion()}
		if not shd.is_empty():
			var p: Part = P["forearm_" + ("L" if hand_side > 0 else "R")]
			shd_node.global_transform = p.tf * Transform3D(Basis(Vector3.UP, PI * .5 * hand_side), Vector3(0, 0, -.08 * hand_side))


## the drawn body follows, and the solver learns where the limbs are
func apply() -> void:
	if not frozen:
		_mimic(1.0 / 60.0)
	for n in P:
		var p: Part = P[n]
		if p.gone:
			continue
		if p.b and not p.b.root:
			p.tf = Transform3D(Basis(p.b.q), p.b.p)
		elif p.b:
			p.b.p = p.tf.origin
			p.b.q = p.tf.basis.get_rotation_quaternion()
		p.node.transform = p.tf


## remembers this moment, before the next one is worked out
func mark() -> void:
	at_was = at_is
	arm_was = arm_is
	shd_was = shd_is
	for n in P:
		P[n].last = P[n].tf


## how fast everything moved in this moment
func measure(dt: float) -> void:
	at_is = pos()
	if arm_node:
		arm_is = arm_node.global_transform
	if shd_node:
		shd_is = shd_node.global_transform
	if rag:
		return
	for n in P:
		var p: Part = P[n]
		p.vel = (p.tf.origin - p.last.origin) / dt
		if p.dyn and p.j2:
			p.hook = P[p.par].tf * p.j2.la
		p.spin = _turn_of(p.tf.basis.get_rotation_quaternion() * p.last.basis.get_rotation_quaternion().inverse()) / dt


## between two moments of the game, for screens that show more than 60 pictures a second
func show_between(k: float) -> void:
	if frozen and _shown:
		return
	_shown = frozen
	for n in P:
		var p: Part = P[n]
		if not p.gone and p.node:
			p.node.transform = _mid(p.last, p.tf, k)
	if arm_node:
		arm_node.global_transform = _mid(arm_was, arm_is, k)
	if shd_node:
		shd_node.global_transform = _mid(shd_was, shd_is, k)


func between(k: float) -> Vector3:
	return at_was.lerp(at_is, k) if at_was.distance_squared_to(at_is) < 1.0 else at_is


## nothing real moves two metres in one moment: that was a jump, not a movement
static func _mid(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
	if k >= 1.0 or a.origin.distance_squared_to(b.origin) > 4.0:
		return b
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), k)), a.origin.lerp(b.origin, k))


var _shown := false


# ---------------------------------------------------------------- how it looks

func _shape(p: Part, mesh: Mesh, m: Material, at := Vector3.ZERO) -> void:
	var i := Mo.add(p.node, mesh, m, at)
	i.set_meta("shape", true)
	if m is ShaderMaterial or p.node.get_child_count() == 1 or m == p.node.get_child(0).material_override:
		i.set_meta("skin", true)
		if p.n == "head" and not p.node.has_meta("whole"):
			p.node.set_meta("whole", mesh) # skull.gd breaks it


func _build() -> void:
	if bony:
		return _build_bones()
	if gob:
		return _build_goblin()
	var troll := kind == "troll"
	var pick := func(a: Array): return a[randi() % a.size()]
	var skin := Mo.troll_skin() if troll else null
	var dye: int = 0x4b1f1e if me else pick.call([0x33383b, 0x3a2d20, 0x2b3227, 0x3f1f1f, 0x2b2832, 0x453f30, 0x252322, 0x4a4438])
	var shirt := Mo.mat(dye, "cloth")
	var hose := Color.hex((0x2b2620 if me else pick.call([0x322c25, 0x282a2c, 0x3b3022])) << 8 | 255)
	var boot := Mo.mat(0x35271c, "cloth")
	# a man is put together: one of four bodies, a head that fits it, hair, a beard, how dark he is, his clothes
	var head: String = "scarred" if me else pick.call(Builds.KINDS[build].heads)
	var hair := Mo.mat(0x1f1813 if me else pick.call([0x6d675e, 0x8a857c, 0x55504a] if head == "old" else [0x241c16, 0x4a3522, 0x141110, 0x5b4027, 0x6b3a1c]), "cloth")
	var tan_ := Color.WHITE
	var flesh := Color.WHITE
	var sleeves := randf() < .65 or me
	var bracers := randf() < .6 or me
	var barefoot := randf() < .15 and not me
	if not troll:
		var k := randf_range(.6, .98) if not me else .9
		tan_ = Color(k, k * randf_range(.94, 1.0), k * randf_range(.9, 1.0))
		_face = Mo.man_face(head, tan_)
		flesh = ((Mo.man("head_" + head).get_meta("tone") as Color) * tan_.srgb_to_linear()).linear_to_srgb()
		flesh.a = 1.0
	for n in P:
		var p: Part = P[n]
		p.node = Node3D.new()
		g.world.add_child(p.node)
		var b := R.base(n)
		var k := Mo.shape(n, build)
		if troll:
			_shape(p, Mo.troll(TROLL_HEAD if b == "head" else n), skin)
			if b == "belly":
				_shape(p, Mo.troll("hips"), skin)
				_shape(p, Mo.troll("skirt"), Mo.both(skin))
			elif b == "shin":
				p.foot = Node3D.new()
				p.foot.position = Vector3(0, -.26, 0)
				p.node.add_child(p.foot)
				var ft := Mo.add(p.foot, Mo.troll("foot" + n.right(2)), skin)
				ft.set_meta("shape", true)
				ft.set_meta("skin", true)
			continue
		for end in ["", "_bare"] if b != "head" else []:
			if Mo.has_man(n + end, build):
				var cloth: Color = hose if p.leg else flesh if b == "forearm" and not sleeves else Color.hex(dye << 8 | 255)
				_shape(p, Mo.man(n + end, build), Mo.man_skin(end, flesh if end else cloth, build))
				p.node.get_child(-1).set_meta("skin", true)
		var gr := func(a: float, z: float, d: float, m: Material, rows := 9): _shape(p, Mo.loft(Mo.grow(Mo.slice(k, a, z), d), 20, rows), Mo.both(m))
		match b:
			"belly":
				# the hem hangs from his hips, however wide they are
				var s0: Array = Mo.slice(Mo.SHAPE.belly, -.1, -.1)[0]
				var s1: Array = Mo.slice(k, -.1, -.1)[0]
				var w := [s1[1] - s0[1], s1[2] - s0[2], s1[3] - s0[3]]
				var b0: Array = Mo.slice(Mo.SHAPE.belly, -.016, -.016)[0]
				var b1: Array = Mo.slice(k, -.016, -.016)[0]
				var r: Vector3 = p.h / MAN.parts.belly[2]
				_shape(p, Mo.loft([[-.31, .185 + w[0], .256 + w[1], .008 + w[2]], [-.2, .168 + w[0], .238 + w[1], .01 + w[2]]] + Mo.grow(Mo.slice(k, -.1, .03), .014) + [[.05, .1 * r.x, .14 * r.z, .01 + w[2]]], 20), Mo.both(shirt))
				_shape(p, Mo.loft(Mo.grow(Mo.slice(k, -.045, .015), .019), 20, 5), Mo.both(boot))
				_shape(p, Mo.box(.016, .05, .045), Mo.mat(0x6e5a2c, "metal"), Vector3(.164 + b1[1] + b1[3] - b0[1] - b0[3], -.016, 0))
			"chest":
				if me:
					_shape(p, Mo.loft([[-.3, .18, .26, -.045]] + Mo.slice(k, -.1, .245).map(func(q): return [q[0], q[1] - .002, q[2] + .014, q[3] - .034]), 26, 14), Mo.both(Mo.mat(0x211d1b, "cloth")))
			"head":
				_shape(p, Mo.man("head_" + head), _face)
				if randf() < (.45 if head == "old" else .85) or me:
					_shape(p, Mo.man("hair_%s_%s" % [head, "short" if randf() < .55 and not me else "long"]), hair)
					p.node.get_child(-1).set_meta("hair", true)
				if randf() < .6 or me:
					_shape(p, Mo.man("beard_%s_%s" % [head, "short" if randf() < .6 or me else "long"]), hair)
			"forearm":
				if bracers:
					gr.call(-.085, .06, .008, boot, 7)
			"shin":
				p.foot = Node3D.new()
				p.foot.position = Vector3(0, -.203, 0)
				p.node.add_child(p.foot)
				if barefoot:
					var bare := Mo.add(p.foot, Mo.man("foot%s_bare" % n.right(2), build), Mo.man_skin("_bare", flesh, build))
					bare.set_meta("shape", true)
					bare.set_meta("skin", true)
					continue
				gr.call(-.21, .05, .007, boot, 10)
				gr.call(.03, .055, .013, boot, 4)
				var ft := Mo.foot(1.0, boot)
				p.foot.add_child(ft)
	for n in P:
		for m in P[n].node.find_children("*", "MeshInstance3D", true, false):
			m.layers = 2
	if not bony:
		_insides()


func _build_bones() -> void:
	var skin := Mo.bones_skin()
	for n in P:
		var p: Part = P[n]
		p.node = Node3D.new()
		g.world.add_child(p.node)
		_shape(p, Mo.bones(n), skin)
		if n in ["chest", "belly"]:
			Mo.add(p.node, Mo.bones(n + "_rag"), Mo.both(skin))
		elif n == "head":
			var j := Node3D.new()
			j.position = Bones.JAW
			p.node.add_child(j)
			Mo.add(j, Mo.bones("jaw"), skin)
			p.set_meta("jaw", j)
		elif R.base(n) == "shin":
			p.foot = Node3D.new()
			p.foot.position = Vector3(0, -.203, 0)
			p.node.add_child(p.foot)
			Mo.add(p.foot, Mo.bones("foot" + n.right(2)), skin)
		for m in p.node.find_children("*", "MeshInstance3D", true, false):
			m.layers = 2


func _build_goblin() -> void:
	var skin := Mo.goblin_skin(randi() % 4)
	for n in P:
		var p: Part = P[n]
		p.node = Node3D.new()
		g.world.add_child(p.node)
		_shape(p, Mo.goblin(n), skin)
		if n in ["chest", "belly"]:
			Mo.add(p.node, Mo.goblin(n + "_rag"), Mo.both(skin))
		elif R.base(n) == "shin":
			p.foot = Node3D.new()
			p.foot.position = Vector3(0, -.125, 0)
			p.node.add_child(p.foot)
			var ft := Mo.add(p.foot, Mo.goblin("foot" + n.right(2)), skin)
			ft.set_meta("shape", true)
			ft.set_meta("skin", true)
		for m in p.node.find_children("*", "MeshInstance3D", true, false):
			m.layers = 2
	_insides()


## the face lives: it blinks, looks at you, snarls in a blow, screams, and goes slack in the end
func _mimic(dt: float) -> void:
	if bony and not P.head.gone:
		return Bones.jaw(self, dt)
	if not _face or P.head.gone:
		return
	_wink -= dt
	if _wink < -.13:
		_wink = randf_range(1.2, 5.0)
	var shut := 1.0 if out > 0.0 else .62 if dead else maxf(.45 * minf(1.0, pain / grit()), 1.0 - absf(_wink + .065) / .065 if _wink < 0.0 else 0.0)
	var scream := 0.0 if dead or out > 0.0 else clampf((mouth_t - sim.time) * 4.0, 0.0, 1.0)
	var mad := 0.0 if dead or out > 0.0 else 1.0 if act.has("W") or scream > 0.0 else .55 if brain.get("near", false) else .15
	var d: Vector3 = P.head.tf.basis.inverse() * look.normalized()
	var k := 1.0 - exp(-dt * 16.0)
	for q in [["blink", shut, 1.0 if _wink < 0.0 else k], ["open", scream, k], ["anger", mad, k * .5], ["slack", 1.0 if dead or out > 0.0 else 0.0, k * .3], ["gaze", Vector2(clampf(d.z * 1.5, -1, 1), clampf(d.y * 1.5, -1, 1)), k]]:
		var was = _mien.get(q[0], q[1])
		var now = lerp(was, q[1], q[2])
		if not _mien.has(q[0]) or not is_equal_approx(was, now) if q[0] != "gaze" else true:
			_face.set_shader_parameter(q[0], now)
		_mien[q[0]] = now


var _face: ShaderMaterial = null
var _mien := {}
var _wink := 1.0
var mouth_t := 0.0 ## until when he screams
var _seen := 0.0


func _bone(p: Part, what: String, mesh: Mesh, c: int, at := Vector3.ZERO, rot := Vector3.ZERO, sc := Vector3.ONE) -> void:
	var m := Mo.add(p.node, mesh, Mo.mat(c, "bone"), at, rot, sc)
	m.set_meta("bone", true)
	m.visible = false
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not p.inside.has(what):
		p.inside[what] = []
	p.inside[what].append(m)


static func _ring(r: float, tube: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - tube
	t.outer_radius = r + tube
	t.rings = 14
	t.ring_segments = 6
	return t


## bones and organs, where the rules say they are. A troll has the same ones, only larger
func _insides() -> void:
	const BONE := 0xe9dfc6
	for n in P:
		var p: Part = P[n]
		var b := R.base(n)
		var k: Vector3 = p.h / MAN.parts[b][2]
		if build != "": # fat and muscle lie round the same bones
			k = Vector3(minf(1.0, k.x), 1.0, minf(1.0, k.z))
		var t: float = 1.0 if kind == "man" else 3.4
		var size := (k.x + k.z) * .5
		match b:
			"belly":
				_bone(p, "Guts", _ring(.055, .028), 0xc98f78, Vector3(.02, 0, 0) * k, Vector3(.4, 0, .5), k)
				_bone(p, "Guts", _ring(.04, .024), 0xb87a68, Vector3(.03, -.06, .01) * k, Vector3(1.2, .4, 0), k)
				_bone(p, "Liver", Mo.ball(.045), 0x5a1f1c, Vector3(.03, .075, .045) * k, Vector3.ZERO, k * Vector3(1, .6, 1.3))
				_bone(p, "Spine", Mo.box(.035 * t, p.h.y * 2.0, .04 * t), BONE, Vector3(-.06 * k.x, 0, 0))
			"chest":
				for i in 5:
					_bone(p, "Ribs", _ring(.1, .009), BONE, Vector3(0, .13 - i * .055, 0) * k, Vector3(0, 0, -.12), k * Vector3(.9 - absf(i - 2) * .05, 1, 1.35 - absf(i - 2) * .08))
				for z in [-.07, .07]:
					_bone(p, "Lung", Mo.ball(.058), 0xd08a86, Vector3(0, .02, z) * k, Vector3.ZERO, k * Vector3(.8, 1.55, .85))
				_bone(p, "Heart", Mo.ball(.042), 0x9c2a38, Vector3(.035, .01, -.02) * k, Vector3.ZERO, Vector3.ONE * size)
				_bone(p, "Spine", Mo.box(.035 * t, p.h.y * 1.95, .04 * t), BONE, Vector3(-.085 * k.x, 0, 0))
			"head":
				_bone(p, "Skull", Mo.ball(.092, 16), BONE, Vector3(-.005, .045, 0) * k, Vector3.ZERO, k * Vector3(.95, 1, .76))
				_bone(p, "Skull", Mo.box(.07, .05, .07), BONE, Vector3(.035, -.045, 0) * k, Vector3.ZERO, k)
				for s in [-1, 1]:
					_bone(p, "Eye", Mo.ball(.016), 0x1a1210, Vector3(.074, .025, s * .031) * k, Vector3.ZERO, k)
				_bone(p, "Neck bone", Mo.box(.03 * t, .13 * k.y, .03 * t), BONE, Vector3(-.03, -.13, 0) * k)
			"upperarm":
				_bone(p, "Arm bone", Mo.cyl(.016 * t, .016 * t, p.h.y * 1.75, 7), BONE)
			"forearm":
				for z in [-.013, .013]:
					_bone(p, "Forearm bones", Mo.cyl(.01 * t, .01 * t, p.h.y * 1.4, 6), BONE, Vector3(0, .02 * k.y, z * t))
			"thigh":
				_bone(p, "Thigh bone", Mo.cyl(.022 * t, .02 * t, p.h.y * 1.75, 7), BONE)
			"shin":
				_bone(p, "Shin bone", Mo.cyl(.018 * t, .015 * t, p.h.y * 1.65, 7), BONE)


## skin, cloth and armour turn to glass, or back
func glass(on_: bool, dt: float) -> void:
	var was := _seen
	if bony: # there is nothing to look through
		return
	_seen = move_toward(_seen, 1.0 if on_ else 0.0, dt * 6.0)
	if _seen == 0.0 and was == 0.0:
		return
	for n in P:
		var p: Part = P[n]
		if p.gone or not p.node:
			continue
		for m in p.node.find_children("*", "MeshInstance3D", true, false):
			if m.has_meta("open"):
				pass
			elif m.has_meta("bone"):
				m.visible = _seen > .05
			else:
				m.transparency = _seen * .72


## the blade stays red. Rain washes nothing off, only a new weapon is clean
func bloody(x: float) -> void:
	if not arm_node:
		return
	gore = minf(1.0, gore + x)
	for m in arm_node.find_children("*", "MeshInstance3D", true, false):
		if not m.material_overlay:
			m.material_overlay = Mo.gore()
		m.material_overlay.set_shader_parameter("much", gore)


## blood of somebody else on this part
func stained(n: String) -> void:
	var p: Part = P[n]
	if p.gone or not p.node or p.node.find_children("*", "Decal", false, false).size() > 9:
		return
	var d := Decal.new()
	d.cull_mask = 2
	d.upper_fade = .3
	d.lower_fade = .3
	d.texture_albedo = Mo.spots_tex()
	d.texture_orm = Mo.wet_tex()
	d.basis = Basis(Vector3.UP, randf_range(-.7, .7)) * Basis(Vector3.BACK, -PI / 2) * Basis(Vector3.UP, randf() * TAU)
	d.size = Vector3.ONE * randf_range(.16, .28)
	d.position = Vector3(.06, randf_range(-.6, .6) * p.h.y, 0)
	p.node.add_child(d)


## the blow changes the shape of the body itself: a groove, a hole or a dent, in the skin and in all that is worn over it.
## False when it is too light for that, then it is only painted
func _reshape(p: Part, pt: Vector3, n: Vector3, h: Dictionary, cut: Vector3, broken: bool, thick: float) -> bool:
	var man := kind == "man"
	var sz := 1.0 if man else 2.0
	var hard: float = clampf(h.raw / C.E, 0.0, 1.5)
	var stopped: bool = h.has("piece") and not h.pierced
	if p.carved >= 8 or (h.pierced and h.depth < .012 * sz) or (not h.pierced and hard < .12):
		return false
	var hides := _hides(p)
	var up_: Basis = p.tf.basis.inverse()
	var at: Vector3 = p.tf.affine_inverse() * pt
	var u := -(up_ * n).normalized()
	# the skin is not exactly where the solver thinks it is: look for it
	var far := 1.0 * sz
	var d := -1.0
	for way in [-u, (Vector3(0, clampf(at.y, -p.h.y, p.h.y) * .8, 0) - at).normalized()]:
		for q in hides:
			if q[0].has_meta("skin"):
				var l := Mo.meets(q[0].mesh, q[1], at - way * far, way)
				if l >= 0.0 and (d < 0.0 or l < d):
					d = l
		if d >= 0.0:
			at += way * (d - far)
			u = -way
			break
	if d < 0.0:
		return false
	# straight out of the body, only leaning a little to where the blow came from
	var round_ := Vector3(at.x / (p.h.x * p.h.x), (at.y / (p.h.y * p.h.y)) * (1.0 if p.n == "head" else .15), at.z / (p.h.z * p.h.z)).normalized()
	u = (u * .45 + round_).normalized()
	var x := up_ * cut if cut != Vector3.ZERO else Vector3(randf() - .5, randf() - .5, randf() - .5)
	x = (x - u * x.dot(u)).normalized()
	if x.length() < .5:
		return false
	var z := x.cross(u)
	var half := (u * p.h).length()
	var w := {tf = Transform3D(Basis(x, u, z), at), sd = randf() * 9.0, back = half * .85, lip = .0, rough = 0.0, cut = h.pierced, bone = false}
	var long := (x * p.h).length() * .85
	var edge: bool = h.get("edged", false)
	if h.pierced:
		var k := clampf(h.depth / (.12 * sz), .15, 1.0)
		if edge:
			w.L = minf(long, lerpf(.05, .1, k) * sz)
			w.W = lerpf(.006, .017, k) * sz
		else:
			w.W = clampf(thick, .008, .06) * sz
			w.L = minf(long, maxf(w.W * 1.15, .017 * sz))
		w.W = minf(w.W, (z * p.h).length() * .4)
		w.D = minf(half * .6, lerpf(.012, .034, k) * sz + w.W * .4)
		w.lip = w.W * .32
		if h.get("exit", false): # the skin bursts outwards
			w.L = minf(long, maxf(w.L, w.W * 1.15) * 1.5)
			w.W = minf(w.W * 1.8, (z * p.h).length() * .4)
			w.lip = w.W * .8
		w.bone = edge and (broken or h.out.any(func(q): return q.q.bone and q.state != "untouched")) and p.n != "belly"
	else:
		var plate: bool = stopped and h.piece.kind == "plate"
		w.L = minf(long * 1.1, (lerpf(.045, .085, minf(1.0, hard)) + thick * .35) * sz)
		w.W = w.L
		if edge: # a blade that did not get through leaves a crease
			w.L = minf(long, .075 * sz)
			w.W = .016 * sz
		w.D = lerpf(.007, .036, minf(1.0, hard)) * sz * (1.6 if broken else 1.0) * (1.0 if p.n != "head" else 2.0 if broken else 1.5) * (.55 if stopped and not plate else 1.0)
		if p.n == "head": # a skull caves in, it does not give softly like a belly
			w.L = minf(w.L, .062 * sz)
			w.W = w.L
		w.D = minf(minf(w.D, half * .55), w.W * .85)
		w.lip = w.D * .13
		w.rough = 1.0 if broken else .35
	p.carved += 1
	for q in hides:
		var m: MeshInstance3D = q[0]
		w.inner = m.has_meta("skin")
		var r := Mo.carve(m.mesh, q[1], w)
		if r.is_empty():
			continue
		m.mesh = r[0]
		if r[1]:
			var i := Mo.add(m.get_parent(), r[1], Mo.raw_meat())
			i.transform = m.transform
			i.layers = 2
			i.set_meta("flesh", true)
	return true


## wounds you can see: a cut runs the way the blade went, a stab is small and deep, a mace leaves a bruise
func _mark(p: Part, pt: Vector3, n: Vector3, h: Dictionary, cut: Vector3, broken := false, thick := 0.0) -> void:
	if p.gone:
		return
	var real: bool = h.get("bored", false) or _reshape(p, pt, n, h, cut, broken, thick)
	if h.has("piece") and not h.pierced:
		return
	var sz: float = 1.0 if kind == "man" else 2.0
	var d := Decal.new()
	d.cull_mask = 2
	d.upper_fade = .3
	d.lower_fade = .3
	var u := -(p.tf.basis.inverse() * n).normalized()
	var x := p.tf.basis.inverse() * cut if cut != Vector3.ZERO else Vector3(randf() - .5, randf() - .5, randf() - .5)
	d.basis = frame3((x - u * x.dot(u)).normalized(), u)
	d.position = p.tf.affine_inverse() * pt
	d.sorting_offset = 1.0
	if h.pierced:
		var wide: float = .19 if h.get("edged", false) else clampf(thick * 2.6, .13, .3) if h.get("exit", false) else .075
		d.texture_albedo = Mo.smear_tex() if real else Mo.gash_tex()
		d.texture_orm = Mo.wet_tex()
		d.size = Vector3(wide, .16, clampf(.03 + h.depth * .3, .04, .075)) * sz
	else:
		d.texture_albedo = Mo.bruise_tex()
		d.size = Vector3(.13, .16, .13) * sz
	p.node.add_child(d)
	if h.pierced:
		# blood runs down from it, whichever way he stood
		var b := Decal.new()
		b.cull_mask = 2
		b.upper_fade = .3
		b.lower_fade = .3
		b.texture_albedo = Mo.blood_tex()
		b.texture_orm = Mo.wet_tex()
		var size: float = sz * clampf(.6 + h.bleed * 1.5, .7, 1.5)
		b.size = Vector3(.17 * size, .18 * sz, .26 * size)
		var dn := p.tf.basis.inverse() * Vector3.DOWN
		dn -= u * dn.dot(u)
		if dn.length() < .1:
			dn = d.basis.x
		dn = dn.normalized()
		b.basis = Basis(u.cross(dn), u, dn)
		b.position = d.position + dn * .05 * size
		p.node.add_child(b)
	var ds := p.node.find_children("*", "Decal", false, false)
	if ds.size() > 14:
		ds[0].queue_free()
