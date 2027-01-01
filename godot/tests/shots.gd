extends SceneTree
## Takes pictures of the game while it plays by itself.
## Run (needs a window): godot --path godot --script res://tests/shots.gd -- <folder> [names]

const F := preload("res://scripts/fighter.gd")
const R := preload("res://scripts/rules.gd")
var g
var dir := "user://"
var eye = null
var to := Vector3.ZERO


func _initialize() -> void:
	seed(4)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		dir = a[0]
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	for t in ["dents", "moves", "wounds", "burst", "broken", "gore", "strips", "flow", "faces", "panel", "mood", "build", "stand", "look", "xray", "stuck", "rock", "walk", "swing", "thrust", "guard", "fight", "troll", "hammer", "fps"]:
		if a.size() < 2 or a.has(t):
			await call("_" + t)
	quit()


func shot(n: String) -> void:
	for i in 2:
		await process_frame
		if eye != null:
			g.set_process(false)
			g.cam.global_position = eye
			g.cam.look_at(to)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + n + ".png")


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func fresh(n := "Empty ground") -> void:
	g.stop()
	g.set_process(true)
	eye = null
	g.ed.load_named(n)
	g.play()


func watch(from: Vector3, at: Vector3) -> void:
	eye = from
	to = at


func _build() -> void:
	var e = g.ed
	e.load_ready("Counterweight hammer")
	for i in 60:
		await process_frame
	await shot("build")
	var big := -1
	for p in g.mach.parts:
		if p.k == "beam":
			big = int(p.id)
	for t in ["select", "rotate", "resize"]:
		e.pick(t)
		e.select([big])
		await shot("tool_" + t)
	g.see_loads(true)
	await shot("loads")
	g.see_loads(false)
	e.load_named("Lookout")
	e.set_view("front")
	for i in 60:
		await process_frame
	await shot("front")
	e.set_view("3d")
	e.load_named("Empty ground")
	e.opt.wall.h = 3.0
	e.make("wall", Vector3(-3, 0, 0), Vector3(3, 0, 0))
	e.eye = Vector3(0, 1.8, 6)
	e.yaw = 0.0
	e.tilt = 0.0
	e.opt.gear.crank = true
	for x in [[12, Vector3(-1.4, 1.6, 0)], [48, Vector3(-.5, 1.6, 0)], [16, Vector3(-.5, 1.6, 0)], [36, Vector3(.35, 1.6, 0)]]:
		e.opt.gear.teeth = x[0]
		e.make_gear(e.eye, (x[1] - e.eye).normalized())
		e.opt.gear.crank = false
	e._glide = null
	e.eye = Vector3(1.2, 2.4, 4)
	e.yaw = .3
	e.tilt = -.15
	e.pick("gear")
	await shot("gears")


func _pair(k := "sword") -> F:
	fresh()
	g.me.root.p = Vector3(0, 0, 0)
	g.yaw = -PI / 2
	g.pitch = -.05
	var f: F = g.call_man("soldier")
	f.brain.foe = false
	f.root.p = Vector3(1.6, 0, 0)
	f.yaw = PI
	f.aim = Vector3(0, 1.3, 0)
	g.me.give_arm(k)
	ticks(30)
	return f


func _stand() -> void:
	_pair()
	await shot("behind")
	watch(Vector3(.8, 1.5, 2.6), Vector3(.8, 1.0, 0))
	await shot("stand")


## a heavy blow with slow motion on: the skin turns to glass, what was hit is red
func _xray() -> void:
	var f := _pair("axe")
	for k in f.worn.keys():
		f.strip(k)
	f.give_shield("")
	g.slow_on = true
	g.me.str = 6.0
	f.root.p.x = .9
	g.me.st = 100.0
	g.drag = Vector2(60, 20)
	g.set_process(true)
	g.attack()
	for i in 45:
		var d: Vector3 = f.P.chest.tf.origin - (g.me.pos() + Vector3(0, 1.5, 0))
		g.yaw = atan2(-d.x, -d.z)
		g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		ticks(1)
		if g.slow > 0.0:
			break
	for i in 30:
		await process_frame
	await shot("xray_hud")
	print("slow motion: ", g.slow, " ", g.hud.last(), " ", f.P.values().filter(func(p): return p.dmg > 0.0).map(func(p): return [p.n, p.dmg]))
	watch(f.pos() + Vector3(-.9, 1.5, 1.5), f.pos() + Vector3(0, 1.1, 0))
	await shot("xray")
	g.slow_on = false


