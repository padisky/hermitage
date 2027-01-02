extends Node3D
## How fire looks: tongues of flame, embers, smoke, the light they throw, black wood that still glows in its cracks, and burnt skin.
## Flames and smoke are two rings of small pictures that the graphics card moves by itself. Here they are only born.

const FLAMES := 900
const SMOKE := 260
const LIGHTS := 6
const MOST := 49 ## spots on one piece that are drawn

var fire
var _fl := MultiMesh.new()
var _sm := MultiMesh.new()
var _fl_m := ShaderMaterial.new()
var _sm_m := ShaderMaterial.new()
var _n: ImageTexture
var _char: Shader
var _skin: Shader
var _fi := 0
var _si := 0
var _now := 0.0
var _lights: Array[OmniLight3D] = []
var _aims: Array = [] ## what each light is going to: [where, how bright]
var _light_t := 0.0
var _skins := [] ## shaders that need to know the time
var _due := 0.0
var _shown: Array[Node3D] = []
var _last := 0.0 ## when something was born: without fire nothing is drawn


func _ready() -> void:
	var f := FastNoiseLite.new()
	f.seed = 21
	f.frequency = .035
	f.fractal_octaves = 3
	var im := f.get_seamless_image(128, 128, false, false, .3, true)
	im.generate_mipmaps()
	_n = ImageTexture.create_from_image(im)
	_fl_m.shader = _shader(FLAME)
	_sm_m.shader = _shader(SMOKES)
	_char = _shader(CHAR)
	_skin = _shader(BURNT)
	_make(_sm, _sm_m, SMOKE)
	_make(_fl, _fl_m, FLAMES)
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, .45, .15)
		l.omni_range = 11.0
		l.omni_attenuation = 1.2
		l.shadow_enabled = i < 2
		l.light_volumetric_fog_energy = 1.1
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		_lights.append(l)
		_aims.append([Vector3.ZERO, 0.0])
	clear()


func _shader(code: String) -> Shader:
	var s := Shader.new()
	s.code = code
	return s


func _make(mm: MultiMesh, mat: ShaderMaterial, n: int) -> void:
	mat.set_shader_parameter("n", _n)
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.material = mat
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-300, -20, -300), Vector3(600, 90, 600))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_shown.append(mi)


## one of each, drawn once while the game loads
func warm() -> Node3D:
	var g := Node3D.new()
	var k := 0
	for s in [_char, _skin]:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.material_override = StandardMaterial3D.new()
		var o := ShaderMaterial.new()
		o.shader = s
		m.material_overlay = o
		m.position.x = k
		k += 1
		g.add_child(m)
	return g


func clear() -> void:
	var none := Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -50, 0))
	for i in FLAMES:
		_fl.set_instance_transform(i, none)
	for i in SMOKE:
		_sm.set_instance_transform(i, none)
	_skins.clear()
	for i in _lights.size():
		_aims[i] = [Vector3.ZERO, 0.0]
		_lights[i].light_energy = 0.0
		_lights[i].visible = false


# ---------------------------------------------------------------- what is born

## data: when, a number of its own, 0 flame or 1 ember, how long it lives
## v: how fast the burning thing moves, the flame is dragged along
func flame(at: Vector3, r: float, life: float, v := Vector3.ZERO) -> void:
	_fl.set_instance_transform(_fi, Transform3D(Basis(Vector3(r, 0, 0), v, Vector3(0, 0, 1)), at))
	_fl.set_instance_custom_data(_fi, Color(_now, randf(), 0, life))
	_fi = (_fi + 1) % FLAMES
	_last = _now


func ember(at: Vector3) -> void:
	_fl.set_instance_transform(_fi, Transform3D(Basis(Vector3(randf_range(.007, .016), 0, 0), Vector3.ZERO, Vector3(0, 0, 1)), at))
	_fl.set_instance_custom_data(_fi, Color(_now, randf(), 1, randf_range(.8, 2.4)))
	_fi = (_fi + 1) % FLAMES
	_last = _now


func smoke(at: Vector3, r: float) -> void:
	_sm.set_instance_transform(_si, Transform3D(Basis.from_scale(Vector3.ONE * r), at))
	_sm.set_instance_custom_data(_si, Color(_now, randf(), 0, randf_range(3.6, 6.0)))
	_si = (_si + 1) % SMOKE
	_last = _now


