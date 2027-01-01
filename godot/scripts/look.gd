extends Node3D
## How the world looks and what the weather does: light, sky, mist, rain, the pixels on the screen.
## Nothing in here changes a fight or a machine. Every part can be switched off in the panel "Look".

const Ui := preload("res://scripts/ui.gd")
const Mo := preload("res://scripts/models.gd")
const FILE := "user://look.cfg"

## the light of each hour. sun: height and direction, in radians
const HOURS := {
	"Bright day": {
		sun = [-.85, 2.2], sun_c = Color(1.0, .95, .85), sun_e = 2.5, top = Color(.1, .23, .46), low = Color(.55, .67, .78), glow = Color(1.0, .95, .82),
		amb = Color(.6, .7, .85), amb_e = 1.25, fog = Color(.5, .59, .66), drain = .0, contrast = 1.05, disc = 1.0, haze = .4,
	},
	"Grey day": {
		sun = [-.75, 2.2], sun_c = Color(.86, .87, .86), sun_e = 1.05, top = Color(.2, .225, .25), low = Color(.47, .48, .46), glow = Color(.7, .69, .64),
		amb = Color(.5, .56, .62), amb_e = 1.1, fog = Color(.36, .38, .375), drain = .5, contrast = 1.3, disc = 0.0, haze = 1.0,
	},
	"Dusk": {
		sun = [-.24, 2.45], sun_c = Color(1.0, .66, .42), sun_e = 2.3, top = Color(.1, .11, .135), low = Color(.4, .3, .23), glow = Color(1.0, .55, .26),
		amb = Color(.42, .47, .58), amb_e = 1.45, fog = Color(.25, .205, .18), drain = .4, contrast = 1.2, disc = 1.0, haze = 1.0,
	},
	"Night": {
		sun = [-.7, 2.7], sun_c = Color(.5, .64, .9), sun_e = .5, top = Color(.012, .016, .028), low = Color(.055, .07, .1), glow = Color(.2, .27, .4),
		amb = Color(.27, .35, .52), amb_e = .7, fog = Color(.035, .046, .068), drain = .4, contrast = 1.15, disc = 1.0, haze = 1.0,
	},
	"Eclipse": {
		sun = [-.5, 2.5], sun_c = Color(1.0, .3, .2), sun_e = 1.6, top = Color(.05, .004, .006), low = Color(.42, .045, .025), glow = Color(1.0, .16, .05),
		amb = Color(.5, .32, .34), amb_e = 1.0, fog = Color(.2, .045, .036), drain = .25, contrast = 1.2, disc = 2.0, haze = 1.0,
	},
}
## the same hours in the grimy look of the browser version: flat light, a flat sky, and a dull haze that swallows what is far away
## up: light that falls straight down and throws no shadow
const GRIM := {
	"Bright day": {
		sun = [-.9, -.733], sun_c = Color(1.0, .92, .79), sun_e = 1.5, top = Color(.37, .37, .35), low = Color(.42, .41, .37), glow = Color(.6, .56, .46),
		amb = Color(.95, .94, 1.0), amb_e = .13, up = .2, fog = Color(.42, .41, .37), drain = .0, contrast = 1.0, disc = 0.0, haze = 1.0,
	},
	"Grey day": {
		sun = [-.9, -.733], sun_c = Color(1.0, .91, .77), sun_e = 1.4, top = Color(.335, .323, .286), low = Color(.355, .343, .303), glow = Color(.5, .45, .36),
		amb = Color(.95, .94, 1.0), amb_e = .13, up = .22, fog = Color(.349, .337, .298), drain = .0, contrast = 1.0, disc = 0.0, haze = 1.0,
	},
	"Dusk": {
		sun = [-.42, -.733], sun_c = Color(1.0, .68, .42), sun_e = 1.25, top = Color(.17, .155, .15), low = Color(.31, .235, .175), glow = Color(.8, .42, .2),
		amb = Color(.88, .9, 1.0), amb_e = .1, up = .11, fog = Color(.29, .225, .17), drain = .0, contrast = 1.0, disc = 0.0, haze = 1.0,
	},
	"Night": {
		sun = [-.8, -.733], sun_c = Color(.62, .74, .95), sun_e = .2, top = Color(.06, .07, .09), low = Color(.11, .125, .15), glow = Color(.2, .25, .34),
		amb = Color(.7, .82, 1.0), amb_e = .035, up = .03, fog = Color(.1, .115, .14), drain = .0, contrast = 1.0, disc = 0.0, haze = 1.0,
	},
	"Eclipse": {
		sun = [-.5, -.733], sun_c = Color(1.0, .36, .24), sun_e = .9, top = Color(.12, .03, .03), low = Color(.3, .07, .05), glow = Color(1.0, .16, .05),
		amb = Color(1.0, .7, .7), amb_e = .07, up = .06, fog = Color(.26, .065, .05), drain = .0, contrast = 1.0, disc = 2.0, haze = 1.0,
	},
}
## what the weather adds. dim: how much sun is left. wet, white: what lies on the ground
const SKIES := {
	"Clear": {cover = .04, dim = 1.0, thick = .006, mist = 0.0, wind = .4, rain = 0.0, snow = 0.0, ash = 0.0, wet = 0.0, white = 0.0},
	"Still": {cover = .35, dim = 1.0, thick = .009, mist = .25, wind = .5, rain = 0.0, snow = 0.0, ash = 0.0, wet = .15, white = 0.0},
	"Mist": {cover = .75, dim = .5, thick = .024, mist = 1.0, wind = .3, rain = 0.0, snow = 0.0, ash = 0.0, wet = .4, white = 0.0},
	"Rain": {cover = .9, dim = .4, thick = .017, mist = .4, wind = 1.2, rain = .6, snow = 0.0, ash = 0.0, wet = 1.0, white = 0.0},
	"Storm": {cover = 1.0, dim = .22, thick = .021, mist = .3, wind = 2.4, rain = 1.0, snow = 0.0, ash = 0.0, wet = 1.0, white = 0.0},
	"Snow": {cover = .85, dim = .55, thick = .02, mist = .3, wind = .7, rain = 0.0, snow = 1.0, ash = 0.0, wet = .2, white = 1.0},
	"Ash": {cover = .8, dim = .55, thick = .018, mist = .5, wind = .6, rain = 0.0, snow = 0.0, ash = 1.0, wet = 0.0, white = .22},
}
const TURNS := ["Still", "Clear", "Mist", "Rain", "Storm", "Rain", "Mist", "Ash", "Still", "Mist", "Snow"]
const FIRE := Vector3(-9, 0, 3.5)

