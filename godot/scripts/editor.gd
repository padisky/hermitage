extends CanvasLayer
## Building: pick a tool, drag in the world. Move, Resize and Rotate have handles, like in the browser version.
## What a change does to the plan is in shaping.gd, how the panels look is in ui.gd.

const S := preload("res://scripts/solver.gd")
const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Sh := preload("res://scripts/shaping.gd")
const Mo := preload("res://scripts/models.gd")
const Ui := preload("res://scripts/ui.gd")
const Trial := preload("res://scripts/trial.gd")

const TOOLS := [["select", "Move"], ["resize", "Resize"], ["rotate", "Rotate"], ["beam", "Beam"], ["log", "Log"], ["stone", "Stone"], ["platform", "Platform"], ["wall", "Wall"], ["stairs", "Stairs"], ["hang", "Hang"], ["winch", "Winch"], ["pulley", "Pulley"], ["rope", "Rope"], ["gear", "Gear"], ["wheel", "Wheel"], ["axle", "Axle"], ["blade", "Blade"], ["axehead", "Axe head"], ["saw", "Saw"], ["spring", "Spring"], ["nail", "Nail"], ["hinge", "Hinge"], ["lock", "Lock"], ["pit", "Pit"], ["lever", "Lever"], ["plate", "Plate"], ["erase", "Erase"]]
const HINT := {
	select = "Drag a part to move it freely, or drag an arrow for one axis only. Drag over empty ground to select several, Shift-click adds one. Beams that hold a part stretch along with it.",
	rotate = "Click a part, then drag a ring to turn it, or grab the ball at an end to swing it around its other end. Steps of 15°, hold Shift for 1°.",
	resize = "Click a part, then drag its cubes. With several parts selected, the cubes stretch the whole machine.",
	beam = "Drag from one end to the other. Start on a part to build off it. Touching parts are nailed together. What starts on a gear, a wheel or an axle turns with it.",
	log = "Drag from the back end to the point.",
	stone = "Click to place. Nail it to an arm as a counterweight, or hang it.",
	platform = "Drag from corner to corner. Start on top of a part to use its height, otherwise it uses the height below.",
	wall = "Drag along the ground, or along a platform. Trolls walk around walls.",
	stairs = "Drag from the bottom step towards the top. End at a platform and the height fits itself.",
	hang = "Click a log, beam or stone. It gets straight, equal chains up to whatever is above it, so it can swing.",
	winch = "Click the ground. Tie a rope to it, then hold F beside it to wind, Shift + F to let it down.",
	pulley = "Click a beam, then run a rope through the pulley to change the direction of the pull.",
	rope = "Click the start, click any pulleys on the way, then double-click the end. Tie it to a winch or gear to wind it.",
	gear = "Click a beam, log, wall or platform. Point at a gear's rim to mesh with it, or at its middle to put one more on its axle. Ctrl + wheel changes the size, R turns the gear. A small gear driving a big one gives more force. Start a beam on a gear and it turns along.",
	wheel = "Click the side of a beam, log, wall or platform. A cart needs at least three, and nothing of it may be dug into the ground. Push it with C, or tick the crank and turn it with F, the other way with Shift + F. A gear also fits on its axle. Mirror puts one on the other side too.",
	axle = "Drag from a gear, a wheel or a beam to where the rotation has to go. It turns in every beam or wall it passes through, and everything on it turns along. Then click the axle with the Gear or Wheel tool, or start a beam on it. The Nail tool makes the axle and a beam it passes through turn as one. Shift drags it at any angle. To wind a rope, put a gear or disc on it.",
	blade = "Drag from where it is bolted on to its point. Both edges cut when the machine moves it, the flat only bruises. Start it on a gear, an axle or a beam that turns, and its edge goes first. R turns it by 90°.",
	axehead = "Click the side of a beam or a log. The edge points away from it, so put it on the side that goes first when the beam swings. R turns it by 90°, Ctrl + wheel changes the size.",
	saw = "Put it on an axle, or on the side of a beam, like a gear. It has to turn fast to cut: drive it with a big gear on a small one, or tick the crank. It goes through flesh, wood and ropes. Ctrl + wheel changes the size, R turns it.",
	spring = "Click one end, then the other.",
	nail = "Click where two parts touch. Nailed to a gear, a wheel or an axle, a part turns along with it. With a colour, its lever or plate lets go of the nail.",
	hinge = "Click where two parts touch, or where a part lies on the ground, to let it turn. Auto picks the edge you click for platforms. Near the rim of a gear it makes a rod that is pushed and pulled as the gear turns.",
	lock = "Click where two parts touch, or where a part lies on the ground. It holds them together until a lever of its colour opens it.",
	pit = "Drag on the ground to dig a hole. Cover it with a platform, hinge one edge, lock the other. Draw logs upwards from the bottom for spikes.",
	lever = "Click the ground. It opens everything of its colour.",
	plate = "Click the ground. It opens its colour when somebody steps on it.",
	erase = "Click a part, rope or nail.",
}
const FIELD := {
	face = ["Faces (R turns it)", ["auto", "side", "front", "flat"]], mat = ["Material", ["Pine", "Oak", "Ironwood", "Iron", "Stone"]], kind = ["Kind", ["Rope", "Chain"]],
	col = ["Opens with", ["none", "red", "blue", "yellow"]], turn = ["Turns around", ["auto", "x", "y", "z"]],
	depth = ["Depth", .6, 7.0, .2], t = ["Thickness", 4, 70, 2], t2 = ["Width", 4, 200, 2], sharp = ["Point", 0, 100, 5], flex = ["Flexibility", 0, 400, 10], size = ["Size", 20, 160, 5], teeth = ["Teeth", 8, 60, 2], slack = ["Slack", 0, 60, 5],
	th = ["Thickness", .06, .6, .02], h = ["Height", .2, 6.0, .2], w = ["Width", .6, 4.0, .2], power = ["Strength", .5, 20.0, .5], rest = ["Relaxed length", 20, 150, 5],
	legs = ["Stand it on four posts"], mid = ["Add posts in the middle too"], dig = ["Dig into the ground"], crank = ["Hand crank (you turn it)"], smooth = ["Smooth disc, no teeth"],
	roll = ["Turned by 90° (R)"],
	over = ["Sticks out past the beams", 0.0, 1.0, .05],
	rad = ["Radius", .15, 1.2, .05], wide = ["Thickness", .06, .5, .02], back = ["The crank drives the other way"],
}
const QUICK := {KEY_1: "select", KEY_2: "beam", KEY_3: "log", KEY_4: "stone", KEY_5: "rope", KEY_6: "hinge", KEY_7: "lever", KEY_8: "gear", KEY_9: "winch", KEY_0: "erase", KEY_G: "select", KEY_T: "rotate", KEY_X: "erase"}
const AXC := [Color(.878, .282, .235), Color(.486, .702, .259), Color(.29, .565, .851)]
const HOT := Color(1, .95, .75)
const CREAM := Color(1, .914, .69)
const YELLOW := Color(1, .82, .29)
const NOR := {side = Vector3.BACK, front = Vector3.RIGHT, top = Vector3.UP}
const HANDLED := ["select", "resize", "rotate"]

var g
var tool := "select"
var opt := {
	select = {}, resize = {}, rotate = {}, hang = {}, pulley = {}, erase = {},
	beam = {mat = "Oak", t = 24, t2 = 24, flex = 100, dig = true}, log = {mat = "Oak", t = 40, flex = 100, sharp = 85, dig = false}, stone = {size = 80},
	platform = {mat = "Oak", th = .16, flex = 100, h = 2.4, legs = true, mid = false}, wall = {mat = "Oak", th = .2, h = 2.4, dig = true}, stairs = {mat = "Oak", h = 2.4, w = 1.4},
	winch = {power = 5}, rope = {kind = "Rope", slack = 0, col = "none"}, gear = {mat = "Oak", teeth = 24, face = "auto", crank = false, smooth = false}, wheel = {mat = "Oak", rad = .45, wide = .14, face = "auto", crank = false, back = false}, axle = {mat = "Oak", t = 10, over = .35}, blade = {t2 = 10, roll = false}, axehead = {t2 = 30, roll = false}, saw = {rad = .4, face = "auto", crank = false}, spring = {power = 3, rest = 50, col = "none"},
	nail = {col = "none"}, hinge = {turn = "auto"}, lock = {col = "red"}, pit = {depth = 3.0}, lever = {col = "red"}, plate = {col = "blue"},
}
var view := "3d"
var depth := {side = 0.0, front = 0.0, top = 0.0}
var mirror := false
var stretch := true
var nail_on := true
var sel := -1 ## the part whose options you see
var grp: Array = [] ## every selected part
var sel_link := {}
var ready_made := {}
var undo: Array[String] = []
var redo: Array[String] = []
var tr := Trial.new()
var film := Trial.new()

# the camera flies
var eye := Vector3(5.5, 5.2, 11.5)
var yaw := .43
var tilt := -.27
var zoom := 9.0
var _look := {}
var _glide = null

var _base := "" ## the plan as it was after the last finished change
var _drag := {}
var _nodes: Array = []
var _ghost: Node3D
var _ghost_key := ""
var _hot := {} ## the handle under the mouse
var _hover := {} ## the part or link that you would get
var _snap := {}
var _m := Vector2.ZERO
var _fine := false
var _quiet := 0.0
var _tried := true
var _filming := false

var _root := Control.new()
var _over := Control.new()
var _left: Ui.Side
var _right: Ui.Side
var _buttons := {}
var _views := {}
var _depth_row: HBoxContainer
var _depth_text: Label
var _loads: CheckBox
var _place: CheckBox
var _what: Label
var _hint: Label
var _opts := VBoxContainer.new()
var _facts: Label
var _advice := VBoxContainer.new()
var _names := OptionButton.new()
var _file := LineEdit.new()
var _tip := Label.new()
var _tip_t := 0.0


func _ready() -> void:
	ready_made = JSON.parse_string(FileAccess.get_file_as_string("res://machines/ready_made.json"))
	_root.theme = Ui.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_paint)
	_root.add_child(_over)
	_panels()
	_list()
	_views["3d"].set_pressed_no_signal(true)
	_depth_row.visible = false
	pick("select")


func _panels() -> void:
	_left = Ui.Side.new(286)
	_root.add_child(_left)
	var v := _left.body
	v.add_child(Ui.head("Hermitage", 31))
	v.add_child(Ui.big("Enter the valley", func():
		g.go_to("valley")
		g.begin = "mouth"
		g.play()))
	_place = Ui.check("Build before the king's camp", false, func(on): g.go_to("valley" if on else "clearing"))
	v.add_child(_place)
	v.add_child(Ui.button("Make another valley", func(): g.go_to("valley", randi_range(1, 99999))))
	var grid := GridContainer.new()
	grid.columns = 4
	v.add_child(grid)
	for t in TOOLS:
		var b := Ui.button(t[1], func(): pick(t[0]))
		b.toggle_mode = true
		b.custom_minimum_size.x = 60
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 14)
		for s in ["normal", "hover", "pressed"]:
			var o: StyleBoxFlat = Ui.theme().get_stylebox(s, "Button").duplicate()
			o.content_margin_left = 1
			o.content_margin_right = 1
			b.add_theme_stylebox_override(s, o)
		for k in QUICK:
			if QUICK[k] == t[0] and k <= KEY_9:
				var n := Ui.text(char(k), Color(Ui.SOFT, .8), 10)
				n.position = Vector2(4, 0)
				b.add_child(n)
		grid.add_child(b)
		_buttons[t[0]] = b
	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	v.add_child(row)
	for t in [["3d", "3D"], ["side", "Side"], ["front", "Front"], ["top", "Floor"], ["all", "Show all"]]:
		var b := Ui.button(t[1], func(): set_view(t[0]))
		b.toggle_mode = t[0] != "all"
		row.add_child(b)
		_views[t[0]] = b
	_depth_text = Ui.text("")
	_depth_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_depth_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_depth_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_depth_text.custom_minimum_size.x = 150
	_depth_row = Ui.side_by_side([Ui.button("−", func(): set_depth(-.1)), _depth_text, Ui.button("+", func(): set_depth(.1))])
	v.add_child(_depth_row)
	v.add_child(Ui.check("Mirror to the other side", false, func(on): mirror = on))
	_loads = Ui.check("Show loads in colour (V)", false, func(on): g.see_loads(on))
	v.add_child(_loads)
	v.add_child(Ui.check("Stretch beams that hold it", true, func(on): stretch = on))
	v.add_child(Ui.check("Nail touching parts", true, func(on): nail_on = on))
	v.add_child(Ui.side_by_side([Ui.button("Undo", func(): back(undo, redo)), Ui.button("Redo", func(): back(redo, undo))]))
	_names.focus_mode = Control.FOCUS_NONE
	_names.custom_minimum_size.y = 36
	_names.fit_to_longest_item = false
	_names.item_selected.connect(func(i):
		if i > 0:
			load_named(_names.get_item_text(i)))
	v.add_child(_names)
	_file.placeholder_text = "name of your machine"
	_file.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sv := Ui.button("Save", save)
	sv.size_flags_horizontal = Control.SIZE_FILL
	sv.custom_minimum_size.x = 64
	v.add_child(Ui.side_by_side([_file, sv]))
	v.add_child(Ui.button("Show movement", show_movement))
	v.add_child(HSeparator.new())
	v.add_child(g.look.panel())
	_left.foot.add_child(Ui.big("Run the machine", run))
	_right = Ui.Side.new(270, true)
	_root.add_child(_right)
	v = _right.body
	_what = Ui.head("")
	_hint = Ui.text("", Ui.SOFT)
	_facts = Ui.text("", Ui.SOFT)
	for c in [_what, _hint, _opts, _facts, _advice]:
		v.add_child(c)
	_root.add_child(Ui.keys([["WASD", "fly"], ["Space C", "up, down"], ["Shift", "faster"], ["Hold right mouse", "look"], ["Wheel", "nearer"], ["Middle mouse", "slide"], ["Alt + right mouse", "circle"], ["F", "show part or all"], ["Right click", "cancel"], ["0–9", "tools"], ["R", "turn"], ["Ctrl D", "copy"], ["Del", "delete"], ["Ctrl Z", "undo"], ["F1", "old or new look"], ["Enter", "run"]]))
	_root.add_child(Ui.title(_tip))


