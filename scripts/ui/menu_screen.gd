class_name MenuScreen
extends Control
## The main menu, over the live 3D town (the demo shift plays on behind it, the camera circling).
## On the left, over a navy fade, the DockFlow logo (assets/ui/logo.png) and the menu: Start shift
## (Enter), Campaign (W), Customise (C), Tutorial (T), Replays (V), High scores (H), Settings (S), Quit (Esc).
## One click on a menu button opens its page; a double click runs it at once (starts the shift, the campaign's
## next shift, the tutorial, the newest replay, or quits). On the
## right a card: the shift setup of the 2D game's menu (difficulty, door control, forklift rule,
## random events; Up/Down choose a row, Left/Right change it), or the page picked on the left.

signal start_pressed(options: Dictionary)
signal tutorial_pressed(options: Dictionary)
signal quit_pressed
signal settings_saved
signal campaign_pressed(options: Dictionary)  ## play the campaign's next day (with the menu's choices)
signal replay_pressed(path: String)
signal custom_pressed(scenario: Dictionary)  ## play a CustomShift
signal edit_pressed(title: String, data: Dictionary)  ## the editor: a saved terminal, or data as a new one

const DIFFICULTIES := ["easy", "normal", "rush_hour"]
const DOORS := ["manual", "fcfs", "greedy", "hungarian"]
const RULES := ["fifo", "edd", "nearest", "weighted"]
const EVENTS := ["on", "off"]
const PLACES := ["warehouse", "harbour", "rail terminal"]
const VOLUMES := ["0 %", "10 %", "20 %", "30 %", "40 %", "50 %", "60 %", "70 %", "80 %", "90 %", "100 %"]
const LOGO := "res://assets/ui/logo.png"
const SIDE_WIDTH := 520.0  ## the logo and menu column, in UI pixels
const CARD_LEFT := 460.0  ## where the logo and the menu buttons end: the card stays right of this
const CARD_MARGIN := 28.0
const NAVY := Color8(6, 30, 72)
const NAVY_DEEP := Color8(2, 18, 46)
const BLUE := Color8(36, 96, 200)

var settings: GameSettings
var scores: Dictionary  ## place -> HighScores
var _old_scores := false  ## the high-scores page shows the table from before the forklift protocols
var _best: Label
var campaign: Campaign
var page := "main"
static var _choices := [1, 0, 0, 0, 0]  ## kept when the scene is loaded again: difficulty, door, rule, events, place
var _focus := 0
var _rows: Array[Dictionary] = []  ## the selectors on the page shown: {name, values, index, label, panel}
var _panel: PanelContainer
var _body: VBoxContainer
var _name_edit: LineEdit
var _name_note: Label
var _shift := {}  ## the custom shift in the form
var _shift_was := ""  ## and the saved name it had; "" for a new one
var _compact := false  ## the form's rows are small, so that all of them fit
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
	logo.custom_minimum_size = Vector2(SIDE_WIDTH - 14.0, 266.0)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(logo)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 7)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(buttons)
	# page, name, key, and what a double click runs (null: the page is all there is)
	for b: Array in [["main", "Start shift", "Enter", _start], ["campaign", "Campaign", "W", _play_campaign],
			["custom", "Customise", "C", null], ["tutorial", "Tutorial", "T", _tutorial], ["replays", "Replays", "V", _newest_replay],
			["scores", "High scores", "H", null], ["settings", "Settings", "S", null], ["quit", "Quit", "Esc", func() -> void: quit_pressed.emit()]]:
		var button := _menu_button(b[1], b[2], b[0], b[3], b[0] == "main")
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
## yellow for the main one (Start shift); a yellow rim marks the page shown. A click opens which (a page);
## a double click runs action as well, when there is one.
func _menu_button(text: String, key: String, which: String, action: Variant, primary: bool) -> Button:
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
	button.pressed.connect(func() -> void:
		if button.get_meta("ran", false):  # the release of a double click that already ran it
			button.set_meta("ran", false)
		elif page != which:
			show_page(which))
	if action is Callable:
		button.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
				button.set_meta("ran", true)
				(action as Callable).call())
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


## The place in the shift setup: a key of HighScores.PATHS.
func place() -> String:
	return HighScores.PATHS.keys()[_choices[4]]


