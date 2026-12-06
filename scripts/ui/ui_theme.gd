class_name UiTheme
extends RefCounted
## The 2D game's colours (dockflow/ui/theme.py) as a Godot Theme, and small helpers the screens
## share to build labels, panels and buttons in code.

const BG := Color8(24, 28, 36)
const PANEL := Color8(34, 40, 52)
const PANEL_LIGHT := Color8(48, 56, 72)
const TEXT := Color8(232, 236, 242)
const TEXT_DIM := Color8(150, 160, 175)
const TEXT_DARK := Color8(30, 34, 42)
const ACCENT := Color8(255, 196, 61)
const GOOD := Color8(96, 200, 120)
const BAD := Color8(235, 96, 90)
const HIGHLIGHT := Color8(255, 230, 120)

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 16
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", panel_style(PANEL, 0.9))
	t.set_stylebox("panel", "Panel", panel_style(PANEL, 0.9))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var colour := PANEL_LIGHT
		match state:
			"hover": colour = PANEL_LIGHT.lightened(0.15)
			"pressed": colour = ACCENT.darkened(0.3)
			"disabled": colour = PANEL.lightened(0.05)
		var box := panel_style(colour, 1.0, 8)
		box.set_content_margin_all(8)
		if state == "focus":
			box = panel_style(Color(0, 0, 0, 0), 1.0, 8)
			box.border_color = ACCENT
			box.set_border_width_all(2)
		t.set_stylebox(state, "Button", box)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", HIGHLIGHT)
	t.set_color("font_pressed_color", "Button", TEXT)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", TEXT_DIM)
	var field := panel_style(BG, 1.0, 6)
	field.set_content_margin_all(8)
	field.border_color = ACCENT
	field.set_border_width_all(1)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field)
	t.set_color("font_color", "LineEdit", TEXT)
	_theme = t
	return t


static func panel_style(colour: Color, alpha := 0.9, radius := 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(colour, alpha)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(12)
	return box


static func label(text: String, size := 16, colour := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if bold:
		l.add_theme_constant_override("outline_size", 1)
		l.add_theme_color_override("font_outline_color", colour)
	return l


static func button(text: String, action: Callable, size := 18, min_width := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(min_width, 0)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(Sounds.click)
	b.pressed.connect(action)
	return b


## A panel that fills its anchors' area, with a margin container inside; returns the inside box.
static func framed(parent: Control, colour := PANEL, border := Color(0, 0, 0, 0)) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := panel_style(colour, 0.94)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


## The shift clock: 0 s is the shift's start hour (06:00 unless the late shift).
static func clock(seconds: int, start_hour := 6) -> String:
	var minutes := start_hour * 60 + seconds / 60
	return "%02d:%02d" % [(minutes / 60) % 24, minutes % 60]


## A countdown or wait as mm:ss.
static func countdown(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	return "%02d:%02d" % [seconds / 60, seconds % 60]
