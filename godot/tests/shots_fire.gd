extends "res://tests/shots.gd"
## Pictures of fire and wheels. tests/shots_fire.gd -- <folder> [hut man torch cart]


func _initialize() -> void:
	seed(4)
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	for i in 8:
		await process_frame
	g.set_physics_process(false)
	for t in ["hut", "man", "torch", "cart"]:
		if a.size() < 2 or a.has(t):
			await call("_" + t)
	quit()


## wood and fire alone, drawn now and then so that the flames are born
func burn(sec: int) -> void:
	for i in sec * 60:
		g.fire.tick(1.0 / 60.0)
		g.sim.simulate(1.0 / 60.0)


func live(sec: float) -> void:
	for i in int(sec * 60):
		g.tick(1.0 / 60.0)
		await process_frame


func _hut() -> void:
	g.go_to("valley")
	g.play()
	g.set_physics_process(false)
	for f in g.foes:
		f.remove()
	g.foes.clear()
	g.people.clear()
	var roof = null
	for l in g.mach.live.values():
		if l.p.k == "platform" and (not roof or l.body.p.distance_to(Vector3(-16, 2, 0)) < roof.body.p.distance_to(Vector3(-16, 2, 0))):
			roof = l
	var c: Vector3 = roof.body.p
	g.me.root.p = g.land.on(c.x + 9, c.z + 6)
	g.me.y = g.me.root.p.y
	var best = null
	for t in g.fire.things.values():
		if t.l.p.k == "wall" and (not best or t.b.p.distance_to(c) < best.b.p.distance_to(c)):
			best = t
	g.fire.torch_it(best.id)
	burn(45)
	watch(c + Vector3(7, 1.2, 6), c + Vector3(0, -.6, 0))
	await live(2.5)
	await shot("hut1")
	burn(50)
	await live(2.5)
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await process_frame
	print("frame with %d spots burning: %.1f ms" % [g.fire.burning.size(), (Time.get_ticks_usec() - t0) / 60000.0])
	await shot("hut2")
	burn(60)
	await live(2.0)
	await shot("hut3")
	g.stop()
	g.go_to("clearing")


func _man() -> void:
	fresh()
	var f = g.call_man("vagrant")
	ticks(20)
	g.Burns.catch(g.fire, f, "belly")
	g.Burns.catch(g.fire, f, "chest")
	var p: Vector3 = f.pos()
	watch(p + Vector3(2.2, 1.5, 2.2), p + Vector3(0, .9, 0))
	for i in 50:
		ticks(1)
		p = f.pos()
		watch(p + Vector3(2.2, 1.5, 2.2), p + Vector3(0, .9, 0))
		await process_frame
	await shot("man1")
	for n in f.P:
		f.charred[n] = {"chest": 7.0, "head": 3.5, "belly": 5.0}.get(n, 2.5)
		g.fire.look.scorch(f, f.P[n], f.charred[n])
	for i in 40:
		ticks(1)
		p = f.pos()
		watch(p + Vector3(1.6, 1.4, 1.6), p + Vector3(0, .4, 0))
		await process_frame
	await shot("man2")
	f.flames.clear()
	for i in 50:
		ticks(1)
		p = f.pos()
		watch(p + Vector3(1.1, 1.2, 1.1), p + Vector3(0, .3, 0))
		await process_frame
	await shot("man3")


func _torch() -> void:
	fresh()
	g.fire.draw_torch()
	await live(2.6)
	await shot("torch1")
	g.stop()
	g.mach.from_text(JSON.stringify({parts = [{id = 1, k = "wall", mat = "Pine", a = [0, 0, 0], b = [3, 0, 0], h = 2.2, w = 12, t = 12}], links = []}))
	g.play()
	g.fire.draw_torch()
	g.me.arm_p.lit = true
	g.me.root.p = Vector3(1.5, 0, 1.0)
	g.yaw = 0.0
	g.pitch = -.15
	await live(.4)
	g.fire.key(true)
	for i in 170:
		g.yaw = 0.0
		g.tick(1.0 / 60.0)
		await process_frame
	watch(Vector3(3.6, 1.7, 2.6), Vector3(1.5, 1.1, .3))
	await shot("torch2")
	g.fire.key(false)
	burn(20)
	await live(2.0)
	watch(Vector3(3.6, 1.7, 3.2), Vector3(1.5, 1.1, 0))
	await shot("torch3")


func _cart() -> void:
	g.stop()
	eye = null
	g.set_process(true)
	g.ed.load_ready("Cart")
	g.play()
	await live(.5)
	watch(Vector3(3.2, 1.9, 3.6), Vector3(0, .6, 0))
	await shot("cart")