## ... and its terminal's saved form; {} for the warehouse.
func place_data() -> Dictionary:
	return {"harbour": HarbourLayout.DATA, "rail": RailLayout.RAIL_DATA}.get(place(), {})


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
	_compact = which == "shift"
	_body.add_theme_constant_override("separation", 4 if _compact else 10)
	match which:
		"main": _main_page()
		"scores": _scores_page()
		"settings": _settings_page()
		"campaign": _campaign_page()
		"replays": _replays_page()
		"custom": _custom_page()
		"shift": _shift_page()
		"tutorial": _tutorial_page()
		"quit": _quit_page()
	for key: String in _nav:
		_style_button(_nav[key], _nav[key].get_meta("primary"), key == which or (key == "custom" and which == "shift"))
	_recentre.call_deferred()


## Fits the card to its page: the shift setup low on the right, so the town shows above it; the
## other pages centred in the space right of the menu column.
func _recentre() -> void:
	var room := get_viewport_rect().size.x - CARD_LEFT - CARD_MARGIN
	_panel.custom_minimum_size.x = 460.0 if page == "main" else clampf(room, 460.0, 760.0)
	_panel.update_minimum_size()  # the new width counts at once, not from the next frame
	_panel.reset_size()
	if page == "main":
		_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(CARD_MARGIN))
	else:
		_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, int(CARD_MARGIN))
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # should it still grow, it grows left, never off screen
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN if page == "main" else Control.GROW_DIRECTION_BOTH


