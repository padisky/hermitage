extends RefCounted
## The look of all panels: colours, letters and buttons of the browser version. Change it here and it changes everywhere.

const INK := Color(.937, .902, .831)
const SOFT := Color(.725, .675, .592)
const LINE := Color(.29, .259, .22)
const PANEL := Color(.106, .094, .082, .93)
const BG := Color(.106, .094, .082)
const RED := Color(.847, .137, .184)
const BONE := Color(.89, .827, .675)
const BUTTON := Color(.169, .149, .129)
const DEEP := Color(.059, .051, .043)
const GOLD := Color(.851, .663, .18)

static var _theme: Theme
static var _bold: Font
static var _gothic: Font


static func _font(names: Array, weight := 400) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	return f


static func bold() -> Font:
	if not _bold:
		_bold = _font(["Alegreya Sans", "Trebuchet MS", "Segoe UI"], 700)
	return _bold


static func gothic() -> Font:
	if not _gothic:
		_gothic = _font(["Grenze Gotisch", "Old English Text MT", "Georgia"], 700)
	return _gothic


static func flat(c: Color, r := 7, border := 0, bc := LINE, pad := Vector2(6, 2)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_border_width_all(border)
	s.border_color = bc
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


## a small picture drawn dot by dot. f gets the place from the middle and says the colour
static func _icon(n: int, f: Callable) -> ImageTexture:
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var c := Color(0, 0, 0, 0)
			for i in 9:
				var q: Color = f.call(Vector2(x + (i % 3 + .5) / 3.0 - n * .5, y + (i / 3 + .5) / 3.0 - n * .5))
				c += Color(q.r * q.a, q.g * q.a, q.b * q.a, q.a) / 9.0
			im.set_pixel(x, y, Color(c.r / maxf(c.a, .001), c.g / maxf(c.a, .001), c.b / maxf(c.a, .001), c.a))
	return ImageTexture.create_from_image(im)


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = _font(["Alegreya Sans", "Trebuchet MS", "Segoe UI"], 400)
	t.default_font_size = 15
	for k in ["Button", "OptionButton"]:
		t.set_stylebox("normal", k, flat(BUTTON, 7, 2))
		t.set_stylebox("hover", k, flat(BUTTON.lightened(.08), 7, 2, SOFT))
		t.set_stylebox("pressed", k, flat(BONE, 7, 2, BONE))
		t.set_stylebox("disabled", k, flat(Color(BUTTON, .5), 7, 2))
		t.set_stylebox("focus", k, StyleBoxEmpty.new())
		t.set_color("font_color", k, INK)
		t.set_color("font_hover_color", k, INK)
		t.set_color("font_pressed_color", k, BG)
		t.set_color("font_hover_pressed_color", k, BG)
		t.set_color("font_disabled_color", k, Color(INK, .4))
	t.set_stylebox("panel", "PanelContainer", flat(PANEL, 10, 0, LINE, Vector2(14, 14)))
	t.set_stylebox("panel", "PopupMenu", flat(BUTTON, 6, 2, LINE, Vector2(6, 6)))
	t.set_stylebox("hover", "PopupMenu", flat(LINE, 4))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("normal", "LineEdit", flat(DEEP, 7, 2))
	t.set_stylebox("focus", "LineEdit", flat(Color(0, 0, 0, 0), 7, 2, BONE))
	t.set_color("font_color", "LineEdit", INK)
	var bar := flat(DEEP, 3)
	bar.content_margin_top = 3
	bar.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", bar)
	for k in ["grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(k, "HSlider", flat(RED, 3))
	var knob := func(c: Color): return _icon(17, func(p): return Color(c, 1.0) if p.length() < 7.6 else Color(0, 0, 0, 0))
	t.set_icon("grabber", "HSlider", knob.call(RED))
	t.set_icon("grabber_highlight", "HSlider", knob.call(RED.lightened(.2)))
	var box := func(on: bool): return _icon(19, func(p):
		if maxf(absf(p.x), absf(p.y)) > 8.5:
			return Color(0, 0, 0, 0)
		if not on:
			return SOFT if maxf(absf(p.x), absf(p.y)) > 7.0 else DEEP
		# the tick: a short line down, a long one up
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(-5, 0), Vector2(-1.5, 4))
		var w := Geometry2D.get_closest_point_to_segment(p, Vector2(-1.5, 4), Vector2(5, -4.5))
		return Color.WHITE if minf(p.distance_to(q), p.distance_to(w)) < 1.3 else RED)
	t.set_icon("checked", "CheckBox", box.call(true))
	t.set_icon("unchecked", "CheckBox", box.call(false))
	for k in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		t.set_stylebox(k, "CheckBox", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "CheckBox", INK)
	var rule := StyleBoxLine.new()
	rule.color = LINE
	t.set_stylebox("separator", "HSeparator", rule)
	t.set_constant("separation", "VBoxContainer", 5)
	t.set_constant("separation", "HBoxContainer", 5)
	t.set_constant("h_separation", "GridContainer", 4)
	t.set_constant("v_separation", "GridContainer", 4)
	t.set_stylebox("scroll", "VScrollBar", flat(DEEP, 3, 0, LINE, Vector2(3, 0)))
	for k in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(k, "VScrollBar", flat(LINE, 3))
	_theme = t
	return t


# ---------------------------------------------------------------- pieces to build panels from

## a panel at the side of the screen that is as tall as what is in it, and scrolls when that is too much
class Side:
	extends PanelContainer
	var body := VBoxContainer.new()
	var foot := VBoxContainer.new()
	var keep := 20.0 ## how much of the screen height stays free
	var _s := ScrollContainer.new()

	func _init(wide: float, right := false) -> void:
		set_anchors_preset(Control.PRESET_TOP_RIGHT if right else Control.PRESET_TOP_LEFT)
		offset_left = -wide - 10.0 if right else 10.0
		offset_right = -10.0 if right else wide + 10.0
		offset_top = 10.0
		var v := VBoxContainer.new()
		add_child(v)
		_s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(_s)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_s.add_child(body)
		v.add_child(foot)

	func _process(_dt: float) -> void:
		if not is_visible_in_tree():
			return
		var room := get_viewport_rect().size.y - keep - 34.0 - foot.get_combined_minimum_size().y
		_s.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, room)
		size.y = 0.0


