class_name RailView
extends QuayView
## The rail terminal, built from RailLayout: two tracks, the platform with a crew at every wagon, the bays for
## 53 ft trucks and vans, and the road to the town. Part of the town in every shift, as scenery only
## (scenery = true) while another place is played.

const CARRY_FROM := 0.4  ## a crew's round: first back to the wagon, from here on out again with a pallet
const BALLAST := Color8(138, 130, 120)
const PLATE := 2.6  ## metres of the plate from the wagon's floor down to the platform

var _crews: Array[Dictionary] = []  ## per wagon {worker, load, alarm}


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	_templates()
	_inst.register_box("deck", Materials.surface("hall_floor", DECK_COLOUR, 0.125))
	_inst.register_box("yard", Materials.surface("asphalt", Color.WHITE, 0.25))
	_inst.register_box("tyre", Models.material(Color8(34, 34, 38)))
	_inst.register_box("white", Models.material(Color8(238, 238, 232)))
	_inst.register_box("ballast", Models.material(BALLAST))
	_inst.register_box("sleeper", Models.material(Color8(96, 78, 62)))
	_inst.register_box("rail", Models.material(Models.STEEL))
	_inst.register_box("landing", Models.material(Color8(222, 150, 84)))
	_make_ground()
	_make_tracks()
	for i in layout.staging_cells.size():
		var cell := layout.staging_cells[i]
		_make_staging(cell)
		if i < (layout as RailLayout).landing:
			_inst.add_box("landing", layout.cell_to_world(cell), Vector3(1.9, 0.015, 1.9), 0.0, 0.0, 0.0, false)
	for i in layout.outbound_doors.size():
		_make_rail_bay(layout.outbound_doors[i], i)
	for cell in layout.forklift_homes:
		_make_home(cell)
	_make_station_house()
	for i in RailLayout.WAGONS:
		_make_crew(i)
	if not scenery:
		_make_charger()
		_make_market(layout.market_cell)
	_inst.build(self)


## Poses the crews: back to the wagon empty-handed, then down the plate with the next pallet.
func sync(harbour: HarbourSim, _delta: float) -> int:
	var sim := harbour as RailSim
	for i in _crews.size():
		var crew: Dictionary = _crews[i]
		var cargo: Array[Pallet] = []
		if sim.ship != null:
			cargo = RailSim.wagon_cargo(sim.ship, i)
		var stuck := sim.inbound_doors[0].is_jammed and sim.stuck_wagon == i
		crew.alarm.visible = stuck and Time.get_ticks_msec() % 900 < 600
		var top := RailLayout.wagon_at(i) + Vector3(0, RailModels.FLOOR, 0)
		var square := sim.wagon_square(i)
		var foot := layout.cell_to_world(layout.staging_cells[square if square >= 0 else i * RailLayout.SQUARES + 1])
		var at := foot + Vector3(0, 0, -0.6)
		var p := sim.wagon_progress(i)
		crew.load.visible = false
		if not cargo.is_empty() and sim.moor_left == 0:
			if stuck:
				at = Vector3(top.x + 2.0, 0, layout.origin.z + 0.7)
			elif p < CARRY_FROM:
				at = _on_plate(foot, top, p / CARRY_FROM)
			else:
				var down := (p - CARRY_FROM) / (1.0 - CARRY_FROM)
				crew.load.visible = true
				crew.load.position = _on_plate(foot, top, 1.0 - down) + Vector3(0, 0.6, 0)
				crew.load.material_override = _colour(cargo[0].route)
				at = _on_plate(foot, top, minf(1.0 - down + 0.28, 1.0))
		crew.worker.position = at
	return 0


## From a landing square (0) up the plate into the wagon (1).
func _on_plate(foot: Vector3, top: Vector3, t: float) -> Vector3:
	var edge := RailLayout.TRACK_Z + 1.4
	var z := lerpf(foot.z, top.z, t)
	var up := clampf((edge + PLATE - z) / PLATE, 0.0, 1.0)
	return Vector3(lerpf(foot.x, top.x, smoothstep(0.0, 0.6, t)), top.y * up, z)


## Is a floor point at the train or its landing squares (clicks)?
func on_crane(point: Vector3) -> bool:
	return absf(point.x - RailModels.middle_x() - 6.0) < 34.0 and point.z > RailLayout.TRACK_Z - 2.5 and point.z < layout.origin.z + 1.5


# ------------------------------------------------------------------ parts