func _main_page() -> void:
	var head := HBoxContainer.new()
	_body.add_child(head)
	var title := UiTheme.label("Shift setup", 28, UiTheme.ACCENT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_best = UiTheme.label("", 17)
	head.add_child(_best)
	_show_best()
	_selector("Place", PLACES, _choices[4], func(i: int) -> void:
		_choices[4] = i
		_show_best())
	_selector("Difficulty", DIFFICULTIES, _choices[0], func(i: int) -> void: _choices[0] = i)
	_selector("Door control", DOORS, _choices[1], func(i: int) -> void: _choices[1] = i)
	_selector("Forklift rule", RULES, _choices[2], func(i: int) -> void: _choices[2] = i)
	_selector("Random events", EVENTS, _choices[3], func(i: int) -> void: _choices[3] = i)
	_centred("Up/Down choose  |  Left/Right change  |  Enter start", 14, UiTheme.TEXT_DIM)


## The place's best score in the shift setup's head.
func _show_best() -> void:
	var table := _table()
	var best: Variant = table.best() if table else null
	_best.text = "Best %.0f" % best if best != null else "New here? Press T"
	_best.add_theme_color_override("font_color", UiTheme.TEXT_DIM if best != null else UiTheme.HIGHLIGHT)


## The high scores of the place in the shift setup: each has its own table.
func _table() -> HighScores:
	return scores.get(place())


func _scores_page() -> void:
	_title("High scores: %s" % PLACES[_choices[4]], 36)
	var old: String = HighScores.OLD.get(place(), "")
	var has_old := old != "" and FileAccess.file_exists(old)
	_body.add_child(ResultsScreen.score_table(HighScores.load_from(old) if has_old and _old_scores else _table(), -1))
	_selector("Place", PLACES, _choices[4], func(i: int) -> void:
		_choices[4] = i
		show_page.call_deferred("scores"))
	if has_old:
		_selector("Shifts", ["with protocols", "before protocols"], int(_old_scores), func(i: int) -> void:
			_old_scores = i == 1
			show_page.call_deferred("scores"))
	_back_button()


func _campaign_page() -> void:
	_title("Campaign: round %d  (%s)" % [campaign.week, Campaign.difficulty_for(campaign.week).replace("_", " ").capitalize()], 40)
	_centred("Every level by day, at night and from day into night, in clear sky, rain and snow: %d shifts in a random order." % Campaign.SHIFTS.size(), 15, UiTheme.TEXT_DIM)
	_centred("Each level keeps its credits and market upgrades for its next shift. A shift needs a star to move on.", 15, UiTheme.TEXT_DIM)
	var columns := HBoxContainer.new()
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_theme_constant_override("separation", 28)
	_body.add_child(columns)
	var next_level := -1 if campaign.finished else int(campaign.shift().level)
	for level in Campaign.LEVELS.size():
		var column := VBoxContainer.new()
		columns.add_child(column)
		column.add_child(UiTheme.label(Campaign.LEVELS[level].name, 19, UiTheme.ACCENT if level == next_level else UiTheme.TEXT, true))
		for line in campaign.day_lines(level):
			column.add_child(UiTheme.label(line, 15, UiTheme.HIGHLIGHT if line.begins_with(">") else UiTheme.TEXT))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	if campaign.finished:
		_centred("Round done! Score %.0f  (best round %.0f)" % [campaign.round_score, campaign.best_week], 24, UiTheme.GOOD, true)
		_body.add_child(buttons)
		buttons.add_child(UiTheme.button("Next round   N", _new_week, 18, 200))
	else:
		var w := campaign.wallet(next_level)
		var bought := []
		for key in w.get("upgrades", {}):
			bought.append("%s x%d" % [key, w.upgrades[key]])
		var brought := ("Brought along: %d credits%s" % [w.credits, ("  |  " + ", ".join(bought)) if not bought.is_empty() else ""]) if not w.is_empty() else "The level's first shift this round: starting credits"
		_centred("Next (%d of %d): %s.  %s" % [campaign.day + 1, Campaign.SHIFTS.size(), campaign.shift().title, brought], 16, UiTheme.ACCENT)
		_body.add_child(buttons)
		buttons.add_child(UiTheme.button("Play the next shift   Enter", _play_day, 18, 280))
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


# ------------------------------------------------------------------ the player's shifts and terminals


func _custom_page() -> void:
	_title("Customise", 40)
	var shifts := Library.names(Library.SCENARIOS)
	_heading("Your shifts", "New shift   N", _new_shift)
	var list := _scroll_list(shifts.size(), 4)
	if shifts.is_empty():
		list.add_child(UiTheme.label("None yet. A shift sets the fleet, the trucks, the weather and the goals.", 15, UiTheme.TEXT_DIM))
	for i in shifts.size():
		var title := shifts[i]
		var data := Library.fetch(Library.SCENARIOS, title)
		var wrong := Library.terminal_error(CustomShift.clean(data).terminal)
		var best: Variant = HighScores.load_from(Library.scores_path(title)).best()
		var about := CustomShift.describe(data) + (".  Best %.0f" % best if best != null else "")
		_item(list, title, about if wrong == "" else wrong, wrong != "", [
			["Play   %d" % (i + 1) if i < 9 else "Play", _play_shift.bind(title)], ["Edit", _edit_shift.bind(title)],
			["Delete", _confirm_delete.bind(Library.SCENARIOS, title)]])
	var terminals := Library.names(Library.LAYOUTS)
	_heading("Your terminals", "New terminal   T", _new_terminal)
	list = _scroll_list(terminals.size() + 1, 4)
	_item(list, Library.STANDARD, "The game's own hall: 30 x 32 m, 4 IN doors, 4 exits", false, [["Copy", _copy_terminal.bind("")]])
	for title in terminals:
		var layout := TerminalLayout.from_dict(Library.fetch(Library.LAYOUTS, title))
		var about := "Unreadable file"
		var fine := false
		if layout != null:
			fine = layout.problems().is_empty()
			about = "%d x %d m, %d IN doors, %d exits, %d staging" % [layout.width * 2, layout.height * 2, layout.inbound_doors.size(),
				layout.outbound_doors.size(), layout.staging_cells.size()]
		_item(list, title, about if fine else about + ". Not finished", not fine, [["Edit", _edit_terminal.bind(title)], ["Copy", _copy_terminal.bind(title)],
			["Delete", _confirm_delete.bind(Library.LAYOUTS, title)]])
	_back_button()


func _heading(text: String, action_text: String, action: Callable) -> void:
	var row := HBoxContainer.new()
	_body.add_child(row)
	var label := UiTheme.label(text, 22, UiTheme.HIGHLIGHT, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiTheme.button(action_text, action, 16))


## A list that shows up to `shown` items and scrolls beyond them.
func _scroll_list(count: int, shown: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(660, 30.0 if count == 0 else mini(count, shown) * 64.0 - 6.0)
	_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	return list


func _item(list: Control, title: String, about: String, wrong: bool, actions: Array) -> void:
	var panel := PanelContainer.new()
	var style := UiTheme.panel_style(NAVY, 0.9, 8)
	style.set_content_margin_all(6)
	style.content_margin_left = 12
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(0, 58)
	list.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(texts)
	texts.add_child(UiTheme.label(title, 17, UiTheme.TEXT, true))
	var note := UiTheme.label(about, 13, UiTheme.HIGHLIGHT if wrong else UiTheme.TEXT_DIM)
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(note)
	for a: Array in actions:
		var button := UiTheme.button(a[0], a[1], 15)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)


func _play_shift(title: String) -> void:
	var data := Library.fetch(Library.SCENARIOS, title)
	if Library.terminal_error(CustomShift.clean(data).terminal) != "":
		_edit_shift(title)
		return
	custom_pressed.emit(data)


func _new_shift() -> void:
	_shift = CustomShift.clean({"name": Library.unique_name(Library.SCENARIOS, "My shift")})
	_shift_was = ""
	show_page("shift")


func _edit_shift(title: String) -> void:
	_shift = CustomShift.clean(Library.fetch(Library.SCENARIOS, title))
	_shift_was = title
	show_page("shift")


func _new_terminal() -> void:
	edit_pressed.emit("", {})


func _edit_terminal(title: String) -> void:
	edit_pressed.emit(title, {})


func _copy_terminal(title: String) -> void:
	var data := Library.terminal(title)
	if not data.is_empty():
		data.name = title + " copy"
	edit_pressed.emit("", data)


func _confirm_delete(kind: String, title: String) -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_rows.clear()
	page = "delete"
	_title("Delete \"%s\"?" % title, 28)
	_centred("Its high scores go with it. This cannot be undone." if kind == Library.SCENARIOS
		else "Shifts that use it will need another terminal. This cannot be undone.", 16, UiTheme.TEXT_DIM)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	row.add_child(UiTheme.button("Delete it", _delete.bind(kind, title), 18, 160))
	row.add_child(UiTheme.button("Keep it   Esc", func() -> void: show_page("custom"), 18, 160))
	_recentre.call_deferred()


func _delete(kind: String, title: String) -> void:
	Library.remove(kind, title)
	show_page("custom")


## The form of one custom shift: its name, its terminal and CustomShift.FIELDS.
func _shift_page() -> void:
	_title("New shift" if _shift_was == "" else "Edit shift", 28)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_body.add_child(top)
	top.add_child(UiTheme.label("Name", 17))
	_name_edit = LineEdit.new()
	_name_edit.text = _shift.name
	_name_edit.max_length = Library.NAME_LENGTH
	_name_edit.custom_minimum_size = Vector2(260, 0)
	_name_edit.text_changed.connect(_on_shift_name)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _name_edit.release_focus())
	top.add_child(_name_edit)
	_name_note = UiTheme.label("", 14, UiTheme.BAD)
	top.add_child(_name_note)
	var terminals: Array = [Library.STANDARD]
	terminals.append_array(Library.names(Library.LAYOUTS).filter(func(t: String) -> bool: return Library.terminal_error(t) == ""))
	if not terminals.has(_shift.terminal):  # deleted or not finished
		_shift.terminal = Library.STANDARD
	_selector("Terminal", terminals, terminals.find(_shift.terminal), func(i: int) -> void: _shift.terminal = terminals[i])
	for field in CustomShift.FIELDS:
		_selector(field.title, CustomShift.labels(field), CustomShift.index_of(field, _shift[field.key]), _set_field.bind(field))
	_centred("Doors and forklift rule: as on the Start shift page. Faults off turns emergencies off too.", 13, UiTheme.TEXT_DIM)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	_body.add_child(buttons)
	buttons.add_child(UiTheme.button("Save and play   Enter", _save_shift.bind(true), 17, 200))
	buttons.add_child(UiTheme.button("Save", _save_shift.bind(false), 17, 100))
	buttons.add_child(UiTheme.button("Cancel   Esc", func() -> void: show_page("custom"), 17, 140))


