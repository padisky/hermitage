extends Node3D
## Blood, splinters and sparks. Drops fly, stretch along their way and burst on the ground.
## What lies on the ground is drawn by one shader: fresh blood is wet and red, after a while it dries brown.

const N := 900 ## drops and chips at one time, in the air or (chips) on the ground
const SPLATS := 1300 ## stains on the ground. The oldest one goes when a new one comes
const PUFFS := 90
const SLIVERS := 480 ## splinters of wood, in the air or on the ground. They lie there for LIE seconds
const LIE := 80.0
const FRESH := Color(.13, .003, .005)

var sim
var _drops := MultiMesh.new()
var _stains := MultiMesh.new()
var _mist := MultiMesh.new()
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _r := PackedFloat32Array()
var _red := PackedByteArray()
var _fly := {}
var _i := 0
var _s := 0
var _m := 0
var _now := 0.0
var _stain_m := ShaderMaterial.new()
var _mist_m := ShaderMaterial.new()
var _slivers := MultiMesh.new()
var _sl: Array = [] ## each: {p, v, q, w, l, t}. t: when it came to rest, or -1 in the air
var _sl_i := 0
var _sl_look := 0
var _pools: Array[Dictionary] = [] ## pools that can still grow: i, at, area


func _ready() -> void:
	var b := SphereMesh.new()
	b.radius = 1.0
	b.height = 2.0
	b.radial_segments = 6
	b.rings = 3
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = .6
	m.metallic_specular = .12
	m.rim_enabled = false
	b.material = m
	_make(_drops, b, N, false)
	_p.resize(N)
	_v.resize(N)
	_r.resize(N)
	_red.resize(N)
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2)
	_stain_m.shader = _stain_shader()
	_stain_m.set_shader_parameter("n", _noise())
	q.material = _stain_m
	_make(_stains, q, SPLATS, true)
	var c := QuadMesh.new()
	c.size = Vector2(2, 2)
	_mist_m.shader = _mist_shader()
	_mist_m.set_shader_parameter("n", _noise())
	c.material = _mist_m
	_make(_mist, c, PUFFS, true)
	_sl.resize(SLIVERS)
	_make(_slivers, _sliver(), SLIVERS, false)
	clear()


func _make(mm: MultiMesh, mesh: Mesh, n: int, custom: bool) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not custom
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-300, -20, -300), Vector3(600, 80, 600))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## a long thin chip of wood, 1 m long, thickest near one end
func _sliver() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = .95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	var r := [Vector3(-.12, .035, 0), Vector3(-.2, 0, .06), Vector3(-.05, -.03, .01), Vector3(-.16, .005, -.055)]
	for i in 4:
		for e in [Vector3(.5, 0, 0), Vector3(-.5, .01, .02)]:
			st.set_color(Color.WHITE)
			st.add_vertex(r[i])
			st.set_color(Color.WHITE)
			st.add_vertex(r[(i + 1) % 4])
			st.set_color(Color.WHITE)
			st.add_vertex(e)
	st.generate_normals()
	return st.commit()


func _noise() -> ImageTexture:
	var f := FastNoiseLite.new()
	f.seed = 8
	f.frequency = .03
	f.fractal_octaves = 3
	var im := f.get_seamless_image(128, 128, false, false, .3, true)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## data of one stain: when it fell, a number that makes its shape, 0 splash or 1 pool, seconds it needs to spread
