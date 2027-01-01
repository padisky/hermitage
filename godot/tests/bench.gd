extends SceneTree
## How long one moment of the game takes when things go to pieces. Budget: 16.7 ms.
## Run: godot --headless --path godot --script res://tests/bench.gd
## With a window and the word "window" at the end it also measures pictures a second.

const M := preload("res://scripts/machine.gd")
const dt := 1.0 / 60.0
var g


func _initialize() -> void:
	seed(5)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	var args := OS.get_cmdline_user_args()
	if args.has("window"):
		await window()
	else:
		for n in g.ed.ready_made:
			if n not in ["Empty ground"]:
				start(n)
				wreck()
				show(n + " smashed")
		start("Frame only")
		bodies(8)
		show("8 men fall dead")
		start("Counterweight hammer")
		wreck()
		bodies(6)
		for i in 3:
			g.call_man("raider")
		show("hammer smashed, 6 dead, 3 fight")
	quit()


func start(n: String) -> void:
	g.stop()
	g.ed.load_ready(n)
	g.play()
	g.me.will = 50.0
	for i in 20:
		g.tick(dt)


## every beam and board is hit so hard that it breaks, one after another
func wreck() -> void:
	for l in g.mach.live.values():
		if g.mach.live.has(int(l.p.id)) and l.p.k in ["beam", "log", "platform", "wall", "winch", "gear"] and l.p.has("mat") or l.p.k == "winch":
			var at: Vector3 = l.body.p if l.body else Vector3.ZERO
			g._hurt_part(l, 90000.0, at + Vector3(.1, 0, 0), Vector3(.6, .2, .4).normalized(), {k = "axe"}, false)


func bodies(n: int) -> void:
	for i in n:
		var f = g.call_man("raider", true)
		f.root.p = Vector3(3 + (i % 3) * .9, 0, (i / 3) * .8 - 1)
		g.tick(dt)
		f.dead = true
		f.bleed = 1.0
		f.limp(Vector3(.6, .2, 0))


func show(n: String) -> void:
	var o := "%-34s %3d bodies %3d joints |" % [n, g.sim.bodies.size(), g.sim.joints.size()]
	for part in [["first 2 s", 120], ["then 3 s", 180], ["then 5 s", 300], ["after 10 s", 120]]:
		var sum := 0.0
		var most := 0.0
		for i in part[1]:
			var t := Time.get_ticks_usec()
			g.tick(dt)
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			sum += ms
			most = maxf(most, ms)
		o += " %s: %.1f (worst %.0f) |" % [part[0], sum / part[1], most]
	print(o)


func window() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for c in ["quiet", "wreck", "8 dead", "wreck, 6 dead, 3 fight"]:
		start("Counterweight hammer")
		g.set_physics_process(true)
		if c.contains("wreck"):
			wreck()
		if c.contains("dead"):
			bodies(8 if c.begins_with("8") else 6)
		if c.contains("fight"):
			for i in 3:
				g.call_man("raider")
		for w in ["first 3 s", "after 8 s"]:
			if w == "after 8 s":
				await create_timer(5.0).timeout
			var a := Engine.get_frames_drawn()
			var u := Time.get_ticks_usec()
			var t0 := u
			var l: Array[float] = []
			while Time.get_ticks_usec() - t0 < 3000000:
				await process_frame
				var v := Time.get_ticks_usec()
				l.append((v - u) / 1000.0)
				u = v
			l.sort()
			print("%-26s %-10s %4.0f fps, slowest 1%%: %.1f ms, slowest %.1f ms, script %.1f, draw calls %d, triangles %dk" % [c, w, l.size() / 3.0, l[int(l.size() * .99)], l[-1],
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
		g.set_physics_process(false)
