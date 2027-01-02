extends SceneTree
## Puts what cut_troll.py or cut_men.py wrote and the painted skins into one file in models/, the only one the game needs.
## godot --headless --path godot --script res://tools/build_model.gd -- troll.json troll TrollTexture.png
## godot --headless --path godot --script res://tools/build_model.gd -- men.json men BodyTexture.png HeadTextures.png FatBodyTexture.png MuscularBodyTexture.png SkinnyBodyTexture.png

const Mo := preload("res://scripts/models.gd")
const Builds := preload("res://scripts/builds.gd")


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var ims := []
	var names := []
	for i in range(2, a.size()):
		var im := Image.load_from_file(a[i])
		im.convert(Image.FORMAT_RGB8)
		ims.append(im)
		names.append(a[i].get_file().trim_suffix("BodyTexture.png").to_lower() if i > 3 else "")
	for b in names:
		if d.has(b + "_chest_bare"):
			_collar(d[b + "_chest_bare"], ims[names.find(b)])
	if d.has("chest_bare") and d.has("head_young"):
		for b in Builds.KINDS:
			_neck(d, d[(b + "_" if b != "" else "") + "chest_bare"], Builds.KINDS[b].heads)
	var r := Resource.new()
	for k in d:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		var im: Image = ims[1] if ims.size() > 1 and k.begins_with("head") else ims[0]
		for i in names.size():
			if names[i] != "" and k.begins_with(names[i] + "_"):
				im = ims[i]
		var sum := Color(0, 0, 0)
		for i in range(0, d[k].v.size(), 3):
			v.append(Vector3(d[k].v[i], d[k].v[i + 1], d[k].v[i + 2]))
			n.append(Vector3(d[k].n[i], d[k].n[i + 1], d[k].n[i + 2]))
			var t := Vector2(d[k].t[i / 3 * 2], d[k].t[i / 3 * 2 + 1])
			c.append(Color(t.x, t.y, 2.0))
			sum += im.get_pixel(clampi(int(t.x * im.get_width()), 0, im.get_width() - 1), clampi(int(t.y * im.get_height()), 0, im.get_height() - 1)).srgb_to_linear()
		var mesh := Mo._indexed(v, n, PackedInt32Array(d[k].i), c)
		mesh.set_meta("tone", sum / v.size()) # what colour it has on the whole
		if d[k].has("eye"):
			mesh.set_meta("eye", Vector3(d[k].eye[0], d[k].eye[1], d[k].eye[2]))
		r.set_meta(k, mesh)
	for i in ims.size():
		r.set_meta("skin_" + names[i] if names[i] != "" else "skin" + (str(i) if i else ""), ims[i].save_webp_to_buffer(true, .92))
		if names[i] != "":
			r.set_meta("build_" + names[i], _measure(d, names[i] + "_"))
	print("saved: ", ResourceSaver.save(r, "res://models/%s.res" % a[1], ResourceSaver.FLAG_COMPRESS), ", ", r.get_meta_list().size(), " pieces")
	quit()


## the skin at the collar has the rim of his white shirt on it: that becomes skin too
func _collar(m: Dictionary, im: Image) -> void:
	var size := Vector2(im.get_width(), im.get_height())
	var todo := []
	var tone := Vector3.ZERO
	var n := 0
	for i in range(0, m.i.size(), 3):
		var q := PackedVector2Array()
		for j in 3:
			var a := int(m.i[i + j]) * 2
			q.append(Vector2(m.t[a], m.t[a + 1]) * size)
		var lo := Vector2i(int(minf(q[0].x, minf(q[1].x, q[2].x))), int(minf(q[0].y, minf(q[1].y, q[2].y))))
		var hi := Vector2i(int(maxf(q[0].x, maxf(q[1].x, q[2].x))), int(maxf(q[0].y, maxf(q[1].y, q[2].y))))
		for y in range(maxi(0, lo.y - 1), mini(int(size.y), hi.y + 2)):
			for x in range(maxi(0, lo.x - 1), mini(int(size.x), hi.x + 2)):
				if Geometry2D.point_is_inside_triangle(Vector2(x + .5, y + .5), q[0], q[1], q[2]) or hi.x - lo.x < 3:
					var c := im.get_pixel(x, y)
					if c.r - c.b > .34 * c.r:
						tone += Vector3(c.r, c.g, c.b)
						n += 1
					else:
						todo.append(Vector2i(x, y))
	tone /= maxf(1.0, n)
	for x in todo:
		im.set_pixel(x.x, x.y, Color(tone.x, tone.y, tone.z))
	print("collar: ", todo.size(), " of ", n + todo.size(), " points were linen")