func _on_shift_name(text: String) -> void:
	_shift.name = text
	_name_note.text = ""


func _set_field(i: int, field: Dictionary) -> void:
	_shift[field.key] = field.values[i]


func _save_shift(play: bool) -> void:
	var title := Library.clean_name(_name_edit.text)
	var error := Library.name_error(Library.SCENARIOS, title, _shift_was)
	_shift.name = title
	if error == "" and not Library.store(Library.SCENARIOS, title, _shift):
		error = "The file could not be written: save again"
	if error != "":
		_name_note.text = error
		_name_edit.grab_focus()
		return
	if play:
		custom_pressed.emit(_shift)
	else:
		show_page("custom")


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


func _play_campaign() -> void:
	if campaign.finished:
		show_page("campaign")
	else:
		_play_day()


## Watches the newest replay, or shows the (empty) list.
func _newest_replay() -> void:
	var found := Replays.list()
	if found.is_empty():
		show_page("replays")
	else:
		replay_pressed.emit(found[0].path)


func _tutorial_page() -> void:
	_title("Tutorial", 44)
	_centred("A guided shift that shows the game step by step, in the place chosen here.", 16, UiTheme.TEXT_DIM)
	_selector("Place", PLACES, _choices[4], func(i: int) -> void: _choices[4] = i)
	var start := UiTheme.button("Start the tutorial   Enter", _tutorial, 18, 280)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(start)
	_back_button()


