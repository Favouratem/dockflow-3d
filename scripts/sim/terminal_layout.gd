class_name TerminalLayout
extends RefCounted
## The terminal floor plan on a grid of 2 m cells: the 2D game's generated layout
## (dockflow/core/layout.py). TerminalLayout.new(4, 4, 24) is the game's 30 x 32 m hall: 4 delivery
## (IN) doors in the north wall, 4 exit doors in the south wall, pillars near both walls, 4 staging
## rows across the middle, forklift homes along row 2, the charger at the east end of that row and
## the market in the south-east corner.
##
## A player's own terminal (LayoutDraft, saved by Library) comes from from_dict(): any size in
## MIN_SIZE .. MAX_SIZE, doors anywhere along the north (IN) and south (exit) walls, and inner walls.
## problems() lists what keeps it from being played.
##
## Grid coordinates are Vector2i(x, y): x left to right, y from the inbound wall (y = 0) to the
## outbound wall (y = height - 1). In 3D, x maps to X and y maps to Z.

const CELL_SIZE := 2.0  # metres per cell (ScenarioConfig.cell_length_m)
const HEIGHT := 16
const STAGING_ROWS := [5, 7, 9, 11]
const MIN_SIZE := Vector2i(9, 12)
const MAX_SIZE := Vector2i(27, 22)  ## the town still fits round a hall this big
const MAX_DOORS := 8  ## along one wall, DOOR_GAP apart
const DOOR_GAP := 3  ## from one door to the next, so that two trucks fit side by side
const MIN_STAGING := 6
const NOWHERE := Vector2i(-1, -1)

var width: int
var height: int = HEIGHT
var walkable: Array = []  # walkable[y][x] -> bool
var inbound_doors: Array[Vector2i] = []
var outbound_doors: Array[Vector2i] = []
var staging_cells: Array[Vector2i] = []
var forklift_homes: Array[Vector2i] = []
var charger_cell: Vector2i  ## where forklifts charge
var market_cell: Vector2i
var origin := Vector3.ZERO  ## the grid's north-west corner in the world (the harbour's quay is elsewhere)
var pillars: Array[Vector2i] = []  ## the roof's columns (not walkable)
var walls: Array[Vector2i] = []  ## inner walls of a player's terminal (not walkable)


func _init(doors_in: int = 4, doors_out: int = 4, staging_slots: int = 24) -> void:
	var doors := maxi(doors_in, doors_out)
	width = 3 * doors + 3
	for y in height:
		var row: Array = []
		for x in width:
			row.append(x > 0 and x < width - 1 and y > 0 and y < height - 1)
		walkable.append(row)
	for i in doors_in:
		inbound_doors.append(Vector2i(2 + 3 * i, 0))
	for i in doors_out:
		outbound_doors.append(Vector2i(2 + 3 * i, height - 1))
	for cell in inbound_doors + outbound_doors:
		walkable[cell.y][cell.x] = true
	# Pillars between doors, near both walls.
	for i in doors:
		for y in [3, height - 4]:
			walkable[y][3 + 3 * i] = false
			pillars.append(Vector2i(3 + 3 * i, y))
	for y in STAGING_ROWS:
		for x in range(1, width - 1):
			if staging_cells.size() < staging_slots:
				staging_cells.append(Vector2i(x, y))
	for i in width - 2:
		forklift_homes.append(Vector2i(1 + i, 2))
	charger_cell = forklift_homes[-1]
	market_cell = _free_corner()


## A player's terminal from its saved form (to_dict, or JSON read back), or null if it is unusable.
## Cells outside the hall or already taken are dropped; problems() tells what is then missing.
static func from_dict(data: Dictionary) -> TerminalLayout:
	if not (_number(data.get("width")) and _number(data.get("height"))):
		return null
	var l := TerminalLayout.new(0, 0, 0)
	l.width = clampi(int(data.width), MIN_SIZE.x, MAX_SIZE.x)
	l.height = clampi(int(data.height), MIN_SIZE.y, MAX_SIZE.y)
	l.walkable.clear()
	for y in l.height:
		var row: Array = []
		for x in l.width:
			row.append(x > 0 and x < l.width - 1 and y > 0 and y < l.height - 1)
		l.walkable.append(row)
	for side: Array in [["inbound", l.inbound_doors, 0], ["outbound", l.outbound_doors, l.height - 1]]:
		var columns: Array = []
		for x: Variant in _list(data, side[0]):
			if _number(x) and int(x) > 0 and int(x) < l.width - 1 and not columns.has(int(x)):
				columns.append(int(x))
		columns.sort()
		for x: int in columns:
			(side[1] as Array[Vector2i]).append(Vector2i(x, side[2]))
			l.walkable[side[2]][x] = true
	var taken := {}
	l.charger_cell = NOWHERE
	l.market_cell = NOWHERE
	l.forklift_homes.clear()
	for cell in l._cells([data.get("charger")], taken):
		l.charger_cell = cell
	for cell in l._cells([data.get("market")], taken):
		l.market_cell = cell
	l.forklift_homes = l._cells(_list(data, "homes"), taken)
	l.staging_cells = l._cells(_list(data, "staging"), taken)
	l.pillars = l._cells(_list(data, "pillars"), taken)
	l.walls = l._cells(_list(data, "walls"), taken)
	for cell in l.pillars + l.walls:
		l.walkable[cell.y][cell.x] = false
	return l