func burst(at: Vector3, n: int) -> void:
	for i in n:
		ember(at + Vector3(randf() - .5, randf() - .5, randf() - .5) * .25)


func _process(dt: float) -> void:
	_now += dt
	_fl_m.set_shader_parameter("now", _now)
	_sm_m.set_shader_parameter("now", _now)
	for x in _shown:
		x.visible = _now - _last < 7.0
	if not fire or fire.g.mode != "play":
		return
	_fl_m.set_shader_parameter("wind", fire.gusts)
	_sm_m.set_shader_parameter("wind", fire.gusts)
	var cam: Vector3 = fire.g.cam.global_position
	var all: Array = fire.burning
	# each spot sends up a few tongues a second. With very many spots there are fewer from each
	var few := minf(1.0, 150.0 / maxf(1.0, all.size()))
	var thin := minf(1.0, 60.0 / maxf(1.0, all.size()))
	for s in all:
		var at: Vector3 = s.now()
		var far := at.distance_squared_to(cam)
		if far > 8100.0:
			continue
		var b: float = s.burn
		var spread: float = .2 if s.t.b.bl < .8 and not s.t.b.sub else .34
		if randf() < dt * (3.0 + 4.5 * b) * few:
			var o := Vector3(randf() - .5, randf() * .3, randf() - .5) * spread * 1.6
			if s.t.b.ca.size() > 0 and s.t.l.p.k != "gear": # along the beam, not beside it
				o = s.body().q * (Vector3.BACK if s.t.l.p.k == "axle" else Vector3.RIGHT) * (randf() - .5) * .6 + Vector3(randf() - .5, .3, randf() - .5) * s.r * 2.0
			elif s.t.b.bo.size() > 0: # out of its faces, or it would burn unseen inside the wood
				var h: Vector3 = s.t.b.bh[0]
				var ax := 2 if s.t.l.p.k == "wall" else 1 if s.t.l.p.k == "platform" else h.min_axis_index()
				o = Vector3(randf() - .5, randf() - .5, randf() - .5) * .8
				o[ax] = (h[ax] + .05) * (1.0 if randf() < .5 else -1.0)
				o = s.body().q * o
			flame(at + o, (.1 + .24 * b) * randf_range(.7, 1.25), randf_range(.4, .85), s.t.b.v)
		if randf() < dt * .8 * b * few:
			ember(at)
		if randf() < dt * (.25 + .5 * b) * thin:
			smoke(at + Vector3(0, .5 + .3 * b, 0), randf_range(.4, .75))
	for x in fire.lit_torches():
		if randf() < dt * 22.0:
			flame(x[0] + Vector3(randf() - .5, randf() - .5, randf() - .5) * .05, randf_range(.07, .13), randf_range(.25, .5), x[1].root.v if x[1] else x[3].v)
		if randf() < dt * 1.5:
			ember(x[0])
	for f in fire.everyone():
		for n in f.flames:
			var p = f.P[n]
			if p.node and randf() < dt * 13.0:
				var k: float = f.C.size
				var a := randf() * TAU
				flame(p.node.global_position + Vector3(cos(a) * .15, randf() * .3 - .18, sin(a) * .15) * k, randf_range(.09, .17) * k, randf_range(.22, .42), p.b.v if f.rag and p.b else f.root.v)
			if randf() < dt * .22:
				smoke(f.P[n].tf.origin + Vector3(0, .4, 0), .3)
	_light(dt, cam)
	_due -= dt
	if _due <= 0.0:
		_due = .05
		for i in range(_skins.size() - 1, -1, -1):
			if _skins[i][0].gone:
				_skins.remove_at(i)
			else:
				_skins[i][1].set_shader_parameter("now", _now)


