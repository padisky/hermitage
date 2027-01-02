extends SceneTree
## What goes right through somebody: the wound where it comes out, holes you can look through, things that stay in them.
## godot --headless --path . --script res://tests/pierce.gd -- [spear] [fast] [log] [stays] [man] [ram] [stab]
## Pictures (needs a window): godot --path . --script res://tests/pierce.gd -- pics <folder> [troll] [back] [man] [spear] [stays] [grimy]

const F := preload("res://scripts/fighter.gd")
const S := preload("res://scripts/solver.gd")
const Mo := preload("res://scripts/models.gd")
const DT := 1.0 / 60.0
var g
var bad := 0


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	print("%s %s %s" % ["ok  " if good else "BAD ", what, more])
	bad += int(not good)


func ticks(n: int) -> void:
	for i in n:
		g.tick(DT)


## somebody who stands there and looks at you
func stand(k: String) -> F:
	g.stop()
	g.ed.load_named("Empty ground")
	g.play()
	g.slow_on = false
	g.my_end = 99.0
	g.me.will = 50.0
	g.me.root.p = Vector3(0, 0, 7)
	var f: F = g.call_troll() if k == "troll" else g.call_man("vagrant", true)
	for s in f.worn.keys():
		f.strip(s)
	f.brain.foe = false
	f.brain.dummy = true
	f.root.p = Vector3.ZERO
	f.yaw = 0.0
	ticks(20)
	f.root.p = Vector3.ZERO
	return f


## a sharpened log comes flying, as if a machine had thrown it
func shoot(f: F, part: String, off: Vector3, t: float, length: float, v: float, from := Vector3.RIGHT) -> S.Body:
	var at: Vector3 = f.P[part].tf * off
	var d := -from.normalized()
	var b: S.Body = g.make_loose({k = "log", mat = "Oak", t = t, sharp = 90, a = [0, 0, 0], b = [length, 0, 0]}, at - d * (length * .5 + 1.4), Quaternion(Vector3.RIGHT, d) if d.x > -.999 else Quaternion(Vector3.UP, PI))
	b.v = d * v
	b.shy = 0.0
	b.rest()
	return b


func bores(f: F) -> Array:
	var l := []
	for n in f.P:
		for m in f.P[n].node.find_children("*", "MeshInstance3D", true, false):
			if m.has_meta("bore"):
				l.append([f.P[n], m])
	return l


## look along the hole: does any bit of the trunk stand in the way? Gives back how many of 13 looks meet nothing
func looks(f: F, q: Array) -> int:
	var F0: Transform3D = q[1].get_meta("bore")[0]
	var r: float = q[1].get_meta("bore")[1]
	var free := 0
	for i in 13:
		var o := F0 * (Vector3(cos(i * TAU / 6), 0, sin(i * TAU / 6)) * r * (0.0 if i == 0 else .4 if i < 7 else .75) + Vector3(0, -3, 0))
		var hit := false
		for m in q[0].node.find_children("*", "MeshInstance3D", true, false):
			if m.visible and not m.has_meta("bone"):
				var tf: Transform3D = q[0].node.global_transform.affine_inverse() * m.global_transform
				hit = hit or Mo.meets(m.mesh, tf, o, F0.basis.y) >= 0.0
		free += int(not hit)
	return free


func _run() -> void:
	seed(7)
	g = load("res://main.tscn").instantiate()
	load("res://scripts/builds.gd").only = "" # everybody gets the ordinary body, or the numbers are not comparable
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	var a := Array(OS.get_cmdline_user_args())
	if "pics" in a:
		await _pics(a[a.find("pics") + 1], a)
	else:
		for t in ["spear", "fast", "log", "stays", "man", "ram", "stab"]:
			if a.is_empty() or t in a:
				call("_" + t)
		print("ALL GOOD" if bad == 0 else "%d BAD" % bad)
	quit()


## you throw a spear at his chest. str: how strong you are
func cast(strong: float) -> Dictionary:
	var f := stand("man")
	g.me.str = strong
	g.me.give_shield("")
	g.me.give_arm("spear")
	g.me.root.p = Vector3(5, 0, 0)
	g.me.y = 0.0
	var aim := func():
		var eye: Vector3 = g.me.pos() + Vector3(0, 1.5, 0)
		var d: Vector3 = f.P.chest.tf * Vector3(0, .02, .09) - eye
		g.yaw = atan2(-d.x, -d.z)
		g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		g.cam.global_position = eye - g.look_dir() * .01
	aim.call()
	ticks(15)
	g.throwing = true
	for i in 60:
		aim.call()
		g.tick(DT)
	g.throw_()
	var b: S.Body
	for x in g.sim.bodies:
		if x.pt.get("k", "") == "spear" and x.fly:
			b = x
	ticks(45)
	return {f = f, b = b}


func exits(f: F) -> int:
	var n := 0
	for k in f.P:
		n += f.P[k].carved
	return n


