extends Node3D
## The clearing in the forest: ground, trees, grass, and what is left of those who came before. Placeholder for the generated valley.

const Mo := preload("res://scripts/models.gd")
const CLEAR := 17.0
const EDGE := 60.0
const SIGNS := false ## graves, dead trees, skulls, crows and the ruined keep. true brings them back

var trunks: Array[Vector3] = [] ## x, z and radius of each tree you can bump into
var _ground: ShaderMaterial
var _leaves: Array[ShaderMaterial] = []
var _props := Node3D.new() ## graves, dead trees, crows: only to look at
var _alive := 0 ## how many of the trunks belong to living trees
var _dead: Array[Vector3] = []
var far := StandardMaterial3D.new() ## the shape of the keep


func _ready() -> void:
	_floor()
	_trees()
	_grass()
	add_child(_props)
	_alive = trunks.size()
	if SIGNS:
		_sad()
		_crows()
		_keep()


func _floor() -> void:
	_ground = _ground_mat(false)
	var p := PlaneMesh.new()
	p.size = Vector2(300, 300)
	var m := MeshInstance3D.new()
	m.mesh = p
	m.material_override = _ground
	add_child(m)


## hills: the corners say what lies there. Red is the path, green the wet bank of the stream, blue bare rock
func _ground_mat(hills: bool) -> ShaderMaterial:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode diffuse_burley;
uniform vec4 pits[8];
uniform int count = 0;
uniform float wet = 0.0;
uniform float white = 0.0;
uniform float t = 0.0;
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	for (int i = 0; i < count; i++) if (w.x > pits[i].x && w.x < pits[i].y && w.z > pits[i].z && w.z < pits[i].w) discard;
	float a = texture(n, w.xz * .035).r;
	float b = texture(n, w.xz * .31).r;
	float c = texture(n, w.xz * 1.7).r;
	float far = smoothstep(10.0, 19.0, length(w.xz) + (a - .5) * 9.0);
	vec3 mud = mix(vec3(.10, .072, .048), vec3(.20, .155, .105), b);
	vec3 moss = mix(vec3(.055, .07, .03), vec3(.13, .15, .06), b);
	float k = clamp(smoothstep(.42, .6, a * .7 + b * .3) + far * .8, 0.0, 1.0);
#ifdef HILLS
	float path = smoothstep(.25, .7, COLOR.r + (b - .5) * .5);
	k = clamp(smoothstep(.3, .5, a * .6 + b * .4) + .25, 0.0, 1.0) * (1.0 - path);
	mud = mix(mud, mix(vec3(.125, .088, .055), vec3(.225, .165, .105), b), path);
#endif
	vec3 col = mix(mud, moss, k) * (.65 + .7 * c);
#ifdef HILLS
	float bank = smoothstep(.2, .8, COLOR.g + (c - .5) * .4);
	col = mix(col, vec3(.085, .075, .06) * (.6 + .8 * c), bank);
	float cliff = smoothstep(.3, .75, COLOR.b + (b - .5) * .7);
	col = mix(col, vec3(.15, .145, .135) * (.45 + .6 * b + .5 * c), cliff);
#endif
	// rain darkens the earth and stands in the hollows
	float pool = smoothstep(.5, .4, a * .62 + b * .38) * smoothstep(.45, 1.0, wet);
	col *= mix(1.0, .5, wet) * mix(1.0, .35, pool);
	float r = mix(mix(.85, 1.0, k), .5, wet * (1.0 - k * .5));
#ifdef HILLS
	pool *= smoothstep(.06, .0, COLOR.b);
	r = mix(r, .35, bank * .7);