static func button(t: String, f: Callable, tall := 36.0) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.y = tall
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(f)
	return b


static func big(t: String, f: Callable, c := RED, ink := Color.WHITE) -> Button:
	var b := button(t, f, 46.0)
	b.add_theme_stylebox_override("normal", flat(c))
	b.add_theme_stylebox_override("hover", flat(c.lightened(.1)))
	b.add_theme_stylebox_override("pressed", flat(c.darkened(.15)))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, ink)
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", 18)
	return b


static func text(t := "", c := INK, size := 15) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", size)
	return l


static func head(t: String, size := 24) -> Label:
	var l := text(t, INK, size)
	l.add_theme_font_override("font", gothic())
	return l


static func check(t: String, on: bool, f: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = t
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(f)
	return c


static func side_by_side(l: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	for x in l:
		h.add_child(x)
	return h


## name on the left, value on the right, slider below. words(v) writes the value, live(v) while you drag, done() at the end
static func slider(t: String, r: Array, now: float, words: Callable, live: Callable, done := Callable(), log_ := false) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var a := text(t)
	var b := text(words.call(now), BONE)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_override("font", bold())
	v.add_child(side_by_side([a, b]))
	var s := HSlider.new()
	s.min_value = r[0]
	s.max_value = r[1]
	s.step = r[2]
	s.exp_edit = log_
	s.value = now
	s.custom_minimum_size.y = 24
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false
	s.value_changed.connect(func(x):
		b.text = words.call(x)
		live.call(x))
	if done.is_valid():
		s.drag_ended.connect(func(c):
			if c:
				done.call())
	v.add_child(s)
	return v


## one of several buttons. dots: colours shown in front of the words
static func choice(l: Array, now, f: Callable, dots := {}) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 5)
	h.add_theme_constant_override("v_separation", 5)
	var all: Array[Button] = []
	for x in l:
		var b := button("nothing" if x == "none" else str(x), func(): pass)
		b.toggle_mode = true
		b.set_pressed_no_signal(x == now)
		if dots.has(x) and x != "none":
			var c := Color.hex((dots[x] << 8) | 255)
			b.icon = _icon(12, func(p): return c if p.length() < 5.5 else Color(0, 0, 0, 0))
		all.append(b)
		b.pressed.connect(func():
			for q in all:
				q.set_pressed_no_signal(q == b)
			f.call(x))
		h.add_child(b)
	return h


static func pick(t: String, l: Array, now: int, f: Callable) -> HBoxContainer:
	var o := OptionButton.new()
	for x in l:
		o.add_item(x)
	o.select(now)
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(118, 34)
	o.item_selected.connect(f)
	var a := text(t)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return side_by_side([a, o])


## the box with all the keys at the bottom of the screen. l: [[key, what it does], ...]
static func keys(l: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(PANEL, 10, 0, LINE, Vector2(14, 7)))
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("bold_font", bold())
	r.add_theme_color_override("default_color", INK)
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 14)
	# what belongs together does not break over two lines
	var w := l.map(func(x): return "[b][color=#e3d3ac]%s[/color][/b]\u00a0%s" % [x[0].replace(" ", " "), x[1].replace(" ", " ")])
	r.text = "[center]" + "   ".join(w) + "[/center]"
	p.add_child(r)
	p.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = 306
	p.offset_right = -290
	p.offset_top = -10
	p.offset_bottom = -10
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return p


static func title(l: Label, size := 21) -> Label:
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_left = 306
	l.offset_right = -290
	l.offset_top = 14
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", bold())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", BG)
	l.add_theme_constant_override("outline_size", 7)
	return l