func _quit_page() -> void:
	_title("Quit DockFlow?", 44)
	_centred("Your campaign, scores, replays and settings are saved.", 16, UiTheme.TEXT_DIM)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	_body.add_child(buttons)
	buttons.add_child(UiTheme.button("Quit   Enter", func() -> void: quit_pressed.emit(), 18, 180))
	buttons.add_child(UiTheme.button("Back   Esc", func() -> void: show_page("main"), 18, 180))


func _tutorial() -> void:
	tutorial_pressed.emit(choices())


# ------------------------------------------------------------------ parts


func _title(text: String, size: int) -> void:
	_centred(text, size, UiTheme.ACCENT, true)


func _centred(text: String, size: int, colour: Color, bold := false) -> Label:
	var label := UiTheme.label(text, size, colour, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the card's width is fixed: a long line wraps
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
	var text_size := 16 if _compact else 20
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var name_label := UiTheme.label(title, text_size)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(name_label)
	var row := {"values": values, "index": clampi(index, 0, values.size() - 1), "changed": changed, "panel": panel, "margin": 2 if _compact else 8}
	var number := _rows.size()
	box.add_child(_arrow(" < ", func() -> void: _step(number, -1)))
	var value := UiTheme.label("", text_size, UiTheme.ACCENT, true)
	value.custom_minimum_size = Vector2(230 if _compact else 160, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(value)
	box.add_child(_arrow(" > ", func() -> void: _step(number, 1)))
	row.label = value
	_rows.append(row)
	_show_row(number)


func _arrow(text: String, action: Callable) -> Button:
	var button := UiTheme.button(text, action, 14 if _compact else 18)
	if _compact:
		for state in ["normal", "hover", "pressed"]:
			var box := _panel.theme.get_stylebox(state, "Button").duplicate() as StyleBoxFlat
			box.set_content_margin_all(2)
			box.content_margin_left = 8
			box.content_margin_right = 8
			button.add_theme_stylebox_override(state, box)
	return button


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
	style.set_content_margin_all(row.margin)
	style.content_margin_left = 10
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
			KEY_C: show_page("custom")
			KEY_T: show_page("tutorial")
			KEY_ESCAPE: show_page("quit")
			_: handled = false
	elif page == "campaign" and (key == KEY_ENTER or key == KEY_KP_ENTER) and not campaign.finished:
		_play_day()
	elif page == "tutorial" and (key == KEY_ENTER or key == KEY_KP_ENTER):
		_tutorial()
	elif page == "quit" and (key == KEY_ENTER or key == KEY_KP_ENTER):
		quit_pressed.emit()
	elif page == "campaign" and key == KEY_N:
		_new_week()
	elif page == "custom" and key >= KEY_1 and key <= KEY_9:
		var shifts := Library.names(Library.SCENARIOS)
		if key - KEY_1 < shifts.size():
			_play_shift(shifts[key - KEY_1])
	elif page == "custom" and key == KEY_N:
		_new_shift()
	elif page == "custom" and key == KEY_T:
		_new_terminal()
	elif page == "shift" and (key == KEY_ENTER or key == KEY_KP_ENTER):
		_save_shift(true)
	elif (page == "shift" or page == "delete") and key == KEY_ESCAPE:
		show_page("custom")
	elif page == "delete":
		handled = false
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