func _make_ground() -> void:
	var r := RailLayout.area()
	var o := layout.origin
	var work := layout.height * TerminalLayout.CELL_SIZE  # the forklifts' part
	_inst.add_box("deck", Vector3(r.get_center().x, -0.3, o.z + work / 2.0 - 0.5), Vector3(r.size.x, 0.3, work + 1.0))
	var yard := r.size.y - work
	_inst.add_box("yard", Vector3(r.get_center().x, -0.3, o.z + work + yard / 2.0), Vector3(r.size.x, 0.3, yard), 0.0, 0.0, 0.0, false)
	# The south main road goes on to the yard.
	var road_z := RailLayout.TOWN_CORNER.y
	var from := r.position.x
	var to := RailLayout.TOWN_CORNER.x
	_inst.add_box("yard", Vector3((from + to) / 2.0, -0.3, road_z), Vector3(to - from, 0.3, WorldMap.MAIN_HALF * 2.0), 0.0, 0.0, 0.0, false)
	for dz: float in [-0.15, 0.15]:
		_inst.add_box("line", Vector3((r.end.x + to) / 2.0, 0.0, road_z + dz), Vector3(to - r.end.x, 0.02, 0.12), 0.0, 0.0, 0.0, false)
	var x := r.end.x
	while x < to - 4.0:
		for dz: float in [-3.75, -7.25, 3.75, 7.25]:
			_inst.add_box("white", Vector3(x + 2.0, 0.0, road_z + dz), Vector3(3.0, 0.02, 0.15), 0.0, 0.0, 0.0, false)
		x += 9.0
	# The platform's edge, the line between forklifts and trucks, a low wall on the field side.
	_inst.add_box("line", Vector3(r.get_center().x, 0.0, o.z + 0.1), Vector3(r.size.x, 0.03, 0.3), 0.0, 0.0, 0.0, false)
	_inst.add_box("line", Vector3(o.x + layout.width, 0.0, o.z + work - 0.2), Vector3(layout.width * 2.0, 0.03, 0.2), 0.0, 0.0, 0.0, false)
	_inst.add_box("white", Vector3(r.position.x + 0.2, 0.0, (o.z + road_z + WorldMap.MAIN_HALF) / 2.0), Vector3(0.4, 0.8, road_z + WorldMap.MAIN_HALF - o.z))
	_inst.add_box("white", Vector3((from + to) / 2.0, 0.0, road_z + WorldMap.MAIN_HALF), Vector3(to - from, 0.5, 0.3))


## The platform track, the passing track north of it, the crossover and a buffer stop.
func _make_tracks() -> void:
	var z := RailLayout.TRACK_Z
	var east := RailLayout.area().end.x + 9.0
	var west := RailTraffic.TRAIN_EDGE - 40.0
	var split := RailTraffic.SWITCH
	_inst.add_box("ballast", Vector3((west + east) / 2.0, -0.25, z), Vector3(east - west, 0.2, 3.4), 0.0, 0.0, 0.0, false)
	_inst.add_box("ballast", Vector3((west + split.x) / 2.0, -0.26, z - RailTraffic.PASSING / 2.0), Vector3(split.x - west, 0.2, RailTraffic.PASSING + 3.4), 0.0, 0.0, 0.0, false)
	var at := split.x
	while at < split.y - 0.1:  # narrower along the crossover
		var off := RailTraffic.passing_offset(at + 1.0)
		_inst.add_box("ballast", Vector3(at + 1.0, -0.26, z - off / 2.0), Vector3(2.0, 0.2, off + 3.4), 0.0, 0.0, 0.0, false)
		at += 2.0
	for dz: float in [-0.75, 0.75]:
		_inst.add_box("rail", Vector3((west + east) / 2.0, -0.05, z + dz), Vector3(east - west, 0.14, 0.1), 0.0, 0.0, 0.0, false)
		_inst.add_box("rail", Vector3((west + split.x) / 2.0, -0.05, z - RailTraffic.PASSING + dz), Vector3(split.x - west, 0.14, 0.1), 0.0, 0.0, 0.0, false)
		var x := split.x
		while x < split.y - 0.1:
			var a := Vector3(x, -0.05, z - RailTraffic.passing_offset(x) + dz)
			var b := Vector3(x + 4.0, -0.05, z - RailTraffic.passing_offset(x + 4.0) + dz)
			_inst.add_box("rail", (a + b) / 2.0, Vector3(a.distance_to(b) + 0.05, 0.14, 0.1), atan2(a.z - b.z, b.x - a.x), 0.0, 0.0, false)
			x += 4.0
	var s := -460.0
	while s < east - 0.5:
		_inst.add_box("sleeper", Vector3(s, -0.06, z), Vector3(0.28, 0.06, 2.5), 0.0, 0.0, 0.0, false)
		if s < split.y:
			_inst.add_box("sleeper", Vector3(s, -0.06, z - RailTraffic.passing_offset(s)), Vector3(0.28, 0.06, 2.5), 0.0, 0.0, 0.0, false)
		s += 1.0
	_inst.add_box("tyre", Vector3(east - 0.8, 0.0, z), Vector3(0.6, 1.1, 2.4))
	_inst.add_box("line", Vector3(east - 1.15, 0.7, z), Vector3(0.1, 0.35, 2.4))


