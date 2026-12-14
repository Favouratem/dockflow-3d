class_name LayoutEditor
extends Control
## The terminal editor: the hall from above as a grid, the tools on the left, and on the right the
## hall's size, what still has to be fixed, and a live 3D view of the hall being designed.
## A tool is used by clicking or dragging over the grid; the right button erases. Doors go to the top
## (IN) and bottom (exit) walls and the charging station to the right-hand wall, wherever you point.
##
## Keys: 1-9 tools, arrows and Space to work without the mouse, Ctrl+Z / Ctrl+Y, Ctrl+S save,
## F5 test run, Esc close. The design is a LayoutDraft; it lives in `session`, so it survives the
## scene being loaded again for a test run.

signal closed
signal test_pressed(data: Dictionary)  ## play the terminal as drawn, then come back

const TOOLS: Array[Dictionary] = [
	{"tool": LayoutDraft.IN, "title": "IN door", "hint": "IN doors go in the top wall, where trucks are unloaded. Click a column."},
	{"tool": LayoutDraft.OUT, "title": "Exit door", "hint": "Exit doors go in the bottom wall; each one is a route. Click a column."},
	{"tool": LayoutDraft.STAGING, "title": "Staging", "hint": "Staging squares each hold one pallet until its truck can take it. Drag to paint."},
	{"tool": LayoutDraft.HOME, "title": "Forklift bay", "hint": "Forklifts start and take their breaks in these bays. Drag to paint."},
	{"tool": LayoutDraft.CHARGER, "title": "Charger", "hint": "The charging station stands against the right-hand wall. There is one; clicking moves it."},
	{"tool": LayoutDraft.MARKET, "title": "Market", "hint": "The market kiosk sells upgrades. There is one; clicking moves it."},
	{"tool": LayoutDraft.WALL, "title": "Inner wall", "hint": "Forklifts drive round inner walls. Drag to paint."},
	{"tool": LayoutDraft.PILLAR, "title": "Pillar", "hint": "Forklifts drive round pillars. Drag to paint."},
	{"tool": LayoutDraft.ERASE, "title": "Erase", "hint": "Clears squares and doors. The right mouse button erases with any tool."},
]
const PREVIEW_DELAY_S := 0.35
const BAD := Color8(255, 92, 84)

static var session := {}  ## {draft, title, original (the saved item's name, or ""), saved (its form), tool}

var _grid: Squares
var _name_edit: LineEdit
var _name_note: Label
var _tools := {}  ## tool -> its button
var _undo: Button
var _redo: Button
var _width_value: Label
var _height_value: Label
var _counts: Label
var _problems: VBoxContainer
var _hint: Label
var _ask: Control  ## the question about unsaved changes
var _preview: TerminalView
var _preview_camera: Camera3D
var _preview_wait := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = MenuScreen.NAVY_DEEP
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	page.add_theme_constant_override("separation", 12)
	add_child(page)
	page.add_child(_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	page.add_child(body)
	body.add_child(_tool_column())
	_grid = Squares.new()
	_grid.editor = self
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_grid)
	body.add_child(_side_column())
	_hint = UiTheme.label("", 16, UiTheme.TEXT_DIM)
	page.add_child(_hint)