func run() -> void:
	g.begin = "machine"
	g.play()


func _list() -> void:
	_names.clear()
	_names.add_item("Load a machine…")
	_names.add_item("Empty ground")
	for n in ready_made:
		_names.add_item(n)
	DirAccess.make_dir_recursive_absolute("user://machines")
	for f in DirAccess.get_files_at("user://machines"):
		_names.add_item(f.get_basename() + " (yours)")


func tip(t: String) -> void:
	_tip.text = t
	_tip_t = 2.2


func open() -> void:
	visible = true
	_quiet = 0.0
	_tried = false
	set_view(view)


func close() -> void:
	visible = false
	stop_drag()
	_nodes.clear()
	_filming = false
	film = Trial.new()
	select([])
	g.cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	g.cam.fov = 70.0
	g.cam.near = .05
	g.cam.far = 300.0


# ---------------------------------------------------------------- the plan

func load_ready(n: String) -> void:
	g.mach.from_text(JSON.stringify(ready_made[n]))
	_loaded()
	undo.clear()


## you build somewhere else now
func moved() -> void:
	_loaded()
	undo.clear()
	redo.clear()
	_place.set_pressed_no_signal(g.map == "valley")


func load_named(n: String) -> void:
	undo.append(g.mach.to_text())
	if n == "Empty ground":
		g.mach.from_text('{"parts":[],"links":[]}')
	elif ready_made.has(n):
		g.mach.from_text(JSON.stringify(ready_made[n]))
	else:
		g.mach.from_text(FileAccess.get_file_as_string("user://machines/%s.json" % n.trim_suffix(" (yours)")))
	_loaded()


func _loaded() -> void:
	_names.select(0)
	select([])
	g.add_camp()
	_base = g.mach.to_text()
	changed()
	show_all()


func save() -> void:
	var n := _file.text.validate_filename().strip_edges()
	if n == "":
		return tip("Type a name first")
	var f := FileAccess.open("user://machines/%s.json" % n, FileAccess.WRITE)
	f.store_string(g.mach.to_text(true))
	f.close()
	tip("Saved as %s" % n)
	_list()
	_file.release_focus()


## the plan is different now: draw it, and test it again as soon as you stop
func changed() -> void:
	g.rebuild()
	tr.done = true
	_tried = false
	_quiet = 0.0
	_filming = false
	film = Trial.new()


## a change is finished: it can be undone, and is shown
func commit() -> void:
	var now: String = g.mach.to_text()
	if now != _base:
		undo.append(_base)
		if undo.size() > 80:
			undo.pop_front()
		redo.clear()
		_base = now
		if visible and g.keys_on:
			g.sfx.play("wood", .35, eye, randf_range(.9, 1.15))
	changed()
	select(grp)


func back(from: Array[String], to: Array[String]) -> void:
	if from.is_empty():
		return
	to.append(_base)
	g.mach.from_text(from.pop_back())
	_base = g.mach.to_text()
	select([])
	changed()


## tests it at once and says what would break
func test() -> String:
	tr.start(g.mach.to_text(true))
	tr.step(1e9)
	_tried = true
	facts()
	return "It holds." if tr.warn.is_empty() else "\n".join(tr.warn)


func show_movement() -> void:
	film.start(g.mach.to_text(true), true)
	_filming = true
	tip("Trying it out…")


func link_strain(l) -> float:
	var i: int = g.mach.links.find(l)
	return tr.links[i] if i >= 0 and i < tr.links.size() else -1.0


# ---------------------------------------------------------------- the panels

func loads_shown() -> void:
	_loads.set_pressed_no_signal(g.xray)
	g.draw_ropes()


func pick(t: String) -> void:
	var keep: bool = HANDLED.has(t) and HANDLED.has(tool)
	tool = t
	stop_drag()
	_nodes.clear()
	_hot = {}
	_hover = {}
	for k in _buttons:
		_buttons[k].set_pressed_no_signal(k == t)
	if t in ["platform", "wall", "stairs", "pit"] and view in ["side", "front"]:
		set_view("3d")
	select(grp if keep else [])


func set_view(v: String) -> void:
	if v == "all":
		show_all()
		return
	var was := view
	view = v
	for k in _views:
		_views[k].set_pressed_no_signal(k == v)
	set_depth(0.0)
	_depth_row.visible = v != "3d"
	if v != "3d" or was != "3d":
		show_all()


func set_depth(d: float) -> void:
	if view != "3d":
		depth[view] = snappedf(clampf(depth[view] + d, 0.0 if view == "top" else -8.0, 8.0), .1)
		_depth_text.text = "%s %.1f m" % ["Height" if view == "top" else "Depth", depth[view]]


## selects these parts. The last one shows its options
func select(ids: Array) -> void:
	grp = ids.filter(func(i): return not g.mach.part(i).is_empty()).map(func(i): return int(i))
	sel = grp[-1] if not grp.is_empty() else -1
	if not grp.is_empty() or not g.mach.links.has(sel_link):
		sel_link = {}
	panel()


func select_link(l: Dictionary) -> void:
	grp = []
	sel = -1
	sel_link = l
	panel()


func _add_or_drop(id: int) -> void:
	select(grp.filter(func(i): return i != id) if grp.has(id) else grp + [id])


## what the options on the right change: the selected part, the selected joint, or the next thing you make
## the tool that makes such a part
static func _kind(p: Dictionary) -> String:
	return "wheel" if M.is_wheel(p) else "saw" if p.get("saw", false) else ("axehead" if p.blade == "axe" else "blade") if p.has("blade") else p.k


func _about() -> Array:
	if sel > 0:
		return [_kind(g.mach.part(sel)), g.mach.part(sel)]
	if not sel_link.is_empty():
		return [sel_link.k, sel_link]
	return [tool, opt[tool]]


func panel() -> void:
	var a := _about()
	var kind: String = a[0]
	var chosen := sel > 0 or not sel_link.is_empty()
	var n := kind.capitalize()
	for t in TOOLS:
		if t[0] == kind:
			n = t[1]
	_what.text = "%d parts selected" % grp.size() if grp.size() > 1 else n + (" (selected)" if chosen else "")
	_hint.text = HINT[tool]
	for c in _opts.get_children():
		_opts.remove_child(c)
		c.queue_free()
	if grp.size() < 2:
		var o: Dictionary = opt[kind].duplicate() if opt.has(kind) else {}
		if chosen:
			for k in o:
				if k in ["dig", "crank", "smooth", "legs", "mid", "back", "roll"]:
					o[k] = false
			if kind == "beam":
				o.t2 = a[1].t
			if o.has("flex"):
				o.flex = 100
			if kind in ["wall", "platform"]:
				o.th = M.thick(a[1])
			o.merge(a[1], true)
			if kind in ["gear", "wheel", "saw"]:
				o.face = Sh.face_of(M.v(a[1].n))
			if kind == "platform":
				o.h = a[1].a[1]
		for k in opt.get(kind, {}):
			if not (chosen and k == "over") and not (k == "flex" and not o.mat in M.Flex.WOODS): # only wood bends
				_field(kind, k, o)
	if chosen:
		_opts.add_child(Ui.side_by_side([Ui.button("Copy", copy_sel), Ui.button("Delete", delete)] if sel > 0 else [Ui.button("Delete", delete)]))
	facts()


func words(kind: String, k: String, v: float) -> String:
	match k:
		"power": return "pulls %d kg" % int(450.0 * S.HANDLE * v / S.DRUM / R.GRAV) if kind == "winch" else "%.1f kN per metre" % v
		"depth", "h", "w": return "%.1f m" % v
		"th", "rad", "wide", "over": return "%d cm" % roundi(v * 100.0)
		"t", "t2", "size": return "%d cm" % int(v)
		"flex":
			if v <= 0.0:
				return "stiff, it only breaks"
			if sel <= 0:
				return "%d%%" % int(v)
			var p: Dictionary = _about()[1].duplicate()
			p.flex = v
			var s := M.Flex.sag(p)
			return "%d%%, gives %d cm" % [int(v), roundi(s * 100.0)] if s >= M.Flex.LEAST else "%d%%, hardly gives" % int(v)
		"sharp": return "blunt end" if v < 20 else "rough-hewn" if v < 55 else "sharp" if v < 85 else "needle"
		"slack": return "%d%%" % int(v)
		"rest": return "%d%% of drawn" % int(v)
	return str(int(v))


func _field(kind: String, k: String, o: Dictionary) -> void:
	var f: Array = FIELD[k]
	if kind in ["blade", "axehead"] and k == "t2":
		f = ["Width", 4, 30, 1] if kind == "blade" else ["Size", 14, 60, 2]
	if f.size() == 1:
		_opts.add_child(Ui.check(f[0], o[k], func(on): set_opt(k, on, true)))
	elif f[1] is Array:
		var l: Array = f[1].filter(func(x): return not (x == "Stone" and not kind in ["wall", "platform", "stairs"]) and not (k == "col" and x == "none" and kind in ["lever", "plate", "lock"]))
		_opts.add_child(Ui.text("Colour" if k == "col" and kind in ["lever", "plate"] else f[0]))
		_opts.add_child(Ui.choice(l, o[k], func(x): set_opt(k, x, true), R.COL if k == "col" else {}))
	else:
		_opts.add_child(Ui.slider(f[0], [f[1], f[2], f[3]], o[k], func(x): return words(kind, k, x), func(x): set_opt(k, x, false), func(): set_opt("", 0, true)))


## done: the change is finished, otherwise you are still dragging a slider
func set_opt(k: String, x, done: bool) -> void:
	var a := _about()
	var o: Dictionary = a[1]
	if k == "":
		if sel > 0 or not sel_link.is_empty():
			commit()
		return
	if k == "face" and sel > 0 and g.mach.part(Sh.num(o, "on")).get("k", "") == "axle":
		tip("It faces the way its axle goes")
		return panel()
	if k == "face" and sel > 0:
		if x != "auto":
			Sh.reface(g.mach, o, x, eye)
		commit()
		return
	var all := [o]
	if sel > 0 and mirror and Sh.num(o, "m") > 0 and not g.mach.part(o.m).is_empty():
		all.append(g.mach.part(o.m))
	for p in all:
		p[k] = x
		if sel > 0:
			if p.k == "platform" and k == "h":
				p.a[1] = x
				p.b[1] = x
			p.dug = g.mach.is_dug(p)
			if M.flat(p):
				Sh.fix_legs(g.mach, p)
				Sh.renail(g.mach, p)
		elif k == "turn" and not sel_link.is_empty():
			p.ax = M.arr(_hinge_axis(p))
	if sel > 0 or not sel_link.is_empty():
		if done:
			commit()
		else:
			changed()