#endif
	vec3 n1 = texture(bump, w.xz * .55).rgb;
	vec3 n2 = mix(vec3(.5, .5, 1.0), texture(bump, w.xz * .8 + vec2(t * .11, t * .07)).rgb, .12);
	// snow lies in drifts, thin where the ground is rough
	float s = white * smoothstep(.75 - white * .7, .95 - white * .45, a * .45 + b * .35 + c * .3);
	ALBEDO = mix(col, vec3(.5, .52, .56) * (.8 + .3 * c), s);
	ROUGHNESS = mix(mix(r, .06, pool), .85, s);
	SPECULAR = mix(.35, .6, pool);
	NORMAL_MAP = mix(n1, n2, pool);
	NORMAL_MAP_DEPTH = mix(1.3, .6, s);
}"""
	if hills:
		s.code = s.code.replace("render_mode diffuse_burley;", "render_mode diffuse_burley;\n#define HILLS")
	var m := ShaderMaterial.new()
	m.shader = s
	m.set_shader_parameter("n", _noise(3, false))
	m.set_shader_parameter("bump", _noise(5, true))
	return m


func _noise(sd: int, normal: bool) -> NoiseTexture2D:
	var f := FastNoiseLite.new()
	f.seed = sd
	f.frequency = .02
	var t := NoiseTexture2D.new()
	t.noise = f
	t.seamless = true
	t.width = 512
	t.height = 512
	t.as_normal_map = normal
	t.bump_strength = 5.0
	return t


func set_pits(l: Array) -> void:
	var a := []
	for p in l.slice(0, 8):
		a.append(Vector4(p.x0, p.x1, p.z0, p.z1))
	while a.size() < 8:
		a.append(Vector4.ZERO)
	_ground.set_shader_parameter("pits", a)
	_ground.set_shader_parameter("count", mini(8, l.size()))


## a forest is cut into squares, so that what is behind you is not drawn at all
func _many(mesh: Mesh, m: Material, at: Array, shadow := true, to: Node3D = self) -> void:
	if at.size() > 40:
		var by := {}
		for t in at:
			var k := Vector2i((Vector2(t.origin.x, t.origin.z) / 28.0).floor())
			if not by.has(k):
				by[k] = []
			by[k].append(t)
		if by.size() > 1:
			for l in by.values():
				_few(mesh, m, l, shadow, to)
			return
	_few(mesh, m, at, shadow, to)


func _few(mesh: Mesh, m: Material, at: Array, shadow: bool, to: Node3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)


func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var trunk := []
	var low := []
	var rocks := []
	for i in 620:
		var r := CLEAR + 1.5 + pow(rng.randf(), 1.25) * 75.0
		var a := rng.randf() * TAU
		var x := cos(a) * r
		var z := sin(a) * r
		if i % 9 == 0:
			var s := rng.randf_range(.3, 1.3)
			rocks.append(Transform3D(Basis(Vector3(rng.randf(), 1, rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s * 1.2, s * .8, s)), Vector3(x, s * .15, z)))
			continue
		if trunks.any(func(t): return Vector2(t.x - x, t.y - z).length() < 1.7):
			continue
		var s := rng.randf_range(.75, 1.5)
		if r < EDGE + 2.0:
			trunks.append(Vector3(x, z, .24 * s))
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(-.05, .05))
		trunk.append(Transform3D(b.scaled(Vector3(s, s, s)), Vector3(x, 0, z)))
		low.append(Transform3D(b.scaled(Vector3(s, s * rng.randf_range(.85, 1.2), s)), Vector3(x, 0, z)))
	_many(_trunk(), Mo.mat(0x3d3128, "wood"), trunk)
	_many(_needles(), _leaf(Color(.075, .1, .055), .05), low)
	_many(Mo.rock(2), Mo.mat(0x5c5a52, "stone"), rocks)


func _trunk() -> Mesh:
	return Mo.loft([[-.2, .42, .42, 0], [.15, .29, .3, 0], [.6, .24, .24, .01], [3.0, .2, .2, .04], [7.0, .13, .13, 0], [11.5, .02, .02, 0]], 9, 12)


## branches: flat drooping fans in whorls, dead ones near the ground
func _needles() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 26:
		var y := 2.6 + i * .36
		var l := (1.0 - i / 27.0) * 2.5 + .25
		if i < 3:
			l *= .55
		for j in 7:
			var a := j / 7.0 * TAU + i * .8 + rng.randf() * .5
			var d := Vector3(cos(a), 0, sin(a))
			var s := Vector3(-d.z, 0, d.x)
			var o := Vector3(0, y, 0)
			var q := l * rng.randf_range(.7, 1.15)
			var tip := o + d * q + Vector3(0, -q * .42, 0)
			var mid := o + d * q * .55 + Vector3(0, -q * .1, 0)
			for e in [-1, 1]:
				var side: Vector3 = mid + s * e * q * .3 + Vector3(0, -q * .16, 0)
				for v in ([o, mid, side, mid, tip, side] if e > 0 else [o, side, mid, mid, side, tip]):
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _leaf(c: Color, sway: float) -> ShaderMaterial:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec3 col;
uniform float sway;
uniform float wind = 1.0;
uniform float white = 0.0;
varying float h;
varying float up;
void vertex(){
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	h = VERTEX.y;
	up = abs(normalize(NORMAL).y);
	float k = length(VERTEX.xz);
	VERTEX.x += (sin(TIME * 1.3 + w.x + w.z * .7 + VERTEX.y) + wind * .35) * sway * (.4 + wind * .8) * (k + VERTEX.y * .1);
	VERTEX.z += cos(TIME * 1.1 + w.z + VERTEX.y * .7) * sway * (.4 + wind * .8) * (k + VERTEX.y * .1) * .7;
}
void fragment(){
	float v = fract(sin(dot(floor(UV * 9.0) + floor(vec2(h * 7.0)), vec2(12.98, 78.2))) * 43758.5);
	float s = white * smoothstep(.35, .8, up) * step(.25, v + white * .3);
	ALBEDO = mix(col * (.7 + v * .6) * (.8 + clamp(h * .05, 0.0, .5)), vec3(.55, .57, .6), s * .85);
	ROUGHNESS = 1.0;
	BACKLIGHT = col * .7;
}"""
	var m := ShaderMaterial.new()
	m.shader = s
	m.set_shader_parameter("col", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("sway", sway)
	_leaves.append(m)
	return m


func _tuft() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 9:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x) * .012
		var o := d * rng.randf() * .13
		var h := rng.randf_range(.12, .34)
		st.add_vertex(o - s)
		st.add_vertex(o + s)
		st.add_vertex(o + d * h * .45 + Vector3(0, h, 0))
	st.generate_normals()
	return st.commit()


