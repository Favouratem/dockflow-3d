class_name Hud
extends Control
## The playing screen's panels, laid out like the 2D game's (dockflow/ui/renderer.py) around the
## 3D hall:
##  - the top bar: the shift clock with its progress, the difficulty, the speed or PAUSED;
##  - the yard on the left: a card per waiting truck (pallets, waiting time, red after 15 min, a
##    bar with the colours of its routes). Click a card, then a free IN door, to dock it;
##  - the dashboard on the right: the shift's KPIs, the grade now, credits, door control [A],
##    forklift rule [D], the routes, the controls and the last message;
##  - the forklift fleet along the bottom (FleetPanel): each forklift's task, battery, operator and
##    health, and the weather; Shift+K hides it;
##  - the fleet dashboard (FleetDashboard, K) over everything while SimView.fleet_open;
##  - the shift's clue and whether the forklift protocol matches, under the forklift rule, and the shift
##    manager with a suggestion half way (ManagerPanel);
##  - the tutorial panel and its pulsing highlights, the pause veil and the market.
## SimView fills it in with refresh().

signal truck_clicked(truck_id: int)
signal next_pressed
signal market_buy(index: int)
signal market_closed
signal resume_pressed
signal forklift_clicked(index: int)
signal manager_answered(use_it: bool)

const YARD_WIDTH := 236.0
const DASH_WIDTH := 330.0
const TOP := 52.0
const CARD_H := 54.0
const WAIT_WARNING_S := 15 * 60
const PHONE_LIFT := 150.0  ## the phone sits this far above the bottom: over the fleet panel

var view: SimView
var show_fleet := true  ## K
var _fleet: FleetPanel
var _dashboard: FleetDashboard
var selected_truck := -1
var _clock: Label
var _clock_bar: ProgressBar
var _difficulty: Label
var _weather: Label
var _fire_banner: PanelContainer
var _fire_text: Label
var _speed: Label
var _yard_title: Label
var _yard: YardList
var _dash: VBoxContainer
var _values := {}  ## row key -> value Label
var _grade: Label
var _credits_row: Control
var _doors: Label
var _rule: Label
var _protocol: Label  ## does the shift's best protocol match?
var _clue: Label
var manager: ManagerPanel
var phone: EmergencyPhone  ## H: dial 110 or 112
var _phone_button: Button
var _routes: GridContainer
var _help: Label
var _selection: Label
var _message: Label
var _goal: Label
var _tutorial: PanelContainer
var _tut_title: Label
var _tut_count: Label
var _tut_text: Label
var _tut_goal: Label
var _tut_next: Button
var _tut_skip: Label
var _veil: ColorRect
var _pause: VBoxContainer
var _market: PanelContainer
var _market_credits: Label
var _market_rows: Array[Dictionary] = []
var _market_message: Label
var _highlight: Highlight
var _top_bar: PanelContainer
var _yard_panel: PanelContainer
var _dash_panel: PanelContainer
var _cargo_row: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_build_top()
	_build_yard()
	_build_dashboard()
	_build_fleet()
	_build_tutorial()
	_build_overlays()
	_build_fire_banner()
	_build_phone()
	manager = ManagerPanel.new()
	manager.answered.connect(func(use_it: bool) -> void: manager_answered.emit(use_it))
	add_child(manager)
	_dashboard = FleetDashboard.new()
	add_child(_dashboard)
	_highlight = Highlight.new()
	_highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_highlight)


# ------------------------------------------------------------------ building


