extends RefCounted
## The rigid body solver from the browser version (extended position based dynamics), in Godot.
## Bodies are made of capsules and boxes. Joints, ropes, springs and gears all report the force they carry.

const GRAV := 14.0
const DRUM := 0.12
const HANDLE := 0.45
const CRANKSPEED := 9.0
const BINS := 14


class Body:
	var id := 0
	# where the fast solver keeps it
	var row := -1
	var rare := true ## something that seldom changes did
	var shape := true ## it has another shape
	var stamp := 0
	var pressed := false
	var resting := false ## asleep in the fast solver: it does not move and nothing pushes it
	var p := Vector3.ZERO
	var q := Quaternion.IDENTITY
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var pp := Vector3.ZERO
	var pq := Quaternion.IDENTITY
	var lp := Vector3.INF ## where it was one moment ago, only for the picture
	var lq := Quaternion.IDENTITY
	var sp := Vector3.ZERO ## where it is drawn
	var sq := Quaternion.IDENTITY
	var m := 0.0:
		set(x):
			m = x
			rare = true
	var im := 0.0 ## inverse mass, 0 is fixed
	var ii := Vector3.ZERO ## inverse inertia in its own frame
	var ca := PackedVector3Array() ## capsule ends and radii
	var cb := PackedVector3Array()
	var cr := PackedFloat32Array()
	var bo := PackedVector3Array() ## boxes: middle and half size
	var bh := PackedVector3Array()
	var pts := PackedVector3Array() ## corners of the boxes
	var br := 0.0
	var damp := 0.08:
		set(x):
			damp = x
			rare = true
	## moved by the muscles of a fighter
	var root: Root = null:
		set(x):
			root = x
			rare = true
	## the body part of a fighter
	var part = null:
		set(x):
			part = x
			rare = true
	## the machine part or thing it is
	var pt := {}:
		set(x):
			pt = x
			rare = true
	var ghost := false:
		set(x):
			ghost = x
			rare = true
	var door := false:
		set(x):
			door = x
			rare = true
	var walk := false:
		set(x):
			walk = x
			rare = true
	var held := false:
		set(x):
			held = x
			rare = true
	## stuck in something, rides along
	var stick := {}:
		set(x):
			stick = x
			rare = true
	var thrown := 0.0:
		set(x):
			thrown = x
			rare = true
	var free_t := 0.0:
		set(x):
			free_t = x
			rare = true
	var fly := false:
		set(x):
			fly = x
			rare = true
	var disc := 0.0:
		set(x):
			disc = x
			rare = true
	var grp := -1:
		set(x):
			grp = x
			rare = true
	var dam := 0.0
	var sub := false ## one of the pieces of something that bends, see flex.gd
	var off := Vector3.ZERO ## and where in the whole part its middle sits
	var shy := 0.0
	var gone := false
	var asleep := {}
	var still := 0 ## for how many frames it has not moved
	var slow := 0 ## for how many it only crept
	var press := Vector3.ZERO ## somebody stands here
	var press_f := 0.0
	# gears
	var par: Body = null:
		set(x):
			par = x
			rare = true
	var rel0i := Quaternion.IDENTITY:
		set(x):
			rel0i = x
			rare = true
	var th := 0.0
	var top := 0.0
	var crank := false:
		set(x):
			crank = x
			rare = true
	var drive := false
	var back := false ## it is cranked the other way
	var ratio := 1.0:
		set(x):
			ratio = x
			rare = true
	var sense := 0
	# bending
	var bend := false
	var bx := 0 ## axis it is long along (0 or 2)
	var bl := 0.0
	var bsig := 0.0:
		set(x):
			bsig = x
			rare = true
	var bfix := 0
	var bcap_i := PackedInt32Array()
	var bcap_s := PackedFloat32Array()
	var bf := PackedVector3Array()
	var bc := PackedVector3Array()
	var bu := Vector3.RIGHT
	var bv0 := Vector3.ZERO
	var bw0 := Vector3.ZERO
	var bload := 0.0
	var bat := 0.0
	var bpeak := 0.0

	func to_w(l: Vector3) -> Vector3:
		return q * l + p

	func to_l(x: Vector3) -> Vector3:
		return q.inverse() * (x - p)

	func vel_at(r: Vector3) -> Vector3:
		if root:
			return Vector3(root.v.x, 0, root.v.z)
		return v + w.cross(r)

	func measure() -> void:
		shape = true
		br = 0.0
		for i in ca.size():
			br = maxf(br, maxf(ca[i].length(), cb[i].length()) + cr[i])
		pts = PackedVector3Array()
		for k in bo.size():
			for i in 8:
				var c := bo[k] + bh[k] * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
				pts.append(c)
				br = maxf(br, c.length())
		if wheel():
			br = maxf(br, disc + .02)

	## a rolling wheel: a flat disc with a round rim. Gears have a disc too, but they also have a box
	func wheel() -> bool:
		return disc > 0.0 and bo.is_empty() and ca.size() == 1

	func set_mass(mass: float, inertia: Vector3) -> void:
		var most := maxf(inertia.x, maxf(inertia.y, inertia.z))
		m = mass
		im = 1.0 / mass
		ii = Vector3(1.0 / maxf(inertia.x, most * .06), 1.0 / maxf(inertia.y, most * .06), 1.0 / maxf(inertia.z, most * .06))

	func rest() -> void:
		pp = p
		pq = q


class Root:
	var p := Vector3.ZERO
	var pp := Vector3.ZERO
	var v := Vector3.ZERO
	var goal := Vector3.ZERO
	var im := 0.0
	var force := 0.0
	var on := false
	var shield := false
	var aloft := false ## stands on something, not on the ground
	var parts: Array[Body] = []
	var row := -1
	var rows := PackedInt32Array()


class Joint:
	var row := -1
	var fresh := true
	var stamp := 0
	## nail, hinge, ball, stab
	var kind := "nail":
		set(x):
			kind = x
			fresh = true
	var a: Body:
		set(x):
			a = x
			fresh = true
	var b: Body:
		set(x):
			b = x
			fresh = true
	var la := Vector3.ZERO:
		set(x):
			la = x
			fresh = true
	var lb := Vector3.ZERO:
		set(x):
			lb = x
			fresh = true
	var rel := Quaternion.IDENTITY:
		set(x):
			rel = x
			fresh = true
	var aa := Vector3.ZERO:
		set(x):
			aa = x
			fresh = true
	var ab := Vector3.ZERO:
		set(x):
			ab = x
			fresh = true
	var lim := 1.0:
		set(x):
			lim = x
			fresh = true
	var give := 0.0:
		set(x):
			give = x
			fresh = true
	var bend := 0.0:
		set(x):
			bend = x
			fresh = true
	var fmax := 0.0:
		set(x):
			fmax = x
			fresh = true
	var mmax := 0.0:
		set(x):
			mmax = x
			fresh = true
	var f := 0.0
	var mo := 0.0
	var load := 0.0
	var peak := 0.0
	var age := 0.0
	var dead := false:
		set(x):
			dead = x
			fresh = true
	var bent := false
	var grain := -1.0 ## 0 or more: it holds the pieces of bending wood together, and this is how far it yields
	var names := []
	var link = null
	# iron that bends for good: from this moment on (Nm, about each axis of b) it gives way, hard: so much stronger each radian
	# makes it, worn: how far it has been bent, to and fro
	var yield_ := Vector3.ZERO:
		set(x):
			yield_ = x
			fresh = true
	var hard := 0.0
	var worn := 0.0
	var seen := 0.0 ## as much of it as the game has noticed
	# stab
	var s := 0.0
	var depth := 0.0:
		set(x):
			depth = x
			fresh = true
	var rate := 0.0:
		set(x):
			rate = x
			fresh = true
	var dir := Vector3.RIGHT:
		set(x):
			dir = x
			fresh = true


class Rope:
	var rows := PackedInt32Array()
	var bodies: Array[Body] = []
	var locals := PackedVector3Array()
	var drums := PackedInt32Array()
	var length := 0.0
	var now := 0.0
	var k := 0.0 ## springs only: N/m
	var kind := "Rope"
	var give := 0.0
	var most := 0.0
	var f := 0.0
	var load := 0.0
	var peak := 0.0
	var age := 0.0
	var soft := 0.0
	var open := false
	var dead := false
	var dam := 0.0
	var link = null
	var felt := 0.0 ## for its creaking, see _creaking() in game.gd
	var used_to := 0.0
	var tense := 0.0
	var frayed := 0 ## so many strands have given way


class Mesh_:
	var a: Body
	var b: Body
	var ra := 1.0
	var rb := 1.0
	var s := 1.0


class Pair:
	var a: Body
	var b: Body
	var off := false
	var hot := 0.0
	var key := 0


