class_name MenuScreen
extends Control
## The main menu, over the live 3D town (the demo shift plays on behind it, the camera circling).
## On the left, over a navy fade, the DockFlow logo (assets/ui/logo.png) and the menu: Start shift
## (Enter), Campaign (W), Tutorial (T), Replays (V), High scores (H), Settings (S), Quit (Esc). On the
## right a card: the shift setup of the 2D game's menu (difficulty, door control, forklift rule,
## random events; Up/Down choose a row, Left/Right change it), or the page picked on the left.

signal start_pressed(options: Dictionary)
signal tutorial_pressed(options: Dictionary)
signal quit_pressed
signal settings_saved
signal campaign_pressed(options: Dictionary)  ## play the campaign's next day (with the menu's choices)
signal replay_pressed(path: String)

const DIFFICULTIES := ["easy", "normal", "rush_hour"]
const DOORS := ["manual", "fcfs", "greedy", "hungarian"]
const RULES := ["fifo", "edd", "nearest", "weighted"]
const EVENTS := ["on", "off"]
const VOLUMES := ["0 %", "10 %", "20 %", "30 %", "40 %", "50 %", "60 %", "70 %", "80 %", "90 %", "100 %"]
const LOGO := "res://assets/ui/logo.png"
const SIDE_WIDTH := 520.0  ## the logo and menu column, in UI pixels
const NAVY := Color8(6, 30, 72)
const NAVY_DEEP := Color8(2, 18, 46)
const BLUE := Color8(36, 96, 200)

var settings: GameSettings
var scores: HighScores
var campaign: Campaign
var page := "main"
var _choices := [1, 0, 0, 0]  ## difficulty, door, rule, events
var _focus := 0
var _rows: Array[Dictionary] = []  ## the selectors on the page shown: {name, values, index, label, panel}
var _panel: PanelContainer
var _body: VBoxContainer
var _name_edit: LineEdit
var _nav := {}  ## page -> its button in the menu column


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_build_side()
	_panel = PanelContainer.new()
	var card := UiTheme.panel_style(NAVY_DEEP, 0.86, 16)
	card.border_color = Color(UiTheme.ACCENT, 0.9)
	card.set_border_width_all(2)
	card.set_content_margin_all(18)
	card.shadow_color = Color(0, 0, 0, 0.45)
	card.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", card)
	add_child(_panel)
	_panel.theme = _card_theme()
	_panel.custom_minimum_size = Vector2(460, 0)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	_panel.add_child(_body)
	show_page("main")


## The left column: a navy fade from the screen edge, the logo, and the menu buttons.
func _build_side() -> void:
	var fade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(NAVY_DEEP, 0.96))
	gradient.set_color(1, Color(NAVY_DEEP, 0.0))
	gradient.add_point(0.7, Color(NAVY, 0.82))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	fade.texture = texture
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.anchor_bottom = 1.0
	fade.offset_right = SIDE_WIDTH + 140.0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	var column := VBoxContainer.new()
	column.anchor_bottom = 1.0
	column.offset_left = 14.0
	column.offset_right = SIDE_WIDTH
	column.offset_top = 6.0
	column.offset_bottom = -16.0
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	var logo := TextureRect.new()
	logo.texture = load(LOGO)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(SIDE_WIDTH - 14.0, (SIDE_WIDTH - 14.0) * 577.0 / 960.0)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(logo)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 7)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(buttons)
	for b: Array in [["main", "Start shift", "Enter", _start], ["campaign", "Campaign", "W", func() -> void: show_page("campaign")],
			["tutorial", "Tutorial", "T", _tutorial], ["replays", "Replays", "V", func() -> void: show_page("replays")],
			["scores", "High scores", "H", func() -> void: show_page("scores")],
			["settings", "Settings", "S", func() -> void: show_page("settings")], ["quit", "Quit", "Esc", func() -> void: quit_pressed.emit()]]:
		var button := _menu_button(b[1], b[2], b[3], b[0] == "main")
		buttons.add_child(button)
		_nav[b[0]] = button