func _build_top() -> void:
	_top_bar = UiTheme.framed(self, UiTheme.PANEL)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_top_bar.anchor_right = 1.0
	_top_bar.offset_left = 8
	_top_bar.offset_right = -8
	_top_bar.offset_top = 6
	_top_bar.offset_bottom = TOP - 6
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_top_bar.add_child(row)
	row.add_child(UiTheme.label("DockFlow 3D", 22, UiTheme.ACCENT, true))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_clock = UiTheme.label("06:00  /  14:00", 20)
	row.add_child(_clock)
	_clock_bar = ProgressBar.new()
	_clock_bar.custom_minimum_size = Vector2(140, 14)
	_clock_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock_bar.show_percentage = false
	var fill := UiTheme.panel_style(UiTheme.ACCENT, 1.0, 4)
	var back := UiTheme.panel_style(UiTheme.PANEL_LIGHT, 1.0, 4)
	fill.set_content_margin_all(0)
	back.set_content_margin_all(0)
	_clock_bar.add_theme_stylebox_override("fill", fill)
	_clock_bar.add_theme_stylebox_override("background", back)
	row.add_child(_clock_bar)
	_difficulty = UiTheme.label("Normal", 18, UiTheme.TEXT_DIM)
	row.add_child(_difficulty)
	_weather = UiTheme.label("", 18, Color8(170, 205, 255))
	row.add_child(_weather)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer2)
	_speed = UiTheme.label("Speed 1x", 20, UiTheme.TEXT, true)
	row.add_child(_speed)
	_phone_button = UiTheme.button("Phone", func() -> void: view.toggle_phone(), 16)
	_phone_button.tooltip_text = "Emergency phone: 110 police, 112 fire brigade or ambulance (H)"
	_phone_button.visible = false  # only where there are emergencies to call
	row.add_child(_phone_button)


func _build_yard() -> void:
	_yard_panel = UiTheme.framed(self)
	_yard_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_yard_panel.offset_left = 8
	_yard_panel.offset_right = 8 + YARD_WIDTH
	_yard_panel.offset_top = TOP + 4
	_yard_panel.anchor_bottom = 1.0
	_yard_panel.offset_bottom = -8
	var box := VBoxContainer.new()
	_yard_panel.add_child(box)
	_yard_title = UiTheme.label("Yard (0 waiting)", 20, UiTheme.TEXT, true)
	box.add_child(_yard_title)
	_yard = YardList.new()
	_yard.hud = self
	_yard.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_yard.custom_minimum_size = Vector2(YARD_WIDTH - 24, 100)
	box.add_child(_yard)


func _build_dashboard() -> void:
	_dash_panel = UiTheme.framed(self)
	_dash_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dash_panel.anchor_left = 1.0
	_dash_panel.anchor_right = 1.0
	_dash_panel.offset_left = -8 - DASH_WIDTH
	_dash_panel.offset_right = -8
	_dash_panel.offset_top = TOP + 4
	_dash_panel.anchor_bottom = 1.0
	_dash_panel.offset_bottom = -8
	_dash = VBoxContainer.new()
	_dash.add_theme_constant_override("separation", 2)
	_dash_panel.add_child(_dash)
	_dash.add_child(UiTheme.label("Shift dashboard", 20, UiTheme.TEXT, true))
	for row: Array in [["on_time", "Pallets on time"], ["missed", "Pallets missed"], ["rate", "On-time rate"],
			["queue", "Yard queue"], ["util", "Forklift utilisation"], ["score", "Score"]]:
		_dash.add_child(_row(row[0], row[1]))
	_cargo_row = _row("cargo", "Priority / spoiled / stolen")
	_dash.add_child(_cargo_row)
	var grade_row := HBoxContainer.new()
	grade_row.add_child(_dim("Grade now"))
	_grade = UiTheme.label("", 16, UiTheme.ACCENT)
	_grade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grade.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grade_row.add_child(_grade)
	_dash.add_child(grade_row)
	_goal = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dash.add_child(_goal)
	_credits_row = _row("credits", "Credits")
	_dash.add_child(_credits_row)
	_dash.add_child(HSeparator.new())
	_doors = _key_row("Doors", "[A]")
	_rule = _key_row("Forklift rule", "[D]")
	_protocol = UiTheme.label("", 14, UiTheme.TEXT_DIM, true)
	_dash.add_child(_protocol)
	_clue = UiTheme.label("", 13, UiTheme.HIGHLIGHT)
	_clue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dash.add_child(_clue)
	_routes = GridContainer.new()
	_routes.columns = 2 * TerminalLayout.MAX_DOORS  # one row: a swatch and a name each
	_routes.add_theme_constant_override("h_separation", 10)
	_dash.add_child(_routes)
	_dash.add_child(HSeparator.new())
	_selection = UiTheme.label("", 14, UiTheme.HIGHLIGHT)
	_selection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dash.add_child(_selection)
	_help = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dash.add_child(_help)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dash.add_child(fill)
	_message = UiTheme.label("", 15, UiTheme.HIGHLIGHT)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dash.add_child(_message)


