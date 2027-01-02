extends RefCounted
## Everything that is only drawn: machine parts, weapons, bodies made of rings, armour. Swap any model here without touching the rules.

const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const S := preload("res://scripts/solver.gd")
const Timber := preload("res://scripts/timber.gd")

static var _mats := {}
static var _noise := {}
static var _grains := {}


# ---------------------------------------------------------------- materials

static var _wet := 0.0


static func _tex(kind: String) -> Texture2D:
	if _noise.has(kind):
		return _noise[kind]
	_noise[kind] = ImageTexture.create_from_image(_grain(kind, _calm))
	return _noise[kind]


static var _calm := false


## the grimy look wants plain wood and stone, without stripes. What is already built changes too
static func calm(on: bool) -> void:
	if on == _calm:
		return
	_calm = on
	for k in ["wood", "stone", "metal"]:
		if _noise.has(k):
			_noise[k].update(_grain(k, on))


static func _grain(kind: String, soft: bool) -> Image:
	var id := "%s%s" % [kind, soft]
	if _grains.has(id):
		return _grains[id]
	soft = soft and kind in ["wood", "stone", "metal"]
	var n := FastNoiseLite.new()
	n.seed = kind.hash() & 0xffff
	n.frequency = .02 if kind == "cloth" else .012
	n.fractal_octaves = 5
	# the noise repeats without a seam, so no squares show
	var sq := n.get_seamless_image(256, 64 if kind == "wood" and not soft else 256, false, false, .35, true)
	sq.resize(256, 256, Image.INTERPOLATE_CUBIC)
	var im := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var v := sq.get_pixel(x, y).r * 2.0 - 1.0
			var c := clampf(.82 + v * (.55 if kind in ["wood", "stone"] else .28), .4, 1.0)
			if soft:
				c = .92 + v * (.2 if kind == "stone" else .1)
			if kind == "cloth":
				c *= .9 if (x + y) % 4 < 2 else 1.0
			im.set_pixel(x, y, Color(c, c, c))
	im.generate_mipmaps()
	_grains[id] = im
	return im


static func mat(c: int, kind := "wood") -> StandardMaterial3D:
	var k := "%x%s" % [c, kind]
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.hex((c << 8) | 0xff)
	m.roughness = .95
	if kind != "flat":
		m.albedo_texture = _tex("stone" if kind in ["flesh", "bone"] else kind)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * (.9 if kind in ["wood", "stone"] else 3.0)
	if kind == "metal":
		m.metallic = .75
		m.roughness = .45
	elif kind == "skin":
		m.roughness = .7
	elif kind == "flesh":
		m.roughness = .5
		m.metallic_specular = .35
		m.uv1_scale = Vector3.ONE * 5.0
	_mats[k] = m
	m.set_meta("dry", m.roughness)
	m.roughness *= 1.0 - _wet * .5
	return m


## rain makes everything shine a little. x: 0 dry, 1 soaked
static func wet(x: float) -> void:
	_wet = x
	for m in _mats.values():
		if m.has_meta("dry"):
			m.roughness = m.get_meta("dry") * (1.0 - x * .5)


## the same material, coloured by how much the part carries
static func tinted(m: Material, c: Color, step: int) -> Material:
	if not m is StandardMaterial3D or m.cull_mode != BaseMaterial3D.CULL_BACK:
		return m
	var k := "t%d %d" % [m.get_instance_id(), step]
	if not _mats.has(k):
		var o: StandardMaterial3D = m.duplicate()
		o.albedo_color = m.albedo_color.lerp(c, .65)
		_mats[k] = o
	return _mats[k]


static var _troll: Resource = null


## a piece of the troll's body, cut out of its model by tools/cut_troll.py
static func troll(part_: String) -> ArrayMesh:
	if not _troll:
		_troll = load("res://models/troll.res")
	return _troll.get_meta(part_)


## its painted skin
static func troll_skin() -> StandardMaterial3D:
	if not _mats.has("troll"):
		troll("head")
		var m := StandardMaterial3D.new()
		m.albedo_texture = _unpack(_troll.get_meta("skin"))
		m.albedo_color = Color(.68, .74, .54) # the evening light makes it pale
		m.roughness = .7
		m.set_meta("dry", m.roughness)
		m.set_meta("torn", mat(0x3a3c30, "skin")) # rags of skin at a wound have no place in the picture
		m.roughness *= 1.0 - _wet * .5
		_mats["troll"] = m
	return _mats["troll"]


static var _bones: Resource = null


## a piece of the skeleton, taken out of its model by tools/cut_skeleton.py
static func bones(part_: String) -> ArrayMesh:
	if not _bones:
		_bones = load("res://models/skeleton.res")
	return _bones.get_meta(part_)


static func bones_skin() -> StandardMaterial3D:
	if not _mats.has("bones"):
		bones("head")
		var m := StandardMaterial3D.new()
		m.albedo_texture = _unpack(_bones.get_meta("skin"))
		m.roughness = .8
		m.set_meta("dry", m.roughness)
		m.roughness *= 1.0 - _wet * .5
		_mats["bones"] = m
	return _mats["bones"]


static var _goblin: Resource = null


## the goblin, cut apart by tools/cut_goblin.py
static func goblin(part_: String) -> ArrayMesh:
	if not _goblin:
		_goblin = load("res://models/goblin.res")
	return _goblin.get_meta(part_)


## its painted hide, a little different on everyone
static func goblin_skin(i := 0) -> StandardMaterial3D:
	var k := "goblin%d" % i
	if not _mats.has(k):
		goblin("head")
		if not _goblin.has_meta("tex"):
			_goblin.set_meta("tex", _unpack(_goblin.get_meta("skin")))
		var m := StandardMaterial3D.new()
		m.albedo_texture = _goblin.get_meta("tex")
		m.albedo_color = [Color(1.0, 1.0, 1.0), Color(.8, .84, .72), Color(1.0, .88, .74), Color(.74, .8, .86)][i]
		m.roughness = .75
		m.set_meta("dry", m.roughness)
		m.set_meta("torn", mat(0x39402c, "skin"))
		m.roughness *= 1.0 - _wet * .5
		_mats[k] = m
	return _mats[k]


static func _unpack(webp: PackedByteArray) -> ImageTexture:
	var im := Image.new()
	im.load_webp_from_buffer(webp)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


const HEADS := ["gaunt", "broken", "old", "fat", "scarred", "young"]
static var _men: Resource = null
static var _men_tex := {}


static func has_man(part_: String, build := "") -> bool:
	man("chest")
	return _men.has_meta(part_ if build == "" else build + "_" + part_)


## a piece of a man, cut out of the models by tools/cut_men.py. build: which body, see builds.gd
static func man(part_: String, build := "") -> ArrayMesh:
	if not _men:
		_men = load("res://models/men.res")
		_men_tex = {"" = _unpack(_men.get_meta("skin")), head = _unpack(_men.get_meta("skin1"))}
		for b in ["fat", "muscular", "skinny"]:
			_men_tex[b] = _unpack(_men.get_meta("skin_" + b))
	return _men.get_meta(part_ if build == "" else build + "_" + part_)


## how this body differs from the first one, measured by tools/build_model.gd
static func measures(build: String) -> Dictionary:
	man("chest")
	return _men.get_meta("build_" + build)


## the painted skin or linen of this piece, dyed so that it has this colour on the whole
static func man_skin(part_: String, c: Color, build := "") -> StandardMaterial3D:
	var k := "man %s %s %s" % [build, "bare" if part_.ends_with("bare") else "linen", c.to_html()]
	if not _mats.has(k):
		var was: Color = man("forearm_R_bare" if part_.ends_with("bare") else "chest", build).get_meta("tone")
		var to := c.srgb_to_linear()
		var m := StandardMaterial3D.new()
		m.albedo_texture = _men_tex[build]
		m.albedo_color = Color(to.r / was.r, to.g / was.g, to.b / was.b).linear_to_srgb()
		m.roughness = .75 if part_.ends_with("bare") else .95
		m.set_meta("dry", m.roughness)
		m.set_meta("torn", mat(0x7b563f, "skin"))
		m.roughness *= 1.0 - _wet * .5
		_mats[k] = m
	return _mats[k]


## a painted face that blinks, scowls, screams and goes slack. light: how dark his skin is
static func man_face(head: String, light: Color) -> ShaderMaterial:
	if not _noise.has("man face"):
		var s := Shader.new()
		s.code = """shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform vec3 light : source_color;
uniform vec3 tone;
uniform vec3 eye; // how far from the middle, how high, and how high the mouth is
uniform float blink = 0.0;
uniform float open = 0.0;
uniform float anger = 0.0;
uniform float slack = 0.0;
varying vec3 v;
void vertex() {
	v = VERTEX;
	float front = smoothstep(.02, .08, v.x);
	// the brows come down and together
	vec2 b = (vec2(abs(v.z), v.y) - vec2(eye.x * .8, eye.y + .016)) / vec2(.03, .012);
	VERTEX.y -= .0045 * (anger - .3) * exp(-dot(b, b)) * front;
	// the jaw drops
	float jaw = smoothstep(eye.z + .004, eye.z - .012, v.y) * smoothstep(-.15, -.1, v.y) * front;
	VERTEX.y -= (.016 * open + .006 * slack) * jaw;
}
void fragment() {
	vec3 c = texture(skin, UV).rgb;
	float front = smoothstep(.04, .07, v.x);
	vec2 m = vec2(abs(v.z), v.y);
	// lids: skin that comes down over the eye, with a dark line of lashes where it ends
	vec2 q = (m - vec2(eye.x, eye.y - .001)) / vec2(.0185, .0085);
	float in_ = (1.0 - smoothstep(.75, 1.05, length(q))) * front;
	float edge = 1.0 - 2.0 * blink;
	float lid = smoothstep(edge - .12, edge + .12, q.y) * step(.02, blink);
	float fold = 1.0 - smoothstep(.0, .3, abs(q.y - edge));
	c = mix(c, tone * (.62 + .2 * q.y) * (1.0 - .6 * fold), in_ * lid);
	// the mouth
	float o = open + slack * .3;
	vec2 h = (vec2(v.z, v.y) - vec2(0.0, eye.z - .002)) / vec2(.021 - .004 * open, .0005 + .008 * o);
	float gap = (1.0 - smoothstep(.7, 1.0, length(h))) * front * smoothstep(.05, .2, o);
	c = mix(c, vec3(.018, .004, .004), gap);
	c = mix(c, vec3(.3, .25, .16), gap * smoothstep(.35, .6, h.y) * (1.0 - smoothstep(.75, .95, abs(h.x))) * open);
	ALBEDO = c * light;
	ROUGHNESS = .72;
	SPECULAR = .35;
}"""
		_noise["man face"] = s
	var m := ShaderMaterial.new()
	m.shader = _noise["man face"]
	var k := man("head_" + head)
	m.set_shader_parameter("skin", _men_tex.head)
	m.set_shader_parameter("light", light)
	var t: Color = k.get_meta("tone")
	m.set_shader_parameter("tone", Vector3(t.r, t.g, t.b))
	m.set_shader_parameter("eye", k.get_meta("eye"))
	return m


static func kind_of(mt: String) -> String:
	return "metal" if mt == "Iron" else "stone" if mt == "Stone" else "wood"


static func add(par: Node3D, mesh: Mesh, m: Material, at := Vector3.ZERO, rot := Vector3.ZERO, scale := Vector3.ONE) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.position = at
	i.rotation = rot
	i.scale = scale
	par.add_child(i)
	return i


# the same shape is made only once, however many things use it. Never change a mesh you got from here
static var _shapes := {}


static func box(x: float, y: float, z: float) -> BoxMesh:
	var k := Vector3(x, y, z)
	if _shapes.has(k):
		return _shapes[k]
	var b := BoxMesh.new()
	b.size = k
	_shapes[k] = b
	return b


static func cyl(top: float, bottom: float, h: float, n := 12) -> CylinderMesh:
	var k := Vector4(top, bottom, h, n)
	if _shapes.has(k):
		return _shapes[k]
	var c := CylinderMesh.new()
	_shapes[k] = c
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = n
	c.rings = 1
	return c


static func ball(r: float, n := 12) -> SphereMesh:
	var k := Vector2(r, n)
	if _shapes.has(k):
		return _shapes[k]
	var s := SphereMesh.new()
	_shapes[k] = s
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = n
	s.rings = maxi(3, n / 2)
	return s


# ---------------------------------------------------------------- machine parts, built along their own X

const LIE := Vector3(0, 0, -PI / 2)


static var _ready_made := {}


## everything that is slow to make the first time is made while the game loads, not in the middle of a fight.
## Returns a node with one of each, to be drawn once so that the graphics card has seen it too
static func warm() -> Node3D:
	var g := Node3D.new()
	for i in 6:
		rock(i)
	for t in [blood_tex(), spots_tex(), gash_tex(), smear_tex(), bruise_tex(), wet_tex()]:
		var d := Decal.new()
		d.texture_albedo = t
		d.size = Vector3.ONE * .1
		g.add_child(d)
	bones_skin()
	for i in 4:
		goblin_skin(i)
	for k in ["skull", "jaw", "brain", "heart", "guts", "ribs", "meat", "shell", "rib", "bone", "eye", "teeth"]:
		for i in range(7, 13):
			part({k = "gore", what = k, size = i * .1}).free()
		g.add_child(part({k = "gore", what = k, size = 1.0}))
	for k in R.ARMJ:
		var p: Dictionary = R.arm_item(k) if k != "stick" else R.arm_item(k, Vector2(0, .5), R.SHAFT.axe)
		var w := part(p)
		g.add_child(w)
		var glassy := part(p)
		g.add_child(glassy)
		for m in w.find_children("*", "MeshInstance3D", true, false):
			m.material_overlay = gore()
		for m in glassy.find_children("*", "MeshInstance3D", true, false):
			m.transparency = .5
	g.add_child(stump(.05, .02))
	add(g, ball(.05), raw_meat())
	return g


