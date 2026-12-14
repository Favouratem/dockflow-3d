class_name HarbourLayout
extends TerminalLayout
## The quay's floor plan: 42 x 26 m, built out into the lake west of the warehouse. North (y = 0) is the
## water's edge with the ship's berth; south is the row of van bays.
##
##   y 0       the water's edge
##   y 1-2     the landing squares; the tower crane's mast stands beside them, at y 3
##   y 5-7     staging
##   y 12      the van bays, one per route
##
## `origin` puts the grid where WorldMap draws the quay, so cells and metres work as in the hall.

const WIDTH := 21
const LENGTH := 13
const ORIGIN := Vector3(-128.0, 0.0, -36.0)  ## on the town of the standard hall
const LAKE_CORNER := Vector2(-82.0, 3.0)  ## WorldMap's lake_x and lake_z beside the standard hall
const YARD := 17.0  ## metres of van yard south of the grid, up to the street's pavement
const SHORE_X := -76.0  ## the quay joins the land here
const CRANE_X := 9  ## the crane's loads land on the line between this column and the next
const VAN_BAYS := [3, 8, 13, 18]

## The saved form that stands for the harbour where a terminal's is expected (main.gd, replays).
const DATA := {"harbour": true}

var landing := 0  ## the first staging cells are the landing squares


func _init() -> void:
	super(0, 0, 0)
	origin = ORIGIN
	width = WIDTH
	height = LENGTH
	walkable.clear()
	for y in height:
		var row: Array = []
		for x in width:
			row.append(y > 0 and x > 0 and x < width - 1 and y < height - 1)
		walkable.append(row)
	for x: int in VAN_BAYS:
		outbound_doors.append(Vector2i(x, height - 1))
		walkable[height - 1][x] = true
	inbound_doors.append(Vector2i(CRANE_X, 1))
	for y in [1, 2]:
		for x in range(CRANE_X - 1, CRANE_X + 3):
			staging_cells.append(Vector2i(x, y))
	landing = staging_cells.size()
	for y in [5, 7]:
		for x in range(3, 16):
			staging_cells.append(Vector2i(x, y))
	for x: int in [CRANE_X - 3, CRANE_X + 4]:  # spare ballast, and the crane's mast
		pillars.append(Vector2i(x, 3))
		walkable[3][x] = false
	forklift_homes.clear()
	for y in range(3, 10):
		forklift_homes.append(Vector2i(1, y))
	charger_cell = Vector2i(width - 2, 5)
	market_cell = Vector2i(width - 2, 9)


## The whole platform, van yard included, in world X/Z.
static func platform() -> Rect2:
	return Rect2(ORIGIN.x, ORIGIN.z, SHORE_X - ORIGIN.x, LENGTH * CELL_SIZE + YARD)


## Where the quay's lamp posts stand.
static func lamps(offset := Vector3.ZERO) -> Array[Vector3]:
	var r := platform()
	var out: Array[Vector3] = []
	for x: float in [r.position.x + 1.2, -106.0, r.end.x - 1.5]:
		out.append(Vector3(x, 0, r.end.y - 1.2) + offset)
	for x: float in [r.position.x + 1.2, -87.0]:
		out.append(Vector3(x, 0, r.position.y + 2.2) + offset)
	return out


## Where the crane puts its loads down.
static func landing_middle() -> Vector3:
	return ORIGIN + Vector3((CRANE_X + 1) * CELL_SIZE, 0, 2.0 * CELL_SIZE)


## The middle of the moored ship.
static func berth() -> Vector3:
	return ORIGIN + Vector3((CRANE_X + 1) * CELL_SIZE, 0, -7.5)
