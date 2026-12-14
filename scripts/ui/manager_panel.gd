class_name ManagerPanel
extends Control
## The shift manager: half way through the shift they walk in with a tablet, study the shift's numbers
## and suggest a forklift protocol (Protocol.advice), which is right Protocol.ADVICE_PCT % of the time.
## Drawn in code and animated in real time: blinking, reading, tapping the tablet, then talking.
## Use it (Y) switches the forklifts to it; No thanks (N) sends the manager away.

signal answered(use_it: bool)

const SIZE := Vector2(540, 214)
const WALK_S := 0.9
const STUDY_S := 4.5
const LETTERS_PER_S := 45.0
const STAY_S := 45.0  ## then they leave by themselves

var _t := -1.0  ## seconds since they came in; -1 while away
var _leaving := 0.0
var _woman := false
var _text := ""
var _bars: Array[float] = []
var _buttons: HBoxContainer


func _ready() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	_buttons.position = Vector2(206, 160)
	add_child(_buttons)
	_buttons.add_child(UiTheme.button("Use it   Y", func() -> void: answer(true), 15, 110))
	_buttons.add_child(UiTheme.button("No thanks   N", func() -> void: answer(false), 15, 130))


## Comes in with a suggestion. can_answer: false in a replay, where the player only watches.
func present(sim: Simulation, can_answer := true) -> void:
	var rule := sim.protocol.advice
	_woman = sim.config.protocol_seed % 2 == 0
	_text = "%d pallets on time, %d missed, %d on the floor... I would go with \"%s\" (%s)." % [
		sim.kpi.loaded, sim.kpi.missed, sim.staging.size(), rule, DispatchRules.TITLES[rule]]
	_bars.clear()
	for value: int in [sim.kpi.loaded, sim.kpi.unloaded, sim.kpi.missed * 4, sim.staging.size() * 4, sim.yard.size() * 20, sim.credits]:
		_bars.append(clampf(value / maxf(sim.kpi.unloaded, 60.0), 0.12, 1.0))
	_t = 0.0
	_leaving = 0.0
	_buttons.set_meta("wanted", can_answer)
	_buttons.visible = false
	visible = true


func is_asking() -> bool:
	return visible and _leaving <= 0.0 and _buttons.visible


func answer(use_it: bool) -> void:
	if not is_asking():
		return
	answered.emit(use_it)
	leave()


func leave() -> void:
	_buttons.visible = false
	_leaving = 0.001


func dismiss() -> void:
	visible = false
	_t = -1.0


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _leaving > 0.0:
		_leaving += delta
		if _leaving > WALK_S:
			dismiss()
			return
	elif _t > WALK_S + STUDY_S + STAY_S:
		leave()
	elif _talking_s() > _text.length() / LETTERS_PER_S:
		_buttons.visible = _buttons.get_meta("wanted", true)
	queue_redraw()


func _talking_s() -> float:
	return _t - WALK_S - STUDY_S


