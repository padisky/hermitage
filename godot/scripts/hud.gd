extends CanvasLayer
## The screen while you play, laid out like the browser version. There is no health bar: you see your body, blood and pain.

const R := preload("res://scripts/rules.gd")
const M := preload("res://scripts/machine.gd")
const Ui := preload("res://scripts/ui.gd")
## the picture of your body, in a field of 100 by 192
const FIG := {
	chest = [34, 38, 66, 38, 69, 44, 65, 76, 35, 76, 31, 44], belly = [35, 78, 65, 78, 66, 102, 34, 102],
	upperarm_L = [18, 40, 30, 39, 31, 71, 19, 72], forearm_L = [17, 75, 29, 74, 27, 110, 17, 110], upperarm_R = [82, 40, 70, 39, 69, 71, 81, 72], forearm_R = [83, 75, 71, 74, 73, 110, 83, 110],
	thigh_L = [34, 104, 48, 104, 47, 144, 35, 144], shin_L = [35, 147, 47, 147, 46, 185, 35, 185], thigh_R = [66, 104, 52, 104, 53, 144, 65, 144], shin_R = [65, 147, 53, 147, 54, 185, 65, 185],
}
const MID := {head = [50, 20], chest = [50, 56], belly = [50, 90], upperarm_L = [24, 56], forearm_L = [23, 92], upperarm_R = [76, 56], forearm_R = [77, 92], thigh_L = [41, 124], shin_L = [41, 166], thigh_R = [59, 124], shin_R = [59, 166]}
const SLOT := {head = "Head", chest = "Body", hands = "Hands", legs = "Legs", feet = "Feet"}

var g
var hurt := 0.0
var strength: HSlider ## tests pull at this one
var _root := Control.new()
var _over := Control.new()
var _red := TextureRect.new()
var _dark := ColorRect.new()
var _left: Ui.Side
var _right: Ui.Side
var _me := PanelContainer.new()
var _fig := Control.new()
var _state: Label
var _blood: ProgressBar
var _pain: ProgressBar
var _worn := {}
var _stam: ProgressBar
var _you: Label
var _foe: Label
var _foe_bar: ProgressBar
var _log := VBoxContainer.new()
var _layers := VBoxContainer.new()
var _loads: CheckBox
var _first: CheckBox
var _fps: Label
var _tip := Label.new()
var _end := Label.new()
var _inv := HBoxContainer.new()
var _slots: Array = []
var _tip_t := 0.0
var _end_t := 0.0
var _last := ""
var _slow_t := 0.0


