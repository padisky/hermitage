extends SceneTree
## The old and the new look side by side, and how bright they are. Needs a window.
## Run: godot --path godot --script res://tests/shots_look.gd -- <folder> [clearing valley camp close fps]

var g
var dir := "user://"
var hour := "" ## for other hours: add Dusk, Night, Eclipse or "Bright day"


func _initialize() -> void:
	create_timer(100.0).timeout.connect(func(): quit(3))
	seed(4)
	var a := Array(OS.get_cmdline_user_args())
	if a.size() > 0:
		dir = a[0]
	for h in ["Bright day", "Dusk", "Night", "Eclipse"]:
		if a.has(h):
			hour = h
			a.erase(h)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	for n in ["clearing", "close", "valley", "camp", "fps"]:
		if a.size() < 2 or a.has(n):
			await call("_" + n)
	quit()


func look(grim: bool) -> void:
	g.look.use(grim)
	g.look.set_.hour = hour if hour else "Grey day" if grim else "Dusk"
	g.look.set_.sky = "Still"
	g.look.changed(true)


func both(n: String, eye: Vector3, at: Vector3) -> void:
	for grim in [false, true]:
		look(grim)
		g.set_process(false)
		g.hud._root.modulate.a = 0.0
		for i in 20:
			g.frame(1.0)
			g.cam.global_position = eye
			g.cam.look_at(at)
			await process_frame
		await RenderingServer.frame_post_draw
		var im: Image = root.get_texture().get_image()
		im.save_png("%s/%s_%s.png" % [dir, n, "grim" if grim else "clean"])
		print(n, " ", "grim " if grim else "clean", " ", light(im))


## how bright it is: the average, the darkest and the brightest twentieth
static func light(im: Image) -> String:
	var l := []
	for y in range(20, int(im.get_height() * .9), 7):
		for x in range(int(im.get_width() * .13), int(im.get_width() * .88), 7):
			var c := im.get_pixel(x, y)
			l.append(c.r * .3 + c.g * .59 + c.b * .11)
	l.sort()
	return "average %.2f, darkest %.2f, middle %.2f, brightest %.2f" % [l.reduce(func(a, b): return a + b) / l.size(), l[l.size() / 20], l[l.size() / 2], l[l.size() * 19 / 20]]


func _clearing() -> void:
	g.stop()
	g.ed.load_ready("Swinging log")
	g.play()
	for i in 20:
		g.tick(1.0 / 60.0)
	await both("clearing", Vector3(7.5, 2.0, 8.5), Vector3(-2.5, 1.9, -2.5))


func _close() -> void:
	g.stop()
	g.ed.load_ready("Swinging log")
	g.play()
	var f = g.call_man("raider")
	f.root.p = Vector3(2, 0, 2)
	for i in 12:
		g.tick(1.0 / 60.0)
	await both("close", f.pos() + Vector3(1.7, 1.6, 1.5), f.pos() + Vector3(0, 1.1, 0))


func _valley() -> void:
	g.stop()
	g.go_to("valley")
	g.begin = "mouth"
	g.play()
	for i in 20:
		g.tick(1.0 / 60.0)
	var p: Vector3 = g.me.pos()
	var d: Vector3 = g.look_dir()
	await both("valley", p + Vector3(0, 2.3, 0) - d * 3.5, p + Vector3(0, 1.8, 0) + d * 10.0)


func _camp() -> void:
	var C: Vector3 = load("res://scripts/camp.gd").C
	if g.map != "valley":
		g.stop()
		g.go_to("valley")
		g.play()
	g.me.root.p = C + Vector3(14, 0, 14)
	g.me.y = g.sim.ground_at(g.me.root.p.x, g.me.root.p.z)
	for i in 20:
		g.tick(1.0 / 60.0)
	await both("camp", C + Vector3(17, 3.2, 17), C + Vector3(0, 1.2, 0))


func _fps() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for grim in [false, true]:
		look(grim)
		for i in 60:
			await process_frame
		var t := Time.get_ticks_usec()
		for i in 400:
			await process_frame
		print("fps ", "grim" if grim else "clean", ": ", int(400e6 / (Time.get_ticks_usec() - t)))
