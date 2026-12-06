class_name SimView
extends Node
## Runs the Simulation (the 2D game's rules, scripts/sim/) and shows it in the 3D terminal.
##
## The clock: the simulation advances whole seconds; `speed` simulated seconds pass per real
## second, and forklifts are drawn between steps along the cells they drove. Trucks follow the
## simulation's events through TruckTraffic: inbound trucks set off from the map edge early enough
## to reach the gate queue at their arrival time, dock when the simulation docks them and leave when
## empty; each outbound door always has a truck, which leaves at its deadline while the next one waits
## at the gate. Pallets appear in their staging slot when unloaded, as in the 2D game.
##
## Controls (the 2D game's, on keys the camera leaves free):
##   Space / P  pause            + / -  faster / slower      M  market (1, 2, 3 buy)
##   click a forklift, then the charging station (or C): charge or repair it
##   click a forklift, then an exit door: it only carries that route; F releases it
##   click a jammed door: repair it          click a waiting truck, then a delivery door: dock it
##   G  door assignment (FCFS, greedy, Hungarian, manual)     Tab  dispatch rule
##   N  new shift      L  next difficulty      H  help      Esc  clear the selection

const SPEEDS := [1.0, 5.0, 10.0, 30.0, 60.0, 120.0]
const SHIFT_START_H := 6
const PICK_PIXELS := 48.0
const DOOR_MODES := ["fcfs", "greedy", "hungarian", "manual"]
const DIFFICULTY_TITLES := {"easy": "Easy", "normal": "Normal", "rush_hour": "Rush hour"}
const TAG_COLOURS := {"ok": Color8(140, 240, 150), "low": Color8(255, 200, 60), "empty": Color8(255, 90, 80)}

var sim: Simulation
var layout: TerminalLayout
var terminal: TerminalView
var traffic: TruckTraffic
var difficulty := "normal"
var seed_value := 1
var door_mode := "greedy"
var rule_name := "edd"
var speed_index := 2
var speed_override := 0.0  ## when > 0, replaces the chosen speed (screenshots)
var paused := false
var market_open := false
var selected := -1  ## forklift index
var selected_truck := ""  ## TruckTraffic key of a waiting inbound truck

var _acc := 0.0  ## part of the next simulated second already shown
var _cursor := 0  ## events already shown
var _trails: Array = []  ## per forklift: the cells it drove in the last step, start first
var _sent_inbound := 0  ## schedule trucks already sent from the map edge
var _sent_outbound := {}  ## route -> deadline whose replacement truck is on its way
var _route_materials: Array[StandardMaterial3D] = []
var _pallets: MultiMeshInstance3D
var _boxes: MultiMeshInstance3D
var _door_labels := {}  ## "side:door" -> Label3D
var _ring: MeshInstance3D
var _hud: Label
var _side: Label
var _news: Label
var _centre: PanelContainer
var _centre_text: Label
var _help := true
var _news_lines: Array[Dictionary] = []  ## {text, until}
var _refresh := 0.0
var _shown_now := -1


func setup(terminal_layout: TerminalLayout, terminal_view: TerminalView, truck_traffic: TruckTraffic) -> void:
	layout = terminal_layout
	terminal = terminal_view
	traffic = truck_traffic
	for r in TerminalView.ROUTES:
		var m := StandardMaterial3D.new()
		m.albedo_color = r.colour
		m.roughness = 0.8
		_route_materials.append(m)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			difficulty = arg.trim_prefix("--difficulty=")
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--doors="):
			door_mode = arg.trim_prefix("--doors=")
		elif arg.begins_with("--rule="):
			rule_name = arg.trim_prefix("--rule=")
	_make_staging()
	_make_door_labels()
	_make_ring()
	_make_hud()
	new_shift()