## thrown weapons in wood
func _stuck() -> void:
	g.stop()
	g.ed.load_named("Empty ground")
	g.ed.opt.wall.h = 2.6
	g.ed.make("wall", Vector3(4, 0, -1), Vector3(4, 0, 2))
	g.ed.opt.beam.t = 30
	g.ed.opt.beam.t2 = 30
	g.ed.make("beam", Vector3(4, 0, -2), Vector3(4, 3, -2))
	g.play()
	g.me.give_shield("")
	for x in [["spear", 1.4, -2.0], ["axe", 1.6, .2], ["sword", 1.3, .8], ["knife", 1.7, 1.4], ["spear", .9, -.4]]:
		g.me.root.p = Vector3(0, 0, x[2])
		g.me.give_arm(x[0])
		var at := Vector3(4, x[1], x[2])
		g.throwing = true
		for i in 60:
			var d: Vector3 = at - g.cam.global_position
			g.yaw = atan2(-d.x, -d.z)
			g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
			g._process(1.0 / 60.0)
			ticks(1)
		g.throw_()
		ticks(70)
	watch(Vector3(2.7, 1.9, 2.1), Vector3(4, 1.45, .7))
	await shot("stuck")


## what you see with a big stone in your hands, through your own eyes
func _rock() -> void:
	fresh()
	g.eyes()
	g.me.str = 20.0
	g.me.root.p = Vector3.ZERO
	g.yaw = -PI / 2
	g.pitch = 0.0
	g.make_loose({k = "stone", size = 90.0}, Vector3(1.05, .45, 0))
	ticks(20)
	g.use()
	ticks(100)
	for i in 20:
		await process_frame
	await shot("rock_held")
	g.throwing = true
	ticks(60)
	await shot("rock_charged")
	g.throw_()
	ticks(14)
	await shot("rock_thrown")
	g.eyes()


func _walk() -> void:
	fresh()
	g.me.root.p = Vector3(-3, 0, 0)
	g.yaw = -PI / 2
	g.move = Vector2(0, 1)
	for r in 2:
		g.run_ = r == 1
		ticks(40)
		for i in 6:
			ticks(5)
			watch(g.me.pos() + Vector3(0, 1.1, 2.6), g.me.pos() + Vector3(0, .95, 0))
			await shot(["walk", "run"][r] + str(i))
	g.move = Vector2.ZERO
	g.run_ = false


func _swing() -> void:
	_pair()
	g.drag = Vector2(60, 10)
	g.attack()
	watch(Vector3(-1.2, 2.2, 2.4), Vector3(.6, 1.1, 0))
	for i in 8:
		ticks(5)
		await shot("swing%d" % i)


func _thrust() -> void:
	_pair("spear")
	g.attack(true)
	watch(Vector3(.4, 1.6, 2.8), Vector3(.6, 1.1, 0))
	for i in 6:
		ticks(6)
		await shot("thrust%d" % i)


func _guard() -> void:
	var f := _pair()
	f.give_shield("")
	f.guard = {x = -.95, y = .3, t0 = 0.0}
	f.brain.guard_t = 9.0
	g.guard_on = true
	watch(Vector3(.4, 1.6, 2.8), Vector3(.6, 1.1, 0))
	for i in 20:
		g.guard_p = Vector2(0, 1)
		ticks(1)
	await shot("guard")
	g.guard_on = false
	# a shield goes where the mouse goes, and a real blow lands on it
	f = _pair()
	f.give_shield("")
	f.give_arm("axe")
	g.me.give_shield("round")
	g.guard_on = true
	watch(Vector3(.4, 1.6, 2.8), Vector3(.6, 1.1, 0))
	for w in [["left", Vector2(-1, 0)], ["right", Vector2(1, 0)], ["up", Vector2(0, 1)], ["low", Vector2(0, -1)]]:
		g.guard_p = w[1]
		ticks(25)
		await shot("shield_" + w[0])
	g.guard_p = Vector2(-.3, .6)
	ticks(20)
	f.start_blow("axe", F.dir_of(.5, .8), f.gun())
	for i in 6:
		ticks(6)
		await shot("shield_hit%d" % i)
	g.guard_on = false


func _fight() -> void:
	fresh()
	g.me.will = 5.0
	for i in 3:
		g.call_man("raider")
	for i in 420:
		var n: F = null
		for f in g.foes:
			if f.ready() and (n == null or f.root.p.distance_to(g.me.root.p) < n.root.p.distance_to(g.me.root.p)):
				n = f
		if n:
			var d: Vector3 = n.P.chest.tf.origin - (g.me.pos() + Vector3(0, 1.5, 0))
			g.yaw = atan2(-d.x, -d.z)
			g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
			if d.length() < 1.8 and randf() < .1:
				g.drag = Vector2.from_angle(randf() * PI) * 50
				g.attack()
		ticks(1)
		if i % 60 == 59:
			await shot("fight%d" % (i / 60))
	watch(g.me.pos() + Vector3(2, 2.2, 3), g.me.pos() + Vector3(.5, .4, 0))
	await shot("after")