## the strongest fires near you really light the place
func _light(dt: float, cam: Vector3) -> void:
	_light_t -= dt
	if _light_t <= 0.0:
		_light_t = .2
		var at := []
		for s in fire.burning:
			at.append([s.w, s.burn])
		for x in fire.lit_torches():
			at.append([x[0], 1.6])
		for f in fire.everyone():
			if not f.flames.is_empty():
				at.append([f.P.chest.tf.origin, .5 + .2 * f.flames.size()])
		# heaps of fire within a few steps count as one
		var heaps := []
		for a in at:
			var own = null
			for h in heaps:
				if h[0].distance_squared_to(a[0]) < 7.0:
					own = h
					break
			if own:
				own[2] += a[0] * a[1]
				own[1] += a[1]
			elif heaps.size() < 40:
				heaps.append([a[0], a[1], a[0] * a[1]])
		heaps.sort_custom(func(a, b): return a[1] / (30.0 + a[0].distance_squared_to(cam)) > b[1] / (30.0 + b[0].distance_squared_to(cam)))
		heaps = heaps.slice(0, LIGHTS)
		# each light stays with the fire it had
		for i in LIGHTS:
			_aims[i][1] = 0.0
		var open := range(LIGHTS)
		for h in heaps:
			var mid: Vector3 = h[2] / h[1] + Vector3(0, .45, 0)
			var best: int = open[0]
			for i in open:
				if _lights[i].visible and (not _lights[best].visible or _lights[i].position.distance_squared_to(mid) < _lights[best].position.distance_squared_to(mid)):
					best = i
			if _lights[best].visible and _lights[best].position.distance_to(mid) > 5.0:
				for i in open:
					if not _lights[i].visible:
						best = i
						break
			open.erase(best)
			_aims[best] = [mid, .7 + 1.15 * sqrt(h[1])]
			if not _lights[best].visible:
				_lights[best].position = mid
	for i in LIGHTS:
		var l := _lights[i]
		var to: float = _aims[i][1]
		if to > 0.0:
			l.position = l.position.lerp(_aims[i][0], minf(1.0, dt * 9.0))
			var t := _now * 9.0 + i * 3.7
			to *= 1.0 + .13 * sin(t) + .1 * sin(t * 2.3 + 1.0) + .07 * sin(t * 4.1)
			l.omni_range = 7.0 + minf(8.0, to * .9)
		l.light_energy = lerpf(l.light_energy, minf(to, 6.5), minf(1.0, dt * 8.0))
		l.visible = l.light_energy > .03


# ---------------------------------------------------------------- black wood

func skin(t) -> void:
	if not t.skins.is_empty() or not t.l.node:
		return
	var inv: Transform3D = t.l.node.transform.affine_inverse()
	for m in t.l.node.find_children("*", "MeshInstance3D", true, false):
		if m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var mt := ShaderMaterial.new()
		mt.shader = _char
		mt.set_shader_parameter("n", _n)
		var to := Transform3D.IDENTITY
		var x: Node = m
		while x != t.l.node:
			to = x.transform * to
			x = x.get_parent()
		mt.set_shader_parameter("to", Projection(to))
		mt.set_shader_parameter("bends", m.mesh is ArrayMesh and m.mesh.get_surface_count() > 0 and m.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0 != 0)
		m.material_overlay = mt
		t.skins.append(mt)
		_skins.append([t, mt])
	char_(t)


## its picture was made anew
func again(t) -> void:
	_skins = _skins.filter(func(x): return x[0] != t)
	t.skins.clear()
	skin(t)


func char_(t) -> void:
	if t.skins.is_empty():
		return
	var at := PackedVector3Array()
	var n: int = mini(MOST, t.spots.size())
	at.resize(MOST)
	var gone := PackedFloat32Array()
	gone.resize(MOST)
	var glow := PackedFloat32Array()
	glow.resize(MOST)
	for i in n:
		var s = t.spots[i]
		at[i] = s.l
		gone[i] = clampf((1.0 - s.left) * 2.6 + (.3 if s.on else 0.0), 0.0, 1.0)
		glow[i] = s.burn
	for m in t.skins:
		m.set_shader_parameter("s", at)
		m.set_shader_parameter("cc", gone)
		m.set_shader_parameter("b", glow)
		m.set_shader_parameter("many", n)
		m.set_shader_parameter("now", _now)


# ---------------------------------------------------------------- burnt skin

## x: seconds in the fire
func scorch(f, p, x: float) -> void:
	if not p.node:
		return
	var much := clampf(x / 9.0, 0.0, 1.0)
	var m = p.node.get_meta("burnt") if p.node.has_meta("burnt") else null
	if m and much - m.get_meta("was", 0.0) < .03:
		return
	if much < .03:
		return
	if not m:
		m = ShaderMaterial.new()
		m.shader = _skin
		m.set_shader_parameter("n", _n)
		m.set_shader_parameter("sd", randf())
		p.node.set_meta("burnt", m)
	for q in p.node.find_children("*", "MeshInstance3D", true, false):
		if not q.material_overlay and not q.has_meta("bone") and not (f.arm_node and f.arm_node.is_ancestor_of(q)):
			q.material_overlay = m
	m.set_meta("was", much)
	m.set_shader_parameter("much", much)


