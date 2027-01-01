extends SceneTree
## The valley: pictures and checks. godot --path . --script res://tests/valley.gd -- <folder> [names]

const F := preload("res://scripts/fighter.gd")
const S := preload("res://scripts/solver.gd")
const Camp := preload("res://scripts/camp.gd")
const Mind := preload("res://scripts/mind.gd")
var g
var dir := "user://"
var eye = null
var to := Vector3.ZERO


func _initialize() -> void:
	seed(5)
	var a := OS.get_cmdline_user_args()
	if a.has("plain"): # without the fast solver
		S.plain = true
	if a.size() > 0:
		dir = a[0]
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	var t := Time.get_ticks_msec()
	g.go_to("valley")
	print("made in %d ms, %d bumps, %d parts" % [Time.get_ticks_msec() - t, g.land._cell.size(), g.mach.parts.size()])
	g.begin = "mouth"
	for n in ["views", "ground", "fast", "sneak", "raid", "beg", "wounds", "troll", "king", "smash", "machines", "duel", "fps"]:
		if a.size() < 2 or a.has(n):
			print("-- ", n)
			await call("_" + n)
	quit()


func shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
		if eye != null:
			g.set_process(false)
			if g.mode == "play":
				g.frame(1.0) # what flies and lies is drawn there
			g.cam.global_position = eye
			g.cam.look_at(to)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + n + ".png")


func watch(from: Vector3, at: Vector3) -> void:
	eye = from
	to = at


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func put(at: Vector3, yaw := 0.0) -> void:
	g.me.place(Vector3(at.x, g.sim.ground_at(at.x, at.z), at.z), yaw)
	g.yaw = yaw - PI / 2


func _views() -> void:
	await shot("v_build")
	g.play()
	ticks(20)
	g.hud.story("", 0)
	for i in 20:
		await process_frame
	await shot("v_mouth")
	var l = g.land
	g.set_process(false)
	g.hud._root.modulate.a = 0.0
	for x in [["v_path", 118.0, 100.0], ["v_ford", 95.0, 70.0], ["v_gate", 24.0, 0.0]]:
		watch(l.on(x[1], l.trail_z(x[1])) + Vector3(0, 1.8, 0), l.on(x[2], l.trail_z(x[2])) + Vector3(0, 1.4, 0))
		await shot(x[0])
	watch(Vector3(20, 22, 24), Vector3(-16, 0, 0))
	await shot("v_camp")
	watch(Vector3(-9, 2.0, 1.5), Vector3(-28, 1.2, 0))
	await shot("v_inside")
	watch(l.ruin + Vector3(11, 4.5, 9), l.ruin + Vector3(0, 1, 0))
	await shot("v_ruin")
	watch(l.den + Vector3(12, 5, 9), l.den + Vector3(0, .6, 0))
	await shot("v_den")
	watch(Vector3(150, 62, 90), Vector3(20, 0, 0))
	await shot("v_all")
	sheet(["v_path", "v_ford", "v_gate", "v_inside", "v_ruin", "v_den", "v_all", "v_build", "v_camp"], "V")


## what is thrown or falls on a slope stays on it, and the two solvers agree
func _ground() -> void:
	g.play()
	var l = g.land
	g.people.clear()
	var low := 9.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var things := []
	for i in 14:
		var p: Vector3 = l.on(rng.randf_range(80, 110), rng.randf_range(-40, 40))
		things.append(g.make_loose(g.item(["spear", "axe", "sword"][i % 3]) if i % 2 else {k = "stone", size = 45.0}, p + Vector3(0, 1.5, 0)))
	ticks(300)
	for b in things:
		low = minf(low, b.p.y - l.at(b.p.x, b.p.z))
	print("lowest above the ground: %.3f, fastest: %.3f" % [low, things.map(func(b): return b.v.length()).max()])
	# walk up and down with a fighter and let him fall on a slope
	var f = g.settle_one({who = "raider", at = l.on(100, 20), yaw = 0.0})
	ticks(5)
	f.limp(Vector3(1, 1, 0))
	f.up = 1.0
	var sunk := 9.0
	for i in 400:
		if i > 150 and not f.rag and f.blend <= 0.0:
			break
		ticks(1)
		for n in f.P:
			if f.P[n].b:
				sunk = minf(sunk, f.P[n].b.p.y - l.at(f.P[n].b.p.x, f.P[n].b.p.z))
	print("lying on a slope, lowest part %.3f above it, stands again: %s (%s) at %.2f" % [sunk, not f.rag, "dead" if f.dead else "out" if f.out > 0.0 else "awake", f.y - l.at(f.root.p.x, f.root.p.z)])
	g.stop()