## what you can set. The names are also those in the file
var set_ := {
	pixels = 2, hour = "Dusk", sky = "Changes by itself", bright = 1.0, shafts = true, outline = true, hatch = true, drain = true, lens = true,
	bloom = true, flashes = true, fire = true, lamp = true, scenery = true, strike = true, sound = .6, grim = false,
}
## the grimy look starts with these. Each of the two looks remembers its own settings
const GRIM_SET := {grim = true, hour = "Grey day", sky = "Still", bright = 1.0, shafts = false, outline = true, hatch = false, drain = false, lens = true, bloom = false, pixels = 2}
var other := {} ## the settings of the look that is not on the screen
signal swapped
var g
var now := {} ## what is on the screen at this moment, sliding towards what it should be
var ink := 0.0 ## a deadly blow turns the picture to ink for a blink

var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var _up := DirectionalLight3D.new()
var _sky := ShaderMaterial.new()
var _post := ShaderMaterial.new()
var _edge := ShaderMaterial.new()
var _edges := MeshInstance3D.new()
var _mist := FogVolume.new()
var _mist_m := ShaderMaterial.new()
var _falls := {} ## rain, drops, snow, ash: the particles
var _fire_light := OmniLight3D.new()
var _camp := Node3D.new()
var _fire2 := Node3D.new() ## a second fire, where there is one
var _light2 := OmniLight3D.new()
var _fires := [FIRE]
var _lamp := OmniLight3D.new()
var _bolt := MeshInstance3D.new()
var _flash := 0.0
var _next_bolt := 6.0
var _thunder: Array = [] ## [seconds left, how near]
var _t := 0.0
var _turn := 0
var _turn_t := 0.0
var _caw := 20.0
var _loops := {}
var _rough := -1.0
var _calm := 0.0


func _ready() -> void:
	other = set_.duplicate()
	set_.merge(GRIM_SET, true)
	if g.keys_on:
		_load()
	_light()
	_screen()
	_weather()
	_campfire(_camp, _fire_light)
	_campfire(_fire2, _light2)
	_camp.position = FIRE
	_fire2.visible = false
	add_child(_lamp)
	_lamp.light_color = Color(1.0, .62, .3)
	_lamp.omni_range = 11.0
	_lamp.omni_attenuation = 1.3
	_lamp.shadow_enabled = true
	_lamp.light_volumetric_fog_energy = .5
	for k in ["wind", "rainloop", "fireloop", "blaze"]:
		_loops[k] = g.sfx.loop(k)
	_turn = 0
	changed(true)


# ---------------------------------------------------------------- settings

func _load() -> void:
	var c := ConfigFile.new()
	if c.load(FILE) != OK:
		return
	for l in [["look", other], ["grim", set_]]:
		var s: Dictionary = l[1]
		for k in s:
			var v = c.get_value(l[0], k, s[k])
			if typeof(v) == typeof(s[k]) and k != "grim":
				s[k] = v
		if not HOURS.has(s.hour):
			s.hour = "Dusk"
		if not SKIES.has(s.sky):
			s.sky = "Changes by itself"
	var was := int(c.get_value("look", "version", 1))
	if was < 2: # saved before finer pixels became the normal thing
		other.pixels = 2
	if was < 3: # saved before there were two looks
		for k in ["sound", "strike", "flashes", "fire", "lamp"]:
			set_[k] = other[k]
	elif not c.get_value("look", "use_grim", true):
		use(false)


func put(k: String, v) -> void:
	set_[k] = v
	if k == "hour":
		later = ""
	changed(false)
	_save()


func _save() -> void:
	if not g.keys_on:
		return
	var c := ConfigFile.new()
	for s in [set_, other]:
		for n in s:
			c.set_value("grim" if s.grim else "look", n, s[n])
	c.set_value("look", "version", 3)
	c.set_value("look", "use_grim", set_.grim)
	c.save(FILE)