## head and body both have a neck. Where the two nearly touch, that of the body goes a little inside, or they flicker
func _neck(d: Dictionary, m: Dictionary, heads: Array) -> void:
	const AT := Vector3(.04, .36, 0) # the middle of the head, seen from the breast
	var moved := 0
	for i in range(0, m.v.size(), 3):
		if m.v[i + 1] < .17:
			continue
		var out := Vector3(m.v[i], 0, m.v[i + 2])
		var is_ := out.length()
		out /= is_
		var near := 9.0
		for h in heads:
			var q: Dictionary = d["head_" + h]
			var o := Vector3(0, m.v[i + 1], 0) - AT
			for j in range(0, q.i.size(), 3):
				var c := []
				for k in 3:
					var a := int(q.i[j + k]) * 3
					c.append(Vector3(q.v[a], q.v[a + 1], q.v[a + 2]))
				if minf(c[0].y, minf(c[1].y, c[2].y)) > o.y or maxf(c[0].y, maxf(c[1].y, c[2].y)) < o.y:
					continue
				var x = Geometry3D.ray_intersects_triangle(o, out, c[0], c[1], c[2])
				if x != null:
					near = minf(near, (x - o).length())
		if near < 9.0 and is_ > near - .005:
			var to := lerpf(near - .005, is_, smoothstep(.007, .016, is_ - near))
			m.v[i] = out.x * to
			m.v[i + 2] = out.z * to
			moved += 1
	print("neck: ", moved, " points")


## how another body differs from the first one: its outline as in SHAPE, how much thicker (h) and heavier (size) each part is,
## where its middle is, how far the trunk sticks out, and what lies under the skin if all of it is fat
func _measure(d: Dictionary, pre: String) -> Dictionary:
	var o := {shape = {}, h = {}, size = {}, mid = {}, flesh = {}, girth = Vector3.ZERO}
	for n in ["chest", "belly", "upperarm", "forearm", "thigh", "shin"]:
		var k: String = n + ("" if n in ["chest", "belly"] else "_R")
		var l := []
		var was := Vector2.ZERO
		var is_ := Vector2.ZERO
		var mid := 0.0
		for q in Mo.SHAPE[n]:
			var a := _slice(d, k, q[0])
			var b := _slice(d, pre + k, q[0])
			var w := [q[0], maxf(.0, q[1] + b[0] - a[0]) if q[1] > 0.0 else 0.0, maxf(.0, q[2] + b[1] - a[1]) if q[2] > 0.0 else 0.0, q[3] + b[2] - a[2]]
			if q.size() > 4:
				w.append(q[4] + b[3] - a[3])
			l.append(w)
			was += Vector2(a[0], a[1])
			is_ += Vector2(b[0], b[1])
			mid += (b[2] - a[2]) / Mo.SHAPE[n].size()
			if n in ["chest", "belly"] and absf(q[0]) < .2:
				var w2 := Vector3(b[2] + b[0] - a[2] - a[0], -(b[2] - b[0] - a[2] + a[0]), b[1] - a[1])
				for j in 3:
					o.girth[j] = maxf(o.girth[j], w2[j])
		o.shape[n] = l
		o.h[n] = Vector3(is_.x / was.x, 1.0, is_.y / was.y)
		o.mid[n] = Vector3(mid, 0, 0)
		o.flesh[n] = maxf(0.0, (is_.x + is_.y - was.x - was.y) / 2.0 / Mo.SHAPE[n].size())
		o.size[n] = _whole(d, pre + k).size / _whole(d, k).size
	print(pre, " thicker: ", o.h, "\n  heavier: ", o.size, "\n  middle: ", o.mid, "\n  flesh: ", o.flesh, "\n  trunk: ", o.girth)
	return o


func _whole(d: Dictionary, k: String) -> Dictionary:
	return d[k] if d.has(k) else d[k + "_bare"]


## [half depth, half width, middle forward, middle sideways] of a part at this height
func _slice(d: Dictionary, k: String, y: float) -> Array:
	var lo := Vector2(9, 9)
	var hi := -lo
	var all := []
	for e in ["", "_bare"]:
		if d.has(k + e):
			all.append(d[k + e])
	var low := 9.0
	var high := -9.0
	for m in all:
		for i in range(1, m.v.size(), 3):
			low = minf(low, m.v[i])
			high = maxf(high, m.v[i])
	y = clampf(y, low + .012, high - .012)
	for m in all:
		for i in range(0, m.i.size(), 3):
			for j in 3:
				var a := int(m.i[i + j]) * 3
				var b := int(m.i[i + (j + 1) % 3]) * 3
				var p := Vector3(m.v[a], m.v[a + 1], m.v[a + 2])
				var q := Vector3(m.v[b], m.v[b + 1], m.v[b + 2])
				if (p.y - y) * (q.y - y) <= 0.0 and absf(p.y - q.y) > 1e-7:
					var x := p.lerp(q, (y - p.y) / (q.y - p.y))
					lo = Vector2(minf(lo.x, x.x), minf(lo.y, x.z))
					hi = Vector2(maxf(hi.x, x.x), maxf(hi.y, x.z))
	return [(hi.x - lo.x) / 2.0, (hi.y - lo.y) / 2.0, (hi.x + lo.x) / 2.0, (hi.y + lo.y) / 2.0]