## Starts a shift: a fresh simulation, trucks, forklifts and HUD.
func new_shift() -> void:
	sim = Simulation.new(ScenarioConfig.game(difficulty, seed_value), _door_strategy(), DispatchRules.make(rule_name), layout)
	sim.auto_doors = door_mode != "manual"
	_acc = 0.0
	_cursor = 0
	_sent_inbound = 0
	_sent_outbound.clear()
	_shown_now = -1
	market_open = false
	paused = false
	_select(-1)
	selected_truck = ""
	_news_lines.clear()
	traffic.clear()
	for node in terminal.forklifts:
		node.queue_free()
	terminal.forklifts.clear()
	_trails.clear()
	for f in sim.forklifts:
		_add_forklift_node(f)
	for door in sim.outbound_doors:
		traffic.spawn_docked(1, door.id, _out_key(door.truck), _out_colour(door.id))
	_say("%s shift: %d forklifts. Load every pallet before its truck leaves." % [DIFFICULTY_TITLES[difficulty], sim.forklifts.size()])
	_update_scene()


func _process(delta: float) -> void:
	if sim == null:
		return
	var speed := current_speed()
	traffic.time_scale = speed
	if speed > 0.0 and not sim.finished:
		_acc += delta * speed
		var steps := 0
		while _acc >= 1.0 and not sim.finished and steps < 400:
			_record_starts()
			sim.step()
			_acc -= 1.0
			steps += 1
			for i in sim.forklifts.size():
				_trails[i].append_array(sim.forklifts[i].moved)
			_play_events()
		if steps >= 400:
			_acc = 0.0  # the computer cannot keep up: drop the backlog rather than stall
		_send_trucks()
	if sim.finished:
		_acc = 0.0
	for i in sim.forklifts.size():
		_pose(i, delta)
	for text in sim.notices:
		_say(text, 7000)
	sim.notices.clear()
	if sim.now != _shown_now:
		_update_scene()
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.25
		terminal.station.update(sim)
		_update_door_labels()
		_update_hud()


## Simulated seconds per real second now: 0 while paused, in the market or after the shift.
func current_speed() -> float:
	if paused or market_open or sim.finished:
		return 0.0
	return speed_override if speed_override > 0.0 else SPEEDS[speed_index]


func clock_text(seconds: int) -> String:
	var minutes := SHIFT_START_H * 60 + seconds / 60
	return "%02d:%02d" % [minutes / 60, minutes % 60]


# ------------------------------------------------------------------ simulation to scene


func _record_starts() -> void:
	for i in sim.forklifts.size():
		var f := sim.forklifts[i]
		_trails[i] = [f.position]


func _play_events() -> void:
	while _cursor < sim.events.size():
		var e: Dictionary = sim.events[_cursor]
		_cursor += 1
		match e.event:
			"DOCKED":
				traffic.dock(-1, _in_key(e.truck_id), e.door_id, traffic.inbound_colour())
				if selected_truck == _in_key(e.truck_id):
					selected_truck = ""
			"TRUCK_EMPTY":
				traffic.depart(-1, e.door_id)
			"TRUCK_DEPARTED":
				traffic.depart(1, e.door_id)
				var truck := sim.outbound_truck(e.door_id)
				traffic.dock(1, _out_key(truck), e.door_id, _out_colour(e.door_id))
				_say("Route %d truck left at %s with %d pallets" % [e.door_id + 1, clock_text(e.sim_time_s), e.pallets])
			"FORKLIFT_BOUGHT":
				_add_forklift_node(sim.forklifts[e.forklift_id])


## Trucks set off from the map edge early, to be at the gate when the simulation needs them.
func _send_trucks() -> void:
	var lead_in := traffic.approach_time(-1) + 5.0
	var schedule := sim.arrivals.schedule
	while _sent_inbound < schedule.size() and schedule[_sent_inbound].arrival_s - lead_in <= sim.now:
		traffic.approach(-1, _in_key(schedule[_sent_inbound].id), traffic.inbound_colour())
		_sent_inbound += 1
	var lead_out := traffic.approach_time(1) + 5.0
	for door in sim.outbound_doors:
		var truck: OutboundTruck = door.truck
		if _sent_outbound.get(door.id, -1) == truck.deadline_s:
			continue
		if truck.deadline_s - lead_out <= sim.now and truck.deadline_s < sim.config.shift_seconds:
			_sent_outbound[door.id] = truck.deadline_s
			traffic.approach(1, "o%d@%d" % [door.id, truck.deadline_s + sim.config.departure_interval_s], _out_colour(door.id))