## The saved form: plain numbers and lists, so it goes through JSON.
func to_dict() -> Dictionary:
	var homes := forklift_homes.filter(func(c: Vector2i) -> bool: return c != charger_cell)
	return {
		"width": width, "height": height,
		"inbound": inbound_doors.map(func(c: Vector2i) -> int: return c.x),
		"outbound": outbound_doors.map(func(c: Vector2i) -> int: return c.x),
		"charger": [charger_cell.x, charger_cell.y], "market": [market_cell.x, market_cell.y],
		"homes": _pairs(homes), "staging": _pairs(staging_cells), "pillars": _pairs(pillars), "walls": _pairs(walls),
	}


## The same for two saved layouts that make the same hall; {} is the standard hall.
static func key(data: Dictionary) -> String:
	var l := from_dict(data) if not data.is_empty() else null
	return JSON.stringify(l.to_dict()) if l != null else ""


## What keeps this terminal from being played, worst first: [{text, cells (to mark)}]; empty when it
## is ready.
func problems() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var say := func(text: String, cells: Array) -> void: out.append({"text": text, "cells": cells})
	if inbound_doors.is_empty():
		say.call("Add an IN door in the top wall", [])
	if outbound_doors.is_empty():
		say.call("Add an exit door in the bottom wall", [])
	for side: Array in [["IN", inbound_doors], ["exit", outbound_doors]]:
		var doors: Array[Vector2i] = side[1]
		if doors.size() > MAX_DOORS:
			say.call("Use at most %d %s doors" % [MAX_DOORS, side[0]], doors)
		for i in doors.size():
			if doors[i].x < 2 or doors[i].x > width - 3:
				say.call("Move the %s door away from the corner" % side[0], [doors[i]])
			if i > 0 and doors[i].x - doors[i - 1].x < DOOR_GAP:
				say.call("Leave 2 squares between %s doors, so two trucks fit" % side[0], [doors[i - 1], doors[i]])
	if charger_cell == NOWHERE:
		say.call("Add the charging station", [])
	elif charger_cell.x != width - 2 or charger_cell.y < 2 or charger_cell.y > height - 3:
		say.call("Move the charging station to the right-hand wall, away from the corners", [charger_cell])
	else:
		var beside := (staging_cells + pillars + walls + [market_cell]).filter(
			func(c: Vector2i) -> bool: return c.x == charger_cell.x and absi(c.y - charger_cell.y) == 1)
		if not beside.is_empty():
			say.call("Clear the squares above and below the charging station", beside)
	if market_cell == NOWHERE:
		say.call("Add the market", [])
	if forklift_homes.is_empty():
		say.call("Add a forklift bay", [])
	if staging_cells.size() < MIN_STAGING:
		say.call("Add staging: %d squares at least, %d now" % [MIN_STAGING, staging_cells.size()], [])
	# Every place a forklift drives to must be reachable from every other.
	var places: Array[Vector2i] = []
	places.append_array(inbound_doors + outbound_doors + forklift_homes + staging_cells)
	for cell in [charger_cell, market_cell]:
		if cell != NOWHERE:
			places.append(cell)
	if not places.is_empty():
		var reached := _reachable(places[0])
		var cut_off := places.filter(func(c: Vector2i) -> bool: return not reached.has(c))
		if not cut_off.is_empty():
			if cut_off.size() > places.size() / 2:  # mark the smaller side
				cut_off = places.filter(func(c: Vector2i) -> bool: return reached.has(c))
			say.call("Open a way through: forklifts cannot reach %s" % ("the marked squares" if cut_off.size() > 1 else "the marked square"), cut_off)
	return out


## Every cell a forklift can drive to from start.
func _reachable(start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + step
			if next.x < 0 or next.y < 0 or next.x >= width or next.y >= height or seen.has(next) or not walkable[next.y][next.x]:
				continue
			seen[next] = true
			queue.append(next)
	return seen


## The usable [x, y] pairs of a list, as free cells inside the walls; marks them taken.
func _cells(list: Array, taken: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pair: Variant in list:
		if not (pair is Array) or pair.size() != 2 or not _number(pair[0]) or not _number(pair[1]):
			continue
		var cell := Vector2i(int(pair[0]), int(pair[1]))
		if cell.x < 1 or cell.y < 1 or cell.x > width - 2 or cell.y > height - 2 or taken.has(cell):
			continue
		taken[cell] = true
		out.append(cell)
	return out


static func _pairs(cells: Array) -> Array:
	return cells.map(func(c: Vector2i) -> Array: return [c.x, c.y])


static func _list(data: Dictionary, name: String) -> Array:
	var value: Variant = data.get(name)
	return value if value is Array else []


static func _number(value: Variant) -> bool:
	return value is int or value is float


func is_walkable(cell: Vector2i) -> bool:
	return walkable[cell.y][cell.x]


## Centre of a cell on the floor, in metres.
func cell_to_world(cell: Vector2i, height_m: float = 0.0) -> Vector3:
	return origin + Vector3((cell.x + 0.5) * CELL_SIZE, height_m, (cell.y + 0.5) * CELL_SIZE)


## The cell under a point on the floor.
func world_to_cell(point: Vector3) -> Vector2i:
	point -= origin
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.z / CELL_SIZE))


func center() -> Vector3:
	return origin + Vector3(width * CELL_SIZE / 2.0, 0.0, height * CELL_SIZE / 2.0)


func _free_corner() -> Vector2i:
	var taken: Array[Vector2i] = []
	taken.append_array(inbound_doors)
	taken.append_array(outbound_doors)
	taken.append_array(staging_cells)
	taken.append_array(forklift_homes)
	taken.append(charger_cell)
	for y in range(height - 1, -1, -1):
		for x in range(width - 1, -1, -1):
			var cell := Vector2i(x, y)
			if walkable[y][x] and not taken.has(cell):
				return cell
	return Vector2i.ZERO