func _row(key: String, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_child(_dim(title))
	var value := UiTheme.label("0", 17, UiTheme.TEXT, true)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	_values[key] = value
	return row


func _key_row(title: String, key: String) -> Label:
	var row := HBoxContainer.new()
	var text := UiTheme.label(title, 15)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	row.add_child(_dim(key))
	_dash.add_child(row)
	return text


func _dim(text: String) -> Label:
	return UiTheme.label(text, 15, UiTheme.TEXT_DIM)


func _build_fleet() -> void:
	_fleet = FleetPanel.new()
	add_child(_fleet)
	_fleet.anchor_top = 1.0
	_fleet.anchor_bottom = 1.0
	_fleet.anchor_right = 1.0
	_fleet.offset_left = 8 + YARD_WIDTH + 8
	_fleet.offset_right = -(8 + DASH_WIDTH + 8)
	_fleet.offset_bottom = -8
	_fleet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fleet.forklift_clicked.connect(func(i: int) -> void: forklift_clicked.emit(i))
	_fleet.view_all.connect(func() -> void: view.open_fleet())


## The emergency phone, bottom right of the view above the fleet panel and left of the dashboard.
func _build_phone() -> void:
	phone = EmergencyPhone.new()
	phone.anchor_left = 1.0
	phone.anchor_right = 1.0
	phone.anchor_top = 1.0
	phone.anchor_bottom = 1.0
	phone.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	phone.grow_vertical = Control.GROW_DIRECTION_BEGIN
	phone.offset_right = -(8 + DASH_WIDTH + 8)
	phone.offset_left = phone.offset_right
	phone.offset_bottom = -PHONE_LIFT
	phone.offset_top = phone.offset_bottom
	add_child(phone)


func _build_tutorial() -> void:
	_tutorial = UiTheme.framed(self, Color8(44, 40, 30), UiTheme.ACCENT)
	_tutorial.mouse_filter = Control.MOUSE_FILTER_STOP
	_tutorial.anchor_left = 0.5
	_tutorial.anchor_right = 0.5
	_tutorial.anchor_top = 1.0
	_tutorial.anchor_bottom = 1.0
	_tutorial.offset_left = -310
	_tutorial.offset_right = 310 - (DASH_WIDTH - YARD_WIDTH) / 2.0
	_tutorial.offset_left -= (DASH_WIDTH - YARD_WIDTH) / 2.0
	_tutorial.offset_bottom = -10
	_tutorial.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_tutorial.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_tut_title = UiTheme.label("", 22, UiTheme.ACCENT, true)
	_tut_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_tut_title)
	_tut_count = UiTheme.label("", 14, UiTheme.TEXT_DIM)
	head.add_child(_tut_count)
	_tut_text = UiTheme.label("", 15)
	_tut_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_text.custom_minimum_size = Vector2(560, 0)
	box.add_child(_tut_text)
	var foot := HBoxContainer.new()
	box.add_child(foot)
	_tut_goal = UiTheme.label("", 16, UiTheme.HIGHLIGHT, true)
	_tut_goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tut_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_tut_goal)
	_tut_skip = UiTheme.label("Tab skips the tutorial", 14, UiTheme.TEXT_DIM)
	_tut_skip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_tut_skip)
	_tut_next = UiTheme.button("Next  (Enter)", func() -> void: next_pressed.emit(), 16, 130)
	foot.add_child(_tut_next)
	_tutorial.visible = false