func _top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.add_child(UiTheme.label("Terminal editor", 28, UiTheme.ACCENT, true))
	bar.add_child(_gap(16))
	bar.add_child(UiTheme.label("Name", 16, UiTheme.TEXT_DIM))
	_name_edit = LineEdit.new()
	_name_edit.max_length = Library.NAME_LENGTH
	_name_edit.custom_minimum_size = Vector2(230, 0)
	_name_edit.text_changed.connect(func(_t: String) -> void: _name_note.text = "")
	_name_edit.text_submitted.connect(func(_t: String) -> void: _name_edit.release_focus())
	bar.add_child(_name_edit)
	_name_note = UiTheme.label("", 14, BAD)
	_name_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_name_note)
	_undo = UiTheme.button("Undo", _on_undo, 16)
	_undo.tooltip_text = "Ctrl+Z"
	_redo = UiTheme.button("Redo", _on_redo, 16)
	_redo.tooltip_text = "Ctrl+Y"
	bar.add_child(_undo)
	bar.add_child(_redo)
	bar.add_child(_gap(8))
	bar.add_child(UiTheme.button("Test run   F5", _test, 16))
	var save := UiTheme.button("Save   Ctrl+S", save_draft, 16)
	for state in ["normal", "hover", "pressed"]:
		var fill := UiTheme.ACCENT
		if state == "hover":
			fill = fill.lightened(0.2)
		elif state == "pressed":
			fill = fill.darkened(0.15)
		var box := UiTheme.panel_style(fill, 1.0, 8)
		box.set_content_margin_all(8)
		save.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		save.add_theme_color_override(state, UiTheme.TEXT_DARK)
	bar.add_child(save)
	bar.add_child(UiTheme.button("Close   Esc", _close, 16))
	return bar


func _tool_column() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(180, 0)
	column.add_theme_constant_override("separation", 6)
	for i in TOOLS.size():
		var tool: String = TOOLS[i].tool
		var button := UiTheme.button("          " + TOOLS[i].title, choose.bind(tool), 17, 180)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 46
		button.tooltip_text = TOOLS[i].hint
		var swatch := Swatch.new()
		swatch.what = tool
		swatch.position = Vector2(9, 8)
		swatch.size = Vector2(30, 30)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(swatch)
		var key := UiTheme.label(str(i + 1), 14, UiTheme.TEXT_DIM)
		key.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		key.offset_left = -22.0
		key.offset_right = -8.0
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(key)
		column.add_child(button)
		_tools[tool] = button
	return column


func _side_column() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(330, 0)
	column.add_theme_constant_override("separation", 10)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(330, 236)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(holder)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	holder.add_child(viewport)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = MenuScreen.NAVY
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.8, 0.86, 1.0)
	world.environment.ambient_light_energy = 0.55
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -60.0, 0.0)
	sun.shadow_enabled = true
	viewport.add_child(sun)
	_preview = TerminalView.new()
	viewport.add_child(_preview)
	_preview_camera = Camera3D.new()
	_preview_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_preview_camera.rotation_degrees = Vector3(-40.0, 45.0, 0.0)
	viewport.add_child(_preview_camera)
	_width_value = _stepper(column, "Hall width", func(by: int) -> void: _resize(by, 0))
	_height_value = _stepper(column, "Hall length", func(by: int) -> void: _resize(0, by))
	_counts = UiTheme.label("", 15, UiTheme.TEXT_DIM)
	column.add_child(_counts)
	var panel := UiTheme.framed(column, MenuScreen.NAVY)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_problems = VBoxContainer.new()
	_problems.add_theme_constant_override("separation", 8)
	panel.add_child(_problems)
	return column