func facts() -> void:
	var kg := 0.0
	for p in g.mach.parts:
		kg += M.mass_of(p)
	var t := "%d parts, %d kg." % [g.mach.parts.size(), int(kg)]
	if grp.size() > 1:
		t += " %d selected." % grp.size()
	elif sel > 0:
		var p: Dictionary = g.mach.part(sel)
		t += " Selected: %s, %d kg." % [M.name_of(p), int(M.mass_of(p))]
		if p.k == "gear":
			for q in g.mach.parts:
				if q != p and q.k == "gear":
					var x := Sh.meshes(q, p)
					if x > 0.0:
						t += " " + _ratio(x, q)
		if tr.strain.has(sel):
			var s: Dictionary = tr.strain[sel]
			if p.k == "platform":
				t += " It cannot hold itself." if s.own >= 1.0 else " It would break under you." if s.you >= .97 else " Holds you, but a troll would break it." if s.troll >= .85 else " Strong enough for a troll."
			else:
				t += " It carries %d%% of what it can." % int(minf(9.99, s.own) * 100.0)
	_facts.text = t
	for c in _advice.get_children():
		_advice.remove_child(c)
		c.queue_free()
	for w in tr.warn:
		var b := PanelContainer.new()
		b.add_theme_stylebox_override("panel", Ui.flat(Color(.29, .137, .125), 7, 0, Ui.LINE, Vector2(10, 8)))
		b.add_child(Ui.text(w))
		_advice.add_child(b)


static func _ratio(x: float, q: Dictionary) -> String:
	var n := "Meshes with the %d-tooth gear: " % int(q.teeth)
	return n + ("%.1f× the force, turns slower." % x if x > 1.01 else "turns %.1f× faster, with less force." % (1.0 / x) if x < .99 else "same speed and force.")


# ---------------------------------------------------------------- on the screen

func scr(p: Vector3) -> Vector2:
	return g.cam.unproject_position(p)


func seen(p: Vector3) -> bool:
	return not g.cam.is_position_behind(p)


## how many pixels a metre is at this place
func px(p: Vector3) -> float:
	return maxf(.001, scr(p).distance_to(scr(p + g.cam.global_transform.basis.x))) if seen(p) else 1.0


func _h() -> float:
	return _over.size.y if _over.size.y > 1.0 else 900.0


func ray_o() -> Vector3:
	return g.cam.project_ray_origin(_m)


func ray_d() -> Vector3:
	return g.cam.project_ray_normal(_m)


func ahead() -> Vector3:
	return -g.cam.global_transform.basis.z


## where the line of sight goes through the plane through c with this normal
func on_plane(c: Vector3, n: Vector3) -> Vector3:
	var q := ray_d().dot(n)
	return ray_o() + ray_d() * ((c - ray_o()).dot(n) / (q if absf(q) > 1e-5 else 1e-5))


## the point at this height. When you look along the ground that is too far away: then across your view
func on_level(y: float) -> Vector3:
	if view != "3d":
		return on_plane(NOR[view] * depth[view], NOR[view])
	var p := on_plane(Vector3(0, y, 0), Vector3.UP)
	if (p - ray_o()).dot(ray_d()) > 0.0 and Vector2(p.x, p.z).length() < 28.0:
		return p
	var n := (ahead() * Vector3(1, 0, 1)).normalized()
	p = on_plane(eye + n * 10.0, n)
	return Vector3(p.x, y, p.z)


## what the mouse points at: {t, id, at, n}
func point() -> Dictionary:
	return point_ray(ray_o(), ray_d())


func point_ray(o: Vector3, d: Vector3, skip := {}) -> Dictionary:
	var best := {}
	for l in g.mach.live.values():
		if skip.has(int(l.p.id)):
			continue
		var t := -1.0
		var b: S.Body = l.frame if l.frame else l.body
		if l.p.k == "gear" and b:
			var k: Vector3 = b.q * Vector3.BACK
			if absf(d.dot(k)) > .05:
				var x := (b.p - o).dot(k) / d.dot(k)
				if x > 0.0 and (o + d * x).distance_to(b.p) < M.gear_r(l.p) + .04:
					t = x - .05
			if t < 0.0:
				t = S.ray(b, o, d, 90.0)
		elif b:
			t = S.ray(b, o, d, 90.0, 0.0 if M.boxy(l.p) else .015)
		elif l.p.k != "pit":
			var c: Vector3 = l.node.position + Vector3(0, .6 if l.p.k == "lever" else 0.0, 0)
			var x := (c - o).dot(d)
			if x > 0.0 and (o + d * x).distance_to(c) < (.5 if l.p.k == "lever" else .7 if l.p.k == "plate" else .2):
				t = x
		if t >= 0.0 and (best.is_empty() or t < best.t):
			best = {t = t, id = int(l.p.id), at = o + d * t}
	var gt := -o.y / d.y if d.y < -.001 else 999.0
	if not g.sim.pits.is_empty() and gt < 900.0:
		var q := o + d * gt
		var pit: Dictionary = g.sim.pit_at(q.x, q.z)
		if not pit.is_empty():
			gt = -(o.y + pit.d) / d.y
	if best.is_empty() or gt < best.t:
		return {t = gt, id = 0, at = o + d * minf(gt, 90.0), n = Vector3.UP}
	best.n = _normal(best.id, best.at)
	if best.id >= 5000: # the camp is not yours to change
		best.id = 0
	return best


func _normal(id: int, at: Vector3) -> Vector3:
	var l: M.Live = g.mach.live[id]
	var b := l.body
	if not b or l.frame:
		return Vector3.UP
	if b.bo.size() > 0:
		return b.q * S.box_n(b.bo[0], b.bh[0], b.to_l(at))
	if b.ca.size() > 0:
		var a := b.to_w(b.ca[0])
		var e := b.to_w(b.cb[0])
		return (at - (a + (e - a) * S.seg_seg(at, at, a, e).y)).normalized()
	return Vector3.UP


## ropes, chains, springs and nails are thin: they count when you point close by and nothing is in front of them
func link_at(joints_only := false) -> Dictionary:
	var h := point()
	var far: float = h.t if h.id else 1e9
	var best := {}
	for o in g.mach.live_links:
		var l: Dictionary = o.l
		if l.has("nodes"):
			if joints_only:
				continue
			for i in range(1, l.nodes.size()):
				var a := M.v(l.nodes[i - 1].at)
				var b := M.v(l.nodes[i].at)
				if not seen(a) or not seen(b):
					continue
				var sa := scr(a)
				var sb := scr(b)
				var u := clampf((_m - sa).dot(sb - sa) / maxf(1.0, sa.distance_squared_to(sb)), 0.0, 1.0)
				var at := a.lerp(b, u)
				var r := maxf(6.0, (.13 if l.k == "spring" else .03) * px(at))
				var q := _m.distance_to(sa.lerp(sb, u)) / r
				if q < 1.0 and (at - ray_o()).dot(ray_d()) < far + .1 and (best.is_empty() or q < best.q):
					best = {l = l, q = q}
		else:
			var at := M.v(l.at)
			if not seen(at):
				continue
			var q := _m.distance_to(scr(at)) / maxf(14.0 if joints_only else 8.0, .08 * px(at))
			if q < 1.0 and (best.is_empty() or q < best.q):
				best = {l = l, q = q}
	return best.l if not best.is_empty() else {}


static func grid(p: Vector3, s := .1) -> Vector3:
	return Vector3(snappedf(p.x, s), snappedf(p.y, s), snappedf(p.z, s))


## on a flat side the centre lines pull, then steps of 10 cm for ropes, nails and gears, and the grid for the rest
func _on_face(p: Dictionary, hit: Vector3) -> Dictionary:
	var s := M.shape(p)
	var h: Vector3 = s.h[0]
	var l: Vector3 = s.q.inverse() * (hit - s.c)
	var m := S.box_n(Vector3.ZERO, h, l).abs().max_axis_index()
	var out := l
	out[m] = signf(l[m]) * h[m]
	var near := px(hit)
	var mids := 0
	for i in 3:
		if i == m:
			continue
		if absf(l[i]) * near < (5.0 if _fine else 11.0) and absf(l[i]) < .35:
			out[i] = 0.0
			mids += 1
		else:
			var st := .02 if _fine else .1
			out[i] = clampf(snappedf(l[i], st), -h[i], h[i])
	return {at = s.c + s.q * out, mid = mids}


## Where a new part is fixed to something that turns: on the flat of a gear or wheel, on the side away from what holds it, so that
## it clears the beams around. Or round an axle. Empty for other tools
func _on_hub(p: Dictionary, hit: Vector3) -> Dictionary:
	if not tool in ["beam", "log", "stone", "platform", "blade"] or not M.spins(p):
		return {}
	var o: Dictionary = {t = 2, t2 = 2} if tool == "blade" else opt[tool]
	var st := .02 if _fine else .1
	if p.k == "axle":
		var s := M.seg(p)
		var l: float = s[0].distance_to(s[1])
		var h := minf((o.size if tool == "stone" else 0.0 if tool == "platform" else maxf(o.t, o.get("t2", o.t))) / 200.0, l * .5)
		return {at = s[0].move_toward(s[1], clampf(snappedf((hit - s[0]).dot(M.axle_n(p)), st), h, l - h)), id = int(p.id), on = true, mid = 1}
	var c := M.v(p.a)
	var n := M.v(p.n)
	var on: Dictionary = g.mach.part(Sh.num(g.mach.part(p.get("shaft", p.id)), "on"))
	var side := (ray_o() - c).dot(n)
	if not on.is_empty() and on.k != "axle":
		var s := M.seg(on)
		var off: float = (c - (M.shape(on).c if M.boxy(on) else s[0] + (s[1] - s[0]) * S.seg_seg(c, c, s[0], s[1]).y)).dot(n)
		side = off if absf(off) > .02 else side
	n *= -1.0 if side < 0.0 else 1.0
	if tool == "platform" and absf(n.y) < .7:
		return {}
	var thick: float = o.size / 100.0 if tool == "stone" else 2.0 * o.get("th", .16) * float(n.y > 0.0) if tool == "platform" else (o.get("t2", o.t) if absf(n.y) < .5 else o.t) / 100.0
	var d := hit - c
	d -= n * d.dot(n)
	var mid := d.length() < (.03 if _fine else maxf(.07, M.gear_r(p) * .25))
	if mid:
		d = Vector3.ZERO
	else:
		var q := Sh.gear_q(M.v(p.n))
		var l: Vector3 = q.inverse() * d
		d = q * Vector3(snappedf(l.x, st * .5), snappedf(l.y, st * .5), 0)
	return {at = c + d + n * ((M.gear_w(p) + thick) * .5 - .005), id = int(p.id), on = true, mid = 2 if mid else 0}


## the end of a new part: ends and middles of parts pull first, then the parts themselves, then the grid
func snap_to() -> Dictionary:
	var h := point()
	var near := func(p: Dictionary, r: float) -> Dictionary:
		var b := {}
		for k in Sh.key_pts(p):
			if seen(k) and _m.distance_to(scr(k)) < (r if b.is_empty() else b.d):
				b = {d = _m.distance_to(scr(k)), at = k, id = int(p.id), on = true, mid = 0}
		return b
	if h.id:
		var p: Dictionary = g.mach.part(h.id)
		var hub := _on_hub(p, h.at)
		if not hub.is_empty():
			return hub
		if not p.k in ["plate", "lever"] and not _fine:
			var k: Dictionary = near.call(p, clampf(M.part_r(p) * px(h.at) * .8, 13.0, 26.0))
			if not k.is_empty():
				return k
		if p.has("b") and not M.boxy(p):
			var s := M.seg(p)
			var length: float = s[0].distance_to(s[1])
			var st := .02 if _fine else .1
			return {at = s[0].move_toward(s[1], snappedf(S.seg_seg(h.at, h.at, s[0], s[1]).y * length, st)), id = h.id, on = true, mid = 0}
		if M.boxy(p) and p.k != "stairs":
			var q := _on_face(p, h.at)
			return {at = q.at, id = h.id, on = true, mid = q.mid}
		return {at = h.at, id = h.id, on = true, mid = 0}
	if not _fine:
		var b := {}
		for p in g.mach.parts:
			if not p.k in ["plate", "lever", "pit"]:
				var k: Dictionary = near.call(p, 12.0)
				if not k.is_empty() and (b.is_empty() or k.d < b.d):
					b = k
					b.merge(_on_hub(p, k.at), true)
		if not b.is_empty():
			return b
	var st := .05 if _fine else .2
	if view == "3d" and _drag.get("how", "") == "line":
		return {at = _along(_drag.a), id = 0, on = false, mid = 0}
	var q: Vector3 = h.at if view == "3d" and Vector2(h.at.x, h.at.z).length() < 28.0 else on_level(0.0)
	var y := q.y
	q = grid(q, st)
	if view == "3d":
		q.y = y
	else:
		var i: int = NOR[view].max_axis_index()
		q[i] = depth[view]
		if view != "top":
			q.y = maxf(g.mach.pit_floor(q), q.y)
	return {at = q, id = 0, on = false, mid = 0}