func _build_overlays() -> void:
	_veil = ColorRect.new()
	_veil.color = Color(0.04, 0.05, 0.06, 0.62)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_veil.gui_input.connect(_on_veil_input)
	_veil.visible = false
	add_child(_veil)
	_pause = VBoxContainer.new()
	_pause.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := UiTheme.label("Paused", 64, UiTheme.ACCENT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause.add_child(title)
	var hint := UiTheme.label("P or click to resume  |  R restart  |  Esc menu", 22)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause.add_child(hint)
	_pause.visible = false
	add_child(_pause)
	# The market station: a card per upgrade with its price and a Buy button.
	_market = UiTheme.framed(self, UiTheme.PANEL, UiTheme.ACCENT)
	_market.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_market.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_market.grow_vertical = Control.GROW_DIRECTION_BOTH
	_market.custom_minimum_size = Vector2(620, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_market.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title2 := UiTheme.label("Market station", 30, UiTheme.ACCENT, true)
	title2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title2)
	_market_credits = UiTheme.label("", 24, UiTheme.ACCENT, true)
	head.add_child(_market_credits)
	box.add_child(UiTheme.label("The clock stops while the market is open. Upgrades last until the end of the shift.", 14, UiTheme.TEXT_DIM))
	for i in 4:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL_LIGHT, 1.0, 10))
		box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(texts)
		var name_label := UiTheme.label("", 20, UiTheme.TEXT, true)
		var description := UiTheme.label("", 14, UiTheme.TEXT_DIM)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var owned := UiTheme.label("", 13, UiTheme.GOOD)
		texts.add_child(name_label)
		texts.add_child(description)
		texts.add_child(owned)
		var price := UiTheme.label("", 20, UiTheme.TEXT, true)
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(price)
		var index := i
		var buy := UiTheme.button("Buy  (%d)" % (i + 1), func() -> void: market_buy.emit(index), 16, 110)
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(buy)
		_market_rows.append({"card": card, "name": name_label, "description": description, "owned": owned, "price": price, "buy": buy})
	_market_message = UiTheme.label("", 16, UiTheme.HIGHLIGHT)
	_market_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_market_message)
	var close := UiTheme.button("Back to work  (M / Esc)", func() -> void: market_closed.emit(), 18)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(close)
	_market.visible = false


func _on_veil_input(event: InputEvent) -> void:
	if _pause.visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		resume_pressed.emit()


# ------------------------------------------------------------------ refresh


## A red banner under the top bar while a door burns.
func _build_fire_banner() -> void:
	_fire_banner = UiTheme.framed(self, Color8(120, 20, 18), Color8(255, 150, 60))
	_fire_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fire_banner.anchor_left = 0.5
	_fire_banner.anchor_right = 0.5
	_fire_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_fire_banner.offset_top = TOP + 6
	_fire_text = UiTheme.label("", 20, Color8(255, 236, 200), true)
	_fire_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fire_banner.add_child(_fire_text)
	_fire_banner.visible = false