## A bay south of its cell, framed in its route's colour: 19 m for a truck, 8 m for a van.
func _make_rail_bay(cell: Vector2i, route: int) -> void:
	var key := "route %d" % route
	_inst.register_box(key, Models.material(ROUTES[route].colour))
	var at := layout.cell_to_world(cell)
	var length := 19.0 if RailSim.is_truck(route) else 8.0
	for dx: float in [-1.9, 1.9]:
		_inst.add_box(key, at + Vector3(dx, 0.0, 1.2 + length / 2.0), Vector3(0.22, 0.03, length), 0.0, 0.0, 0.0, false)
	_inst.add_box(key, at, Vector3(1.8, 0.03, 1.8), 0.0, 0.0, 0.0, false)
	for dx: float in [-2.3, 2.3]:
		_inst.add_box("line", at + Vector3(dx, 0, 1.2), Vector3(0.3, 1.0, 0.3))


func _make_station_house() -> void:
	var at := Vector3(RailLayout.area().end.x - 4.0, 0, layout.origin.z + 7.0)
	_inst.register_box("house", Materials.facade(Color8(176, 92, 70), Color8(60, 88, 120), 3.2))
	_inst.add_box("house", at, Vector3(6.0, 6.4, 11.0))
	_inst.add_box("tyre", at + Vector3(0, 6.4, 0), Vector3(6.8, 0.4, 11.8))
	var sign := _label("RAIL TERMINAL", at + Vector3(0, 8.4, 0), Color.WHITE)
	sign.pixel_size = 0.02
	sign.no_depth_test = false
	for n in 4:
		for k in 3 + n % 3:
			_inst.add("pallet", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.6), Vector3(at.x - 1.5 + (n % 2) * 2.4, k * 0.1, at.z + 9.0 + n * 1.6)))


## One worker in a hard hat with the pallet they bring down, the plate they use and the stuck door's alarm.
func _make_crew(wagon: int) -> void:
	var at := RailLayout.wagon_at(wagon)
	var edge := RailLayout.TRACK_Z + 1.4
	var plate := _part(self, Vector3(at.x, RailModels.FLOOR / 2.0, edge + PLATE / 2.0), Vector3(1.7, 0.08, sqrt(PLATE * PLATE + RailModels.FLOOR * RailModels.FLOOR)), Models.material(Models.STEEL))
	plate.rotation.x = atan2(RailModels.FLOOR, PLATE)
	var worker := Node3D.new()
	worker.position = Vector3(at.x, 0, layout.origin.z + 1.0)
	add_child(worker)
	var vest := Models.material(Color8(255, 130, 30))
	_part(worker, Vector3(0, 0.42, 0), Vector3(0.36, 0.84, 0.28), Models.material(Color8(44, 62, 96)))
	_part(worker, Vector3(0, 1.12, 0), Vector3(0.52, 0.62, 0.34), vest)
	_part(worker, Vector3(0, 1.57, 0), Vector3(0.28, 0.28, 0.28), Models.material(Color8(206, 156, 120)))
	_part(worker, Vector3(0, 1.75, 0), Vector3(0.38, 0.14, 0.38), Models.material(Models.SAFETY_YELLOW))
	for x: float in [-0.32, 0.32]:
		_part(worker, Vector3(x, 1.15, 0.2), Vector3(0.13, 0.14, 0.5), vest)
	var load := _part(self, worker.position, Vector3(1.2, 1.1, 1.2), vest)
	load.visible = false
	var alarm := _part(self, at + Vector3(0, RailModels.FLOOR + 2.4, 0), Vector3(0.8, 0.8, 0.8), Models.material(Color8(240, 40, 30)))
	alarm.visible = false
	_crews.append({"worker": worker, "load": load, "alarm": alarm})