func _stain_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_burley;
uniform sampler2D n : filter_linear, repeat_enable;
uniform float now = 0.0;
varying flat vec4 d;
void vertex() { d = INSTANCE_CUSTOM; }
// how thick the blood is at p, below 0 there is none
float thick(vec2 p, float age) {
	float r = length(p);
	vec2 o = vec2(d.y * 7.3, d.y * 3.1);
	float a = texture(n, p * .23 + o).r - .5;
	if (d.z > .5) {
		float g = 1.0 - .72 * exp(-age / max(d.w, .01));
		return g * (.8 + a * .75) - r;
	}
	vec2 u = r > .001 ? p / r : vec2(1.0, 0.0);
	float ray = texture(n, u * .13 + o).r; // a few fat fingers, not a star
	float body = .4 + a * .55 + (texture(n, u * .05 + o * 1.7).r - .5) * .5 + pow(max(ray - .5, 0.0) * 2.0, 2.0) * .5 - r;
	float far = texture(n, p * .42 + o * 2.0).r;
	float bits = min((far - .68 - abs(r - .66) * .3) * 1.8, .92 - r);
	return max(body, bits);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float age = max(now - d.x, 0.0);
	float h = thick(p, age);
	if (h < 0.0) discard;
	float e = .03;
	vec2 g = vec2(thick(p + vec2(e, 0.0), age) - h, thick(p + vec2(0.0, e), age) - h) / e;
	float dry = smoothstep(20.0, 90.0, age) * (d.z > .5 ? .75 : 1.0);
	float deep = smoothstep(0.0, .22, h);
	vec3 c = mix(vec3(.12, .003, .005), vec3(.042, .0008, .0015), deep);
	c = mix(c, vec3(.028, .008, .005), dry * .85);
	if (d.z > 1.5) { c = vec3(.012, .01, .009); dry = 1.0; }
	ALBEDO = c;
	ALPHA = d.z > 1.5 ? smoothstep(0.0, .6, h) * .8 : smoothstep(0.0, .035, h) * mix(.97, .82, dry);
	ROUGHNESS = mix(.24, .85, dry);
	SPECULAR = mix(.4, .15, dry);
	// the rim is round like that of a drop
	float rim = (1.0 - smoothstep(0.0, .16, h)) * (1.0 - dry);
	vec3 w = normalize(vec3(-g.x * rim * .6, 1.0, -g.y * rim * .6));
	NORMAL = normalize((VIEW_MATRIX * vec4(w, 0.0)).xyz);
}"""
	return s


## a red breath in the air that is gone at once
func _mist_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap;
uniform sampler2D n : filter_linear, repeat_enable;
uniform float now = 0.0;
varying flat vec4 d;
varying flat float age;
void vertex() {
	d = INSTANCE_CUSTOM;
	age = clamp((now - d.x) / d.w, 0.0, 1.0);
	vec3 at = MODEL_MATRIX[3].xyz - vec3(0.0, age * age * .35, 0.0);
	float size = length(MODEL_MATRIX[0].xyz) * (.35 + 1.0 * sqrt(age));
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.xy * size, 0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = texture(n, p * .35 + d.y * 5.0).r;
	float b = texture(n, p * 1.3 + d.y * 9.0).r;
	float h = 1.0 - length(p) - (a - .35) * .9;
	float c = texture(n, p * 3.7 + d.y * 13.0).r;
	ALBEDO = d.z > .5 ? vec3(.2, .15, .095) : vec3(.085, .003, .005);
	ALPHA = age < 1.0 ? smoothstep(0.0, .8, h) * smoothstep(.34, .7, b * .55 + c * .5 + .08 - age * .3) * (1.0 - age) * (1.0 - age) * .55 : 0.0;
	ROUGHNESS = 1.0;
}"""
	return s


func clear() -> void:
	_fly.clear()
	_pools.clear()
	var none := Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -50, 0))
	for i in N:
		_drops.set_instance_transform(i, none)
	for i in SPLATS:
		_stains.set_instance_transform(i, none)
	for i in PUFFS:
		_mist.set_instance_transform(i, none)
	for i in SLIVERS:
		_sl[i] = {}
		_slivers.set_instance_transform(i, none)


func _new(at: Vector3, v: Vector3, r: float, c: Color, red: bool) -> void:
	_p[_i] = at
	_v[_i] = v
	_r[_i] = r
	_red[_i] = 1 if red else 0
	_fly[_i] = true
	_drops.set_instance_color(_i, c)
	_i = (_i + 1) % N


## one drop of blood
func drop(at: Vector3, v: Vector3, r: float) -> void:
	_new(at, v, r, FRESH * randf_range(.75, 1.15), true)


## a wound opens: most of it follows d in a fan, a little goes everywhere, and a mist hangs in the air
func spray(at: Vector3, n: int, k: float, d := Vector3.ZERO) -> void:
	var u := d.normalized() if d.length() > .01 else Vector3.UP
	for i in n:
		var fan := u + Vector3(randf() - .5, randf() - .35, randf() - .5) * (.55 if i % 4 > 0 else 1.8)
		# few big slow drops, many small fast ones
		var big := randf()
		big *= big * big
		drop(at, fan * k * randf_range(.25, 1.0) * (1.0 - big * .55) + Vector3(0, k * .18, 0), .0035 + big * .013)
	for i in clampi(n / 12, 1, 5):
		puff(at + u * .05 * i, .1 + .035 * minf(k, 4.0) + randf() * .06)