## the grimy look or the clean one. Loading and the tests call it too
func use(grim: bool) -> void:
	if set_.grim == grim:
		return
	var s := set_
	set_ = other
	other = s


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F1:
		swap()


func swap() -> void:
	use(not set_.grim)
	changed(true)
	_save()
	swapped.emit()
	g.hud.tip("The grimy look" if set_.grim else "The clean look")


## the box of switches. The build panel and the play panel each show one
func panel() -> VBoxContainer:
	var v := VBoxContainer.new()
	var fill := func():
		if not v.is_visible_in_tree():
			return
		for c in v.get_children():
			v.remove_child(c)
			c.queue_free()
		var say := func(t: String, k: String): v.add_child(Ui.check(t, set_[k], func(on): put(k, on)))
		v.add_child(Ui.head("Look"))
		v.add_child(Ui.check("Grimy look (F1)", set_.grim, func(_on): swap()))
		v.add_child(Ui.slider("Pixel size", [1, 8, 1], set_.pixels, func(x): return "off" if x < 2 else "%d" % int(x), func(x): put("pixels", int(x))))
		v.add_child(Ui.slider("Brightness", [.5, 2.5, .05], set_.bright, func(x): return "%d%%" % int(x * 100), func(x): put("bright", x)))
		var h: Array = HOURS.keys()
		var w: Array = ["Changes by itself"] + SKIES.keys()
		v.add_child(Ui.pick("Light", h, h.find(set_.hour), func(i): put("hour", h[i])))
		v.add_child(Ui.pick("Weather", w.map(func(x): return "Changing" if x.length() > 9 else x), w.find(set_.sky), func(i): put("sky", w[i])))
		v.add_child(Ui.slider("Weather sound", [0.0, 1.0, .05], set_.sound, func(x): return "%d%%" % int(x * 100), func(x): put("sound", x)))
		say.call("Creeping mist and light shafts", "shafts")
		say.call("Lightning flashes", "flashes")
		say.call("Campfire", "fire")
		say.call("Lantern when it is dark (L)", "lamp")
		if g.land.SIGNS:
			say.call("Graves, dead trees, crows", "scenery")
		say.call("Black outlines", "outline")
		say.call("Pen strokes in the shadows", "hatch")
		say.call("Ink flash on a terrible blow", "strike")
		say.call("Drained colours, red stays", "drain")
		say.call("Glow around light", "bloom")
		say.call("Dark corners and grain", "lens")
	v.visibility_changed.connect(fill)
	v.tree_entered.connect(func(): fill.call_deferred())
	swapped.connect(func(): fill.call_deferred())
	return v


## what should be on the screen, all numbers in one place
var later := "" ## the hour after you slept. Empty: the one you chose


func hour() -> String:
	return later if later != "" else set_.hour


## the night passes, or the day
func sleep() -> String:
	later = {"Dusk": "Night", "Night": "Grey day", "Grey day": "Dusk", "Bright day": "Dusk", "Eclipse": "Night"}[hour()]
	changed(true)
	return {"Night": "You sleep. When you wake, it is night.", "Grey day": "You sleep until a grey morning.", "Dusk": "You sleep until dusk."}[later]


func _aim() -> Dictionary:
	var h: Dictionary = (GRIM if set_.grim else HOURS)[hour()]
	var name_: String = set_.sky if SKIES.has(set_.sky) else TURNS[_turn % TURNS.size()]
	var d := h.duplicate()
	d.merge(SKIES[name_])
	if not d.has("up"):
		d.up = 0.0
	d.pitch = h.sun[0]
	d.yaw = h.sun[1]
	d.erase("sun")
	return d


## at_once: no sliding over from the old light and weather
func changed(at_once := false) -> void:
	if now.is_empty() or at_once:
		now = _aim()
	var k := int(set_.pixels)
	var v := get_viewport()
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = 1.0 / k
	# at full size thin needles flicker without this. With big pixels it is not needed
	v.msaa_3d = Viewport.MSAA_4X if k < 2 else Viewport.MSAA_2X
	_post.set_shader_parameter("k", float(k))
	_post.set_shader_parameter("hatch", 1.0 if set_.hatch else 0.0)
	_edges.visible = set_.outline or set_.grim
	_edge.set_shader_parameter("line", 0.0 if not set_.outline else .82 if set_.grim else .72)
	_edge.set_shader_parameter("from", .26 if set_.grim else .16)
	_edge.set_shader_parameter("to", .75 if set_.grim else .5)
	_post.set_shader_parameter("grim", 1.0 if set_.grim else 0.0)
	_sky.set_shader_parameter("plain", .82 if set_.grim else 0.0)
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR if set_.grim else Environment.TONE_MAPPER_ACES
	_env.ssao_intensity = 1.0 if set_.grim else 3.2
	_up.visible = set_.grim
	Mo.calm(set_.grim)
	g.land.grimy(set_.grim)
	_env.glow_enabled = set_.bloom
	_camp.visible = set_.fire
	_fire2.visible = set_.fire and _fires.size() > 1
	g.land.scenery(set_.scenery)
	_show()


# ---------------------------------------------------------------- light and sky

