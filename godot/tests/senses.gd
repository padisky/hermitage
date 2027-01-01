extends SceneTree
## What guards notice: a shout reaches all who are near, hills and built things hide you, and a thrown sword in the back is felt.
## Run: godot --headless --path godot --script res://tests/senses.gd

const Mind := preload("res://scripts/mind.gd")
const S := preload("res://scripts/solver.gd")
var g
var bad := 0


func _initialize() -> void:
	seed(5)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	g.go_to("valley")
	g.begin = "mouth"
	for t in ["shout", "hill", "cart", "sword"]:
		seed(5)
		g.play()
		g.people.clear()
		g.look.set_.hour = "Bright day"
		print("== ", t)
		call("_" + t)
		g.stop()
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(1, bad))


func check(ok: bool, t: String) -> void:
	print("  ", "ok     " if ok else "WRONG  ", t)
	bad += int(not ok)


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func put(at: Vector3, yaw := 0.0) -> void:
	g.me.place(g.land.on(at.x, at.z), yaw)
	g.yaw = yaw - PI / 2


func man(at: Vector3, yaw: float, who := "soldier"):
	return g.settle_one({who = who, at = g.land.on(at.x, at.z), yaw = yaw})


## only the last of six sees you. All others look away
func _shout() -> void:
	put(Vector3(60, 0, 20))
	var l := []
	for i in 6:
		l.append(man(Vector3(86 + i * 1.5 if i < 5 else 74, 0, 20 + (i % 2) * 3), 0.0 if i < 5 else PI))
	for i in 240:
		ticks(1)
		if l[5].brain.mood == "fight":
			break
	check(l[5].brain.mood == "fight" and l.filter(func(f): return f.brain.mood == "fight").size() == 1, "only the last one has seen you")
	ticks(90)
	var n: int = l.filter(func(f): return f.brain.mood == "fight").size()
	check(n == 6, "the last one shouts, %d of 6 come" % n)


## looks for places where a hill lies between two people on open ground
func _hill() -> void:
	var hid := 0
	var open := 0
	var wrong := 0
	put(Vector3(60, 0, 20))
	var f = man(Vector3(64, 0, 20), PI)
	ticks(3)
	for i in 400:
		var a: Vector3 = g.land.on(randf_range(-90, 150), randf_range(-90, 90)) + Vector3(0, 1.65, 0)
		var d := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(12, 28)
		var b: Vector3 = g.land.on(a.x + d.x, a.z + d.z)
		g.me.place(b, 0.0)
		ticks(0)
		g.me.pose(1.0 / 60.0)
		var high := -99.0
		for k in range(1, 40):
			var q := a.lerp(g.me.P.head.tf.origin, k / 40.0)
			high = maxf(high, g.sim.ground_at(q.x, q.z) - q.y)
		var s: float = Mind.shown(g, a, g.me)
		if high > .25:
			hid += 1
			wrong += int(s > .36)
		elif high < -1.0:
			open += 1
	check(hid > 0 and wrong == 0, "%d times a hill stood between, %d times he was seen through it (%d times the view was clear)" % [hid, wrong, open])


## a loose wall on wheels would do the same: what counts is that it is no fixed part
func _cart() -> void:
	put(Vector3(60, 0, 20), 0.0)
	var f = man(Vector3(72, 0, 20), PI)
	ticks(3)
	var s0: float = Mind.sees(f, g.me, g)
	var b := S.Body.new()
	b.bo = PackedVector3Array([Vector3.ZERO])
	b.bh = PackedVector3Array([Vector3(.1, 1.7, 1.1)])
	b.br = 2.1
	b.im = 1.0 / 60.0
	b.p = g.land.on(62, 20) + Vector3(0, 1.3, 0)
	g.sim.bodies.append(b)
	var s1: float = Mind.sees(f, g.me, g)
	b.bh[0] = Vector3(.1, .08, 1.1) # only a beam across
	var s2: float = Mind.sees(f, g.me, g)
	g.sim.bodies.erase(b)
	check(s0 > 0.0 and s1 == 0.0 and s2 > 0.0, "in the open %.2f, behind a loose board wall %.2f, behind a single beam %.2f" % [s0, s1, s2])


## into the back of somebody who knows nothing
func _sword() -> void:
	var felt := 0
	var hit := 0
	for i in 8:
		g.foes.clear()
		put(Vector3(60, 0, 8 + i * 4), 0.0)
		g.first = true
		g.me.give_arm(["sword", "axe", "knife", "mace"][i % 4])
		var f = man(Vector3(60 + 5 + i * .5, 0, 8 + i * 4), 0.0, "raider")
		f.give_shield("")
		f.will = 99.0
		ticks(20)
		var d: Vector3 = f.P.chest.tf.origin - (g.me.pos() + Vector3(0, 1.5, 0))
		g.yaw = atan2(-d.x, -d.z)
		g.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		g.cam.global_position = g.me.pos() + Vector3(0, 1.5, 0)
		var calm: bool = f.brain.mood == "calm"
		g.charge = 1.0
		g.throw_()
		ticks(50)
		var struck: bool = f.hurt > 0.0 or f.pain > 0.0 or f.bleed > 0.0 or f.dead
		hit += int(struck and calm)
		felt += int(struck and calm and (f.brain.mood in ["fight", "flee", "beg"] or not Mind.alive(f)))
		print("    %s: %s, %s%s, looks at you %.1f" % [["sword", "axe", "knife", "mace"][i % 4], "hit (pain %.0f, hurt %.2f, bleeding %.2f)" % [f.pain, f.hurt, f.bleed] if struck else "missed", f.brain.mood, " dead" if f.dead else " down" if f.rag else "", f.fwd().dot((g.me.pos() - f.pos()).normalized())])
	check(hit > 3 and felt == hit, "%d hits in the back, %d felt and knew who" % [hit, felt])