## The game's theme with navy buttons rimmed in blue (yellow on hover), for the card's pages.
func _card_theme() -> Theme:
	var t := UiTheme.get_theme().duplicate() as Theme
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill := Color(NAVY, 0.95)
		var rim := BLUE
		match state:
			"hover":
				fill = NAVY.lightened(0.12)
				rim = UiTheme.ACCENT
			"pressed":
				fill = NAVY.darkened(0.2)
			"disabled":
				rim = Color(BLUE, 0.3)
		var box := UiTheme.panel_style(fill, fill.a, 8)
		box.border_color = rim
		box.set_border_width_all(2)
		box.set_content_margin_all(8)
		t.set_stylebox(state, "Button", box)
	t.set_color("font_hover_color", "Button", UiTheme.ACCENT)
	return t


## A wide menu button: its name on the left and its key on the right, navy with a blue rim, or
## yellow for the main one (Start shift); a yellow rim marks the page shown.
func _menu_button(text: String, key: String, action: Callable, primary: bool) -> Button:
	var button := Button.new()
	button.text = "   " + text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(340, 50 if primary else 40)
	button.add_theme_font_size_override("font_size", 24 if primary else 19)
	var ink := NAVY_DEEP if primary else UiTheme.TEXT
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink if primary or state == "font_color" else UiTheme.ACCENT)
	button.add_theme_constant_override("outline_size", 1)
	button.add_theme_color_override("font_outline_color", ink)
	_style_button(button, primary, false)
	button.pressed.connect(Sounds.click)
	button.pressed.connect(action)
	var hint := UiTheme.label(key, 15, Color(NAVY_DEEP, 0.75) if primary else UiTheme.TEXT_DIM)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	hint.offset_left = -70.0
	hint.offset_right = -14.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(hint)
	button.set_meta("primary", primary)
	return button


func _style_button(button: Button, primary: bool, active: bool) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var fill := UiTheme.ACCENT if primary else Color(NAVY, 0.9)
		var rim := Color8(255, 236, 150) if primary else BLUE
		match state:
			"hover":
				fill = fill.lightened(0.12)
				rim = UiTheme.ACCENT if not primary else Color.WHITE
			"pressed":
				fill = fill.darkened(0.15)
		if active and not primary:
			rim = UiTheme.ACCENT
			fill = Color(NAVY.lightened(0.12), 0.95)
		var box := UiTheme.panel_style(fill, fill.a, 10)
		box.border_color = rim if state != "focus" else Color(0, 0, 0, 0)
		box.set_border_width_all(2 if state != "focus" else 0)
		box.border_width_bottom = 4 if state != "pressed" and state != "focus" else 2
		box.set_content_margin_all(6)
		if state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
		button.add_theme_stylebox_override(state, box)


## The menu's choices as shift options.
func choices() -> Dictionary:
	return {
		"difficulty": DIFFICULTIES[_choices[0]], "door": DOORS[_choices[1]], "rule": RULES[_choices[2]],
		"events": EVENTS[_choices[3]] == "on",
	}


func show_page(which: String) -> void:
	if page == "settings" and which != "settings":
		_save_settings()
	page = which
	for child in _body.get_children():
		_body.remove_child(child)  # at once, so the panel fits the new page only
		child.queue_free()
	_rows.clear()
	_focus = 0
	_name_edit = null
	match which:
		"main": _main_page()
		"scores": _scores_page()
		"settings": _settings_page()
		"campaign": _campaign_page()
		"replays": _replays_page()
	for key: String in _nav:
		_style_button(_nav[key], _nav[key].get_meta("primary"), key == which)
	_recentre.call_deferred()


## Fits the card to its page: the shift setup low on the right, so the town shows above it; the
## other pages centred in the space right of the menu column.
func _recentre() -> void:
	_panel.reset_size()
	if page == "main":
		_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	else:
		_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 28)