func _light() -> void:
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 60.0
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_blur = 1.2
	_sun.light_angular_distance = .6
	_sun.light_volumetric_fog_energy = 2.2
	add_child(_sun)
	_up.rotation.x = -PI / 2
	_up.light_specular = 0.0
	_up.light_volumetric_fog_energy = 0.0
	_up.visible = false
	add_child(_up)
	var s := Shader.new()
	s.code = """shader_type sky;
uniform vec3 top : source_color;
uniform vec3 low : source_color;
uniform vec3 glow : source_color;
uniform float cover = .5;
uniform float flash = 0.0;
uniform float disc = 0.0;
uniform float t = 0.0;
uniform float plain = 0.0;
uniform vec3 sun;
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(low, top, pow(clamp(y * 1.7, 0.0, 1.0), .6));
	float d = dot(EYEDIR, sun);
	c += glow * pow(max(d, 0.0), 7.0) * .45 * (1.0 - cover * .5);
	if (!AT_CUBEMAP_PASS && EYEDIR.y > .015) {
		if (disc > .02) {
			float r = acos(clamp(d, -1.0, 1.0));
			// 1: a pale sun or moon behind the haze. 2: a black sun with a burning rim
			float full = clamp(disc, 0.0, 1.0) * (1.0 - clamp(disc - 1.0, 0.0, 1.0));
			float dead = clamp(disc - 1.0, 0.0, 1.0);
			c += glow * full * (1.0 - smoothstep(.034, .04, r)) * 2.4;
			float a = atan(EYEDIR.x - sun.x, EYEDIR.y - sun.y);
			float ray = texture(n, vec2(a * .32, t * .004)).r;
			float rim = exp(-max(r - .085, 0.0) * (26.0 - 18.0 * ray));
			c = mix(c, glow * rim * 3.2 + c, dead * step(.085, r));
			c = mix(c, vec3(.002, 0.0, 0.0), dead * (1.0 - smoothstep(.082, .087, r)));
		}
		// two sheets of cloud sliding over each other, torn at the edges
		vec2 p = EYEDIR.xz / (EYEDIR.y + .13);
		float a = texture(n, p * .045 + vec2(t * .0021, t * .0008)).r;
		float b = texture(n, p * .13 + vec2(t * .0043, -t * .0012) + a * .16).r;
		float e = texture(n, p * .4 + b * .2).r;
		float m = a * .55 + b * .33 + e * .12;
		float k = smoothstep(.66 - cover * .42, .86 - cover * .3, m) * smoothstep(.0, .12, EYEDIR.y);
		vec3 dark = mix(top * .34, low * .5, smoothstep(.75, .35, m));
		vec3 lit = low * .85 + glow * pow(max(d, 0.0), 4.0) * .5;
		vec3 cl = mix(lit, dark, smoothstep(.36, .66, m));
		float eye = clamp(disc - 1.0, 0.0, 1.0) * smoothstep(.3, .1, acos(clamp(d, -1.0, 1.0)));
		c = mix(c, cl, k * .93 * (1.0 - eye * .85));
		c += vec3(.62, .7, .85) * flash * (.25 + m * .9);
	}
	COLOR = mix(c, mix(low, top, smoothstep(.02, .7, y)) + vec3(.3) * flash, plain * (1.0 - .6 * clamp(disc - 1.0, 0.0, 1.0)));
}"""
	_sky.shader = s
	var n := FastNoiseLite.new()
	n.seed = 21
	n.frequency = .012
	n.fractal_octaves = 5
	var tx := NoiseTexture2D.new()
	tx.noise = n
	tx.seamless = true
	tx.width = 512
	tx.height = 512
	tx.generate_mipmaps = true
	_sky.set_shader_parameter("n", tx)
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.sky_material = _sky
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.ssao_enabled = true
	_env.ssao_radius = 1.4
	_env.ssao_intensity = 3.2
	_env.ssao_light_affect = .25
	_env.fog_enabled = true
	_env.fog_sun_scatter = .12
	_env.fog_sky_affect = .3
	_env.volumetric_fog_length = 60.0
	_env.volumetric_fog_albedo = Color(.8, .8, .8)
	_env.volumetric_fog_anisotropy = .55
	_env.volumetric_fog_ambient_inject = .25
	_env.volumetric_fog_sky_affect = 0.0
	_env.glow_intensity = .7
	_env.glow_bloom = .04
	_env.glow_hdr_threshold = 1.0
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var w := WorldEnvironment.new()
	w.environment = _env
	add_child(w)
	# mist that creeps over the ground in banks
	var f := Shader.new()
	f.code = """shader_type fog;
uniform sampler3D n : repeat_enable, filter_linear;
uniform float amount = .3;
uniform vec3 shift;
uniform float base = 0.0;
void fog() {
	float a = texture(n, (WORLD_POSITION + shift) * vec3(.03, .09, .03)).r;
	float h = max(WORLD_POSITION.y - base, 0.0);
	DENSITY = amount * smoothstep(.36, .72, a) * exp(-h * 1.1) * .34;
	ALBEDO = vec3(.8);
}"""
	_mist_m.shader = f
	var q := FastNoiseLite.new()
	q.seed = 5
	q.frequency = .035
	var t3 := NoiseTexture3D.new()
	t3.noise = q
	t3.seamless = true
	t3.width = 48
	t3.height = 24
	t3.depth = 48
	_mist_m.set_shader_parameter("n", t3)
	_mist.size = Vector3(130, 6, 130)
	_mist.position.y = 2.6
	_mist.material = _mist_m
	add_child(_mist)
	# lightning
	_bolt.material_override = StandardMaterial3D.new()
	_bolt.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt.material_override.albedo_color = Color(3, 3.4, 4.2)
	_bolt.material_override.disable_fog = true
	_bolt.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	add_child(_bolt)