## without a part to end on, a beam goes along, up or sideways, whichever fits the mouse best
func _along(a: Vector3) -> Vector3:
	var s := scr(a)
	var best := {}
	for i in 3:
		var d: Vector2 = scr(a + Sh.AXES[i]) - s
		if d.length() < 3.0:
			continue
		var t := (_m - s).dot(d) / d.length_squared()
		var e := (_m - s - d * t).length()
		if best.is_empty() or e < best.e:
			best = {i = i, t = t, e = e}
	if best.is_empty():
		return a
	var o := a
	o[best.i] += snappedf(_on_line(_m, a, Sh.AXES[best.i]), .05 if _fine else .2)
	o.y = maxf(g.mach.pit_floor(o), o.y)
	return o


# ---------------------------------------------------------------- the handles

func _mid() -> Vector3:
	return Sh.middle(g.mach, grp)


## the two ends you can swing a part round
func _ends() -> Array:
	if grp.size() != 1:
		return []
	var p: Dictionary = g.mach.part(grp[0])
	if not p.has("b") or p.k in ["platform", "pit"]:
		return []
	var up := Vector3(0, p.h * .5 if p.k in ["wall", "stairs"] else 0.0, 0)
	return [M.v(p.a) + up, M.v(p.b) + up]


## every handle on the screen now: [{how, i, at, pts, c, h}]
func handles() -> Array:
	var out := []
	if grp.is_empty() or not HANDLED.has(tool) or _drag.get("how", "") == "box":
		return out
	var c := _mid()
	if not seen(c):
		return out
	var s := scr(c)
	if tool == "select":
		var k := _h() * .11 / px(c)
		for i in 3:
			var e: Vector3 = c + Sh.AXES[i] * k
			if seen(e) and scr(e).distance_to(s) > 14.0:
				out.append({how = "axis", i = i, at = c, pts = [s, scr(c + Sh.AXES[i] * k), scr(c + Sh.AXES[i] * k * 1.25)], c = AXC[i]})
	elif tool == "rotate":
		var k := _h() * .125 / px(c)
		for i in 3:
			if absf(ahead()[i]) < .14:
				continue
			var pts := PackedVector2Array()
			for n in 49:
				var q := c
				q[(i + 1) % 3] += cos(n / 48.0 * TAU) * k
				q[(i + 2) % 3] += sin(n / 48.0 * TAU) * k
				pts.append(scr(q))
			out.append({how = "ring", i = i, at = c, pts = pts, c = AXC[i]})
		var ends := _ends()
		for i in ends.size():
			if seen(ends[i]):
				out.append({how = "end", i = i, at = ends[i], pts = [scr(ends[i])], c = CREAM})
	else:
		var l := []
		if grp.size() == 1:
			l = Sh.handles(g.mach.part(grp[0]))
		else:
			var b := Sh.bounds(g.mach, grp)
			for i in 3:
				for q in [1.0, -1.0]:
					var at := b.get_center()
					at[i] = b.end[i] if q > 0.0 else b.position[i]
					l.append({dir = Sh.AXES[i] * q, at = at, fine = 0.0, ax = i, s = q})
		for h in l:
			if not seen(h.at):
				continue
			var w: float = _h() / px(h.at)
			var a := scr(h.at)
			if a.distance_to(scr(h.at + h.dir * w * .05)) > 9.0:
				var at: Vector3 = h.at + h.dir * w * .025
				out.append({how = "size", i = out.size(), at = at, pts = [scr(at)], c = AXC[h.dir.abs().max_axis_index()], h = h})
	return out


func _handle_at() -> Dictionary:
	var best := {}
	for h in handles():
		var d := 1e9
		match h.how:
			"axis":
				var u: Vector2 = h.pts[2] - h.pts[0]
				var t: float = (_m - h.pts[0]).dot(u) / u.length_squared()
				if t > .22:
					d = _m.distance_to(h.pts[0] + u * minf(1.0, t))
			"ring":
				for i in range(1, h.pts.size()):
					d = minf(d, _m.distance_to(Geometry2D.get_closest_point_to_segment(_m, h.pts[i - 1], h.pts[i])))
			"end": d = _m.distance_to(h.pts[0]) - 6.0
			"size": d = _m.distance_to(h.pts[0])
		if d < (12.0 if h.how != "size" else 15.0) and (best.is_empty() or d < best.d):
			best = h
			best.d = d
	return best


func _angle(i: int, c: Vector3) -> float:
	var q := on_plane(c, Sh.AXES[i])
	return atan2(q[(i + 2) % 3] - c[(i + 2) % 3], q[(i + 1) % 3] - c[(i + 1) % 3])


## how far the mouse went along this direction, in metres
func _pull(at: Vector3, dir: Vector3) -> float:
	return _on_line(_m, at, dir) - _on_line(_drag.m0, at, dir)


## how far along a line the mouse is: where the line passes closest to your line of sight
func _on_line(m: Vector2, at: Vector3, dir: Vector3) -> float:
	var s := scr(at)
	var d := scr(at + dir * .01) - s
	if d.length_squared() < 1e-8:
		return 0.0
	m = s + d * ((m - s).dot(d) / d.length_squared())
	var o: Vector3 = g.cam.project_ray_origin(m)
	var r: Vector3 = g.cam.project_ray_normal(m)
	var k := r.dot(dir)
	var w := o - at
	return clampf((w.dot(dir) - k * w.dot(r)) / maxf(.0005, 1.0 - k * k), -20.0, 20.0)


## one step of a drag: the plan goes back to how it was, then the whole change is done again
func _drag_step() -> void:
	if not _drag.has("base") or (not _drag.has("go") and _m.distance_to(_drag.m0) < 4.0):
		return
	_drag.go = true
	var m: M = g.mach
	var st := .02 if _fine else .1
	var ids: Array = _drag.g
	var key = null
	var out := []
	match _drag.how:
		"ring":
			var step := 1.0 if _fine else 15.0
			var a := snappedf(rad_to_deg(angle_difference_(_drag.a0, _angle(_drag.i, _drag.c))), step)
			if a == _drag.get("key"):
				return
			key = a
			m.from_text(_drag.base)
			out = Sh.turn_set(m, ids, Sh.AXES[_drag.i], deg_to_rad(a), _drag.c)
			tip("%+d°" % int(a))
		"end":
			out = _swing(m, ids)
			if out.is_empty():
				return
			key = _drag.key
		"size":
			var h: Dictionary = _drag.h
			var d := snappedf(_pull(_drag.c, h.dir), h.fine if h.fine > 0.0 else st)
			if d == _drag.get("key"):
				return
			key = d
			m.from_text(_drag.base)
			if h.has("f"):
				var p := m.part(ids[0])
				h.f.call(p, d)
				p.dug = m.is_dug(p)
				if p.k == "platform" and h.dir.y > -.9:
					Sh.fix_legs(m, p)
				out = [ids[0]]
				tip(_size_of(p))
			else:
				out = Sh.scale_set(m, ids, h.ax, h.s, d)
				tip("Whole selection %+.1f m" % d)
		"axis", "move":
			var d := Vector3.ZERO
			if _drag.how == "axis":
				d = Sh.AXES[_drag.i] * snappedf(_pull(_drag.c, Sh.AXES[_drag.i]), st)
			else:
				d = grid(_free_point() - _drag.from, st)
			if d == _drag.get("key"):
				return
			key = d
			m.from_text(_drag.base)
			if d.y < 0.0: # not into the ground
				var lo := 1e9
				for id in ids:
					var p := m.part(id)
					if not p.is_empty():
						for q in M.seg(p):
							lo = minf(lo, q.y - m.pit_floor(M.v(p.a)))
				d.y = maxf(d.y, -maxf(0.0, lo))
			out = Sh.move_set(m, ids, d, stretch)
			if mirror and ids.size() == 1:
				var q := Sh.num(m.part(ids[0]), "m")
				if q > 0:
					out += Sh.move_set(m, [q], M.flip(d), stretch)
			var w := []
			for i in 3:
				if absf(d[i]) > .001:
					w.append("%s %+.2f m" % [["Along", "Up", "Sideways"][i], d[i]])
			tip("0 m" if w.is_empty() else ", ".join(w))
	_drag.key = key
	_drag.out = out
	changed()


static func angle_difference_(from: float, to: float) -> float:
	return wrapf(to - from, -PI, PI)


## where a freely dragged part goes: over the ground, or across your view when you look from low down
func _free_point() -> Vector3:
	if view != "3d":
		return on_plane(_drag.at, NOR[view])
	if _drag.low:
		return on_plane(_drag.at, _drag.across)
	return on_level(_drag.at.y)


## swings a part round its other end: slope and direction in steps of 5 degrees
func _swing(m: M, ids: Array) -> Array:
	var p0: Vector3 = _drag.ends[1 - _drag.i]
	var p1: Vector3 = _drag.ends[_drag.i]
	var flat_: bool = m.part(ids[0]).k in ["wall", "stairs"]
	var q := on_plane(p1, Vector3.UP if flat_ else ahead()) - p0
	if flat_:
		q.y = 0.0
	if q.length() < .1:
		return []
	var st := deg_to_rad(1.0 if _fine else 5.0)
	var el := snappedf(asin(clampf(q.y / q.length(), -1.0, 1.0)), st)
	var az := 0.0 if absf(cos(el)) < .02 else snappedf(atan2(q.z, q.x), st)
	var to := Vector3(cos(el) * cos(az), sin(el), cos(el) * sin(az))
	var key := "%.3f %.3f" % [el, az]
	if key == _drag.get("key"):
		return []
	_drag.key = key
	var from := (p1 - p0).normalized()
	var x := from.cross(to)
	var t := atan2(x.length(), from.dot(to))
	if x.length() < 1e-5:
		x = Vector3.UP if absf(from.y) < .9 else Vector3.RIGHT
	m.from_text(_drag.base)
	var out := Sh.turn_set(m, ids, x.normalized(), t, p0)
	var p := m.part(ids[0])
	if minf(p.a[1] - m.pit_floor(M.v(p.a)), p.b[1] - m.pit_floor(M.v(p.b))) < -.05:
		m.from_text(_drag.base)
		tip("That would go into the ground")
		return ids
	tip("Slope %d°, direction %d°" % [roundi(rad_to_deg(el)), roundi(fposmod(rad_to_deg(az), 360.0))])
	return out


func _size_of(p: Dictionary) -> String:
	match p.k:
		"gear": return "%d teeth" % int(p.teeth) if p.has("teeth") else "%d cm across" % roundi(p.rad * 200.0)
		"stone": return "%d cm" % int(p.size)
		"pit": return "%.1f × %.1f m, %.1f m deep" % [absf(p.b[0] - p.a[0]), absf(p.b[2] - p.a[2]), p.depth]
		"axle": return "%.2f m long, %d cm thick" % [M.v(p.a).distance_to(M.v(p.b)), int(p.t)]
		"beam", "log": return "%.2f m long, %d × %d cm" % [M.v(p.a).distance_to(M.v(p.b)), int(p.t), int(p.get("t2", p.t))]
	var h: Vector3 = M.shape(p).h[0]
	if p.k == "platform":
		return "%.1f × %.1f m, %d cm thick" % [h.x * 2.0, h.z * 2.0, roundi(h.y * 200.0)]
	return "%.1f m long, %.1f m high, %d cm wide" % [M.v(p.a).distance_to(M.v(p.b)), p.h, roundi(p.get("w", h.z * 2.0) * 100.0)]


# ---------------------------------------------------------------- making things. Tests call these too

## a long blade from a to b. On something that turns its edge goes first, otherwise it lies flat
func blade_of(a: Vector3, b: Vector3) -> Dictionary:
	var o: Dictionary = opt.blade.duplicate()
	o.merge({k = "beam", mat = "Iron", blade = "long", t = 2, a = M.arr(a), b = M.arr(b)}, true)
	var x := o.duplicate()
	x.merge({id = -1, dug = false}, true)
	var hub: Dictionary = g.mach.hub_for(x)
	var p: Dictionary = g.mach.part(hub.get("id", 0))
	_lay(o, Vector3.UP if p.is_empty() else M.axle_n(p) if p.k == "axle" else M.v(p.n))
	return o


## thin: which way its flat side faces
static func _lay(o: Dictionary, thin: Vector3) -> void:
	var x := (M.v(o.b) - M.v(o.a)).normalized()
	var y := thin - x * thin.dot(x)
	if y.length() < .1:
		y = Vector3.BACK if absf(x.z) < .9 else Vector3.RIGHT
		y -= x * y.dot(x)
	y = y.normalized()
	var q := Basis(x, y, x.cross(y)).get_rotation_quaternion()
	o.q = [q.x, q.y, q.z, q.w]