func _main_page() -> void:
	var head := HBoxContainer.new()
	_body.add_child(head)
	var title := UiTheme.label("Shift setup", 28, UiTheme.ACCENT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var best: Variant = scores.best() if scores else null
	head.add_child(UiTheme.label("Best %.0f" % best if best != null else "New here? Press T", 17,
		UiTheme.TEXT_DIM if best != null else UiTheme.HIGHLIGHT))
	_selector("Difficulty", DIFFICULTIES, _choices[0], func(i: int) -> void: _choices[0] = i)
	_selector("Door control", DOORS, _choices[1], func(i: int) -> void: _choices[1] = i)
	_selector("Forklift rule", RULES, _choices[2], func(i: int) -> void: _choices[2] = i)
	_selector("Random events", EVENTS, _choices[3], func(i: int) -> void: _choices[3] = i)
	_centred("Up/Down choose  |  Left/Right change  |  Enter start", 14, UiTheme.TEXT_DIM)


func _scores_page() -> void:
	_title("High scores", 44)
	_body.add_child(ResultsScreen.score_table(scores, -1))
	_back_button()


func _campaign_page() -> void:
	_title("Campaign: week %d" % campaign.week, 44)
	_centred("Five shifts. Credits and market upgrades carry over; a day needs a star to move on.", 15, UiTheme.TEXT_DIM)
	for line in campaign.day_lines():
		var label := _centred(line, 20, UiTheme.HIGHLIGHT if line.begins_with(">") else UiTheme.TEXT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if campaign.day > 0 and not campaign.finished:
		var bought := []
		for key in campaign.upgrades:
			bought.append("%s x%d" % [key, campaign.upgrades[key]])
		_centred("Brought along: %d credits%s" % [maxi(campaign.credits, 0), ("  |  " + ", ".join(bought)) if not bought.is_empty() else ""], 16, UiTheme.ACCENT)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	_body.add_child(buttons)
	if campaign.finished:
		_centred("Week done! Score %.0f  (best week %.0f)" % [campaign.week_score, campaign.best_week], 24, UiTheme.GOOD, true)
		buttons.add_child(UiTheme.button("Next week   N", _new_week, 18, 200))
	else:
		buttons.add_child(UiTheme.button("Play %s   Enter" % Campaign.DAYS[campaign.day].name, _play_day, 18, 240))
		if campaign.day > 0:
			buttons.add_child(UiTheme.button("Start over   N", _new_week, 18, 200))
	buttons.add_child(UiTheme.button("Back   Esc", func() -> void: show_page("main"), 18, 140))


func _replays_page() -> void:
	_title("Replays", 44)
	var found := Replays.list()
	if found.is_empty():
		_centred("No replays yet: every finished shift is recorded.", 18, UiTheme.TEXT_DIM)
	for i in mini(found.size(), 9):
		var data: Dictionary = found[i]
		var path: String = data.path
		var button := UiTheme.button("%d   %s" % [i + 1, Replays.describe(data)], func() -> void: replay_pressed.emit(path), 16, 600)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_body.add_child(button)
	_centred("1 - 9 watch  |  in a replay: 1 2 3 speed, J last alert, click a forklift to follow it", 14, UiTheme.TEXT_DIM)
	_back_button()


func _play_day() -> void:
	campaign_pressed.emit(choices())


func _new_week() -> void:
	campaign.new_week()
	campaign.save()
	show_page("campaign")


func _settings_page() -> void:
	_title("Settings", 44)
	_selector("Sound", ["on", "off"], 0 if settings.sound_enabled else 1, func(i: int) -> void: settings.sound_enabled = i == 0)
	_selector("Volume", VOLUMES, roundi(settings.volume * 10.0), func(i: int) -> void: settings.volume = i / 10.0)
	_selector("Music", VOLUMES, roundi(settings.music_volume * 10.0), func(i: int) -> void: settings.music_volume = i / 10.0)
	_selector("Effects", VOLUMES, roundi(settings.sfx_volume * 10.0), func(i: int) -> void: settings.sfx_volume = i / 10.0)
	var speeds: Array = GameSettings.SPEEDS.map(func(v: int) -> String: return "%dx" % v)
	_selector("Start speed", speeds, GameSettings.SPEEDS.find(settings.speed), func(i: int) -> void: settings.speed = GameSettings.SPEEDS[i])
	var row := _row_panel()
	var box := HBoxContainer.new()
	row.add_child(box)
	var label := UiTheme.label("Player name", 20)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(label)
	_name_edit = LineEdit.new()
	_name_edit.text = settings.player_name
	_name_edit.max_length = GameSettings.NAME_LENGTH
	_name_edit.custom_minimum_size = Vector2(220, 0)
	_name_edit.add_theme_font_size_override("font_size", 20)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _name_edit.release_focus())
	box.add_child(_name_edit)
	_centred("Up/Down choose  |  Left/Right change  |  type the name  |  Esc save and back", 15, UiTheme.TEXT_DIM)
	_back_button("Save and back   Esc")


func _save_settings() -> void:
	if _name_edit:
		settings.player_name = _name_edit.text
	settings.save()
	settings_saved.emit()


func _start() -> void:
	start_pressed.emit(choices())


func _tutorial() -> void:
	tutorial_pressed.emit(choices())


# ------------------------------------------------------------------ parts


func _title(text: String, size: int) -> void:
	_centred(text, size, UiTheme.ACCENT, true)


func _centred(text: String, size: int, colour: Color, bold := false) -> Label:
	var label := UiTheme.label(text, size, colour, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(label)
	return label


func _row_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_style(NAVY, 0.9, 8))
	_body.add_child(panel)
	return panel


## A row with a name and a value changed with < and > (or Left/Right when it has the focus).
func _selector(title: String, values: Array, index: int, changed: Callable) -> void:
	var panel := _row_panel()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var name_label := UiTheme.label(title, 20)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(name_label)
	var row := {"values": values, "index": clampi(index, 0, values.size() - 1), "changed": changed, "panel": panel}
	var number := _rows.size()
	box.add_child(UiTheme.button(" < ", func() -> void: _step(number, -1), 18))
	var value := UiTheme.label("", 20, UiTheme.ACCENT, true)
	value.custom_minimum_size = Vector2(160, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(value)
	box.add_child(UiTheme.button(" > ", func() -> void: _step(number, 1), 18))
	row.label = value
	_rows.append(row)
	_show_row(number)


func _step(number: int, by: int) -> void:
	var row: Dictionary = _rows[number]
	row.index = posmod(row.index + by, row.values.size())
	row.changed.call(row.index)
	_focus = number
	for i in _rows.size():
		_show_row(i)


func _show_row(number: int) -> void:
	var row: Dictionary = _rows[number]
	row.label.text = str(row.values[row.index])
	var focused := number == _focus
	var style := UiTheme.panel_style(NAVY.lightened(0.14) if focused else NAVY, 0.92, 8)
	style.border_color = Color(BLUE, 0.6)
	style.set_border_width_all(1)
	if focused:
		style.border_color = UiTheme.ACCENT
		style.set_border_width_all(2)
	style.set_content_margin_all(8)
	(row.panel as PanelContainer).add_theme_stylebox_override("panel", style)


func _back_button(text := "Back   Esc") -> void:
	var button := UiTheme.button(text, func() -> void: show_page("main"), 18, 220)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(button)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed:
		return
	var key: Key = event.keycode
	if _name_edit and _name_edit.has_focus():
		if key == KEY_ESCAPE:
			_name_edit.release_focus()
			get_viewport().set_input_as_handled()
		return
	var handled := true
	if key == KEY_UP and not _rows.is_empty():
		_focus = posmod(_focus - 1, _rows.size())
		for i in _rows.size():
			_show_row(i)
	elif key == KEY_DOWN and not _rows.is_empty():
		_focus = posmod(_focus + 1, _rows.size())
		for i in _rows.size():
			_show_row(i)
	elif (key == KEY_LEFT or key == KEY_RIGHT) and not _rows.is_empty():
		_step(_focus, -1 if key == KEY_LEFT else 1)
	elif page == "main":
		match key:
			KEY_ENTER, KEY_KP_ENTER: _start()
			KEY_H: show_page("scores")
			KEY_S: show_page("settings")
			KEY_W: show_page("campaign")
			KEY_V: show_page("replays")
			KEY_T: _tutorial()
			KEY_ESCAPE: quit_pressed.emit()
			_: handled = false
	elif page == "campaign" and (key == KEY_ENTER or key == KEY_KP_ENTER) and not campaign.finished:
		_play_day()
	elif page == "campaign" and key == KEY_N:
		_new_week()
	elif page == "replays" and key >= KEY_1 and key <= KEY_9:
		var found := Replays.list()
		if key - KEY_1 < found.size():
			replay_pressed.emit(found[key - KEY_1].path)
	elif key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_KP_ENTER:
		show_page("main")
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