class Contact:
	var a: Body
	var b: Body
	var ra := Vector3.ZERO
	var rb := Vector3.ZERO
	var n := Vector3.UP
	var k := 0.0
	var vn := 0.0
	var mu := 0.0


var rate := 960.0 ## small steps a second
var hand := 450.0 ## newtons on a crank
var bodies: Array[Body] = []
var joints: Array[Joint] = []
var ropes: Array[Rope] = []
var meshes: Array[Mesh_] = []
var roots: Array[Root] = []
var pits: Array[Dictionary] = [] ## x0 x1 z0 z1 d
var hills = null ## the valley, or null where the ground is flat. Has FLAT, N, S, R, h, at() and normal()
var _hilly = null
var pairs: Array[Pair] = []
var ignore := {}
var soft := {}
var seen := {}
var hits: Array[Dictionary] = []
var watch := false
var no_snap := false
var time := 0.0
var ground := Body.new()
var on_hit := Callable() ## (a, b, point, normal, speed) -> bool, true when the pair is done
var on_break := Callable()
var on_snap := Callable()

var _ids := 0
var _ct: Array[Contact] = []
var _cn := 0
var _norec := false
var _hot := {}
var heft := {} ## what hangs together in this moment, see heft.gd
var stir := true ## something woke up or went limp: look again who can move
var _act: Array[Body] = [] ## bodies that can move by themselves
var _jl: Array[Joint] = [] ## joints with at least one end that can move
var _nb := -1
var _nj := -1


# the fast solver, see native/solver.cpp. Without it everything below does the same in script
enum { CLEAR, MAKE, RARE, ROSTER, JOINT, JOINTS, ROOTS, ROPES, GEARS, PITS, IGNORE, UNIGNORE, SOFT, HEAR, RUN, RAY, FLOOR, STATS, PRESS, GAUGE, REST, CARVE, CARVED, MEETS, HILLS }
const KINDS := {nail = 0, hinge = 1, ball = 2, stab = 3}
static var plain := false ## true: never use the fast one, to compare them
var no_rest := false ## nothing falls asleep
var _n = null
var _rows: Array = []
var _free := PackedInt32Array()
var _freed := PackedInt32Array()
var _known: Array[Body] = []
var _new_list := true
var _jrows: Array = []
var _jfree := PackedInt32Array()
var _jfreed := PackedInt32Array()
var _jl_sent := PackedInt32Array()
var _meshes := -1
var _npits := -1
var _io := []
var _out := []
var _stamp := 0
var _ask_ := Callable()


func _init() -> void:
	if plain:
		return
	if not ClassDB.class_exists("HermitSolver") and FileAccess.file_exists("res://native/hermitage.gdextension"):
		GDExtensionManager.load_extension("res://native/hermitage.gdextension")
	if ClassDB.class_exists("HermitSolver"):
		_n = ClassDB.instantiate("HermitSolver")
		_ask_ = _asked
		_fresh()


func fast() -> bool:
	return _n != null


func _fresh() -> void:
	for b in _known:
		b.row = -1
	for j in _jrows:
		if j:
			j.row = -1
	_n.go(CLEAR)
	ground.row = 0
	_rows = [ground]
	_free = []
	_freed = []
	_known = []
	_new_list = true
	_jrows = []
	_jfree = []
	_jfreed = []
	_jl_sent = []
	_meshes = -1
	_npits = -1


## these two pass through each other
func pass_through(a: Body, b: Body) -> void:
	var k := key(a, b)
	ignore[k] = true
	if _n:
		_n.go(IGNORE, k)


## these two are inside each other now and collide again once they have come apart
func let_part(a: Body, b: Body) -> void:
	var k := key(a, b)
	if _n:
		_n.go(SOFT, k)
	else:
		soft[k] = true


## they passed through each other. Once they have come apart they can meet again
func meet_again(a: Body, b: Body) -> void:
	var k := key(a, b)
	ignore.erase(k)
	if _n:
		_n.go(UNIGNORE, k)
	let_part(a, b)


func clear() -> void:
	if _n:
		_fresh()
	bodies.clear()
	joints.clear()
	ropes.clear()
	meshes.clear()
	roots.clear()
	pits.clear()
	pairs.clear()
	ignore.clear()
	soft.clear()
	seen.clear()
	hits.clear()
	_hot.clear()
	_hilly = null
	time = 0.0
	_cn = 0


func add(b: Body) -> Body:
	_ids += 1
	b.id = _ids
	b.measure()
	b.rest()
	bodies.append(b)
	_new_list = true
	return b


func drop(b: Body) -> void:
	bodies.erase(b)
	_new_list = true
	joints = joints.filter(func(j): return j.a != b and j.b != b)
	b.gone = true


## takes a body out but leaves its joints, for when others take them over
func drop_keep(b: Body) -> void:
	bodies.erase(b)
	_new_list = true
	b.gone = true


static func key(a: Body, b: Body) -> int:
	return a.id * 1048576 + b.id if a.id < b.id else b.id * 1048576 + a.id


func joint(kind: String, a: Body, b: Body, at: Vector3, ax := Vector3.ZERO) -> Joint:
	var j := Joint.new()
	j.kind = kind
	j.a = a
	j.b = b
	j.la = a.to_l(at)
	j.lb = b.to_l(at)
	j.rel = a.q.inverse() * b.q
	if ax != Vector3.ZERO:
		j.aa = a.q.inverse() * ax
		j.ab = b.q.inverse() * ax
	joints.append(j)
	pass_through(a, b)
	return j


# ---------------------------------------------------------------- small maths

static func ang_w(b: Body, n: Vector3) -> float:
	if b.im == 0.0 or b.root:
		return 0.0
	var l := b.q.inverse() * n
	return (l * l).dot(b.ii)


static func w_at(b: Body, r: Vector3, n: Vector3) -> float:
	if b.im != 0.0 and not b.root:
		var l := b.q.inverse() * r.cross(n)
		return b.im * n.length_squared() + (l * l).dot(b.ii)
	if b.root:
		return b.root.im * (n.x * n.x + n.z * n.z + .4 * n.y * n.y)
	return 0.0


static func turn(b: Body, t: Vector3) -> void:
	if b.im == 0.0 or b.root:
		return
	var q := b.q
	var d := (q * ((q.inverse() * t) * b.ii)) * .5
	b.q = (q + Quaternion(d.x, d.y, d.z, 0.0) * q).normalized()


func _rec(b: Body, r: Vector3, f: Vector3) -> void:
	var i := clampi(int(floor((r.dot(b.bu) / b.bl + .5) * BINS)), 0, BINS - 1)
	b.bf[i] += f


func push(b: Body, r: Vector3, f: Vector3) -> void:
	if b.bend and not _norec:
		_rec(b, r, f)
	if b.im != 0.0 and not b.root:
		b.p += f * b.im
		var q := b.q
		var d := (q * ((q.inverse() * r.cross(f)) * b.ii)) * .5
		b.q = (q + Quaternion(d.x, d.y, d.z, 0.0) * q).normalized()
	elif b.root:
		var g := Vector3(f.x, 0, f.z) * b.root.im
		b.root.p += g
		for o in b.root.parts:
			if o.root:
				o.p += g


func vpush(b: Body, r: Vector3, f: Vector3) -> void:
	if b.root:
		b.root.v += Vector3(f.x, 0, f.z) * b.root.im
		return
	if b.im == 0.0:
		return
	b.v += f * b.im
	b.w += b.q * ((b.q.inverse() * r.cross(f)) * b.ii)


func _pin(a: Body, ra: Vector3, b: Body, rb: Vector3, h: float, comp := 0.0) -> float:
	var x := b.p + rb - a.p - ra
	var d := x.length()
	if d < 1e-9:
		return 0.0
	var n := x / d
	var w := w_at(a, ra, n) + w_at(b, rb, n) + comp / (h * h)
	if w == 0.0:
		return 0.0
	var k := d / w
	push(a, ra, n * k)
	push(b, rb, n * -k)
	return k / (h * h)


func _align(a: Body, b: Body, x: Vector3, h: float, comp := 0.0, j: Joint = null) -> float:
	var l := x.length()
	if l < 1e-9:
		return 0.0
	var n := x / l
	var w := ang_w(a, n) + ang_w(b, n) + comp / (h * h)
	if w == 0.0:
		return 0.0
	var k := l / w
	if j:
		if a.bend:
			var i := clampi(int(floor((j.la[a.bx] / a.bl + .5) * BINS)), 0, BINS - 1)
			a.bc[i] += n * k
		if b.bend:
			var i := clampi(int(floor((j.lb[b.bx] / b.bl + .5) * BINS)), 0, BINS - 1)
			b.bc[i] -= n * k
	turn(a, n * k)
	turn(b, n * -k)
	return k / (h * h)


# ---------------------------------------------------------------- joints