# ---------------------------------------------------------------- the picture itself

func _screen() -> void:
	# black lines where something stands in front of something further away, as in the browser version
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D dt : hint_depth_texture, filter_nearest, repeat_disable;
uniform float line = .72;
uniform float from = .16;
uniform float to = .5;
uniform vec3 fog : source_color;
uniform float haze = 0.0; // 0: none, as in the clean look. Otherwise it starts at near and is thick at end
uniform float near = 34.0;
uniform float end = 86.0;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
float z(vec2 uv, mat4 m) {
	vec4 v = m * vec4(uv * 2.0 - 1.0, texture(dt, uv).r, 1.0);
	return -v.z / v.w;
}
void fragment() {
	vec2 p = 1.0 / VIEWPORT_SIZE;
	float m = z(SCREEN_UV, INV_PROJECTION_MATRIX);
	float e = max(z(SCREEN_UV + vec2(p.x, 0.0), INV_PROJECTION_MATRIX) + z(SCREEN_UV - vec2(p.x, 0.0), INV_PROJECTION_MATRIX),
		z(SCREEN_UV + vec2(0.0, p.y), INV_PROJECTION_MATRIX) + z(SCREEN_UV - vec2(0.0, p.y), INV_PROJECTION_MATRIX)) - 2.0 * m;
	e *= min(1.0, 9.0 / m);
	float ink = line * smoothstep(from, to, e) * smoothstep(60.0, 25.0, m);
	float h = haze * smoothstep(near, end, m) * step(texture(dt, SCREEN_UV).r, .999999);
	h = h * h * .25 + h * .75;
	ALPHA = 1.0 - (1.0 - ink) * (1.0 - h);
	ALBEDO = fog * h / max(ALPHA, .001);
}"""
	_edge.shader = s
	_edge.render_priority = -100
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_edges.mesh = q
	_edges.material_override = _edge
	_edges.extra_cull_margin = 16000.0
	_edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_edges)
	var c := Shader.new()
	c.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear, repeat_disable;
uniform float k = 3.0;
uniform float hatch = 1.0;
uniform float drain = .4;
uniform float lens = 1.0;
uniform float grim = 0.0;
uniform float contrast = 1.1;
uniform float ink = 0.0;
uniform float t = 0.0;
float b2(vec2 p) { p = mod(floor(p), 2.0); return mod(2.0 * p.x + 3.0 * p.y - 4.0 * p.x * p.y, 4.0); }
float rnd(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 full = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 r = k > 1.5 ? max(vec2(2.0), floor(full / k)) : full;
	vec2 c = floor(SCREEN_UV * r);
	vec3 a = texture(scr, (c + .5) / r).rgb;
	float l = dot(a, vec3(.3, .59, .11));
	// colours are drained, but blood, fire and a red sky keep theirs
	float red = smoothstep(.55, .8, (a.r - max(a.g, a.b)) / (a.r + .02)) * smoothstep(.02, .09, a.r);
	a = mix(a, vec3(l) * vec3(1.0, .985, .95), drain * (1.0 - red));
	// contrast by brightness alone, so dark wood stays brown
	float l2 = l < .4 ? .4 * pow(l / .4, contrast) : l;
	a *= l2 / max(l, .001);
	l = l2;
	vec2 cell = k > 1.5 ? c : floor(SCREEN_UV * full / 2.0);
	if (hatch > .5) {
		// pen strokes: one direction in the half shadow, crossed in the dark
		float w = rnd(floor(cell / 7.0)) * 1.4;
		float s1 = step(mod(cell.x + cell.y + w, 5.0), 1.0);
		float s2 = step(mod(cell.x - cell.y + w, 6.0), 1.0);
		a *= 1.0 - .34 * s1 * smoothstep(.2, .1, l) - .34 * s2 * smoothstep(.11, .045, l);
	}
	if (lens > .01) {
		vec2 q = SCREEN_UV - .5;
		a *= grim > .5 ? 1.0 - dot(q, q) * .8 * lens : 1.0 - smoothstep(.12, .62, dot(q, q) * 1.25) * .6 * lens;
		a += (rnd(cell + floor(t * 12.0) * 7.13) - .5) * .022 * (1.0 - grim);
	}
	if (k > 1.5) {
		float d = (b2(c) * 4.0 + b2(c * .5)) / 16.0;
		a = grim > .5 ? floor(a * 14.0 + d * .8 + .1) / 14.0 : floor(a * 20.0 + d * .85 + .08) / 20.0;
	}
	if (ink > .01) {
		vec3 p = mix(vec3(step(.13 + .05 * rnd(cell.yy), l)) * vec3(.93, .9, .84), vec3(.62, .015, .02), red);
		a = mix(a, p, step(.35, ink) + ink * .5 * (1.0 - step(.35, ink)));
	}
	COLOR = vec4(a, 1.0);
}"""
	_post.shader = c
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var rect := ColorRect.new()
	rect.material = _post
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)


