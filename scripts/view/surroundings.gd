class_name Surroundings
extends Node3D
## Everything outside the terminal building, after the reference picture:
## the truck yard, a road on each truck side, a staff car park and office,
## fences, big direction signs and city blocks around the site.
## Only scenery: nothing here takes part in the simulation.

const GRASS := Color8(98, 150, 74)
const ASPHALT := Color8(58, 60, 64)
const PAINT := Color8(235, 235, 225)
const FENCE := Color8(30, 32, 36)
const GLASS := Color8(70, 110, 140)
const ROAD_WIDTH := 7.0
const SIDEWALK := 3.0

var layout: TerminalLayout


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	var s := TerminalLayout.CELL_SIZE
	var w := layout.width * s
	var h := layout.height * s
	# Site: the yard reaches 20 m past each door wall, 16 m past each side wall.
	var site := Rect2(-16.0, -20.0, w + 32.0, h + 40.0)
	_box("Grass", Vector3(420, 0.2, 420), Vector3(w / 2.0, -0.3, h / 2.0), GRASS)
	_box("Yard", Vector3(site.size.x, 0.2, site.size.y), Vector3(site.get_center().x, -0.11, site.get_center().y), ASPHALT)
	var north := site.position.y
	var south := site.end.y
	_street(north - SIDEWALK, -1)
	_street(south + SIDEWALK, 1)
	_car_park(Rect2(site.position.x + 1.0, 4.0, 13.0, h - 8.0))
	_office(Vector3(w + 3.0, 0, h - 10.0))
	_fence(site, [Vector2(site.position.x, site.position.x + 10.0)], [Vector2(site.end.x - 10.0, site.end.x)])
	_trees(site)
	_sign("INBOUND\nDELIVERY  →", Color8(28, 78, 170), Vector3(site.position.x + 5.0, 0, north + 4.0))
	_sign("OUTBOUND\nDISPATCH  →", Color8(190, 30, 36), Vector3(site.end.x - 5.0, 0, south - 4.0))
	_city_row(north - SIDEWALK * 2.0 - ROAD_WIDTH, -1, w)
	_city_row(south + SIDEWALK * 2.0 + ROAD_WIDTH, 1, w)


## A road along X with a sidewalk on both sides. edge_z: where the road meets the site-side sidewalk.
## side: -1 when the road lies north of the site (towards -Z), 1 when south.
## Road-kit pieces span x..x+4 and z-depth..z from their origin, so each goes at its +Z edge.
func _street(edge_z: float, side: int) -> void:
	var road_far := edge_z + side * ROAD_WIDTH
	for i in range(-24, 34):
		var x := i * 4.0
		var road_z := maxf(edge_z, road_far)
		_piece("SM_Street_Road_Straight_4m_A", Vector3(x, 0.0, road_z))
		_piece("SM_Street_Mark_Straight_4m_A", Vector3(x, 0.01, road_z))
		_piece("SM_Street_Sidewalk_3m_4m_A", Vector3(x, 0.0, maxf(edge_z, edge_z - side * SIDEWALK)), side == 1)
		_piece("SM_Street_Sidewalk_3m_4m_A", Vector3(x, 0.0, maxf(road_far, road_far + side * SIDEWALK)), side == -1)


## Places a road-kit piece; flip turns it half round about its own middle (kerb on the other side).
func _piece(file: String, at: Vector3, flip := false) -> void:
	var piece := Models.road(file)
	if flip:
		var box := Models.bounds(piece)
		var holder := Node3D.new()
		holder.position = at + Vector3(box.get_center().x, 0, box.get_center().z)
		holder.rotation.y = PI
		piece.position = -Vector3(box.get_center().x, 0, box.get_center().z)
		holder.add_child(piece)
		add_child(holder)
	else:
		piece.position = at
		add_child(piece)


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


func _office(at: Vector3) -> void:
	_box("Office", Vector3(9.0, 5.0, 12.0), at + Vector3(4.5, 2.5, 0), Color8(110, 114, 122))
	_box("OfficeGlass", Vector3(0.1, 3.0, 8.0), at + Vector3(9.05, 2.0, 0), GLASS)
	_box("OfficeRoofTrim", Vector3(9.4, 0.4, 12.4), at + Vector3(4.5, 5.2, 0), Color8(70, 72, 78))
	var label := Label3D.new()
	label.text = "WAREHOUSE"
	label.font_size = 96
	label.pixel_size = 0.012
	label.outline_size = 0
	label.position = at + Vector3(9.15, 4.2, 0)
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


func _trees(site: Rect2) -> void:
	var groups := ["Block_4/Trees", "Block_1/Trees_2"]
	var spots := [
		Vector3(site.end.x - 4.0, 0, site.position.y + 12.0),
		Vector3(site.end.x - 4.0, 0, site.position.y + 30.0),
		Vector3(site.position.x + 4.0, 0, site.end.y - 8.0),
		Vector3(site.end.x + 8.0, 0, site.get_center().y),
		Vector3(site.position.x - 8.0, 0, site.get_center().y),
	]
	for i in spots.size():
		var trees := Models.city(groups[i % groups.size()])
		var size := Models.bounds(trees).size
		if size.x > size.z:
			trees.rotation.y = PI / 2.0  # rows of trees run along the fence
		trees.position = spots[i]
		add_child(trees)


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


## A row of city blocks beyond a road. edge_z: the outer edge of the far sidewalk.
func _city_row(edge_z: float, side: int, site_width: float) -> void:
	var blocks := ["Block_2", "Block_4", "Block_3", "Block_2", "Block_4"]
	var x := site_width / 2.0 - 2.0 * 26.0
	for name in blocks:
		var block := Models.city(name)
		var size := Models.bounds(block).size
		block.position = Vector3(x, 0.0, edge_z + side * (size.z / 2.0 + 1.0))
		if side == 1:
			block.rotation.y = PI
		add_child(block)
		x += 26.0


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