## a thing as a node. Weapons and torn flesh are worked out once and copied after that
static func part(p: Dictionary, cuts := []) -> Node3D:
	var k := ""
	if p.k == "gore":
		k = "%s %.1f" % [p.what, p.size]
	elif R.WEAPONS.has(p.k) and not p.has("cut"):
		k = p.k
	if k == "":
		return _made(p, cuts)
	if not _ready_made.has(k):
		var g := _made(p)
		for n in g.find_children("*", "", true, false):
			n.owner = g
		var s := PackedScene.new()
		s.pack(g)
		g.free()
		_ready_made[k] = s
	return _ready_made[k].instantiate()


static func _made(p: Dictionary, cuts := []) -> Node3D:
	var g := _part(p, cuts)
	fuse(g)
	var w: Dictionary = p.get("disc", p)
	if w.get("warp", 0.0) > 0.0:
		M.Iron.warp(g, M.gear_r(w), w.warp, float(int(w.get("id", 1)) % 7))
	return g


static var _raw := {}


## the corners, normals and triangles of a mesh, read only once
static func raw_of(mesh: Mesh) -> Array:
	if mesh.has_meta("raw"): # a mesh made by us carries its numbers along: asking the graphics card for them takes long
		return mesh.get_meta("raw")
	if _raw.has(mesh):
		return _raw[mesh]
	var a: Array = mesh.get_mesh_arrays() if mesh is PrimitiveMesh else mesh.surface_get_arrays(0)
	var ix = a[Mesh.ARRAY_INDEX]
	if ix == null or ix.is_empty():
		ix = PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))
	var out := [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], ix]
	_raw[mesh] = out
	return out


## all pieces of one material become one mesh: a wall of forty stones is drawn in one go
static func fuse(g: Node3D) -> void:
	var by := {}
	for m in g.find_children("*", "MeshInstance3D", true, false):
		if m.get_parent().name == "arm" or m.name == "pad" or m.get_child_count() > 0 or m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or not m.material_override:
			continue
		if not by.has(m.material_override):
			by[m.material_override] = []
		by[m.material_override].append(m)
	for mt in by:
		var l: Array = by[mt]
		if l.size() < 2:
			continue
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var ix := PackedInt32Array()
		for m in l:
			var tf: Transform3D = m.transform
			var o: Node = m.get_parent()
			while o != g:
				tf = o.transform * tf
				o = o.get_parent()
			var r := raw_of(m.mesh)
			var n0 := vs.size()
			vs.append_array(tf * (r[0] as PackedVector3Array))
			var nb := tf.basis.inverse().transposed()
			for n in (Transform3D(nb, Vector3.ZERO) * (r[1] as PackedVector3Array)):
				ns.append(n.normalized())
			for i in r[2]:
				ix.append(n0 + i)
			m.get_parent().remove_child(m)
			m.free()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = vs
		a[Mesh.ARRAY_NORMAL] = ns
		a[Mesh.ARRAY_INDEX] = ix
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		add(g, mesh, mt)