func _fast() -> void:
	g.play()
	put(Vector3(2, 0, 3), PI)
	for i in 400:
		g.tick(1.0 / 60.0)
	var t := Time.get_ticks_usec()
	for i in 120:
		g.tick(1.0 / 60.0)
	print("%d people near the gate, %d bodies: %.2f ms a moment" % [g.foes.size(), g.sim.bodies.size(), (Time.get_ticks_usec() - t) / 120000.0])
	for f in g.foes:
		print("  ", f.title, " ", f.brain.mood, " ", f.pos().snapped(Vector3.ONE * .1))
	g.stop()


## several pictures on one sheet, three in a row
func sheet(names: Array, out: String) -> void:
	var w := 640
	var h := 360
	var s := Image.create(w * 3, h * ceili(names.size() / 3.0), false, Image.FORMAT_RGB8)
	for i in names.size():
		var p := Image.load_from_file(dir + "/" + names[i] + ".png")
		p.convert(Image.FORMAT_RGB8)
		p.resize(w, h, Image.INTERPOLATE_LANCZOS)
		s.blit_rect(p, Rect2i(0, 0, w, h), Vector2i(i % 3 * w, i / 3 * h))
	s.save_png(dir + "/" + out + ".png")


func moods() -> String:
	var d := {}
	for f in g.foes:
		if f.brain.has("home"):
			var k: String = "dead" if not Mind.alive(f) else f.brain.mood
			d[k] = d.get(k, 0) + 1
	return str(d)


func arrive() -> void:
	while g.people.any(func(p): return p.at.distance_to(g.me.pos()) < 88.0):
		ticks(8)


## from how far do the guards at the gate notice you: standing up, sneaking, behind their back
func _sneak() -> void:
	for how in ["walking up the path", "sneaking up the path", "sneaking to the hole at the back", "running to the hole at the back"]:
		var got := []
		for turn in 3:
			g.play()
			var back: bool = how.contains("back")
			var from: Vector3 = Camp.gap(22.0) if back else Vector3(34, 0, 0)
			put(from, 0.0 if back else PI)
			arrive()
			g.duck_ = how.contains("sneak")
			g.run_ = how.contains("run")
			g.move = Vector2(0, 1)
			var goal: Vector3 = Camp.gap(-3.0) if back else Vector3(-6, 0, 0)
			var seen := -1.0
			for i in 2400:
				var d: Vector3 = goal - g.me.pos()
				if d.length() < .8:
					break
				g.yaw = atan2(-d.x, -d.z)
				ticks(1)
				if g.foes.any(func(f): return f.brain.mood == "fight"):
					seen = g.me.pos().distance_to(goal)
					break
			got.append("seen %.0f m before" % seen if seen >= 0 else "got there unseen")
			g.stop()
		g.duck_ = false
		g.run_ = false
		g.move = Vector2.ZERO
		print("%s: %s" % [how, ", ".join(got)])


## you stand outside, behind the camp. Do they find the way round, and does nobody get stuck?
func _raid() -> void:
	for spot in [Vector3(14, 0, 2), Vector3(-19, 0, 22), Camp.C + Vector3(-19, 0, -6)]:
		g.play()
		put(spot)
		arrive()
		g.me.will = 50.0
		var l: Array = g.foes.filter(func(f): return g.land.inside(f.pos()) or f.pos().distance_to(Camp.GATE) < 6.0)
		Mind.alarm(l[0], g, g.me)
		var t := 0.0
		var there := {}
		for i in 1100:
			if there.size() == l.size():
				break
			for f in l:
				f.brain.rest = 9.0 # they only come, they do not strike
			ticks(1)
			t += 1.0 / 60.0
			for f in l:
				if not there.has(f) and f.pos().distance_to(g.me.pos()) < 4.0:
					there[f] = snappedf(t, .1)
		print("at %s: %d of %d reached you, after %s s. %s" % [spot, there.size(), l.size(), there.values(), moods()])
		for f in l:
			if not there.has(f):
				print("   not ", f.title, " ", f.brain.mood, " at ", f.pos().snapped(Vector3.ONE * .1), " down " if f.rag else "", f.brain.get("lost_t", 0.0), " heading ", Mind.way(f, g, g.me.pos()).snapped(Vector3.ONE * .1))
		for f in g.foes:
			if f.dead:
				print("   dead: ", f.title, " ", f.wound, " at ", f.pos().snapped(Vector3.ONE * .1))
		g.stop()