## the axe head you would get if you clicked here, or nothing
func axe_at(h: Dictionary) -> Dictionary:
	var p: Dictionary = g.mach.part(h.id)
	if p.is_empty() or not p.k in ["beam", "log", "wall", "platform"] or p.has("blade"):
		return {}
	var n: Vector3 = _normal(h.id, h.at)
	var at: Vector3 = h.at
	var along := Vector3.UP
	if p.has("b") and not M.flat(p):
		var s := M.seg(p)
		along = (s[1] - s[0]).normalized()
		var l: float = s[0].distance_to(s[1])
		var x := clampf(snappedf((at - s[0]).dot(along), .02 if _fine else .1), 0.0, l)
		var q := M.ax_q(p)
		var i: Vector3 = q.inverse() * n
		if absf(i.x) > .8:
			return {}
		if absf(i.y) > absf(i.z):
			n = q * Vector3(0, signf(i.y), 0)
			at = s[0] + along * x + n * p.t / 200.0
		else:
			n = q * Vector3(0, 0, signf(i.z))
			at = s[0] + along * x + n * p.get("t2", p.t) / 200.0
	elif absf(n.y) > .7:
		along = Vector3.RIGHT
	var o: Dictionary = opt.axehead.duplicate()
	o.merge({k = "beam", mat = "Iron", blade = "axe", t = maxi(3, roundi(o.t2 * .2)), a = M.arr(at - n * .03), b = M.arr(at + n * (.08 + o.t2 * .0075))}, true)
	_lay(o, n.cross(along)) # the edge goes along the beam
	return o


func make_axe(h: Dictionary) -> Dictionary:
	var o := axe_at(h)
	if o.is_empty():
		tip("Click the side of a beam or a log")
		return {}
	var p: Dictionary = g.mach.add_part(o, nail_on, mirror)
	commit()
	return p


func make(k: String, a: Vector3, b := Vector3.ZERO) -> Dictionary:
	var o: Dictionary = opt[k].duplicate()
	o.k = k
	if k == "blade":
		if a.distance_to(b) < .3 or a.distance_to(b) > 4.0:
			tip("A blade is between 30 cm and 4 metres long")
			return {}
		o = blade_of(a, b)
	o.a = M.arr(a)
	match k:
		"beam", "log", "axle":
			o.erase("over")
			if a.distance_to(b) < .25:
				return {}
			if a.distance_to(b) > 9.0:
				tip("That is too long. Nine metres is the limit")
				return {}
			o.b = M.arr(b)
		"platform", "wall", "stairs", "pit":
			var d := (b - a).abs()
			var small := minf(d.x, d.z) if k in ["platform", "pit"] else Vector2(d.x, d.z).length()
			if small < (.6 if k == "pit" else .4) or Vector2(d.x, d.z).length() > 13.0:
				tip("Drag a little further" if small < .6 else "That is too big")
				return {}
			if k == "pit":
				a.y = 0.0
			o.a = M.arr(a)
			o.b = M.arr(Vector3(b.x, a.y, b.z))
			if k == "platform":
				o.h = a.y
			elif k == "stairs": # the height fits the platform it ends at
				for p in g.mach.parts:
					if p.k == "platform" and p.a[1] - a.y > .2 and AABB(M.v(p.a), Vector3.ZERO).expand(M.v(p.b)).grow(.6).has_point(Vector3(b.x, p.a[1], b.z)):
						o.h = snappedf(p.a[1] - a.y, .001)
		"stone":
			o.a = M.arr(Vector3(a.x, maxf(a.y, o.size / 200.0), a.z))
		"lever", "plate", "winch":
			pass
	var p: Dictionary = g.mach.add_part(o, nail_on, mirror)
	if k == "platform":
		Sh.fix_legs(g.mach, p)
		if Sh.num(p, "m") > 0:
			Sh.fix_legs(g.mach, g.mach.part(p.m))
	commit()
	_say_turns(p)
	return p


## does the new part turn with something, or something in it?
func _say_turns(p: Dictionary) -> void:
	if not M.solid(p):
		return
	for q in g.mach.parts:
		if M.spins(q) and g.mach.linked(p.id, q.id):
			return tip("Fixed to the %s, it turns along" % M.name_of(q))
	for q in g.mach.parts:
		if q.k == "axle" and g.mach.bearings(q).any(func(x): return int(x[0].get("id", 0)) == int(p.id)):
			return tip("The axle turns in it. Click there with the Nail tool and they turn as one")


## the two ends of an axle that you drag from one place to another. from, to: {at, id}. Empty when it would be too short
func axle_ends(from: Dictionary, to: Dictionary) -> Array:
	var p: Dictionary = g.mach.part(from.id)
	var q: Dictionary = g.mach.part(to.id)
	var a: Vector3 = from.at
	var b: Vector3 = to.at
	var n := Vector3.ZERO
	if p.get("k", "") == "gear":
		a = M.v(p.a)
		n = M.v(p.n)
	elif q.get("k", "") == "gear": # the axle comes in line with the gear it ends at
		n = M.v(q.n)
		b = M.v(q.a)
		var c := b + n * (a - b).dot(n)
		if c.distance_to(a) > .35:
			return []
		a = c
	elif _fine:
		n = (b - a).normalized()
	else:
		n[(b - a).abs().max_axis_index()] = 1.0
	var x := (b - a).dot(n)
	if absf(x) < .15:
		return []
	n *= signf(x)
	b = a + n * absf(x)
	var more := func(r: Dictionary) -> float: # so that it shows on the far side
		return 0.0 if r.is_empty() else M.gear_w(r) * .5 + .05 if r.k == "gear" else float(opt.axle.over)
	a -= n * more.call(p)
	b += n * more.call(q)
	for i in 2: # an upright one stands on the ground
		var e := a if i == 0 else b
		if absf(n.y) > .5 and e.y < g.mach.pit_floor(e):
			e -= n * ((e.y - g.mach.pit_floor(e)) / n.y)
			if i == 0:
				a = e
			else:
				b = e
	return [a, b]


## the place under the mouse, for an axle that began at from (empty: it has not begun)
func _axle_to(from := {}) -> Dictionary:
	var h := point()
	var p: Dictionary = g.mach.part(h.id)
	if p.get("k", "") == "gear" and h.id != from.get("id", 0):
		return {at = M.v(p.a), id = h.id, on = true, mid = 1}
	if from.is_empty() or (h.id and h.id != from.id):
		return snap_to()
	var q: Dictionary = g.mach.part(from.id)
	if q.get("k", "") == "gear":
		var n := M.v(q.n)
		return {at = from.at + n * snappedf(_on_line(_m, from.at, n), .1), id = 0, on = false, mid = 0}
	if view == "3d":
		return {at = _along(from.at), id = 0, on = false, mid = 0}
	return snap_to()


## what a gear would do if you clicked here: the part, plus how it sits (how, tg, ratio). Empty when there is nothing to sit on
func gear_at(o: Vector3, d: Vector3) -> Dictionary:
	var m: M = g.mach
	var rolls := tool == "wheel"
	var saws := tool == "saw"
	var set_: Dictionary = opt.wheel if rolls else opt.saw.duplicate() if saws else opt.gear
	if saws:
		set_.merge({mat = "Iron", wide = .04, saw = true})
	var want = Sh.FACE.get(set_.face)
	var r := M.gear_r(set_)
	var wide := M.gear_w(set_)
	var smooth: bool = rolls or saws or opt.gear.smooth
	var made := func(c: Vector3, n: Vector3, tg: Dictionary, on: Dictionary, how: String) -> Dictionary:
		var x: Dictionary = set_.duplicate()
		x.erase("face")
		if saws:
			x.smooth = true
		if rolls:
			x.wheel = true
			x.smooth = true
			var high: float = c.y - g.sim.ground_at(c.x, c.z)
			if high > .12 and absf(n.y) < .5: # it has to fit between its axle and the ground
				x.rad = minf(r, snappedf(high, .01))
		x.merge({k = "gear", a = M.arr(c), n = M.arr(n), on = int(on.get("id", 0)), odd = how == "mesh" and not tg.get("odd", false)}, true)
		if how == "shaft":
			x.shaft = Sh.num(tg, "shaft") if Sh.num(tg, "shaft") > 0 else int(tg.id)
		return {o = x, how = how, tg = tg, on = on}
	var to := func(c: Vector3, n: Vector3) -> Variant: # the point where you look through the plane of a gear
		var q := d.dot(n)
		if absf(q) < .05 or (c - o).dot(n) / q < 0.0:
			return null
		return o + d * ((c - o).dot(n) / q)
	var h := point_ray(o, d)
	var p: Dictionary = m.part(h.id)
	if not p.is_empty() and p.k == "gear":
		var q = to.call(M.v(p.a), M.v(p.n))
		if q == null:
			q = h.at
		var dist: float = q.distance_to(M.v(p.a))
		var side := -1.0 if (o - M.v(p.a)).dot(M.v(p.n)) < 0.0 else 1.0
		var axle := Sh.axle(m, p)
		var out_ := func(x): return side * M.v(x.a).dot(M.v(p.n))
		var top: Dictionary = axle.reduce(func(a, b): return b if out_.call(b) > out_.call(a) else a)
		# near the middle one more goes on the axle, otherwise you get the gear whose rim you are closest to
		if (want == null or Sh.face_of(M.v(p.n)) == Sh.face_of(want)) and dist < maxf(.05, M.gear_r(top) * .5):
			return made.call(Sh.stack(m, top, side, wide), M.v(top.n), top, m.part(Sh.num(top, "on")), "shaft")
		var tg := p
		for x in axle:
			if absf(dist - M.gear_r(x)) < absf(dist - M.gear_r(tg)) - .01:
				tg = x
		if smooth or tg.get("smooth", false):
			return {}
		var n: Vector3 = want if want != null else M.v(tg.n)
		for c in Sh.rims(tg, n, r, q):
			if c.y > .1:
				var on := Sh.gear_host(m, c)
				if on.is_empty() and m.part(Sh.num(tg, "on")).get("k", "") == "axle": # nothing to sit on out there
					return {}
				return made.call(c, n, tg, on if not on.is_empty() else m.part(Sh.num(tg, "on")), "mesh")
		return {}
	if p.get("k", "") == "axle": # it turns with the axle, and slides along it to where it meets another gear
		var s := M.seg(p)
		var u := M.axle_n(p)
		var l: float = s[0].distance_to(s[1])
		var t := clampf(snappedf((h.at - s[0]).dot(u), .02 if _fine else .05), minf(wide * .5, l * .5), maxf(l - wide * .5, l * .5))
		var n := u if t > l * .5 else -u
		var c: Vector3 = s[0] + u * t
		if not smooth:
			for x in m.parts:
				if x.k != "gear" or M.on_axle(p, x):
					continue
				for q in Sh.rims(x, n, r, c):
					var k: float = (q - s[0]).dot(u)
					if k > 0.0 and k < l and absf(k - t) < .15 and q.distance_to(s[0] + u * k) < .06:
						var y: Dictionary = made.call(s[0] + u * k, n, x, p, "mesh")
						if Sh.meshes(x, y.o) > 0.0:
							return y
		return made.call(c, n, {}, p, "axle")
	if p.is_empty() or not p.k in ["beam", "log", "wall", "platform"]:
		if smooth or _fine:
			return {}
		var best := {}
		for x in m.parts:
			if x.k != "gear" or x.get("smooth", false):
				continue
			var n: Vector3 = want if want != null else M.v(x.n)
			var q = to.call(M.v(x.a), M.v(x.n))
			if q == null or q.distance_to(M.v(x.a)) > M.gear_r(x) + r + .15:
				continue
			for c in Sh.rims(x, n, r, q).slice(0, 1):
				var on := Sh.gear_host(m, c)
				var e: float = c.distance_to(q)
				if c.y > .1 and not on.is_empty() and e < r + .1 and (best.is_empty() or e < best.e):
					best = made.call(c, n, x, on, "mesh")
					best.e = e
		return best
	var f: Vector3 = h.n
	var hit: Vector3 = h.at
	if p.has("b") and not M.boxy(p):
		var s := M.seg(p)
		var u: Vector3 = (s[1] - s[0]).normalized()
		if absf(f.dot(u)) < .8:
			f = (f - u * f.dot(u)).normalized()
			var l: float = s[0].distance_to(s[1])
			var along := snappedf(S.seg_seg(hit, hit, s[0], s[1]).y * l, .02 if _fine else .1)
			hit = s[0].move_toward(s[1], along) + f * M.part_r(p)
	else:
		hit = _on_face(p, hit).at
	var n := f
	var most := maxf(absf(f.x), maxf(absf(f.y), absf(f.z)))
	if want != null:
		n = want
	elif view != "3d":
		n = NOR[view]
	elif p.k == "log" or (most < .97 and most > .8):
		n = Sh.FACE[Sh.face_of(f)]
	if rolls and want == null:
		if p.has("b") and not M.flat(p): # on the end of an axle, or beside a beam
			var s := M.seg(p)
			var u: Vector3 = (s[1] - s[0]).normalized()
			var l: float = s[0].distance_to(s[1])
			var t := clampf((hit - s[0]).dot(u), 0.0, l)
			if absf(u.y) < .6:
				if minf(t, l - t) < minf(.4, l * .3):
					n = u if t > l * .5 else -u
					return made.call((s[1] if t > l * .5 else s[0]) + n * (.05 + wide * .5), n, {}, p, "")
				n = u.cross(Vector3.UP).normalized()
				n *= signf(f.dot(n)) if absf(f.dot(n)) > .3 else signf((o - hit).dot(n))
				return made.call(s[0] + u * t + n * (M.part_r(p) + .07 + wide * .5), n, {}, p, "")
		elif p.k == "platform" and absf(f.y) > .7: # the nearest edge
			var s := M.shape(p)
			var q: Vector3 = s.q.inverse() * (hit - s.c)
			var ax := 0 if s.h[0].x - absf(q.x) < s.h[0].z - absf(q.z) else 2
			n = Vector3.ZERO
			n[ax] = 1.0 if q[ax] > 0.0 else -1.0
			q[ax] = n[ax] * s.h[0][ax]
			q.y = 0.0
			n = s.q * n
			f = n
			hit = s.q * q + s.c
	var c := Sh.mount(p, hit, f, n, r, o, wide)
	if not smooth and not _fine:
		var best := {}
		for x in m.parts:
			if x.k == "gear" and not x.get("smooth", false):
				for q in Sh.rims(x, n, r, c).slice(0, 1):
					if q.distance_to(c) < (.12 if best.is_empty() else best.e):
						best = {e = q.distance_to(c), c = q, x = x}
		if not best.is_empty():
			return made.call(best.c, n, best.x, p, "mesh")
	return {} if c.y < .05 else made.call(c, n, {}, p, "")


