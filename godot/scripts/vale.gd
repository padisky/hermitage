extends "res://scripts/land.gd"
## The valley. One seed makes the hills, the stream, the path and every tree. In the middle lies level ground with the camp on it.
## The heights are a grid of triangles, and everything stands on exactly the triangles that are drawn.

const N := 200 ## cells on a side
const S := 2.0 ## metres a cell
const R := 200.0
const FLAT := 36.0 ## level ground in the middle: here you can build
const RIM := 176.0 ## nobody gets further out
const WATER := -.36
const CAMP := Vector3(-19, 0, 0)
const CAMP_R := 13.0
const MOUTH := 158.0 ## where the path comes in, in x

var sd := 7
var h := PackedFloat32Array()
var ruin := Vector3.ZERO
var den := Vector3.ZERO
var _ph := 0.0
var _v: Array[FastNoiseLite] = []
var _cell := {} ## trees and boulders by squares of 6 m
var _rng := RandomNumberGenerator.new()


static func ss(a: float, b: float, x: float) -> float:
	x = clampf((x - a) / (b - a), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## soft noise from 0 to 1, lumps of this many metres
func _n(k: int, x: float, z: float, size: float) -> float:
	return clampf(_v[k].get_noise_2d(x / size, z / size) * .5 + .5, 0.0, 1.0)


func stream_x(z: float) -> float:
	return 64.0 + 15.0 * sin(z * .021 + _ph) + 6.0 * sin(z * .057 + _ph * 2.0)


func stream(x: float, z: float) -> float:
	var k := stream_x(z + .5) - stream_x(z - .5)
	return absf(x - stream_x(z)) / sqrt(1.0 + k * k)


func trail_z(x: float) -> float:
	return -sin(x * .4) * .5 - ss(20.0, 90.0, absf(x)) * 14.0 * sin(x * .045)


## how far from the path
func trail(x: float, z: float) -> float:
	var k := trail_z(x + .5) - trail_z(x - .5)
	return absf(z - trail_z(x)) / sqrt(1.0 + k * k)


func _raw(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var t := trail(x, z)
	var d := stream(x, z)
	var far := ss(FLAT + 2.0, 75.0, r)
	# the path keeps to the low ground, the hills stand on both sides of it
	var a := (_n(1, x, z, 46.0) * .62 + _n(2, x, z, 19.0) * .27 + _n(3, x, z, 8.0) * .11) * 13.0 * far * lerpf(.32, 1.0, ss(3.0, 26.0, t))
	a += ss(14.0, 70.0, t) * 5.0 * far
	a += ss(146.0, 196.0, r) * 40.0 * (.65 + .7 * _n(4, x, z, 28.0)) * (ss(5.0, 34.0, t) if x > 0.0 else 1.0)
	for p in [ruin, den]:
		a = lerpf(p.y, a, ss(9.0, 24.0, Vector2(x - p.x, z - p.z).length()))
	a *= ss(5.0, 26.0, d)
	return a - .95 * (1.0 - ss(2.0, 6.5, d))


func plan(seed_: int) -> void:
	sd = seed_
	_rng.seed = sd
	_ph = _rng.randf() * TAU
	_v.clear()
	for i in 9:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_VALUE
		f.fractal_type = FastNoiseLite.FRACTAL_NONE
		f.frequency = 1.0
		f.seed = sd * 31 + i
		_v.append(f)
	var a := _rng.randf_range(2.3, 3.8)
	ruin = Vector3(cos(a) * 92.0, _rng.randf_range(2.2, 4.2), sin(a) * 92.0)
	# the troll lives this side of the stream, well off the path
	var b := _rng.randf_range(.95, 1.35) * (1.0 if _rng.randf() < .5 else -1.0)
	den = Vector3(cos(b) * 104.0, _rng.randf_range(4.0, 6.0), sin(b) * 104.0)
	while stream(den.x, den.z) < 30.0:
		den.x += 3.0
	h.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			var x := i * S - R
			var z := j * S - R
			h[j * (N + 1) + i] = 0.0 if x * x + z * z < pow(FLAT + S * 1.5, 2) else _raw(x, z)


func at(x: float, z: float) -> float:
	if x * x + z * z < FLAT * FLAT:
		return 0.0
	var u := (x + R) / S
	var v := (z + R) / S
	var i := clampi(int(u), 0, N - 1)
	var j := clampi(int(v), 0, N - 1)
	var f := clampf(u - i, 0.0, 1.0)
	var g := clampf(v - j, 0.0, 1.0)
	var k := j * (N + 1) + i
	var b := h[k + N + 1]
	var d := h[k + 1]
	if f + g <= 1.0:
		var a := h[k]
		return a + f * (d - a) + g * (b - a)
	var c := h[k + N + 2]
	return c + (1.0 - f) * (b - c) + (1.0 - g) * (d - c)


func normal(x: float, z: float) -> Vector3:
	if x * x + z * z < FLAT * FLAT:
		return Vector3.UP
	var u := (x + R) / S
	var v := (z + R) / S
	var i := clampi(int(u), 0, N - 1)
	var j := clampi(int(v), 0, N - 1)
	var k := j * (N + 1) + i
	var b := h[k + N + 1]
	var d := h[k + 1]
	if u - i + v - j <= 1.0:
		return Vector3(h[k] - d, S, h[k] - b).normalized()
	var c := h[k + N + 2]
	return Vector3(b - c, S, d - c).normalized()


func on(x: float, z: float) -> Vector3:
	return Vector3(x, at(x, z), z)


func inside(p: Vector3) -> bool:
	return Vector2(p.x - CAMP.x, p.z - CAMP.z).length() < CAMP_R


# ---------------------------------------------------------------- drawing it

func _ready() -> void:
	plan(sd)
	super._ready()
	_water()


func _floor() -> void:
	_ground = _ground_mat(true)
	var q := 25
	var col := PackedColorArray()
	var nor := PackedVector3Array()
	var m := N + 1
	col.resize(m * m)
	nor.resize(m * m)
	for j in m:
		for i in m:
			var x := i * S - R
			var z := j * S - R
			var n := Vector3(h[j * m + maxi(i - 1, 0)] - h[j * m + mini(i + 1, N)], S * 2.0, h[maxi(j - 1, 0) * m + i] - h[mini(j + 1, N) * m + i]).normalized()
			nor[j * m + i] = n
			var t := trail(x, z)
			var r := Vector2(x, z).length()
			var path := 1.0 - ss(1.1, 3.0, t)
			if inside(Vector3(x, 0, z)):
				path = 1.0
			elif x < CAMP.x and r < FLAT + 8.0:
				path = 0.0
			path = maxf(path, .75 * (1.0 - ss(2.0, 9.0, Vector2(x - den.x, z - den.z).length())))
			col[j * m + i] = Color(path, 1.0 - ss(3.0, 8.0, stream(x, z)), ss(.1, .3, 1.0 - n.y), 1.0)
	for cj in N / q:
		for ci in N / q:
			var vs := PackedVector3Array()
			var ns := PackedVector3Array()
			var cs := PackedColorArray()
			var ts := PackedFloat32Array()
			var ix := PackedInt32Array()
			for j in q + 1:
				for i in q + 1:
					var k := (cj * q + j) * m + ci * q + i
					vs.append(Vector3((ci * q + i) * S - R, h[k], (cj * q + j) * S - R))
					ns.append(nor[k])
					cs.append(col[k])
					var tg := Vector3(nor[k].y, -nor[k].x, 0).normalized()
					ts.append_array([tg.x, tg.y, tg.z, 1.0])
			for j in q:
				for i in q:
					var a := j * (q + 1) + i
					var b := a + q + 1
					ix.append_array([a, a + 1, b, b, a + 1, b + 1])
			var ar := []
			ar.resize(Mesh.ARRAY_MAX)
			ar[Mesh.ARRAY_VERTEX] = vs
			ar[Mesh.ARRAY_NORMAL] = ns
			ar[Mesh.ARRAY_COLOR] = cs
			ar[Mesh.ARRAY_TANGENT] = ts
			ar[Mesh.ARRAY_INDEX] = ix
			var me := ArrayMesh.new()
			me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
			var mi := MeshInstance3D.new()
			mi.mesh = me
			mi.material_override = _ground
			add_child(mi)


func _water() -> void:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D bump : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec3 a = texture(bump, w.xz * vec2(.22, .1) + vec2(0.0, -TIME * .12)).rgb;
	vec3 b = texture(bump, w.xz * vec2(.5, .27) + vec2(.3, -TIME * .2)).rgb;
	ALBEDO = vec3(.018, .028, .026);
	ROUGHNESS = .2;
	SPECULAR = .45;
	NORMAL_MAP = mix(a, b, .5);
	NORMAL_MAP_DEPTH = .35;
	ALPHA = .86;
}"""
	var mt := ShaderMaterial.new()
	mt.shader = s
	mt.set_shader_parameter("bump", _noise(5, true))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := -R
	while z < R:
		var a := stream_x(z)
		var b := stream_x(z + 4.0)
		for v in [Vector3(a - 7, WATER, z), Vector3(a + 7, WATER, z), Vector3(b - 7, WATER, z + 4), Vector3(a + 7, WATER, z), Vector3(b + 7, WATER, z + 4), Vector3(b - 7, WATER, z + 4)]:
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(1, 0, 0, 1))
			st.add_vertex(v)
		z += 4.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## copies in squares, each square drawn only between these two distances
func _strew(mesh: Mesh, m: Material, at_: Array, from: float, to: float, shadow := true, side := 28.0, into: Node3D = self) -> void:
	var by := {}
	for t in at_:
		var k := Vector2i((Vector2(t.origin.x, t.origin.z) / side).floor())
		if not by.has(k):
			by[k] = []
		by[k].append(t)
	for k in by:
		var l: Array = by[k]
		var c: Vector3 = on((k.x + .5) * side, (k.y + .5) * side)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, Transform3D(l[i].basis, l[i].origin - c))
		var mi := MultiMeshInstance3D.new()
		mi.position = c
		mi.multimesh = mm
		mi.material_override = m
		mi.visibility_range_begin = from
		mi.visibility_range_end = to
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(mi)


func _bump(x: float, z: float, r: float) -> void:
	var k := Vector2i((Vector2(x, z) / 6.0).floor())
	if not _cell.has(k):
		_cell[k] = []
	_cell[k].append(Vector3(x, z, r))


func _ok(x: float, z: float, path: float) -> bool:
	return normal(x, z).y > .78 and stream(x, z) > 4.8 and trail(x, z) > path and Vector2(x - ruin.x, z - ruin.z).length() > 9.0 and Vector2(x - den.x, z - den.z).length() > 7.0


func _trees() -> void:
	var rocks := [[], [], []]
	var rock := func(x: float, z: float, s: float, k: int):
		var b := Basis(Vector3(_rng.randf(), 1, _rng.randf()).normalized(), _rng.randf() * TAU).scaled(Vector3(s * 1.2, s * .8, s))
		rocks[k].append(Transform3D(b, on(x, z) + Vector3(0, s * .15, 0)))
		if s > .5:
			_bump(x, z, s * .95)
	for i in 300:
		var x := _rng.randf_range(-180, 180)
		var z := _rng.randf_range(-180, 180)
		if Vector2(x, z).length() < FLAT + 2.0 or not _ok(x, z, 3.2):
			continue
		for q in _rng.randi_range(1, 4):
			rock.call(x + _rng.randf_range(-2.5, 2.5), z + _rng.randf_range(-2.5, 2.5), .3 + pow(_rng.randf(), 1.7) * 1.5, i % 3)
	# the troll sleeps between great stones
	for i in 9:
		var a := i * TAU / 9.0 + .3
		if i != 4 and i != 5:
			rock.call(den.x + cos(a) * 7.5, den.z + sin(a) * 7.5, _rng.randf_range(1.3, 2.3), i % 3)
	var trunk := []
	var low := []
	var kinds := {}
	var g := 4.3
	var k := int(190.0 / g)
	for j in range(-k, k + 1):
		for i in range(-k, k + 1):
			var x := (i + .9 * _rng.randf()) * g
			var z := (j + .9 * _rng.randf()) * g
			var r := Vector2(x, z).length()
			var p := _rng.randf()
			if r < 33.5 or r > 190.0 or p > .2 + .74 * _n(5, x, z, 33.0) or not _ok(x, z, 2.8):
				continue
			if around(Vector3(x, 0, z)).any(func(t): return Vector2(t.x - x, t.y - z).length() < t.z + .8):
				continue
			var s := _rng.randf_range(.75, 1.55)
			var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.BACK, _rng.randf_range(-.05, .05))
			var tall := _rng.randf_range(.85, 1.2)
			var gap := _gap.get_noise_2d(x, z)
			if gap > .2 and r < 140.0: # holes in the forest. The rim stays closed
				continue
			_bump(x, z, .24 * s)
			trunk.append(Transform3D(b.scaled(Vector3(s, s, s)), on(x, z)))
			low.append(Transform3D(b.scaled(Vector3(s, s * tall, s)), on(x, z)))
			_sort(kinds, low[-1], gap, (i + 60) * 131 + j)
	var wood := Mo.mat(0x3d3128, "wood")
	var leaf := _leaf(Color(.075, .1, .055), .05)
	for q in kinds: # further out the haze hides everything
		_strew(_old_tree(q.x, q.y), _old_mat(), kinds[q], 0.0, 112.0, true, 28.0, _grim)
	_strew(_trunk(), wood, trunk, 0.0, 78.0, true, 28.0, _clean)
	_strew(_needles(), leaf, low, 0.0, 78.0, true, 28.0, _clean)
	_strew(_far_tree(), _leaf(Color(.06, .08, .046), 0.0), low, 78.0, 290.0, false, 28.0, _clean)
	for i in 3:
		_strew(Mo.rock(i + 1), Mo.mat([0x5c5a52, 0x55504a, 0x666357][i], "stone"), rocks[i], 0.0, 150.0)
	var fern := []
	for i in 9000:
		var x := _rng.randf_range(-185, 185)
		var z := _rng.randf_range(-185, 185)
		if Vector2(x, z).length() < 32.0 or _n(6, x, z, 15.0) < .48 or not _ok(x, z, 2.2):
			continue
		var s := _rng.randf_range(.6, 1.35)
		fern.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), on(x, z)))
	_strew(_fern(), _leaf(Color(.085, .12, .045), .05), fern, 0.0, 62.0, false, 28.0, _clean)


## a pine far away: four ragged skirts
func _far_tree() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var y := 2.3 + i * 1.9
		var l := (1.0 - i / 5.6) * 2.5
		for j in 9:
			var a := j / 9.0 * TAU + i
			var b := (j + 1) / 9.0 * TAU + i
			var la := l * (1.0 if j % 2 else .62)
			var lb := l * (.62 if j % 2 else 1.0)
			st.add_vertex(Vector3(0, y + 2.6, 0))
			st.add_vertex(Vector3(cos(a) * la, y - la * .2, sin(a) * la))
			st.add_vertex(Vector3(cos(b) * lb, y - lb * .2, sin(b) * lb))
	for j in 4:
		var a := j * TAU / 4.0
		var b := (j + 1) * TAU / 4.0
		for v in [Vector3(cos(a), 0, sin(a)) * .24, Vector3(0, 5, 0), Vector3(cos(b), 0, sin(b)) * .24]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _fern() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := i * TAU / 8.0 + (i % 3) * .2
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x)
		var l := .55 + (i % 3) * .14
		var p := Vector3.ZERO
		for k in 4:
			var u := (k + 1) / 4.0
			var q := d * l * u + Vector3(0, l * (1.25 * u - 1.05 * u * u), 0)
			var w := .11 * (1.0 - u * .8) + .01
			var w0 := .11 * (1.0 - k / 4.0 * .8) if k else .015
			for v in [p - s * w0, p + s * w0, q + s * w, p - s * w0, q + s * w, q - s * w]:
				st.add_vertex(v)
			p = q
	st.generate_normals()
	return st.commit()


func _grass() -> void:
	var at_ := []
	for i in 70000:
		var x := _rng.randf_range(-176, 176)
		var z := _rng.randf_range(-176, 176)
		if inside(Vector3(x, 0, z) * .97) or _n(7, x, z, 17.0) < .42 or trail(x, z) < 1.7 and Vector2(x, z).length() > 30.0 or stream(x, z) < 4.5 or normal(x, z).y < .8:
			continue
		var k := _rng.randf_range(.7, 1.7)
		at_.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(k, k, k)), on(x, z)))
	_strew(_tuft(), _leaf(Color(.17, .18, .075), .12), at_, 0.0, 48.0, false, 20.0, _clean)
	# every sixth of them is a stiff tuft of the grimy look
	_strew(_old_tuft(), _old_mat(), range(0, at_.size(), 6).map(func(i): return at_[i]), 0.0, 60.0, false, 20.0, _grim)


## every tree and boulder near this spot: x, z, radius
func around(p: Vector3) -> Array:
	var out := []
	var c := Vector2i((Vector2(p.x, p.z) / 6.0).floor())
	for i in range(-1, 2):
		for j in range(-1, 2):
			var l = _cell.get(c + Vector2i(i, j))
			if l:
				out.append_array(l)
	return out


func limit() -> float:
	return RIM
