class_name ManagerPanel
extends Control
## The shift manager: half way through the shift they walk in with a tablet, study the shift's numbers
## and suggest a forklift protocol (Protocol.advice), which is right Protocol.ADVICE_PCT % of the time.
## They are the player's shift supervisor model (Worker), filmed on a stage of their own.
## Use it (Y) switches the forklifts to it; No thanks (N) sends the manager away.

signal answered(use_it: bool)

const SIZE := Vector2(540, 214)
const STAGE := Vector2(184, 196)  ## the supervisor's part of the card
const WALK_S := 1.1
const OFF_STAGE := -1.35  ## metres left of the middle
const STUDY_S := 4.5
const LETTERS_PER_S := 45.0
const STAY_S := 45.0  ## then they leave by themselves

var _t := -1.0  ## seconds since they came in; -1 while away
var _leaving := 0.0
var _text := ""
var _bars: Array[float] = []
var _buttons: HBoxContainer
var _stage: SubViewport
var _person: Worker


func _ready() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_make_stage()
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	_buttons.position = Vector2(206, 160)
	add_child(_buttons)
	_buttons.add_child(UiTheme.button("Use it   Y", func() -> void: answer(true), 15, 110))
	_buttons.add_child(UiTheme.button("No thanks   N", func() -> void: answer(false), 15, 130))


## Comes in with a suggestion. can_answer: false in a replay, where the player only watches.
func present(sim: Simulation, can_answer := true) -> void:
	var rule := sim.protocol.advice
	_text = "%d pallets on time, %d missed, %d on the floor... I would go with \"%s\" (%s)." % [
		sim.kpi.loaded, sim.kpi.missed, sim.staging.size(), rule, DispatchRules.TITLES[rule]]
	_bars.clear()
	for value: int in [sim.kpi.loaded, sim.kpi.unloaded, sim.kpi.missed * 4, sim.staging.size() * 4, sim.yard.size() * 20, sim.credits]:
		_bars.append(clampf(value / maxf(sim.kpi.unloaded, 60.0), 0.12, 1.0))
	_t = 0.0
	_leaving = 0.0
	_buttons.set_meta("wanted", can_answer)
	_buttons.visible = false
	_person.position.x = OFF_STAGE
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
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
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED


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
	var walk := 1.0 - clampf(_leaving / WALK_S, 0.0, 1.0) if _leaving > 0.0 else clampf(_t / WALK_S, 0.0, 1.0)
	_person.position.x = OFF_STAGE * (1.0 - walk)
	if walk < 1.0:
		_person.pose = Worker.Pose.NONE
	elif _talking_s() <= 0.0:
		_person.pose = Worker.Pose.READ
	else:
		_person.pose = Worker.Pose.TALK if _talking_s() < _text.length() / LETTERS_PER_S else Worker.Pose.READ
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
	draw_style_box(_card(UiTheme.PANEL, UiTheme.ACCENT), Rect2(Vector2(0, 14) + Vector2(-30.0 * (1.0 - walk), 0), SIZE - Vector2(0, 14)))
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


# ------------------------------------------------------------------ the supervisor


## A little stage of its own: the supervisor's model, two lights and a camera that frames them from the knees up.
func _make_stage() -> void:
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	_stage.size = Vector2i(STAGE * 2.0)
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.3
	_stage.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.5, 4.0), Vector3(0, 1.2, 0))
	for light: Array in [[Vector3(-35, 35, 0), 1.0], [Vector3(-15, -60, 0), 0.35]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		_stage.add_child(sun)
	var around := WorldEnvironment.new()
	around.environment = Environment.new()
	around.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	around.environment.ambient_light_color = Color8(220, 228, 240)
	around.environment.ambient_light_energy = 0.55
	_stage.add_child(around)
	_person = Worker.make(Worker.SUPERVISOR)
	_person.give_tablet()
	_person.rest_yaw = 0.25  # a little towards what they say
	_stage.add_child(_person)
	var picture := TextureRect.new()
	picture.texture = _stage.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.size = STAGE
	picture.position = Vector2(4, SIZE.y - STAGE.y - 2)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