func _beg() -> void:
	g.play()
	put(Vector3(60, 0, 20))
	g.people.clear()
	var at: Vector3 = g.me.pos() + Vector3(1.9, 0, 0)
	var f = g.settle_one({who = "vagrant", at = g.land.on(at.x, at.z), yaw = PI})
	ticks(10)
	Mind.alarm(f, g, g.me)
	Mind._give_up(f, g)
	ticks(80)
	eye = null
	watch(at + Vector3(-1.9, 1.7, 1.6), at + Vector3(0, .9, 0))
	g.hud._root.modulate.a = 0.0
	await shot("v_beg")
	g.hud._root.modulate.a = 1.0
	put(Vector3(40, 0, 20))
	ticks(120)
	print("left alone he: ", f.brain.mood, ", ", f.pos().distance_to(g.me.pos()), " m away")
	# one who is badly hurt runs
	var q = g.settle_one({who = "raider", at = g.me.pos() + Vector3(2, 0, 0), yaw = PI})
	q.brain.nerve = .8
	Mind.alarm(q, g, g.me)
	ticks(5)
	q.hurt = .9
	q.pain = 60.0
	q.blood = 4.0
	ticks(240)
	print("badly hurt he: ", q.brain.mood, ", ", snappedf(q.pos().distance_to(g.me.pos()), .1), " m away")
	g.stop()


func state(f) -> String:
	return "crawl %s, arms %d, limp %.2f, blood %.1f, pain %.0f, hip %.2f" % [f.crawl, f.arms(), f.limpy, f.blood, f.pain, f.hip_y]


func _break(f, n: String) -> void:
	var p = f.P[n]
	var s: String = n.right(1)
	f.bad[("leg_" if p.leg else "arm_") + s] = true
	p.broke = true
	p.dmg = .7
	f._hurts(25.0)
	f.dangle(p)
	f.hand_side = 1 if f.arm_ok("R") else -1
	f.crawl = not f.leg_ok("L") or not f.leg_ok("R")


func _wounds() -> void:
	g.play()
	g.people.clear()
	put(Camp.C + Vector3(2.2, 0, 2.0), 2.4)
	ticks(30)
	var me = g.me
	_break(me, "shin_L")
	_break(me, "forearm_R")
	ticks(120)
	print("leg and arm broken: ", state(me))
	g.splint()
	ticks(150)
	print("leg in splints: ", state(me))
	me.disarm()
	g.splints = 1
	g.splint()
	ticks(150)
	print("arm in splints too: ", state(me), ", splints left ", g.splints)
	me.give_arm("sword")
	g.splint()
	g.move = Vector2(0, 1)
	var was: Vector3 = me.pos()
	ticks(120)
	g.move = Vector2.ZERO
	print("walks %.1f m in 2 s" % was.distance_to(me.pos()))
	g.hud._root.modulate.a = 0.0
	watch(me.pos() + Vector3(1.5, 1.3, 1.5), me.pos() + Vector3(0, .85, 0))
	await shot("v_splint")
	put(Camp.C + Vector3(2.2, 0, 2.0), 2.4)
	me.bleed = .4
	g.sleep()
	print("bleeding: ", g.hud._tip.text)
	g.bandage()
	me.bleed = 0.0
	for i in 2:
		g.sleep()
		ticks(60)
		print("slept: ", g.hud._end.text, " ", state(me), ", bones in splints: ", me.P.values().filter(func(p): return p.splint).size())
	_break(me, "shin_L")
	ticks(60)
	print("broken again: ", state(me))
	g.hud._root.modulate.a = 1.0
	g.stop()