func _stepper(column: Control, title: String, step: Callable) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var label := UiTheme.label(title, 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiTheme.button(" - ", step.bind(-1), 17, 36))
	var value := UiTheme.label("", 17, UiTheme.ACCENT, true)
	value.custom_minimum_size = Vector2(64, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	row.add_child(UiTheme.button(" + ", step.bind(1), 17, 36))
	return value


func _gap(width: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(width, 0)
	return gap


# ------------------------------------------------------------------ opening, saving, closing


## Opens a saved terminal by its name; with title "", data as a new terminal ({}: the standard hall
## copied, to change).
func open(title: String, data := {}) -> void:
	var made: LayoutDraft
	if title != "":
		made = LayoutDraft.from_dict(Library.fetch(Library.LAYOUTS, title))
	else:
		made = LayoutDraft.from_dict(data) if not data.is_empty() else LayoutDraft.standard()
	session = {
		"draft": made, "original": title, "tool": LayoutDraft.STAGING, "saved": JSON.stringify(made.to_dict()),
		"title": title if title != "" else Library.unique_name(Library.LAYOUTS, str(data.get("name", "My terminal"))),
	}
	resume()


## Shows the design under way (after a test run).
func resume() -> void:
	_name_edit.text = session.title
	_name_note.text = ""
	_close_ask()
	choose(session.tool)
	_changed()


## Saves the design under the name typed; false (and a note by the name) when it cannot be.
func save_draft() -> bool:
	var title := Library.clean_name(_name_edit.text)
	var error := Library.name_error(Library.LAYOUTS, title, session.original)
	if error == "" and not Library.store(Library.LAYOUTS, title, draft().to_dict()):
		error = "The file could not be written: save again"
	_name_note.text = error
	if error != "":
		_name_edit.grab_focus()
		return false
	var old: String = session.original
	session.original = title
	session.title = title
	session.saved = JSON.stringify(draft().to_dict())
	_name_edit.text = title
	_name_edit.release_focus()
	var text := "Saved \"%s\"" % title
	if old != "" and old != title:
		text += " as a new terminal; \"%s\" is kept too" % old
	if not draft().layout().problems().is_empty():
		text += ". It can be played once the list on the right is clear"
	say(text, UiTheme.GOOD)
	return true


func draft() -> LayoutDraft:
	return session.draft


func unsaved() -> bool:
	return JSON.stringify(draft().to_dict()) != session.saved \
		or (session.original != "" and Library.clean_name(_name_edit.text) != session.original)


func _test() -> void:
	if not draft().layout().problems().is_empty():
		say("Fix what the list on the right says, then test it", BAD)
		return
	session.title = _name_edit.text
	test_pressed.emit(draft().to_dict())


func _close() -> void:
	if _ask:
		_close_ask()
	elif unsaved():
		_ask_to_save()
	else:
		closed.emit()


func _ask_to_save() -> void:
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.55)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ask = veil
	add_child(_ask)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(middle)
	var panel := UiTheme.framed(middle, MenuScreen.NAVY, UiTheme.ACCENT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	box.add_child(UiTheme.label("Save your changes to \"%s\"?" % _name_edit.text, 22, UiTheme.TEXT, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	row.add_child(UiTheme.button("Save and close   Enter", _save_and_close, 17))
	row.add_child(UiTheme.button("Discard changes", _discard, 17))
	row.add_child(UiTheme.button("Keep editing   Esc", _close_ask, 17))


func _save_and_close() -> void:
	_close_ask()
	if save_draft():
		closed.emit()


func _discard() -> void:
	_close_ask()
	closed.emit()


func _close_ask() -> void:
	if _ask:
		_ask.queue_free()
		_ask = null


# ------------------------------------------------------------------ editing


func choose(tool: String) -> void:
	session.tool = tool
	for key: String in _tools:
		var box := UiTheme.panel_style(MenuScreen.NAVY.lightened(0.14) if key == tool else MenuScreen.NAVY, 1.0, 8)
		box.set_content_margin_all(8)
		box.set_border_width_all(2)
		box.border_color = UiTheme.ACCENT if key == tool else Color(MenuScreen.BLUE, 0.5)
		(_tools[key] as Button).add_theme_stylebox_override("normal", box)
	for t in TOOLS:
		if t.tool == tool:
			say(t.hint)
	_grid.queue_redraw()


func say(text: String, colour := UiTheme.TEXT_DIM) -> void:
	_hint.text = text
	_hint.add_theme_color_override("font_color", colour)


## Uses a tool on a square; a refused click says why.
func apply(tool: String, cell: Vector2i, first: bool) -> void:
	var why := draft().refusal(tool, cell)
	if why != "":
		if first:
			say(why, BAD)
		return
	if draft().use(tool, cell):
		_changed()


func _resize(dw: int, dh: int) -> void:
	draft().begin()
	draft().resize(draft().width + dw, draft().height + dh)
	if not draft().commit():
		say("A hall is %d to %d m wide and %d to %d m long" % [TerminalLayout.MIN_SIZE.x * 2, TerminalLayout.MAX_SIZE.x * 2,
			TerminalLayout.MIN_SIZE.y * 2, TerminalLayout.MAX_SIZE.y * 2], BAD)
	_changed()


func _on_undo() -> void:
	draft().undo()
	_changed()


func _on_redo() -> void:
	draft().redo()
	_changed()


## After any change: the grid, the numbers, the list of problems; the 3D view a moment later.
func _changed() -> void:
	var d := draft()
	_undo.disabled = not d.can_undo()
	_redo.disabled = not d.can_redo()
	_width_value.text = "%d m" % (d.width * 2)
	_height_value.text = "%d m" % (d.height * 2)
	_counts.text = "%d IN   %d exits   %d staging   %d bays" % [d.inbound.size(), d.outbound.size(), d.count(LayoutDraft.STAGING), d.count(LayoutDraft.HOME)]
	var found := d.layout().problems()
	_grid.marked.clear()
	for child in _problems.get_children():
		_problems.remove_child(child)
		child.queue_free()
	_problems.add_child(UiTheme.label("Ready to play" if found.is_empty() else "Before it can be played", 18,
		UiTheme.GOOD if found.is_empty() else UiTheme.ACCENT, true))
	if found.is_empty():
		_problem_line("Every door, bay and staging square can be reached. Test run plays a shift here.", UiTheme.TEXT_DIM)
	for i in found.size():
		for cell: Vector2i in found[i].cells:
			_grid.marked[cell] = true
		if i < 4:
			_problem_line(found[i].text, UiTheme.TEXT)
	if found.size() > 4:
		_problem_line("and %d more" % (found.size() - 4), UiTheme.TEXT_DIM)
	_grid.queue_redraw()
	_preview_wait = PREVIEW_DELAY_S


func _problem_line(text: String, colour: Color) -> void:
	var line := UiTheme.label(text, 15, colour)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(290, 0)
	_problems.add_child(line)


func _process(delta: float) -> void:
	if not visible or _preview_wait < 0.0 or _grid.painting != "":
		return
	_preview_wait -= delta
	if _preview_wait < 0.0:
		_preview_wait = -1.0
		var layout := draft().layout()
		_preview.build(layout)
		_preview_camera.size = maxf((layout.width + layout.height) * 1.25, 30.0)
		_preview_camera.position = layout.center() + _preview_camera.basis.z * 120.0


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	var key: Key = event.keycode
	if _name_edit.has_focus() and key == KEY_ESCAPE:
		_name_edit.release_focus()
		return
	if _ask:
		if key == KEY_ESCAPE:
			_close_ask()
		elif key == KEY_ENTER or key == KEY_KP_ENTER:
			_save_and_close()
		return
	if event.ctrl_pressed:
		match key:
			KEY_Z:
				if event.shift_pressed:
					_on_redo()
				else:
					_on_undo()
			KEY_Y: _on_redo()
			KEY_S: save_draft()
		return
	if key >= KEY_1 and key <= KEY_9:
		choose(TOOLS[key - KEY_1].tool)
		return
	match key:
		KEY_F5: _test()
		KEY_ESCAPE: _close()
		KEY_LEFT: _grid.move_cursor(Vector2i.LEFT)
		KEY_RIGHT: _grid.move_cursor(Vector2i.RIGHT)
		KEY_UP: _grid.move_cursor(Vector2i.UP)
		KEY_DOWN: _grid.move_cursor(Vector2i.DOWN)
		KEY_SPACE: _grid.use_once(session.tool)
		KEY_DELETE: _grid.use_once(LayoutDraft.ERASE)


# ------------------------------------------------------------------ the grid


## Draws one piece of a terminal in a square; text is a door's number.
static func draw_piece(on: CanvasItem, what: String, rect: Rect2, text := "") -> void:
	var inner := rect.grow(-rect.size.x * 0.12)
	match what:
		LayoutDraft.IN:
			on.draw_rect(rect, TerminalView.INBOUND_BLUE.lightened(0.15))
			_letter(on, rect, text if text != "" else "IN", Color.WHITE)
		LayoutDraft.OUT:
			on.draw_rect(rect, TerminalView.EXIT_RED)
			_letter(on, rect, text if text != "" else "EX", Color.WHITE)
		LayoutDraft.STAGING:
			on.draw_rect(inner, Color(TerminalView.LINE_YELLOW, 0.35))
			on.draw_rect(inner, TerminalView.LINE_YELLOW.darkened(0.15), false, maxf(1.5, rect.size.x * 0.08))
		LayoutDraft.HOME:
			on.draw_rect(inner, Color8(250, 250, 250))
			on.draw_rect(inner, Color8(90, 100, 120), false, 1.5)
			_letter(on, rect, "F", Color8(60, 70, 90))
		LayoutDraft.CHARGER:
			on.draw_rect(inner, Color8(30, 140, 70))
			_letter(on, rect, "C", Color.WHITE)
		LayoutDraft.MARKET:
			on.draw_rect(inner, TerminalView.MARKET.darkened(0.15))
			_letter(on, rect, "M", Color.WHITE)
		LayoutDraft.WALL:
			on.draw_rect(rect, Color8(96, 104, 120))
		LayoutDraft.PILLAR:
			on.draw_rect(inner, TerminalView.LINE_YELLOW)
			on.draw_rect(rect.grow(-rect.size.x * 0.26), Color8(52, 56, 66))
		LayoutDraft.ERASE:
			var a := rect.grow(-rect.size.x * 0.22)
			on.draw_line(a.position, a.end, Color8(190, 40, 40), 3.0)
			on.draw_line(Vector2(a.end.x, a.position.y), Vector2(a.position.x, a.end.y), Color8(190, 40, 40), 3.0)


static func _letter(on: CanvasItem, rect: Rect2, text: String, colour: Color) -> void:
	var font := ThemeDB.fallback_font
	var px := int(rect.size.x * 0.55)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	on.draw_string(font, Vector2(rect.get_center().x - wide / 2.0, rect.get_center().y + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


## The sample of a tool on its button.
class Swatch extends Control:
	var what := ""

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color8(206, 208, 210))
		LayoutEditor.draw_piece(self, what, Rect2(Vector2.ZERO, size))


## The hall from above: one square a cell, north (the IN doors) at the top.
class Squares extends Control:
	const OFF := Vector2i(-1, -1)

	var editor: LayoutEditor
	var painting := ""  ## the tool of the drag under way
	var marked := {}  ## cells with a problem
	var cursor := OFF
	var _last := OFF

	func _ready() -> void:
		mouse_exited.connect(_on_exit)
		resized.connect(queue_redraw)

	func _on_exit() -> void:
		if painting == "":
			cursor = OFF
			queue_redraw()

	## The size of a square on screen, and where the hall's corner is.
	func cell_px() -> float:
		var d := editor.draft()
		return floorf(minf(size.x / (d.width + 0.5), (size.y - 48.0) / d.height))

	func origin() -> Vector2:
		var d := editor.draft()
		return ((size - Vector2(d.width, d.height) * cell_px()) / 2.0).floor()

	func cell_at(point: Vector2) -> Vector2i:
		return Vector2i(((point - origin()) / cell_px()).floor())

	func square(cell: Vector2i) -> Rect2:
		return Rect2(origin() + Vector2(cell) * cell_px(), Vector2.ONE * cell_px())

	func on_hall(cell: Vector2i) -> bool:
		var d := editor.draft()
		return cell.x >= 0 and cell.y >= 0 and cell.x < d.width and cell.y < d.height

	func move_cursor(step: Vector2i) -> void:
		var d := editor.draft()
		if on_hall(cursor):
			cursor = (cursor + step).clamp(Vector2i.ZERO, Vector2i(d.width - 1, d.height - 1))
		else:
			cursor = Vector2i(d.width / 2, d.height / 2)
		queue_redraw()

	func use_once(tool: String) -> void:
		if on_hall(cursor):
			editor.draft().begin()
			editor.apply(tool, cursor, true)
			editor.draft().commit()
			editor._changed()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			accept_event()
			if event.pressed and painting == "":
				var cell := cell_at(event.position)
				if not on_hall(cell):
					return
				editor._name_edit.release_focus()
				painting = editor.session.tool if event.button_index == MOUSE_BUTTON_LEFT else LayoutDraft.ERASE
				editor.draft().begin()
				_last = cell
				editor.apply(painting, cell, true)
			elif not event.pressed and painting != "":
				painting = ""
				editor.draft().commit()
				editor._changed()
		elif event is InputEventMouseMotion:
			var cell := cell_at(event.position)
			if cell == cursor:
				return
			cursor = cell if on_hall(cell) else OFF
			if painting != "" and on_hall(cell) and painting != LayoutDraft.IN and painting != LayoutDraft.OUT:
				# Every square between the last and this one, however fast the mouse moves.
				var steps := maxi(absi(cell.x - _last.x), absi(cell.y - _last.y))
				for i in range(1, steps + 1):
					editor.apply(painting, Vector2i(Vector2(_last).lerp(Vector2(cell), float(i) / steps).round()), false)
				_last = cell
			queue_redraw()

	func _draw() -> void:
		if editor.session.is_empty():
			return
		var d := editor.draft()
		var px := cell_px()
		var hall := Rect2(origin(), Vector2(d.width, d.height) * px)
		var font := get_theme_default_font()
		draw_string(font, hall.position + Vector2(0, -8), "IN: trucks are unloaded on this side", HORIZONTAL_ALIGNMENT_CENTER, hall.size.x, 15, Color8(130, 175, 255))
		draw_string(font, hall.position + Vector2(0, hall.size.y + 18), "EXITS: trucks are loaded on this side", HORIZONTAL_ALIGNMENT_CENTER, hall.size.x, 15, Color8(255, 140, 130))
		draw_rect(hall, Color8(62, 72, 92))  # the outer walls
		draw_rect(hall.grow(-px), Color8(206, 208, 210))
		for x in range(1, d.width):
			draw_line(hall.position + Vector2(x * px, px), hall.position + Vector2(x * px, hall.size.y - px), Color(0, 0, 0, 0.12))
		for y in range(1, d.height):
			draw_line(hall.position + Vector2(px, y * px), hall.position + Vector2(hall.size.x - px, y * px), Color(0, 0, 0, 0.12))
		for cell: Vector2i in d.cells:
			LayoutEditor.draw_piece(self, d.cells[cell], square(cell))
		for i in d.inbound.size():
			LayoutEditor.draw_piece(self, LayoutDraft.IN, square(Vector2i(d.inbound[i], 0)), str(i + 1))
		for i in d.outbound.size():
			LayoutEditor.draw_piece(self, LayoutDraft.OUT, square(Vector2i(d.outbound[i], d.height - 1)), str(i + 1))
		for cell: Vector2i in marked:
			draw_rect(square(cell).grow(-1.0), LayoutEditor.BAD, false, 3.0)
		if on_hall(cursor):
			var tool: String = painting if painting != "" else editor.session.tool
			var at := d.target(tool, cursor)
			var fine := d.refusal(tool, cursor) == ""
			draw_rect(square(at), Color(Color.WHITE if fine else LayoutEditor.BAD, 0.35))
			draw_rect(square(at), UiTheme.ACCENT if fine else LayoutEditor.BAD, false, 3.0)