func _troll() -> void:
	fresh()
	var f: F = g.call_troll()
	for i in 480:
		var d: Vector3 = f.P.chest.tf.origin - (g.me.pos() + Vector3(0, 1.5, 0))
		g.yaw = atan2(-d.x, -d.z)
		g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		ticks(1)
		if i % 90 == 89:
			await shot("troll%d" % (i / 90))


func _hammer() -> void:
	fresh("Swinging log")
	g.me.root.p = Vector3(-4, 0, 7)
	var f: F = g.call_troll()
	f.brain.foe = false
	f.root.p = Vector3.ZERO
	watch(Vector3(-5, 3, 9), Vector3(0, 2, 0))
	ticks(20)
	await shot("log0")
	for l in g.mach.live.values():
		if l.p.k == "lever":
			g.trip(l)
	for i in 5:
		ticks(25)
		await shot("log%d" % (i + 1))


func _fps() -> void:
	fresh("Swinging log")
	for i in 3:
		g.call_man("raider")
	g.set_physics_process(true)
	await create_timer(1.5).timeout
	var a := Engine.get_frames_drawn()
	await create_timer(4.0).timeout
	print("frames a second with three men and a machine: ", (Engine.get_frames_drawn() - a) / 4.0)
	g.set_physics_process(false)


## the same place in every light and weather
func _look() -> void:
	var only := OS.get_cmdline_user_args().slice(2)
	fresh()
	var f = g.call_man("raider")
	f.root.p = g.me.pos() * Vector3(1, 0, 1) + Vector3(1.5, 0, -1.9)
	ticks(12)
	for l in [["Dusk", "Still"], ["Grey day", "Still"], ["Grey day", "Mist"], ["Grey day", "Rain"], ["Dusk", "Storm"], ["Night", "Still"], ["Eclipse", "Ash"], ["Grey day", "Snow"]]:
		var n: String = ("%s_%s" % l).to_lower().replace(" ", "")
		if only.size() > 1 and not only.has(n):
			continue
		g.look.set_.hour = l[0]
		g.look.set_.sky = l[1]
		g.look.changed(true)
		for i in 60:
			await process_frame
		if l[1] == "Storm":
			g.look.strike()
		await shot("look_" + n)


## what the world looks like away from the middle, in a fight, and while building
func _mood() -> void:
	fresh()
	g.look.set_.hour = "Dusk"
	g.look.set_.sky = "Still"
	g.look.changed(true)
	for v in [["edge", Vector3(6, 1.8, -10), Vector3(9, 1.2, -19)], ["fire", Vector3(-5.2, 1.6, 1.2), Vector3(-9, .7, 3.6)]]:
		watch(v[1], v[2])
		for i in 90:
			await process_frame
		await shot("mood_" + v[0])
	eye = null
	g.set_process(true)
	g.look.set_.hour = "Grey day"
	g.look.set_.sky = "Rain"
	g.look.changed(true)
	var f = g.call_man("raider")
	f.root.p = g.me.root.p + Vector3(1.2, 0, -1.2)
	for i in 5:
		g.fx.spray(f.pos() + Vector3(0, .6, 0), 60, 3.0)
	g.fx.pool(f.pos() * Vector3(1, 0, 1) + Vector3(.4, .1, .4), .3)
	ticks(14)
	watch(f.pos() + Vector3(2.0, .5, 1.4), f.pos() + Vector3(-.3, .2, .3))
	for i in 60:
		await process_frame
	await shot("mood_blood")
	g.look.ink = 1.0
	await process_frame
	await shot("mood_ink")
	eye = null
	g.stop()
	g.set_process(true)
	g.ed.load_ready("Counterweight hammer")
	for v in ["3d", "side"]:
		g.ed.set_view(v)
		for i in 60:
			await process_frame
		await shot("mood_build_" + v)
		g.look.set_.sky = "Still"
		g.look.changed(true)
	g.ed.set_view("3d")


