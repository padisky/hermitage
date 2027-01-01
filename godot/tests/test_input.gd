extends SceneTree
## Uses the real mouse and keys in a window: builds a post, starts the game, strikes, guards, walks.
## Run (needs a window): godot --path godot --script res://tests/test_input.gd

var g
var bad := 0


func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	for i in 5:
		await process_frame
	g.ed.load_named("Empty ground")
	g.ed.pick("beam")
	await wait(1.2) # the camera glides there
	var a: Vector2 = g.cam.unproject_position(Vector3(0, 0, 0))
	var b: Vector2 = g.cam.unproject_position(Vector3(3, 0, 0))
	await drag(a, b, false)
	check(g.mach.parts.size() == 1 and absf(g.mach.parts[0].b[0] - 3.0) < .01, "dragging the mouse lays a beam to where you point: %s" % str(g.mach.parts[0].b))
	await drag(a, g.cam.unproject_position(Vector3(0, 3, 0)), false)
	check(g.mach.parts.size() == 2 and g.mach.parts[1].b[1] > 2.5, "dragged upwards it stands upright")
	g.ed.pick("select")
	await drag(g.cam.unproject_position(Vector3(0, 2, 0)), g.cam.unproject_position(Vector3(0, 2, 0)), false)
	check(g.ed.sel == 2, "a click selects it")
	await handle("select", "axis", 1, Vector2(0, -60))
	check(g.mach.part(2).a[1] > .2, "the green arrow lifts it to %.1f m" % g.mach.part(2).a[1])
	key(KEY_Z, true)
	await wait(.1)
	await click(Vector3(0, 2, 0))
	await handle("rotate", "end", 1, Vector2(120, 40))
	check(g.mach.part(2).b[1] < 2.95 and absf(g.mach.part(2).a[1]) < .01, "the ball at its end swings it: %s" % str(g.mach.part(2).b))
	key(KEY_Z, true)
	await wait(.1)
	await click(Vector3(0, 2, 0))
	var was := str(g.mach.part(2))
	await handle("rotate", "ring", 2, Vector2(50, 50))
	check(str(g.mach.part(2)) != was, "a ring turns it: %s" % str(g.mach.part(2).b))
	key(KEY_Z, true)
	await wait(.1)
	await click(Vector3(0, 2, 0))
	var long: float = g.mach.part(2).b[1] - g.mach.part(2).a[1]
	var top := -1
	g.ed.pick("resize")
	var hs: Array = g.ed.handles()
	for h in hs:
		if top < 0 or h.at.y > hs[top].at.y:
			top = h.i
	await handle("resize", "size", top, Vector2(0, -50))
	check(g.mach.part(2).b[1] - g.mach.part(2).a[1] > long + .2, "the top cube makes it longer: %.2f m" % (g.mach.part(2).b[1] - g.mach.part(2).a[1]))
	key(KEY_Z, true)
	g.ed.pick("select")
	await wait(.1)
	var p0: Vector2 = g.cam.unproject_position(Vector3(-1.5, 0, 0))
	await drag(p0 + Vector2(-40, -260), g.cam.unproject_position(Vector3(4, 0, 0)) + Vector2(60, 60), false)
	check(g.ed.grp.size() == 2, "a box over empty ground selects both: %d" % g.ed.grp.size())
	await click(Vector3(0, 2, 0))
	key(KEY_DELETE)
	await wait(.1)
	check(g.mach.parts.size() == 1, "Delete removes it")
	key(KEY_Z, true)
	await wait(.1)
	check(g.mach.parts.size() == 2, "Ctrl+Z brings it back")
	key(KEY_ENTER)
	await wait(.6)
	check(g.mode == "play", "Enter starts the game")
	var p: Vector3 = g.me.root.p
	hold(KEY_W, true)
	await wait(.7)
	hold(KEY_W, false)
	await wait(.1)
	check(g.me.root.p.distance_to(p) > 1.0, "W walks %.1f m" % g.me.root.p.distance_to(p))
	move(Vector2(60, 0))
	mouse(MOUSE_BUTTON_LEFT, true, Vector2(800, 450))
	await wait(.05)
	check(g.me.act.has("W") and g.me.act.dir.x > .8, "mouse to the right and left click: a cut from the right")
	mouse(MOUSE_BUTTON_LEFT, false, Vector2(800, 450))
	await wait(1.2)
	check(g.me.act.is_empty(), "the cut ends by itself")
	mouse(MOUSE_BUTTON_RIGHT, true, Vector2(800, 450))
	await wait(.1)
	var yaw0: float = g.yaw
	for i in 5:
		move(Vector2(-30, -10))
	await wait(.15)
	check(not g.me.guard.is_empty() and g.me.guard.x < -.6 and g.me.guard.y > .15, "with right click held the mouse moves the guard to %.2v" % g.guard_p)
	check(absf(g.yaw - yaw0) < .15, "while you hardly turn")
	for i in 10:
		move(Vector2(-60, 0))
	await wait(.1)
	check(absf(g.yaw - yaw0) > .6, "past its reach the mouse turns you")
	mouse(MOUSE_BUTTON_RIGHT, false, Vector2(800, 450))
	mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(800, 450))
	await wait(.05)
	check(g.me.act.has("W") and g.me.act.dir.z > 0, "wheel up thrusts")
	await wait(1.3)
	hold(KEY_G, true)
	await wait(.6)
	check(g.charge > .4, "holding G fills the circle for a weapon: %.2f" % g.charge)
	hold(KEY_G, false)
	await wait(.1)
	check(g.me.arm == "" and g.charge == 0.0, "letting go throws it")
	key(KEY_T)
	await wait(2.4)
	check(g.me.arm == "torch" and g.me.arm_p.get("lit", false), "T takes a torch and lights it: " + g.me.arm)
	key(KEY_T)
	await wait(.4)
	check(g.me.arm != "torch", "T again puts it away")
	hold(KEY_Z, true)
	await wait(.3)
	check(g.dig_on, "holding Z throws earth")
	hold(KEY_Z, false)
	await wait(.2)
	key(KEY_TAB)
	await wait(.1)
	g.hud.strength.value = 20.0
	check(g.me.str == 20.0 and g.hud.menu_open(), "Tab frees the mouse, the slider makes you 20 times as strong")
	key(KEY_V)
	await wait(.6)
	check(g.xray and g.me.P.chest.node.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.has_meta("bone") and m.visible), "V shows bones")
	key(KEY_V)
	var t0: float = g.sim.time
	g.slow_on = true
	g.heavy(null)
	await wait(.5)
	check(g.sim.time - t0 < .25, "after a heavy blow time runs slowly: %.2f s in half a second" % (g.sim.time - t0))
	await wait(1.6)
	key(KEY_TAB)
	await wait(.1)
	key(KEY_1)
	key(KEY_2)
	await wait(1.0)
	check(g.foes.size() == 2, "1 and 2 call a man and the troll")
	key(KEY_ESCAPE)
	await wait(.2)
	check(g.mode == "build" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc goes back to building")
	print("ALL GOOD" if bad == 0 else "%d PROBLEMS" % bad)
	quit(mini(1, bad))


func check(ok: bool, t: String) -> void:
	print("  ", "ok     " if ok else "WRONG  ", t)
	bad += int(not ok)


func wait(s: float) -> void:
	await create_timer(s).timeout


func mouse(b: int, on: bool, at: Vector2, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = on
	e.position = at
	e.global_position = at
	e.shift_pressed = shift
	Input.parse_input_event(e)


func move(by: Vector2, at := Vector2(800, 450), shift := false) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = by
	e.position = at
	e.global_position = at
	e.shift_pressed = shift
	Input.parse_input_event(e)


func drag(a: Vector2, b: Vector2, shift: bool) -> void:
	mouse(MOUSE_BUTTON_LEFT, true, a, shift)
	await process_frame
	move(b - a, b, shift)
	await process_frame
	mouse(MOUSE_BUTTON_LEFT, false, b, shift)
	await wait(.1)


func click(at: Vector3) -> void:
	g.ed.pick("select")
	var p: Vector2 = g.cam.unproject_position(at)
	await drag(p, p, false)


## grabs a handle in its middle and pulls it
func handle(t: String, how: String, i: int, by: Vector2) -> void:
	g.ed.pick(t)
	await wait(.05)
	for h in g.ed.handles():
		if h.how == how and h.i == i:
			var at: Vector2 = h.pts[0].lerp(h.pts[1], .7) if how == "axis" else h.pts[4] if how == "ring" else h.pts[0]
			await drag(at, at + by, false)
			return
	print("  no handle ", how, " ", i)


func hold(k: int, on: bool, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)


func key(k: int, ctrl := false) -> void:
	hold(k, true, ctrl)
	hold(k, false, ctrl)