# ---------------------------------------------------------------- rain, snow, ash

func _weather() -> void:
	_falls.rain = _fall(2600, Vector2(.014, .62), Color(.62, .68, .74, .3), 24.0, .75, 15.0, 0.0)
	_falls.snow = _fall(3000, Vector2(.026, .026), Color(.86, .88, .9, .9), 1.7, 6.5, 13.0, .5)
	_falls.ash = _fall(900, Vector2(.05, .035), Color(.2, .19, .18, .95), .9, 9.0, 12.0, .7)
	_falls.ember = _fall(70, Vector2(.03, .03), Color(4.0, 1.1, .2, 1), .5, 8.0, 12.0, 1.1)
	# where drops land
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(11, 0, 11)
	m.direction = Vector3.UP
	m.spread = 50.0
	m.initial_velocity_min = .7
	m.initial_velocity_max = 1.6
	m.gravity = Vector3(0, -9, 0)
	p.process_material = m
	p.amount = 700
	p.lifetime = .22
	p.draw_pass_1 = _speck(Vector2(.022, .022), Color(.7, .75, .8, .5))
	p.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 10, 40))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	_falls.drops = p


func _speck(size: Vector2, c: Color) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA # none right in your eye
	m.distance_fade_min_distance = .6
	m.distance_fade_max_distance = 2.2
	q.material = m
	return q


func _fall(n: int, size: Vector2, c: Color, speed: float, life: float, half: float, swirl: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(half, 1.5 if swirl == 0.0 else 5.0, half)
	m.direction = Vector3.DOWN
	m.spread = 2.0 if swirl == 0.0 else 25.0
	m.initial_velocity_min = speed * .8
	m.initial_velocity_max = speed * 1.2
	m.gravity = Vector3.ZERO
	if swirl > 0.0:
		m.turbulence_enabled = true
		m.turbulence_noise_strength = swirl
		m.turbulence_noise_scale = 3.0
		m.turbulence_influence_min = .04
		m.turbulence_influence_max = .12
	p.process_material = m
	p.amount = n
	p.lifetime = life
	p.preprocess = life
	p.draw_pass_1 = _speck(size, c)
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY if swirl == 0.0 else GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.visible = false
	add_child(p)
	return p


# ---------------------------------------------------------------- the campfire

func light_fires(at: Array) -> void:
	_fires = at
	_camp.position = at[0]
	_fire2.position = at[-1]
	changed()


func _campfire(camp: Node3D, light: OmniLight3D) -> void:
	add_child(camp)
	for i in 5:
		Mo.add(camp, Mo.cyl(.07, .085, 1.0, 7), Mo.mat(0x1c1613, "wood"), Vector3(cos(i * 1.26) * .2, .17, sin(i * 1.26) * .2), Vector3(0, -i * 1.26, 1.05))
	for i in 9:
		var a := i * TAU / 9.0
		Mo.add(camp, Mo.rock(i), Mo.mat(0x4a4842, "stone"), Vector3(cos(a) * .62, .06, sin(a) * .62), Vector3(i, i * 2, 0), Vector3.ONE * .16)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, .8, .45, 1))
	ramp.set_color(1, Color(.5, .03, .0, 0))
	ramp.add_point(.45, Color(1.0, .3, .05, .85))
	camp.add_child(_plume(46, .75, .2, Vector2(.3, .42), Color(2.6, 2.0, 1.4), ramp, 1.5, 2.2, true))
	var dust := Gradient.new()
	dust.set_color(0, Color(.1, .09, .085, 0))
	dust.set_color(1, Color(.12, .115, .11, 0))
	dust.add_point(.25, Color(.1, .09, .085, .34))
	camp.add_child(_plume(26, 4.2, .15, Vector2(.8, .8), Color.WHITE, dust, 1.5, 1.9, false))
	var hot := Gradient.new()
	hot.set_color(0, Color(1, .7, .3, 1))
	hot.set_color(1, Color(1, .1, 0, 0))
	camp.add_child(_plume(22, 1.8, .2, Vector2(.028, .028), Color(5, 3, 1.6), hot, 1.6, 3.4, true))
	light.position = Vector3(0, .85, 0)
	light.light_color = Color(1.0, .46, .16)
	light.omni_range = 13.0
	light.omni_attenuation = 1.25
	light.shadow_enabled = true
	light.light_volumetric_fog_energy = 1.4
	camp.add_child(light)