func _grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var at := []
	for i in 9000:
		var r := 6.0 + pow(rng.randf(), .7) * 34.0
		if r < CLEAR and rng.randf() < 1.0 - pow(r / CLEAR, 3):
			continue
		var a := rng.randf() * TAU
		var k := rng.randf_range(.7, 1.6)
		at.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, k, k)), Vector3(cos(a) * r, 0, sin(a) * r)))
	_many(_tuft(), _leaf(Color(.17, .18, .075), .12), at, false)


# ---------------------------------------------------------------- those who came before

func _ring(rng: RandomNumberGenerator, from: float, to: float, pad: float) -> Vector3:
	for i in 40:
		var a := rng.randf() * TAU
		var r := rng.randf_range(from, to)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if not (trunks + _dead).any(func(t): return Vector2(t.x - p.x, t.y - p.z).length() < t.z + pad):
			return p
	return Vector3(0, -50, 0)


## many copies of something built from several meshes
func _crowd(n: Node3D, at: Array) -> void:
	for c in n.get_children():
		_many(c.mesh, c.material_override, at.map(func(t): return t * c.transform), true, _props)
	n.free()


func _sad() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	# dead trees between the living ones
	for k in 3:
		var at := []
		for i in 7:
			var p := _ring(rng, CLEAR + .5, 38.0, 1.6)
			var s := rng.randf_range(.8, 1.35)
			_dead.append(Vector3(p.x, p.z, .2 * s))
			at.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p))
		_many(_bare(k), Mo.mat(0x35302b, "wood"), at, true, _props)
	# blades left standing in the earth
	for k in ["sword", "spear", "axe"]:
		var w := Node3D.new()
		Mo.weapon(w, k)
		for c in w.get_children():
			c.material_override = Mo.mat(0x4a3a30 if c.material_override.metallic > .1 else 0x2a211b, "metal" if c.material_override.metallic > .1 else "wood")
		var at := []
		for i in {sword = 26, spear = 9, axe = 5}[k]:
			var p := _ring(rng, CLEAR - 2.5, 27.0, .5)
			var lean := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, (PI / 2 if k == "axe" else -PI / 2) + rng.randf_range(-.38, .38))
			at.append(Transform3D(lean, p + Vector3(0, {sword = .34, spear = .62, axe = .3}[k], 0)))
		_crowd(w, at)
	# graves: crosses nailed together, and leaning slabs
	var cross := Node3D.new()
	Mo.add(cross, Mo.box(.1, 1.35, .07), Mo.mat(0x3a2f26, "wood"), Vector3(0, .5, 0))
	Mo.add(cross, Mo.box(.09, .62, .06), Mo.mat(0x3a2f26, "wood"), Vector3(.05, .82, 0), Vector3(PI / 2, 0, .05))
	Mo.add(cross, Mo.ball(1.0, 10), Mo.mat(0x2b2119, "wood"), Vector3(.75, -.05, 0), Vector3.ZERO, Vector3(.95, .24, .42))
	var slab := Node3D.new()
	Mo.add(slab, Mo.box(.16, 1.1, .6), Mo.mat(0x4d4c47, "stone"), Vector3(0, .35, 0))
	Mo.add(slab, Mo.cyl(.3, .3, .16, 14), Mo.mat(0x4d4c47, "stone"), Vector3(0, .9, 0), Vector3(0, 0, PI / 2))
	Mo.add(slab, Mo.ball(1.0, 10), Mo.mat(0x2b2119, "wood"), Vector3(.85, -.05, 0), Vector3.ZERO, Vector3(.95, .2, .42))
	var spots := [[], []]
	for i in 24:
		var p := _ring(rng, CLEAR - 1.0, 28.0, 1.0)
		spots[i % 2].append(Transform3D(Basis(Vector3.UP, atan2(p.z, -p.x) + rng.randf_range(-.5, .5)) * Basis(Vector3(rng.randf() - .5, 0, rng.randf() - .5).normalized(), rng.randf() * .3), p))
	_crowd(cross, spots[0])
	_crowd(slab, spots[1])
	# skulls on stakes at the edge of the clearing
	var stake := Node3D.new()
	Mo.add(stake, Mo.cyl(.012, .05, 2.3, 7), Mo.mat(0x3a2f26, "wood"), Vector3(0, 1.0, 0))
	var bone := Mo.mat(0x9a917c, "stone")
	var hole := Mo.mat(0x0a0807, "flat")
	Mo.add(stake, Mo.ball(.115, 12), bone, Vector3(0, 2.06, 0), Vector3.ZERO, Vector3(1.12, 1.0, .88))
	Mo.add(stake, Mo.box(.1, .09, .1), bone, Vector3(.065, 1.955, 0))
	for e in [-1, 1]:
		Mo.add(stake, Mo.ball(.03, 8), hole, Vector3(.107, 2.05, .042 * e))
	var on := []
	for i in 13:
		var p := _ring(rng, CLEAR - 1.5, CLEAR + 3.0, .6)
		on.append(Transform3D(Basis(Vector3.UP, atan2(p.z, -p.x) + rng.randf_range(-.4, .4)) * Basis(Vector3.BACK, rng.randf_range(-.16, .16)), p))
	_crowd(stake, on)


