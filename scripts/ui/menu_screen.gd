class_name MenuScreen
extends Control
## The 2D game's main menu (dockflow/ui/states/menu.py), over the live 3D scene: difficulty, door
## control, forklift rule and random events, then Start shift (Enter), High scores (H),
## Settings (S), Tutorial (T) and Quit (Esc). Up/Down choose a row, Left/Right change it.
## The high-score and settings pages open in the same panel; so do the campaign week (W, Campaign)
## and the recorded shifts to watch again (V, Replays).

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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_panel = UiTheme.framed(self, UiTheme.BG, UiTheme.ACCENT)
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a = 0.84
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(660, 0)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	_panel.add_child(_body)
	show_page("main")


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
	_recentre.call_deferred()


## Fits the panel to its page and centres it on the screen.
func _recentre() -> void:
	_panel.reset_size()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _main_page() -> void:
	_title("DockFlow 3D", 64)
	_centred("Cross-docking terminal simulator", 22, UiTheme.TEXT_DIM)
	_centred("Up/Down choose a row, Left/Right change it", 15, UiTheme.TEXT_DIM)
	_selector("Difficulty", DIFFICULTIES, _choices[0], func(i: int) -> void: _choices[0] = i)
	_selector("Door control", DOORS, _choices[1], func(i: int) -> void: _choices[1] = i)
	_selector("Forklift rule", RULES, _choices[2], func(i: int) -> void: _choices[2] = i)
	_selector("Random events", EVENTS, _choices[3], func(i: int) -> void: _choices[3] = i)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(grid)
	for b: Array in [["Start shift", "Enter", _start], ["High scores", "H", func() -> void: show_page("scores")],
			["Campaign", "W", func() -> void: show_page("campaign")], ["Replays", "V", func() -> void: show_page("replays")],
			["Settings", "S", func() -> void: show_page("settings")], ["Tutorial", "T", _tutorial],
			["Quit", "Esc", func() -> void: quit_pressed.emit()]]:
		var button := UiTheme.button("%s   %s" % [b[0], b[1]], b[2], 19, 196)
		button.custom_minimum_size.y = 48
		grid.add_child(button)
	var best: Variant = scores.best() if scores else null
	if best != null:
		_centred("Best score: %.0f" % best, 20, UiTheme.TEXT_DIM)
	else:
		_centred("New here? Press T for the tutorial", 20, UiTheme.HIGHLIGHT)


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
	panel.add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL, 1.0, 8))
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
	var style := UiTheme.panel_style(UiTheme.PANEL_LIGHT if focused else UiTheme.PANEL, 1.0, 8)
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