func puff(at: Vector3, r: float) -> void:
	_mist.set_instance_transform(_m, Transform3D(Basis.from_scale(Vector3.ONE * r), at))
	_mist.set_instance_custom_data(_m, Color(_now, randf(), 0, randf_range(.28, .5)))
	_m = (_m + 1) % PUFFS


## wood dust
func dust(at: Vector3, n: int, r: float) -> void:
	for i in n:
		_mist.set_instance_transform(_m, Transform3D(Basis.from_scale(Vector3.ONE * r * randf_range(.7, 1.3)), at + Vector3(randf() - .5, randf() - .3, randf() - .5) * r))
		_mist.set_instance_custom_data(_m, Color(_now, randf(), 1, randf_range(.5, 1.1)))
		_m = (_m + 1) % PUFFS


## splinters fly off towards d, tumble, and lie about for a while. long: how long the longest are, c: the bark
func slivers(at: Vector3, n: int, d: Vector3, k: float, long: float, c: Color) -> void:
	for i in n:
		var l := long * (.35 + .9 * randf() * randf())
		_sl[_sl_i] = {p = at + Vector3(randf() - .5, randf() - .5, randf() - .5) * .14, v = (d * randf_range(.2, 1.0) + Vector3(randf() - .5, randf() * .9, randf() - .5) * 1.3) * k, q = Quaternion(Vector3(randf() - .5, randf() - .5, randf() - .5).normalized(), randf() * TAU), w = Vector3(randf() - .5, randf() - .5, randf() - .5) * 26.0, l = Vector3(l, l * randf_range(.5, 1.1), l * randf_range(.6, 1.3)), t = -1.0}
		_slivers.set_instance_color(_sl_i, (Color(.62, .44, .2) if i % 4 else c.srgb_to_linear()) * randf_range(.55, 1.0))
		_sl_i = (_sl_i + 1) % SLIVERS


func _sliver_step(dt: float) -> void:
	for i in SLIVERS:
		var s: Dictionary = _sl[i]
		if s.is_empty() or s.t >= 0.0:
			continue
		s.v.y -= 14.0 * dt
		s.p += s.v * dt
		var f: float = sim.ground_at(s.p.x, s.p.z) if sim else 0.0
		if s.p.y <= f + .01:
			s.p.y = f + .012
			if s.v.y < -2.2 and randf() < .6: # it jumps once more
				s.v = Vector3(s.v.x * .4, -s.v.y * .25, s.v.z * .4)
			else:
				s.t = _now
				s.q = Quaternion(Vector3.UP, randf() * TAU) * Quaternion(Vector3.BACK, randf_range(-.12, .12))
		elif s.w != Vector3.ZERO:
			s.q = (Quaternion(s.w.normalized(), s.w.length() * dt) * s.q).normalized()
		_slivers.set_instance_transform(i, Transform3D(Basis(s.q) * Basis.from_scale(s.l), s.p))
	# one after another the old ones are gone
	_sl_look = (_sl_look + 1) % SLIVERS
	var o: Dictionary = _sl[_sl_look]
	if not o.is_empty() and o.t >= 0.0 and _now - o.t > LIE:
		_sl[_sl_look] = {}
		_slivers.set_instance_transform(_sl_look, Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -50, 0)))


## a stain on the ground. way: a drop that comes in flat leaves a long one
func stain(at: Vector3, r: float, way := Vector3.ZERO) -> void:
	var f: float = sim.ground_at(at.x, at.z) if sim else 0.0
	way.y = 0.0
	var l := way.length()
	var b := Basis(Vector3.UP, atan2(-way.z, way.x) if l > .2 else randf() * TAU)
	var long := 1.0 + minf(1.6, l * .28)
	_lay(Transform3D(b * Basis.from_scale(Vector3(r * long, 1, r / sqrt(long))), Vector3(at.x, f, at.z) + way * r * .15), Color(_now, randf(), 0, 0))


## black ground where something burnt
func soot(at: Vector3, r: float) -> void:
	for i in 3:
		var k := r * randf_range(.6, 1.1)
		_lay(Transform3D(Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(k, 1, k)), Vector3(at.x + (randf() - .5) * r, sim.ground_at(at.x, at.z), at.z + (randf() - .5) * r)), Color(_now, randf(), 2, .01))


## the last chip flies like this
func fling(v: Vector3) -> void:
	_v[(_i + N - 1) % N] = v


