class_name ResultsScreen
extends Control
## End of shift, as the 2D game (dockflow/ui/states/results.py): the score, the player's rank in
## the high scores, the grade with the next goal, the KPIs, and the high-score table.
## Enter, Esc or Menu go back to the menu; R or Play again starts the same kind of shift again.

signal back_pressed
signal again_pressed

const LABELS := [
	["pallets_loaded", "Pallets on time", "%.0f"],
	["pallets_missed", "Pallets missed", "%.0f"],
	["on_time_rate_pct", "On-time rate", "%.1f %%"],
	["avg_dwell_min", "Avg truck dwell", "%.1f min"],
	["avg_yard_wait_min", "Avg yard wait", "%.1f min"],
	["forklift_utilisation_pct", "Forklift utilisation", "%.0f %%"],
	["travel_m", "Forklift travel", "%.0f m"],
	["throughput_per_h", "Throughput", "%.1f /h"],
]

var _box: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	var veil := ColorRect.new()
	veil.color = Color(0.04, 0.05, 0.06, 0.55)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	_box = HBoxContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_box.add_theme_constant_override("separation", 20)
	add_child(_box)


## summary: SimView.shift_over's {results, grade, difficulty, record}; rank: the high-score rank
## (0-based), -1 when not in the table, -2 when the shift was not recorded (tutorial).
func show_results(summary: Dictionary, scores: HighScores, rank: int) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var results: Dictionary = summary.results
	var grade: Dictionary = summary.grade
	var left := UiTheme.framed(_box, UiTheme.PANEL, UiTheme.ACCENT)
	left.custom_minimum_size = Vector2(460, 0)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	left.add_child(list)
	list.add_child(UiTheme.label("Shift complete", 34, UiTheme.ACCENT, true))
	list.add_child(UiTheme.label("Score %.0f" % results.score, 44, UiTheme.TEXT, true))
	var note := "Not recorded (tutorial)"
	var colour := UiTheme.TEXT_DIM
	if rank >= 0:
		note = "New high score! Rank #%d" % (rank + 1)
		colour = UiTheme.GOOD
	elif rank == -1:
		note = "Not in the top %d this time" % HighScores.SIZE
	list.add_child(UiTheme.label(note, 20, colour))
	var verdict := HBoxContainer.new()
	verdict.add_theme_constant_override("separation", 14)
	list.add_child(verdict)
	verdict.add_child(UiTheme.label(grade.star_text, 30, UiTheme.ACCENT, true))
	verdict.add_child(UiTheme.label(("VICTORY - " if grade.won else "DEFEAT - ") + grade.title, 24, UiTheme.GOOD if grade.won else UiTheme.BAD, true))
	var goal := Grading.next_goal(grade)
	if goal != "":
		list.add_child(UiTheme.label("Next: " + goal, 14, UiTheme.TEXT_DIM))
	list.add_child(HSeparator.new())
	for row: Array in LABELS:
		var line := HBoxContainer.new()
		var name_label := UiTheme.label(row[1], 18, UiTheme.TEXT_DIM)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		line.add_child(UiTheme.label(row[2] % results[row[0]], 18, UiTheme.TEXT, true))
		list.add_child(line)
	var right := UiTheme.framed(_box, UiTheme.PANEL)
	right.custom_minimum_size = Vector2(500, 0)
	var table_box := VBoxContainer.new()
	table_box.add_theme_constant_override("separation", 10)
	right.add_child(table_box)
	table_box.add_child(UiTheme.label("High scores", 34, UiTheme.ACCENT, true))
	table_box.add_child(score_table(scores, rank))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_box.add_child(fill)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	table_box.add_child(buttons)
	buttons.add_child(UiTheme.button("Play again   R", func() -> void: again_pressed.emit(), 18, 180))
	buttons.add_child(UiTheme.button("Menu   Enter / Esc", func() -> void: back_pressed.emit(), 18, 200))
	_recentre.call_deferred()


func _recentre() -> void:
	_box.reset_size()
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


## The top-10 table: rank, name, level, on time, score; the row at `highlight` in green.
static func score_table(scores: HighScores, highlight: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 4)
	for header in ["#", "Name", "Level", "On time", "Score"]:
		grid.add_child(UiTheme.label(header, 16, UiTheme.TEXT_DIM))
	if scores == null or scores.entries.is_empty():
		grid.add_child(UiTheme.label("-", 16, UiTheme.TEXT_DIM))
		grid.add_child(UiTheme.label("No scores yet: play a shift!", 16, UiTheme.TEXT_DIM))
		for i in 3:
			grid.add_child(Control.new())
		return grid
	for i in scores.entries.size():
		var e: Dictionary = scores.entries[i]
		var colour := UiTheme.GOOD if i == highlight else UiTheme.TEXT
		for value in ["%d" % (i + 1), e.name, e.difficulty.replace("_", " "), "%.1f %%" % e.on_time_rate_pct, "%.0f" % e.score]:
			grid.add_child(UiTheme.label(value, 17, colour))
	return grid


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
			back_pressed.emit()
		KEY_R:
			again_pressed.emit()
		_:
			return
	get_viewport().set_input_as_handled()
