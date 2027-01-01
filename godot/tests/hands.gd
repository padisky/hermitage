extends SceneTree
## Shield and weapon: drop and throw the shield, put the weapon away and draw it again.
## Run: godot --headless --path godot --script res://tests/hands.gd   (names run only those parts: drop throw close sheath)

const S := preload("res://scripts/solver.gd")
var g
var bad := 0


func _initialize() -> void:
	create_timer(50.0).timeout.connect(func(): quit(3))
	var only := OS.get_cmdline_user_args()
	g = load("res://main.tscn").instantiate()
	g.keys_on = false
	root.add_child(g)
	await process_frame
	g.set_physics_process(false)
	g.mach.from_text('{"parts":[],"links":[]}')
	for t in ["drop", "throw", "close", "sheath"]:
		if only.is_empty() or t in only:
			print("== ", t)
			seed(3)
			call("_" + t)
			if g.mode == "play":
				g.stop()
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(1, bad))


func check(ok: bool, t: String) -> void:
	print("  ", "ok     " if ok else "WRONG  ", t)
	bad += int(not ok)


func ticks(n: int) -> void:
	for i in n:
		g.tick(1.0 / 60.0)


func key(k: int, on := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = on
	e.shift_pressed = shift
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: # without a window the mouse is never caught, and these two keys need that
		if k == KEY_T:
			return g.fire.key(on)
		if k == KEY_G and on:
			g.throw_off = shift
			g.throwing = not shift or not g.me.shd.is_empty()
			g.charge = 0.0
			return
		if k == KEY_G:
			if g.throwing:
				g.throw_()
			return
	g._unhandled_input(e)


func start() -> void:
	g.play()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	g.me.root.p = Vector3.ZERO
	g.me.root.pp = Vector3.ZERO
	g.me.yaw = 0.0
	g.yaw = -PI / 2
	g.pitch = 0.0
	ticks(20)


## straight ahead of you, and you look at his chest. place() would leave a second body behind
func stand(f, far: float) -> void:
	f.root.p = Vector3(far, 0, 0)
	f.root.pp = f.root.p
	ticks(20)
	g.cam.global_position = g.me.pos() + Vector3(0, 1.4, 0)


func loose(k: String) -> S.Body:
	for b in g.sim.bodies:
		if b.pt.get("k", "") == k and not b.part:
			return b
	return null


func _drop() -> void:
	start()
	g.me.shd.dam = .4
	key(KEY_X, true, true)
	ticks(90)
	var b := loose("shield")
	check(g.me.shd.is_empty() and g.me.arm == "sword" and b != null and b.p.y < .5, "Shift+X drops the shield and not the sword")
	g.use()
	check(not g.me.shd.is_empty() and absf(g.me.shd.dam - .4) < .01, "E takes it back, as worn as it was")
	key(KEY_X)
	check(g.me.arm == "" and not g.me.shd.is_empty(), "X alone still drops the sword")


func _throw() -> void:
	for kind in ["buckler", "round", "heater"]:
		for far in [1.4, 4.0]:
			start()
			g.me.give_shield(kind)
			g.call_man("", true)
			var f = g.foes[0]
			stand(f, far)
			f.dress("head", "")
			f.give_shield("")
			ticks(10)
			key(KEY_G, true, true)
			ticks(50)
			var c: float = g.charge
			var flat: float = (g.me.shd_node.global_transform.basis.x.normalized()).y
			key(KEY_G, false, true)
			var b := loose("shield")
			var v := b.v.length() if b else 0.0
			var pain0: float = f.pain
			var low := 1.0
			var near := 9.0
			for i in 90:
				ticks(1)
				if b and i < 12:
					low = minf(low, absf((b.q * Vector3.RIGHT).y))
				if b:
					near = minf(near, b.p.distance_to(f.P.chest.tf.origin))
			check(c > .9 and near < .9 and v > 5.0 and g.me.shd.is_empty() and g.me.arm == "sword" and f.pain > pain0 and flat > .8, "held %.2f, %s at %.1f m: %.1f m/s, %.1f kg, %d J, flat %.2f, nearest %.2f, pain %.0f, blood %.2f" % [flat, kind, far, v, b.m if b else 0.0, int(.5 * b.m * v * v) if b else 0, low, near, f.pain - pain0, f.C.blood - f.blood])
			g.stop()
	for p in [0.0, -.12, -.9]:
		start()
		g.pitch = p
		key(KEY_G, true, true)
		ticks(50)
		var y: float = g.me.shd_node.global_transform.basis.x.y
		check(y > .9, "looking down by %.2f it still lies level: %.2f" % [-p, y])
		g.stop()
	start()
	key(KEY_X, true, true)
	key(KEY_G, true, true)
	check(not g.throwing, "without a shield there is nothing to throw")
	key(KEY_G, true)
	ticks(30)
	key(KEY_G, false)
	check(g.me.arm == "", "G alone still throws the sword")


## a weapon thrown at somebody right in front of you
func _close() -> void:
	start()
	g.hud._process(1.0)
	var kg: float = g.me.worn_kg() + g.me.gun().kg
	check(("%d kg" % int(kg)) in g.hud._you.text, "sword %.1f, shield and armour %.1f: %s" % [g.me.gun().kg, g.me.worn_kg(), g.hud._you.text])
	g.stop()
	for k in ["sword", "axe", "mace", "spear", "knife"]:
		var hurt := []
		for far in [.8, 1.1, 1.5, 2.5]:
			start()
			g.me.give_arm(k)
			g.call_man("", true)
			var f = g.foes[0]
			stand(f, far)
			key(KEY_G)
			ticks(50)
			var p0: float = f.pain
			key(KEY_G, false)
			ticks(40)
			hurt.append(snappedf(f.pain - p0, .1))
			g.stop()
		check(hurt.min() > .5, "%s at .8, 1.1, 1.5 and 2.5 m hurts %s" % [k, hurt])


func _sheath() -> void:
	for k in ["sword", "axe", "spear"]:
		start()
		g.me.give_arm(k)
		g.me.arm_dam = .3
		ticks(10)
		key(KEY_R)
		ticks(5)
		check(g.me.arm == k, "%s: it takes a moment" % k)
		ticks(40)
		check(g.me.arm == "" and g.fire.belt.get("kept", false) and is_instance_valid(g._belt_node), "put away, and it stays there")
		key(KEY_R)
		g.attack()
		ticks(40)
		check(g.me.arm == k and absf(g.me.arm_dam - .3) < .05 and g.fire.belt.is_empty() and g.me.act.get("k", "") == k, "drawn, as worn as before, and the blow you clicked for follows")
		g.stop()
	start()
	key(KEY_R)
	ticks(40)
	g.me.give_arm("axe")
	key(KEY_R)
	ticks(60)
	check(g.me.arm == "sword" and g.fire.belt.p.k == "axe", "with two weapons they change places")
	key(KEY_T)
	key(KEY_T, false)
	ticks(10)
	check(g.me.arm == "torch" and g.fire.belt.p.k == "sword", "a torch sends the sword to the belt")
	key(KEY_R)
	ticks(60)
	check(g.me.arm == "sword" and g.fire.belt.is_empty(), "R draws it and puts the torch away")
	key(KEY_X)
	key(KEY_R)
	check(g.tuck == 0.0, "nothing to draw")