# ---------------------------------------------------------------- shaders

const FLAME := """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D n : filter_linear, repeat_enable;
uniform float now = 0.0;
uniform vec3 wind = vec3(0.0);
varying flat vec4 d;
varying flat float age;
void vertex() {
	d = INSTANCE_CUSTOM;
	age = clamp((now - d.x) / max(d.w, .01), 0.0, 1.0);
	float r = length(MODEL_MATRIX[0].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	float t = age * d.w;
	vec3 v;
	if (d.z < .5) { // a tongue: it licks upwards and gets thinner
		at += vec3(0.0, t * (.5 + r * 3.0), 0.0) + wind * t * t * 1.6 + MODEL_MATRIX[1].xyz * t * (1.0 - .45 * age);
		float w = r * (.75 + .5 * sin(3.14 * min(1.0, age * 1.3)));
		float h = r * (1.5 + 1.1 * age);
		v = vec3(VERTEX.x * w, (VERTEX.y + .75) * h, 0.0);
		v.x += (VERTEX.y + 1.0) * r * .25 * sin(d.y * 40.0 + now * 9.0);
	} else { // an ember dances away
		at += vec3(sin(d.y * 50.0 + t * 5.0) * .25 * t, t * (1.1 + d.y * 1.5), cos(d.y * 91.0 + t * 4.0) * .25 * t) + wind * t * 1.3;
		v = vec3(VERTEX.xy * r, 0.0);
	}
	vec3 c = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// it stands upright and turns to you only round its own axis
	vec3 up = normalize((VIEW_MATRIX * vec4(normalize(vec3(0.0, 1.0, 0.0) + wind * .25), 0.0)).xyz);
	vec3 side = normalize(cross(up, normalize(-c)));
	VERTEX = c + (d.z < .5 ? side * v.x + up * v.y : v);
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	if (age >= 1.0) discard;
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	if (d.z > .5) {
		float k = max(0.0, 1.0 - length(p));
		ALBEDO = mix(vec3(6.0, 2.4, .5), vec3(2.0, .25, .02), age) * (1.0 - age * age);
		ALPHA = smoothstep(0.0, .5, k);
	} else {
		float y = p.y * .5 + .5;
		float a = texture(n, vec2(p.x * .22 + d.y * 7.0, y * .3 - now * .55 + d.y * 3.0)).r;
		float b = texture(n, vec2(p.x * .55 + d.y * 3.0, y * .6 - now * 1.1)).r;
		float e = (a * .65 + b * .35 - .5);
		float wide = mix(.85, .08, pow(y, .85)) * smoothstep(0.0, .16, y);
		float h = wide - abs(p.x + e * y * 1.3) - e * .9 * y - age * .3;
		float k = smoothstep(0.0, .42, h);
		float hot = k * (1.15 - y * .7) * (1.0 - age * .75);
		vec3 c = mix(vec3(.5, .035, .004), vec3(1.5, .34, .035), smoothstep(.05, .45, hot));
		c = mix(c, vec3(2.3, 1.15, .32), smoothstep(.5, 1.0, hot));
		ALBEDO = c;
		ALPHA = k * smoothstep(0.0, .1, age) * (1.0 - age * age) * .62;
	}
}"""