func _lay(t: Transform3D, data: Color) -> int:
	var i := _s
	# each a hair above the last one, so they never flicker through each other
	if sim and sim.hills and absf(t.origin.y) > .01:
		t.basis = Basis(Quaternion(Vector3.UP, sim.hills.normal(t.origin.x, t.origin.z))) * t.basis
		t.origin.y += .012
	t.origin.y += .006 + i * .000006
	_stains.set_instance_transform(i, t)
	_stains.set_instance_custom_data(i, data)
	_pools = _pools.filter(func(p): return p.i != i)
	_s = (_s + 1) % SPLATS
	return i


## a lot of blood at once: it creeps outwards for a few seconds
func pool(at: Vector3, r: float) -> void:
	feed(at, r * r)
	for i in 7:
		stain(at + Vector3(randf() - .5, 0, randf() - .5) * r * 3.2, r * randf_range(.12, .4), Vector3(randf() - .5, 0, randf() - .5) * 3.0)


## blood keeps running to this spot: the pool there gets bigger. area in square metres
func feed(at: Vector3, area: float) -> void:
	at.y = sim.ground_at(at.x, at.z) if sim else 0.0
	for p in _pools:
		if p.at.distance_to(at) < maxf(.3, sqrt(p.area) * .7):
			if p.area < 2.2:
				p.area += area
				_size(p)
			return
	var p := {at = at, area = area, turn = randf() * TAU, i = -1, y = 0.0}
	p.i = _lay(Transform3D(Basis(), at), Color(_now, randf(), 1, 2.5))
	p.y = _stains.get_instance_transform(p.i).origin.y if DisplayServer.get_name() != "headless" else at.y
	_pools.append(p)
	_size(p)


func _size(p: Dictionary) -> void:
	var r := sqrt(p.area)
	_stains.set_instance_transform(p.i, Transform3D(Basis(Vector3.UP, p.turn) * Basis.from_scale(Vector3(r * 1.12, 1, r * .9)), Vector3(p.at.x, p.y, p.at.z)))


## crumbs of flesh and bone. They land flat and stay
func crumbs(at: Vector3, n: int, k: float, d := Vector3.ZERO) -> void:
	for i in n:
		var c: Color = [Color(.12, .006, .008), Color(.07, .003, .004), Color(.16, .014, .014), Color(.4, .32, .22)][i % 3 if i % 8 else 3]
		var big := randf()
		_new(at + Vector3(randf() - .5, randf() - .5, randf() - .5) * .16, (d * randf_range(.1, 1.0) + Vector3(randf() - .5, randf() * .8, randf() - .5) * 1.3) * k * (1.0 - .4 * big), .005 + big * big * .014, c, false)


func chips(at: Vector3, n: int, c: Color, k := 2.6, spark := false) -> void:
	for i in n:
		_new(at + Vector3(randf() - .5, randf() - .5, randf() - .5) * .1, Vector3(randf() - .5, randf() * .8, randf() - .5) * k, .004 + randf() * .006 if spark else .005 + randf() * .012, c * randf_range(.8, 1.3), false)


func _physics_process(dt: float) -> void:
	_now += dt
	_stain_m.set_shader_parameter("now", _now)
	_mist_m.set_shader_parameter("now", _now)
	_sliver_step(dt)
	for i in _fly.keys():
		var p := _p[i]
		var v := _v[i]
		v.y -= 14.0 * dt
		if _red[i]:
			v *= 1.0 - 1.1 * dt # the air slows small drops
		p += v * dt
		var f: float = sim.ground_at(p.x, p.z) if sim else 0.0
		if p.y <= f + .005:
			_fly.erase(i)
			var r := _r[i]
			if _red[i]:
				stain(p, r * randf_range(5.0, 9.0), v)
				_drops.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -50, 0)))
			else:
				_drops.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(r * 2.4, r * .4, r)), Vector3(p.x, f + r * .3, p.z)))
			continue
		_p[i] = p
		_v[i] = v
		var s := v.length()
		var b := Basis.from_scale(Vector3.ONE * _r[i])
		if s > .5: # stretched along its way
			var y := v / s
			var x := y.cross(Vector3.RIGHT if absf(y.x) < .8 else Vector3.UP).normalized()
			b = Basis(x * _r[i] * .75, y * _r[i] * (1.0 + minf(4.0, s * .55)), x.cross(y) * _r[i] * .75)
		_drops.set_instance_transform(i, Transform3D(b, p))