func _solve_joint(j: Joint, h: float) -> void:
	var a := j.a
	var b := j.b
	if j.kind == "stab":
		j.s = minf(j.depth, j.s + j.rate * h)
		_pin(a, a.q * (j.la - j.dir * j.s), b, b.q * j.lb, h)
		return
	# a limp limb follows the body it hangs from, it does not drag that body around
	var keep: Root = null
	if j.kind == "ball" and b.part and not b.root and a.root:
		keep = a.root
		a.root = null
	var f := _pin(a, a.q * j.la, b, b.q * j.lb, h, j.give)
	var m := 0.0
	if j.kind == "hinge":
		m = _align(a, b, (a.q * j.aa).cross(b.q * j.ab), h, 0.0, j)
	else:
		var d := b.q * (a.q * j.rel).inverse()
		var s := -2.0 if d.w < 0.0 else 2.0
		var e := Vector3(d.x, d.y, d.z)
		if j.kind == "nail":
			var x := e * s
			if j.yield_.x > 0.0:
				var l2 := b.q.inverse() * x
				var over := 0.0
				for i in 3:
					var u := b.q * _unit(i)
					over += pow(l2[i] / (j.yield_[i] * (1.0 + j.hard * minf(j.worn, 1.0)) * (j.bend + (ang_w(a, u) + ang_w(b, u)) * h * h)), 2)
				if over > 1.0: # what is too much stays in it
					var p := l2 * (1.0 - 1.0 / sqrt(over))
					j.rel = (j.rel * Quaternion(p.normalized(), p.length())).normalized()
					j.worn += p.length()
					x /= sqrt(over)
			m = _align(a, b, x, h, j.bend, j)
		else:
			var l := e.length() * 2.0
			if l > j.lim:
				_align(a, b, e * (s * (l - j.lim) / l), h)
			if j.bend > 0.0: # sinews and flesh slow it down
				var u := b.q * b.pq.inverse()
				var v := Quaternion.IDENTITY if keep else a.q * a.pq.inverse()
				_align(a, b, (Vector3(u.x, u.y, u.z) * (-2.0 if u.w < 0.0 else 2.0) - Vector3(v.x, v.y, v.z) * (-2.0 if v.w < 0.0 else 2.0)) * minf(1.0, j.bend * h), h)
	if keep:
		a.root = keep
	if j.fmax > 0.0:
		var k := minf(1.0, h * 40.0)
		j.f += (f - j.f) * k
		j.mo += (m - j.mo) * k
		j.load = maxf(j.f / j.fmax, j.mo / j.mmax)
		j.age += h
		if j.age > .12:
			j.peak = maxf(j.peak, j.load)
			if j.load > 1.0:
				j.dead = true
				if on_break.is_valid():
					on_break.call(j)


# ---------------------------------------------------------------- gears and ropes

## how far a gear has turned on its axle, counted in whole turns too
static func theta(g: Body) -> float:
	if not g.par:
		return 0.0
	var d := g.rel0i * (g.par.q.inverse() * g.q)
	var a := 2.0 * atan2(d.z, d.w)
	a += roundf((g.th - a) / TAU) * TAU
	g.th = a
	return a


static func _spin(g: Body, k: float) -> void:
	turn(g, (g.q * Vector3.BACK) * k)


func _solve_mesh(m: Mesh_) -> void:
	var c := m.ra * theta(m.a) + m.s * m.rb * theta(m.b)
	var k := -c / (m.a.ii.z * m.ra * m.ra + m.b.ii.z * m.rb * m.rb)
	_spin(m.a, k * m.ra)
	_spin(m.b, k * m.rb * m.s)


func _solve_rope(r: Rope, h: float) -> void:
	var n := r.bodies.size()
	var arm := PackedVector3Array()
	var at := PackedVector3Array()
	var g := PackedVector3Array()
	arm.resize(n)
	at.resize(n)
	g.resize(n)
	for i in n:
		var b := r.bodies[i]
		var o := Vector3.ZERO if r.drums[i] != 0 else b.q * r.locals[i]
		arm[i] = o
		at[i] = b.p + o
	var total := 0.0
	for i in n - 1:
		var x := at[i + 1] - at[i]
		var d := maxf(x.length(), 1e-6)
		total += d
		x /= d
		g[i] -= x
		g[i + 1] += x
	r.now = total
	var c := total - r.length
	var w := (1.0 / r.k if r.k > 0.0 else 2.5e-4 if r.soft > 0.0 else r.give) / (h * h)
	for i in n:
		if r.drums[i] != 0:
			c += r.drums[i] * DRUM * theta(r.bodies[i])
			w += DRUM * DRUM * r.bodies[i].ii.z
	if r.soft > 0.0:
		r.soft -= h
		if r.soft <= 0.0 and c > 0.0:
			r.length += c
			c = 0.0
	var f := 0.0
	if r.k > 0.0 or c > 0.0:
		for i in n:
			w += w_at(r.bodies[i], arm[i], g[i])
		if w > 0.0:
			var k := c / w
			f = k / (h * h)
			for i in n:
				push(r.bodies[i], arm[i], g[i] * -k)
				if r.drums[i] != 0:
					_spin(r.bodies[i], -r.drums[i] * DRUM * k)
	r.f += (absf(f) - r.f) * minf(1.0, h * 40.0)
	r.age += h
	if r.age > .12:
		r.load = r.f / r.most
		r.peak = maxf(r.peak, r.load)
		if r.load > 1.0 and r.soft <= 0.0:
			r.dead = true
			if on_break.is_valid():
				on_break.call(r)


# ---------------------------------------------------------------- shapes