func _ready() -> void:
	_root.theme = Ui.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var gr := Gradient.new()
	gr.set_color(0, Color(.55, .04, .07, 0))
	gr.set_color(1, Color(.55, .04, .07, 1))
	gr.set_offset(0, .45)
	var tx := GradientTexture2D.new()
	tx.gradient = gr
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(.5, .5)
	tx.fill_to = Vector2(1.15, .5)
	_red.texture = tx
	_red.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_red.stretch_mode = TextureRect.STRETCH_SCALE
	_dark.color = Color(.02, .012, .012)
	_dark.modulate.a = 0.0
	for c in [_red, _dark, _over]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(c)
	_over.draw.connect(_paint)
	_build_left()
	_build_right()
	_build_me()
	var keys := Ui.keys([["WASD", "move"], ["Shift", "sprint"], ["Ctrl", "sneak"], ["Space", "jump"], ["E", "take"], ["Mouse + click", "strike from that side"], ["Wheel up", "stab"], ["Wheel down", "from above"], ["Hold right click", "move your shield"], ["Q", "kick"], ["C", "push"], ["Hold G", "throw"], ["Shift + G", "throw shield"], ["H", "bandage"], ["J", "splint"], ["K", "repair hammer"], ["N", "sleep by a fire"], ["B", "first person"], ["F", "crank"], ["Shift + F", "crank back"], ["X", "drop weapon"], ["Shift + X", "drop shield"], ["R", "put away, draw"], ["T", "torch"], ["Hold Z", "earth on a fire"], ["1 2 3 4 5", "foes"], ["V", "insides"], ["L", "lantern"], ["F1", "old or new look"], ["Tab", "free mouse"], ["Esc", "build"]])
	_root.add_child(keys)
	_inv.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_inv.offset_left = 306
	_inv.offset_right = -290
	var above := func(): # the list of keys takes more lines in a narrow window
		_inv.offset_bottom = -16 - keys.size.y
		_inv.offset_top = _inv.offset_bottom - 58
	above.call()
	keys.resized.connect(above)
	_inv.alignment = BoxContainer.ALIGNMENT_CENTER
	_inv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_inv)
	for n in ["Right hand", "Left hand", "Carried", "H", "J"]:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(92, 56)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", Ui.flat(Ui.BUTTON, 7, 2, Ui.LINE, Vector2(7, 3)))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(v)
		var a := Ui.text(n, Color(Ui.SOFT, .8), 11)
		var b := Ui.text("", Ui.INK, 14)
		var c := Ui.text("", Ui.SOFT, 12)
		for l in [a, b, c]:
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			v.add_child(l)
		_inv.add_child(p)
		_slots.append([p, b, c])
	_root.add_child(Ui.title(_tip))
	_root.add_child(Ui.title(_end, 23))
	_end.offset_top = 48
	_end.add_theme_color_override("font_color", Ui.BONE)