func refresh() -> void:
	var sim := view.sim
	if sim == null:
		return
	_weather.text = view.weather_text()
	_weather.add_theme_color_override("font_color", {Simulation.Weather.RAIN: Color8(140, 185, 255), Simulation.Weather.SNOW: Color8(235, 245, 255)}.get(sim.weather, UiTheme.TEXT_DIM))
	_phone_button.visible = view.responders != null and view.replay.is_empty() and not view.demo
	var fire := view.alert_text()
	_fire_banner.visible = fire != "" and (view.tutorial == null or not view.tutorial.active)
	if fire != _fire_text.text:
		_fire_text.text = fire
		_fire_banner.reset_size()
		_fire_banner.offset_left = -_fire_banner.size.x / 2.0
		_fire_banner.offset_right = _fire_banner.size.x / 2.0
	var cfg := sim.config
	_clock.text = "%s  /  %s" % [UiTheme.clock(sim.now, cfg.start_hour), UiTheme.clock(cfg.shift_seconds, cfg.start_hour)]
	_clock_bar.value = 100.0 * sim.now / cfg.shift_seconds
	_difficulty.text = view.shift_title() + ("  |  Tutorial" if view.tutorial != null else "")
	if view.options.has("day_title"):
		_difficulty.text = view.options.day_title
	if not view.replay.is_empty():
		_difficulty.text += "  |  REPLAY"
	if view.paused or view.market_open:
		_speed.text = "PAUSED"
		_speed.add_theme_color_override("font_color", UiTheme.ACCENT)
	else:
		_speed.text = "Speed %dx" % view.speed
		_speed.add_theme_color_override("font_color", UiTheme.TEXT)
	# The yard.
	_yard_title.text = "%s (%d waiting)" % [view.harbour.words.waiting if view.harbour else "Yard", sim.yard.size()]
	_yard.queue_redraw()
	# The dashboard.
	var live := sim.live_kpis()
	_values.on_time.text = str(live.on_time)
	_values.on_time.add_theme_color_override("font_color", UiTheme.GOOD)
	_values.missed.text = str(live.missed)
	_values.missed.add_theme_color_override("font_color", UiTheme.BAD if live.missed > 0 else UiTheme.TEXT)
	_values.rate.text = "%.1f %%" % live.on_time_rate_pct
	_values.queue.text = "%d %s" % [live.yard_queue, view.harbour.words.carriers if view.harbour else "trucks"]
	_values.util.text = "%.0f %%" % live.utilisation_pct
	_values.score.text = "%.0f" % live.score
	_values.score.add_theme_color_override("font_color", UiTheme.ACCENT)
	_cargo_row.visible = cfg.special_cargo or cfg.emergencies
	_values.cargo.text = "%d / %d / %d" % [sim.kpi.priority_loaded, sim.kpi.spoiled, sim.kpi.stolen]
	_values.cargo.add_theme_color_override("font_color", UiTheme.BAD if sim.kpi.spoiled + sim.kpi.stolen > 0 else UiTheme.TEXT)
	var grade := sim.grade()
	_grade.text = "%s  %s" % [grade.star_text, grade.title]
	_grade.add_theme_color_override("font_color", UiTheme.ACCENT if grade.won else UiTheme.BAD)
	var goal := Grading.next_goal(grade)
	_goal.text = ("Next: " + goal) if goal != "" else ""
	_goal.visible = goal != ""
	_credits_row.visible = cfg.events_enabled
	_values.credits.text = str(sim.credits)
	_values.credits.add_theme_color_override("font_color", UiTheme.ACCENT)
	_doors.text = "Doors: " + view.door_mode_text()
	_rule.text = "Forklift rule: " + sim.dispatch_rule.name
	_protocol.visible = sim.protocol != null
	_clue.visible = sim.protocol != null and not true in sim.protocol.tried.values()  # found: no clue needed
	if sim.protocol != null:
		_protocol.text = sim.protocol.status(sim.dispatch_rule.name, sim.now)
		_protocol.add_theme_color_override("font_color", UiTheme.GOOD if sim.boost > 1 else (UiTheme.BAD if sim.protocol.tried.get(sim.dispatch_rule.name, true) == false else UiTheme.TEXT_DIM))
		_clue.text = "Clue: " + sim.protocol.clue
	if _routes.get_child_count() != cfg.routes * 2:
		for child in _routes.get_children():
			child.queue_free()
		var small := cfg.routes > 4  # a player's terminal can have 8
		_routes.add_theme_constant_override("h_separation", 4 if small else 10)
		for r in cfg.routes:
			var swatch := ColorRect.new()
			swatch.color = SimView.route_colour(r)
			swatch.custom_minimum_size = Vector2(12, 16) if small else Vector2(16, 16)
			_routes.add_child(swatch)
			_routes.add_child(UiTheme.label("R%d" % (r + 1), 12 if small else 15))
	_selection.text = view.selection_text()
	_selection.visible = _selection.text != ""
	_help.text = "\n".join(view.help_lines())
	_message.text = view.message
	# Overlays.
	_veil.visible = view.paused or view.market_open
	_show_centred(_pause, view.paused and not view.market_open)
	_show_centred(_market, view.market_open)
	if view.market_open:
		_refresh_market()
	_refresh_tutorial()
	_fleet.visible = show_fleet and not _tutorial.visible and not view.fleet_open
	if _fleet.visible:
		_fleet.refresh(view)
	manager.position = Vector2(8 + YARD_WIDTH + 16, (_fleet.position.y if _fleet.visible else size.y - 8) - ManagerPanel.SIZE.y - 8)
	_dashboard.visible = view.fleet_open and not view.paused
	if _dashboard.visible:
		_dashboard.refresh(view)