## a tree without a single needle, split again and again
func _bare(sd: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + sd
	_limb(st, rng, Vector3(0, -.2, 0), Vector3(rng.randf_range(-.12, .12), 1, rng.randf_range(-.12, .12)), 2.4, .24, 0)
	st.generate_normals()
	return st.commit()


func _limb(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, d: Vector3, l: float, r: float, deep: int) -> void:
	for part in 3: # crooked: three pieces, each a bit off
		d = (d + Vector3(rng.randf() - .5, (rng.randf() - .4) * .6, rng.randf() - .5) * .42).normalized()
		var q := p + d * l / 3.0
		var r2 := r * .8
		var x := d.cross(Vector3.RIGHT if absf(d.x) < .8 else Vector3.UP).normalized()
		var z := x.cross(d)
		for i in 6:
			var a := i * TAU / 6.0
			var b := (i + 1) * TAU / 6.0
			var u := x * cos(a) + z * sin(a)
			var w := x * cos(b) + z * sin(b)
			for v in [p + u * r, q + u * r2, p + w * r, p + w * r, q + u * r2, q + w * r2]:
				st.add_vertex(v)
		p = q
		r = r2
		if deep < 4 and (deep > 0 or part > 0):
			var side := d.rotated(x.rotated(d, rng.randf() * TAU), rng.randf_range(.6, 1.15))
			_limb(st, rng, p, side, l * rng.randf_range(.5, .72), r * .62, deep + 1)
	if deep < 4:
		_limb(st, rng, p, d, l * .74, r, deep + 1)


## crows circling over the clearing. The graphics card moves them
func _crows() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in [-1.0, 1.0]:
		for v in [Vector3(-.12, 0, 0), Vector3(.13, 0, 0), Vector3(.04, 0, .3 * e), Vector3(-.12, 0, 0), Vector3(.04, 0, .3 * e), Vector3(-.16, 0, .55 * e)]:
			st.add_vertex(v)
	for v in [Vector3(.27, 0, 0), Vector3(-.05, .03, .05), Vector3(-.05, .03, -.05), Vector3(-.05, .03, .05), Vector3(-.36, 0, .07), Vector3(-.36, 0, -.07), Vector3(-.05, .03, .05), Vector3(-.36, 0, -.07), Vector3(-.05, .03, -.05)]:
		st.add_vertex(v)
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
void vertex() {
	float i = float(INSTANCE_ID);
	float r = 11.0 + fract(i * .618) * 17.0;
	float a = TIME * (.42 - r * .008) + i * 2.4;
	float beat = sin(TIME * 7.0 + i * 1.7) * smoothstep(-.2, .5, sin(TIME * .5 + i * 2.1));
	vec3 v = VERTEX * 1.5;
	v.y += abs(v.z) * (.25 + beat * .7);
	v.y += v.z * .45;
	vec3 f = vec3(-sin(a), 0.0, cos(a));
	vec3 o = vec3(cos(a), 0.0, sin(a));
	vec3 w = o * r + vec3(4.0, 15.0 + fract(i * .37) * 13.0 + sin(TIME * .3 + i) * 1.5, -6.0) + f * v.x + vec3(0.0, v.y, 0.0) + o * v.z;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() { ALBEDO = vec3(.006, .006, .008); }"""
	var m := ShaderMaterial.new()
	m.shader = s
	var at := []
	for i in 13:
		at.append(Transform3D.IDENTITY)
	_many(st.commit(), m, at, false, _props)
	_props.get_child(-1).custom_aabb = AABB(Vector3(-40, 0, -40), Vector3(80, 40, 80))


## a broken keep on a crag, far behind the trees
func _keep() -> void:
	var k := Node3D.new()
	k.position = Vector3(62, -6, -112)
	_props.add_child(k)
	var m := far
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	Mo.add(k, Mo.loft([[0, 46, 40, 0], [16, 34, 29, 1], [34, 21, 19, -1], [47, 15, 13, 1], [53, 11, 10, 0]], 9, 9), m)
	for t in [[0, 0, 7.0, 46.0], [-12, 5, 4.2, 27.0], [11, -3, 4.8, 33.0], [5, 9, 3.4, 19.0]]:
		Mo.add(k, Mo.cyl(t[2] * .84, t[2], t[3], 10), m, Vector3(t[0], 44 + t[3] * .5, t[1]))
		Mo.add(k, Mo.cyl(t[2] * 1.04, t[2] * .9, 3.0, 10), m, Vector3(t[0], 44 + t[3], t[1]))
		# broken battlements
		for i in 9:
			var a: float = i * TAU / 9.0
			if (i * 7 + int(t[3])) % 4 > 0:
				Mo.add(k, Mo.box(1.5, 2.0 + (i * 5 % 4) * .9, 1.5), m, Vector3(t[0] + cos(a) * t[2] * .9, 46 + t[3], t[1] + sin(a) * t[2] * .9), Vector3(0, -a, 0))
	Mo.add(k, Mo.box(26, 13, 3), m, Vector3(-1, 50, 2))
	for c in k.get_children():
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## shows or hides all of that. Dead trees you cannot see, you cannot bump into either
func scenery(on: bool) -> void:
	_props.visible = on
	trunks.resize(_alive)
	if on:
		trunks.append_array(_dead)


## wet and white: 0 to 1, what lies on the ground
func weather(wet: float, white: float, wind: float, t: float) -> void:
	_ground.set_shader_parameter("wet", wet)
	_ground.set_shader_parameter("white", white)
	_ground.set_shader_parameter("t", t)
	for m in _leaves:
		m.set_shader_parameter("wind", wind)
		m.set_shader_parameter("white", white)


## keeps something with radius r out of the trees and inside the world
func solid(p: Vector3, r: float) -> Vector3:
	for t in around(p):
		var d := Vector2(p.x - t.x, p.z - t.y)
		var l := d.length()
		if l < t.z + r and l > .001:
			d *= (t.z + r) / l
			p.x = t.x + d.x
			p.z = t.y + d.y
	var o := Vector2(p.x, p.z)
	if o.length() > limit():
		o = o.limit_length(limit())
		p.x = o.x
		p.z = o.y
	return p


## every tree near this spot: x, z, radius
func around(_p: Vector3) -> Array:
	return trunks


func limit() -> float:
	return EDGE
