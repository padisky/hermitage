extends SceneTree
## Puts what cut_troll.py or cut_men.py wrote and the painted skins into one file in models/, the only one the game needs.
## godot --headless --path godot --script res://tools/build_model.gd -- troll.json troll TrollTexture.png
## godot --headless --path godot --script res://tools/build_model.gd -- men.json men BodyTexture.png HeadTextures.png

const Mo := preload("res://scripts/models.gd")


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var ims := []
	for i in range(2, a.size()):
		var im := Image.load_from_file(a[i])
		im.convert(Image.FORMAT_RGB8)
		ims.append(im)
	var r := Resource.new()
	for k in d:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		var im: Image = ims[1] if ims.size() > 1 and k.begins_with("head") else ims[0]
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
		r.set_meta("skin" + (str(i) if i else ""), ims[i].save_webp_to_buffer(true, .92))
	print("saved: ", ResourceSaver.save(r, "res://models/%s.res" % a[1], ResourceSaver.FLAG_COMPRESS), ", ", r.get_meta_list().size(), " pieces")
	quit()