func _plume(n: int, life: float, wide: float, size: Vector2, c: Color, ramp: Gradient, from: float, to: float, glows: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = wide
	m.direction = Vector3.UP
	m.spread = 14.0
	m.initial_velocity_min = from * .6
	m.initial_velocity_max = to * .8
	m.gravity = Vector3(.12, .5, .05)
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.scale_min = .6
	m.scale_max = 1.3
	var cv := CurveTexture.new()
	cv.curve = Curve.new()
	cv.curve.add_point(Vector2(0, .7 if glows else .35))
	cv.curve.add_point(Vector2(1, .12 if glows else 1.0))
	m.scale_curve = cv
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	m.color_ramp = gt
	p.process_material = m
	p.amount = n
	p.lifetime = life
	p.position.y = .16 if glows else .9
	var q := _speck(size, c)
	q.material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material.billboard_keep_scale = true
	if glows:
		q.material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if size.x > .1:
		var gr := Gradient.new()
		gr.set_color(0, Color.WHITE)
		gr.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = gr
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(.5, .5)
		t.fill_to = Vector2(1.0, .5)
		q.material.albedo_texture = t
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# ---------------------------------------------------------------- one picture

func _process(dt: float) -> void:
	dt = minf(dt, .1)
	_t += dt * (.4 + now.wind)
	if set_.sky == "Changes by itself":
		_turn_t += dt
		if _turn_t > 150.0:
			_turn_t = 0.0
			_turn += 1
	var to := _aim()
	var a := 1.0 - exp(-dt * .45)
	for k in now:
		# the ground dries and thaws more slowly than the sky clears
		var b := a * (.35 if k in ["wet", "white"] else 1.0)
		now[k] = now[k].lerp(to[k], b) if now[k] is Color else lerpf(now[k], to[k], b)
	ink = maxf(0.0, ink - dt * 3.2)
	_calm = maxf(0.0, _calm - dt)
	_lightning(dt)
	_show()
	_hear(dt)


func _dark() -> bool:
	return hour() in ["Night", "Eclipse"]


## everything on the screen follows from now
func _show() -> void:
	var n := now
	var cam: Camera3D = g.cam
	var flat := cam.projection == Camera3D.PROJECTION_ORTHOGONAL # the drawing views: no mist, no weather
	var eye := cam.global_position if cam.is_inside_tree() else Vector3.ZERO
	var fl := _flash if set_.flashes else 0.0
	_sun.rotation = Vector3(n.pitch, n.yaw, 0)
	_sun.light_color = n.sun_c.lerp(Color(.75, .84, 1.0), minf(1.0, fl))
	_sun.light_energy = n.sun_e * n.dim + fl * 2.2
	_env.ambient_light_color = n.amb
	_env.ambient_light_energy = n.amb_e * (1.0 - n.cover * .15) + fl * .4 + (.35 if flat else 0.0)
	# while you build you must see what you do
	var build: bool = g.mode != "play"
	_env.tonemap_exposure = ((1.3 if build else 1.2) if set_.grim else 1.4 if build else 1.2) * set_.bright
	_up.light_energy = n.up
	_up.light_color = n.amb
	_edge.set_shader_parameter("haze", 1.0 if set_.grim and not flat else 0.0)
	_edge.set_shader_parameter("fog", n.fog)
	var clear := pow(.009 / n.thick, .6)
	_edge.set_shader_parameter("near", 34.0 * clear)
	_edge.set_shader_parameter("end", 86.0 * minf(1.1, clear))
	_env.background_mode = Environment.BG_COLOR if flat else Environment.BG_SKY
	_env.background_color = n.low * .6
	_post.set_shader_parameter("lens", (.4 if build else 1.0) if set_.lens else 0.0)
	_post.set_shader_parameter("contrast", n.contrast)
	_env.fog_enabled = not flat and not set_.grim
	_env.fog_light_color = n.fog
	_env.fog_density = n.thick * n.haze
	_env.volumetric_fog_enabled = set_.shafts and not flat
	_env.volumetric_fog_density = (.008 + n.mist * .012) * n.haze
	_mist.visible = set_.shafts and not flat
	if g.sim.hills: # it lies in the low ground around you
		_mist.position = Vector3(snappedf(eye.x, 2.0), g.sim.ground_at(eye.x, eye.z) + 1.6, snappedf(eye.z, 2.0))
		_mist_m.set_shader_parameter("base", lerpf(g.sim.ground_at(eye.x, eye.z), 0.0, .4) - .6)
	else:
		_mist.position = Vector3(0, 2.6, 0)
		_mist_m.set_shader_parameter("base", 0.0)
	_mist_m.set_shader_parameter("amount", n.mist)
	_mist_m.set_shader_parameter("shift", Vector3(_t * .7, -_t * .08, _t * .3))
	for k in ["top", "low", "glow", "cover", "disc"]:
		_sky.set_shader_parameter(k, n[k])
	_sky.set_shader_parameter("flash", fl)
	_sky.set_shader_parameter("t", _t * 3.0)
	_sky.set_shader_parameter("sun", _sun.basis.z)
	_post.set_shader_parameter("drain", n.drain if set_.drain else 0.0)
	_post.set_shader_parameter("ink", ink)
	_post.set_shader_parameter("t", fmod(_t, 100.0))
	g.land.weather(n.wet, n.white, n.wind, _t)
	# the keep is only a dark shape. Mist nearly swallows it
	var haze := clampf(.16 + n.mist * .34 + n.rain * .2 + n.snow * .3, 0.0, .8)
	g.land.far.albedo_color = (n.top as Color).lerp(n.low, .3).lerp(Color.BLACK, .72).lerp(n.low, haze)
	# rain falls around you, not everywhere
	var gust: Vector3 = Vector3(.8, 0, .45) * n.wind
	for k in _falls:
		var p: GPUParticles3D = _falls[k]
		var much: float = n.rain if k in ["rain", "drops"] else n.snow if k == "snow" else n.ash
		var on := much > .03 and not flat
		if on != p.visible:
			p.visible = on
			p.emitting = on
			if on:
				p.restart()
		if not on:
			continue
		p.amount_ratio = clampf(much, .05, 1.0)
		if k == "drops":
			p.global_position = Vector3(eye.x, g.sim.ground_at(eye.x, eye.z) + .02, eye.z)
		else:
			p.global_position = eye + Vector3(0, 9.0 if k == "rain" else 3.5, 0) - gust * (1.5 if k == "rain" else 2.0)
			p.process_material.gravity = gust * (7.0 if k == "rain" else .12)
	# wet wood, stone and iron shine a little
	if absf(n.wet - _rough) > .04:
		_rough = n.wet
		Mo.wet(_rough)
	var f := .8 + .2 * sin(_t * 9.0) * sin(_t * 5.3 + 1.0) + .12 * sin(_t * 23.0)
	_fire_light.light_energy = (4.6 if not hour() == "Grey day" else 2.6) * f
	_fire_light.position = Vector3(sin(_t * 7.0) * .04, .85 + sin(_t * 11.0) * .03, cos(_t * 6.0) * .04)
	_light2.light_energy = _fire_light.light_energy
	_light2.position = _fire_light.position
	_lamp.visible = set_.lamp and _dark() and g.me != null and not flat
	if _lamp.visible:
		_lamp.light_energy = 3.0 * (.93 + .07 * sin(_t * 8.0) * sin(_t * 3.1))
		var side := Vector3(sin(g.yaw), 0, cos(g.yaw))
		_lamp.global_position = g.me.pos() + Vector3(0, .35, 0) - side * .55


func _lightning(dt: float) -> void:
	_flash = maxf(0.0, _flash - dt * 5.0)
	if _flash > .3 and randf() < dt * 14.0:
		_flash = 1.0 # it flickers
	_bolt.visible = _flash > .35 and set_.flashes
	for t in _thunder:
		t[0] -= dt
		if t[0] <= 0.0:
			_say("thunder", t[1], randf_range(.75, 1.05))
	_thunder = _thunder.filter(func(t): return t[0] > 0.0)
	if now.rain < .8:
		return
	_next_bolt -= dt
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(6.0, 19.0)
		strike()


## the picture turns to ink for a blink. Never twice within two seconds, so it does not flicker
func terrible() -> void:
	if set_.strike and _calm <= 0.0:
		_calm = 2.0
		ink = 1.0


## one stroke of lightning somewhere behind the trees
func strike() -> void:
	_flash = 1.0
	var a := randf() * TAU
	var far := randf_range(95.0, 170.0)
	if g.cam.is_inside_tree() and randf() < .6: # often enough where you look
		var d: Vector3 = -g.cam.global_transform.basis.z
		a = atan2(d.z, d.x) + randf_range(-.6, .6)
	var at := Vector3(cos(a) * far, 95, sin(a) * far)
	var side := Vector3(-sin(a), 0, cos(a))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var run := [[at, 1.0]]
	while not run.is_empty():
		var r: Array = run.pop_back()
		var p: Vector3 = r[0]
		var w: float = r[1]
		var lean := randf_range(-.4, .4) * (2.0 if w < 1.0 else 1.0)
		for i in 60:
			var q := p + Vector3(0, -randf_range(3, 7), 0) + side * (randf_range(-3.2, 3.2) + lean * 3.0)
			var h := side * w * .32
			for v in [p - h, p + h, q + h, p - h, q + h, q - h]:
				st.add_vertex(v)
			p = q
			if w == 1.0 and randf() < .16:
				run.append([p, .45])
			if p.y < 0.0 or (w < 1.0 and randf() < .16):
				break
	_bolt.mesh = st.commit()
	_thunder.append([far / 90.0 * randf_range(.5, 1.4), clampf(1.5 - far / 170.0, .5, 1.0)])


func _say(k: String, v: float, pitch := 1.0, at = null) -> void:
	var from: Vector3 = at if at != null else g.cam.global_position + Vector3(randf() - .5, 1, randf() - .5) * 4.0
	if set_.sound > 0.0:
		g.sfx.play(k, v * set_.sound, from, pitch)


func _hear(dt: float) -> void:
	var fire := 0.0
	if set_.fire and g.cam.is_inside_tree():
		for x in _fires:
			fire += .5 / (1.0 + pow(g.cam.global_position.distance_to(x) * .3, 2))
	var v := {wind = .1 + now.wind * .16, rainloop = now.rain * .42, fireloop = fire + minf(.7, g.fire.loud() * .35), blaze = clampf(g.fire.loud() * .16 - .12, 0.0, .9)}
	for k in _loops:
		var p: AudioStreamPlayer = _loops[k]
		if p:
			p.volume_db = linear_to_db(maxf(.0001, v[k] * set_.sound))
	_caw -= dt
	if _caw < 0.0:
		_caw = randf_range(25.0, 70.0)
		if g.land.SIGNS and set_.scenery and now.rain < .3:
			var a := randf() * TAU
			_say("crow", .5, randf_range(.85, 1.0), g.cam.global_position + Vector3(cos(a), .7, sin(a)) * 14.0)