func _draw() -> void:
	var font := get_theme_default_font()
	var walk := clampf(_t / WALK_S, 0.0, 1.0)
	if _leaving > 0.0:
		walk = 1.0 - clampf(_leaving / WALK_S, 0.0, 1.0)
	var talking := _talking_s() > 0.0 and _talking_s() < _text.length() / LETTERS_PER_S
	var studying := _t > WALK_S and _talking_s() <= 0.0
	# The card they stand on, and the figure walking in from the left with a bob.
	draw_style_box(_card(UiTheme.PANEL, UiTheme.ACCENT), Rect2(Vector2(0, 14) + Vector2(-30.0 * (1.0 - walk), 0), SIZE - Vector2(0, 14)))
	var bob := absf(sin(_t * 9.0)) * 5.0 if walk < 1.0 else sin(_t * 2.2) * 1.2
	_figure(Vector2(98.0 - 150.0 * (1.0 - smoothstep(0.0, 1.0, walk)), 206.0 - bob), studying, talking)
	if walk < 1.0:
		return
	# What they say: thinking dots, then the words one by one.
	var bubble := Rect2(196, 26, SIZE.x - 208, 126)
	draw_style_box(_card(Color8(246, 244, 236), Color8(200, 196, 184)), bubble)
	draw_colored_polygon([Vector2(198, 70), Vector2(180, 82), Vector2(198, 92)], Color8(246, 244, 236))
	var ink := UiTheme.TEXT_DARK
	draw_string(font, bubble.position + Vector2(14, 24), "Shift manager", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color8(150, 96, 20))
	if studying:
		var dots := ".".repeat(1 + int(_t * 2.5) % 3)
		draw_string(font, bubble.position + Vector2(14, 50), "Let me look at the numbers" + dots, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
		for i in _bars.size():  # the numbers they read, growing one after the other
			var h := 44.0 * _bars[i] * clampf((_t - WALK_S - i * 0.45) * 2.0, 0.0, 1.0)
			var lit := int((_t - WALK_S) * 2.2) % _bars.size() == i
			draw_rect(Rect2(bubble.position.x + 18 + i * 44, bubble.end.y - 14 - h, 30, h), UiTheme.ACCENT if lit else Color8(96, 140, 190))
		draw_line(Vector2(bubble.position.x + 12, bubble.end.y - 13), Vector2(bubble.position.x + 284, bubble.end.y - 13), ink, 1.5)
		return
	var said := _text.left(int(_talking_s() * LETTERS_PER_S))
	draw_multiline_string(font, bubble.position + Vector2(14, 48), said, HORIZONTAL_ALIGNMENT_LEFT, bubble.size.x - 28, 17, 3, ink)
	if not talking:
		draw_string(font, bubble.position + Vector2(14, bubble.size.y - 10), "Only a hunch: right about %d times in 10." % (Protocol.ADVICE_PCT / 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color8(110, 110, 110))


func _card(fill: Color, border: Color) -> StyleBoxFlat:
	var box := UiTheme.panel_style(fill, 1.0, 12)
	box.border_color = border
	box.set_border_width_all(2)
	return box


## The manager from the hips up; `at` is the middle of the lower edge.
func _figure(at: Vector2, studying: bool, talking: bool) -> void:
	var skin := Color8(232, 184, 148) if _woman else Color8(150, 104, 74)
	var hair := Color8(96, 52, 30) if _woman else Color8(34, 28, 26)
	var shirt := Color8(60, 92, 140)
	var vest := Color8(255, 130, 30)
	var tape := Color8(236, 240, 190)
	var head := at + Vector2(sin(_t * 1.3) * 2.0 + (4.0 if studying else 0.0), -122.0 + (4.0 if studying else 0.0))
	if _woman:  # long hair behind the shoulders
		draw_circle(head + Vector2(0, 8), 31.0, hair)
		draw_rect(Rect2(head + Vector2(-31, 6), Vector2(62, 34)), hair)
	# Body: shirt, vest with reflective tape.
	draw_colored_polygon([at + Vector2(-46, 0), at + Vector2(-50, -62), at + Vector2(-34, -82), at + Vector2(34, -82), at + Vector2(50, -62), at + Vector2(46, 0)], shirt)
	draw_colored_polygon([at + Vector2(-36, 0), at + Vector2(-38, -78), at + Vector2(-14, -82), at + Vector2(0, -56), at + Vector2(14, -82), at + Vector2(38, -78), at + Vector2(36, 0)], vest)
	draw_rect(Rect2(at + Vector2(-37, -34), Vector2(74, 8)), tape)
	for x: float in [-28.0, 20.0]:
		draw_rect(Rect2(at + Vector2(x, -79), Vector2(8, 79)), tape)
	draw_rect(Rect2(head + Vector2(-9, 20), Vector2(18, 22)), skin.darkened(0.12))
	# Head, ears, hard hat.
	draw_circle(head + Vector2(-27, 4), 6.0, skin)
	draw_circle(head + Vector2(27, 4), 6.0, skin)
	draw_circle(head, 27.0, skin)
	draw_circle(head + Vector2(0, 5), 25.0, skin)
	draw_arc(head + Vector2(0, -8), 14.0, PI, TAU, 24, UiTheme.ACCENT, 30.0)
	draw_rect(Rect2(head + Vector2(-36, -11), Vector2(72, 6)), UiTheme.ACCENT.darkened(0.12))
	# Eyes: they follow the numbers while studying, and blink.
	var look := Vector2(-3.0 + 5.0 * absf(sin(_t * 1.8)), 3.5) if studying else Vector2(1.5, 0.0)
	var blink := fmod(_t, 2.9) > 2.76
	for x: float in [-10.0, 10.0]:
		var eye := head + Vector2(x, 3)
		if blink:
			draw_line(eye - Vector2(5, 0), eye + Vector2(5, 0), UiTheme.TEXT_DARK, 2.0)
			continue
		draw_circle(eye, 5.4, Color.WHITE)
		draw_circle(eye + look * 0.6, 2.7, UiTheme.TEXT_DARK)
		var raise := 2.0 if talking and fmod(_t, 1.6) < 0.5 else 0.0
		draw_line(eye + Vector2(-6, -9 - raise), eye + Vector2(6, -9 - raise - (x * 0.1 if studying else 0.0)), hair, 2.5)
	draw_line(head + Vector2(1, 6), head + Vector2(3, 12), skin.darkened(0.25), 2.0)
	if not _woman:
		draw_line(head + Vector2(-9, 15), head + Vector2(9, 15), hair, 4.0)
	var open := absf(sin(_t * 13.0)) * 5.0 if talking else 0.0
	if open > 1.0:
		draw_rect(Rect2(head + Vector2(-5, 18), Vector2(10, open)), Color8(110, 30, 34))
	else:
		draw_arc(head + Vector2(0, 14), 7.0, 0.35, PI - 0.35, 10, Color8(150, 60, 54), 2.2)
	# The tablet in one hand, the other tapping it (or waving along while they talk).
	var pad := at + Vector2(-8, -50 if studying else -36)
	draw_line(at + Vector2(-44, -58), pad + Vector2(-26, 22), shirt.darkened(0.15), 15.0)
	draw_style_box(UiTheme.panel_style(Color8(30, 34, 42), 1.0, 5), Rect2(pad - Vector2(30, 0), Vector2(60, 42)))
	draw_rect(Rect2(pad - Vector2(26, -4), Vector2(52, 34)), Color8(190, 224, 246))
	for i in _bars.size():
		var h := 26.0 * _bars[i]
		draw_rect(Rect2(pad.x - 23 + i * 8, pad.y + 35 - h, 6, h), Color8(40, 110, 190))
	draw_circle(pad + Vector2(-28, 26), 7.0, skin)
	var hand := pad + Vector2(12 + 8 * sin(_t * 2.6), 20 + 6 * absf(sin(_t * 7.0))) if studying else at + Vector2(62, -70 + 9 * sin(_t * 5.0)) if talking else at + Vector2(42, -22)
	draw_line(at + Vector2(44, -60), hand + Vector2(4, 4), shirt.darkened(0.08), 15.0)
	draw_circle(hand, 8.0, skin)
