class_name Surroundings
extends Node3D
## The terminal site around the building, after the reference picture: the fenced truck yard,
## a staff car park and the office, trees and big direction signs.
## The roads, city and land beyond the fence belong to WorldMap.
## Only scenery: nothing here takes part in the simulation.

const GRASS := Color8(98, 150, 74)
const ASPHALT := Color8(58, 60, 64)
const PAINT := Color8(235, 235, 225)
const FENCE := Color8(30, 32, 36)
const GLASS := Color8(70, 110, 140)
const YARD_DEPTH := 40.0  ## yard in front of each door wall: room for a truck to turn and reverse
const YARD_SIDE := 30.0
const VERGE := 14.0  ## green strip with trees between the fence and the sidewalk
const GATE := 10.0  ## gate width; inbound gate at the west end of the north fence, outbound at the east end of the south fence

var layout: TerminalLayout


## The fenced site, in world X/Z.
static func site_rect(terminal: TerminalLayout) -> Rect2:
	var s := TerminalLayout.CELL_SIZE
	return Rect2(-YARD_SIDE, -YARD_DEPTH, terminal.width * s + YARD_SIDE * 2.0, terminal.height * s + YARD_DEPTH * 2.0)


## Centre of the gate in the north (-1) or south (1) fence.
static func gate(terminal: TerminalLayout, side: int) -> Vector3:
	var site := site_rect(terminal)
	if side < 0:
		return Vector3(site.position.x + GATE / 2.0, 0, site.position.y)
	return Vector3(site.end.x - GATE / 2.0, 0, site.end.y)


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	var s := TerminalLayout.CELL_SIZE
	var w := layout.width * s
	var h := layout.height * s
	var site := site_rect(layout)
	var yard := _box("Yard", Vector3(site.size.x, 0.2, site.size.y), Vector3(site.get_center().x, -0.11, site.get_center().y), ASPHALT)
	yard.material_override = Materials.surface("asphalt", Color8(200, 202, 206), 0.25)
	# Concrete aprons in front of both door walls, where the trucks reverse in.
	for side in [-1, 1]:
		var z: float = -12.0 if side < 0 else h + 12.0
		var apron := _box("Apron", Vector3(w + 8.0, 0.2, 24.0), Vector3(w / 2.0, -0.09, z), Color8(200, 198, 192))
		apron.material_override = Materials.surface("yard_concrete", Color.WHITE, 0.2)
	# Staff parking east of the hall, low enough not to hide the charging station; the office west.
	_car_park(Rect2(w + 6.0, 6.0, 13.0, h - 12.0))
	_car_park(Rect2(w + 19.0, 6.0, 13.0, h - 12.0))
	_office(Vector3(site.position.x + 4.0, 0, h / 2.0))
	_fence(site, [Vector2(site.position.x, site.position.x + GATE)], [Vector2(site.end.x - GATE, site.end.x)])
	_trees(site)
	_hedges(site)
	_sign("INBOUND\nDELIVERY  →", Color8(28, 78, 170), Vector3(site.position.x + 30.0, 0, site.position.y - VERGE / 2.0))
	_sign("OUTBOUND\nDISPATCH  →", Color8(190, 30, 36), Vector3(site.end.x - 30.0, 0, site.end.y + VERGE / 2.0))


func _car_park(area: Rect2) -> void:
	var cars := ["Cars/CAR_03", "Cars/Car_04", "Cars/CAR_03_2", "Cars/Car_04_3", "Cars/CAR_03_1_2", "Cars/Car_04_1"]
	var bay := 3.0
	var count := int(area.size.y / bay)
	for i in count:
		var z: float = area.position.y + (i + 0.5) * bay
		_box("BayLine", Vector3(5.5, 0.02, 0.1), Vector3(area.position.x + 3.0, 0.0, z - bay / 2.0), PAINT)
		if i % 3 == 2:
			continue  # an empty bay now and then
		var car := Models.city(cars[i % cars.size()])
		var size := Models.bounds(car).size
		if size.z > size.x:
			car.rotation.y = PI / 2.0
		car.position = Vector3(area.position.x + 3.0, 0.0, z)
		add_child(car)


## The front office on the west side, its glass entrance and WAREHOUSE sign facing the hall.
func _office(at: Vector3) -> void:
	_box("Office", Vector3(12.0, 7.0, 20.0), at + Vector3(6.0, 3.5, 0), Color8(96, 100, 110))
	_box("OfficeGlass", Vector3(0.2, 4.5, 13.0), at + Vector3(12.05, 2.8, 0), GLASS)
	_box("OfficeRoofTrim", Vector3(12.6, 0.5, 20.6), at + Vector3(6.0, 7.2, 0), Color8(60, 62, 70))
	_box("Canopy", Vector3(3.0, 0.25, 8.0), at + Vector3(13.5, 3.4, 0), Color8(60, 62, 70))
	var label := Label3D.new()
	label.text = "WAREHOUSE"
	label.font_size = 160
	label.pixel_size = 0.012
	label.outline_size = 0
	label.position = at + Vector3(12.2, 5.9, 0)
	label.rotation.y = PI / 2.0
	add_child(label)


