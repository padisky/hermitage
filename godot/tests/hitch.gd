extends SceneTree
## Looks for single slow pictures: what happens the first and the second time something appears.
## Run: godot --path godot --script res://tests/hitch.gd

var g
var last := 0


func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 30:
		await process_frame
	g.ed.load_named("Counterweight hammer")
	await see("play", func(): g.play())
	var f
	for i in 3:
		await see("a man comes", func(): f = g.call_man("knight" if i == 1 else "raider", false))
	for n in ["head", "chest", "belly"]:
		for k in 2:
			f = g.call_man("vagrant", true)
			if f == null:
				g.foes[0].remove()
				g.foes.remove_at(0)
				f = g.call_man("vagrant", true)
			for i in 20:
				await process_frame
			await see("burst " + n, func(): f.burst(f.P[n], Vector3.RIGHT, "stone"))
			f.dead = true
	for k in 2:
		var x = g.foes[-1 - k]
		await see("sever", func(): x.sever("thigh_L", Vector3.UP))
	for k in ["spear", "spear", "sword", "axe"]:
		g.me.give_arm(k)
		await see("break " + k, func(): g.me.break_arm())
	for l in g.mach.live.values():
		if l.p.k == "lever":
			await see("pull the lever", func(): g.trip(l), 700)
			break
	await see("smash 1", func(): _smash())
	await see("smash 2", func(): _smash())
	await see("the troll", func(): g.call_troll())
	quit()


func _smash() -> void:
	for l in g.mach.live.values():
		if l.p.k in ["beam", "log"] and l.body:
			g.mach.harm(l, 1e7, l.body.p, Vector3.RIGHT, {k = "stone"})
			return


func see(n: String, f: Callable, frames := 8) -> void:
	var t0 := Time.get_ticks_usec()
	f.call()
	var own := (Time.get_ticks_usec() - t0) / 1000.0
	var most := 0.0
	for i in frames:
		var t := Time.get_ticks_usec()
		await process_frame
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		most = maxf(most, ms)
		if frames > 100 and ms > 12.0:
			print("   picture %d: %.1f ms, slow %.2f, physics %.1f, script %.1f, fps text %s" % [i, ms, g.slow, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, g.hud.get("_log").get_child(0).text if g.hud._log.get_child_count() > 0 and g.hud._log.get_child(0) is Label else ""])
	print("%-18s script %5.1f ms, slowest picture after it %5.1f ms" % [n, own, most])