const SMOKES := """shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D n : filter_linear, repeat_enable;
uniform float now = 0.0;
uniform vec3 wind = vec3(0.0);
varying flat vec4 d;
varying flat float age;
varying flat float turn;
void vertex() {
	d = INSTANCE_CUSTOM;
	age = clamp((now - d.x) / max(d.w, .01), 0.0, 1.0);
	float t = age * d.w;
	float r = length(MODEL_MATRIX[0].xyz) * (.5 + 2.6 * sqrt(age));
	turn = d.y * 6.28 + t * (d.y - .5) * .7;
	vec3 at = MODEL_MATRIX[3].xyz + vec3(sin(d.y * 31.0 + t) * .2, t * (1.7 - age * .6), cos(d.y * 17.0 + t) * .2) + wind * t * (.5 + age);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.xy * r, 0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, .6));
}
void fragment() {
	if (age >= 1.0) discard;
	vec2 p = UV * 2.0 - 1.0;
	float l = length(p);
	p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float a = texture(n, p * .23 + d.y * 5.0).r;
	float b = texture(n, p * .7 + d.y * 9.0 + now * .03).r;
	float h = 1.0 - l - (a * .7 + b * .4 - .5) * .9;
	ALBEDO = mix(vec3(.022, .019, .017), vec3(.06, .058, .056), age);
	ALPHA = smoothstep(0.0, .75, h) * smoothstep(0.0, .08, age) * pow(1.0 - age, 1.3) * .6;
	ROUGHNESS = 1.0;
}"""

const CHAR := """shader_type spatial;
render_mode depth_draw_never, specular_disabled;
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
uniform mat4 to = mat4(1.0);
uniform bool bends = false; // where it was while the wood was straight
uniform vec3 s[49];
uniform float cc[49];
uniform float b[49];
uniform int many = 0;
varying vec3 l;
varying vec3 m;
void vertex() {
	l = (to * vec4(bends ? CUSTOM0.xyz : VERTEX, 1.0)).xyz;
	m = abs((to * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float w = 0.0;
	float c = 0.0;
	float g = 0.0;
	for (int i = 0; i < many; i++) {
		vec3 q = l - s[i];
		float k = dot(q, q) + .02;
		k = 1.0 / (k * k);
		w += k;
		c += k * cc[i];
		g += k * b[i];
	}
	c /= max(w, .0001);
	g /= max(w, .0001);
	vec2 u = m.x > m.y && m.x > m.z ? l.zy : (m.y > m.z ? l.xz : l.xy);
	float a = texture(n, u * .31).r;
	float f = textureLod(n, u * vec2(.85, .5) + .37, 3.0).r;
	// burnt wood breaks up into scales: lines where two noises cross the middle
	float line = min(abs(f - .5), abs(textureLod(n, u * vec2(1.05, .7) + .11, 3.0).r - .5) * 1.3);
	float crack = 1.0 - smoothstep(.0, .022, line);
	float black = smoothstep(.0, .35, c * 1.35 - a * .5);
	float beat = .6 + .4 * sin(now * 2.3 + a * 21.0) * sin(now * 1.1 + f * 13.0);
	float glow = crack * smoothstep(.15, .7, c) * g * beat;
	ALBEDO = mix(vec3(.02, .013, .009), vec3(.006, .0055, .005), smoothstep(.3, .9, c)) + vec3(.05) * smoothstep(.62, .8, f) * smoothstep(.8, 1.0, c) * .5;
	EMISSION = vec3(1.5, .2, .015) * glow + vec3(.13, .011, .001) * black * g * smoothstep(.5, .7, f) * beat;
	ROUGHNESS = 1.0;
	ALPHA = clamp(black * .97, 0.0, 1.0);
}"""

const BURNT := """shader_type spatial;
render_mode depth_draw_never;
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
uniform float much = 0.0;
uniform float sd = 0.0;
varying vec3 l;
void vertex() { l = VERTEX; }
void fragment() {
	float a = texture(n, l.xy * 1.9 + l.z * 1.3 + sd).r * .6 + texture(n, l.zy * 4.7 - l.x * 2.1 + sd * 3.0).r * .4;
	float f = texture(n, l.xy * 7.0 + l.zx * 5.0 + sd).r;
	float red = smoothstep(.72 - much * 2.6, .9 - much * 2.2, a); // blisters first, in patches
	float black = smoothstep(.95 - much * 1.15, 1.02 - much * 1.0, a + .12);
	float crack = (1.0 - smoothstep(0.0, .06, abs(f - .5))) * black;
	vec3 c = mix(vec3(.075, .013, .009), vec3(.04, .004, .003), smoothstep(.4, .6, f));
	c = mix(c, vec3(.009, .007, .006), black);
	ALBEDO = mix(c, vec3(.06, .004, .003), crack * .7);
	ROUGHNESS = mix(.6, mix(.9, .45, crack), black);
	SPECULAR = .2;
	ALPHA = max(red * .8, black * .97);
}"""