func _in_key(truck_id: int) -> String:
	return "i%d" % truck_id


## Outbound trucks are known by route and deadline: the replacement is sent before it exists.
func _out_key(truck: OutboundTruck) -> String:
	return "o%d@%d" % [truck.route, truck.deadline_s]


func _out_colour(route: int) -> String:
	return TerminalView.ROUTES[route % TerminalView.ROUTES.size()].truck


func _add_forklift_node(f: Forklift) -> void:
	var node := terminal.add_forklift(f.position, f.id)
	var tag: Label3D = node.get_node("Tag")
	tag.fixed_size = true  # one size on screen at every zoom
	tag.pixel_size = 0.0011
	node.position = layout.cell_to_world(f.position)
	_trails.append([f.position])


## Places a forklift model: along the cells driven in the last step, or at the charging station.
func _pose(i: int, delta: float) -> void:
	var f := sim.forklifts[i]
	var node := terminal.forklifts[i]
	var spot := sim.station_spot(f)
	var target: Vector3
	var yaw := node.rotation.y
	if spot >= 0:
		target = terminal.station.spot_position(spot)
		yaw = terminal.station.spot_yaw(spot)
		node.position = node.position.move_toward(target, maxf(8.0 * delta, node.position.distance_to(target) * minf(1.0, 6.0 * delta)))
	else:
		var trail: Array = _trails[i]
		var t := clampf(_acc, 0.0, 1.0) * (trail.size() - 1)
		var k := mini(int(t), trail.size() - 2)
		if trail.size() < 2:
			target = layout.cell_to_world(f.position)
		else:
			var a := layout.cell_to_world(trail[k])
			var b := layout.cell_to_world(trail[k + 1])
			target = a.lerp(b, t - k)
			if a != b:
				yaw = atan2(b.x - a.x, b.z - a.z)
		node.position = target
	node.rotation.y = lerp_angle(node.rotation.y, yaw, clampf(12.0 * delta, 0.0, 1.0))
	var load: Node3D = node.get_node("Load")
	load.visible = f.carried != null
	if f.carried != null:
		(load.get_child(1) as MeshInstance3D).material_override = _route_materials[f.carried.route % _route_materials.size()]
	var tag: Label3D = node.get_node("Tag")
	var level := sim.level(f)
	var status := "%d%%" % roundi(level * 100.0)
	match f.state:
		Forklift.State.DOWN:
			status = "BROKEN" if f.broken else "FLAT"
		Forklift.State.CHARGING:
			status += (" repair" if f.broken else " +") if sim.is_charging(f) else " wait"
		Forklift.State.TO_CHARGER:
			status += " >charger"
	if f.charge_requested:
		status += " >charger"
	if sim.forklift_routes.has(f.id):
		status += " R%d" % (sim.forklift_routes[f.id] + 1)
	tag.text = "F%d %s" % [f.id + 1, status]
	tag.modulate = TAG_COLOURS.ok if level > 0.5 else (TAG_COLOURS.low if level > 0.2 else TAG_COLOURS.empty)
	if f.state == Forklift.State.DOWN:
		tag.modulate = TAG_COLOURS.empty
	if i == selected:
		_ring.position = node.position + Vector3(0, 0.05, 0)


## Staged pallets, coloured by route.
func _update_scene() -> void:
	_shown_now = sim.now
	var pallets := _pallets.multimesh
	var boxes := _boxes.multimesh
	for slot in sim.staging.capacity:
		var p := sim.staging.pallet_at(slot)
		var at := layout.cell_to_world(sim.staging.cells[slot])
		if p == null:
			pallets.set_instance_transform(slot, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), at))
			boxes.set_instance_transform(slot, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), at))
		else:
			pallets.set_instance_transform(slot, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.08, 0)))
			boxes.set_instance_transform(slot, Transform3D(Basis(Vector3.UP, (p.id % 4) * 0.2), at + Vector3(0, 0.62, 0)))
			boxes.set_instance_color(slot, TerminalView.ROUTES[p.route % TerminalView.ROUTES.size()].colour)