func _spear() -> void:
	for strong in [1.0, 2.0]:
		_spears(strong)


func _spears(strong: float) -> void:
	var out := 0
	var inside := 0
	var wrong := 0
	for i in 4:
		var q := cast(strong)
		if not q.b or not q.b.stick.has("part"):
			print("     missed or fell down: ", g.hud.last())
			continue
		var p = q.b.stick.part
		# how far its point stands out of his back
		var tip: Vector3 = q.b.to_w(Vector3(F.long_half(q.b), 0, 0))
		var d: Vector3 = q.b.q * Vector3.RIGHT
		var m: MeshInstance3D = p.node.get_child(0)
		var free := Mo.meets(m.mesh, p.tf * m.transform, tip, d) < 0.0
		out += int(free)
		inside += int(not free)
		wrong += int(free != (exits(q.f) >= 2))
		print("     %s wounds %d, point %s" % [g.hud.last(), exits(q.f), "%.2f m out of the back" % Mo.meets(m.mesh, p.tf * m.transform, tip, -d) if free else "inside"])
	ok("strength %.0f: a spear that stands out of the back has made a wound there, one that stays inside has not" % strong, wrong == 0 and (inside if strong == 1.0 else out) > 0, "%d out, %d inside" % [out, inside])


func _fast() -> void:
	var n := 0
	for i in 4:
		var q := cast(6.0)
		var far: float = q.b.p.distance_to(q.f.P.chest.tf.origin) if q.b else -1.0
		print("     %s carved %d, it lies %.1f m behind him" % [g.hud.last(), exits(q.f), far])
		n += int(q.b != null and q.b.stick.get("part") == null and far > 1.2 and exits(q.f) >= 2)
	ok("a spear thrown with six times your strength flies on, with a wound on both sides", n >= 3, "%d of 4" % n)


func _log() -> void:
	for q in [["chest", Vector3(0, 0, .33), 24.0, 26.0], ["belly", Vector3(0, .05, .28), 30.0, 30.0], ["chest", Vector3(0, -.3, 0.0), 30.0, 45.0]]:
		var f := stand("troll")
		var b := shoot(f, q[0], q[1], q[2], 2.6, q[3])
		var worst := 0.0
		for i in 50:
			var t := Time.get_ticks_usec()
			g.tick(DT)
			worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		g.frame(1.0)
		var l := bores(f)
		var see := looks(f, l[0]) if l else 0
		ok("a log of %d cm at %d m/s through the %s of a troll" % [q[2], q[3], q[0]], l.size() == 1 and see >= 12 and (q[3] < 40.0 or b.p.distance_to(f.P.chest.tf.origin) > 2.0), "holes %d, %d of 13 looks go through, log %.1f m away, slowest frame %.0f ms | %s" % [l.size(), see, b.p.distance_to(f.P.chest.tf.origin), worst, g.hud.last()])


## a troll with a log that only just got through it, and is still in there
func spiked() -> Array:
	for v in [10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0]:
		var f := stand("troll")
		var b := shoot(f, "chest", Vector3(0, 0, .33), 24.0, 4.0, v)
		ticks(20)
		if bores(f) and g.sim.joints.any(func(j): return j.kind == "stab"):
			print("     at %d m/s" % v)
			return [f, b]
	return [stand("troll"), null]


## just enough to get through: it stays in the troll and goes down with it
func _stays() -> void:
	var q := spiked()
	ticks(130)
	var f: F = q[0]
	var b: S.Body = q[1]
	var l := bores(f)
	var off := 99.0
	var lean := 0.0
	if l:
		var F0: Transform3D = f.P.chest.tf * l[0][1].get_meta("bore")[0]
		var mid: Vector3 = F0.affine_inverse() * b.p
		lean = rad_to_deg(acos(clampf(absf((b.q * Vector3.RIGHT).dot(F0.basis.y)), 0.0, 1.0)))
		off = Vector2(mid.x, mid.z).length() - absf(mid.y) * sin(deg_to_rad(lean))
	ok("a log that only just gets through stays in its hole", l.size() == 1 and off < .15 and lean < 12.0, "%.2f m off, leans %.0f degrees | %s" % [off, lean, g.hud.last()])


func _man() -> void:
	for q in [[14.0, 22.0], [22.0, 20.0], [50.0, 16.0]]:
		var f := stand("man")
		shoot(f, "chest", Vector3(0, 0, .02), q[0], 2.4, q[1])
		ticks(50)
		g.frame(1.0)
		var l := bores(f)
		var see := looks(f, l[0]) if l else 0
		ok("a log of %d cm at %d m/s and a man" % [q[0], q[1]], (l.size() == 1 and see >= 12) if q[0] < 40.0 else (l.is_empty() and f.P.chest.smashed == 9), "holes %d, %d of 13 looks go through, %s | %s" % [l.size(), see, "dead" if f.dead else "alive", g.hud.last()])