static func _part(p: Dictionary, cuts := []) -> Node3D:
	var g := Node3D.new()
	var mt: String = p.get("mat", "Oak")
	var c: int = R.MATS[mt].c
	var m := mat(c, kind_of(mt))
	var raw := mat(0x9a9da2 if mt == "Iron" else 0xcfb07c, kind_of(mt))
	if p.has("blade") and p.k == "beam":
		if p.blade == "axe":
			M.Blades.axe(g, p)
		else:
			M.Blades.long(g, p)
		return g
	if p.k in ["beam", "log", "wall", "platform"] and (p.has("brk") or p.has("gone") or not cuts.is_empty()):
		if M.flat(p) and mt == "Iron":
			M.Iron.sheet(g, p, cuts)
		elif M.flat(p):
			Timber.planks(g, p, cuts)
		else:
			Timber.hewn(g, p, cuts)
		return g
	if mt == "Iron" and p.k in ["wall", "platform"]:
		M.Iron.sheet(g, p, [])
		return g
	match p.k:
		"beam":
			var l := M.v(p.a).distance_to(M.v(p.b))
			var t: float = p.t / 100.0
			var w: float = p.get("t2", p.t) / 100.0
			add(g, box(l, t, w), m)
			for s in [-1, 1]:
				add(g, box(.03, t * .8, w * .8), raw, Vector3(s * l * .5, 0, 0))
		"log":
			var l := M.v(p.a).distance_to(M.v(p.b))
			var r: float = p.t / 200.0
			var s: float = p.get("sharp", 0) / 100.0
			var n := minf(l * .5, .08 + s * .85)
			add(g, cyl(r, r, l - n), m, Vector3(-n * .5, 0, 0), LIE)
			add(g, cyl(r * (1.0 - s) + .012, r, n), raw, Vector3(l * .5 - n * .5, 0, 0), LIE)
			add(g, cyl(r * .92, r * .92, .03), raw, Vector3(-l * .5, 0, 0), LIE)
		"stone":
			add(g, rock(int(p.get("id", 1))), mat(R.MATS.Stone.c, "stone"), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * p.size / 200.0)
		"gear":
			# lighter than beams and walls, so that you can tell them apart
			_gear(g, p, m if p.get("mat", "Oak") == "Iron" else mat(0xb98a55 if mt != "Pine" else 0xd6b27c, "wood"))
		"axle":
			var l := M.v(p.a).distance_to(M.v(p.b))
			var r: float = p.t / 200.0
			add(g, cyl(r, r, l, 8), m, Vector3.ZERO, Vector3(PI / 2, 0, 0))
			for s in [-1, 1]:
				add(g, cyl(r * 1.15, r * 1.15, .04, 12), mat(0x2f2a27, "metal"), Vector3(0, 0, s * (l * .5 - .03)), Vector3(PI / 2, 0, 0))
				add(g, box(r * 2.9, .03, .03), mat(0x2f2a27, "metal"), Vector3(0, 0, s * (l * .5 - .08))) # a pin, so that you see it turn
		"winch":
			for z in [-.3, .3]:
				add(g, cyl(.3, .3, .06, 16), mat(0x6d4a2c), Vector3(0, 0, z), Vector3(PI / 2, 0, 0))
			add(g, cyl(.12, .12, .56), mat(0xc9b68c), Vector3.ZERO, Vector3(PI / 2, 0, 0))
			for i in 4:
				add(g, box(.56, .05, .05), mat(0x3a322b), Vector3(0, 0, .35), Vector3(0, 0, i * PI / 4))
			_crank(g, .56)
		"pulley":
			add(g, cyl(.15, .15, .09, 16), mat(0xa58a5c), Vector3.ZERO, Vector3(PI / 2, 0, 0))
			for z in [-.08, .08]:
				add(g, box(.07, .34, .03), mat(0x2f2a27), Vector3(0, .1, z))
		"lever":
			add(g, box(.5, .25, .35), mat(0x3a322b), Vector3(0, .12, 0))
			var a := Node3D.new()
			a.name = "arm"
			a.rotation.z = .45
			g.add_child(a)
			add(a, cyl(.045, .055, 1.25, 8), mat(0xa58a5c), Vector3(0, .7, 0))
			add(a, ball(.12), mat(R.COL[p.col], "flat"), Vector3(0, 1.33, 0))
		"plate":
			add(g, box(1.5, .08, 1.5), mat(0x5b5348, "stone"), Vector3(0, .04, 0))
			add(g, box(1.2, .1, 1.2), mat(R.COL[p.col], "flat"), Vector3(0, .08, 0)).name = "pad"
		"pit":
			var d := (M.v(p.b) - M.v(p.a)).abs()
			var inside := StandardMaterial3D.new()
			inside.albedo_color = Color(.3, .22, .15)
			inside.cull_mode = BaseMaterial3D.CULL_FRONT
			add(g, box(d.x, p.depth, d.z), inside, Vector3(0, -p.depth * .5, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for s in [-1, 1]:
				add(g, box(.14, .08, d.z + .28), mat(0x4c3a28), Vector3(s * (d.x * .5 + .07), .02, 0))
				add(g, box(d.x + .28, .08, .14), mat(0x4c3a28), Vector3(0, .02, s * (d.z * .5 + .07)))
		"platform":
			_boards(g, M.shape(p).h[0], c, mt)
		"wall":
			if p.get("stakes", false):
				_stakes(g, M.shape(p).h[0], c)
			else:
				_wall(g, M.shape(p).h[0], c, mt)
		"stairs":
			var s := M.shape(p)
			for i in s.o.size():
				add(g, box(s.h[i].x * 2.0 - .01, s.h[i].y * 2.0, s.h[i].z * 2.0), m, s.o[i])
		"shard":
			if p.has("disc"):
				_gear(g, p.disc, m)
			else:
				Timber.shard(g, p)
		"spear", "sword", "knife", "axe", "mace", "torch", "hammer", "crowbar":
			weapon(g, p.k, p.get("mend", false))
			if p.has("cut"):
				_cut_weapon(g, p)
		"stick":
			var l: float = p.b[0]
			add(g, cyl(.017, .02, 1.0, 8), mat(p.c), Vector3(-.025, 0, 0), LIE, Vector3(1, l - .05, 1))
			_splinters(g, l * .5 - .05, 1.0, p.c)
		"gore":
			gib(g, p.what, p.get("size", 1.0))
		"shield":
			shield(g, p.kind, p.get("col", 0x7a2428))
	return g


# ---------------------------------------------------------------- bending wood

## Gives the picture of a part bones along its length, so that it bends without a kink: one in the middle of every piece, one
## where two pieces meet and one at each end. Its long triangles are cut up for that
static func supple(l: M.Live) -> void:
	var ax: int = 0 if l.bent else l.body.bx
	var xs := PackedFloat32Array()
	for b in (l.bent if l.bent else l.segs):
		var o: float = b.off if l.bent else b.off[ax]
		xs.append(o - b.bl * .5)
		xs.append(o)
		if xs.size() == (l.bent if l.bent else l.segs).size() * 2:
			xs.append(o + b.bl * .5)
	var k := Skeleton3D.new()
	var u := Vector3.RIGHT if ax == 0 else Vector3.BACK
	for i in xs.size():
		k.add_bone("b%d" % i)
		k.set_bone_rest(i, Transform3D(Basis.IDENTITY, u * xs[i]))
		k.reset_bone_pose(i)
	var far := PackedFloat32Array() # where the triangles are cut
	for i in xs.size() - 1:
		var n := ceili((xs[i + 1] - xs[i]) / (.25 if l.p.k != "platform" else .45))
		for j in n:
			if i + j > 0:
				far.append(lerpf(xs[i], xs[i + 1], float(j) / n))
	var done := {}
	for m in l.node.find_children("*", "MeshInstance3D", true, false):
		var tf: Transform3D = m.transform
		var o: Node = m.get_parent()
		while o != l.node:
			tf = o.transform * tf
			o = o.get_parent()
		var from := [m.mesh, tf] # some are there twice: one is seen, one throws the shadow
		if not done.has(from):
			done[from] = _boned(raw_of(m.mesh), tf, ax, xs, far)
		m.mesh = done[from]
		if m.get_parent() != l.node:
			m.get_parent().remove_child(m)
			l.node.add_child(m)
		m.transform = Transform3D.IDENTITY
	l.node.add_child(k)
	for m in l.node.get_children():
		if m is MeshInstance3D:
			m.skeleton = m.get_path_to(k)
	l.bones = k
	l.shown_p = Vector3.INF


static func _boned(r: Array, tf: Transform3D, ax: int, xs: PackedFloat32Array, far: PackedFloat32Array) -> ArrayMesh:
	var v0: PackedVector3Array = tf * (r[0] as PackedVector3Array)
	var n0: PackedVector3Array = Transform3D(tf.basis.inverse().transposed(), Vector3.ZERO) * (r[1] as PackedVector3Array)
	var ix: PackedInt32Array = r[2]
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	# between two cuts all corners hang on the same two bones
	var nf := far.size()
	var two: Array[PackedInt32Array] = []
	var of := PackedInt32Array()
	for i in nf + 1:
		var k := clampi(xs.bsearch(far[i] - .001 if i < nf else far[nf - 1] + .001, false) - 1, 0, xs.size() - 2)
		of.append(k)
		two.append(PackedInt32Array([k, k + 1, 0, 0, k, k + 1, 0, 0, k, k + 1, 0, 0]))
	var bones := PackedInt32Array()
	var ws := PackedColorArray() # four numbers a corner, and quick to fill
	for t in range(0, ix.size(), 3):
		var a := v0[ix[t]]
		var b := v0[ix[t + 1]]
		var c := v0[ix[t + 2]]
		var xa := a[ax]
		var xb := b[ax]
		var xc := c[ax]
		var hi := maxf(xa, maxf(xb, xc))
		var i := far.bsearch(minf(xa, minf(xb, xc)) + .001)
		if i >= nf or far[i] >= hi - .001: # most are small: nothing to cut
			vs.append(a)
			vs.append(b)
			vs.append(c)
			ns.append(n0[ix[t]])
			ns.append(n0[ix[t + 1]])
			ns.append(n0[ix[t + 2]])
			bones.append_array(two[i])
			var k := of[i]
			var x0 := xs[k]
			var x1 := xs[k + 1]
			var w := smoothstep(x0, x1, xa)
			ws.append(Color(1.0 - w, w, 0.0, 0.0))
			w = smoothstep(x0, x1, xb)
			ws.append(Color(1.0 - w, w, 0.0, 0.0))
			w = smoothstep(x0, x1, xc)
			ws.append(Color(1.0 - w, w, 0.0, 0.0))
			continue
		var pv: Array[Vector3] = [a, b, c]
		var pn: Array[Vector3] = [n0[ix[t]], n0[ix[t + 1]], n0[ix[t + 2]]]
		while true:
			var n := vs.size()
			if i >= nf or far[i] >= hi - .001:
				_fan(vs, ns, pv, pn)
				_hang(vs, n, ax, xs, of[i], two[i], bones, ws)
				break
			# what lies before this cut is done, the rest goes on
			var av: Array[Vector3] = []
			var an: Array[Vector3] = []
			var bv: Array[Vector3] = []
			var bn: Array[Vector3] = []
			for k in pv.size():
				var q := (k + 1) % pv.size()
				var d := pv[k][ax] - far[i]
				var e := pv[q][ax] - far[i]
				if d <= 0.0:
					av.append(pv[k])
					an.append(pn[k])
				if d >= 0.0:
					bv.append(pv[k])
					bn.append(pn[k])
				if d * e < 0.0:
					var s := d / (d - e)
					var x := pv[k].lerp(pv[q], s)
					var m := pn[k].lerp(pn[q], s)
					av.append(x)
					an.append(m)
					bv.append(x)
					bn.append(m)
			_fan(vs, ns, av, an)
			_hang(vs, n, ax, xs, of[i], two[i], bones, ws)
			pv = bv
			pn = bn
			i += 1
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = ws.to_byte_array().to_float32_array()
	a[Mesh.ARRAY_CUSTOM0] = vs.to_byte_array().to_float32_array() # burnt wood asks where a spot is while the wood is straight
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


## the corners from number n on hang on these two bones
static func _hang(vs: PackedVector3Array, n: int, ax: int, xs: PackedFloat32Array, k: int, two: PackedInt32Array, bones: PackedInt32Array, ws: PackedColorArray) -> void:
	for i in range(n, vs.size()):
		if (i - n) % 3 == 0:
			bones.append_array(two)
		var w := smoothstep(xs[k], xs[k + 1], vs[i][ax])
		ws.append(Color(1.0 - w, w, 0.0, 0.0))


static func _fan(vs: PackedVector3Array, ns: PackedVector3Array, v: Array[Vector3], n: Array[Vector3]) -> void:
	for k in range(1, v.size() - 1):
		vs.append_array(PackedVector3Array([v[0], v[k], v[k + 1]]))
		ns.append_array(PackedVector3Array([n[0].normalized(), n[k].normalized(), n[k + 1].normalized()]))


## puts the bones where the pieces are. between: where they are drawn, not where the solver has them
static func sway(l: M.Live, between: bool) -> void:
	var k := l.bones
	var row: Array = l.segs if l.segs else l.bent
	if row.is_empty(): # it is stiff now
		for i in k.get_bone_count():
			k.reset_bone_pose(i)
		return
	var main := l.body
	var ax: int = 0 if l.segs.is_empty() else main.bx
	var u := Vector3.RIGHT if ax == 0 else Vector3.BACK
	var q0: Quaternion = (main.sq if between else main.q).inverse()
	var p0: Vector3 = main.sp if between else main.p
	var ps := PackedVector3Array()
	var qs: Array[Quaternion] = []
	for b in row:
		ps.append(b.p if l.segs.is_empty() else q0 * ((b.sp if between else b.p) - p0) + main.off)
		qs.append(b.q if l.segs.is_empty() else (q0 * (b.sq if between else b.q)).normalized())
	var n := ps.size()
	for i in n:
		_bone(k, i * 2 + 1, ps[i], qs[i])
		if i < n - 1: # the curve through both middles, not the corner between them
			var a: float = row[i].bl * .5
			var c: float = row[i + 1].bl * .5
			var x := ps[i] + qs[i] * (u * a)
			var y := ps[i + 1] - qs[i + 1] * (u * c)
			_bone(k, i * 2 + 2, (x + y) * .5 + (qs[i + 1] * u * c - qs[i] * u * a) * .25 - (qs[i + 1] * u + qs[i] * u) * (c - a) * .125, qs[i].slerp(qs[i + 1], .5))
	_bone(k, 0, ps[0] - qs[0] * (u * row[0].bl * .5), qs[0])
	_bone(k, n * 2, ps[n - 1] + qs[n - 1] * (u * row[n - 1].bl * .5), qs[n - 1])


static func _bone(k: Skeleton3D, i: int, p: Vector3, q: Quaternion) -> void:
	k.set_bone_pose_position(i, p)
	k.set_bone_pose_rotation(i, q)


static func _shade(c: int, k: float) -> int:
	var x := Color.hex((c << 8) | 0xff) * k
	return int(clampf(x.r, 0, 1) * 31) * 8 << 16 | int(clampf(x.g, 0, 1) * 31) * 8 << 8 | int(clampf(x.b, 0, 1) * 31) * 8


static func _boards(g: Node3D, h: Vector3, c: int, mt: String) -> void:
	var n := maxi(2, roundi(h.z * 2.0 / .32))
	for i in n:
		add(g, box(h.x * 2.0, h.y * 2.0, h.z * 2.0 / n - .02), mat(c if i % 2 else _shade(c, .88), kind_of(mt)), Vector3(0, 0, -h.z + (i + .5) * h.z * 2.0 / n))


static func _wall(g: Node3D, h: Vector3, c: int, mt: String) -> void:
	var st := mt == "Stone"
	var ny := maxi(1, roundi(h.y * 2.0 / .36)) if st else 1
	var nx := maxi(1, roundi(h.x * 2.0 / (.62 if st else .3)))
	for j in ny:
		for i in nx:
			var w := h.x * 2.0 / nx
			var k := fposmod(sin((i * 3 + j * 5) * 12.9) * 43.7, 1.0)
			add(g, box(w - .015, h.y * 2.0 / ny - .015, h.z * 2.0 * (.92 + k * .08)), mat(_shade(c, .82 + k * .22), kind_of(mt)), Vector3(-h.x + (i + .5) * w, -h.y + (j + .5) * h.y * 2.0 / ny, 0))
	if not st:
		for y in [-.55, .55]:
			add(g, box(h.x * 2.0, .16, h.z * 2.0 + .08), mat(c), Vector3(0, y * h.y, 0))


## trunks side by side, sharpened at the top
static func _stakes(g: Node3D, h: Vector3, c: int) -> void:
	var n := maxi(2, roundi(h.x * 2.0 / .29))
	var w := h.x * 2.0 / n
	for i in n:
		var k := fposmod(sin((i * 3 + h.x * 7.0) * 12.9) * 43.7, 1.0)
		var r := w * .53
		var x := -h.x + (i + .5) * w
		var t := h.y * 2.0 - .34 - k * .3
		add(g, cyl(r * .94, r, t, 8), mat(_shade(c, .5 + k * .2), "wood"), Vector3(x, -h.y + t * .5, (k - .5) * .07))
		add(g, cyl(.015, r * .94, .34, 8), mat(_shade(c, .8 + k * .15), "wood"), Vector3(x, -h.y + t + .17, (k - .5) * .07))
	for y in [-.35, .45]:
		add(g, cyl(.06, .06, h.x * 2.0, 7), mat(_shade(c, .5), "wood"), Vector3(0, y * h.y, -h.z - .03), LIE)


static func _crank(g: Node3D, z: float) -> void:
	add(g, box(.45, .06, .05), mat(0xa58a5c), Vector3(.225, 0, z))
	add(g, cyl(.035, .035, .28, 8), mat(0xc8202c, "flat"), Vector3(.45, 0, z + .12), Vector3(PI / 2, 0, 0))


static func _gear(g: Node3D, p: Dictionary, m: Material) -> void:
	var r := M.gear_r(p)
	if p.get("saw", false):
		return M.Blades.saw(g, p)
	if M.is_wheel(p):
		return _cartwheel(g, p, r, m)
	add(g, cyl(r - .01, r - .01, .1, maxi(12, int(p.teeth))), m, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	if not p.get("smooth", false):
		for i in int(p.teeth):
			var a: float = (i + (.5 if p.get("odd", false) else 0.0)) / p.teeth * TAU
			add(g, box(.07, 3.1 * r / p.teeth, .1), m, Vector3(cos(a), sin(a), 0) * (r + .005), Vector3(0, 0, a))
	add(g, box(r * 1.6, .07, .13), mat(0x3a322b))
	add(g, cyl(.05, .05, .3, 8), mat(0x2f2a27), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	add(g, cyl(.12, .12, .2, 10), mat(0x7d6344), Vector3(0, 0, .08), Vector3(PI / 2, 0, 0))
	if p.get("crank", false):
		_crank(g, .24)


## a cart wheel: a rim of bent wood with an iron tyre, spokes and a hub. Small or stone ones are one solid piece
static func _cartwheel(g: Node3D, p: Dictionary, r: float, m: Material) -> void:
	var w := M.gear_w(p)
	var wood: bool = not p.mat in ["Iron", "Stone"]
	var dark := mat(0x2f2a27, "metal")
	var tread := minf(.05, r * .12)
	if p.mat == "Stone" or r < .26:
		add(g, cyl(r, r, w, 28), m, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		if wood:
			for z in [-1, 1]:
				add(g, box(r * 1.7, .06, .02), mat(0x3a322b), Vector3(0, 0, z * w * .5))
	else:
		var n := 20
		for i in n: # the rim: short curved pieces
			var a := i * TAU / n
			var high := r * .17
			add(g, box(high, TAU * r / n * 1.02, w * .9), m, Vector3(cos(a), sin(a), 0) * (r - tread * .5 - high * .5), Vector3(0, 0, a))
			add(g, box(tread, TAU * r / n * 1.03, w), dark, Vector3(cos(a), sin(a), 0) * (r - tread * .5), Vector3(0, 0, a))
		var s := 8 if r < .7 else 12
		for i in s:
			var a := (i + .5) * TAU / s
			add(g, box(r * .78, maxf(.035, r * .09), w * .45), m, Vector3(cos(a), sin(a), 0) * r * .44, Vector3(0, 0, a))
	var hub := maxf(.06, r * .17)
	add(g, cyl(hub, hub, w + .07, 12), mat(0x5a4330) if wood else dark, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for z in [-1, 1]:
		add(g, cyl(hub * 1.08, hub * 1.08, .025, 12), dark, Vector3(0, 0, z * (w * .5 + .02)), Vector3(PI / 2, 0, 0))
	add(g, cyl(.035, .035, w + .2, 8), dark, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	if p.get("crank", false):
		var c := Node3D.new()
		g.add_child(c)
		c.scale.z = signf(M.v(p.n).dot(M.gear_n(p)))
		_crank(c, w * .5 + .19)


static func winch_frame() -> Node3D:
	var g := Node3D.new()
	for z in [-.46, .46]:
		add(g, box(.13, 1.1, .1), mat(0x54412f), Vector3(-.22, .48, z), Vector3(0, 0, -.4))
		add(g, box(.13, 1.1, .1), mat(0x54412f), Vector3(.22, .48, z), Vector3(0, 0, .4))
	add(g, box(1.1, .12, 1.1), mat(0x463627), Vector3(0, .06, 0))
	return g


static func rock(sd: int) -> ArrayMesh:
	var k := "rock%d" % (sd % 6)
	if _noise.has(k):
		return _noise[k]
	var n := FastNoiseLite.new()
	n.seed = sd % 6
	n.frequency = .9
	var st := SurfaceTool.new()
	st.create_from(ball(1.0, 14), 0)
	var a := st.commit_to_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		vs[i] *= 1.0 + n.get_noise_3dv(vs[i]) * .35
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in a[Mesh.ARRAY_INDEX]:
		st.add_vertex(vs[i])
	st.generate_normals()
	_noise[k] = st.commit()
	return _noise[k]


# ---------------------------------------------------------------- weapons, the point along +X

static func weapon(g: Node3D, k: String, mends := false) -> void:
	var steel := mat(0xb9c0c6, "metal")
	var hilt := mat(0x3a2a1e)
	match k:
		"spear":
			add(g, cyl(.017, .02, 1.64, 8), mat(0xa07a4a), Vector3(-.13, 0, 0), LIE)
			add(g, cyl(.026, .026, .14, 8), hilt, Vector3(.62, 0, 0), LIE)
			add(g, cyl(0, .05, .3, 4), steel, Vector3(.82, 0, 0), LIE, Vector3(1, 1, .4))
		"sword":
			add(g, box(.72, .052, .012), steel, Vector3(.08, 0, 0))
			add(g, box(.66, .016, .017), mat(0x7d858c, "metal"), Vector3(.05, 0, 0))
			add(g, cyl(0, .037, .1, 4), steel, Vector3(.488, 0, 0), LIE, Vector3(1, 1, .24))
			add(g, box(.03, .22, .04), mat(0x6d5a2e, "metal"), Vector3(-.29, 0, 0))
			add(g, cyl(.016, .018, .15, 8), hilt, Vector3(-.38, 0, 0), LIE)
			add(g, ball(.03), mat(0x6d5a2e, "metal"), Vector3(-.47, 0, 0))
		"knife":
			add(g, box(.19, .034, .008), steel, Vector3(.05, 0, 0))
			add(g, cyl(0, .024, .05, 4), steel, Vector3(.168, 0, 0), LIE, Vector3(1, 1, .24))
			add(g, cyl(.014, .016, .12, 8), hilt, Vector3(-.1, 0, 0), LIE)
		"mace":
			add(g, cyl(.017, .02, .6, 8), mat(0x5a4030), Vector3(-.04, 0, 0), LIE)
			add(g, ball(.055), mat(0x6b7076, "metal"), Vector3(.28, 0, 0))
			for i in 6:
				add(g, box(.12, .06, .014), steel, Vector3(.28, cos(i * TAU / 6) * .065, sin(i * TAU / 6) * .065), Vector3(i * TAU / 6, 0, 0))
		"hammer":
			if mends: # a heavy smith's hammer with a red grip
				add(g, cyl(.016, .019, .42, 8), mat(0x6b4a2c), Vector3.ZERO, LIE)
				add(g, cyl(.021, .021, .13, 8), mat(0x8a2f22, "cloth"), Vector3(-.13, 0, 0), LIE)
				add(g, box(.05, .15, .05), mat(0x8c8f93, "metal"), Vector3(.18, 0, 0))
				for s in [-1.0, 1.0]:
					add(g, box(.058, .022, .058), steel, Vector3(.18, s * .078, 0))
				return
			add(g, cyl(.014, .018, .42, 8), mat(0x7a5836), Vector3.ZERO, LIE)
			add(g, box(.034, .07, .034), mat(0x5d6268, "metal"), Vector3(.18, .012, 0))
			add(g, box(.042, .022, .042), steel, Vector3(.18, .055, 0))
			add(g, cyl(0, .024, .06, 4), mat(0x5d6268, "metal"), Vector3(.18, -.05, 0), Vector3(PI, PI / 4, 0))
		"crowbar":
			var iron := mat(0x4a4642, "metal")
			add(g, cyl(.011, .011, .54, 6), iron, Vector3(-.02, 0, 0), LIE)
			add(g, box(.06, .007, .028), iron, Vector3(-.315, 0, 0))
			add(g, cyl(.011, .011, .07, 6), iron, Vector3(.272, .025, 0), Vector3(0, 0, -.6))
			add(g, cyl(.011, .011, .05, 6), iron, Vector3(.28, .068, 0), Vector3(0, 0, .5))
			add(g, box(.007, .05, .028), iron, Vector3(.258, .1, 0), Vector3(0, 0, .6))
		"axe":
			add(g, cyl(.017, .021, .55, 8), mat(0x9a6f40), Vector3.ZERO, LIE)
			add(g, box(.09, .1, .035), mat(0x767c82, "metal"), Vector3(.2, .02, 0))
			for i in 4:
				add(g, box(.08 + i * .035, .036, .03 - i * .007), steel, Vector3(.2 - i * .006, .085 + i * .034, 0))
		"torch":
			add(g, cyl(.02, .016, .56, 8), mat(0x6b4c2e), Vector3(-.05, 0, 0), LIE)
			add(g, cyl(.042, .034, .15, 9), mat(0x2b221a, "cloth"), Vector3(.25, 0, 0), LIE)
			for i in 3:
				add(g, cyl(.045, .045, .012, 9), mat(0x15110d, "cloth"), Vector3(.2 + i * .045, 0, 0), Vector3(.12, 0, -PI / 2))


static func _splinters(g: Node3D, x: float, way: float, c: int) -> void:
	for i in 5:
		var l := .05 + fposmod(sin(i * 91.7 + x * 57.0) * 43.7, 1.0) * .09
		var a := i * TAU / 5
		add(g, cyl(0.0, .009, 1.0, 4), mat(0xcfb07c if i % 2 else c), Vector3(x + way * l * .5, cos(a) * .008, sin(a) * .008), Vector3(0, 0, -way * PI / 2), Vector3(1, l, 1))


## only a piece of a weapon: what lies outside is cut away, and the piece moves to its own middle
static func _cut_weapon(g: Node3D, p: Dictionary) -> void:
	var c: Vector2 = p.cut
	var L: float = R.WEAPONS[p.k].len
	var lo := -1e3 if c.x <= 0.0 else (c.x - .5) * L
	var hi := 1e3 if c.y >= 1.0 else (c.y - .5) * L
	var mid := Vector3(((c.x + c.y) * .5 - .5) * L, 0, 0)
	for m in g.get_children():
		var soup := _slab(raw_of(m.mesh), m.transform, lo, hi)
		if soup.is_empty():
			g.remove_child(m)
			m.free()
			continue
		m.mesh = soup_mesh(soup[0], soup[1])
		m.transform = Transform3D(Basis.IDENTITY, -mid)
	if R.SHAFT.has(p.k):
		if c.x > 0.0:
			_splinters(g, lo - mid.x + .01, -1.0, R.SHAFT[p.k])
	else:
		# steel breaks into a ragged edge
		for e in [[c.x > 0.0, lo, -1.0], [c.y < 1.0, hi, 1.0]]:
			if e[0]:
				var w := .024 if p.k == "sword" else .015
				for i in 2:
					add(g, cyl(0.0, w, .03 + .03 * i, 4), mat(0xb9c0c6, "metal"), Vector3(e[1] - mid.x + e[2] * .012 * (i + 1), (i - .5) * w, 0), Vector3(0, 0, -e[2] * PI / 2), Vector3(1, 1, .2))


static func soup_mesh(vs: PackedVector3Array, ns: PackedVector3Array, col = null) -> ArrayMesh:
	if col != null:
		return _indexed(vs, ns, PackedInt32Array(range(vs.size())), col)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.set_meta("raw", [vs, ns, PackedInt32Array(range(vs.size()))])
	return mesh


## the part of a mesh between two planes across x
static func _slab(r: Array, tf: Transform3D, lo: float, hi: float) -> Array:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var v0: PackedVector3Array = tf * (r[0] as PackedVector3Array)
	var nb := tf.basis.inverse().transposed()
	var ix: PackedInt32Array = r[2]
	for t in range(0, ix.size(), 3):
		var poly := []
		for k in 3:
			poly.append([v0[ix[t + k]], (nb * (r[1][ix[t + k]] as Vector3)).normalized()])
		for side in [[lo, 1.0], [hi, -1.0]]:
			var out := []
			for i in poly.size():
				var a: Array = poly[i]
				var b: Array = poly[(i + 1) % poly.size()]
				var da: float = (a[0].x - side[0]) * side[1]
				var db: float = (b[0].x - side[0]) * side[1]
				if da >= 0.0:
					out.append(a)
				if (da >= 0.0) != (db >= 0.0):
					var u := da / (da - db)
					out.append([a[0].lerp(b[0], u), a[1].lerp(b[1], u)])
			poly = out
		for i in range(1, poly.size() - 1):
			for q in [poly[0], poly[i], poly[i + 1]]:
				vs.append(q[0])
				ns.append(q[1])
	return [] if vs.is_empty() else [vs, ns]


# ---------------------------------------------------------------- what is inside, when it comes out

const REDS := [0x5e0b10, 0x45070b, 0x6e1418, 0x36050a]


static func flesh(i := 0) -> StandardMaterial3D:
	return mat(REDS[i % 4], "flesh")


## cuts a mesh off at a plane: what lies on the side of n goes away
static func chop(mesh: Mesh, tf: Transform3D, at: Vector3, n: Vector3) -> ArrayMesh:
	var v0: PackedVector3Array = raw_of(mesh)[0]
	var far := PackedFloat32Array()
	far.resize(v0.size())
	for i in v0.size():
		far[i] = (at - tf * v0[i]).dot(n)
	return _keep(mesh, far)


## tears a ragged hole into a mesh. at and r: where and how big, in the space of tf. rag: how uneven its rim is.
## ring: only what lies within so many times r stays. roots: from roots_of(), an ear goes with the spot it grows on
static func bite(mesh: Mesh, tf: Transform3D, at: Vector3, r: float, sd := 0.0, rag := 1.0, ring := 0.0, roots := {}) -> ArrayMesh:
	var v0: PackedVector3Array = raw_of(mesh)[0]
	var far := PackedFloat32Array()
	far.resize(v0.size())
	for i in v0.size():
		var d := tf * v0[i] - at
		var l := d.length()
		if l > r * 1.55 or l < r * .5: # far from the rim nothing has to be worked out
			far[i] = l - r if ring == 0.0 or l < r else r * ring - l
			continue
		var u := d.normalized()
		far[i] = d.length() / (r * (1.0 + rag * (.3 * sin(u.x * 5.0 + sd) * sin(u.y * 6.0 + sd * 2.0) + .2 * sin((u.z + u.y) * 13.0 + sd * 3.0)))) - 1.0
		if ring > 0.0:
			far[i] = minf(far[i], ring - l / r)
	if not roots.is_empty():
		for i in v0.size():
			if roots.has(v0[i]):
				for k in [0.0, .35, .7]:
					far[i] = minf(far[i], (tf * (roots[v0[i]] as Vector3).lerp(v0[i], k) - at).length() / r - 1.0)
	return _keep(mesh, far)


## what stands out from a head, ears, a long nose, tusks, and the spot each bit of it grows on. all: round_of() it.
## like: another mesh with the same corners, then the answer is for that one
static func roots_of(mesh: Mesh, all: PackedFloat32Array, like: Mesh) -> Dictionary:
	var raw := raw_of(mesh)
	var v: PackedVector3Array = raw[0]
	var ix: PackedInt32Array = raw[2]
	var next := {}
	for t in range(0, ix.size(), 3):
		for k in 3:
			var a := v[ix[t + k]]
			if not next.has(a):
				next[a] = []
			next[a].append(v[ix[t + (k + 1) % 3]])
			next[a].append(v[ix[t + (k + 2) % 3]])
	var root := {}
	var todo := []
	for a: Vector3 in next:
		if under(all, a) > a.length() * -.1:
			root[a] = a
			todo.append(a)
	var n := 0
	while n < todo.size():
		for b in next[todo[n]]:
			if not root.has(b):
				root[b] = root[todo[n]]
				todo.append(b)
		n += 1
	var out := {}
	var w: PackedVector3Array = raw_of(like)[0]
	for i in v.size():
		if root.get(v[i], v[i]) != v[i]:
			out[w[i]] = root[v[i]]
	return out


const RAW := [0x4a0a0d, 0xb9a380, 0x2a0506, 0x9c5f58, 0x5e2a2a, 0x6e1418] ## torn flesh, broken bone, blood, brain, its folds, meat


static func _raw_color(i: int) -> Color:
	return Color.hex(RAW[i] << 8 | 255).srgb_to_linear()


## how far away the skin of a head is from its middle, all round. h: half its size. The open neck and the ears do not count
static func round_of(mesh: Mesh, h: Vector3) -> PackedFloat32Array:
	var l := PackedFloat32Array()
	for i in 17:
		for j in 32:
			var d := Vector3(sin(i * PI / 16) * cos(j * TAU / 32), cos(i * PI / 16), sin(i * PI / 16) * sin(j * TAU / 32))
			var out := 1.0 / (d / h).length()
			var k := meets(mesh, Transform3D.IDENTITY, Vector3.ZERO, d)
			l.append(maxf(k, out * .7) if k >= 0.0 else out * 1.25)
	# an ear is far longer than what is round it
	var even := l.duplicate()
	for i in 17:
		for j in 32:
			var near := []
			for a in range(-2, 3):
				for b in range(-3, 4):
					near.append(l[clampi(i + a, 0, 16) * 32 + posmod(j + b, 32)])
			near.sort()
			even[i * 32 + j] = minf(l[i * 32 + j], near[17] * 1.12)
	return even


## how deep under the skin a spot is
static func under(all: PackedFloat32Array, at: Vector3) -> float:
	var l := at.length()
	if l < .0001:
		return all[0]
	var i := acos(clampf(at.y / l, -1.0, 1.0)) / PI * 16.0
	var j := fposmod(atan2(at.z, at.x) / TAU * 32.0, 32.0)
	var i0 := mini(int(i), 15)
	var j0 := int(j) % 32
	var j1 := (j0 + 1) % 32
	return lerpf(lerpf(all[i0 * 32 + j0], all[i0 * 32 + j1], j - int(j)), lerpf(all[i0 * 32 + 32 + j0], all[i0 * 32 + 32 + j1], j - int(j)), i - i0) - l


## closes what bite() tore open, with the same at, r, sd and rag: a bowl that ends exactly at the rim of the hole. The broken
## edge of the skull runs round it, and what is left of the brain lies in it
## all: round_of() the head. ax: which way the hole looks. home: from here to the space of the head, h: how big that is.
## Leaves two lists with the mesh: spots along the rim, and spots on the bottom
static func bowl(all: PackedFloat32Array, at: Vector3, r: float, sd: float, rag: float, ax: Vector3, home: Transform3D, h: Vector3) -> ArrayMesh:
	const N := 42
	var x0 := ax.cross(Vector3.RIGHT if absf(ax.x) < .7 else Vector3.UP).normalized()
	var z0 := x0.cross(ax)
	var big := (h.x + h.y + h.z) / 3.0
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	var far := PackedFloat32Array()
	var c := range(6).map(_raw_color)
	var rims := PackedVector3Array()
	var bed := PackedVector3Array()
	for i in N + 1:
		for j in N + 1:
			# a square net, bent round the bottom of the hole
			var s := i * 2.0 / N - 1.0
			var t := j * 2.0 / N - 1.0
			var x := s * sqrt(1.0 - t * t * .5)
			var z := t * sqrt(1.0 - s * s * .5)
			var w := sqrt(x * x + z * z)
			var u := -ax if w < .0001 else -ax * cos(w * 1.8) + (x0 * x + z0 * z) / w * sin(w * 1.8)
			var rim := r * (1.0 + rag * (.3 * sin(u.x * 5.0 + sd) * sin(u.y * 6.0 + sd * 2.0) + .2 * sin((u.z + u.y) * 13.0 + sd * 3.0)))
			var q1 := home * (at + u * rim)
			var l := under(all, q1)
			var deep := clampf(l / (big * .2), 0.0, 1.0)
			var q := u * rim / big * .8
			var qx := q.dot(x0)
			var qz := q.dot(z0)
			var f := sin(qx * 17.0 + 2.6 * sin(qz * 8.0 + sd)) * sin(qz * 15.0 + 2.4 * sin(qx * 7.0 + sd * 2.0))
			var fold := smoothstep(0.0, .45, absf(f))
			var brain := smoothstep(-.42, -.12, q1.y / h.y) * smoothstep(.8, .45, q1.x / h.x) # else it is the face, or the throat
			# behind the edge of bone it goes down a bit, and in the middle the brain swells out
			var full := smoothstep(.5, .95, deep) * lerpf(-.1 - .1 * fold, .08 + .09 * fold + .05 * sin(qx * 5.0 + sd) * sin(qz * 6.0 + sd * 2.0), brain) - .07 * smoothstep(.12, .45, deep)
			vs.append(at + u * (rim + clampf(-full * big, -big, maxf(0.0, l * .7))))
			far.append(l)
			if deep >= 1.0:
				bed.append(vs[-1])
			if j > 0 and (l >= 0.0) != (far[-2] >= 0.0):
				rims.append(at + u * rim)
			var k := (c[0] as Color).lerp(c[5], fold).lerp((c[4] as Color).lerp(c[3], fold), brain)
			k = k.lerp(c[2], smoothstep(.25, .6, sin(q.x * 6.0 + sd * 3.0) * sin(q.y * 7.0 + q.z * 6.0 + sd)) * .85)
			k = (c[2] as Color).lerp(k, smoothstep(.45, .7, deep))
			k = (c[1] as Color).lerp(k, smoothstep(.25, .4, deep))
			cs.append((c[0] as Color).lerp(k, smoothstep(.04, .12, deep)))
	var out := _keep(_sheet(vs, cs, N + 1, func(v: Vector3) -> Vector3: return at - v, false), far)
	if out:
		out.set_meta("rim", rims)
		out.set_meta("bed", bed)
	return out


## a net of points, wide of them in a row, as a surface. out: which way it faces at a spot
static func _sheet(vs: PackedVector3Array, cs: PackedColorArray, wide: int, out: Callable, closed := true) -> ArrayMesh:
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	var ix := PackedInt32Array()
	for i in vs.size() / wide - 1:
		for j in wide - 1:
			var a := i * wide + j
			for t in [[a, a + 1, a + wide], [a + 1, a + wide + 1, a + wide]]:
				var n := (vs[t[2]] - vs[t[0]]).cross(vs[t[1]] - vs[t[0]])
				if n.dot(out.call(vs[t[0]])) < 0.0:
					n = -n
					ix.append_array([t[0], t[2], t[1]])
				else:
					ix.append_array(t)
				for k in t:
					ns[k] += n
	for i in range(0, vs.size() if closed else 0, wide): # the last point of a row is the first one again
		ns[i] += ns[i + wide - 1]
		ns[i + wide - 1] = ns[i]
	for i in ns.size():
		ns[i] = ns[i].normalized() if ns[i].length_squared() > 0.0 else (out.call(vs[i]) as Vector3).normalized()
	return _indexed(vs, ns, ix, cs)


## the face of a clean cut through a part, in the same space as tf. at: somewhere inside it, n: the way the face looks.
## A limb has its bone in the middle, a head its brain
static func slab(mesh: Mesh, tf: Transform3D, at: Vector3, n: Vector3, brain := false) -> ArrayMesh:
	const N := 28
	var x := n.cross(Vector3.RIGHT if absf(n.x) < .7 else Vector3.UP).normalized()
	var z := n.cross(x)
	var far := PackedFloat32Array()
	for turn in 2: # the second time from the real middle
		far.clear()
		var mid := Vector3.ZERO
		var got := 0
		for j in N:
			var u := x * cos(j * TAU / N) + z * sin(j * TAU / N)
			var l := meets(mesh, tf, at, u)
			far.append(l)
			if l >= 0.0:
				mid += at + u * l
				got += 1
		if got == 0:
			return null
		if turn == 0:
			at = mid / got
	var c := range(6).map(_raw_color)
	# how far out, which colour
	var rings := [[0.0, 3], [.3, 4], [.55, 3], [.74, 4], [.77, 2], [.8, 1], [.9, 1], [.92, 5], [1.0, 0]] if brain else [[0.0, 2], [.14, 2], [.17, 1], [.33, 1], [.36, 2], [.6, 5], [.8, 0], [.93, 5], [1.0, 0]]
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	for q in rings:
		for j in N + 1:
			var l := far[j % N]
			if l < 0.0:
				l = maxf(maxf(far[(j + 1) % N], far[(j + N - 1) % N]), .02)
			var a := j * TAU / N
			var wave := sin(a * 5.0 + q[0] * 19.0) * sin(a * 3.0 - q[0] * 11.0)
			vs.append(at + (x * cos(a) + z * sin(a)) * l * q[0] * .99 + n * l * (.05 * wave if q[0] < .95 else 0.0))
			cs.append((c[q[1]] as Color).lerp(c[2], .35 * maxf(0.0, wave)))
	return _sheet(vs, cs, N + 1, func(_x: Vector3) -> Vector3: return n)


## a hole right through a mesh, along y of the space of tf. rim: how far its edge is from the middle at an angle, most: no
## spot of it is further. The same mesh comes back when the hole is somewhere else, null when nothing is left
static func pipe(mesh: Mesh, tf: Transform3D, rim: Callable, most: float) -> Mesh:
	var v0: PackedVector3Array = tf * (raw_of(mesh)[0] as PackedVector3Array)
	var far := PackedFloat32Array()
	far.resize(v0.size())
	var hit := false
	for i in v0.size():
		var l := Vector2(v0[i].x, v0[i].z).length()
		far[i] = l / (rim.call(atan2(v0[i].z, v0[i].x)) if l < most * 1.5 else most) - 1.0
		hit = hit or far[i] < 0.0
	return _keep(mesh, far) if hit else mesh


## only what has a positive number stays
static func _keep(mesh: Mesh, far: PackedFloat32Array) -> ArrayMesh:
	var a := raw_of(mesh)
	var v0: PackedVector3Array = a[0]
	var ix: PackedInt32Array = a[2]
	var n0: PackedVector3Array = a[1]
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var c0 = a[3] if a.size() > 3 else null # a painted skin goes along
	var cs = PackedColorArray() if c0 != null else null
	for t in range(0, ix.size(), 3):
		var i0 := ix[t]
		var i1 := ix[t + 1]
		var i2 := ix[t + 2]
		var c := int(far[i0] >= 0.0) + int(far[i1] >= 0.0) + int(far[i2] >= 0.0)
		if c == 0:
			continue
		if c == 3:
			vs.append(v0[i0])
			vs.append(v0[i1])
			vs.append(v0[i2])
			ns.append(n0[i0])
			ns.append(n0[i1])
			ns.append(n0[i2])
			if cs != null:
				cs.append_array([c0[i0], c0[i1], c0[i2]])
			continue
		# corners inside the hole are pulled to its rim, so the edge follows the hole and not the grid
		var poly := []
		for k in 3:
			var i := ix[t + k]
			var j := ix[t + (k + 1) % 3]
			if far[i] >= 0.0:
				poly.append([v0[i], a[1][i], c0[i] if cs != null else null])
			if (far[i] >= 0.0) != (far[j] >= 0.0):
				var u := far[i] / (far[i] - far[j])
				poly.append([v0[i].lerp(v0[j], u), (a[1][i] as Vector3).lerp(a[1][j], u), c0[i].lerp(c0[j], u) if cs != null else null])
		for i in range(1, poly.size() - 1):
			for q in [poly[0], poly[i], poly[i + 1]]:
				vs.append(q[0])
				ns.append(q[1])
				if cs != null:
					cs.append(q[2])
	return soup_mesh(vs, ns, cs) if vs.size() > 0 else null


static var _gibs := {}


## the same torn shell is worked out only once
static func _shell(k: String, mesh: Mesh, at: Vector3, r: float, sd: float) -> ArrayMesh:
	if not _gibs.has(k):
		_gibs[k] = bite(mesh, Transform3D.IDENTITY, at, r, sd)
	return _gibs[k]


# ---------------------------------------------------------------- wounds with a shape

## Everything here is counted in the space of the wound: y points out of the body, x runs along the cut, the surface is at 0.
## w: tf (that space), L and W (half length and half width), D (depth), cut (opens the skin, or only dents it), back (how
## far down the near side of the body goes), lip (how far the edges stand up), sd (a number that makes its shape)

static var _native = null


## the same work as machine code, or null when hermitage.dll is missing
static func fast():
	if not _native and not S.plain and ClassDB.class_exists("HermitSolver"):
		_native = ClassDB.instantiate("HermitSolver")
	return null if S.plain else _native


## how far the surface goes in at this spot
static func _deep(w: Dictionary, p: Vector3) -> float:
	var far := smoothstep(-w.back, -w.back * .55, p.y)
	if far <= 0.0:
		return 0.0
	var x: float = p.x / w.L
	if w.cut:
		var e := 1.0 - x * x
		if e <= 0.0:
			return 0.0
		var o: float = (absf(p.z) - w.W * e) / (w.W * .9)
		return -w.lip * e * exp(-o * o) * far if o > 0.0 else 0.0
	var z: float = p.z / w.W
	# broken bone does not give way in a perfect circle
	var a := atan2(z, x)
	var q: float = sqrt(x * x + z * z) * (1.0 + w.rough * (.16 * sin(a * 3.0 + w.sd) + .1 * sin(a * 5.0 - w.sd * 2.0)))
	if q >= 1.5:
		return 0.0
	if q >= 1.0:
		return -w.lip * sin((q - 1.0) * TAU) * far if q < 1.5 else 0.0
	var h: float = (1.0 - q * q) * (1.0 - q * q)
	return w.D * h * (1.0 + w.rough * .22 * sin(x * 7.0 + w.sd) * sin(z * 6.0 + w.sd * 3.0)) * far


static func _split(w: Dictionary, a: Vector3, b: Vector3) -> bool:
	if a.y < -w.back and b.y < -w.back:
		return false
	if b < a: # both neighbours of an edge must come to the same answer, or the skin gets cracks
		var c := a
		a = b
		b = c
	var p := Vector2(a.x / w.sx, a.z / w.sz)
	var d := Vector2(b.x / w.sx, b.z / w.sz) - p
	var l := d.length_squared()
	if l < w.fine:
		return false
	return (p + d * clampf(-p.dot(d) / l, 0.0, 1.0)).length_squared() < 2.25


## presses a dent into a mesh, or opens a cut in it. Returns [what is left of the surface, the flesh inside the cut or null],
## or nothing when the wound is somewhere else. tf: where the mesh is in the body part
static func carve(mesh: Mesh, tf: Transform3D, w: Dictionary) -> Array:
	var M: Transform3D = (w.tf as Transform3D).affine_inverse() * tf
	w.sx = w.L if w.cut else w.L * 1.1
	w.sz = w.W * 1.6 if w.cut else w.W * 1.1
	w.fine = .16 if w.cut else .12
	var rx: float = w.sx * 1.5
	var rz: float = w.sz * 1.5
	if not (M * mesh.get_aabb()).intersects(AABB(Vector3(-rx, -w.back, -rz), Vector3(rx * 2.0, w.back + 1.0, rz * 2.0))):
		return []
	var raw := raw_of(mesh)
	var ix: PackedInt32Array = raw[2]
	var sharp_ = fast()
	if sharp_:
		var c: PackedColorArray = raw[3] if raw.size() > 3 else PackedColorArray()
		var B := M.basis
		var o := M.origin
		var got: Vector3 = sharp_.go(S.CARVE, raw[0], raw[0].size(), raw[1], ix, ix.size(), c, c.size(), PackedFloat32Array([w.L, w.W, w.D, w.back, w.lip, w.rough, w.sd, w.sx, w.sz, w.fine, float(w.cut), float(w.get("inner", false)), float(w.get("bone", false)),
			B.x.x, B.x.y, B.x.z, B.y.x, B.y.y, B.y.z, B.z.x, B.z.y, B.z.z, o.x, o.y, o.z]))
		if got.x == 0.0:
			return []
		var l := [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), PackedColorArray(), PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		for i in 7:
			l[i].resize(int([got.x, got.x, got.y, got.x if c.size() > 0 else 0.0, got.z, got.z, got.z][i]))
		sharp_.go(S.CARVED, l)
		return [_indexed(l[0], l[1], l[2], l[3] if c.size() > 0 else null), _indexed(l[4], l[5], PackedInt32Array(range(l[4].size())), l[6]) if got.z > 0.0 else null]
	var v: PackedVector3Array = raw[0].duplicate()
	var ns: PackedVector3Array = raw[1].duplicate()
	var col = raw[3].duplicate() if raw.size() > 3 else null
	var p: PackedVector3Array = M * v
	# which corners lie on which side of the wound: a triangle is far away when all three lie on the same side of it
	var side := PackedByteArray()
	side.resize(p.size())
	for i in p.size():
		var q := p[i]
		side[i] = (1 if q.x < -rx else 2 if q.x > rx else 0) | (4 if q.z < -rz else 8 if q.z > rz else 0) | (16 if q.y < -w.back else 0)
	var out := PackedInt32Array()
	var tri := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		var a := ix[t]
		var b := ix[t + 1]
		var c := ix[t + 2]
		if side[a] & side[b] & side[c]:
			out.append(a)
			out.append(b)
			out.append(c)
		else:
			tri.append(a)
			tri.append(b)
			tri.append(c)
	if tri.is_empty():
		return []
	var n1 := p.size()
	var mids := {}
	var mid := func(a: int, b: int) -> int:
		var k := (a << 32) | b if a < b else (b << 32) | a
		if mids.has(k):
			return mids[k]
		var r := -1
		if _split(w, p[a], p[b]):
			r = p.size()
			p.append((p[a] + p[b]) * .5)
			v.append((v[a] + v[b]) * .5)
			ns.append((ns[a] + ns[b]).normalized())
			if col != null:
				col.append(col[a].lerp(col[b], .5))
		mids[k] = r
		return r
	for pass_ in 7:
		var next := PackedInt32Array()
		var more := false
		for t in range(0, tri.size(), 3):
			var a := tri[t]
			var b := tri[t + 1]
			var c := tri[t + 2]
			var ab: int = mid.call(a, b)
			var bc: int = mid.call(b, c)
			var ca: int = mid.call(c, a)
			var k := int(ab >= 0) + int(bc >= 0) + int(ca >= 0)
			if k == 0:
				# nothing left to do here
				next.append_array([a, b, c])
				continue
			more = true
			if k == 3:
				next.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
				continue
			# turn it until the first side is split, and with two of them the second one too
			while ab < 0 or (k == 2 and bc < 0):
				var a0 := a
				a = b
				b = c
				c = a0
				var m0 := ab
				ab = bc
				bc = ca
				ca = m0
			if k == 1:
				next.append_array([a, ab, c, ab, b, c])
			else:
				next.append_array([ab, b, bc, a, ab, bc, a, bc, c])
		tri = next
		if not more:
			break
	var back: Transform3D = M.affine_inverse()
	var nb: Basis = M.basis.inverse().transposed()
	var nback: Basis = back.basis.inverse().transposed()
	var fv := PackedVector3Array()
	var fn := PackedVector3Array()
	var fc := PackedColorArray()
	if w.cut:
		tri = _open(w, tri, p, v, ns, col, fv, fn, fc)
	# now everything moves
	var done := PackedByteArray()
	done.resize(p.size())
	var e: float = minf(w.L, w.W) * .06
	for i in tri:
		if done[i]:
			continue
		done[i] = 1
		var q := p[i]
		var h := _deep(w, q)
		var gx := (_deep(w, q + Vector3(e, 0, 0)) - h) / e
		var gz := (_deep(w, q + Vector3(0, 0, e)) - h) / e
		if h == 0.0 and gx == 0.0 and gz == 0.0:
			continue
		v[i] = back * Vector3(q.x, q.y - h, q.z)
		var n := (nb * ns[i]).normalized()
		ns[i] = (nback * (n + Vector3(gx, 0, gz) * maxf(0.0, n.y))).normalized()
	out.append_array(tri)
	var red: ArrayMesh = null
	if fv.size() > 0 and w.get("inner", false):
		red = _flesh_mesh(back * fv, nback, fn, fc)
	return [_indexed(v, ns, out, col), red]


## takes the inside of the cut out of the surface. What was there becomes the two walls of a groove
static func _open(w: Dictionary, tri: PackedInt32Array, p: PackedVector3Array, v: PackedVector3Array, ns: PackedVector3Array, col, fv: PackedVector3Array, fn: PackedVector3Array, fc: PackedColorArray) -> PackedInt32Array:
	var rest := PackedInt32Array()
	var g := PackedFloat32Array()
	g.resize(p.size())
	for i in tri:
		var x: float = p[i].x / w.L
		g[i] = absf(p[i].z) - w.W * (1.0 - x * x)
	var rim := {}
	for t in range(0, tri.size(), 3):
		var a := tri[t]
		var b := tri[t + 1]
		var c := tri[t + 2]
		var k := int(g[a] < 0.0) + int(g[b] < 0.0) + int(g[c] < 0.0)
		if k == 0 or minf(p[a].y, minf(p[b].y, p[c].y)) < -w.back * .8:
			rest.append(a)
			rest.append(b)
			rest.append(c)
			continue
		var outer := PackedInt32Array()
		var inner := PackedVector3Array()
		for j in 3:
			var i0 := tri[t + j]
			var i1 := tri[t + (j + 1) % 3]
			if g[i0] >= 0.0:
				outer.append(i0)
			else:
				inner.append(p[i0])
			if (g[i0] >= 0.0) != (g[i1] >= 0.0):
				var key := (i0 << 32) | i1 if i0 < i1 else (i1 << 32) | i0
				if not rim.has(key):
					var lo := mini(i0, i1)
					var hi := maxi(i0, i1)
					var u := g[lo] / (g[lo] - g[hi])
					rim[key] = p.size()
					p.append(p[lo].lerp(p[hi], u))
					v.append(v[lo].lerp(v[hi], u))
					ns.append(ns[lo].lerp(ns[hi], u).normalized())
					if col != null:
						col.append(col[lo].lerp(col[hi], u))
				outer.append(rim[key])
				inner.append(p[rim[key]])
		for j in range(1, outer.size() - 1):
			rest.append_array([outer[0], outer[j], outer[j + 1]])
		if not w.get("inner", false):
			continue
		# the two walls meet at the bottom, exactly along the middle
		for way in [1.0, -1.0]:
			var half := PackedVector3Array()
			for j in inner.size():
				var q0 := inner[j]
				var q1 := inner[(j + 1) % inner.size()]
				if q0.z * way >= 0.0:
					half.append(q0)
				if (q0.z >= 0.0) != (q1.z >= 0.0) and q0.z != q1.z:
					half.append(q0.lerp(q1, q0.z / (q0.z - q1.z)))
			if half.size() < 3:
				continue
			var low := PackedVector3Array()
			var c0 := PackedColorArray()
			for q in half:
				var x: float = q.x / w.L
				var e := maxf(0.0, 1.0 - x * x)
				var s := clampf(1.0 - absf(q.z) / maxf(1e-5, w.W * e), 0.0, 1.0)
				low.append(Vector3(q.x, q.y + w.lip * e * (1.0 - s) - w.D * e * s, q.z))
				# a pale rim of fat, red meat, and hardly any light at the bottom, unless there is bone
				var cc: Color = Color(.6, .25, .16).lerp(Color(.46, .02, .02), smoothstep(0.0, .2, s)).lerp(Color(.19, .006, .008), smoothstep(.45, 1.0, s) * minf(1.0, e * 1.4))
				if w.get("bone", false):
					cc = cc.lerp(Color(.7, .6, .42), smoothstep(.62, .8, s) * smoothstep(.35, .7, e))
				c0.append(cc)
			for j in range(1, half.size() - 1):
				var n := (low[j + 1] - low[0]).cross(low[j] - low[0])
				if n.length_squared() < 1e-16:
					continue
				n = n.normalized()
				for m in [0, j, j + 1]:
					fv.append(low[m])
					fn.append(n if n.y > 0.0 else -n)
					fc.append(c0[m])
	return rest


static func _flesh_mesh(vs: PackedVector3Array, nb: Basis, fn: PackedVector3Array, fc: PackedColorArray) -> ArrayMesh:
	var ns := PackedVector3Array()
	for n in fn:
		ns.append((nb * n).normalized())
	return _indexed(vs, ns, PackedInt32Array(range(vs.size())), fc)


static func _indexed(vs: PackedVector3Array, ns: PackedVector3Array, ix: PackedInt32Array, col = null) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_INDEX] = ix
	if col != null and col.size() > 0 and col[0].b > 1.5: # not a colour: the place in a painted skin. This way every wound carries it along
		var uv := PackedVector2Array()
		uv.resize(col.size())
		for i in col.size():
			uv[i] = Vector2(col[i].r, col[i].g)
		a[Mesh.ARRAY_TEX_UV] = uv
	elif col != null:
		a[Mesh.ARRAY_COLOR] = col
	var mesh := ArrayMesh.new()
	if ix.size() > 0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.set_meta("raw", [vs, ns, ix, col] if col != null else [vs, ns, ix])
	return mesh


## the inside of a cut
static func raw_meat(deep := false) -> StandardMaterial3D:
	if deep: # inside a skull: the skin right over it would throw a dotted shadow
		return shadeless(raw_meat())
	if not _mats.has("raw meat"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = .55
		m.metallic_specular = .12
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["raw meat"] = m
	return _mats["raw meat"]


## the same, but no shadow falls on it
static func shadeless(m: StandardMaterial3D) -> StandardMaterial3D:
	if not m.has_meta("shadeless"):
		var c: StandardMaterial3D = m.duplicate()
		c.disable_receive_shadows = true
		m.set_meta("shadeless", c)
	return m.get_meta("shadeless")


## the same mesh, d thinner all round
static func sunk(mesh: Mesh, d: float) -> ArrayMesh:
	var a := raw_of(mesh)
	var v: PackedVector3Array = a[0].duplicate()
	for i in v.size():
		v[i] -= a[1][i] * d
	return _indexed(v, a[1], a[2], null)


## where a line from o along d meets a mesh: how far, or -1
static func meets(mesh: Mesh, tf: Transform3D, o: Vector3, d: Vector3) -> float:
	var raw := raw_of(mesh)
	var ix: PackedInt32Array = raw[2]
	if fast():
		var to := tf.affine_inverse() # nothing in a body is scaled unevenly enough to matter
		return fast().go(S.MEETS, raw[0], raw[0].size(), ix, ix.size(), to * o, to.basis * d)
	var v: PackedVector3Array = tf * (raw[0] as PackedVector3Array)
	var best := -1.0
	for t in range(0, ix.size(), 3):
		var q = Geometry3D.ray_intersects_triangle(o, d, v[ix[t]], v[ix[t + 1]], v[ix[t + 2]])
		if q != null:
			var l: float = o.distance_to(q)
			if best < 0.0 or l < best:
				best = l
	return best


## where something was torn off: raw meat, a white bone, ragged skin. y points out of the wound
static func stump(r: float, bone: float, skin: Material = null) -> Node3D:
	var g := Node3D.new()
	add(g, rock(int(r * 977.0)), flesh(0), Vector3(0, -r * .1, 0), Vector3.ZERO, Vector3(r, r * .42, r))
	for i in 7:
		var a := i * TAU / 7 + r * 31.0
		var l := r * (.5 + .5 * fposmod(sin(i * 47.3 + r * 99.0) * 43.7, 1.0))
		add(g, cyl(0.0, r * .3, l, 4), flesh(i + 1) if i % 3 or not skin else skin, Vector3(cos(a) * r * .8, l * .25, sin(a) * r * .8), Vector3(sin(a) * .5, 0, -cos(a) * .5))
	if bone > 0.0:
		add(g, cyl(bone * .55, bone, r * .9, 7), mat(0xd9c9a6, "bone"), Vector3(r * .08, r * .35, 0), Vector3(.12, 0, .1))
		add(g, ball(bone * .5, 6), flesh(3), Vector3(r * .04, r * .8, r * .05))
	return g


## pieces that lie about afterwards, sized for a man
static func gib(g: Node3D, what: String, s: float) -> void:
	var bone := mat(0xd9c9a6, "bone")
	var o := Node3D.new()
	o.scale = Vector3.ONE * s
	g.add_child(o)
	var i0 := int(s * 53.0)
	match what:
		"half": # scraps.gd puts the real piece there
			pass
		"skull":
			var n := i0 % 3
			var shell := _shell("skull%d" % n, ball(.09, 14), Vector3(-.05, -.03, 0), .1, n * 2.0)
			add(o, shell, both(bone), Vector3(-.03, 0, 0))
			add(o, shell, both(flesh(1)), Vector3(-.03, 0, 0), Vector3.ZERO, Vector3.ONE * .93)
			add(o, _shell("scalp%d" % n, ball(.094, 14), Vector3(-.06, -.04, .02), .125, n * 3.0), both(mat(0x241c16, "cloth")), Vector3(-.03, 0, 0))
		"jaw":
			for z in [-1, 1]:
				add(o, box(.075, .022, .014), bone, Vector3(-.01, 0, z * .034), Vector3(0, z * .3, .1))
			add(o, box(.02, .026, .05), bone, Vector3(.032, 0, 0))
			for i in 7:
				add(o, box(.008, .012, .007), mat(0xcfc3a0, "bone"), Vector3(.036 - absf(i - 3) * .006, .017, (i - 3) * .0085))
			add(o, ball(.03, 8), flesh(2), Vector3(-.015, .004, 0), Vector3.ZERO, Vector3(1.5, .35, .8))
		"eye":
			add(o, ball(.0125, 10), mat(0xcfc6b4, "bone"))
			add(o, ball(.0062, 8), mat([0x39505a, 0x3b2a1a, 0x40523a][i0 % 3], "bone"), Vector3(.0078, 0, 0))
			add(o, ball(.0032, 6), mat(0x080606, "bone"), Vector3(.0122, 0, 0))
			add(o, cyl(.0012, .004, .034, 5), flesh(1), Vector3(-.024, -.002, 0), Vector3(0, .3, PI / 2))
		"teeth":
			for i in 2 + i0 % 4:
				add(o, box(.008, .013, .007), mat(0xcfc3a0, "bone"), Vector3(.011 * sin(i * 2.1), .006, (i - 1.5) * .0095), Vector3(i * .7, i, .2 * i))
			add(o, rock(i0 % 6), flesh(i0 % 4), Vector3(-.004, -.004, 0), Vector3.ZERO, Vector3(.02, .009, .024))
		"brain":
			for z in [-1, 1]:
				add(o, rock(z + 3), mat(0xa86a64, "flesh"), Vector3(0, 0, z * .024), Vector3.ZERO, Vector3(.052, .036, .028))
			add(o, ball(.018, 7), flesh(0), Vector3(-.04, -.02, 0))
		"heart":
			add(o, rock(4), mat(0x7a1420, "flesh"), Vector3.ZERO, Vector3.ZERO, Vector3(.052, .04, .038))
			for i in 3:
				add(o, cyl(.009, .012, .045, 6), mat(0x9c5048, "flesh"), Vector3(-.045, .012 - i * .012, (i - 1) * .016), Vector3(0, 0, PI / 2 + (i - 1) * .4))
		"guts":
			for i in 4:
				add(o, _ring(.035 + i * .006, .068 + i * .008), mat([0xa8685c, 0x96544c, 0xb07468, 0x8a3c3a][i], "flesh"), Vector3((i - 1.5) * .05, .012 * (i % 2), sin(i * 2.1) * .04), Vector3(i * .5 - .6, 0, i * .35 - .5))
			add(o, cyl(.014, .016, .2, 7), mat(0x96544c, "flesh"), Vector3(.13, -.01, .03), Vector3(PI / 2, .8, 0))
		"shell", "rib", "bone":
			bone = mat(0x8a8470, "bone") # old and dirty, from a skeleton
			var n := i0 % 2
			if what == "shell":
				add(o, _shell("skull%d" % (i0 % 3), ball(.09, 14), Vector3(-.05, -.03, 0), .1, i0 % 3 * 2.0), both(bone), Vector3(-.03, 0, 0))
				return
			if what == "rib":
				for i in 2 + n:
					add(o, _shell("rib%d" % i, _ring(.088, .106), Vector3(-.09, 0, -.03), .11, i * 1.7), both(bone), Vector3(-.02, (i - 1) * .045, 0), Vector3(0, i * .5, 0))
				return
			add(o, cyl(.0, .013, .07 + .03 * n, 5), bone, Vector3(.02, 0, 0), Vector3(0, 0, -PI / 2))
			add(o, cyl(.013, .016, .07, 6), bone, Vector3(-.045, 0, 0), Vector3(0, 0, -PI / 2))
			if n:
				add(o, ball(.024, 7), bone, Vector3(-.085, 0, 0), Vector3.ZERO, Vector3(.8, .9, 1.15))
		"ribs":
			for i in 4:
				add(o, _shell("rib%d" % i, _ring(.088, .106), Vector3(-.09, 0, -.03), .11, i * 1.7), both(bone), Vector3(-.02, (i - 1.5) * .045, 0))
			add(o, rock(1), flesh(1), Vector3(.075, 0, .02), Vector3.ZERO, Vector3(.022, .09, .07))
		_:
			add(o, rock(i0), flesh(i0), Vector3.ZERO, Vector3.ZERO, Vector3(.07, .04, .05))
			add(o, rock(i0 + 2), flesh(i0 + 1), Vector3(.03, .01, .02), Vector3.ZERO, Vector3(.045, .035, .04))
			if i0 % 2:
				add(o, cyl(.009, .012, .13, 6), bone, Vector3(-.02, .012, 0), Vector3(.4, 0, 1.3))


static func _ring(a: float, b: float) -> Mesh:
	var k := "ring%.3f %.3f" % [a, b]
	if not _gibs.has(k):
		var t := TorusMesh.new()
		t.inner_radius = a
		t.outer_radius = b
		t.rings = 14
		t.ring_segments = 6
		_gibs[k] = t
	return _gibs[k]


## a flat board with a curved outline, rows of [height, half width], a little bent like a real shield
static func plate(rows: Array, thick: float, inset: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var at := func(i: int, j: int, s: float) -> Vector3:
		var z: float = maxf(.004, rows[i][1] - inset) * (j / float(n) * 2.0 - 1.0)
		var y: float = rows[i][0] - (inset if i == 0 else -inset if i == rows.size() - 1 else 0.0)
		return Vector3(s * thick * .5 - z * z * .9, y, z)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
		for v in [a, c, b, a, d, c]:
			st.add_vertex(v)
	for i in rows.size() - 1:
		for j in n:
			quad.call(at.call(i, j, 1.0), at.call(i, j + 1, 1.0), at.call(i + 1, j + 1, 1.0), at.call(i + 1, j, 1.0))
			quad.call(at.call(i, j + 1, -1.0), at.call(i, j, -1.0), at.call(i + 1, j, -1.0), at.call(i + 1, j + 1, -1.0))
		quad.call(at.call(i, n, 1.0), at.call(i, n, -1.0), at.call(i + 1, n, -1.0), at.call(i + 1, n, 1.0))
		quad.call(at.call(i, 0, -1.0), at.call(i, 0, 1.0), at.call(i + 1, 0, 1.0), at.call(i + 1, 0, -1.0))
	for j in n:
		quad.call(at.call(0, j, -1.0), at.call(0, j + 1, -1.0), at.call(0, j + 1, 1.0), at.call(0, j, 1.0))
	st.generate_normals()
	return st.commit()


static func shield(g: Node3D, kind: String, col: int) -> void:
	var r: float = R.SHIELD[kind].R
	var iron := mat(0x7e858b, "metal")
	if kind == "heater":
		var rows := [[.38, .2], [.3, .27], [.18, .265], [.05, .25], [-.08, .215], [-.2, .165], [-.3, .105], [-.4, .03]]
		add(g, plate(rows, .032, 0.0), iron)
		add(g, plate(rows, .044, .02), mat(col, "cloth"))
		add(g, box(.03, .6, .045), mat(0xb9ac8a), Vector3(.005, 0, 0))
		add(g, box(.03, .045, .42), mat(0xb9ac8a), Vector3(.005, .12, 0))
		return
	add(g, cyl(r, r, .02, 24), iron if kind == "buckler" else mat(col), Vector3.ZERO, LIE)
	var ring := TorusMesh.new()
	ring.inner_radius = r - .012
	ring.outer_radius = r + .012
	add(g, ring, mat(0x565c62, "metal"), Vector3.ZERO, LIE)
	add(g, ball(.085), iron, Vector3(.005, 0, 0), Vector3.ZERO, Vector3(.7, 1, 1))


# ---------------------------------------------------------------- bodies made of rings

## the shape of a grown man, bottom to top: [height, half depth, half width, forward]
## the outline of a man: height, radius forward and sideways, middle forward and (right arm and leg) sideways.
## Measured on models/men.res; clothes and armour are this, a little bigger
const SHAPE := {
	head = [[-.215, .05, .062, -.03], [-.15, .05, .055, -.022], [-.118, .068, .056, -.004], [-.1, .082, .06, .012], [-.06, .094, .069, .008], [-.01, .1, .074, 0], [.05, .106, .078, -.006], [.1, .096, .072, -.01], [.135, .066, .05, -.012], [.15, .03, .022, -.012], [.153, 0, 0, -.012]],
	chest = [[-.235, .077, .112, .034], [-.19, .111, .162, .034], [-.14, .119, .165, .031], [-.09, .137, .188, .021], [-.04, .151, .211, .012], [.01, .159, .237, .007], [.06, .168, .263, .001], [.11, .160, .267, -.007], [.16, .136, .257, -.018], [.2, .098, .228, -.031], [.235, .088, .175, -.016], [.265, .082, .100, -.004]],
	belly = [[-.2, .091, .112, .011], [-.16, .120, .171, .011], [-.12, .132, .201, .011], [-.08, .136, .208, .010], [-.04, .132, .193, .012], [0, .129, .181, .018], [.04, .122, .170, .027], [.08, .111, .163, .036], [.13, .111, .162, .034]],
	upperarm = [[-.18, .057, .048, .003, .038], [-.14, .059, .053, .002, .041], [-.1, .062, .055, .001, .034], [-.05, .075, .065, -.002, .028], [0, .079, .072, -.006, .020], [.05, .107, .088, .003, .001], [.1, .110, .082, 0, -.008], [.15, .105, .074, -.001, -.016], [.185, .087, .058, -.008, -.027], [.215, .05, .04, 0, -.035], [.232, 0, 0, 0, -.035]],
	forearm = [[-.222, .048, .039, .002, -.002], [-.19, .066, .059, -.006, -.009], [-.155, .064, .055, .002, -.001], [-.12, .058, .045, .003, .014], [-.09, .041, .032, .004, .029], [-.05, .043, .036, .007, .028], [0, .048, .047, .009, .025], [.05, .054, .058, .012, .017], [.1, .056, .063, .013, .014], [.15, .057, .057, .011, .010], [.185, .056, .049, .011, .011]],
	thigh = [[-.26, .063, .053, -.012, .014], [-.21, .074, .060, -.005, .010], [-.16, .078, .063, .006, .004], [-.1, .077, .065, .006, .004], [-.04, .083, .074, .010, .002], [.02, .092, .082, .011, .000], [.08, .097, .093, .009, -.002], [.14, .103, .098, .003, -.002], [.2, .108, .093, -.004, .002], [.235, .086, .069, .002, .021]],
	shin = [[-.21, .048, .044, .002, 0], [-.17, .062, .042, .017, .005], [-.13, .062, .044, .007, .010], [-.09, .052, .041, -.005, .012], [-.04, .053, .044, -.016, .019], [.01, .054, .050, -.021, .018], [.06, .063, .060, -.026, .017], [.11, .071, .069, -.029, .017], [.16, .072, .069, -.029, .015], [.21, .069, .062, -.019, .014], [.25, .066, .055, -.012, .014]],
}
const FOOT := [[-.1, 0, 0, 0], [-.092, .03, .028, 0], [-.06, .045, .04, 0], [.02, .042, .043, -.002], [.1, .03, .05, .012], [.155, .018, .034, .022], [.17, 0, 0, .024]]


static func _gs(d: float, r: float) -> float:
	return exp(-d * d / (r * r))


static func _face(p: Vector3, c: float, s: float) -> Vector3:
	var x := p.x
	var y := p.y
	var z := p.z
	if c > 0.0:
		x += .034 * _gs(z, .013) * maxf(0, _gs(y + .022, .022) + .5 * _gs(y - .005, .02))
		x += .011 * _gs(y - .04, .014) * _gs(absf(z) - .028, .03)
		x -= .015 * _gs(y - .018, .013) * _gs(absf(z) - .031, .015)
		x += .008 * _gs(y + .02, .022) * _gs(absf(z) - .05, .014)
		x -= .006 * _gs(y + .068, .005) * _gs(z, .022)
		x += .012 * _gs(y + .1, .014) * _gs(z, .022)
	if absf(s) > .9:
		z += signf(s) * .012 * _gs(y + .005, .022) * _gs(p.x + .012, .018)
	return Vector3(x, y, z)


static func loft(k: Array, n := 16, rows := 0, size := Vector3.ONE, face := false) -> ArrayMesh:
	var id := "%d %d %d %d %d" % [k.hash(), n, rows, hash(size), int(face)]
	if not _shapes.has(id):
		_shapes[id] = _loft(k, n, rows, size, face)
	return _shapes[id]


## the outline of this very part: the left side is the right one mirrored
static func shape(part_: String, build := "") -> Array:
	var n := R.base(part_)
	var k: Array = SHAPE[n] if build == "" or n == "head" else measures(build).shape[n]
	return k.map(func(r): return [r[0], r[1], r[2], r[3], -r[4]] if r.size() > 4 else r) if part_.ends_with("_L") else k


static func _loft(k: Array, n: int, rows: int, size: Vector3, face: bool) -> ArrayMesh:
	var m := rows if rows > 0 else k.size() * 2
	var ps := PackedVector3Array()
	for i in m:
		var t := i / float(m - 1) * (k.size() - 1)
		var a := mini(k.size() - 2, int(t))
		var f := t - a
		var q := [0.0, 0.0, 0.0, 0.0, 0.0]
		for j in k[0].size():
			var p0: float = k[maxi(0, a - 1)][j]
			var p1: float = k[a][j]
			var p2: float = k[a + 1][j]
			var p3: float = k[mini(k.size() - 1, a + 2)][j]
			q[j] = p1 + (p2 - p1) * f if j == 0 else .5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f * f * f)
		for j in n:
			var b := j / float(n) * TAU + PI
			var p := Vector3(q[3] + maxf(0, q[1]) * cos(b), q[0], q[4] + maxf(0, q[2]) * sin(b))
			ps.append((_face(p, cos(b), sin(b)) if face else p) * size)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in ps:
		st.add_vertex(p)
	for i in m - 1:
		for j in n:
			var a := i * n + j
			var b := i * n + (j + 1) % n
			for x in [a, b, a + n, a + n, b, b + n]:
				st.add_index(x)
	st.generate_normals()
	var arr := st.commit_to_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.set_meta("raw", [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX]])
	return mesh


static func grow(k: Array, d: float) -> Array:
	return k.map(func(r): return [r[0], r[1] + d, r[2] + d] + r.slice(3))


static func slice(k: Array, a: float, b: float) -> Array:
	var at := func(y: float) -> Array:
		for i in k.size() - 1:
			if k[i][0] <= y and k[i + 1][0] >= y:
				var f: float = (y - k[i][0]) / maxf(1e-6, k[i + 1][0] - k[i][0])
				var o := []
				for j in k[i].size():
					o.append(lerpf(k[i][j], k[i + 1][j], f))
				return o
		var e: Array = k[0] if y < k[0][0] else k[-1]
		return [y] + e.slice(1)
	return [at.call(a)] + k.filter(func(r): return r[0] > a and r[0] < b) + [at.call(b)]


static func both(m: StandardMaterial3D, rough := 0.0) -> StandardMaterial3D:
	var k := "b%d %.2f" % [m.get_instance_id(), rough]
	if _mats.has(k):
		return _mats[k]
	var c := m.duplicate() as StandardMaterial3D
	_mats[k] = c
	if rough > 0.0:
		c.roughness = rough * (1.0 - _wet * .5)
		c.set_meta("dry", rough)
	c.cull_mode = BaseMaterial3D.CULL_DISABLED
	return c


## the armour of one slot on one body part: shells grown from the body itself, so they fit
static func armour(slot: String, kind: String, part_: String, build := "") -> Node3D:
	var g := Node3D.new()
	var n := R.base(part_)
	var k := shape(part_, build)
	# what hangs over the hips does not follow the belly where it narrows between the legs
	var at := func(y: float, q: float) -> Array:
		var l := maxf(y, -.1) if n == "belly" else y
		return [y] + grow(slice(k, l, l), q)[0].slice(1)
	var p := kind == "plate"
	var m := both(mat(0x8a9096 if p else 0x5d6166 if kind == "chain" else 0x4a3222, "cloth" if kind == "leather" else "metal"), .75 if kind == "chain" else 0.0)
	var trim := both(mat(0x43474b, "metal") if p else mat(0x1d140e, "cloth"))
	var d := .024 if p else .02
	var sh := func(a: float, b: float, q: float, mm: Material, rows := 8): add(g, loft(grow(slice(k, a, b), q), 18, rows), mm)
	match slot:
		"head":
			if p:
				# the fat head has a neck like a bull
				var low := [[-.165, .157, .136, -.018], [-.1, .163, .136, -.02], [-.04, .156, .124, -.014]] if build == "fat" else [[-.165, .128, .108, .006], [-.1, .132, .11, .01]]
				add(g, loft(low + [[0, .147, .116, -.007] if build == "fat" else [0, .134, .108, .006], [.09, .128, .102, 0], [.135, .112, .09, 0], [.158, .07, .055, 0], [.165, 0, 0, 0]], 20, 20), m)
				var dark := mat(0x050505, "flat")
				for s in [-1, 1]:
					add(g, box(.02, .012, .062), dark, Vector3(.128, .02, s * .042), Vector3(0, -s * .32, 0))
					for i in 6:
						add(g, box(.02, .006, .006), dark, Vector3(.13, -.05 - (i / 2) * .022, s * (.03 + (i % 2) * .022)), Vector3(0, -s * .3, 0))
				add(g, box(.012, .2, .018), mat(0x6d5a2e, "metal"), Vector3(.142, -.03, 0))
			elif kind == "chain":
				var fat := build == "fat"
				add(g, loft([[-.2, .16, .2, -.02], [-.15, .13, .136, -.025], [-.12, .125, .13, -.02]] if fat else [[-.2, .15, .17, -.02], [-.15, .1, .11, -.02], [-.12, .098, .092, -.012]], 20, 8), m)
				add(g, loft(grow(slice(k, .062, .153), .02), 20, 10), m)
				add(g, loft([[-.13, .11, .13, -.055], [-.08, .113, .132, -.06], [-.03, .1, .116, -.062], [.07, .084, .106, -.052]] if fat else [[-.12, .078, .098, -.056], [-.06, .08, .1, -.057], [-.02, .076, .11, -.057], [.07, .082, .106, -.052]], 20, 10), m)
			else:
				sh.call(.056, .153, .032, m, 10)
				sh.call(.05, .07, .037, trim, 3)
		"chest":
			if n == "chest":
				sh.call(-.2 if p else -.235 if build != "fat" else -.27, .262 if p else .265, d, m, 18)
				sh.call(-.2, -.17, d + .008, trim, 3)
				if p:
					sh.call(.24, .264, d + .006, trim, 3)
			elif n == "belly":
				if p:
					for i in 5:
						var y := .075 - i * .062
						add(g, loft([at.call(y - .075, .03 + i * .006), at.call(y - .03, .036 + i * .006), at.call(y, .026 + i * .004)], 20, 5), trim if i % 2 else m)
				else:
					add(g, loft([at.call(-.3, .066), at.call(-.19, .05), at.call(-.08, .032), at.call(.02, .024), at.call(.1, .018 if build != "fat" else .03)], 20, 10), m)
					add(g, loft([at.call(-.035, .034), at.call(-.01, .038), at.call(.015, .03)], 18, 4), trim)
			elif n == "upperarm":
				if p:
					sh.call(-.095, .045, .02, m)
					for i in 3:
						add(g, loft([at.call(.005 + i * .05, .034 + i * .004), at.call(.05 + i * .05, .034), at.call(.09 + i * .055, .018)], 16, 6), trim if i % 2 else m)
				else:
					sh.call(0.0 if kind == "leather" else -.095, .232, .02, m, 12)
		"hands":
			if p:
				sh.call(-.09, .1, .016, m)
				add(g, loft([at.call(-.125, .014), at.call(-.085, .024), at.call(-.055, .032)], 14, 5), trim)
				for i in 4:
					add(g, loft(grow(slice(k, -.145 - i * .024, -.115 - i * .024), .013 - i * .001), 14, 4), trim if i % 2 else m)
			else:
				sh.call(-.22, -.09 if kind == "leather" else .1, .01, m, 14)
		"legs":
			if n == "thigh":
				sh.call(-.14 if p else -.255, .2 if p else .235, .021, m)
				if p:
					add(g, loft([at.call(-.285, .018), at.call(-.23, .032), at.call(-.17, .028), at.call(-.14, .02)], 16, 8), trim)
			else:
				sh.call(-.16, .13 if p else .235, .018, m)
		"feet":
			add(g, loft([at.call(-.205, .018), at.call(-.14, .02), at.call(-.1, .026)], 14, 5), m)
	return g


static func foot(size: float, m: Material) -> Node3D:
	var g := Node3D.new()
	add(g, loft(FOOT, 12, 0, Vector3(size, size, size)), m, Vector3(.005, 0, 0) * size, Vector3(0, 0, -PI / 2))
	return g


static func blood_tex() -> Texture2D:
	return _splat("blood", 0)


## a fine splash from somebody else
static func spots_tex() -> Texture2D:
	return _splat("spots", 3)


## blood on a weapon, thickest towards the point (+X)
static func gore() -> ShaderMaterial:
	if not _noise.has("gore"):
		var s := Shader.new()
		s.code = """shader_type spatial;
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
uniform float much = 0.0;
varying vec3 w;
void vertex() { w = VERTEX; }
void fragment() {
	// three sizes that never line up, or the blade gets stripes like a barber's pole
	float a = texture(n, vec2(w.x * .83 + .21, w.y * 4.1 + w.z * 3.3)).r * .45 + texture(n, vec2(w.x * 2.37 + .6, w.y * 7.7 - w.z * 5.1)).r * .33 + texture(n, vec2(w.x * 6.1, w.y * 13.0 + w.z * 9.0)).r * .22;
	a += clamp((w.x - .35) * .22, -.1, .12);
	float t = .92 - much * .42; // even a soaked blade shows some steel
	float k = smoothstep(t, t + .05, a);
	ALBEDO = mix(vec3(.085, .002, .004), vec3(.03, .0006, .001), smoothstep(t, t + .25, a));
	ROUGHNESS = .3;
	SPECULAR = .35;
	METALLIC = 0.0;
	ALPHA = k * .95;
}"""
		_noise["gore"] = s
	var m := ShaderMaterial.new()
	m.shader = _noise["gore"]
	m.set_shader_parameter("n", _tex("stone"))
	return m


static func gash_tex() -> Texture2D:
	return _splat("gash", 1)


static func smear_tex() -> Texture2D:
	return _splat("smear", 4)


static func bruise_tex() -> Texture2D:
	return _splat("bruise", 2)


## how: 0 blood that runs down (down is +y in the picture), 1 an open cut, 2 a bruise, 3 a splash of drops
static func _splat(k: String, how: int) -> Texture2D:
	if _noise.has(k):
		return _noise[k]
	var n := FastNoiseLite.new()
	n.frequency = .035
	n.fractal_octaves = 3
	var im := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	var runs := [[-.42, .35], [-.2, .8], [.02, .95], [.17, .6], [.4, .72]]
	for y in 128:
		for x in 128:
			var p := Vector2(x - 63.5, y - 63.5) / 63.5
			var w := n.get_noise_2d(x, y)
			var rim := smoothstep(1.0, .86, maxf(absf(p.x), absf(p.y)))
			var c := Color(0, 0, 0, 0)
			if how == 3:
				var w2 := n.get_noise_2d(x * 2.6 + 300.0, y * 2.6)
				c = Color(.22, .006, .01, clampf((w2 - .1 - p.length() * .3) * 11.0, 0, 1) * rim)
			elif how == 0:
				var a := clampf((.4 - (p * Vector2(.75, 1.15) + Vector2(0, .25)).length() + w * .22) * 9.0, 0, 1)
				for r in runs:
					var thick: float = .05 * (1.0 - .5 * clampf((p.y + .3) / (r[1] + .3), 0, 1)) + w * .015
					if p.y > -.3 and p.y < r[1]:
						a = maxf(a, clampf((thick - absf(p.x - r[0] - w * .06)) * 45.0, 0, 1))
					a = maxf(a, clampf((.05 - p.distance_to(Vector2(r[0], r[1]))) * 45.0, 0, 1))
				c = Color(.2 + w * .06, .006, .01, a * rim * .96)
			elif how == 4:
				# only the blood around a cut that has a real shape
				var d := absf(p.y + w * .2) / maxf(.05, (1.0 - p.x * p.x) * .5)
				c = Color(.2, .008, .012, clampf((1.5 - d + w) * 1.6, 0, .85) * rim)
			elif how == 1:
				# dark inside, wet flesh, then a torn red lip
				var d := absf(p.y + w * .12) / maxf(.03, (1.0 - p.x * p.x) * .6)
				if d < .38:
					c = Color(.03, 0, .003, 1)
				elif d < .72:
					c = Color(.42, .035, .035, 1).lerp(Color(.55, .16, .12, 1), clampf(w + .4, 0, 1))
				else:
					c = Color(.22, .008, .012, clampf((1.25 - d) * 3.0, 0, 1) * rim)
			else:
				c = Color(.17, .04, .12, clampf((.8 - p.length() + w * .4) * 1.6, 0, .8) * rim)
			im.set_pixel(x, y, c)
	im.generate_mipmaps()
	_noise[k] = ImageTexture.create_from_image(im)
	return _noise[k]


## makes blood shine as if it were wet
static func wet_tex() -> Texture2D:
	if not _noise.has("wet"):
		var im := Image.create(4, 4, false, Image.FORMAT_RGB8)
		im.fill(Color(1, .42, 0))
		_noise["wet"] = ImageTexture.create_from_image(im)
	return _noise["wet"]
