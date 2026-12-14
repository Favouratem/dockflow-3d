class_name LayoutDraft
extends RefCounted
## A terminal being designed in the editor: what stands on each square, the tools that change it, and
## undo. The editor (LayoutEditor) draws it and passes on the clicks; to_dict() is the saved form,
## which TerminalLayout.from_dict() reads.

const WALL := "wall"
const PILLAR := "pillar"
const STAGING := "staging"
const HOME := "home"
const CHARGER := "charger"
const MARKET := "market"
const IN := "in"
const OUT := "out"
const ERASE := "erase"
const UNDO_STEPS := 200

var width := 15
var height := 16
var inbound: Array[int] = []  ## the IN doors' columns, west to east
var outbound: Array[int] = []
var cells := {}  ## Vector2i -> WALL, PILLAR, STAGING, HOME, CHARGER or MARKET
var _past: Array[Dictionary] = []  ## saved forms before each change
var _future: Array[Dictionary] = []
var _before := {}  ## the saved form when the change under way began


static func from_dict(data: Dictionary) -> LayoutDraft:
	var draft := LayoutDraft.new()
	draft._read(data)
	return draft


## A copy of the game's own hall.
static func standard() -> LayoutDraft:
	return from_dict(TerminalLayout.new(4, 4, 24).to_dict())


func to_dict() -> Dictionary:
	var lists := {WALL: [], PILLAR: [], STAGING: [], HOME: [], CHARGER: [], MARKET: []}
	var order := cells.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for cell: Vector2i in order:
		lists[cells[cell]].append([cell.x, cell.y])
	return {
		"width": width, "height": height, "inbound": inbound.duplicate(), "outbound": outbound.duplicate(),
		"charger": lists[CHARGER][0] if lists[CHARGER] else [-1, -1], "market": lists[MARKET][0] if lists[MARKET] else [-1, -1],
		"homes": lists[HOME], "staging": lists[STAGING], "pillars": lists[PILLAR], "walls": lists[WALL],
	}


func layout() -> TerminalLayout:
	return TerminalLayout.from_dict(to_dict())


func count(what: String) -> int:
	return cells.values().count(what)


# ------------------------------------------------------------------ tools


## The square a tool really acts on when the pointer is over cell: doors go to their wall and the
## charger to the east wall, whatever the row or column pointed at.
func target(tool: String, cell: Vector2i) -> Vector2i:
	match tool:
		IN: return Vector2i(clampi(cell.x, 2, width - 3), 0)
		OUT: return Vector2i(clampi(cell.x, 2, width - 3), height - 1)
		CHARGER: return Vector2i(width - 2, clampi(cell.y, 2, height - 3))
	return cell


## Why a tool cannot act on a square, or "".
func refusal(tool: String, at: Vector2i) -> String:
	var cell := target(tool, at)
	if tool == IN or tool == OUT:
		var doors := inbound if tool == IN else outbound
		if doors.has(cell.x):
			return ""
		if doors.size() >= TerminalLayout.MAX_DOORS:
			return "A wall holds %d doors at most" % TerminalLayout.MAX_DOORS
		for x in doors:
			if absi(x - cell.x) < TerminalLayout.DOOR_GAP:
				return "Leave 2 squares between doors, so two trucks fit side by side"
		return ""
	if tool != ERASE and not inside(cell):
		return "Only doors go in the outer walls"
	return ""


## Uses a tool on a square; false when nothing changed.
func use(tool: String, at: Vector2i) -> bool:
	if refusal(tool, at) != "":
		return false
	var cell := target(tool, at)
	match tool:
		IN, OUT:
			var doors := inbound if tool == IN else outbound
			if doors.has(cell.x):
				return false
			doors.append(cell.x)
			doors.sort()
			return true
		ERASE:
			if inside(cell):
				return cells.erase(cell)
			var wall := inbound if cell.y <= 0 else outbound
			if (cell.y <= 0 or cell.y >= height - 1) and wall.has(cell.x):
				wall.erase(cell.x)
				return true
			return false
		CHARGER, MARKET:  # there is only one: it moves
			if cells.get(cell, "") == tool:
				return false
			for other: Vector2i in cells.keys():
				if cells[other] == tool:
					cells.erase(other)
	if cells.get(cell, "") == tool:
		return false
	cells[cell] = tool
	return true


func inside(cell: Vector2i) -> bool:
	return cell.x >= 1 and cell.y >= 1 and cell.x <= width - 2 and cell.y <= height - 2


## A new hall size. Squares that fall outside are lost; the exit doors stay in the south wall and the
## charger against the east wall.
func resize(new_width: int, new_height: int) -> void:
	width = clampi(new_width, TerminalLayout.MIN_SIZE.x, TerminalLayout.MAX_SIZE.x)
	height = clampi(new_height, TerminalLayout.MIN_SIZE.y, TerminalLayout.MAX_SIZE.y)
	for doors: Array[int] in [inbound, outbound]:
		for x: int in doors.duplicate():
			if x > width - 3:
				doors.erase(x)
	var charger_y := -1
	for cell: Vector2i in cells.keys():
		if cells[cell] == CHARGER:
			charger_y = cell.y
			cells.erase(cell)
		elif not inside(cell):
			cells.erase(cell)
	if charger_y >= 0:
		cells[target(CHARGER, Vector2i(0, charger_y))] = CHARGER


# ------------------------------------------------------------------ undo


## Call before a change (a whole drag is one change) ...
func begin() -> void:
	_before = to_dict()


## ... and after it: one step of undo, if anything changed.
func commit() -> bool:
	if _before.is_empty() or JSON.stringify(_before) == JSON.stringify(to_dict()):
		_before = {}
		return false
	_past.append(_before)
	if _past.size() > UNDO_STEPS:
		_past.pop_front()
	_future.clear()
	_before = {}
	return true


func can_undo() -> bool:
	return not _past.is_empty()


func can_redo() -> bool:
	return not _future.is_empty()


func undo() -> void:
	if can_undo():
		_future.append(to_dict())
		_read(_past.pop_back())


func redo() -> void:
	if can_redo():
		_past.append(to_dict())
		_read(_future.pop_back())


func _read(data: Dictionary) -> void:
	var l := TerminalLayout.from_dict(data)
	if l == null:
		l = TerminalLayout.from_dict({"width": 15, "height": 16})
	width = l.width
	height = l.height
	inbound.assign(l.inbound_doors.map(func(c: Vector2i) -> int: return c.x))
	outbound.assign(l.outbound_doors.map(func(c: Vector2i) -> int: return c.x))
	cells.clear()
	for group: Array in [[HOME, l.forklift_homes], [STAGING, l.staging_cells], [PILLAR, l.pillars], [WALL, l.walls]]:
		for cell: Vector2i in group[1]:
			cells[cell] = group[0]
	for group: Array in [[CHARGER, l.charger_cell], [MARKET, l.market_cell]]:
		if group[1] != TerminalLayout.NOWHERE:
			cells[group[1]] = group[0]