## closest points of two line pieces: x is how far along the first, y along the second
static func seg_seg(p: Vector3, q: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var u := q - p
	var v := b - a
	var w := p - a
	var aa := u.dot(u)
	var e := v.dot(v)
	var f := v.dot(w)
	var c := u.dot(w)
	var s := 0.0
	var t := 0.0
	if aa < 1e-9 and e < 1e-9:
		return Vector2.ZERO
	if aa < 1e-9:
		t = clampf(f / e, 0.0, 1.0)
	elif e < 1e-9:
		s = clampf(-c / aa, 0.0, 1.0)
	else:
		var k := u.dot(v)
		var d := aa * e - k * k
		s = clampf((k * f - c * e) / d, 0.0, 1.0) if d > 1e-6 * aa * e else .5
		t = (k * s + f) / e
		if t < 0.0:
			t = 0.0
			s = clampf(-c / aa, 0.0, 1.0)
		elif t > 1.0:
			t = 1.0
			s = clampf((k - c) / aa, 0.0, 1.0)
	return Vector2(s, t)


static func box_d(o: Vector3, h: Vector3, x: Vector3) -> float:
	var q := (x - o).abs() - h
	if q.x <= 0.0 and q.y <= 0.0 and q.z <= 0.0:
		return maxf(q.x, maxf(q.y, q.z))
	return q.clamp(Vector3.ZERO, Vector3.INF).length()


static func box_n(o: Vector3, h: Vector3, x: Vector3) -> Vector3:
	var p := x - o
	var q := p.abs() - h
	if maxf(q.x, maxf(q.y, q.z)) > 1e-6:
		var e := q.clamp(Vector3.ZERO, Vector3.INF)
		return (e * Vector3(-1 if p.x < 0 else 1, -1 if p.y < 0 else 1, -1 if p.z < 0 else 1)).normalized()
	if q.x > q.y and q.x > q.z:
		return Vector3(-1 if p.x < 0 else 1, 0, 0)
	if q.y > q.z:
		return Vector3(0, -1 if p.y < 0 else 1, 0)
	return Vector3(0, 0, -1 if p.z < 0 else 1)


## where a line piece comes closest to a box, 0 to 1 along it
static func seg_box(o: Vector3, h: Vector3, a: Vector3, b: Vector3) -> float:
	var l := 0.0
	var r := 1.0
	var u := b - a
	for i in 10:
		var m := l + (r - l) * .382
		var n := l + (r - l) * .618
		if box_d(o, h, a + u * m) < box_d(o, h, a + u * n):
			r = n
		else:
			l = m
	return (l + r) * .5


## the spot on the flat of a wheel (middle c, axle a, radius r) that is closest to x
static func on_disc(c: Vector3, a: Vector3, r: float, x: Vector3) -> Vector3:
	var d := x - c
	return c + (d - a * d.dot(a)).limit_length(r)


## the spot on a wheel that comes closest to a box, seen from the body x that has the box
static func wheel_box(w: Body, x: Body, o: Vector3, h: Vector3) -> Vector3:
	var c := x.to_l(w.p)
	var a := x.q.inverse() * (w.q * Vector3.BACK)
	var p := c
	for i in 6:
		if box_d(o, h, p) <= 0.0:
			break
		p = on_disc(c, a, w.disc - w.cr[0], o + (p - o).clamp(-h, h))
	return p


static func _near(x: Body, n: int, y: Vector3) -> Vector3:
	if x.wheel():
		return on_disc(x.p, x.q * Vector3.BACK, x.disc - x.cr[0], y)
	var u := x.to_w(x.ca[n])
	var v := x.to_w(x.cb[n]) - u
	return u if v.length_squared() < 1e-9 else u + v * clampf((y - u).dot(v) / v.length_squared(), 0.0, 1.0)


## the two spots where a and b come closest, when at least one of them is a wheel
static func wheel_near(a: Body, i: int, b: Body, k: int) -> Array[Vector3]:
	var p := a.p
	var q := b.p
	for n in 6:
		p = _near(a, i, q)
		q = _near(b, k, p)
	return [p, q]


## distance from a point to a body, and the closest spot on it
static func closest(b: Body, x: Vector3) -> Dictionary:
	var best := {d = 1e9, at = b.p}
	if b.wheel():
		var at := _near(b, 0, x)
		return {d = at.distance_to(x) - b.cr[0], at = at}
	for i in b.ca.size():
		var a := b.to_w(b.ca[i])
		var e := b.to_w(b.cb[i])
		var at := a + (e - a) * seg_seg(x, x, a, e).y
		var d := at.distance_to(x) - b.cr[i]
		if d < best.d:
			best = {d = d, at = at}
	for i in b.bo.size():
		var l := b.to_l(x)
		var d := box_d(b.bo[i], b.bh[i], l)
		if d < best.d:
			best = {d = d, at = x - (b.q * box_n(b.bo[i], b.bh[i], l)) * maxf(0.0, d)}
	return best


## a ray against a body: how far, or -1
static func ray(b: Body, o: Vector3, d: Vector3, far: float, pad := 0.0) -> float:
	var best := -1.0
	if (b.p - o - d * clampf((b.p - o).dot(d), 0.0, far)).length() > b.br + pad:
		return best
	for i in b.ca.size():
		var a := b.to_w(b.ca[i])
		var e := b.to_w(b.cb[i])
		var st := seg_seg(o, o + d * far, a, e)
		var gap := (o + d * far * st.x).distance_to(a + (e - a) * st.y)
		var r := b.cr[i] + pad
		if gap < r:
			var t := maxf(0.0, st.x * far - sqrt(r * r - gap * gap))
			if best < 0.0 or t < best:
				best = t
	var lo := b.to_l(o)
	var ld := b.q.inverse() * d
	var wheel := b.wheel()
	for i in 1 if wheel else b.bo.size():
		var t0 := 0.0
		var t1 := far
		var x := lo if wheel else lo - b.bo[i]
		var h := (Vector3(b.disc * .85, b.disc * .85, b.cr[0]) if wheel else b.bh[i]) + Vector3.ONE * pad
		for k in 3:
			if absf(ld[k]) < 1e-6:
				if absf(x[k]) > h[k]:
					t1 = -1.0
				continue
			var s := (-h[k] - x[k]) / ld[k]
			var e := (h[k] - x[k]) / ld[k]
			t0 = maxf(t0, minf(s, e))
			t1 = minf(t1, maxf(s, e))
		if t1 >= t0 and (best < 0.0 or t0 < best):
			best = t0
	return best


# ---------------------------------------------------------------- contacts

func pit_at(x: float, z: float, m := 0.0) -> Dictionary:
	for p in pits:
		if x > p.x0 - m and x < p.x1 + m and z > p.z0 - m and z < p.z1 + m:
			return p
	return {}


func ground_at(x: float, z: float) -> float:
	if hills and x * x + z * z >= hills.FLAT * hills.FLAT:
		return hills.at(x, z)
	if pits.is_empty():
		return 0.0
	var p := pit_at(x, z)
	return 0.0 if p.is_empty() else -p.d


func _touch(a: Body, ra: Vector3, b: Body, rb: Vector3, n: Vector3, pen: float, h: float, mu: float) -> void:
	var vn := (b.vel_at(rb) - a.vel_at(ra)).dot(n)
	var w := w_at(a, ra, n) + w_at(b, rb, n)
	if w == 0.0:
		return
	var k := minf(pen, .02) / w
	if b.root:
		k = minf(k, 1.5e4 * h * h)
		_norec = true
	if a.im != 0.0 or a.root or a.bend:
		push(a, ra, n * -k)
	push(b, rb, n * k)
	_norec = false
	if _cn >= _ct.size():
		_ct.append(Contact.new())
	var c := _ct[_cn]
	_cn += 1
	c.a = a
	c.b = b
	c.ra = ra
	c.rb = rb
	c.n = n
	c.k = k
	c.vn = vn
	c.mu = mu


func _on_ground(b: Body, r: Vector3, rad: float, h: float, mu: float) -> void:
	var x := b.p + r
	if not pits.is_empty():
		if b.door and (x.y < -.25 or not pit_at(x.x, x.z, .7).is_empty()):
			return
		var p := pit_at(x.x, x.z)
		if not p.is_empty():
			if rad - x.y - p.d > 0.0:
				_gt(b, r, rad, Vector3.UP, rad - x.y - p.d, h, mu)
			if x.y < -.1 and not b.door:
				if rad - (x.x - p.x0) > 0.0:
					_gt(b, r, rad, Vector3.RIGHT, rad - (x.x - p.x0), h, mu)
				if rad - (p.x1 - x.x) > 0.0:
					_gt(b, r, rad, Vector3.LEFT, rad - (p.x1 - x.x), h, mu)
				if rad - (x.z - p.z0) > 0.0:
					_gt(b, r, rad, Vector3.BACK, rad - (x.z - p.z0), h, mu)
				if rad - (p.z1 - x.z) > 0.0:
					_gt(b, r, rad, Vector3.FORWARD, rad - (p.z1 - x.z), h, mu)
			return
		if x.y < rad:
			var q := pit_at(x.x, x.z, .7)
			if not q.is_empty():
				var o := Vector3(clampf(x.x, q.x0, q.x1) - x.x, 0, clampf(x.z, q.z0, q.z1) - x.z)
				var d := o.length()
				if rad - x.y > d + .12:
					if not b.door and d > 1e-4:
						_gt(b, r, rad, o / d, d + rad, h, mu)
					return
	if rad - x.y > 0.0:
		_gt(b, r, rad, Vector3.UP, rad - x.y, h, mu)


## the same on a slope: you stand on exactly the triangles that are drawn
func _on_hill(b: Body, r: Vector3, rad: float, h: float, mu: float) -> void:
	var x := b.p + r
	var up: float = x.y - hills.at(x.x, x.z)
	if up > rad * 2.0:
		return
	var n: Vector3 = hills.normal(x.x, x.z)
	var pen := rad - up * n.y
	if pen > 0.0:
		_gt(b, r, rad, n, pen, h, mu)


func _gt(b: Body, r: Vector3, rad: float, n: Vector3, pen: float, h: float, mu: float) -> void:
	_touch(ground, b.p + r - n * rad, b, r - n * rad, n, pen, h, mu)


## a hard knock between two things is written down, the game decides afterwards what breaks
func _note(pr: Pair, a: Body, b: Body, ra: Vector3, rb: Vector3, n: Vector3) -> void:
	if not watch or pr.hot > time:
		return
	if (a.part and not a.part.loose) or (b.part and not b.part.loose):
		return
	var va := Vector3.ZERO if a.held else a.vel_at(ra)
	var vb := Vector3.ZERO if b.held else b.vel_at(rb)
	var s := (va - vb).dot(n)
	if s < 3.0:
		return
	var w := w_at(a, ra, n) + w_at(b, rb, n)
	if w == 0.0:
		return
	var e := .5 * s * s / w
	if e < 18.0:
		return
	pr.hot = time + .12
	_hot[pr.key] = pr.hot
	hits.append({a = a, b = b, pt = a.p + ra, n = n, v = s, e = e, va = a.v, vb = b.v})


func _contacts(h: float) -> void:
	_cn = 0
	for b in _act:
		if b.im == 0.0 or b.root:
			continue
		if hills and Vector2(b.p.x, b.p.z).length() > hills.FLAT - b.br:
			if b.p.y - b.br * 2.2 - .05 > hills.at(b.p.x, b.p.z):
				continue
			if b.disc > 0.0: # not straight below the axle, but where the slope comes closest
				var a := b.q * Vector3.BACK
				var n: Vector3 = hills.normal(b.p.x, b.p.z)
				_on_hill(b, (a * a.dot(n) - n).normalized() * b.disc, 0.0, h, .9)
				continue
			for c in b.pts:
				_on_hill(b, b.q * c, 0.0, h, .7)
			for i in b.ca.size():
				_on_hill(b, b.q * b.ca[i], b.cr[i], h, .7)
				if b.ca[i] != b.cb[i]:
					_on_hill(b, b.q * b.cb[i], b.cr[i], h, .7)
			continue
		if b.p.y - b.br > .02:
			continue
		if b.disc > 0.0:
			var a := b.q * Vector3.BACK
			var x := Vector3(a.y * a.x, a.y * a.y - 1.0, a.y * a.z)
			_on_ground(b, x.normalized() * b.disc, 0.0, h, .9)
			continue
		for c in b.pts:
			var r := b.q * c
			if b.p.y + r.y < 0.0:
				_on_ground(b, r, 0.0, h, .7)
		for i in b.ca.size():
			var r := b.q * b.ca[i]
			if b.p.y + r.y < b.cr[i]:
				_on_ground(b, r, b.cr[i], h, .7)
			if b.ca[i] != b.cb[i]:
				r = b.q * b.cb[i]
				if b.p.y + r.y < b.cr[i]:
					_on_ground(b, r, b.cr[i], h, .7)
	for pr in pairs:
		if pr.off:
			continue
		var a := pr.a
		var b := pr.b
		if a.bo.size() > 0 or b.bo.size() > 0:
			_box_pair(pr, a, b, h)
			continue
		for i in a.ca.size():
			var a0 := a.q * a.ca[i] + a.p
			var a1 := a.q * a.cb[i] + a.p
			for k in b.ca.size():
				var b0 := b.q * b.ca[k] + b.p
				var b1 := b.q * b.cb[k] + b.p
				var st := seg_seg(a0, a1, b0, b1)
				var sp := a0 + (a1 - a0) * st.x
				var sq := b0 + (b1 - b0) * st.y
				if a.wheel() or b.wheel():
					var two := wheel_near(a, i, b, k)
					sp = two[0]
					sq = two[1]
				var x := sq - sp
				var d := x.length()
				var pen := a.cr[i] + b.cr[k] - d
				if pen <= 0.0:
					continue
				var n := x / d if d > 1e-6 else Vector3.UP
				if _meet(pr, a, b, sp + n * a.cr[i], sp + n * a.cr[i] - a.p, sq - n * b.cr[k] - b.p, n):
					break
				_touch(a, sp + n * a.cr[i] - a.p, b, sq - n * b.cr[k] - b.p, n, pen, h, .5)
			if pr.off:
				break


## tells the game that something touches a fighter. True when the pair needs no more solving
func _meet(pr: Pair, a: Body, b: Body, at: Vector3, ra: Vector3, rb: Vector3, n: Vector3) -> bool:
	if b.part and on_hit.is_valid() and (a.im != 0.0 or not b.root):
		var s := (a.vel_at(ra) - b.vel_at(rb)).dot(n)
		if s > 1.8 and on_hit.call(a, b, at, n, s):
			pr.off = true
			return true
	_note(pr, a, b, ra, rb, n)
	return false


func _box_hit(pr: Pair, f: float, at: Vector3, n: Vector3, pen: float, h: float) -> void:
	var a := pr.a
	var b := pr.b
	if _meet(pr, a, b, at, at - a.p, at - b.p, n * f):
		return
	_touch(a, at - a.p, b, at - b.p, n * f, pen, h, .6)


func _box_pair(pr: Pair, a: Body, b: Body, h: float) -> void:
	for side in 2:
		var x := a if side == 0 else b
		var y := b if side == 0 else a
		if x.bo.is_empty():
			continue
		var f := 1.0 if side == 0 else -1.0
		for i in y.ca.size():
			var l0 := x.to_l(y.to_w(y.ca[i]))
			var l1 := x.to_l(y.to_w(y.cb[i]))
			var r := y.cr[i]
			var mid := (l0 + l1) * .5
			var wheel := y.wheel()
			var hl := y.disc if wheel else l0.distance_to(l1) * .5 + r
			for k in x.bo.size():
				var o := x.bo[k]
				var hh := x.bh[k]
				var e := (mid - o).abs() - hh
				if e.x > hl or e.y > hl or e.z > hl:
					continue
				var c := wheel_box(y, x, o, hh) if wheel else l0 + (l1 - l0) * seg_box(o, hh, l0, l1)
				var d := box_d(o, hh, c)
				if d >= r:
					continue
				_corner(pr, x, o, hh, c, d, r, f, h)
				if l0 != l1:
					for c2 in [l0, l1]:
						var d2 := box_d(o, hh, c2)
						if d2 < r and not pr.off:
							_corner(pr, x, o, hh, c2, d2, r, f, h)
				if pr.off:
					return
		if y.bo.size() > 0:
			for c in y.pts:
				var l := x.to_l(y.to_w(c))
				for k in x.bo.size():
					var d := box_d(x.bo[k], x.bh[k], l)
					if d < 0.0:
						_box_hit(pr, f, x.to_w(l), x.q * box_n(x.bo[k], x.bh[k], l), -d, h)
						if pr.off:
							return


func _corner(pr: Pair, x: Body, o: Vector3, hh: Vector3, c: Vector3, d: float, r: float, f: float, h: float) -> void:
	var n := box_n(o, hh, c)
	_box_hit(pr, f, x.to_w(c - n * d), x.q * n, r - d, h)


## how deep two bodies are inside each other, 0 or less is apart
func depth_of(a: Body, b: Body) -> float:
	var m := -9.0
	for side in 2:
		var x := a if side == 0 else b
		var y := b if side == 0 else a
		for k in x.bo.size():
			for i in y.ca.size():
				var l0 := x.to_l(y.to_w(y.ca[i]))
				var l1 := x.to_l(y.to_w(y.cb[i]))
				m = maxf(m, y.cr[i] - box_d(x.bo[k], x.bh[k], wheel_box(y, x, x.bo[k], x.bh[k]) if y.wheel() else l0 + (l1 - l0) * seg_box(x.bo[k], x.bh[k], l0, l1)))
			for c in y.pts:
				m = maxf(m, -box_d(x.bo[k], x.bh[k], x.to_l(y.to_w(c))))
	if a.bo.is_empty() and b.bo.is_empty():
		for i in a.ca.size():
			for k in b.ca.size():
				var a0 := a.to_w(a.ca[i])
				var a1 := a.to_w(a.cb[i])
				var b0 := b.to_w(b.ca[k])
				var b1 := b.to_w(b.cb[k])
				var st := seg_seg(a0, a1, b0, b1)
				var two: Array[Vector3] = wheel_near(a, i, b, k) if a.wheel() or b.wheel() else [a0 + (a1 - a0) * st.x, b0 + (b1 - b0) * st.y] as Array[Vector3]
				m = maxf(m, a.cr[i] + b.cr[k] - two[0].distance_to(two[1]))
	return m


## parts that nothing fastens any more may collide again, once they have come apart
func unfasten(a: Body, b: Body) -> void:
	if a.part or b.part or a == ground or b == ground:
		return
	for j in joints:
		if not j.dead and ((j.a == a and j.b == b) or (j.a == b and j.b == a)):
			return
	var k := key(a, b)
	ignore.erase(k)
	if _n:
		_n.go(UNIGNORE, k)
	let_part(a, b)


func _skip(a: Body, b: Body) -> bool:
	if not a.stick.is_empty() or not b.stick.is_empty():
		return true
	if a.part and b.part:
		if a.part.loose == b.part.loose or (a.part.who == b.part.who and a.thrown <= time and b.thrown <= time):
			return true
	if (a.held and b.part) or (b.held and a.part):
		return true
	# what you just let go of does not catch on your own arms and face
	if (a.free_t > time and b.part and not b.part.loose and b.part.who.me) or (b.free_t > time and a.part and not a.part.loose and a.part.who.me):
		soft[key(a, b)] = true
		return true
	if a.ghost or b.ghost:
		if (a.ghost and b.ghost) or (a.grp >= 0 and a.grp == b.grp):
			return true
		var g := a if a.ghost else b
		if g.ca.is_empty() and g.bo.is_empty():
			return true
	if (a.door and b.im == 0.0 and not b.root) or (b.door and a.im == 0.0 and not a.root):
		return true
	# you walk on a floor, your legs are not pushed out of it
	if a.part and not a.part.loose and a.root and a.part.leg and (b.walk or _under(a.root, b)):
		return true
	if b.part and not b.part.loose and b.root and b.part.leg and (a.walk or _under(b.root, a)):
		return true
	return false


## who stands on a beam walks on it and on every beam as high as that: they do not push his legs away
static func _under(r: Root, b: Body) -> bool:
	if not r.aloft or b.part or b.disc > 0.0 or not b.bo.is_empty() or b.ca.is_empty():
		return false
	var p := b.p + b.q * b.ca[0]
	var d := b.p + b.q * b.cb[0] - p
	var t := ((r.p.x - p.x) * d.x + (r.p.z - p.z) * d.z) / maxf(1e-9, d.x * d.x + d.z * d.z)
	return p.y + d.y * clampf(t, 0.0, 1.0) + b.cr[0] < r.p.y + .12


func _broad(dt: float) -> void:
	pairs.clear()
	# first those that move, then those that lie or stand still: two still ones never meet
	var l: Array[Body] = []
	for b in bodies:
		if b.im != 0.0 or b.root:
			l.append(b)
	var movers := l.size()
	for b in bodies:
		if b.im == 0.0 and not b.root:
			l.append(b)
	var n := l.size()
	for i in movers:
		var a := l[i]
		var ap := a.p
		var reach := a.br + .15 + a.v.length() * dt * 1.5
		for j in range(i + 1, n):
			var b := l[j]
			var m := reach + b.br
			if b.im != 0.0:
				m += b.v.length() * dt * 1.5
			if ap.distance_squared_to(b.p) >= m * m:
				continue
			if _skip(a, b):
				continue
			var k := key(a, b)
			if ignore.has(k):
				continue
			if a.held or b.held:
				soft[k] = true
				continue
			if soft.has(k):
				if depth_of(a, b) > (0.0 if a.part or b.part else .06):
					continue
				soft.erase(k)
			if (a.ghost or b.ghost) and not a.part and not b.part and not seen.has(k):
				seen[k] = true
				if depth_of(a, b) > -.03:
					soft[k] = true
					continue
			var pr := Pair.new()
			var flip: bool = a.part and not (b.part and a.part.loose)
			pr.a = b if flip else a
			pr.b = a if flip else b
			pr.key = k
			pr.hot = _hot.get(k, 0.0)
			pairs.append(pr)


# ---------------------------------------------------------------- bending

func track(b: Body, ax: int, length: float, sections: Array, sig: float, fix := 0) -> void:
	b.bend = true
	b.bx = ax
	b.bl = length
	b.bsig = sig
	b.bfix = fix
	b.bcap_i = PackedInt32Array()
	b.bcap_s = PackedFloat32Array()
	for s in sections:
		b.bcap_i.append(s[0])
		b.bcap_s.append(s[1])
	b.bf.resize(BINS)
	b.bc.resize(BINS)


func _bend_start() -> void:
	for b in bodies:
		if b.bend:
			b.bf.fill(Vector3.ZERO)
			b.bc.fill(Vector3.ZERO)
			b.bu = b.q * (Vector3.RIGHT if b.bx == 0 else Vector3.BACK)
			b.bv0 = b.v
			b.bw0 = b.w


func _bend_end(dt: float, h: float) -> void:
	var out: Array[Body] = []
	for b in bodies:
		if not b.bend:
			continue
		var k := 1.0 / (h * dt)
		var mj := b.m / BINS
		var u := b.bu
		var a := Vector3(0, GRAV, 0)
		var w := Vector3.ZERO
		if b.im != 0.0:
			a += (b.v - b.bv0) / dt
			w = (b.w - b.bw0) / dt
		# sums from the free end inwards: force, force times place, twist
		var sf := Vector3.ZERO
		var sx := Vector3.ZERO
		var sc := Vector3.ZERO
		var best := 0.0
		var at := 0.0
		var right := b.bfix >= 0
		var ax0 := b.q * _unit(b.bcap_i[0])
		var ax1 := b.q * _unit(b.bcap_i[1])
		# a fixed post is held at one end: count from the other one
		for step in BINS - 1:
			var i := step if right else BINS - 1 - step
			var s := (i + .5) / BINS * b.bl - b.bl * .5
			var f := b.bf[i] * k - (a + w.cross(u * s)) * mj
			sf += f
			sx += f * s
			sc += b.bc[i] * k
			var cut := ((i + 1) if right else i) / float(BINS) * b.bl - b.bl * .5
			var mo := u.cross(sx - sf * cut) + sc
			var st := absf(mo.dot(ax0)) / b.bcap_s[0] + absf(mo.dot(ax1)) / b.bcap_s[1]
			if st > best:
				best = st
				at = cut
		var load := best / b.bsig / (4.0 if b.door else 1.0)
		b.bload += (load - b.bload) * minf(1.0, dt / .025)
		if load > b.bload * .7:
			b.bat = at
		if time > .2:
			b.bpeak = maxf(b.bpeak, b.bload)
		if b.bload > 1.0 and time > .25:
			out.append(b)
	if not no_snap and on_snap.is_valid():
		for b in out:
			on_snap.call(b, b.bat)


static func _unit(i: int) -> Vector3:
	return Vector3.RIGHT if i == 0 else Vector3.UP if i == 1 else Vector3.BACK


# ---------------------------------------------------------------- one step

## the dead that lie still, posts and the ground are left out of all the small steps
func _who_moves() -> void:
	stir = false
	_nb = bodies.size()
	_nj = joints.size()
	_act.clear()
	_jl.clear()
	for b in bodies:
		if b.im != 0.0 and not b.root:
			_act.append(b)
	for j in joints:
		if j.dead or j.a.im != 0.0 or j.b.im != 0.0 or j.a.root or j.b.root:
			_jl.append(j)


func _substep(h: float) -> void:
	time += h
	if stir or _nb != bodies.size() or _nj != joints.size():
		_who_moves()
	for b in _act:
		if b.root or b.im == 0.0:
			continue
		b.pp = b.p
		b.pq = b.q
		b.v.y -= GRAV * h
		if b.press_f > 0.0:
			var r := b.press - b.p
			vpush(b, r, Vector3(0, -b.press_f * h, 0))
			if b.bend:
				_rec(b, r, Vector3(0, -b.press_f * h * h, 0))
		if b.drive:
			var a := b.q * Vector3.BACK
			if b.back:
				# the ratchet lets go tooth by tooth: what hangs on it comes down no faster than you turn
				var s := CRANKSPEED / b.ratio
				if theta(b) - b.top < s * h:
					b.top -= s * h
				if b.w.dot(a) > -s:
					b.w -= a * (hand * HANDLE * b.ratio * b.ii.z * h)
			elif b.w.dot(a) < CRANKSPEED / b.ratio:
				b.w += a * (hand * HANDLE * b.ratio * b.ii.z * h)
		b.p += b.v * h
		var d := b.w * (h * .5)
		b.q = (b.q + Quaternion(d.x, d.y, d.z, 0.0) * b.q).normalized()
	for r in roots:
		if r.on:
			var a := r.goal - r.v
			a.y = 0.0
			var most := r.force * r.im * h
			r.v += a.limit_length(most)
			r.pp = r.p
			var g := Vector3(r.v.x, 0, r.v.z) * h
			r.p += g
			for o in r.parts:
				if o.root:
					o.p += g
	for r in ropes:
		if not r.open and not r.dead:
			_solve_rope(r, h)
	for m in meshes:
		_solve_mesh(m)
		if m.a.crank:
			_ratchet(m.a)
		if m.b.crank:
			_ratchet(m.b)
	if meshes.is_empty():
		for b in bodies:
			if b.crank:
				_ratchet(b)
	var gone := false
	for j in _jl:
		if not j.dead:
			_solve_joint(j, h)
		if j.dead:
			gone = true
	_contacts(h)
	for b in _act:
		if b.root or b.im == 0.0:
			continue
		b.v = (b.p - b.pp) / h
		if b.part:
			b.v = b.v.limit_length(14.0)
		var d := b.q * b.pq.inverse()
		var k := 1.0 - (1.6 if b.door and not pits.is_empty() else b.damp) * h
		var s := (-2.0 if d.w < 0.0 else 2.0) / h * k
		b.w = Vector3(d.x, d.y, d.z) * s
		b.v *= 1.0 - (.1 if b.damp > .9 else .05) * h
	for r in roots:
		if r.on:
			r.v = (r.p - r.pp) / h
			r.v.y = 0.0
	for i in _cn:
		var c := _ct[i]
		var a := c.a
		var b := c.b
		var n := c.n
		var x := b.vel_at(c.rb) - a.vel_at(c.ra)
		var vn := x.dot(n)
		x -= n * vn
		var t := x.length()
		if t > 1e-4:
			x /= t
			var k := minf(c.mu * c.k / h, t / (w_at(a, c.ra, x) + w_at(b, c.rb, x)))
			vpush(a, c.ra, x * k)
			vpush(b, c.rb, x * -k)
		var want := maxf(0.0, -.12 * c.vn if c.vn < -1.0 else 0.0)
		if vn > want:
			var k := (vn - want) / (w_at(a, c.ra, n) + w_at(b, c.rb, n))
			vpush(a, c.ra, n * k)
			vpush(b, c.rb, n * -k)
	for r in ropes:
		if r.k > 0.0 and not r.open and not r.dead:
			var a := r.bodies[0]
			var b := r.bodies[-1]
			var ra := a.q * r.locals[0]
			var rb := b.q * r.locals[-1]
			var n := (b.p + rb - a.p - ra).normalized()
			var w := w_at(a, ra, n) + w_at(b, rb, n)
			if w > 0.0:
				var k := (b.vel_at(rb) - a.vel_at(ra)).dot(n) * minf(.5, .6 * h) / w
				vpush(a, ra, n * k)
				vpush(b, rb, n * -k)
	if gone:
		var dead: Array[Joint] = joints.filter(func(j): return j.dead)
		joints = joints.filter(func(j): return not j.dead)
		for j in dead:
			if j.kind != "stab":
				unfasten(j.a, j.b)


func _ratchet(g: Body) -> void:
	var t := theta(g)
	if t > g.top:
		if g.drive and not g.back:
			g.top = t
	elif t < g.top:
		_spin(g, (g.top - t) / g.ii.z)


var _count := 0


## things that lie still and touch nothing that moves need no work this frame
func _nap() -> Array:
	var out := []
	if _count != bodies.size():
		_count = bodies.size()
		for b in bodies:
			b.still = 0
		return out
	var tied := {}
	for j in joints:
		tied[j.a] = true
		tied[j.b] = true
	for r in ropes:
		for b in r.bodies:
			tied[b] = true
	var live: Array[Body] = [] # only what really moves, or carries a load, keeps its neighbours awake
	var rest: Array[Body] = []
	for b in bodies:
		if b.root:
			if b.root.v.length_squared() > .01:
				live.append(b)
		elif b.im > 0.0:
			# small things that only tremble in a heap come to rest after two seconds
			b.slow = b.slow + 1 if b.m < 30.0 and b.v.length_squared() < .16 and b.w.length_squared() < 4.0 else 0
			if b.slow > 120 and not b.part and not tied.has(b) and not b.held:
				b.still = maxi(b.still, 31)
			elif b.part or tied.has(b) or b.held or b.press_f > 0.0 or b.drive or b.crank or b.v.length_squared() > .004 or b.w.length_squared() > .02:
				b.still = 0
			else:
				b.still += 1
			if b.still > 30:
				rest.append(b)
			elif not b.part or b.v.length_squared() > .0025 or b.w.length_squared() > .02:
				if b.still == 0 or tied.has(b):
					live.append(b)
	for b in rest:
		var near := false
		for o in live:
			var m := b.br + o.br + .2 + o.v.length() * .03
			if b.p.distance_squared_to(o.p) < m * m:
				near = true
				break
		if near:
			continue
		out.append([b, b.im, b.ii])
		b.im = 0.0
		b.ii = Vector3.ZERO
		b.v = Vector3.ZERO
		b.w = Vector3.ZERO
	return out


## machines need all the small steps. People falling over and things lying around do with half
func _exact() -> bool:
	if ropes.any(func(r): return not r.dead and not r.open) or not meshes.is_empty():
		return true
	for j in joints:
		if j.kind != "ball" or not j.b.part:
			if j.a.im != 0.0 or j.b.im != 0.0:
				return true
	for b in bodies:
		if b.im != 0.0 and not b.root and not b.part and (b.v.length_squared() > 36.0 or b.thrown > time or b.bend or b.m > 60.0):
			return true
	return false


func simulate(dt: float) -> void:
	if _n:
		return _simulate_fast(dt)
	var naps := _nap()
	_broad(dt)
	stir = true
	var n := maxi(2, ceili(dt * (rate if _exact() else rate * .5) - .001))
	_bend_start()
	for i in n:
		_substep(dt / n)
	_bend_end(dt, dt / n)
	for k in naps:
		k[0].im = k[1]
		k[0].ii = k[2]
	stir = true


# ---------------------------------------------------------------- standing on things

## the highest thing you could stand on or step up to. Returns [height, body or null]
func floor_at(x: float, z: float, y: float, up: float) -> Array:
	var f := ground_at(x, z)
	var on: Body = null
	if _n and not _new_list:
		var r: Vector2 = _n.go(FLOOR, x, z, y, up, f)
		return [f, null] if r.y < 0.0 else [r.x, _rows[int(r.y)]]
	for b in bodies:
		if (b.bo.is_empty() and b.ca.is_empty()) or b.disc > 0.0 or b.held or b.gone or b.part:
			continue
		if Vector2(b.p.x - x, b.p.z - z).length() > b.br + .1:
			continue
		if b.bo.is_empty() and b.stick.is_empty():
			# beams, logs and great stones. What moves does not lift you up, or a rolling log would carry you instead of hitting you
			var most := y + (.15 if b.im > 0.0 and b.v.length_squared() > 1.0 else up * .5)
			for k in b.ca.size():
				var t := _rod_top(b.p + b.q * b.ca[k], b.p + b.q * b.cb[k], b.cr[k], x, z, b.im < .025)
				if t > f and t <= most:
					f = t
					on = b
			continue
		var o := b.to_l(Vector3(x, y + up, z))
		var d := b.q.inverse() * Vector3.DOWN
		for k in b.bo.size():
			var t0 := 0.0
			var t1 := 99.0
			for i in 3:
				var c := o[i] - b.bo[k][i]
				var h := b.bh[k][i] + (.06 if b.walk and i != 1 else 0.0)
				if absf(d[i]) < 1e-6:
					if absf(c) > h:
						t1 = -1.0
					continue
				var s := (-h - c) / d[i]
				var e := (h - c) / d[i]
				t0 = maxf(t0, minf(s, e))
				t1 = minf(t1, maxf(s, e))
			if t1 < t0 or t0 <= 0.0:
				continue
			var t := y + up - t0
			if t > f:
				f = t
				on = b
	return [f, on]


## how high the top of a beam, a log or a stone is above this spot. -1e9: it is not there, or nothing to stand on
static func _rod_top(a: Vector3, b: Vector3, r: float, x: float, z: float, heavy: bool) -> float:
	var d := b - a
	var l := d.length()
	var c := Vector2(d.x, d.z).length() / l if l > 1e-6 else 0.0
	if r < .035 or (l < .45 and not heavy):
		return -1e9
	if c > .75: # not steeper than about 40 degrees
		var h := Vector2(d.x, d.z) / (l * c)
		var q := Vector2(x - a.x, z - a.z)
		var w := q.dot(h)
		if absf(q.cross(h)) > r or w < 0.0 or w > l * c:
			return -1e9
		return a.y + d.y * w / (l * c) + r / c
	var e := a if a.y > b.y else b # a post or a stone: only its round top
	var e2 := Vector2(x - e.x, z - e.z).length_squared()
	return e.y + sqrt(r * r - e2) if e2 < r * r else -1e9


# ---------------------------------------------------------------- the fast solver

## tells the fast solver everything that changed since the last time. mid: in the middle of a run
func _push(dt: float, mid: bool) -> void:
	for i in roots.size():
		var r := roots[i]
		if r.row != i:
			r.row = i
			for b in r.parts:
				b.rare = true
	var listed := _new_list
	if _new_list:
		_new_list = false
		_stamp += 1
		for b in bodies:
			b.stamp = _stamp
		for b in _known:
			if b.stamp != _stamp:
				_rows[b.row] = null
				_freed.append(b.row)
				b.row = -1
				b.resting = false
		_known = bodies.duplicate()
		for b in bodies:
			if b.row < 0:
				if _free.is_empty():
					b.row = _rows.size()
					_rows.append(b)
				else:
					b.row = _free[-1]
					_free.remove_at(_free.size() - 1)
					_rows[b.row] = b
				b.shape = true
	if _io.size() < bodies.size() * 6:
		_io.resize(bodies.size() * 6 + 600)
	var io := _io
	var k := 0
	for b in bodies:
		if b.shape:
			b.shape = false
			b.rare = true
			b.pressed = false
			b.resting = false
			_n.go(MAKE, b.row, b.id, b.ca.size(), b.ca, b.cb, b.cr, b.bo.size(), b.bo, b.bh, b.pts.size(), b.pts, b.br)
			if b.bend:
				_n.go(GAUGE, b.row, b.bload, b.bat, b.bpeak)
	if listed:
		var l := PackedInt32Array()
		for b in bodies:
			l.append(b.row)
		_n.go(ROSTER, l, l.size())
	for b in bodies:
		if b.rare:
			_rare(b)
		if b.press_f > 0.0 or b.drive or b.pressed:
			b.pressed = b.press_f > 0.0 or b.drive
			_n.go(PRESS, b.row, b.press_f, b.press, (-1 if b.back else 1) if b.drive else 0)
		io[k] = b.p
		io[k + 1] = b.q
		io[k + 2] = b.v
		io[k + 3] = b.w
		io[k + 4] = b.im
		io[k + 5] = b.ii
		k += 6
	var rl := []
	for r in roots:
		if listed or r.rows.size() != r.parts.size():
			r.rows = []
			for b in r.parts:
				if b.row > 0:
					r.rows.append(b.row)
		rl.append_array([r.p, r.v, r.goal, r.im, r.force, r.on, r.shield, r.rows, r.rows.size(), r.aloft])
	_n.go(ROOTS, rl, roots.size())
	_n.go(HEAR, io, bodies.size(), dt)
	var jl := PackedInt32Array()
	for j in joints:
		if j.row < 0:
			if _jfree.is_empty():
				j.row = _jrows.size()
				_jrows.append(j)
			else:
				j.row = _jfree[-1]
				_jfree.remove_at(_jfree.size() - 1)
				_jrows[j.row] = j
			j.fresh = true
		if j.fresh:
			j.fresh = false
			_n.go(JOINT, j.row, KINDS[j.kind], maxi(0, j.a.row), maxi(0, j.b.row), j.la, j.lb, j.rel, j.aa, j.ab, j.lim, j.give, j.bend, j.fmax, j.mmax, j.depth, j.rate, j.dir, j.dead or j.a.row < 0 or j.b.row < 0, j.yield_, j.hard, j.worn)
		jl.append(j.row)
	if jl != _jl_sent:
		_stamp += 1
		for j in joints:
			j.stamp = _stamp
		for i in _jl_sent:
			var j: Joint = _jrows[i]
			if j and j.stamp != _stamp:
				j.row = -1
				_jrows[i] = null
				_jfreed.append(i)
		_jl_sent = jl
		_n.go(JOINTS, jl, jl.size())
	var ol := []
	for r in ropes:
		if listed or r.rows.size() != r.bodies.size():
			r.rows = []
			for b in r.bodies:
				r.rows.append(maxi(0, b.row))
		ol.append_array([r.rows.size(), r.rows, r.locals, r.drums, r.length, r.now, r.k, r.give, r.most, r.f, r.load, r.peak, r.age, r.soft, r.open, r.dead])
	_n.go(ROPES, ol, ropes.size(), mid)
	if listed or _meshes != meshes.size():
		_meshes = meshes.size()
		var mi := PackedInt32Array()
		var mf := PackedFloat32Array()
		for m in meshes:
			mi.append_array([maxi(0, m.a.row), maxi(0, m.b.row)])
			mf.append_array([m.ra, m.rb, m.s])
		_n.go(GEARS, mi, mf, _meshes)
	if _hilly != hills:
		_hilly = hills
		if hills:
			_n.go(HILLS, hills.h, hills.N, hills.S, hills.R, hills.FLAT)
		else:
			_n.go(HILLS, PackedFloat32Array(), 0, 2.0, 0.0, 0.0)
	if listed or _npits != pits.size():
		_npits = pits.size()
		var pf := PackedFloat32Array()
		for p in pits:
			pf.append_array([p.x0, p.x1, p.z0, p.z1, p.d])
		_n.go(PITS, pf, _npits)


func _rare(b: Body) -> void:
	b.rare = false
	var f := 0
	var who := 0
	var cool := 0.0
	var least := 0.0
	if b.part:
		var p = b.part
		f = 1 | (2 if p.loose else 0) | (4 if p.leg else 0) | (8 if p.who.me else 0)
		who = p.who.get_instance_id()
		cool = p.cool
		least = p.who.C.min
	f |= (16 if b.ghost else 0) | (32 if b.door else 0) | (64 if b.walk else 0) | (128 if b.held else 0) | (0 if b.stick.is_empty() else 256) | (512 if b.fly else 0) | (1024 if b.crank else 0) | (0 if b.pt.is_empty() else 2048)
	var par_ := b.par.row if b.par and not b.par.gone else -1
	var root_ := b.root.row if b.root else -1
	if b.bend:
		_n.go(RARE, b.row, f, root_, b.damp, b.disc, b.grp, who, b.thrown, b.free_t, cool, least, par_, b.rel0i, b.ratio, b.th, b.top, b.m, true, b.bx, b.bl, b.bsig, b.bfix, b.bcap_i[0], b.bcap_s[0], b.bcap_i[1], b.bcap_s[1])
	else:
		_n.go(RARE, b.row, f, root_, b.damp, b.disc, b.grp, who, b.thrown, b.free_t, cool, least, par_, b.rel0i, b.ratio, b.th, b.top, b.m, false)


## reads where everything is now. Returns how far it has read
func _pull() -> int:
	var o := _out
	time = o[0]
	var n: int = o[1]
	var i := 2
	for k in n:
		var b: Body = _rows[o[i]]
		if b:
			b.p = o[i + 1]
			b.q = o[i + 2]
			b.v = o[i + 3]
			b.w = o[i + 4]
		i += 5
	n = o[i]
	i += 1
	for k in n:
		roots[k].p = o[i]
		roots[k].v = o[i + 1]
		i += 2
	return i


## in the middle of a run something touches a fighter hard enough to matter
func _asked(a: int, b: int, at: Vector3, n: Vector3, s: float) -> bool:
	_pull()
	var x: Body = _rows[a]
	var y: Body = _rows[b]
	if not x or not y or not y.part:
		return true
	var done: bool = on_hit.call(x, y, at, n, s)
	_push(0.0, true)
	return done


func _simulate_fast(dt: float) -> void:
	_free.append_array(_freed)
	_freed = []
	_jfree.append_array(_jfreed)
	_jfreed = []
	_n.go(REST, not no_rest)
	_push(dt, false)
	var room := bodies.size() * 20 + joints.size() * 8 + ropes.size() * 8 + roots.size() * 2 + 6000
	if _out.size() < room:
		_out.resize(room)
	_n.go(RUN, _out, _out.size(), dt, rate, hand, watch, _ask_, on_hit.is_valid())
	var i := _pull()
	var o := _out
	var n: int = o[i]
	i += 1
	for k in n:
		var j: Joint = _jrows[o[i]]
		if j:
			j.f = o[i + 1]
			j.load = o[i + 2]
			j.peak = o[i + 3]
		i += 4
	var broken := []
	n = o[i]
	i += 1
	for k in n:
		var r := ropes[k]
		r.length = o[i]
		r.now = o[i + 1]
		r.f = o[i + 2]
		r.load = o[i + 3]
		r.peak = o[i + 4]
		r.age = o[i + 5]
		r.soft = o[i + 6]
		if o[i + 7] == 1 and not r.dead:
			r.dead = true
			broken.append(r)
		i += 8
	n = o[i]
	i += 1
	for k in n:
		var b: Body = _rows[o[i]]
		if b:
			b.th = o[i + 1]
			b.top = o[i + 2]
		i += 3
	n = o[i]
	i += 1
	for k in n:
		var b: Body = _rows[o[i]]
		if b:
			b.bload = o[i + 1]
			b.bat = o[i + 2]
			b.bpeak = o[i + 3]
		i += 4
	n = o[i]
	i += 1
	for k in n:
		var j: Joint = _jrows[o[i]]
		if j and not j.dead:
			j.dead = true
			broken.append(j)
		i += 1
	n = o[i]
	i += 1
	for k in n:
		var a: Body = _rows[o[i]]
		var b: Body = _rows[o[i + 1]]
		if a and b:
			hits.append({a = a, b = b, pt = o[i + 2], n = o[i + 3], v = o[i + 4], e = o[i + 5], va = o[i + 6], vb = o[i + 7]})
		i += 8
	var snaps := []
	n = o[i]
	i += 1
	for k in n:
		if _rows[o[i]]:
			snaps.append([_rows[o[i]], o[i + 1]])
		i += 2
	n = o[i]
	i += 1
	for k in n:
		if _rows[o[i]]:
			_rows[o[i]].resting = o[i + 1] == 1
		i += 2
	n = o[i]
	i += 1
	for k in n:
		var j: Joint = _jrows[o[i]]
		if j:
			var told := j.fresh
			j.rel = o[i + 1]
			j.worn = o[i + 2]
			j.fresh = told # it comes from there
		i += 3
	# everything is up to date again: now what broke
	if on_break.is_valid():
		for x in broken:
			on_break.call(x)
	if joints.any(func(j): return j.dead):
		var dead: Array[Joint] = joints.filter(func(j): return j.dead)
		joints = joints.filter(func(j): return not j.dead)
		for j in dead:
			if j.kind != "stab":
				unfasten(j.a, j.b)
	if not no_snap and on_snap.is_valid():
		for x in snaps:
			if not x[0].gone:
				on_snap.call(x[0], x[1])


## how many bodies move, how many sleep, how many pairs are looked at
func stats() -> Vector3:
	return _n.go(STATS) if _n else Vector3(_act.size(), bodies.size() - _act.size(), pairs.size())
