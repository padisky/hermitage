extends SceneTree
## Do the arms stay where a real arm can be? Strikes, guards and throws while you whirl the mouse about.
## deep: how far an arm is inside the body, in cm. behind: how far round the back the hand is, 180 degrees is the spine.
## Run: godot --headless --path godot --script res://tests/arms.gd      (add: where, to see every bad moment, or the names of weapons and scenes, to see only those)

const F := preload("res://scripts/fighter.gd")
var g
var dt := 1.0 / 60.0
var deep := 0.0
var ticks_in := 0
var behind := 0.0
var round_ := 0
var n := 0
var az := {}
var jump := 0.0
var last := {}
var bad := 0
const KINDS := ["sword", "axe", "mace", "knife", "spear", "fist"]
const SCENES := ["swings", "whirl", "held", "blocked", "guard", "throw"]


func _initialize() -> void:
	seed(5)
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	var only := Array(OS.get_cmdline_user_args())
	for shield in ["", "round"]:
		for k in ["sword", "axe", "mace", "knife", "spear", ""]:
			if only.any(func(x): return x in KINDS) and not only.has(k if k != "" else "fist"):
				continue
			if only.has("bare") and shield != "" or only.has("shield") and shield == "":
				continue
			for what in ["swings", "whirl", "held", "blocked", "guard", "throw"]:
				if only.any(func(x): return x in SCENES) and not only.has(what):
					continue
				fresh(k, shield)
				call("_" + what)
				var ok := round_ == 0 and deep < .07 and ticks_in * 200 <= n # a brush against the skin for a moment is fine
				bad += int(not ok)
				if not ok or OS.get_cmdline_user_args().has("all"):
					print("%s %-6s%-7s %-8s inside %3d of %d moments, deepest %.1f cm, hand at most %d degrees round, went round the back %d times, fastest hand %.0f m/s" % ["ok   " if ok else "WRONG", k if k != "" else "fist", "+shield" if shield != "" else "", what, ticks_in, n, deep * 100, rad_to_deg(behind), round_, jump])
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(1, bad))


func fresh(k: String, shield: String) -> void:
	seed(5)
	g.stop()
	g.ed.load_named("Empty ground")
	g.play()
	g.first = false
	g.move = Vector2.ZERO
	g.guard_on = false
	g.throwing = false
	g.charge = 0.0
	g.yaw = -PI / 2
	g.pitch = 0.0
	g.me.root.p = Vector3(-6, 0, 0)
	g.me.give_arm(k)
	g.me.give_shield(shield)
	run(.6)
	deep = 0.0
	ticks_in = 0
	behind = 0.0
	round_ = 0
	jump = 0.0
	n = 0
	az = {}
	last = {}


func run(s: float, f := Callable()) -> void:
	for i in int(s * 60.0):
		if f.is_valid():
			f.call()
		g.me.st = 100.0
		g.cam.global_position = g.me.pos() + Vector3(0, 1.5, 0) - g.look_dir() * .01
		g.tick(dt)
		if not g.me.rag:
			see()


