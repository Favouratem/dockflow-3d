class_name TerminalLayout
extends RefCounted
## The terminal floor plan on a grid of 2 m cells: the 2D game's generated layout
## (dockflow/core/layout.py). TerminalLayout.new(4, 4, 24) is the game's 30 x 32 m hall: 4 delivery
## (IN) doors in the north wall, 4 exit doors in the south wall, pillars near both walls, 4 staging
## rows across the middle, forklift homes along row 2, the charger at the east end of that row and
## the market in the south-east corner.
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
var charger_cell: Vector2i  ## where forklifts charge
var market_cell: Vector2i
var pillars: Array[Vector2i] = []  ## the roof's columns (not walkable)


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


func is_walkable(cell: Vector2i) -> bool:
	return walkable[cell.y][cell.x]


## Centre of a cell on the floor, in metres.
func cell_to_world(cell: Vector2i, height_m: float = 0.0) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL_SIZE, height_m, (cell.y + 0.5) * CELL_SIZE)


## The cell under a point on the floor.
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