func make_gear(o: Vector3, d: Vector3) -> Dictionary:
	var x := gear_at(o, d)
	if x.is_empty():
		tip("It needs a beam, log, wall or platform" if tool == "wheel" else "A gear needs a beam, log, wall or another gear")
		return {}
	var p: Dictionary = g.mach.add_part(x.o, false)
	if tool == "wheel" and mirror and absf(p.a[2]) > .05 and not p.has("shaft"):
		var on: Dictionary = g.mach.part(p.on)
		var q: Dictionary = x.o.duplicate()
		q.a = M.arr(M.flip(p.a))
		q.n = M.arr(M.flip(p.n))
		q.on = int(on.m) if Sh.num(on, "m") > 0 and not g.mach.part(on.m).is_empty() else int(p.on)
		q.crank = false
		q = g.mach.add_part(q, false)
		q.m = p.id
		p.m = q.id
	commit()
	return p


func make_pulley(id: int, at: Vector3) -> Dictionary:
	var p: Dictionary = g.mach.add_part({k = "pulley", on = id, a = M.arr(at)})
	commit()
	return p


func make_rope(k: String, nodes: Array) -> bool:
	if nodes.size() < 2:
		return false
	var l: Dictionary = opt[k].duplicate(true)
	l.k = k
	l.nodes = nodes
	g.mach.links.append(l)
	if mirror and nodes.any(func(n): return Sh.num(g.mach.part(n.p), "m") > 0):
		var q := l.duplicate(true)
		for n in q.nodes:
			var o := Sh.num(g.mach.part(n.p), "m")
			n.p = o if o > 0 else n.p
			n.at = M.arr(M.flip(n.at))
		g.mach.links.append(q)
	commit()
	return true


func _hinge_axis(l: Dictionary) -> Vector3:
	var t: String = l.get("turn", "auto")
	if t != "auto":
		return Sh.AXES["xyz".find(t)]
	var two := [g.mach.part(l.p), g.mach.part(l.q)].filter(func(p): return not p.is_empty())
	var at := M.v(l.at)
	for p in two:
		if p.k == "gear":
			return M.v(p.n)
	for p in two:
		if p.k == "platform":
			var dx := minf(absf(p.a[0] - at.x), absf(p.b[0] - at.x))
			var dz := minf(absf(p.a[2] - at.z), absf(p.b[2] - at.z))
			return Vector3.BACK if dx < dz else Vector3.RIGHT
	if view != "3d":
		return NOR[view]
	var d := two.filter(func(p): return p.k in ["beam", "log"]).map(func(p): return (M.v(p.b) - M.v(p.a)).normalized())
	if d.size() == 2 and d[0].cross(d[1]).length() > .3:
		return d[0].cross(d[1]).normalized()
	return Vector3.BACK


## a joint where this part touches another one, nearest to the spot, or where it lies on the ground
func make_joint(k: String, id: int, at: Vector3) -> bool:
	var m: M = g.mach
	var p := m.part(id)
	if p.is_empty() or not (M.solid(p) or M.spins(p)):
		return false
	var best := {}
	for q in m.parts:
		if q == p or not (M.solid(q) or M.spins(q) and M.solid(p)):
			continue
		var t = M.join_at(p, q)
		if t == null:
			continue
		var held: bool = M.touching(p, q) == null # a gear and the beam it sits on: only when nothing else is there
		if held and k == "hinge":
			continue
		var here := M.touching({k = "stone", size = 30, a = M.arr(at)}, q) != null
		var d := 0.0 if here else at.distance_to(t)
		# first what is not joined yet, then what turns
		var rank := d + (.5 if held else 0.0) + (1.0 if m.linked(id, q.id) else 0.0) - (.01 if M.spins(q) else 0.0)
		if best.is_empty() or rank < best.rank:
			best = {q = int(q.id), at = at if here else t, d = d, rank = rank}
	var low := at.y - (M.thick(p) if M.boxy(p) and p.k != "beam" else M.part_r(p))
	if (best.is_empty() or best.d > .8) and M.solid(p) and low < .25 and low > -.45 and m.pit_floor(at) == 0.0:
		best = {q = 0, at = Vector3(at.x, maxf(.05, at.y - .1), at.z), d = 0.0}
	if best.is_empty() or best.d > 1.2:
		tip("Click where two parts touch, or where a part lies on the ground")
		return false
	m.links = m.links.filter(func(l): return l.has("nodes") or not ((int(l.p) == id and int(l.q) == best.q) or (int(l.q) == id and int(l.p) == best.q)))
	var l := {k = k, p = id, q = best.q, at = M.arr(best.at), col = "none"}
	m.links.append(l)
	_as_joint(l, k)
	return true


func _as_joint(l: Dictionary, k: String) -> void:
	for p in [g.mach.part(l.p), g.mach.part(l.q)]:
		if k == "hinge" and p.get("k", "") == "axle": # it turns in everything that is not nailed to it
			g.mach.links.erase(l)
			commit()
			return tip("The axle turns freely in it")
	l.k = k
	l.merge(opt[k], true)
	if k == "hinge":
		l.col = "none"
		l.ax = M.arr(_hinge_axis(l))
	else:
		l.erase("ax")
	commit()
	var hub: Dictionary = {}
	for p in [g.mach.part(l.p), g.mach.part(l.q)]:
		if M.spins(p):
			hub = p
	if k == "lock":
		tip("Locked. A %s lever opens it" % l.col)
	elif hub.is_empty():
		tip("Hinged" if k == "hinge" else "Nailed")
	elif g.mach.jammed(hub.id):
		tip("Nailed. Now the %s cannot turn any more" % M.name_of(hub))
	else:
		tip("It hangs on the %s and turns freely there" % M.name_of(hub) if k == "hinge" else "Nailed to the %s, they turn as one" % M.name_of(hub))


func remove(id: int) -> void:
	g.mach.remove_part(id)
	commit()


func delete() -> void:
	if not sel_link.is_empty():
		g.mach.links.erase(sel_link)
		sel_link = {}
	for id in grp:
		var m := Sh.num(g.mach.part(id), "m")
		g.mach.remove_part(id)
		if mirror and m > 0:
			g.mach.remove_part(m)
	commit()


func turn(id: int, axis: Vector3, a: float) -> void:
	var was: Array = g.mach.parts.duplicate(true)
	var ids: Array = grp if grp.has(id) else [id]
	Sh.settle(g.mach, Sh.turn_set(g.mach, ids, axis, a, Sh.middle(g.mach, ids)), was, nail_on)
	commit()


func copy(id: int) -> void:
	select([id])
	copy_sel()


func copy_sel() -> void:
	if grp.is_empty():
		return
	var z := maxf(1.0, snappedf(Sh.bounds(g.mach, grp).size.z + 1.0, .2))
	var l := Sh.copy_set(g.mach, grp, Vector3(0, 0, z))
	commit()
	select(l)
	tip("Copied. Drag the copy where you want it")


# ---------------------------------------------------------------- mouse and keys

func stop_drag() -> void:
	_drag = {}
	_ghost_off()


func _ghost_off() -> void:
	_ghost_key = ""
	if _ghost:
		_ghost.queue_free()
		_ghost = null


func _show_ghost(p: Dictionary) -> void:
	var key := str(p)
	if key == _ghost_key:
		return
	_ghost_off()
	_ghost_key = key
	p = p.duplicate()
	p.id = 1
	_ghost = Mo.part(p)
	g.world.add_child(_ghost)
	if M.boxy(p):
		var s := M.shape(p)
		_ghost.transform = Transform3D(Basis(s.q), s.c)
	elif p.k == "pit":
		_ghost.position = (M.v(p.a) + M.v(p.b)) * .5 + Vector3(0, .02, 0)
	elif p.k == "axle":
		_ghost.transform = Transform3D(Basis(M.turn_q(M.axle_n(p))), M.centre(p))
	elif p.k == "gear":
		_ghost.transform = Transform3D(Basis(Sh.gear_q(M.gear_n(p))), M.v(p.a))
	else:
		_ghost.transform = Transform3D(Basis(M.ax_q(p)), (M.v(p.a) + M.v(p.b)) * .5)
	for m in _ghost.find_children("*", "MeshInstance3D", true, false):
		m.transparency = .35


func _typing() -> bool:
	return get_viewport().gui_get_focus_owner() is LineEdit


func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventMouse:
		_m = e.position
		_fine = e.shift_pressed
	if e is InputEventMouseButton:
		if _typing():
			_file.release_focus()
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					_wheel(1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0, e)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if e.pressed:
					var slide: bool = e.button_index == MOUSE_BUTTON_MIDDLE or e.shift_pressed or view != "3d"
					var h := point()
					_look = {how = "slide" if slide else "circle" if e.alt_pressed else "look", moved = 0.0, right = e.button_index == MOUSE_BUTTON_RIGHT, at = _mid() if e.alt_pressed and not grp.is_empty() else h.at if h.t < 30.0 else eye + ray_d() * 9.0}
				else:
					if _look.get("right", false) and _look.moved < 4.0:
						_cancel()
					_look = {}
			MOUSE_BUTTON_LEFT:
				if e.pressed:
					_press(e.shift_pressed or e.ctrl_pressed)
				else:
					_release()
	elif e is InputEventMouseMotion:
		if not _look.is_empty():
			_turn_view(e.relative)
		elif not _drag.is_empty():
			_dragged()
		else:
			_pointed()
	elif e is InputEventKey and e.pressed and not e.echo:
		_key(e)


func _cancel() -> void:
	if not _nodes.is_empty() or not _drag.is_empty():
		if _drag.has("base"):
			g.mach.from_text(_drag.base)
			changed()
		_nodes.clear()
		stop_drag()
		tip("Cancelled")
	elif not grp.is_empty() or not sel_link.is_empty():
		sel_link = {}
		select([])
	elif tool != "select":
		pick("select")