## Fence posts and two rails round the site, with a gap at each truck gate.
func _fence(site: Rect2, north_gates: Array, south_gates: Array) -> void:
	for edge in [[site.position.y, north_gates], [site.end.y, south_gates]]:
		var z: float = edge[0]
		var x := site.position.x
		while x < site.end.x:
			var x2 := minf(x + 3.0, site.end.x)
			var open := false
			for gate: Vector2 in edge[1]:
				if x >= gate.x - 0.01 and x2 <= gate.y + 0.01:
					open = true
			if not open:
				_box("Post", Vector3(0.12, 1.8, 0.12), Vector3(x, 0.9, z), FENCE)
				for y in [0.6, 1.5]:
					_box("Rail", Vector3(x2 - x, 0.06, 0.06), Vector3((x + x2) / 2.0, y, z), FENCE)
			x = x2
	for x in [site.position.x, site.end.x]:
		var z: float = site.position.y
		while z < site.end.y:
			var z2 := minf(z + 3.0, site.end.y)
			_box("Post", Vector3(0.12, 1.8, 0.12), Vector3(x, 0.9, z), FENCE)
			for y in [0.6, 1.5]:
				_box("Rail", Vector3(0.06, 0.06, z2 - z), Vector3(x, y, (z + z2) / 2.0), FENCE)
			z = z2


## Rows of trees on the grass strips either side of the site, outside the fence.
func _trees(site: Rect2) -> void:
	var groups := ["Block_4/Trees", "Block_1/Trees_2"]
	var n := 0
	for x in [site.position.x - VERGE / 2.0, site.end.x + VERGE / 2.0]:
		var z := site.position.y + 10.0
		while z < site.end.y - 10.0:
			var trees := Models.city(groups[n % groups.size()])
			var size := Models.bounds(trees).size
			if size.x > size.z:
				trees.rotation.y = PI / 2.0
			trees.position = Vector3(x, 0, z)
			add_child(trees)
			z += 22.0
			n += 1
	# Along the north and south verges, clear of the gates and signs.
	for z in [site.position.y - VERGE / 2.0, site.end.y + VERGE / 2.0]:
		var x := site.position.x + 50.0
		while x < site.end.x - 50.0:
			var trees := Models.city(groups[n % groups.size()])
			var size := Models.bounds(trees).size
			if size.z > size.x:
				trees.rotation.y = PI / 2.0
			trees.position = Vector3(x, 0, z)
			add_child(trees)
			x += 26.0
			n += 1


## Low clipped hedges inside the fence, as round the yard in the reference picture; open at the
## gates and wherever trucks drive.
func _hedges(site: Rect2) -> void:
	var green := Materials.foliage(Color8(60, 128, 52), Color8(96, 160, 60))
	for z in [site.position.y + 1.0, site.end.y - 1.0]:
		var north: bool = z < site.get_center().y
		var from: float = site.position.x + (GATE + 2.0 if north else 1.0)
		var to: float = site.end.x - (1.0 if north else GATE + 2.0)
		var hedge := _box("Hedge", Vector3(to - from, 1.1, 1.2), Vector3((from + to) / 2.0, 0.55, z), Color.WHITE)
		hedge.material_override = green
	for x in [site.position.x + 1.0, site.end.x - 1.0]:
		var hedge := _box("Hedge", Vector3(1.2, 1.1, site.size.y - 4.0), Vector3(x, 0.55, site.get_center().y), Color.WHITE)
		hedge.material_override = green


func _sign(text: String, colour: Color, at: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = deg_to_rad(45.0)
	add_child(holder)
	for dx in [-2.2, 2.2]:
		_box("SignPost", Vector3(0.2, 3.0, 0.2), Vector3(dx, 1.5, 0), Models.STEEL, holder)
	_box("SignPanel", Vector3(6.0, 2.6, 0.15), Vector3(0, 3.8, 0), colour, holder)
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.009
	label.outline_size = 0
	label.position = Vector3(0, 3.8, 0.09)
	holder.add_child(label)


func _box(node_name: String, size: Vector3, at: Vector3, colour: Color, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = Models.material(colour)
	instance.position = at
	(parent if parent else self).add_child(instance)
	return instance