func _make_staging() -> void:
	var count := layout.staging_cells.size()
	_pallets = _multimesh(Vector3(1.2, 0.15, 1.2), Models.material(Models.WOOD), count)
	var box_mat := StandardMaterial3D.new()
	box_mat.vertex_color_use_as_albedo = true
	box_mat.roughness = 0.85
	_boxes = _multimesh(Vector3(1.05, 0.95, 1.05), box_mat, count, true)


func _multimesh(size: Vector3, material: Material, count: int, colours := false) -> MultiMeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colours
	mm.mesh = mesh
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	terminal.add_child(node)
	return node


func _make_door_labels() -> void:
	for side in [-1, 1]:
		var doors := layout.inbound_doors if side < 0 else layout.outbound_doors
		for i in doors.size():
			var label := Label3D.new()
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.fixed_size = true
			label.pixel_size = 0.0012
			label.font_size = 40
			label.outline_size = 12
			label.no_depth_test = true
			label.position = layout.cell_to_world(doors[i]) + Vector3(0, 8.5, -side * 4.0)
			terminal.add_child(label)
			_door_labels["%d:%d" % [side, i]] = label


## Above every door: what is docked there, the outbound deadlines, and jams.
func _update_door_labels() -> void:
	for door in sim.inbound_doors:
		var label: Label3D = _door_labels["-1:%d" % door.id]
		var truck := door.truck as InboundTruck
		label.text = "IN %d  %s" % [door.id + 1, "%d pallets left" % truck.pallets.size() if truck != null else "free"]
		label.modulate = Color8(150, 200, 255)
		_jam_text(label, door)
	for door in sim.outbound_doors:
		var label: Label3D = _door_labels["1:%d" % door.id]
		var truck: OutboundTruck = door.truck
		label.text = "ROUTE %d  leaves %s  %d loaded" % [door.id + 1, clock_text(truck.deadline_s), truck.pallets.size()]
		label.modulate = TerminalView.ROUTES[door.id % TerminalView.ROUTES.size()].colour.lightened(0.35)
		_jam_text(label, door)


func _jam_text(label: Label3D, door: DockDoor) -> void:
	if door.is_jammed:
		label.text += "\nJAMMED until %s: click to repair (%d cr)" % [clock_text(door.jammed_until), sim.config.door_repair_cost]
		label.modulate = TAG_COLOURS.empty


# ------------------------------------------------------------------ input