func _troll() -> void:
	var T = load("res://scripts/troll.gd")
	for k in (["sweep", "hurl"] if DisplayServer.get_name() != "headless" else ["sweep", "slam", "grab", "hurl"]):
		g.play()
		g.people.clear()
		put(Vector3(6, 0, 0), PI)
		g.me.str = 1.0
		var far: float = {sweep = 2.6, slam = 1.7, grab = 1.8, hurl = 10.0}[k]
		var f = g.settle_one({who = "troll", at = Vector3(6 - far, 0, 0), yaw = 0.0})
		ticks(20)
		f.brain.mood = "fight"
		f.brain.prey = g.me
		f.brain.sleeps = false
		f.brain.rest = 9.0
		T.start(f, k)
		f.act.way = 1.0
		f.aim = g.me.pos()
		g.hud._root.modulate.a = 0.0
		var names := []
		var line := ""
		for i in 9:
			ticks({sweep = 11, slam = 11, grab = 21, hurl = 14}[k])
			f.brain.rest = 9.0
			if DisplayServer.get_name() != "headless":
				watch(Vector3(4.5, 2.2, 6.5), Vector3(5 - far * .4, 1.4, 0))
				await shot("t%d" % i)
				names.append("t%d" % i)
			line += " %.1f" % g.me.P.chest.tf.origin.distance_to(f.pos() + Vector3(0, 1.3, 0))
		if names:
			sheet(names, "T_" + k)
		ticks(150)
		print(k, ": chest to troll", line, " | ", g.hud.last(), " | dead ", g.me.dead, " out ", g.me.out > 0, " ", state(g.me))
		g.stop()
	# the same sweep, but you duck; and it breaks the stakes of the camp
	g.play()
	g.people.clear()
	put(Vector3(6, 0, 0), PI)
	var f = g.settle_one({who = "troll", at = Vector3(3.4, 0, 0), yaw = 0.0})
	f.brain.sleeps = false
	f.brain.rest = 99.0
	g.duck_ = true
	ticks(40)
	T.start(f, "sweep")
	f.brain.mood = "calm"
	ticks(110)
	g.duck_ = false
	if DisplayServer.get_name() != "headless":
		pass
	print("ducked under the sweep: untouched ", g.me.pain < 1.0 and not g.me.rag)
	var n := 0
	for l in g.mach.live.values():
		n += int(l.p.get("stakes", false))
	g.stop()
	g.play()
	g.people.clear()
	put(Camp.C + Vector3(4, 0, 9), 0.0)
	f = g.settle_one({who = "troll", at = Vector3(0, 0, 20), yaw = 0.0})
	f.root.p = Camp.C + Vector3(4, 0, 17)
	f.y = 0.0
	f.brain.mood = "fight"
	f.brain.prey = g.me
	var t := 0
	while t < 1500 and g.me.pain < 1.0:
		f.brain.lost_t = 0.0
		ticks(1)
		t += 1
	var n2 := 0
	for l in g.mach.live.values():
		n2 += int(l.p.get("stakes", false))
	print("through the stakes after %.1f s, %d of %d stand" % [t / 60.0, n2, n])
	g.hud._root.modulate.a = 1.0
	g.stop()


## the king dies: what do his men do? And do the chests give what they promise?
func _king() -> void:
	g.play()
	put(Camp.C + Vector3(-6, 0, 6), 0.0)
	g.me.out = 0.0
	ticks(90)
	var k = null
	for f in g.foes:
		if f.brain.home.who == "king":
			k = f
		f.brain.rest = 99.0
	k.P.head.broke = true
	k.blood = 0.0
	ticks(30)
	print("king dead ", k.dead, ", broken hold ", g.fallen, ": ", g.hud._end.text)
	for i in 12:
		for f in g.foes:
			f.brain.rest = 9.0
		ticks(30)
	var l := []
	for f in g.foes:
		if f != k:
			l.append("%s %s" % [f.brain.home.who, "dead" if f.dead else f.brain.mood])
	print("after 6 s: ", l)
	var was := [g.bands, g.splints, g.me.worn.size()]
	for c in g.chests:
		g._open(c)
	print("chests %d: bandages, splints, worn %s -> %s" % [g.chests.size(), was, [g.bands, g.splints, g.me.worn.size()]])
	g.stop()


func _stakes() -> int:
	var n := 0
	for l in g.mach.live.values():
		n += int(l.p.get("stakes", false))
	return n


