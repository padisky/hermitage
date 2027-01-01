extends SceneTree
## How smoothly does everything move? For each scene: the biggest change of speed from one moment to the next, in m/s.
## A jump in the animation shows as a big number. Also how fast blows follow each other, and how a broken arm swings.
## Run: godot --headless --path godot --script res://tests/smooth.gd

const F := preload("res://scripts/fighter.gd")
var g
var dt := 1.0 / 60.0
var was := {}
var vel := {}
var top := {}
var sum := {}
var n := 0


func _initialize() -> void:
	seed(5)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	for t in ["walk", "turn", "blows", "guard", "jump", "broken"]:
		seed(5)
		g.stop()
		g.ed.load_named("Empty ground")
		g.play()
		g.first = false
		g.move = Vector2.ZERO
		g.run_ = false
		g.guard_on = false
		g.yaw = -PI / 2
		g.pitch = 0.0
		g.me.root.p = Vector3(-6, 0, 0)
		g.me.give_shield("")
		run(1.0)
		was = {}
		vel = {}
		top = {}
		sum = {}
		n = 0
		call("_" + t)
		var l := []
		for k in top:
			l.append("%s %.2f (%.2f)" % [k, top[k], sum[k] / n])
		print("%-7s %s" % [t, ", ".join(l)])
	quit()


func run(s: float, f := Callable()) -> void:
	for i in int(s * 60.0):
		if f.is_valid():
			f.call()
		g.cam.global_position = g.me.pos() + Vector3(0, 1.5, 0) - g.look_dir() * .01
		g.tick(dt)
		look_at_()


func look_at_() -> void:
	var m = g.me
	var now := {hips = m.P.belly.tf.origin, head = m.P.head.tf.origin, hand = m.P.forearm_R.tf * Vector3(0, -.17, 0), foot = m.P.shin_R.tf * Vector3(0, -.2, 0), foot2 = m.P.shin_L.tf * Vector3(0, -.2, 0)}
	if not m.blade.is_empty() and m.arm != "":
		now.tip = m.blade.b
	n += 1
	for k in now:
		if was.has(k):
			var v: Vector3 = (now[k] - was[k]) / dt
			if vel.has(k):
				var d: float = v.distance_to(vel[k])
				top[k] = maxf(top.get(k, 0.0), d)
				if OS.get_cmdline_user_args().has("where") and d > 9.0:
					var a: Dictionary = m.act
					print("    %s %.1f at moment %d, %s, blow %s, foot %s" % [k, d, n, m.arm, "%.2f of %.2f %.2f %.2f way %s" % [a.t, a.W.wind, a.W.hit, a.W.dur, a.dir] if a.has("W") else "none", [m.feet[0].sw, m.feet[1].sw, m.feet[0].u, m.feet[1].u]])
				sum[k] = sum.get(k, 0.0) + d
			vel[k] = v
	was = now


func _walk() -> void:
	for d in [Vector2(0, 1), Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1), Vector2.ZERO]:
		g.move = d
		run(.9)
	g.run_ = true
	g.move = Vector2(0, 1)
	run(1.0)
	g.move = Vector2.ZERO
	run(.7)


func _turn() -> void:
	g.move = Vector2(0, 1)
	for a in [0.0, 1.6, 3.1, -1.0, 0.0]:
		g.yaw = -PI / 2 + a
		run(.7)
	g.move = Vector2.ZERO


## as fast as somebody clicks: every blow that really starts counts
func _blows() -> void:
	for k in ["sword", "axe", "mace", "spear"]:
		g.me.give_arm(k)
		run(.5)
		g.me.st = 100.0
		var c := [0, null, 0]
		run(3.0, func():
			c[2] += 1
			g.me.st = 100.0
			if c[2] % 9 == 0:
				g.attack(false, false)
			if g.me.act.has("W") and not is_same(g.me.act, c[1]):
				c[1] = g.me.act
				c[0] += 1)
		print("  %s: %d blows in 3 seconds" % [k, c[0]])


func _guard() -> void:
	g.me.give_arm("sword")
	run(.5)
	for d in [Vector2(60, 0), Vector2(-60, 0), Vector2(0, 60)]:
		g.guard_on = true
		run(.4, func(): g.guard_p = d / 60.0; g.drag = d)
		g.attack(false, false)
		run(.45)
		g.guard_on = false
		run(.3)


func _jump() -> void:
	g.move = Vector2(0, 1)
	run(.6)
	g.jump()
	run(1.2)
	g.move = Vector2.ZERO
	run(.5)
	g.jump()
	run(1.2)


## the arm is broken while he walks, turns and strikes with the other
func _broken() -> void:
	g.me.give_arm("sword")
	g.me.bad.arm_L = true
	g.me.dangle(g.me.P.upperarm_L)
	var fast := [0.0, 0.0, 0.0, 0.0, 0]
	var see := func():
		var p = g.me.P.forearm_L
		var a: float = (p.b.q * Vector3.UP).angle_to(Vector3.UP)
		fast[0] = maxf(fast[0], p.b.w.length())
		fast[1] = maxf(fast[1], a)
		fast[2] += a
		fast[3] += p.b.w.length()
		fast[4] += 1
	run(1.0, see)
	g.move = Vector2(0, 1)
	run(1.5, see)
	g.attack()
	run(.8, see)
	g.yaw += 1.8
	run(.8, see)
	g.move = Vector2.ZERO
	run(.3, see)
	print("  forearm: turns at most %.1f rad/s, on average %.1f, highest %.0f degrees, on average %.0f" % [fast[0], fast[3] / fast[4], rad_to_deg(fast[1]), rad_to_deg(fast[2] / fast[4])])
	fast = [0.0, 0.0, 0.0, 0.0, 0]
	run(1.0, see)
	print("  one second after standing still it turns %.2f rad/s" % g.me.P.forearm_L.b.w.length())