## the switches, and the picture with small and big pixels
func _panel() -> void:
	fresh()
	g.look.set_.hour = "Dusk"
	g.look.set_.sky = "Still"
	for k in [1, 5]:
		g.look.set_.pixels = k
		g.look.changed(true)
		for s in g.hud.find_children("*", "ScrollContainer", true, false):
			s.scroll_vertical = 860 if k == 1 else 1200
		for i in 40:
			await process_frame
		await shot("panel_%d" % k)
	for c in [["everything", 3, true], ["everything, pixels off", 1, true], ["nothing", 3, false]]:
		g.look.set_.pixels = c[1]
		for k in ["shafts", "outline", "hatch", "drain", "lens", "bloom", "fire", "scenery"]:
			g.look.set_[k] = c[2]
		g.look.set_.sky = "Storm" if c[2] else "Still"
		g.look.changed(true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for i in 60:
			await process_frame
		var t := Time.get_ticks_usec()
		for i in 300:
			await process_frame
		print("%s: %d pictures a second" % [c[0], int(300e6 / (Time.get_ticks_usec() - t))])


func plain(pix := 1) -> void:
	g.look.set_.pixels = pix
	g.look.set_.hour = "Bright day"
	g.look.set_.sky = "Clear"
	for k in ["outline", "hatch", "drain", "lens"]:
		g.look.set_[k] = pix > 1
	g.look.changed(true)


## faces close by: calm, angry and screaming, dead. Then with the usual pixels
func _faces() -> void:
	seed(9)
	fresh()
	plain()
	g.hud.visible = false
	g.me.root.p = Vector3(-6, 0, 0)
	for i in 4:
		var f = g.call_man("vagrant", true)
		f.strip("head")
		f.root.p = Vector3(0, 0, i * .62 - .93)
		f.yaw = PI
	ticks(30)
	for i in 4:
		g.foes[i].yaw = PI
	ticks(1)
	watch(Vector3(-1.5, 1.68, 0), Vector3(0, 1.62, 0))
	g.cam.fov = 46.0
	await shot("faces_calm")
	g.foes[0].cry(3)
	g.foes[1].cry(3)
	g.foes[2].brain.near = true
	g.foes[3].out = 5.0
	ticks(12)
	await shot("faces_mad")
	plain(3)
	await shot("faces_pixel")
	g.cam.fov = 70.0
	g.hud.visible = true


## one movement as a row of pictures. each(i): what happens before picture i. The camera goes along
func strip(n: String, count: int, every: int, who: Callable, side: Vector3, each := Callable(), size := Vector2i(230, 330)) -> void:
	var out := Image.create(size.x * count, size.y, false, Image.FORMAT_RGB8)
	for i in count:
		if each.is_valid():
			each.call(i)
		if i > 0:
			ticks(every)
		var c: Vector3 = who.call()
		watch(c + side, c)
		g.set_process(false)
		g.frame(1.0) if g.has_method("frame") else null
		g.cam.global_position = eye
		g.cam.look_at(to)
		await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.resize(im.get_width() * size.y / im.get_height(), size.y, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im, Rect2i((im.get_width() - size.x) / 2, 0, size.x, size.y), Vector2i(size.x * i, 0))
	out.save_png(dir + "/strip_" + n + ".png")


## two blows in a row, a kick, a jump, and a broken arm while walking
func _flow() -> void:
	fresh()
	plain()
	g.look.put("drain", false)
	g.hud.visible = false
	g.cam.fov = 32.0
	g.first = false
	g.me.give_shield("")
	g.me.give_arm("sword")
	g.yaw = -PI / 2
	g.me.root.p = Vector3(-3, 0, 0)
	var here := func(): return Vector3(g.me.root.p.x, .95, g.me.root.p.z)
	var front := Vector3(2.2, .5, 3.4)
	g.me.brain.near = true
	ticks(40)
	await strip("combo", 14, 4, here, front, func(i):
		if i == 0 or i == 6:
			g.drag = Vector2(60, 25) if i == 0 else Vector2.ZERO
			g.attack())
	ticks(60)
	await strip("kick", 9, 3, here, Vector3(0, .1, 3.9), func(i): if i == 0: g.kick())
	ticks(60)
	g.move = Vector2(0, 1)
	ticks(30)
	await strip("jump", 10, 5, here, Vector3(0, .4, 4.6), func(i): if i == 0: g.jump())
	g.move = Vector2.ZERO
	ticks(60)
	g.me.bad.arm_L = true
	g.me.dangle(g.me.P.upperarm_L)
	g.move = Vector2(0, 1)
	await strip("arm", 10, 5, here, Vector3(1.4, .2, -3.6))
	g.move = Vector2.ZERO
	g.me.root.p = Vector3(0, 0, 0)
	g.cam.fov = 70.0
	g.hud.visible = true


## puts strips under each other in one picture
func sheet(names: Array, n: String, w := 1840) -> void:
	var l := names.map(func(x): return Image.load_from_file(dir + "/strip_" + x + ".png"))
	var h: int = l[0].get_height() * w / l[0].get_width()
	var out := Image.create(w, h * l.size(), false, Image.FORMAT_RGB8)
	for i in l.size():
		l[i].convert(Image.FORMAT_RGB8)
		l[i].resize(w, h, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(l[i], Rect2i(0, 0, w, h), Vector2i(0, h * i))
	out.save_png(dir + "/" + n + ".png")


## every attack from the front and from behind, then walking, running and stopping
func _moves() -> void:
	fresh()
	plain()
	g.look.put("drain", false)
	g.hud.visible = false
	g.cam.fov = 32.0
	g.first = false
	g.me.give_shield("")
	g.dress_me("none")
	g.yaw = -PI / 2
	g.pitch = 0.0
	var here := func(): return Vector3(g.me.root.p.x, 1.05, g.me.root.p.z)
	for c in [["right", Vector2(60, 5), "sword"], ["left", Vector2(-60, 5), "sword"], ["over", Vector2(0, 60), "axe"], ["diag_r", Vector2(45, 45), "sword"], ["diag_l", Vector2(-45, 45), "mace"], ["stab", Vector2.ZERO, "sword"], ["spear", Vector2.ZERO, "spear"], ["fist", Vector2.ZERO, "fist"]]:
		for v in [["f", Vector3(3.4, .3, 2.4)], ["b", Vector3(-3.6, .9, 1.2)]]:
			g.me.give_arm("" if c[2] == "fist" else c[2])
			g.me.root.p = Vector3(-3, 0, 0)
			g.me.brain.near = true
			ticks(50)
			g.me.st = 100.0
			g.drag = c[1]
			await strip(c[0] + "_" + v[0], 10, 4, here, v[1], func(i): if i == 0: g.attack(c[0] == "stab"))
	# the strike itself, picture by picture
	for c in [["right", Vector2(60, 5), "sword", 12], ["left", Vector2(-60, 5), "sword", 12], ["over", Vector2(0, 60), "axe", 15], ["diag_r", Vector2(45, 45), "mace", 18], ["stab", Vector2.ZERO, "sword", 10]]:
		g.me.give_arm(c[2])
		g.me.root.p = Vector3(-3, 0, 0)
		g.me.brain.near = true
		ticks(50)
		g.me.st = 100.0
		g.drag = c[1]
		g.attack(c[0] == "stab")
		ticks(c[3])
		await strip(c[0] + "_x", 10, 1, here, Vector3(1.6, .5, 3.6))
	sheet(["right_x", "left_x", "over_x", "diag_r_x", "stab_x"], "D")
	# a foe strikes at you, and you at a foe
	g.me.root.p = Vector3(-3, 0, 0)
	var foe = g.call_man("raider")
	foe.brain.foe = false
	foe.give_shield("")
	for c in [["foe_axe", "axe", Vector2(.7, .7)], ["foe_sword", "sword", Vector2(-1, .1)], ["you_sword", "sword", Vector2.ZERO]]:
		foe.give_arm(c[1])
		foe.root.p = g.me.root.p + Vector3(1.6, 0, 0)
		foe.yaw = PI
		foe.aim = g.me.P.chest.tf.origin
		g.drag = Vector2(50, 30)
		ticks(40)
		await strip(c[0], 10, 3, func(): return Vector3(g.me.root.p.x + .8, 1.0, 0), Vector3(.3, .5, 4.6), func(i):
			if i == 0:
				if c[0] == "you_sword":
					g.attack()
				else:
					foe.start_blow(c[1], F.dir_of(c[2].x, c[2].y), foe.gun()))
	sheet(["foe_axe", "foe_sword", "you_sword"], "E")
	foe.root.p = Vector3(0, 0, 30)
	g.me.give_arm("sword")
	var side := Vector3(0, .1, 3.9)
	for m in [["walk", Vector2(0, 1), false, 4], ["run", Vector2(0, 1), true, 3], ["stop", Vector2.ZERO, false, 4], ["back", Vector2(0, -1), false, 4], ["strafe", Vector2(1, 0), false, 4]]:
		if m[0] != "stop":
			g.move = Vector2.ZERO
			g.me.root.p = Vector3(-6 if m[1].y >= 0.0 else 4, 0, 0)
			ticks(30)
			g.move = m[1]
			g.run_ = m[2]
			ticks(45)
		g.move = m[1]
		g.run_ = m[2]
		await strip(m[0], 10, m[3], here, side if m[0] != "strafe" else Vector3(3.9, .1, 0))
	g.move = Vector2.ZERO
	g.run_ = false
	g.hud.visible = true
	sheet(["right_f", "right_b", "left_f", "left_b", "over_f"], "A")
	sheet(["diag_r_f", "diag_l_f", "stab_f", "spear_f", "fist_f"], "B")
	sheet(["walk", "run", "stop", "back", "strafe"], "C")


func _strips() -> void:
	fresh()
	plain()
	g.hud.visible = false
	g.cam.fov = 32.0
	g.me.give_shield("")
	var at := func(): return Vector3(g.me.root.p.x, .95, g.me.root.p.z)
	g.yaw = -PI / 2
	var side := Vector3(0, .1, 3.9)
	var go := func(x: float, z: float, run: bool):
		g.move = Vector2(z, x)
		g.run_ = run
	g.me.root.p = Vector3(-7, 0, 0)
	go.call(1.0, 0.0, false)
	ticks(40)
	await strip("walk", 8, 4, at, side)
	g.me.root.p = Vector3(-8, 0, 0)
	go.call(1.0, 0.0, true)
	ticks(40)
	await strip("run", 8, 3, at, side)
	go.call(0.0, 0.0, false)
	await strip("stop", 8, 4, at, side)
	g.me.root.p = Vector3(0, 0, 0)
	g.guard_on = false
	var foe = g.call_man("vagrant", true)
	foe.root.p = Vector3(1.5, 0, 0)
	foe.yaw = PI
	foe.will = 40.0
	ticks(40)
	var front := Vector3(2.2, .5, 3.4)
	for a in [["swing_right", Vector2(60, 0), false], ["swing_over", Vector2(0, -60), false], ["thrust", Vector2.ZERO, true]]:
		foe.root.p = Vector3(1.5, 0, 0)
		ticks(50)
		g.drag = a[1]
		await strip(a[0], 10, 5, func(): return Vector3(.5, .95, 0), front, func(i): if i == 0: g.attack(a[2]))
	ticks(60)
	foe.root.p = Vector3(1.4, 0, 0)
	ticks(30)
	var there := func(): return Vector3(1.6, .7, 0)
	await strip("death", 10, 6, there, front, func(i):
		if i == 0:
			foe.dead = true
			foe.limp(Vector3(.8, .2, 0)))
	var f2 = g.call_man("raider", true)
	f2.root.p = Vector3(1.2, 0, -.5)
	f2.will = 50.0
	ticks(10)
	f2.limp(Vector3(1, .3, 0))
	f2.up = 1.4
	for i in 400:
		if not f2.rag:
			break
		ticks(1)
	await strip("rise", 10, 8, func(): return Vector3(f2.root.p.x, .7, f2.root.p.z), front)
	g.cam.fov = 70.0
	g.hud.visible = true


## blood in daylight: a real cut, the moment after, and the pool when he has lain a while.
## Also measures how far the feet trail behind the hips while men fight
func _gore() -> void:
	seed(4)
	fresh()
	plain()
	g.look.set_.strike = false
	g.hud.visible = false
	g.me.root.p = Vector3(0, 0, 0)
	g.yaw = -PI / 2
	var f = g.call_man("vagrant", true)
	f.root.p = Vector3(1.35, 0, 0)
	f.yaw = PI
	f.will = 60.0
	ticks(40)
	var n := 0
	for i in 6:
		g.drag = Vector2(60, 0) if i % 2 == 0 else Vector2(-60, 0)
		aim_at(f.P.chest.tf.origin)
		g.attack(false)
		for k in 45:
			aim_at(f.P.chest.tf.origin)
			ticks(1)
			if (f.blood < 5.0 or f.bleed > 0.0) and n == 0:
				n = 1
				ticks(3)
				watch(Vector3(.9, 1.5, 2.3), Vector3(1.1, 1.1, 0))
				await shot("gore_cut")
	watch(Vector3(-.3, 1.6, 2.0), Vector3(f.P.belly.tf.origin.x, .8, f.P.belly.tf.origin.z))
	await shot("gore_after")
	if not f.dead:
		f.dead = true
		f.limp(Vector3(.5, .1, 0))
	for i in 420: # the blood lives in real time, so wait for it
		ticks(1)
		await create_timer(.016).timeout
	var b: Vector3 = f.P.belly.tf.origin
	watch(b + Vector3(.4, 1.9, 1.9), b)
	await shot("gore_pool")
	fresh()
	plain()
	var a = g.call_man("raider", false)
	var worst := 0.0
	var far := 0
	for i in 900:
		ticks(1)
		if a.rag or a.blend > 0.0 or a.dead:
			continue
		var h: Vector3 = a.P.belly.tf.origin
		var m: Vector3 = (a.feet[0].pos + a.feet[1].pos) * .5
		var d := Vector2(h.x - m.x, h.z - m.z).length()
		far += int(d > .4)
		if d > worst:
			worst = d
	g.look.set_.strike = true
	print("feet behind hips: worst %.2f m, over 0.4 m in %d of 900" % [worst, far])
	g.hud.visible = true


func aim_at(p: Vector3) -> void:
	var d: Vector3 = p - (g.me.pos() + Vector3(0, 1.5, 0))
	g.yaw = atan2(-d.x, -d.z)
	g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	g.cam.global_position = g.me.pos() + Vector3(0, 1.5, 0) - g.look_dir() * .01


## what a machine does to a body, close up
func _burst() -> void:
	g.look.set_.strike = false
	for q in [["head", 2.0], ["chest", 2.0], ["belly", 2.0], ["thigh_L", 2.0]]:
		seed(3)
		fresh()
		plain()
		g.hud.visible = false
		g.me.root.p = Vector3(-6, 0, 0)
		var f = g.call_man("vagrant", true)
		f.root.p = Vector3(0, 0, 0)
		f.yaw = -PI / 2
		ticks(20)
		f.burst(f.P[q[0]], Vector3(.75, 0, -.65).normalized(), "stone")
		for i in 9:
			ticks(1)
			await process_frame
		var p: Vector3 = f.P.chest.tf.origin
		watch(p + Vector3(-.4, .5, 1.9), p)
		await shot("burst_%s_1" % q[0])
		f.dead = true
		for i in 200:
			ticks(1)
			await process_frame
		p = (f.P.chest.tf.origin + f.P.belly.tf.origin) * .5
		watch(p + Vector3(-.5, 1.5, 1.1), p)
		await shot("burst_%s_2" % q[0])
	fresh()
	plain()
	g.hud.visible = false
	var f = g.call_man("vagrant", true)
	f.root.p = Vector3(0, 0, 0)
	g.me.root.p = Vector3(-6, 0, 0)
	ticks(20)
	for n in ["head", "forearm_R", "thigh_L"]:
		f.sever(n, Vector3(1.4, 1.6, .6))
	f.dead = true
	f.limp(Vector3.ZERO)
	for i in 160:
		ticks(1)
		await process_frame
	var p: Vector3 = f.P.chest.tf.origin
	watch(p + Vector3(-.4, 1.9, 1.5), p)
	await shot("sever_all")
	p = f.P.head.tf.origin
	watch(p + Vector3(.3, .5, .6), p)
	await shot("sever_head")


func _broken() -> void:
	fresh()
	plain()
	g.hud.visible = false
	g.me.root.p = Vector3(-8, 0, 0)
	var z := -1.0
	for k in ["spear", "axe", "mace", "sword", "knife"]:
		var x := -1.0
		for h in [R.arm_item(k)] + R.halves(R.arm_item(k)):
			if not h.is_empty():
				var b = g.make_loose(h, Vector3(x, .05, z), Quaternion.IDENTITY)
				b.v = Vector3.ZERO
			x += 1.35
		z += .35
	ticks(30)
	watch(Vector3(.4, 1.9, 1.3), Vector3(.4, 0, -.3))
	await shot("pieces")
	for k in ["spear", "sword", "axe"]:
		fresh()
		g.me.give_shield("")
		g.me.give_arm(k)
		g.me.root.p = Vector3(0, 0, 0)
		ticks(5)
		g.me.break_arm(Vector3(0, 0, 1))
		ticks(20)
		var p: Vector3 = g.me.pos() + Vector3(0, 1.1, 0)
		watch(p + g.me.fwd() * 1.9 + g.me.right() * .7, p)
		await shot("held_" + k)
	fresh()
	ticks(5)
	for i in 60:
		await process_frame
	await shot("hud_fps")


## the same wounds from close by, hit from the front
func _wounds() -> void:
	g.look.set_.strike = false
	for q in ["head", "chest", "belly", "thigh_L"]:
		seed(3)
		fresh()
		plain()
		g.hud.visible = false
		g.me.root.p = Vector3(-6, 0, 0)
		var f = g.call_man("vagrant", true)
		f.root.p = Vector3(0, 0, 0)
		f.yaw = -PI / 2
		ticks(20)
		f.burst(f.P[q], Vector3(1, -.1, -.35).normalized(), "stone")
		f.dead = true
		for i in 4:
			ticks(1)
			await process_frame
		var p: Vector3 = f.P[q].tf.origin
		watch(p + Vector3(-.95, .25, .35), p)
		await shot("wound_" + q)
		for i in 170:
			ticks(1)
			await process_frame
		p = f.P[q].tf.origin if not f.P[q].gone else f.P.chest.tf.origin
		watch(p + Vector3(-.5, 1.0, .5), p)
		await shot("wound_%s_2" % q)
	fresh()
	plain()
	g.hud.visible = false
	var f = g.call_man("vagrant", true)
	f.root.p = Vector3(0, 0, 0)
	f.yaw = -PI / 2
	g.me.root.p = Vector3(-6, 0, 0)
	ticks(20)
	for n in ["head", "forearm_R", "upperarm_L"]:
		f.sever(n, Vector3(.6, 1.6, 1.0))
	for i in 5:
		ticks(1)
		await process_frame
	var p: Vector3 = f.P.chest.tf.origin
	watch(p + Vector3(.35, .55, 1.0), p + Vector3(0, .1, 0))
	await shot("wound_stumps")
	f.dead = true
	f.limp(Vector3.ZERO)
	for i in 60:
		ticks(1)
		await process_frame
	p = f.P.upperarm_L.tf.origin
	watch(p + Vector3(.1, .6, .4), p)
	await shot("wound_arm")


## one blow of each kind on a bare man and on one in plate, from the front
func _dents() -> void:
	g.look.set_.strike = false
	for q in [["mace_head", "vagrant", "head", "mace", 190.0, Vector3(0, .04, 0)], ["mace_skull", "vagrant", "head", "mace", 330.0, Vector3(0, .05, .02)], ["troll_axe", "troll", "chest", "axe", 900.0, Vector3(0, 0, .1)], ["troll_mace", "troll", "head", "mace", 2600.0, Vector3.ZERO], ["axe_chest", "vagrant", "chest", "axe", 260.0, Vector3(0, 0, .03)], ["sword_belly", "vagrant", "belly", "sword", 230.0, Vector3.ZERO], ["mace_chest", "vagrant", "chest", "mace", 330.0, Vector3(0, .02, -.05)], ["spear_chest", "vagrant", "chest", "spear", 160.0, Vector3(0, .05, .05)], ["axe_thigh", "vagrant", "thigh_L", "axe", 120.0, Vector3.ZERO], ["mace_plate", "knight", "chest", "mace", 420.0, Vector3(0, .02, .03)], ["mace_helmet", "knight", "head", "mace", 260.0, Vector3(0, .04, .02)], ["axe_plate", "knight", "chest", "axe", 420.0, Vector3(0, .02, .03)]]:
		seed(3)
		fresh()
		plain()
		g.hud.visible = false
		g.me.root.p = Vector3(-8, 0, 8)
		var t = g.call_man(q[1], true) if q[1] != "troll" else g.call_troll()
		var big: float = 1.0 if q[1] != "troll" else 2.4
		t.brain.foe = false
		t.will = 500.0
		for s in t.worn.keys():
			if q[1] == "vagrant":
				t.strip(s)
		if q[1] == "knight":
			t.dress("chest", "plate")
			t.dress("head", "plate")
		t.root.p = Vector3.ZERO
		t.yaw = .63
		ticks(30)
		var p = t.P[q[2]]
		var fw: Vector3 = p.tf.basis.x
		var c: Vector3 = p.tf * q[5]
		var pt: Vector3 = c + fw * p.h.x
		var w: Dictionary = R.WEAPONS[q[3]].w.duplicate()
		w.M = t.C.M
		w.tough = t.tough
		if q[3] == "mace":
			w.blunt = .6
		var h = t.strike_at(p, pt, w, 2.5, sqrt(2.0 * q[4] / 2.5), 0.0)
		h.edged = q[3] in ["axe", "sword"]
		var t0 := Time.get_ticks_usec()
		t._mark(p, pt, -fw, h, (p.tf.basis.z + Vector3(0, .7, 0)).normalized() if h.edged else Vector3.ZERO, h.out.any(func(o): return o.q.bone and o.state == "broken"))
		print("%-12s %.1f ms, pierced %s, %.0f J, %.0f cm" % [q[0], (Time.get_ticks_usec() - t0) / 1000.0, h.pierced, h.raw, h.depth * 100.0])
		watch(c + (fw * .62 + p.tf.basis.z * (.22 if q[2] != "head" else .45) + Vector3(0, .16, 0)) * big * (.75 if q[2] == "head" else 1.0), c + fw * .08)
		await shot("dent_" + q[0])
