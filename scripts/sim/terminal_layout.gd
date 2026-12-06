class_name TerminalLayout
extends RefCounted
## The terminal floor plan on a grid of 2 m cells.
##
## TerminalLayout.hall() is the 3D game's floor: a 300 x 220 m hall, all of it playable, with
## 4 delivery doors on the north long wall and 4 exit doors on the south long wall, and the zones
## of a large logistics hub (receiving, quality control, high-bay storage, sorting, packing, dispatch).
## TerminalLayout.new() is the 2D game's generated layout (dockflow/core/layout.py,
## TerminalLayout(4, 4, 24)), kept so the simulation port can be checked against the Python tests.
##
## Grid coordinates are Vector2i(x, y): x left to right, y from the inbound wall (y = 0) to the
## outbound wall (y = height - 1). In 3D, x maps to X and y maps to Z.

const CELL_SIZE := 2.0  # metres per cell (ScenarioConfig.cell_length_m)
const HEIGHT := 16
const STAGING_ROWS := [5, 7, 9, 11]

var width: int
var height: int = HEIGHT
var walkable: Array = []  # walkable[y][x] -> bool
var inbound_doors: Array[Vector2i] = []
var outbound_doors: Array[Vector2i] = []
var staging_cells: Array[Vector2i] = []
var forklift_homes: Array[Vector2i] = []
var charger_cell: Vector2i  ## where forklifts drive to charge: the station's entry
var charger_area := Rect2i()  ## the charging station's footprint (hall only; blocks forklifts)
var market_cell: Vector2i
## Hall furniture, for the view (all of it blocks forklifts):
var zones := {}  ## name -> Rect2i of cells, for floor paint and signs
var rack_rows: Array[Dictionary] = []  ## {y, from, to, faces}: pallet racking, faces -1 north / 1 south
var conveyors: Array[Rect2i] = []
var benches: Array[Rect2i] = []  ## packing stations and QC tables
var stations: Array[Vector2i] = []  ## worker stations


func _init(doors_in: int = 4, doors_out: int = 4, staging_slots: int = 24, blank := false) -> void:
	if blank:
		return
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
	for y in STAGING_ROWS:
		for x in range(1, width - 1):
			if staging_cells.size() < staging_slots:
				staging_cells.append(Vector2i(x, y))
	for i in width - 2:
		forklift_homes.append(Vector2i(1 + i, 2))
	charger_cell = forklift_homes[-1]
	market_cell = _free_corner()


## The 3D game's hall: 150 x 110 cells (300 x 220 m).
static func hall(staging_slots: int = 72) -> TerminalLayout:
	var l := TerminalLayout.new(0, 0, 0, true)
	l.width = 150
	l.height = 110
	l.walkable = []
	for y in l.height:
		var row: Array = []
		for x in l.width:
			row.append(x > 0 and x < l.width - 1 and y > 0 and y < l.height - 1)
		l.walkable.append(row)
	for x in [19, 56, 94, 131]:  # spread evenly along the 300 m walls
		l.inbound_doors.append(Vector2i(x, 0))
		l.outbound_doors.append(Vector2i(x, l.height - 1))
	for cell in l.inbound_doors + l.outbound_doors:
		l.walkable[cell.y][cell.x] = true
	l.zones = {
		"GOODS RECEIVING": Rect2i(1, 1, 148, 15),
		"QUALITY CONTROL": Rect2i(3, 5, 12, 8),
		"STORAGE": Rect2i(2, 20, 54, 70),
		"SORTING": Rect2i(58, 20, 34, 70),
		"STORAGE ": Rect2i(94, 20, 54, 70),
		"PACKING": Rect2i(100, 95, 46, 10),
		"GOODS DISPATCH": Rect2i(1, 94, 148, 15),
	}
	# High-bay racking: back-to-back pairs of rows with 3-cell aisles, a cross aisle in the middle.
	for block in [Vector2i(2, 55), Vector2i(94, 147)]:
		var mid: int = (block.x + block.y) / 2
		for run in [Vector2i(block.x + 2, mid - 2), Vector2i(mid + 3, block.y - 1)]:
			var y := 22
			while y + 1 <= 88:
				var to: int = run.x + ((run.y - run.x + 1) / 2) * 2 - 1  # whole 2-cell bays
				l.rack_rows.append({"y": y, "from": run.x, "to": to, "faces": -1})
				l.rack_rows.append({"y": y + 1, "from": run.x, "to": to, "faces": 1})
				y += 5
	for row in l.rack_rows:
		for x in range(row.from, row.to + 1):
			l.walkable[row.y][x] = false
	# Sorting: two conveyor lines either side, with gaps for forklifts to cross.
	for x in [59, 90]:
		for span in [Vector2i(22, 51), Vector2i(57, 88)]:
			var r := Rect2i(x, span.x, 1, span.y - span.x + 1)
			l.conveyors.append(r)
	# Packing stations near dispatch, QC tables in receiving.
	for x in range(102, 144, 6):
		for y in [97, 101]:
			l.benches.append(Rect2i(x, y, 3, 1))
	for x in [4, 8, 12]:
		l.benches.append(Rect2i(x, 8, 2, 1))
	for r in l.conveyors + l.benches:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				l.walkable[y][x] = false
	for x in [37, 75, 112]:  # between the doors, by each dock apron
		l.stations.append(Vector2i(x, 12))
		l.stations.append(Vector2i(x, 97))
	for cell in l.stations:
		l.walkable[cell.y][cell.x] = false
	# Staging slots in the sorting area: the middle of every pallet's journey.
	var y := 28
	while l.staging_cells.size() < staging_slots and y < 86:
		if y < 50 or y > 58:
			for x in range(63, 89, 2):
				if l.staging_cells.size() < staging_slots:
					l.staging_cells.append(Vector2i(x, y))
		y += 4
	for i in 20:  # forklifts start along the north main aisle; room for bought ones
		l.forklift_homes.append(Vector2i(60 + i * 2, 17))
	# The charging station: in the north-east corner of receiving, against the north wall east of
	# delivery door 4, its open side facing south into the hall (and the camera): 12 m wide,
	# 6 m deep. Forklifts drive to its entry cell in front.
	l.charger_area = Rect2i(136, 1, 6, 3)
	for cy in range(l.charger_area.position.y, l.charger_area.end.y):
		for cx in range(l.charger_area.position.x, l.charger_area.end.x):
			l.walkable[cy][cx] = false
	l.charger_cell = Vector2i(139, 5)
	l.market_cell = Vector2i(146, 92)
	return l


func is_walkable(cell: Vector2i) -> bool:
	return walkable[cell.y][cell.x]


## Centre of a cell on the floor, in metres.
func cell_to_world(cell: Vector2i, height_m: float = 0.0) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL_SIZE, height_m, (cell.y + 0.5) * CELL_SIZE)


## The cell under a point on the floor (for mouse clicks later).
func world_to_cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.z / CELL_SIZE))


func center() -> Vector3:
	return Vector3(width * CELL_SIZE / 2.0, 0.0, height * CELL_SIZE / 2.0)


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