## a tree trunk against the wall of the camp
func _smash() -> void:
	for v in [4.0, 9.0, 16.0]:
		g.play()
		g.people.clear()
		put(Vector3(20, 0, -20), 0.0)
		ticks(5)
		var n := _stakes()
		var b: S.Body = g.make_loose({k = "log", mat = "Oak", t = 42, sharp = 0, a = [0, 0, 0], b = [3.0, 0, 0]}, Camp.C + Vector3(0, 1.1, 18), Quaternion(Vector3.UP, PI / 2))
		b.v = Vector3(0, .5, -v)
		ticks(180)
		print("trunk of %d kg at %d m/s: %d of %d stakes walls stand, %d pieces of stakes are missing" % [b.m, v, _stakes(), n, g.mach.live.values().reduce(func(x, l): return x + (l.p.get("gone", {}).size() if l.p.get("stakes", false) else 0), 0)])
		g.stop()


## every ready machine, built before the camp
func _machines() -> void:
	g.begin = "machine"
	for n in g.ed.ready_made:
		g.ed.load_ready(n)
		var own: int = g.mach.parts.filter(func(p): return not p.get("camp", false)).size()
		g.play()
		ticks(20)
		var m0: int = g.mach.live.size()
		var t := Time.get_ticks_usec()
		for p in g.mach.parts:
			if p.k == "lever":
				g.me.place(Vector3(p.a[0] - .3, 0, p.a[2] + .9), 0.0)
				g.use()
		ticks(240)
		var low := 9.0
		for b in g.sim.bodies:
			if b.im > 0.0:
				low = minf(low, b.p.y - g.sim.ground_at(b.p.x, b.p.z))
		print("%s: %d parts, %d of %d left, %.2f ms a moment, lowest %.2f, you %s" % [n, own, g.mach.live.size(), m0, (Time.get_ticks_usec() - t) / 240000.0, low, "dead" if g.me.dead else "fine"])
		g.stop()
	g.begin = "mouth"


## a player who strikes when it is safe and ducks or steps back when the troll strikes, against the troll
func _duel() -> void:
	for smart in [false, true]:
		var won := 0
		var died := 0
		var time := 0.0
		for i in 6:
			g.play()
			g.people.clear()
			g.dress_me("chain")
			put(Vector3(8, 0, 4), PI)
			if i % 2:
				g.me.give_arm("spear")
			var f = g.settle_one({who = "troll", at = Vector3(1, 0, 4), yaw = 0.0})
			f.brain.sleeps = false
			f.brain.mood = "fight"
			f.brain.prey = g.me
			var me = g.me
			var t := 0.0
			while t < 45.0 and not f.dead and not me.dead and f.brain.get("mood", "") != "flee":
				t += 1.0 / 60.0
				f.brain.lost_t = 0.0
				var d: Vector3 = f.pos() - me.pos()
				var l := d.length()
				g.yaw = atan2(-d.z, d.x) - PI / 2
				g.pitch = .1
				var a: Dictionary = f.act
				var danger: bool = smart and a.has("W") and a.t < a.W.hit + .2
				g.duck_ = danger and a.k == "sweep" and a.t > .4
				g.move = Vector2(1.0 if danger and a.k == "hurl" else 0.0, -1.0 if danger and a.k in ["slam", "grab"] else 1.0 if l > 2.2 else 0.0)
				if not danger and l < 2.6 and me.act.is_empty() and me.st > 25.0 and randf() < .1:
					g.drag = Vector2.from_angle(randf() * PI) * 50.0
					g.attack(i % 2 == 1)
				if me.rag and randf() < .1:
					g.jump()
				ticks(1)
			g.duck_ = false
			g.move = Vector2.ZERO
			won += int(f.dead or f.brain.get("mood", "") == "flee")
			died += int(me.dead)
			time += t
			g.stop()
		print("careful: %s: troll beaten %d, you dead %d of 6, %.0f s each" % [smart, won, died, time / 6.0])


func _fps() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	eye = null
	g.play()
	g.set_process(true)
	for x in [["mouth", Vector3(150, 0, 0), PI], ["ford", Vector3(70, 0, 0), PI], ["camp", Camp.C + Vector3(7, 0, 3), PI]]:
		var at: Vector3 = x[1]
		if x[0] != "camp":
			at.z = g.land.trail_z(at.x)
		put(at, x[2])
		for i in 60:
			ticks(1)
			await process_frame
		var t := Time.get_ticks_usec()
		var most := 0
		for i in 240:
			var t1 := Time.get_ticks_usec()
			ticks(1)
			await process_frame
			most = maxi(most, Time.get_ticks_usec() - t1)
		print("%s: %.0f pictures a second with one game moment each, the slowest took %.0f ms" % [x[0], 240e6 / (Time.get_ticks_usec() - t), most / 1000.0])
	g.stop()