## the real machines, with the troll where they strike
func _ram() -> void:
	for n in ["Spring ram", "Swinging log"]:
		g.stop()
		g.ed.load_named(n)
		g.play()
		g.slow_on = false
		g.my_end = 99.0
		var f: F = g.call_troll()
		f.brain.foe = false
		f.root.p = Vector3.ZERO
		g.me.root.p = Vector3(0, 0, 11)
		ticks(30)
		for l in g.mach.live.values().filter(func(l): return l.p.k in ["lever", "plate"]):
			g.trip(l)
		ticks(240)
		print("     %s: holes %d, wounds %d, %s | %s" % [n, bores(f).size(), exits(f), "dead" if f.dead else "down" if f.rag else "stands", g.hud.last()])
		ok(n + " stays sane", not g.sim.bodies.any(func(b): return not b.p.is_finite() or b.p.length() > 300.0))


## a sword pushed right through a man by hand
func _stab() -> void:
	var f := stand("man")
	var p = f.P.belly
	var pt: Vector3 = p.tf * Vector3(p.h.x, .0, .07)
	var w: Dictionary = F.R.weapon("sword", Vector2(0, 1), true).w.duplicate()
	w.M = 84.0
	w.tough = f.tough
	var h := f.strike_at(p, pt, w, 2.0, 22.0, .07, false)
	f.land(p, null, {k = "sword", name = "sword"}, pt, -f.fwd(), 2.0, 22.0, h, {sharp = true, by_hand = true, melee = true})
	ok("a sword pushed right through him comes out of his back", h.through and exits(f) >= 2 and bores(f).is_empty(), g.hud.last())


# ---------------------------------------------------------------- pictures

func shot(file: String, from: Vector3, at: Vector3) -> void:
	g.hud.visible = false
	RenderingServer.render_loop_enabled = true
	await process_frame
	for i in 3:
		await process_frame
		g.set_process(false)
		g.frame(1.0)
		g.cam.global_position = from
		g.cam.look_at(at)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(file)
	RenderingServer.render_loop_enabled = false


func _pics(dir: String, names: Array) -> void:
	g.look.set_.strike = false
	if not "grimy" in names:
		if g.look.set_.grim:
			g.look.swap()
		for k in ["outline", "hatch", "drain", "lens"]:
			g.look.set_[k] = false
		g.look.set_.pixels = 1
		g.look.set_.hour = "Bright day"
		g.look.set_.sky = "Clear"
	g.look.set_.strike = false
	g.look.changed(true)
	for k in ["troll", "man"]:
		if not k in names:
			continue
		var f := stand(k)
		var z: float = 1.0 if k == "man" else 2.4
		var b := shoot(f, "chest", Vector3(0, 0, .02) if k == "man" else Vector3(0, -.05, .25), 16.0 if k == "man" else 34.0, 2.4, 16.0 if k == "man" else 34.0)
		for i in 60: # as soon as the log is out, before he falls
			g.tick(DT)
			if bores(f) and b.p.x < -1.6 * z:
				break
		g.fx.clear()
		g.drop_thing(b)
		var l := bores(f)
		if not l:
			print("no hole: ", g.hud.last())
			continue
		var H: Transform3D = l[0][0].tf * l[0][1].get_meta("bore")[0]
		await shot("%s/%s_front.png" % [dir, k], H * Vector3(.12, -1.3, .1) if k == "man" else H * Vector3(.2, -2.6, .2), H.origin)
		await shot("%s/%s_back.png" % [dir, k], H * Vector3(.45, 1.5, .35) if k == "man" else H * Vector3(.7, 3.3, .5), H * Vector3(0, .2 * z, 0))
	if "spear" in names:
		var f := stand("man")
		var p = f.P.chest
		var b: S.Body = g.make_loose({k = "spear", mat = "Iron", kg = 1.3, t = 4, sharp = 95, a = [0, 0, 0], b = [1.9, 0, 0]}, p.tf * Vector3(2.2, .02, .09), Quaternion(Vector3.UP, PI))
		b.v = Vector3(-22, 0, 0)
		b.fly = true
		b.shy = 0.0
		b.thrown = g.sim.time + 2.5
		ticks(25)
		g.fx.clear()
		print(g.hud.last(), " carved ", exits(f), " stuck ", b.stick.has("part"))
		await shot(dir + "/spear_front.png", p.tf * Vector3(1.0, .25, .5), p.tf.origin)
		await shot(dir + "/spear_back.png", p.tf * Vector3(-.75, .2, .45), p.tf * Vector3(0, 0, .05))
	if "stays" in names:
		var f: F = spiked()[0]
		for i in 2:
			ticks(130 * i)
			g.fx.clear()
			var at: Vector3 = f.P.chest.tf.origin
			await shot(dir + "/stays%d_a.png" % i, at + Vector3(2.0, 1.3, 2.6), at)
			await shot(dir + "/stays%d_b.png" % i, at + Vector3(-2.2, 1.3, 2.2), at)
		print("holes ", bores(f).size(), " ", g.hud.last())