## Shows a centred panel, fitted to its contents when it appears.
func _show_centred(panel: Control, show: bool) -> void:
	if show and not panel.visible:
		panel.visible = true
		panel.reset_size()
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.visible = show


func _refresh_market() -> void:
	var sim := view.sim
	_market_credits.text = "Credits: %d" % sim.credits
	var items := sim.market()
	for i in _market_rows.size():
		var row: Dictionary = _market_rows[i]
		row.card.visible = i < items.size()
		if i >= items.size():
			continue
		var item: Dictionary = items[i]
		var owned: int = sim.upgrades[item.key]
		var sold_out: bool = owned >= item.limit
		row.name.text = item.name
		row.description.text = item.description
		row.owned.text = ("%d/%d bought" % [owned, item.limit]) if item.limit > 1 else ("owned" if owned > 0 else "")
		row.price.text = "SOLD OUT" if sold_out else "%d cr" % item.price
		row.price.add_theme_color_override("font_color", UiTheme.TEXT_DIM if sold_out else (UiTheme.TEXT if sim.credits >= item.price else UiTheme.BAD))
		row.buy.disabled = not sim.can_buy(item.key)
		row.buy.visible = not sold_out
	_market_message.text = view.market_message


func _refresh_tutorial() -> void:
	var tut := view.tutorial
	_tutorial.visible = tut != null and tut.active
	if not _tutorial.visible:
		_highlight.rects.clear()
		_highlight.queue_redraw()
		return
	var step: Dictionary = tut.step()
	_tut_title.text = step.title
	_tut_count.text = "Tutorial %d/%d" % [tut.index + 1, tut.steps.size()]
	_tut_text.text = step.text
	var reading: bool = step.get("done", "") == ""
	_tut_next.visible = reading
	_tut_skip.visible = reading
	_tut_goal.visible = not reading
	_tut_goal.text = "> " + str(step.get("goal", ""))
	var rects: Array[Rect2] = []
	for area: String in step.get("hud", []):
		rects.append(hud_area(area))
	_highlight.rects = rects
	_highlight.queue_redraw()


## Screen rectangles of the panels the tutorial points at.
func hud_area(area: String) -> Rect2:
	match area:
		"clock":
			return Rect2(_clock.global_position - Vector2(6, 4), Vector2(_top_bar.get_global_rect().end.x - _clock.global_position.x, _clock.size.y + 8))
		"yard":
			return _yard_panel.get_global_rect()
		"kpis":
			var first: Control = _values.on_time.get_parent()
			return Rect2(first.global_position, Vector2(first.size.x, _goal.get_global_rect().end.y - first.global_position.y)).grow(4)
		"credits":
			return _credits_row.get_global_rect().grow(4)
		"modes":
			var a := _doors.get_parent() as Control
			var b := _rule.get_parent() as Control
			return a.get_global_rect().merge(b.get_global_rect()).grow(4)
	return Rect2()


func yard_rect() -> Rect2:
	return _yard_panel.get_global_rect()