func _bar(c: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size.y = 10
	b.max_value = 1.0
	b.step = .001
	b.add_theme_stylebox_override("background", Ui.flat(Ui.DEEP, 3, 0, Ui.LINE, Vector2.ZERO))
	b.add_theme_stylebox_override("fill", Ui.flat(c, 3, 0, Ui.LINE, Vector2.ZERO))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _build_left() -> void:
	_left = Ui.Side.new(286)
	_left.keep = 292.0
	_root.add_child(_left)
	var v := _left.body
	v.add_child(Ui.head("Hermitage", 31))
	v.add_child(Ui.big("Back to building", func(): g.stop()))
	v.add_child(Ui.big("Call the troll", func(): g.call_troll(), Ui.BONE, Ui.BG))
	v.add_child(Ui.big("Call a skeleton", func(): g.call_bones(), Ui.BONE, Ui.BG))
	v.add_child(Ui.big("Call goblins", func(): g.call_goblins(), Ui.BONE, Ui.BG))
	var who := ["", "vagrant", "raider", "soldier", "knight"]
	var kind := [0]
	v.add_child(Ui.side_by_side([Ui.button("Spawn a fighter", func(): g.call_man(who[kind[0]])), Ui.button("Spawn a dummy", func(): g.call_man(who[kind[0]], true))]))
	v.add_child(Ui.pick("Who comes", ["Anybody", "Vagrant", "Raider", "Soldier", "Knight"], 0, func(i): kind[0] = i))
	v.add_child(Ui.slider("Their skill", [.2, 1.8, .1], 1.0, func(x): return "clumsy" if x < .6 else "normal" if x < 1.3 else "masters", func(x): g.foe_skill = x))
	v.add_child(Ui.slider("Their determination", [.2, 5.0, .05], 1.0, func(x): return "%d" % int(x * 1000), func(x):
		g.foe_will = x
		for f in g.foes:
			f.will = x))
	v.add_child(HSeparator.new())
	v.add_child(Ui.head("You"))
	_first = Ui.check("First person (B)", false, func(_on): g.eyes())
	v.add_child(_first)
	_stam = _bar(Ui.GOLD)
	v.add_child(_stam)
	_you = Ui.text("", Ui.SOFT)
	v.add_child(_you)
	var a := ["none", "leather", "chain", "plate"]
	var w: Array = R.WEAPONS.keys()
	v.add_child(Ui.pick("Armour", ["None", "Leather", "Chain", "Plate"], 1, func(i): g.dress_me(a[i])))
	v.add_child(Ui.pick("Weapon", w.map(func(x): return x.capitalize()) + ["Repair hammer"], w.find("sword"), func(i): g.me.give_arm("" if i == 0 else g.R.mender() if i == w.size() else w[i])))
	v.add_child(Ui.pick("Shield", ["None", "Buckler", "Round", "Kite"], 2, func(i): g.me.give_shield(["", "buckler", "round", "heater"][i])))
	v.add_child(Ui.text("Test my attributes", Ui.BONE))
	var s := Ui.slider("Strength", [.3, 20.0, .05], g.my_str, func(x): return "%.1f×, lifts %d kg" % [x, int(60.0 * pow(x, 1.2))], func(x):
		g.my_str = x
		if g.me:
			g.me.str = x, Callable(), true)
	var e := Ui.slider("Endurance", [.3, 20.0, .05], g.my_end, func(x): return "%.1f×" % x, func(x): g.my_end = x, Callable(), true)
	var d := Ui.slider("Determination", [.3, 20.0, .05], g.my_will, func(x): return "%.1f×" % x, func(x):
		g.my_will = x
		if g.me:
			g.me.will = x, Callable(), true)
	for x in [s, e, d]:
		v.add_child(x)
	strength = s.get_child(1)
	v.add_child(Ui.slider("Crank speed (for testing)", [1.0, 20.0, .5], g.crank_fast, func(x): return "%.1f×" % x, func(x): g.crank_fast = x))
	v.add_child(Ui.button("Back to an ordinary person", func():
		for x in [s, e, d]:
			x.get_child(1).value = 1.0))
	v.add_child(HSeparator.new())
	v.add_child(Ui.check("Slow motion after a heavy hit", g.slow_on, func(on): g.slow_on = on))
	_loads = Ui.check("X-ray: insides and loads (V)", false, func(on): g.see_loads(on))
	v.add_child(_loads)
	v.add_child(Ui.check("Sound", true, func(on): AudioServer.set_bus_mute(0, not on)))
	v.add_child(Ui.slider("Volume", [0.0, 1.2, .05], 1.0, func(x): return "%d%%" % int(x * 100), func(x): AudioServer.set_bus_volume_db(0, linear_to_db(maxf(.0001, x)))))
	v.add_child(HSeparator.new())
	v.add_child(g.look.panel())
	_fps = Ui.text("", Ui.SOFT, 13)
	v.add_child(_fps)


func _build_right() -> void:
	_right = Ui.Side.new(270, true)
	_right.keep = 100.0
	_root.add_child(_right)
	var v := _right.body
	v.add_child(Ui.head("What happens"))
	_foe = Ui.text("")
	_foe_bar = _bar(Ui.RED)
	_log.add_theme_constant_override("separation", 7)
	_layers.add_theme_constant_override("separation", 3)
	for c in [_foe, _foe_bar, _log, _layers]:
		v.add_child(c)


func _build_me() -> void:
	_me.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_me.offset_left = 10
	_me.offset_right = 296
	_me.offset_bottom = -10
	_me.offset_top = -10
	_me.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_me.add_theme_stylebox_override("panel", Ui.flat(Ui.PANEL, 10, 0, Ui.LINE, Vector2(12, 10)))
	_root.add_child(_me)
	var all := VBoxContainer.new()
	_me.add_child(all)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	all.add_child(h)
	_fig.custom_minimum_size = Vector2(86, 165)
	_fig.draw.connect(_figure)
	h.add_child(_fig)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var t := Ui.text("Your body")
	t.add_theme_font_override("font", Ui.bold())
	_state = Ui.text("")
	_state.custom_minimum_size.y = 62
	_blood = _bar(Ui.RED)
	_pain = _bar(Ui.GOLD)
	for c in [t, _state, Ui.text("Blood", Ui.SOFT, 14), _blood, Ui.text("Pain", Ui.SOFT, 14), _pain]:
		v.add_child(c)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	all.add_child(row)
	for s in SLOT.keys() + ["shield"]:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(41, 42)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := Ui.text("", Ui.INK, 11)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.clip_text = true
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_child(b)
		row.add_child(p)
		_worn[s] = [p, b]


# ---------------------------------------------------------------- what the game tells you

func menu_open() -> bool:
	return g.mode == "play" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE


## frees the mouse for the panels, or takes it back
func menu(on: bool) -> void:
	if g.mode == "play" and g.keys_on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
		if on:
			tip("The mouse is free. Click into the world to go on")


func loads_shown() -> void:
	_loads.set_pressed_no_signal(g.xray)


func clear() -> void:
	for l in _log.get_children() + _layers.get_children():
		l.queue_free()
	_last = ""
	_end.text = ""
	_tip.text = ""
	hurt = 0.0


func say(t: String) -> void:
	_last = t
	_log.add_child(Ui.text(t))
	while _log.get_child_count() > 6:
		var l := _log.get_child(0)
		_log.remove_child(l)
		l.queue_free()


func last() -> String:
	return _last


func tip(t: String) -> void:
	_tip.text = t
	_tip_t = 2.2


## black, and a few words when you wake
func sleep(t: String) -> void:
	_dark.modulate.a = 2.2
	story(t, 5.0)


func end(t: String) -> void:
	_end.text = t
	_end_t = 1e9


## large words for a while
func story(t: String, sec: float) -> void:
	_end.text = t
	_end_t = sec


## what the last blow went through, layer by layer
func layers(out: Array) -> void:
	for l in _layers.get_children():
		_layers.remove_child(l)
		l.queue_free()
	for o in out.slice(0, 9):
		var b := _bar(Ui.RED)
		b.value = o.f
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var a := Ui.text(o.n, Ui.INK, 13)
		a.custom_minimum_size.x = 84
		var c := Ui.text(o.state if o.state != "untouched" else "whole", Ui.SOFT if o.state == "untouched" else Ui.BONE, 13)
		c.custom_minimum_size.x = 62
		_layers.add_child(Ui.side_by_side([a, b, c]))


# ---------------------------------------------------------------- every picture

func _process(dt: float) -> void:
	_root.visible = g.mode == "play"
	if g.mode != "play" or not g.me:
		return
	_tip_t -= dt
	_end_t -= dt
	if _end_t <= 0.0:
		_end.text = ""
	var near := _near()
	_tip.text = _tip.text if _tip_t > 0.0 else near
	hurt = maxf(0.0, hurt - dt * 1.1)
	var me = g.me
	var left := clampf((me.blood - me.C.fatal) / (me.C.blood - me.C.fatal), 0.0, 1.0)
	_red.modulate.a = clampf(hurt * .6 + maxf(0.0, me.pain / me.grit() - .35) * .6 + maxf(0.0, .5 - left) * .9, 0.0, .85)
	_dark.modulate.a = move_toward(_dark.modulate.a, .9 if me.out > 0.0 and not me.dead else 0.0, dt * 1.5)
	_stam.value = me.st / 100.0
	_over.queue_redraw()
	_slow_t -= dt
	if _slow_t > 0.0:
		return
	_slow_t = .1
	_first.set_pressed_no_signal(g.first)
	_blood.value = left
	_pain.value = clampf(me.pain / me.grit(), 0.0, 1.0)
	_state.text = _words(me)
	_fps.text = "%d pictures a second" % Engine.get_frames_per_second()
	_you.text = "You are exhausted." if g.spent else "Your weapon, shield and armour weigh %d kg." % int(me.worn_kg() + (me.gun().kg if me.arm != "" else 0.0) + (g.fire.belt.p.kg if not g.fire.belt.is_empty() else 0.0))
	_fig.queue_redraw()
	for s in _worn:
		var q: Dictionary = me.worn.get(s, {}) if s != "shield" else me.shd
		var full := not q.is_empty()
		var edge: Color = Ui.LINE if not full else {leather = Color(.66, .44, .235), chain = Color(.545, .58, .608), plate = Color(.875, .906, .933)}.get(q.kind, Color(.31, .5, .71))
		_worn[s][0].add_theme_stylebox_override("panel", Ui.flat(Ui.BUTTON, 6, 2, edge, Vector2(2, 3)))
		_worn[s][0].modulate.a = 1.0 if full else .55
		_worn[s][1].text = SLOT.get(s, "Shield") + ("\n%d%%" % int(maxf(0.0, 1.0 - q.dam) * 100.0) if full else "\n–")
	var h: Dictionary = g.hold
	var show_ := [
		[me.arm_p.get("name", me.arm) if me.arm != "" else "fist", ("%.1f kg" % me.gun().kg) + (", worn %d%%" % int(me.arm_dam * 100.0) if me.arm_dam > .1 else "") if me.arm != "" else "R: " + g.fire.belt.p.get("name", g.fire.belt.p.k) if not g.fire.belt.is_empty() else "", me.arm != ""],
		[me.shd.get("name", "nothing").replace(" shield", ""), "%.1f kg" % me.shd.kg if not me.shd.is_empty() else "", not me.shd.is_empty()],
		[h.name if not h.is_empty() else "nothing", "%d kg" % maxi(1, int(h.kg)) if not h.is_empty() else "", not h.is_empty()],
		["bandage", "× %d" % g.bands, g.bands > 0], ["splint", "× %d" % g.splints, g.splints > 0]]
	for i in 5:
		_slots[i][0].modulate.a = 1.0 if show_[i][2] else .6
		_slots[i][1].text = show_[i][0]
		_slots[i][2].text = show_[i][1]
	# the one you fight
	var f = null
	for x in g.foes:
		if x.on and (f == null or (f.dead and not x.dead) or (f.dead == x.dead and x.pos().distance_to(me.pos()) < f.pos().distance_to(me.pos()))):
			f = x
	_foe.visible = f != null
	_foe_bar.visible = f != null
	if f != null:
		_foe.text = "%s: nothing but bone%s" % [f.title, " (destroyed)" if f.dead else " (crawling)" if f.crawl else ""] if f.bony else "%s: %.1f of %s litres of blood. Pain: %d of %d%s" % [f.title, maxf(0.0, f.blood), str(snappedf(f.C.blood, .1)).trim_suffix(".0"), int(f.pain), int(f.grit()), " (dead)" if f.dead else " (finished)" if f.crip else " (passed out)" if f.out > 0.0 else " (crawling)" if f.crawl else ""]
		_foe_bar.value = (0.0 if f.dead else 1.0 - clampf(f.P.head.crk, 0.0, 1.0)) if f.bony else maxf(0.0, f.blood) / f.C.blood


func _near() -> String:
	var me = g.me
	if me.dead or me.rag:
		return ""
	var l := []
	for x in g.mach.live.values():
		if x.p.k == "lever" and not x.used and me.pos().distance_to(x.node.position) < 2.1:
			l.append("E: pull the lever")
		elif (x.p.k == "winch" or (x.p.k == "gear" and x.p.get("crank", false))) and Vector2(x.body.p.x - me.root.p.x, x.body.p.z - me.root.p.z).length() < 2.4 and g.cranking.is_empty():
			l.append("Hold F: turn the crank")
	if me.arm == "torch" and me.arm_p.get("lit", false) and not g.fire.hold_on and not g.fire.in_reach().is_empty():
		l.append("Hold T: set fire to it")
	elif me.arm != "torch" or g.fire.burning.size() > 3:
		for s in g.fire.burning:
			if s.w.distance_to(me.pos()) < 2.8:
				l.append("Hold Z: throw earth on the fire")
				break
	return "   ".join(l.slice(0, 2))


func _words(me) -> String:
	if me.dead:
		return "Dead"
	if me.out > 0.0:
		return "Unconscious"
	var l := []
	if not me.flames.is_empty():
		l.append("ON FIRE")
	var burnt: int = me.charred.values().filter(func(x): return x > 2.2).size()
	if burnt:
		l.append("burnt")
	if me.bleed > .02:
		l.append("bleeding badly" if me.bleed > .25 else "bleeding")
	if me.crawl:
		l.append("crawling")
	elif me.limpy > .1:
		l.append("limping")
	var bound: int = me.P.values().filter(func(p): return p.splint).size()
	if bound:
		l.append("%d in splints" % bound)
	var n := 0
	for k in me.P:
		var p = me.P[k]
		if n < 3 and (p.gone or p.loose or (p.broke and not p.splint)):
			l.append(R.label(k) + (" lost" if p.gone or p.loose else " broken"))
			n += 1
	return "Unhurt" if l.is_empty() else ", ".join(l)


func _figure() -> void:
	if not g.me:
		return
	var k := Vector2(86.0, 165.0) / Vector2(100, 192)
	for n in MID:
		var p = g.me.P[n]
		var d: float = p.dmg
		var c := Color(.545, .5, .41).lerp(Color(.84, .36, .157), clampf(d * 2.0, 0, 1)).lerp(Color(.77, .04, .086), clampf(d * 2.0 - 1.0, 0, 1))
		var m := Vector2(MID[n][0], MID[n][1]) * k
		var pts := PackedVector2Array()
		if n == "head":
			for i in 25:
				pts.append(m + Vector2(cos(i * TAU / 24), sin(i * TAU / 24)) * Vector2(13, 14) * k)
		else:
			for i in range(0, FIG[n].size(), 2):
				pts.append(Vector2(FIG[n][i], FIG[n][i + 1]) * k)
			pts.append(pts[0])
		if p.gone or p.loose:
			_fig.draw_polyline(pts, Color(1, 1, 1, .25), 1.0, true)
			continue
		_fig.draw_colored_polygon(pts.slice(0, -1), c)
		_fig.draw_polyline(pts, Color(.1, .08, .067), 1.4, true)
		if p.broke:
			_fig.draw_polyline(PackedVector2Array([m + Vector2(-5, -5), m + Vector2(-1, -2), m + Vector2(-4, 1), m + Vector2(3, 2), m + Vector2(0, 5), m + Vector2(5, 7)]), Color.WHITE, 1.8, true)


func _paint() -> void:
	var me = g.me
	if not me or me.dead:
		return
	var c := _over.size * .5
	var turned := func(d: Vector2, pts: Array) -> PackedVector2Array:
		var a := d.angle()
		return PackedVector2Array(pts.map(func(p): return c + p.rotated(a) * 1.25))
	# cream: where you strike from
	var d := Vector2.ZERO
	var strong := false
	if me.act.has("W"):
		d = Vector2(me.act.dir.x, -me.act.dir.y)
		strong = true
	elif me.guard.is_empty() and g.drag.length() > 16.0:
		d = Vector2(g.drag.x, -g.drag.y).normalized()
	var cream := Color(1, .914, .69, 1.0 if strong else .6)
	if d != Vector2.ZERO:
		var p: PackedVector2Array = turned.call(d, [Vector2(20, -11), Vector2(37, 0), Vector2(20, 11), Vector2(25, 0)])
		_over.draw_colored_polygon(p, cream)
		p.append(p[0])
		_over.draw_polyline(p, Ui.BG, 1.5, true)
	else:
		_over.draw_circle(c, 4.0 if not strong else 7.0, Color(0, 0, 0, .5))
		_over.draw_circle(c, 3.0 if not strong else 6.0, cream)
	if g.charge > 0.0:
		_over.draw_arc(c, 58.0, -PI / 2, -PI / 2 + TAU * g.charge, 48, Ui.GOLD, 5.0, true)