func see() -> void:
	var m = g.me
	var c: Transform3D = m.P.chest.tf
	n += 1
	var worst := 0.0
	var which := ""
	for k in [-1, 1]:
		var s := "R" if k > 0 else "L"
		var l := []
		for x in [["upperarm_", -m.C.arm], ["forearm_", -m.C.fore]]:
			var p = m.P[x[0] + s]
			var o: Vector3 = p.tf * -p.at
			l.append([o, o + p.tf.basis.y * x[1]])
		var hand: Vector3 = c.affine_inverse() * l[1][1]
		for i in 2:
			for j in 9:
				if i == 0 and j < 5:
					continue
				var q: Vector3 = c.affine_inverse() * (l[i][0] as Vector3).lerp(l[i][1], j / 8.0)
				if inside(q) > worst:
					worst = inside(q)
					which = "%s%s at %.1f %s" % [["upperarm_", "forearm_"][i], s, j / 8.0, q.snapped(Vector3.ONE * .01)]
		# the way round the spine, counted without a jump at 180 degrees
		var r := Vector2(hand.x, hand.z * k)
		if absf(hand.y) < .4 and r.length() > .05:
			var a := r.angle()
			var b: float = az.get(k, a) + angle_difference(az.get(k, a), a)
			az[k] = b
			if absf(b) > PI and r.x < 0.0:
				round_ += 1
			behind = maxf(behind, absf(b))
			if (absf(b) > PI) and OS.get_cmdline_user_args().has("where"):
				print("    %s round the back at %d: %s %s" % [s, n, hand.snapped(Vector3.ONE * .01), m.act.get("t", -1)])
			if absf(b) > PI + 1.0:
				az[k] = a
		if last.has(k):
			jump = maxf(jump, (hand - last[k]).length() / dt)
		last[k] = hand
	if worst > .045:
		ticks_in += 1
		if OS.get_cmdline_user_args().has("where"):
			print("    %.1f cm inside at %d, %s, hands %s %s, blow %s" % [worst * 100, n, which, last[1].snapped(Vector3.ONE * .01), last[-1].snapped(Vector3.ONE * .01), "%.2f way %s" % [m.act.t, m.act.dir] if m.act.has("W") else "none"])
	deep = maxf(deep, worst)


## how deep a spot is inside the trunk, an oval a little smaller than the body you see
func inside(q: Vector3) -> float:
	if q.y > .2 or q.y < -.45:
		return 0.0
	var a := Vector2(.115, .17)
	var u := Vector2(q.x / a.x, q.z / a.y).length()
	return maxf(0.0, 1.0 - u) * .14


const WAYS := [Vector2(60, 0), Vector2(-60, 0), Vector2(0, 60), Vector2(0, -60), Vector2(45, 45), Vector2(-45, 45), Vector2(45, -45), Vector2(-45, -45)]


func strike(d: Vector2, stab := false, held := false) -> void:
	g.drag = d
	g.attack(stab, held)


func _swings() -> void:
	for d in WAYS:
		strike(d)
		run(.55)
	for d in WAYS:
		strike(d, true)
		run(.5)
	g.pitch = -1.0
	for d in WAYS:
		strike(d)
		run(.4)
	g.pitch = .8
	for d in WAYS:
		strike(d)
		run(.4)


## a quick half turn at every moment of a blow, both ways
func _whirl() -> void:
	for d in WAYS:
		for s in [1, -1]:
			for at in [.0, .12, .24, .36]:
				strike(d)
				run(at)
				run(.2, func(): g.yaw += s * 14.0 * dt)
				run(.3)


## drawn back and kept there while you spin on the spot
func _held() -> void:
	for d in WAYS:
		for s in [1, -1]:
			strike(d, false, true)
			run(.35)
			run(.7, func(): g.yaw += s * 11.0 * dt)
			g.release() if g.has_method("release") else null
			if g.me.act.has("W"):
				g.me.act.held = false
			run(.5)


func _blocked() -> void:
	var t = g.call_man("soldier", true)
	t.root.p = Vector3(-4.75, 0, 0)
	t.will = 99.0
	for d in WAYS:
		for s in [1, -1]:
			if t.rag or t.dead:
				g.foes.clear()
			strike(d)
			run(.28)
			run(.2, func(): g.yaw += s * 9.0 * dt)
			run(.3)
			g.yaw = -PI / 2


func _guard() -> void:
	g.guard_on = true
	for i in WAYS.size():
		var d: Vector2 = WAYS[i] / 60.0
		run(.15, func(): g.guard_p = d)
		run(.25, func(): g.yaw += (12.0 if i % 2 else -12.0) * dt)
	g.guard_on = false
	run(.3)


func _throw() -> void:
	if g.me.arm == "":
		return
	g.throwing = true
	run(.5)
	for s in [1, -1]:
		run(.4, func(): g.yaw += s * 12.0 * dt)
	g.throwing = false
	g.charge = 0.0
	run(.4)
