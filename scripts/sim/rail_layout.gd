class_name RailLayout
extends HarbourLayout
## The rail terminal's floor plan, 21 x 13 cells like the quay's. North is the track with the train; y grows south:
##
##   y 0       the platform's edge, beside the wagons
##   y 1       the landing squares, three beside each wagon
##   y 4, 6    staging
##   y 12      the bays: 53 ft trucks at the first two, vans at the others
##
## It stands in the fields west of the town, where the south main road begins.

const PLACE := Vector3(-222.0, 0.0, 32.0)  ## the grid's north-west corner in the standard town
const TOWN_CORNER := Vector2(-145.0, 101.0)  ## that town's west edge and the middle of its south main road
const WAGONS := 4
const SQUARES := 3  ## landing squares per wagon
const WAGON_X := [3, 8, 13, 18]
const TRUCK_BAYS := 2  ## the first bays are for trucks, the rest for vans
const TRACK_Z := PLACE.z - 2.6  ## the middle of the platform track
const DEPTH := 58.0  ## metres of truck yard south of the grid's north edge, up to the main road

const RAIL_DATA := {"rail": true}


func _init() -> void:
	super()
	origin = PLACE
	outbound_doors.clear()
	staging_cells.clear()
	pillars.clear()
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			walkable[y][x] = true
	for x: int in WAGON_X:
		outbound_doors.append(Vector2i(x, height - 1))
		for dx in SQUARES:
			staging_cells.append(Vector2i(x - 1 + dx, 1))
	inbound_doors = [Vector2i(10, 1)] as Array[Vector2i]
	landing = staging_cells.size()
	for y in [4, 6]:
		for x in range(3, 17):
			staging_cells.append(Vector2i(x, y))


## The terminal's ground, truck yard included, in world X/Z.
static func area() -> Rect2:
	return Rect2(PLACE.x - 2.0, PLACE.z, WIDTH * CELL_SIZE + 12.0, DEPTH)


## The middle of wagon n when the train stands at the platform.
static func wagon_at(n: int) -> Vector3:
	return Vector3(PLACE.x + (WAGON_X[n] + 0.5) * CELL_SIZE, 0, TRACK_Z)


static func rail_lamps(offset := Vector3.ZERO) -> Array[Vector3]:
	var r := area()
	var out: Array[Vector3] = []
	for x: float in [r.position.x + 1.0, r.end.x - 1.0]:
		for z: float in [r.position.y + 1.0, r.end.y - 4.0]:
			out.append(Vector3(x, 0, z) + offset)
	return out