func _press(add: bool) -> void:
	_pointed()
	var h := point()
	var p: Dictionary = g.mach.part(h.id)
	if HANDLED.has(tool):
		return _grab(add, h)
	var s := snap_to()
	var floor_ := Vector3(s.at.x, s.at.y if s.id and M.flat(g.mach.part(s.id)) else 0.0, s.at.z)
	match tool:
		"beam", "log", "blade": _drag = {how = "line", a = s.at, b = s.at}
		"axle":
			var q := _axle_to()
			if not q.id:
				return tip("Start on a gear, a wheel, a beam or a wall")
			_drag = {how = "axle", from = {at = q.at, id = q.id}, ends = []}
		"platform", "wall", "stairs", "pit":
			var y: float = 0.0 if tool == "pit" else s.at.y if s.id else opt.platform.h if tool == "platform" else 0.0
			var q := on_level(y)
			var a: Vector3 = s.at if s.id and tool != "pit" else Vector3(snappedf(q.x, .2), y, snappedf(q.z, .2))
			_drag = {how = "flat", a = a, b = a}
		"stone", "lever", "plate", "winch": make(tool, s.at if tool == "stone" else floor_)
		"hang":
			if p.is_empty() or not p.k in ["beam", "log", "stone"]:
				return tip("Click a log, beam or stone")
			var n := Sh.hang(g.mach, p)
			commit()
			tip("There is no beam straight above it to hang from" if n == 0 else "Hung on two equal chains" if n > 1 else "Hung on a chain")
		"pulley":
			if p.is_empty() or not p.k in ["beam", "log", "platform"]:
				return tip("Click a beam for the pulley")
			make_pulley(h.id, Sh.pulley_at(s.at if s.id == h.id else h.at, p))
		"axehead":
			make_axe(h)
			_ghost_off()
		"gear", "wheel", "saw":
			make_gear(ray_o(), ray_d())
			_ghost_off()
		"rope", "spring":
			var q: Dictionary = g.mach.part(s.id)
			var at: Vector3 = M.drum_at(q) if not q.is_empty() and (M.is_drum(q) or q.k == "pulley") else s.at
			if not s.id and at.y > g.mach.pit_floor(at) + .05:
				return tip("Attach it to a part or to the ground")
			if not _nodes.is_empty() and M.v(_nodes[-1].at).distance_to(at) < .08:
				return finish_rope()
			_nodes.append({p = s.id, at = M.arr(at)})
			if tool == "spring" and _nodes.size() == 2:
				finish_rope()
		"nail", "hinge", "lock":
			var l := link_at(true)
			if not l.is_empty() and (tool == "nail" or l.k == "nail" or l.k == tool):
				return _as_joint(l, tool)
			if h.id:
				make_joint(tool, h.id, s.at if s.id == h.id else h.at)
			else:
				tip("Click where two parts touch, or where a part lies on the ground")
		"erase":
			var l := link_at()
			if not l.is_empty():
				g.mach.links.erase(l)
				commit()
			elif h.id:
				remove(h.id)


## Move, Resize and Rotate: a handle, a part, a rope, or empty ground
func _grab(add: bool, h: Dictionary) -> void:
	var k := _handle_at()
	var base := {base = g.mach.to_text(), m0 = _m, g = grp.duplicate()}
	if not k.is_empty():
		_drag = base
		_drag.merge({how = k.how, i = k.i, c = k.at})
		match k.how:
			"ring": _drag.a0 = _angle(k.i, k.at)
			"end": _drag.ends = _ends()
			"size": _drag.h = k.h
		return
	var l := link_at()
	if not l.is_empty():
		return select_link(l)
	var id: int = h.id
	if not id: # a pit is only a hole: its edge counts
		var q := on_level(0.0)
		for p in g.mach.parts:
			if p.k == "pit" and AABB(M.v(p.a), Vector3.ZERO).expand(M.v(p.b)).grow(.25).has_point(Vector3(q.x, 0, q.z)):
				id = int(p.id)
	if not id:
		_drag = {how = "box", m0 = _m, add = add}
		return
	if add:
		return _add_or_drop(id)
	var was: bool = grp.has(id)
	if not was:
		select([id])
	if tool == "select":
		_drag = {base = g.mach.to_text(), m0 = _m, g = grp.duplicate(), how = "move", id = id, was = was, at = h.at, low = absf(ahead().y) < .3, across = (ahead() * Vector3(1, 0, 1)).normalized()}
		_drag.from = _free_point()


func finish_rope() -> void:
	if _nodes.size() > 1:
		make_rope(tool, _nodes.duplicate(true))
	_nodes.clear()


func _dragged() -> void:
	match _drag.how:
		"box": pass
		"axle":
			_snap = _axle_to(_drag.from)
			_drag.ends = axle_ends(_drag.from, _snap)
			if _drag.ends.is_empty():
				return _ghost_off()
			var o: Dictionary = opt.axle.duplicate()
			o.merge({k = "axle", id = 0, a = M.arr(_drag.ends[0]), b = M.arr(_drag.ends[1])}, true)
			_show_ghost(o)
			var n: int = g.mach.bearings(o).size()
			var on: int = g.mach.parts.filter(func(x): return x.k == "gear" and M.on_axle(o, x)).size()
			tip("%.1f m, turns in %d part%s. Gears and wheels on it: %d" % [_drag.ends[0].distance_to(_drag.ends[1]), n, "" if n == 1 else "s", on])
		"line":
			_drag.b = snap_to().at
			_snap = snap_to()
			var length: float = _drag.a.distance_to(_drag.b)
			if length < .25:
				return _ghost_off()
			var o: Dictionary = opt[tool].duplicate()
			if tool == "blade":
				o = blade_of(_drag.a, _drag.b)
			o.merge({k = "beam" if tool == "blade" else tool, a = M.arr(_drag.a), b = M.arr(_drag.b)}, true)
			_show_ghost(o)
			o.id = -1
			o.dug = g.mach.is_dug(o)
			var hub: Dictionary = g.mach.hub_for(o) if nail_on else {}
			tip("%.1f m, %d kg%s" % [length, int(M.mass_of(o)), "" if hub.is_empty() else ", turns with the %s" % M.name_of(g.mach.part(hub.id))])
		"flat":
			var y: float = _drag.a.y
			var q := on_level(y)
			var b := Vector3(snappedf(q.x, .2), y, snappedf(q.z, .2))
			var s := snap_to()
			if s.on and absf(s.at.y - y) < .05:
				b = s.at
			_drag.b = b
			var d: Vector3 = (b - _drag.a).abs()
			if (minf(d.x, d.z) if tool in ["platform", "pit"] else Vector2(d.x, d.z).length()) < .4:
				return _ghost_off()
			var o: Dictionary = opt[tool].duplicate()
			o.merge({k = tool, a = M.arr(_drag.a), b = M.arr(b)}, true)
			_show_ghost(o)
			tip("%.1f × %.1f m%s" % [d.x, d.z, ", %.1f m deep" % o.depth if tool == "pit" else ", %d kg" % int(M.mass_of(o))] if tool in ["platform", "pit"] else "%.1f m long, %.1f m high" % [Vector2(d.x, d.z).length(), o.h])
		_: _drag_step()


func _release() -> void:
	if _drag.is_empty():
		return
	var d := _drag
	_dragged()
	stop_drag()
	match d.how:
		"line", "flat":
			if d.a.distance_to(d.b) > .1:
				make(tool, d.a, d.b)
		"axle":
			if not d.ends.is_empty():
				make("axle", d.ends[0], d.ends[1])
		"box":
			if _m.distance_to(d.m0) < 5.0:
				if not d.add:
					sel_link = {}
					select([])
				return
			var r := Rect2(d.m0, Vector2.ZERO).expand(_m)
			var l: Array = grp.duplicate() if d.add else []
			for p in g.mach.parts:
				var c := M.centre(p)
				if seen(c) and r.has_point(scr(c)) and not l.has(int(p.id)):
					l.append(int(p.id))
			select(l)
		_:
			if d.has("out"):
				var old := M.new()
				old.from_text(d.base)
				Sh.settle(g.mach, d.out, old.parts, nail_on)
				commit()
			elif d.get("was", false) and grp.size() > 1:
				select([d.id])


## nothing is held down: show what a click would do
func _pointed() -> void:
	_hover = {}
	_hot = _handle_at() if HANDLED.has(tool) else {}
	_snap = {}
	if tool == "axehead":
		var x := axe_at(point())
		if x.is_empty():
			_ghost_off()
			return tip("Point at the side of a beam or a log")
		_show_ghost(x)
		return tip("%d kg. Its edge goes along the beam (R turns it)" % maxi(1, int(M.mass_of(x))))
	if tool in ["gear", "wheel", "saw"]:
		var x := gear_at(ray_o(), ray_d())
		if x.is_empty():
			_ghost_off()
			tip("Point at an axle, or at the side of a beam, log, wall or platform" if tool != "gear" else "Point at a beam, log, wall, platform or gear")
			return
		x.o.k = "gear"
		_show_ghost(x.o)
		if not x.tg.is_empty():
			_hover = {id = int(x.tg.id)}
		if tool == "saw":
			return tip("%d cm across, %s" % [roundi(x.o.rad * 200.0), "turns along with the axle" if x.how == "axle" else "on the same axle as the %s" % M.name_of(x.tg) if x.how == "shaft" else "on the %s (R turns it)" % M.name_of(x.on)])
		if tool == "wheel":
			var small: bool = x.o.rad < opt.wheel.rad - .001
			tip("On the same axle as the %s" % M.name_of(x.tg) if x.how == "shaft" else "%d cm across, turns along with the axle" % roundi(x.o.rad * 200.0) if x.how == "axle" else "Only %d cm fit under here. Build higher for a bigger wheel" % roundi(x.o.rad * 200.0) if small else "%d cm across, on the %s (R turns it)" % [roundi(x.o.rad * 200.0), M.name_of(x.on)])
			return
		if x.how == "axle":
			tip("%d teeth on the axle, turns along with it" % int(x.o.teeth))
			return
		if x.how == "shaft" and not x.tg.has("teeth"):
			tip("%d teeth on the axle of the wheel" % int(x.o.teeth))
			return
		match x.how:
			"shaft": tip("%d teeth on the same axle as the %d-tooth gear" % [int(x.o.teeth), int(x.tg.teeth)])
			"mesh": tip(_ratio(M.gear_r(x.o) / M.gear_r(x.tg), x.tg))
			_: tip("On the %s, facing %s (R turns it)" % [M.name_of(x.on), Sh.face_of(M.v(x.o.n))])
		return
	if tool == "erase" or HANDLED.has(tool):
		if _hot.is_empty():
			var l := link_at()
			if not l.is_empty():
				_hover = {l = l}
			elif tool == "erase":
				_hover = {id = point().id}
		return
	_snap = _axle_to() if tool == "axle" else snap_to()
	if tool in ["rope", "spring", "nail", "hinge", "lock", "hang", "pulley"]:
		var id: int = _snap.id if tool in ["rope", "spring"] else point().id
		_hover = {id = id}
		if tool in ["rope", "spring"]:
			tip("%s: %s%s" % ["From" if _nodes.is_empty() else "To", M.name_of(g.mach.part(id)) if id else "the ground", ", exact middle" if _snap.mid > 1 else ", on the middle line" if _snap.mid else ""] + ("   (double-click to finish)" if tool == "rope" and not _nodes.is_empty() else ""))


func spin_face() -> void:
	if sel < 0 and tool in ["blade", "axehead"]:
		opt[tool].roll = not opt[tool].roll
		panel()
		if _drag.is_empty():
			_pointed()
		else:
			_dragged()
	elif sel > 0 and g.mach.part(sel).has("blade"):
		set_opt("roll", not g.mach.part(sel).get("roll", false), true)
		panel()
	elif tool in ["gear", "wheel", "saw"] and sel < 0:
		var l := ["auto", "side", "front", "flat"]
		opt[tool].face = l[(l.find(opt[tool].face) + 1) % 4]
		panel()
		_pointed()
	elif sel > 0 and g.mach.part(sel).k == "gear":
		var l := ["side", "front", "flat"]
		set_opt("face", l[(l.find(Sh.face_of(M.v(g.mach.part(sel).n))) + 1) % 3], true)
	elif sel > 0:
		turn(sel, Vector3.UP, deg_to_rad(-15.0 if _fine else 15.0))


func _key(e: InputEventKey) -> void:
	var c: int = e.physical_keycode
	if e.ctrl_pressed:
		match c:
			KEY_Z: back(redo, undo) if e.shift_pressed else back(undo, redo)
			KEY_Y: back(redo, undo)
			KEY_D: copy_sel()
			KEY_A:
				pick("select")
				select(g.mach.parts.map(func(p): return int(p.id)))
		return
	if QUICK.has(c):
		return pick(QUICK[c])
	match c:
		KEY_ENTER, KEY_KP_ENTER:
			if not _nodes.is_empty():
				finish_rope()
			else:
				g.play()
		KEY_ESCAPE:
			_cancel()
		KEY_DELETE, KEY_BACKSPACE: delete()
		KEY_R:
			_fine = e.shift_pressed
			spin_face()
		KEY_V: g.see_loads(not g.xray)
		KEY_F:
			var h := point()
			show_all(grp if not grp.is_empty() else [h.id] if h.id else [])
			tip("Showing this part" if not grp.is_empty() or h.id else "Showing the whole machine")
		KEY_B: set_view("3d" if view != "3d" else "side")


# ---------------------------------------------------------------- the view

func _wheel(d: float, e: InputEventMouseButton) -> void:
	if tool == "gear" and e.ctrl_pressed:
		opt.gear.teeth = clampi(int(opt.gear.teeth) + int(d) * 2, 8, 60)
		select([])
		_pointed()
		return
	if tool == "axehead" and e.ctrl_pressed:
		opt.axehead.t2 = clampi(int(opt.axehead.t2) + int(d) * 2, 14, 60)
		select([])
		_pointed()
		return
	if tool in ["wheel", "saw"] and e.ctrl_pressed:
		opt[tool].rad = clampf(snappedf(opt[tool].rad + d * .05, .05), .15, 1.2)
		select([])
		_pointed()
		return
	if view != "3d":
		if e.shift_pressed:
			set_depth(.1 * d)
		else:
			zoom = clampf(zoom * (.91 if d > 0.0 else 1.1), 2.0, 40.0)
		return
	var h := point()
	var to: Vector3 = h.at if h.t < 40.0 else eye + ray_d() * 9.0
	_glide = null
	eye += (to - eye).normalized() * d * minf(3.0, maxf(1.0, eye.distance_to(to)) * .16)