## The part of the screen between the side panels and under the top bar, where the scene shows.
func scene_rect() -> Rect2:
	var left := _yard_panel.get_global_rect().end.x if _yard_panel.visible else 0.0
	var right := _dash_panel.get_global_rect().position.x if _dash_panel.visible else get_viewport().get_visible_rect().size.x
	var top := _top_bar.get_global_rect().end.y if _top_bar.visible else 0.0
	return Rect2(left, top, maxf(right - left, 0.0), get_viewport().get_visible_rect().size.y - top)


## True if a screen point is on one of the panels (so the click is not for the 3D scene).
func covers(point: Vector2) -> bool:
	for panel: Control in [_top_bar, _yard_panel, _dash_panel, _tutorial, _market, _fleet, _dashboard, manager]:
		if panel.visible and panel.get_global_rect().has_point(point):
			return true
	return _veil.visible


# ------------------------------------------------------------------ parts


## The yard's truck cards, drawn like the 2D game's; a click selects the truck under it.
class YardList extends Control:
	var hud: Hud

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func _visible_cards() -> int:
		return maxi(0, int((size.y - 30.0) / (CARD_H + 6.0)))

	func _card(index: int) -> Rect2:
		return Rect2(0, 4 + index * (CARD_H + 6.0), size.x, CARD_H)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var sim := hud.view.sim
			for i in mini(sim.yard.size(), _visible_cards()):
				if _card(i).has_point(event.position):
					hud.truck_clicked.emit(sim.yard[i].id)
					accept_event()
					return

	func _draw() -> void:
		if hud == null or hud.view == null or hud.view.sim == null:
			return
		var sim := hud.view.sim
		var font := get_theme_default_font()
		var shown := mini(sim.yard.size(), _visible_cards())
		for i in shown:
			var truck: InboundTruck = sim.yard[i]
			var rect := _card(i)
			var selected := truck.id == hud.selected_truck
			draw_style_box(UiTheme.panel_style(UiTheme.PANEL_LIGHT.lightened(0.1) if selected else UiTheme.PANEL_LIGHT, 1.0, 8), rect)
			if selected:
				draw_rect(rect, UiTheme.ACCENT, false, 2.0)
			draw_string(font, rect.position + Vector2(10, 20), "%s %d" % [hud.view.truck_word(), truck.id + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.TEXT)
			var wait := sim.now - truck.arrival_s
			var colour := UiTheme.BAD if wait > WAIT_WARNING_S else UiTheme.TEXT_DIM
			draw_string(font, rect.position + Vector2(10, 38), "%d pallets | waiting %s" % [truck.pallets.size(), UiTheme.countdown(wait)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, colour)
			# The routes on board, in proportion.
			var counts := {}
			for p in truck.pallets:
				counts[p.route] = counts.get(p.route, 0) + 1
			var x := rect.position.x + 10.0
			var width := rect.size.x - 20.0
			var routes := counts.keys()
			routes.sort()
			for r: int in routes:
				var w: float = width * counts[r] / maxf(truck.pallets.size(), 1.0)
				draw_rect(Rect2(x, rect.end.y - 10, w, 5), SimView.route_colour(r))
				x += w
		if sim.yard.size() > shown:
			var y := 4 + shown * (CARD_H + 6.0) + 16
			draw_string(font, Vector2(10, y), "+%d more" % (sim.yard.size() - shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.TEXT_DIM)
		if sim.yard.is_empty():
			draw_string(font, Vector2(10, 24), "No %s waiting" % hud.view.harbour.words.carriers if hud.view.harbour else "No trucks waiting", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.TEXT_DIM)


## The tutorial's pulsing frames round panels.
class Highlight extends Control:
	var rects: Array[Rect2] = []

	func _process(_delta: float) -> void:
		if not rects.is_empty():
			queue_redraw()

	func _draw() -> void:
		var t := absf(fmod(Time.get_ticks_msec() / 500.0, 2.0) - 1.0)
		var colour := Color8(255, 150 + int(105 * t), 40)
		for r in rects:
			if r.has_area():
				draw_rect(r.grow(4), colour, false, 4.0)