func _unhandled_input(event: InputEvent) -> void:
	if sim == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _click(event.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if _key(event):
			get_viewport().set_input_as_handled()


func _key(event: InputEventKey) -> bool:
	if market_open:
		match event.keycode:
			KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3:
				var index: int = (event.keycode - KEY_1) if event.keycode <= KEY_3 else (event.keycode - KEY_KP_1)
				var item: Dictionary = sim.market()[index]
				if sim.upgrades[item.key] >= item.limit:
					_say(item.name + " is sold out")
				elif not sim.buy(item.key):
					_say("%s costs %d credits; you have %d" % [item.name, item.price, sim.credits])
				_play_events()  # a bought forklift joins at once
			KEY_M, KEY_ESCAPE:
				market_open = false
			_:
				return false
		_update_hud()
		return true
	match event.keycode:
		KEY_SPACE, KEY_P:
			paused = not paused
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			speed_index = mini(speed_index + 1, SPEEDS.size() - 1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			speed_index = maxi(speed_index - 1, 0)
		KEY_M:
			_open_market()
		KEY_C:
			if selected >= 0:
				_send_selected()
		KEY_F:
			if selected >= 0:
				sim.assign_forklift(sim.forklifts[selected], -1)
				_say("F%d works for every route again" % (selected + 1))
			else:
				sim.forklift_routes.clear()
				_say("All forklifts work for every route again")
		KEY_G:
			door_mode = DOOR_MODES[(DOOR_MODES.find(door_mode) + 1) % DOOR_MODES.size()]
			sim.auto_doors = door_mode != "manual"
			if sim.auto_doors:
				sim.door_strategy = _door_strategy()
			_say("Doors: " + _door_title())
		KEY_TAB:
			rule_name = DispatchRules.NAMES[(DispatchRules.NAMES.find(rule_name) + 1) % DispatchRules.NAMES.size()]
			sim.dispatch_rule = DispatchRules.make(rule_name)
			_say("Dispatch rule: " + DispatchRules.TITLES[rule_name])
		KEY_N:
			new_shift()
		KEY_L:
			difficulty = ScenarioConfig.DIFFICULTIES[(ScenarioConfig.DIFFICULTIES.find(difficulty) + 1) % ScenarioConfig.DIFFICULTIES.size()]
			new_shift()
		KEY_H:
			_help = not _help
		KEY_ESCAPE:
			_select(-1)
			selected_truck = ""
		_:
			return false
	_update_hud()
	return true


func _click(screen: Vector2) -> bool:
	if market_open:
		return false
	var point := _ground_point(screen)
	var door := _door_at(point)
	# With a forklift selected, the station and the doors come first: forklifts unload at the exit
	# doors, so a click there would otherwise pick one of them.
	if selected >= 0 and terminal.station.contains(point):
		_send_selected()
		return true
	if selected >= 0 and door != null and (door.is_jammed or not door.inbound):
		_door_action(door)
		return true
	var picked := _pick_forklift(screen)
	if picked >= 0:
		_select(-1 if picked == selected else picked)
		selected_truck = ""
		return true
	var truck := traffic.pick_queued(-1, screen, get_viewport().get_camera_3d())
	if truck != "":
		selected_truck = truck
		_select(-1)
		_say("Truck %s selected: click a free delivery door to dock it" % truck.trim_prefix("i"))
		return true
	if door != null and _door_action(door):
		return true
	if point.distance_to(layout.cell_to_world(layout.market_cell)) < 5.0:
		_open_market()
		return true
	_select(-1)  # a click on the floor clears the selection
	selected_truck = ""
	return false


## What a click on a door does: repair a jam, dedicate the selected forklift to an exit door's
## route, or dock the selected waiting truck at a delivery door. False when it does nothing.
func _door_action(door: DockDoor) -> bool:
	if door.is_jammed:
		if sim.repair_door(door):
			_say("Door repaired (%d cr)" % sim.config.door_repair_cost)
		else:
			_say("A door repair costs %d credits; you have %d" % [sim.config.door_repair_cost, sim.credits])
	elif not door.inbound and selected >= 0:
		sim.assign_forklift(sim.forklifts[selected], door.id)
		_say("F%d now only carries pallets for route %d (F releases it)" % [selected + 1, door.id + 1])
	elif door.inbound and selected_truck != "":
		var waiting := _yard_truck(selected_truck)
		if waiting != null and sim.request_dock(waiting, door):
			_say("Truck %d docks at IN %d" % [waiting.id, door.id + 1])
			selected_truck = ""
		else:
			_say("IN %d is not free" % (door.id + 1))
	else:
		return false
	_update_hud()
	return true


func _open_market() -> void:
	if not sim.config.events_enabled:
		_say("The market needs random events")
		return
	market_open = true
	_update_hud()


func _select(index: int) -> void:
	selected = index
	if _ring != null:
		_ring.visible = index >= 0
	if _hud != null:
		_update_hud()


func _send_selected() -> void:
	var f := sim.forklifts[selected]
	var price := sim.charge_price(f)
	if sim.send_to_charger(f):
		_say("F%d %s to the charging station (%d cr)" % [f.id + 1, "goes after its delivery" if f.charge_requested else "sent", price])
	elif f.charge_requested or f.state == Forklift.State.TO_CHARGER or f.state == Forklift.State.CHARGING:
		_say("F%d is already going to charge" % (f.id + 1))
	else:
		_say("A %s costs %d credits; you have %d" % ["repair" if f.broken else "charge", price, sim.credits])
	_update_hud()


func _yard_truck(key: String) -> InboundTruck:
	for t in sim.yard:
		if _in_key(t.id) == key:
			return t
	return null


## The door nearest a floor point, inside the hall or out on its apron.
func _door_at(point: Vector3) -> DockDoor:
	for door in sim.inbound_doors + sim.outbound_doors:
		var at := layout.cell_to_world(door.position)
		if absf(point.x - at.x) < 5.0 and absf(point.z - at.z) < 12.0:
			return door
	return null


func _pick_forklift(screen: Vector2) -> int:
	var camera := get_viewport().get_camera_3d()
	var best := -1
	var best_d := PICK_PIXELS
	for i in terminal.forklifts.size():
		var p := terminal.forklifts[i].position + Vector3(0, 1.2, 0)
		if camera.is_position_behind(p):
			continue
		var d := camera.unproject_position(p).distance_to(screen)
		if d < best_d:
			best_d = d
			best = i
	return best


func _ground_point(screen: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector3(INF, 0, INF)
	return from + dir * (-from.y / dir.y)


func _door_strategy() -> DoorStrategies.Strategy:
	return DoorStrategies.make(door_mode if door_mode != "manual" else "greedy")


func _door_title() -> String:
	return "manual (click a waiting truck, then a door)" if door_mode == "manual" else DoorStrategies.TITLES[door_mode]


# ------------------------------------------------------------------ HUD


func _make_ring() -> void:
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.0
	torus.outer_radius = 2.4
	_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(255, 220, 40)
	mat.emission_enabled = true
	mat.emission = Color8(255, 200, 20)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = mat
	_ring.visible = false
	terminal.add_child(_ring)


func _panel(at: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = at
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.11, 0.82)
	style.set_content_margin_all(10)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var top := _panel(Vector2(12, 12))
	layer.add_child(top)
	_hud = Label.new()
	_hud.add_theme_font_size_override("font_size", 15)
	top.add_child(_hud)
	var side := _panel(Vector2.ZERO)
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.offset_left = -330
	side.offset_right = -12
	side.offset_top = 12
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(side)
	_side = Label.new()
	_side.add_theme_font_size_override("font_size", 13)
	side.add_child(_side)
	_news = Label.new()
	_news.add_theme_font_size_override("font_size", 15)
	_news.add_theme_color_override("font_color", Color8(255, 226, 120))
	_news.add_theme_color_override("font_outline_color", Color.BLACK)
	_news.add_theme_constant_override("outline_size", 5)
	_news.anchor_top = 1.0
	_news.anchor_bottom = 1.0
	_news.offset_left = 14
	_news.offset_top = -130
	_news.offset_bottom = -12
	_news.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	layer.add_child(_news)
	_centre = _panel(Vector2.ZERO)
	_centre.set_anchors_preset(Control.PRESET_CENTER)
	_centre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_centre.grow_vertical = Control.GROW_DIRECTION_BOTH
	_centre.visible = false
	layer.add_child(_centre)
	_centre_text = Label.new()
	_centre_text.add_theme_font_size_override("font_size", 17)
	_centre.add_child(_centre_text)


func _update_hud() -> void:
	if sim == null or _hud == null:
		return
	var live := sim.live_kpis()
	var grade := sim.grade()
	var state := "PAUSED" if paused else ("x%d" % current_speed() if current_speed() > 0 else "")
	if sim.finished:
		state = "shift over"
	var lines := PackedStringArray([
		"DockFlow 3D  %s shift   %s   %s" % [DIFFICULTY_TITLES[difficulty], clock_text(sim.now), state],
		"Credits %d    On time %.1f %%  (%d loaded, %d missed)" % [sim.credits, live.on_time_rate_pct, live.on_time, live.missed],
		"Waiting trucks %d    Staging %d / %d    Forklifts busy %d %%" % [live.yard_queue, sim.staging.size(), sim.staging.capacity, roundi(live.utilisation_pct)],
		"Grade %s  %s" % [grade.star_text, grade.title],
		"Doors: %s    Dispatch: %s" % [_door_title(), DispatchRules.TITLES[rule_name]],
	])
	var goal := Grading.next_goal(grade)
	if goal != "":
		lines.append("Next: " + goal)
	if selected >= 0:
		var f := sim.forklifts[selected]
		lines.append("F%d selected  battery %d %%%s%s" % [f.id + 1, roundi(sim.level(f) * 100.0), "  BROKEN" if f.broken else "",
			"  route %d only" % (sim.forklift_routes[f.id] + 1) if sim.forklift_routes.has(f.id) else ""])
		lines.append("Charging station or C: %s (%d cr)   exit door: that route only   F: release" % ["repair" if f.broken else "charge", sim.charge_price(f)])
	elif selected_truck != "":
		lines.append("Truck %s selected: click a free delivery door" % selected_truck.trim_prefix("i"))
	_hud.text = "\n".join(lines)
	_side.text = _help_text() if _help else "H: help"
	_centre.visible = market_open or sim.finished
	if market_open:
		_centre_text.text = _market_text()
	elif sim.finished:
		_centre_text.text = _results_text()
	var now := Time.get_ticks_msec()
	_news_lines = _news_lines.filter(func(n: Dictionary) -> bool: return n.until > now)
	var news := PackedStringArray()
	for n in _news_lines.slice(-5):
		news.append(n.text)
	_news.text = "\n".join(news)


func _help_text() -> String:
	return "\n".join([
		"Space  pause      + / -  speed",
		"M  market      N  new shift      L  difficulty",
		"G  door assignment      Tab  dispatch rule",
		"Click a forklift, then:",
		"   the charging station or C: charge, repair",
		"   an exit door: carry only that route",
		"   F: release it        Esc: clear",
		"Click a jammed door: repair it",
		"Click a waiting truck, then a delivery door",
		"Camera: W A S D, Q E turn, wheel zoom",
		"H  hide this help",
	])


func _market_text() -> String:
	var lines := PackedStringArray(["MARKET   (the clock stops while you shop)", "Credits: %d" % sim.credits, ""])
	var items := sim.market()
	for i in items.size():
		var item: Dictionary = items[i]
		var stock := "sold out" if sim.upgrades[item.key] >= item.limit else "%d cr" % item.price
		lines.append("%d   %s  (%s)" % [i + 1, item.name, stock])
		lines.append("     " + item.description)
	lines.append("")
	lines.append("Press 1, 2 or 3 to buy.  M or Esc: back to work")
	return "\n".join(lines)


func _results_text() -> String:
	var r := sim.results()
	var grade := sim.grade()
	var lines := PackedStringArray([
		"SHIFT OVER   %s   %s" % [grade.star_text, grade.title],
		"",
		"Pallets unloaded %d, loaded on time %d, missed %d, still in the hall %d" % [r.pallets_unloaded, r.pallets_loaded, r.pallets_missed, r.pallets_still_staged],
		"On-time rate %.1f %%    trucks still waiting %d" % [r.on_time_rate_pct, sim.yard.size()],
		"Average dwell %.1f min (95 %%: %.1f)    average yard wait %.1f min" % [r.avg_dwell_min, r.p95_dwell_min, r.avg_yard_wait_min],
		"Forklift use %.1f %%    travel %.1f km    throughput %.1f pallets/h" % [r.forklift_utilisation_pct, r.travel_m / 1000.0, r.throughput_per_h],
		"Score %.1f    credits earned %d, spent %d" % [r.score, sim.credits_earned, sim.credits_spent],
		"",
	])
	lines.append_array(Grading.requirements())
	lines.append("")
	lines.append("N: new shift      L: next difficulty")
	return "\n".join(lines)


func _say(text: String, ms := 5000) -> void:
	_news_lines.append({"text": text, "until": Time.get_ticks_msec() + ms})