func _turn_view(by: Vector2) -> void:
	_look.moved += by.length()
	if _look.moved < 3.0:
		return
	_glide = null
	var b: Basis = g.cam.global_transform.basis
	match _look.how:
		"slide":
			var k: float = zoom / _h() if view != "3d" else 1.0 / maxf(20.0, px(_look.at))
			eye += (-b.x * by.x + b.y * by.y) * k
		"look":
			yaw -= by.x * .0034
			tilt = clampf(tilt - by.y * .0034, -1.5, 1.5)
		"circle": # the point stays where it is on the screen
			var l: Vector3 = b.inverse() * (_look.at - eye)
			yaw -= by.x * .006
			tilt = clampf(tilt - by.y * .006, -1.5, 1.5)
			eye = _look.at - Basis.from_euler(Vector3(tilt, yaw, 0)) * l


func show_all(ids := []) -> void:
	var mine: Array = g.mach.parts.filter(func(p): return not p.get("camp", false)).map(func(p): return p.id)
	if mine.is_empty():
		_glide = Vector3(5.5, 5.2, 11.5)
		yaw = .43
		tilt = -.27
		if g.map == "valley":
			_glide = Vector3(13.0, 7.0, 9.0)
			yaw = 1.1
		return
	var box := Sh.bounds(g.mach, ids if not ids.is_empty() else mine)
	var r := maxf(1.1, box.size.length() * .5)
	zoom = r * 2.3
	_glide = box.get_center() + Basis.from_euler(Vector3(tilt, yaw, 0)).z * r / sin(deg_to_rad(27.0)) * 1.05
	_glide.y = maxf(.5, _glide.y)
	if view != "3d":
		_glide = box.get_center()


func _process(dt: float) -> void:
	if not visible:
		return
	_tip_t -= dt
	_tip.modulate.a = clampf(_tip_t * 3.0, 0.0, 1.0)
	if not _typing() and not Input.is_key_pressed(KEY_CTRL) and g.keys_on:
		var k := func(c): return 1.0 if Input.is_physical_key_pressed(c) else 0.0
		var b: Basis = g.cam.global_transform.basis
		var go := Vector3.ZERO
		if view == "3d":
			go = -b.z * (k.call(KEY_W) - k.call(KEY_S)) + b.x * (k.call(KEY_D) - k.call(KEY_A)) + Vector3.UP * (k.call(KEY_SPACE) - k.call(KEY_C))
		else:
			go = b.y * (k.call(KEY_W) - k.call(KEY_S)) + b.x * (k.call(KEY_D) - k.call(KEY_A))
		if go != Vector3.ZERO:
			_glide = null
			eye += go * dt * (14.0 if Input.is_key_pressed(KEY_SHIFT) else 5.5)
	if _glide != null:
		eye = eye.lerp(_glide, 1.0 - exp(-dt * 9.0))
		if eye.distance_to(_glide) < .02:
			_glide = null
	eye = eye.clamp(Vector3(-45, .25 if view == "3d" else -9.0, -45), Vector3(45, 40, 45))
	var cam: Camera3D = g.cam
	if view == "3d":
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 54.0
		cam.near = .05
		cam.far = 300.0
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(tilt, yaw, 0)), eye)
	else:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = zoom
		cam.far = 40.0 if view == "top" else 24.0 # without the forest behind it
		var n: Vector3 = NOR[view]
		cam.global_transform = Transform3D(Basis.looking_at(-n, Vector3.FORWARD if view == "top" else Vector3.UP), eye * (Vector3.ONE - n) + n * 15.0)
	if tool in ["beam", "log", "stone", "platform"] and _drag.is_empty() and _look.is_empty() and g.keys_on:
		_snap = snap_to()
	# a trial run as soon as you stop, a few milliseconds of every picture
	_quiet += dt
	if not _tried and _drag.is_empty() and _quiet > .35:
		_tried = true
		tr.start(g.mach.to_text(true))
		if tr.done:
			facts()
	if not tr.done and tr.step(4.0):
		facts()
		g.draw_ropes()
	if _filming and film.step(10.0):
		_filming = false
		tip(film.said)
		_tip_t = 9.0
	g.tint()
	_over.queue_redraw()


# ---------------------------------------------------------------- lines, handles and marks, drawn over the picture

func _box_of(id: int) -> Array:
	var l: M.Live = g.mach.live.get(id)
	if not l:
		return []
	var b := l.frame if l.frame else l.body
	var lo := Vector3.ONE * 1e9
	var hi := -lo
	var tf := Transform3D(Basis.IDENTITY, l.node.position)
	if l.p.k == "pit":
		var d := (M.v(l.p.b) - M.v(l.p.a)).abs() * .5
		lo = Vector3(-d.x, -l.p.depth, -d.z)
		hi = Vector3(d.x, 0, d.z)
	elif b:
		tf = Transform3D(Basis(b.q), b.p)
		for i in b.bo.size():
			lo = Vector3(minf(lo.x, b.bo[i].x - b.bh[i].x), minf(lo.y, b.bo[i].y - b.bh[i].y), minf(lo.z, b.bo[i].z - b.bh[i].z))
			hi = Vector3(maxf(hi.x, b.bo[i].x + b.bh[i].x), maxf(hi.y, b.bo[i].y + b.bh[i].y), maxf(hi.z, b.bo[i].z + b.bh[i].z))
		if b.disc > 0.0:
			lo = Vector3(-b.disc, -b.disc, -.07)
			hi = -lo
		elif b.bo.is_empty():
			var r := Vector3.ONE * b.cr[0]
			lo = Vector3(minf(b.ca[0].x, b.cb[0].x), minf(b.ca[0].y, b.cb[0].y), minf(b.ca[0].z, b.cb[0].z)) - r
			hi = Vector3(maxf(b.ca[0].x, b.cb[0].x), maxf(b.ca[0].y, b.cb[0].y), maxf(b.ca[0].z, b.cb[0].z)) + r
	else:
		var s: float = {lever = .3, plate = .75}.get(l.p.k, .2)
		lo = Vector3(-s, 0.0 if l.p.k in ["lever", "plate"] else -s, -s)
		hi = Vector3(s, 1.45 if l.p.k == "lever" else .14 if l.p.k == "plate" else s, s)
	var out := []
	for i in 8:
		out.append(tf * Vector3(hi.x if i & 1 else lo.x, hi.y if i & 2 else lo.y, hi.z if i & 4 else lo.z))
	return out


func _draw_box(id: int, c: Color) -> void:
	var p := _box_of(id)
	if p.is_empty() or not p.all(func(x): return seen(x)):
		return
	for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		_over.draw_line(scr(p[e[0]]), scr(p[e[1]]), c, 1.5, true)


func _line3(pts, c: Color, w: float) -> void:
	var last = null
	for p in pts:
		if not seen(p):
			last = null
			continue
		var q := scr(p)
		if last != null and last.distance_to(q) > .3:
			_over.draw_line(last, q, c, w, true)
		last = q


func _paint() -> void:
	# the drawing plane
	var n: Vector3 = NOR.get(view, Vector3.UP)
	var o: Vector3 = n * depth.get(view, 0.0)
	var i0 := 0 if n.x < .5 else 2
	var i1 := 2 if n.y > .5 else 1
	if view != "3d":
		for i in range(-20, 21):
			var a := o
			a[i0] = i * .5
			var b := a
			a[i1] = -10.0 if i1 == 2 else 0.0
			b[i1] = 10.0
			_over.draw_line(scr(a), scr(b), Color(Ui.BONE, .1), 1.0)
			a = o
			a[i1] = i * .5 if i1 == 2 else (i + 20) * .25
			b = a
			a[i0] = -10.0
			b[i0] = 10.0
			_over.draw_line(scr(a), scr(b), Color(Ui.BONE, .1), 1.0)
	# where things went in the trial run
	for d in [[film.wind, Ui.BONE], [film.go, Color(1, .35, .28)]]:
		for path in d[0].values():
			var step := maxi(1, path.size() / 70)
			var pts := []
			for i in range(0, path.size(), step):
				pts.append(path[i])
			_line3(pts, Color(d[1], .85), 3.0)
	# nails, hinges and locks
	for l in g.mach.links:
		var at := M.v(l.nodes[0].at if l.has("nodes") else l.at)
		if not seen(at) or (l.has("nodes") and l.get("col", "none") == "none"):
			continue
		var c := Color.hex((R.COL[l.get("col", "none")] << 8) | 255) if l.get("col", "none") != "none" else Color(.17, .15, .14) if l.k == "nail" else Color(.69, .55, .24)
		var s := clampf(px(at) * .07, 2.0, 9.0)
		var q := scr(at)
		if g.xray and not l.has("nodes"):
			var v := link_strain(l)
			if v >= 0.0:
				c = g.load_colour(minf(1.0, v))
				s *= 1.4
		if l.k == "lock":
			_over.draw_rect(Rect2(q - Vector2.ONE * s * 1.2, Vector2.ONE * s * 2.4), c)
			_over.draw_rect(Rect2(q - Vector2.ONE * s * 1.2, Vector2.ONE * s * 2.4), Color(0, 0, 0, .7), false, 1.0)
		elif l.k == "hinge" and l.has("ax"):
			_line3([at - M.v(l.ax) * .25, at + M.v(l.ax) * .25], Color(0, 0, 0, .7), s * 2.2)
			_line3([at - M.v(l.ax) * .24, at + M.v(l.ax) * .24], c, s * 1.6)
		else:
			_over.draw_circle(q, s + 1.0, Color(0, 0, 0, .55))
			_over.draw_circle(q, s, c)
	if _hover.get("id", 0) > 0:
		_draw_box(_hover.id, YELLOW)
	for l in [_hover.get("l", {}), sel_link]:
		if l.has("nodes"):
			_line3(l.nodes.map(func(x): return M.v(x.at)), Color(YELLOW, .8), 4.0)
		elif l.has("at") and seen(M.v(l.at)):
			_over.draw_arc(scr(M.v(l.at)), 13.0, 0, TAU, 24, YELLOW, 2.0, true)
	for id in grp:
		_draw_box(id, CREAM)
	# the rope you are laying
	if not _nodes.is_empty():
		_line3(_nodes.map(func(x): return M.v(x.at)) + ([_snap.at] if _snap.has("at") else []), CREAM, 3.0)
	if _drag.get("how", "") == "box":
		var r := Rect2(_drag.m0, Vector2.ZERO).expand(_m)
		_over.draw_rect(r, Color(Ui.BONE, .15))
		_over.draw_rect(r, Ui.BONE, false, 2.0)
	if _snap.has("at") and not tool in ["gear", "wheel", "saw", "axehead"] and seen(_snap.at):
		_over.draw_circle(scr(_snap.at), 7.5, Color(0, 0, 0, .5))
		_over.draw_circle(scr(_snap.at), 6.0, Color(.494, .878, .29) if _snap.mid else Color(1, .353, .282) if _snap.on else CREAM)
	for h in handles():
		var on: bool = (_drag.get("how", "") == h.how and _drag.get("i", -1) == h.i) or (_drag.is_empty() and _hot.get("how", "") == h.how and _hot.get("i", -1) == h.i)
		var c: Color = HOT if on else h.c
		match h.how:
			"axis":
				var u: Vector2 = (h.pts[2] - h.pts[1]).normalized()
				var w := Vector2(-u.y, u.x) * 8.0
				_over.draw_line(h.pts[0], h.pts[1], Color(0, 0, 0, .35), 7.0, true)
				_over.draw_line(h.pts[0], h.pts[1], c, 4.0, true)
				_over.draw_colored_polygon(PackedVector2Array([h.pts[1] + w, h.pts[1] + u * 22.0, h.pts[1] - w]), c)
			"ring":
				_over.draw_polyline(h.pts, Color(0, 0, 0, .35), 6.0, true)
				_over.draw_polyline(h.pts, c, 3.5, true)
			"end":
				_over.draw_circle(h.pts[0], 11.0 if on else 9.0, Color(0, 0, 0, .5))
				_over.draw_circle(h.pts[0], 9.0 if on else 7.5, c)
			"size":
				var s := 7.5 if on else 6.0
				_over.draw_rect(Rect2(h.pts[0] - Vector2.ONE * (s + 1.5), Vector2.ONE * (s + 1.5) * 2.0), Color(0, 0, 0, .5))
				_over.draw_rect(Rect2(h.pts[0] - Vector2.ONE * s, Vector2.ONE * s * 2.0), c)
