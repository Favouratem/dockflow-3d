class_name SimView
extends Node
## Runs a shift of the Simulation (the 2D game's rules, scripts/sim/) in the 3D hall, with the 2D
## game's controls, HUD (Hud), sounds, CSV event log and tutorial.
##
## The clock: the simulation advances whole seconds; BASE_SPEED x speed simulated seconds pass per
## real second (keys 1, 2, 3: 1x, 2x, 4x), and forklifts are drawn between steps along the cells they
## drove. Trucks follow the simulation's events through TruckTraffic: inbound trucks set off from
## the map edge early enough to reach the gate queue at their arrival time, dock when the
## simulation docks them and leave when empty; each outbound door always has a truck, which leaves
## at its deadline while the next one waits at the gate. Pallets appear in their staging slot when
## unloaded, as in the 2D game.
##
## Controls (the 2D game's):
##   click a truck card in the yard (or the truck), then a free IN door: dock it
##   click a forklift, then an exit door or its truck: it only carries that route
##   click a forklift, then the charging station (or C): charge or repair it
##   click the selected forklift again: it follows the rule again      F  free all forklifts
##   click a jammed door: repair it        M or click the MARKET kiosk: the market (1, 2, 3 buy)
##   click the FIRE STATION while a door burns: call the fire brigade (FireBrigade drives it)
##   P / Space pause    1 2 3 speed    D forklift rule    A automatic doors    R restart    Esc menu
##   In the tutorial: Enter next step, Tab skip.
## demo: the shift that plays behind the menu, automatic, silent and without the HUD.

signal shift_over(summary: Dictionary)  ## {results, grade, difficulty, record}
signal menu_requested

const BASE_SPEED := 30  ## simulated seconds per real second at 1x: a shift lasts 16 minutes
const SPEEDS := [1, 2, 4]
const DIFFICULTY_TITLES := {"easy": "Easy", "normal": "Normal", "rush_hour": "Rush hour"}
const PICK_PIXELS := 40.0
const TAG_COLOURS := {"ok": Color8(140, 240, 150), "low": Color8(255, 200, 60), "empty": Color8(255, 90, 80)}
const MANUAL := "manual"
const PATH_DOTS := 600

var sim: Simulation
var layout: TerminalLayout
var terminal: TerminalView
var traffic: TruckTraffic
var brigade: FireBrigade  ## the fire and the fire engine
var weather_view: WeatherView  ## rain and snow
var sounds: Sounds
var hud: Hud
var options := {}  ## the shift being played: difficulty, door, rule, events, seed, tutorial
var difficulty := "normal"
var speed := 1  ## 1, 2 or 4
var speed_override := 0.0  ## when > 0, simulated seconds per real second (screenshots)
var paused := false
var frozen := false  ## stops the clock without the pause screen (screenshots)
var market_open := false
var demo := false
var selected := -1  ## forklift index
var selected_truck := -1  ## id of a waiting inbound truck
var message := ""
var market_message := ""
var tutorial: Tutorial
var record := true

var _acc := 0.0  ## part of the next simulated second already shown
var _cursor := 0  ## events already shown
var _trails: Array = []  ## per forklift: the cells it drove in the last step, start first
var _sent_inbound := 0  ## schedule trucks already sent from the map edge
var _sent_outbound := {}  ## route -> deadline whose replacement truck is on its way
var _route_materials: Array[StandardMaterial3D] = []
var _pallets: MultiMeshInstance3D
var _boxes: MultiMeshInstance3D
var _claims: MultiMeshInstance3D
var _dots: MultiMeshInstance3D
var _door_labels := {}  ## "side:door" -> Label3D
var _ring: MeshInstance3D
var _marks: Array[MeshInstance3D] = []  ## the tutorial's pulsing floor frames
var _mark_material: StandardMaterial3D
var _refresh := 0.0
var _shown_now := -1
var _over := false
var _log: EventLog
var _cues := {}  ## sound cues to play this frame


func setup(terminal_layout: TerminalLayout, terminal_view: TerminalView, truck_traffic: TruckTraffic, sound_player: Sounds, hud_panel: Hud) -> void:
	layout = terminal_layout
	terminal = terminal_view
	traffic = truck_traffic
	sounds = sound_player
	hud = hud_panel
	hud.view = self
	hud.truck_clicked.connect(_on_truck_card)
	hud.next_pressed.connect(func() -> void: if tutorial: tutorial.next_step())
	hud.market_buy.connect(_buy)
	hud.market_closed.connect(_close_market)
	hud.resume_pressed.connect(func() -> void: paused = false)
	for r in TerminalView.ROUTES:
		var m := StandardMaterial3D.new()
		m.albedo_color = r.colour
		m.roughness = 0.8
		_route_materials.append(m)
	_make_staging()
	_make_door_labels()
	_make_ring()
	_make_marks()


## Starts a shift. options: difficulty, door (manual, fcfs, greedy, hungarian), rule, events (bool),
## seed (-1 or missing: from the clock), tutorial (bool), demo (bool), speed (1, 2 or 4).
func start(shift_options: Dictionary) -> void:
	_close_log()
	options = shift_options.duplicate()
	demo = options.get("demo", false)
	difficulty = options.get("difficulty", "normal")
	var door: String = options.get("door", "greedy")
	var rule: String = options.get("rule", "edd")
	var seed_value: int = options.get("seed", -1)
	if seed_value < 0:
		seed_value = int(Time.get_unix_time_from_system()) % 100000
	var config := ScenarioConfig.game(difficulty, seed_value, options.get("events", true))
	var strategy := DoorStrategies.make("fcfs" if door == MANUAL else door)
	sim = Simulation.new(config, strategy, DispatchRules.make(rule), layout)
	sim.auto_doors = door != MANUAL
	speed = options.get("speed", 1)
	tutorial = Tutorial.new(self) if options.get("tutorial", false) else null
	if tutorial:
		tutorial.begin()
	record = not demo and tutorial == null
	if not demo and tutorial == null:
		_log = EventLog.new()
		_log.open(seed_value)
	_acc = 0.0
	_cursor = 0
	_sent_inbound = 0
	_sent_outbound.clear()
	_shown_now = -1
	_over = false
	market_open = false
	paused = false
	market_message = ""
	clear_selection()
	message = "Click a waiting truck, then a free IN door" if door == MANUAL else ""
	traffic.clear()
	if brigade:
		brigade.reset()
	for node in terminal.forklifts:
		node.queue_free()
	terminal.forklifts.clear()
	_trails.clear()
	for f in sim.forklifts:
		_add_forklift_node(f)
	for d in sim.outbound_doors:
		traffic.spawn_docked(1, d.id, _out_key(d.truck), _out_colour(d.id))
	hud.visible = not demo
	_update_scene()
	hud.refresh()


## The same shift again (R): a tutorial restarts the tutorial.
func restart() -> void:
	var again := options.duplicate()
	if not again.get("tutorial", false):
		again.erase("seed")  # a new day, as the 2D game's restart
	start(again)


func _process(delta: float) -> void:
	if sim == null:
		return
	var spd := current_speed()
	traffic.time_scale = spd
	if spd > 0.0 and not sim.finished:
		_acc += delta * spd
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
	if brigade:
		brigade.sync(sim, clampf(_acc, 0.0, 1.0), spd, delta)
	if weather_view:
		weather_view.show_weather(sim.weather)
	sounds.set_level("warehouse", 0.0 if demo or spd <= 0.0 else 1.0)
	if not sim.notices.is_empty():
		if not demo:
			say(sim.notices[-1])
		sim.notices.clear()
	if selected_truck >= 0 and _yard_truck(selected_truck) == null:
		selected_truck = -1
	if tutorial:
		tutorial.check()
	_play_cues()
	if sim.now != _shown_now:
		_update_scene()
	_update_marks()
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.2
		terminal.station.update(sim)
		_update_door_labels()
		if not demo:
			hud.refresh()
	if sim.finished and not _over:
		_finish()


## Simulated seconds per real second now: 0 while paused, in the market, during a tutorial reading
## step or after the shift.
func current_speed() -> float:
	if paused or frozen or market_open or sim.finished:
		return 0.0
	if tutorial and not tutorial.runs():
		return 0.0
	if speed_override > 0.0:
		return speed_override
	return BASE_SPEED * speed * (2 if demo else 1)


func _finish() -> void:
	_over = true
	_close_log()
	if demo:
		start(options)  # the menu's shift loops
		return
	hud.refresh()
	shift_over.emit({"results": sim.results(), "grade": sim.grade(), "difficulty": difficulty, "record": record})


## Leaves the shift for the menu: the log is closed and the scene keeps running as the demo.
func leave() -> void:
	_close_log()
	paused = false
	market_open = false


func _close_log() -> void:
	if _log:
		_log.close()
		_log = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and sim != null and not demo and not sim.finished:
		paused = true  # as the 2D game: losing the window pauses
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_close_log()


# ------------------------------------------------------------------ simulation to scene


func _record_starts() -> void:
	for i in sim.forklifts.size():
		_trails[i] = [sim.forklifts[i].position]


func _play_events() -> void:
	while _cursor < sim.events.size():
		var e: Dictionary = sim.events[_cursor]
		_cursor += 1
		if _log:
			_log.write(e)
		var cue := Sounds.for_event(e.event)
		if cue != "":
			_cues[cue] = true
		match e.event:
			"DOCKED":
				traffic.dock(-1, _in_key(e.truck_id), e.door_id, traffic.inbound_colour())
				if selected_truck == e.truck_id:
					selected_truck = -1
			"TRUCK_EMPTY":
				traffic.depart(-1, e.door_id)
			"TRUCK_DEPARTED":
				traffic.depart(1, e.door_id)
				var truck := sim.outbound_truck(e.door_id)
				traffic.dock(1, _out_key(truck), e.door_id, _out_colour(e.door_id))
			"FORKLIFT_BOUGHT":
				_add_forklift_node(sim.forklifts[e.forklift_id])


func _play_cues() -> void:
	if not demo:
		for cue: String in _cues:
			sounds.play(cue)
	_cues.clear()


## Trucks set off from the map edge early, to be at the gate when the simulation needs them.
func _send_trucks() -> void:
	var lead_in := traffic.approach_time(-1) + 5.0
	var schedule := sim.arrivals.schedule
	while _sent_inbound < schedule.size() and schedule[_sent_inbound].arrival_s - lead_in <= sim.now:
		traffic.approach(-1, _in_key(schedule[_sent_inbound].id), traffic.inbound_colour())
		_sent_inbound += 1
	var lead_out := traffic.approach_time(1) + 5.0
	for d in sim.outbound_doors:
		var truck: OutboundTruck = d.truck
		if _sent_outbound.get(d.id, -1) == truck.deadline_s:
			continue
		if truck.deadline_s - lead_out <= sim.now and truck.deadline_s < sim.config.shift_seconds:
			_sent_outbound[d.id] = truck.deadline_s
			traffic.approach(1, "o%d@%d" % [d.id, truck.deadline_s + sim.config.departure_interval_s], _out_colour(d.id))


func _in_key(truck_id: int) -> String:
	return "i%d" % truck_id


## Outbound trucks are known by route and deadline: the replacement is sent before it exists.
func _out_key(truck: OutboundTruck) -> String:
	return "o%d@%d" % [truck.route, truck.deadline_s]


func _out_colour(route: int) -> String:
	return TerminalView.ROUTES[route % TerminalView.ROUTES.size()].truck


static func route_colour(route: int) -> Color:
	return TerminalView.ROUTES[route % TerminalView.ROUTES.size()].colour


func _add_forklift_node(f: Forklift) -> void:
	var node := terminal.add_forklift(f.position, f.id)
	var tag: Label3D = node.get_node("Tag")
	tag.fixed_size = true  # one size on screen at every zoom
	tag.pixel_size = 0.0011
	tag.font_size = 40
	tag.position.y = 2.6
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
		node.position = node.position.move_toward(target, maxf(6.0 * delta, node.position.distance_to(target) * minf(1.0, 6.0 * delta)))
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
	var status := "%d%%" % roundi(level * 100.0) if sim.config.events_enabled else ""
	match f.state:
		Forklift.State.DOWN:
			status = "BROKEN" if f.broken else "FLAT"
		Forklift.State.CHARGING:
			status += (" repair" if f.broken else " charging") if sim.is_charging(f) else " queued"
		Forklift.State.TO_CHARGER:
			status += " > charger"
	if f.charge_requested:
		status += " > charger"
	if sim.forklift_routes.has(f.id):
		status += " R%d" % (sim.forklift_routes[f.id] + 1)
	tag.text = ("F%d %s" % [f.id + 1, status]).strip_edges()
	tag.modulate = TAG_COLOURS.ok if level > 0.5 else (TAG_COLOURS.low if level > 0.2 else TAG_COLOURS.empty)
	if f.state == Forklift.State.DOWN:
		tag.modulate = TAG_COLOURS.empty
	if i == selected:
		_ring.position = node.position + Vector3(0, 0.05, 0)


## Staged pallets coloured by route, a dark ring under each one a forklift is coming for, and the
## forklifts' paths as dots.
func _update_scene() -> void:
	_shown_now = sim.now
	var pallets := _pallets.multimesh
	var boxes := _boxes.multimesh
	var claims := _claims.multimesh
	var hidden := Basis.IDENTITY.scaled(Vector3.ZERO)
	for slot in sim.staging.capacity:
		var p := sim.staging.pallet_at(slot)
		var at := layout.cell_to_world(sim.staging.cells[slot])
		if p == null:
			pallets.set_instance_transform(slot, Transform3D(hidden, at))
			boxes.set_instance_transform(slot, Transform3D(hidden, at))
			claims.set_instance_transform(slot, Transform3D(hidden, at))
		else:
			pallets.set_instance_transform(slot, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.08, 0)))
			boxes.set_instance_transform(slot, Transform3D(Basis(Vector3.UP, (p.id % 4) * 0.2), at + Vector3(0, 0.62, 0)))
			boxes.set_instance_color(slot, route_colour(p.route))
			claims.set_instance_transform(slot, Transform3D(Basis.IDENTITY if p.claimed_by >= 0 else hidden, at + Vector3(0, 0.03, 0)))
	var dots := _dots.multimesh
	var n := 0
	for f in sim.forklifts:
		if f.state == Forklift.State.DOWN or f.state == Forklift.State.CHARGING:
			continue
		for cell in f.path:
			if n >= PATH_DOTS:
				break
			if cell == f.position:
				continue
			dots.set_instance_transform(n, Transform3D(Basis.IDENTITY, layout.cell_to_world(cell) + Vector3(0, 0.04, 0)))
			dots.set_instance_color(n, route_colour(f.carried.route) if f.carried != null else Color8(70, 74, 82))
			n += 1
	dots.visible_instance_count = n


func _make_staging() -> void:
	var count := layout.staging_cells.size()
	_pallets = _multimesh(_box_mesh(Vector3(1.2, 0.15, 1.2)), Models.material(Models.WOOD), count)
	var box_mat := StandardMaterial3D.new()
	box_mat.vertex_color_use_as_albedo = true
	box_mat.roughness = 0.85
	_boxes = _multimesh(_box_mesh(Vector3(1.05, 0.95, 1.05)), box_mat, count, true)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.78
	ring.outer_radius = 0.95
	_claims = _multimesh(ring, Models.material(Color8(26, 28, 34)), count)
	var dot := CylinderMesh.new()
	dot.top_radius = 0.13
	dot.bottom_radius = 0.13
	dot.height = 0.03
	dot.radial_segments = 8
	var dot_mat := StandardMaterial3D.new()
	dot_mat.vertex_color_use_as_albedo = true
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dots = _multimesh(dot, dot_mat, PATH_DOTS, true)
	_dots.multimesh.visible_instance_count = 0


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _multimesh(mesh: PrimitiveMesh, material: Material, count: int, colours := false) -> MultiMeshInstance3D:
	(mesh as PrimitiveMesh).material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colours
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	if mesh is CylinderMesh or mesh is TorusMesh:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terminal.add_child(node)
	return node


func _make_door_labels() -> void:
	for side in [-1, 1]:
		var doors := layout.inbound_doors if side < 0 else layout.outbound_doors
		for i in doors.size():
			var label := Label3D.new()
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.fixed_size = true
			label.pixel_size = 0.0011
			label.font_size = 40
			label.outline_size = 12
			label.no_depth_test = true
			label.position = layout.cell_to_world(doors[i]) + Vector3(0, TerminalView.WALL_HEIGHT + 1.2, side * 1.0)
			terminal.add_child(label)
			_door_labels["%d:%d" % [side, i]] = label


## Above every door, as the 2D game: IN n (and what is docked), R n with the time left before its
## truck leaves (red under 5 min) and the pallets loaded, and JAMMED with the time left.
func _update_door_labels() -> void:
	for d in sim.inbound_doors:
		var label: Label3D = _door_labels["-1:%d" % d.id]
		var truck := d.truck as InboundTruck
		label.text = "IN %d" % (d.id + 1) + ("  T%d: %d left" % [truck.id + 1, truck.pallets.size()] if truck != null else "")
		label.modulate = Color8(150, 200, 255)
		_jam_text(label, d)
	for d in sim.outbound_doors:
		var label: Label3D = _door_labels["1:%d" % d.id]
		var truck: OutboundTruck = d.truck
		var left := truck.deadline_s - sim.now
		label.text = "R%d %s | %d" % [d.id + 1, UiTheme.countdown(left), truck.pallets.size()]
		label.modulate = TAG_COLOURS.empty if left < 300 else route_colour(d.id).lightened(0.35)
		_jam_text(label, d)


func _jam_text(label: Label3D, door: DockDoor) -> void:
	if door.burning:
		label.text += "\nFIRE!" + ("  (call the FIRE STATION)" if sim.brigade_called_s < 0 else "  (brigade coming)")
		label.modulate = Color8(255, 120, 40)
		return
	if door.is_jammed:
		label.text += "\nJAMMED %s  (click: repair %d cr)" % [UiTheme.countdown(door.jammed_until - sim.now), sim.config.door_repair_cost]
		label.modulate = TAG_COLOURS.empty


# ------------------------------------------------------------------ input


func _unhandled_input(event: InputEvent) -> void:
	if sim == null or demo or not hud.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if paused:
			paused = false
		elif not market_open and not sim.finished:
			_click(event.position)
		_after_input()
	elif event is InputEventKey and event.pressed and not event.echo:
		if _key(event):
			get_viewport().set_input_as_handled()
			_after_input()


func _after_input() -> void:
	if tutorial:
		tutorial.check()
	if sim != null and not demo:
		hud.refresh()


func _key(event: InputEventKey) -> bool:
	var key := event.keycode
	if market_open:
		match key:
			KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3:
				_buy((key - KEY_1) if key <= KEY_3 else (key - KEY_KP_1))
			KEY_M, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_P:
				_close_market()
			_:
				return false
		return true
	if paused:
		match key:
			KEY_P, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				paused = false
			KEY_ESCAPE:
				menu_requested.emit()
			KEY_R:
				restart()
			_:
				return false
		return true
	if tutorial and tutorial.active:
		if key == KEY_ENTER or key == KEY_KP_ENTER:
			tutorial.next_step()
			return true
		if key == KEY_TAB:
			tutorial.skip()
			return true
	if sim.finished:
		return false
	match key:
		KEY_P, KEY_SPACE:
			paused = true
		KEY_1, KEY_KP_1:
			speed = SPEEDS[0]
		KEY_2, KEY_KP_2:
			speed = SPEEDS[1]
		KEY_3, KEY_KP_3:
			speed = SPEEDS[2]
		KEY_D:
			_cycle_rule()
		KEY_A:
			_toggle_doors()
		KEY_F:
			_release_forklifts()
		KEY_C:
			if selected >= 0:
				_charge(sim.forklifts[selected])
		KEY_M:
			_open_market()
		KEY_R:
			restart()
		KEY_ESCAPE:
			menu_requested.emit()
		_:
			return false
	return true


func _click(screen: Vector2) -> void:
	var point := _ground_point(screen)
	var door := _door_at(point)
	# With a forklift selected, the station and the doors come first: forklifts unload at the exit
	# doors, so a click there would otherwise pick one of them.
	if selected >= 0 and terminal.station.contains(point) and sim.config.events_enabled:
		_charge(sim.forklifts[selected])
		return
	if sim.config.events_enabled and brigade and brigade.clicked(point, screen, get_viewport().get_camera_3d()):
		_call_brigade()
		return
	if door != null and door.burning:
		say("%s is on fire! Click the FIRE STATION to call the fire brigade (%d cr)" % [sim.door_name(door), sim.config.fire_call_cost])
		return
	if door != null and door.is_jammed:
		_repair(door)
		return
	if selected >= 0 and door != null and not door.inbound:
		var f := sim.forklifts[selected]
		sim.assign_forklift(f, door.id)
		say("Forklift %d now serves route R%d" % [f.id + 1, door.id + 1])
		clear_selection()
		return
	var picked := _pick_forklift(screen)
	if picked >= 0:
		_click_forklift(picked)
		return
	var truck := traffic.pick_queued(-1, screen, get_viewport().get_camera_3d())
	if truck != "":
		_on_truck_card(int(truck.trim_prefix("i")))
		return
	if door != null and door.inbound and selected_truck >= 0:
		var waiting := _yard_truck(selected_truck)
		if waiting != null and sim.request_dock(waiting, door):
			say("Truck %d docks at IN %d" % [waiting.id + 1, door.id + 1])
			selected_truck = -1
		else:
			say("IN %d is busy" % (door.id + 1))
		return
	if point.distance_to(layout.cell_to_world(layout.market_cell)) < 2.2:
		_open_market()
		return
	clear_selection()


## A yard card (or a waiting truck) was clicked: select that truck.
func _on_truck_card(truck_id: int) -> void:
	if sim == null or demo or market_open or paused:
		return
	selected = -1
	_ring.visible = false
	selected_truck = truck_id
	say("Truck %d selected: click a free IN door" % (truck_id + 1))
	_after_input()


## First click selects a forklift; clicking it again returns it to the forklift rule.
func _click_forklift(index: int) -> void:
	selected_truck = -1
	var f := sim.forklifts[index]
	if index == selected:
		sim.assign_forklift(f, -1)
		clear_selection()
		say("Forklift %d follows the rule again" % (f.id + 1))
		return
	selected = index
	_ring.visible = true
	var target := "an outbound truck"
	if sim.config.events_enabled:
		target = "the charger" if f.state == Forklift.State.DOWN else target + " or the charger"
	say("Forklift %d selected: click %s" % [f.id + 1, target])


func clear_selection() -> void:
	selected = -1
	selected_truck = -1
	if _ring != null:
		_ring.visible = false


func _repair(door: DockDoor) -> void:
	var door_name := ("IN %d" % (door.id + 1)) if door.inbound else ("R%d" % (door.id + 1))
	var cost := sim.config.door_repair_cost
	if sim.repair_door(door):
		say("%s door repaired for %d credits" % [door_name, cost])
		sounds.play("dock")
	else:
		say("Repairing %s costs %d credits, you have %d" % [door_name, cost, sim.credits])


## The FIRE STATION was clicked: call the fire brigade if a door burns.
func _call_brigade() -> void:
	clear_selection()
	if sim.fire_door == null:
		say("No fire: the fire brigade stays at the station")
	elif sim.brigade_called_s >= 0:
		say("The fire engine is on its way to %s" % sim.door_name(sim.fire_door))
	elif sim.call_fire_brigade():
		sounds.play("depart")
	else:
		say("The fire brigade costs %d credits, you have %d" % [sim.config.fire_call_cost, sim.credits])


## The fire, for the HUD's banner and the door label; "" when nothing burns.
func fire_text() -> String:
	if sim == null or sim.fire_door == null:
		return ""
	var where := sim.door_name(sim.fire_door)
	if sim.brigade_called_s < 0:
		return "FIRE at %s!  Click the FIRE STATION to call the brigade (%d cr)" % [where, sim.config.fire_call_cost]
	if sim.now < sim.brigade_arrives_s:
		return "FIRE at %s: the fire engine arrives in %s" % [where, UiTheme.countdown(sim.brigade_arrives_s - sim.now)]
	return "FIRE at %s: the brigade is putting it out (%s)" % [where, UiTheme.countdown(sim.fire_out_s - sim.now)]


## The weather and what it does, for the HUD; "" without random events.
func weather_text() -> String:
	if sim == null or not sim.config.events_enabled:
		return ""
	match sim.weather:
		Simulation.Weather.RAIN:
			return "Rain: batteries drain %d%% faster" % (sim.config.rain_battery_drain_pct - 100)
		Simulation.Weather.SNOW:
			return "Snow: doors jam %dx as often" % sim.config.snow_door_failure_factor
	return "Clear sky"


## Sends a forklift to the charging station, paying credits.
func _charge(f: Forklift) -> void:
	clear_selection()
	var price := sim.charge_price(f)
	if sim.send_to_charger(f):
		say("Forklift %d goes to the charger (%s: %d credits)" % [f.id + 1, "repair" if f.broken else "charge", price])
	elif sim.credits < price:
		say("Forklift %d needs %d credits, you have %d" % [f.id + 1, price, sim.credits])
	else:
		say("Forklift %d is already charging" % (f.id + 1))


func _release_forklifts() -> void:
	for f in sim.forklifts:
		sim.assign_forklift(f, -1)
	clear_selection()
	say("All forklifts follow the rule again")


func _cycle_rule() -> void:
	var next: String = DispatchRules.NAMES[(DispatchRules.NAMES.find(sim.dispatch_rule.name) + 1) % DispatchRules.NAMES.size()]
	sim.dispatch_rule = DispatchRules.make(next)
	say("Forklifts now use rule: " + next)


func _toggle_doors() -> void:
	sim.auto_doors = not sim.auto_doors
	selected_truck = -1
	say("Doors: " + door_mode_text())


func _open_market() -> void:
	if not sim.config.events_enabled:
		say("The market needs random events on (credits)")
		return
	clear_selection()
	market_open = true
	market_message = "Press 1, 2 or 3 to buy"


func _close_market() -> void:
	market_open = false
	_after_input()


func _buy(index: int) -> void:
	var items := sim.market()
	if index < 0 or index >= items.size() or not market_open:
		return
	var item: Dictionary = items[index]
	if sim.upgrades[item.key] >= item.limit:
		market_message = item.name + " is sold out"
	elif sim.buy(item.key):
		market_message = "Bought: " + item.name
		sounds.play("load")
		_play_events()  # a bought forklift joins at once
	else:
		market_message = "%s costs %d credits, you have %d" % [item.name, item.price, sim.credits]
	_after_input()


func _yard_truck(truck_id: int) -> InboundTruck:
	for t in sim.yard:
		if t.id == truck_id:
			return t
	return null


## The door at a floor point: its cell inside the hall or its bay in the yard (with its truck).
func _door_at(point: Vector3) -> DockDoor:
	for d in sim.inbound_doors + sim.outbound_doors:
		var at := layout.cell_to_world(d.position)
		var out := -1.0 if d.inbound else 1.0
		var depth := (point.z - at.z) * out  # metres out into the yard
		if absf(point.x - at.x) < 2.6 and depth > -2.5 and depth < 24.0:
			return d
	return null


func _pick_forklift(screen: Vector2) -> int:
	var camera := get_viewport().get_camera_3d()
	var best := -1
	var best_d := PICK_PIXELS
	for i in terminal.forklifts.size():
		var p := terminal.forklifts[i].position + Vector3(0, 1.0, 0)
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


# ------------------------------------------------------------------ texts for the HUD


func say(text: String) -> void:
	message = text


func door_mode_text() -> String:
	return "auto (%s)" % sim.door_strategy.name if sim.auto_doors else "manual (you)"


func selection_text() -> String:
	if selected >= 0 and selected < sim.forklifts.size():
		var f := sim.forklifts[selected]
		var lines := ["Forklift %d" % (f.id + 1)]
		if sim.config.events_enabled:
			lines[0] += "  battery %d %%%s" % [roundi(sim.level(f) * 100.0), "  BROKEN" if f.broken else ""]
		if sim.forklift_routes.has(f.id):
			lines[0] += "  serves R%d" % (sim.forklift_routes[f.id] + 1)
		lines.append("Click an exit door" + (" or the charger (C, %d cr)" % sim.charge_price(f) if sim.config.events_enabled else "") + "; click it again to free it")
		return "\n".join(lines)
	if selected_truck >= 0:
		return "Truck %d selected: click a free IN door" % (selected_truck + 1)
	return ""


func help_lines() -> PackedStringArray:
	var cfg := sim.config
	var lines := PackedStringArray([
		"Truck: click its card, then a free IN door",
		"Forklift: click it, then an exit door" + (" or the charger" if cfg.events_enabled else ""),
		"D forklift rule  |  A auto doors  |  F free forklifts",
		"P pause  |  1 / 2 / 3 speed  |  R restart  |  Esc menu",
	])
	if cfg.events_enabled:
		lines.append("Charge %d cr  |  forklift repair %d  |  click jammed door: %d" % [cfg.charge_cost, cfg.repair_cost, cfg.door_repair_cost])
		lines.append("M or click MARKET: buy speed, forklifts, batteries")
		lines.append("Fire: click the FIRE STATION (%d cr)  |  rain drains batteries  |  snow jams doors" % cfg.fire_call_cost)
	lines.append("View: arrows or right-drag, wheel zoom, Q / E turn")
	return lines


# ------------------------------------------------------------------ markers


func _make_ring() -> void:
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.5
	torus.outer_radius = 1.8
	_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(255, 220, 40)
	mat.emission_enabled = true
	mat.emission = Color8(255, 200, 20)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = mat
	_ring.visible = false
	terminal.add_child(_ring)


func _make_marks() -> void:
	_mark_material = StandardMaterial3D.new()
	_mark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark_material.albedo_color = Color8(255, 200, 40)
	_mark_material.no_depth_test = true
	_mark_material.render_priority = 2


## The tutorial's pulsing frames round places in the hall (floor rectangles).
func _update_marks() -> void:
	var areas: Array[Rect2] = []
	if tutorial and not demo:
		areas = tutorial.world_areas()
	var needed := areas.size() * 4
	while _marks.size() < needed:
		var bar := MeshInstance3D.new()
		bar.mesh = BoxMesh.new()
		bar.material_override = _mark_material
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terminal.add_child(bar)
		_marks.append(bar)
	var t := absf(fmod(Time.get_ticks_msec() / 500.0, 2.0) - 1.0)
	_mark_material.albedo_color = Color8(255, 150 + int(105 * t), 40)
	for i in _marks.size():
		_marks[i].visible = i < needed
	for k in areas.size():
		var r := areas[k]
		var w := 0.35
		var sides := [
			[Vector3(r.get_center().x, 0.15, r.position.y), Vector3(r.size.x + w, 0.12, w)],
			[Vector3(r.get_center().x, 0.15, r.end.y), Vector3(r.size.x + w, 0.12, w)],
			[Vector3(r.position.x, 0.15, r.get_center().y), Vector3(w, 0.12, r.size.y + w)],
			[Vector3(r.end.x, 0.15, r.get_center().y), Vector3(w, 0.12, r.size.y + w)],
		]
		for j in 4:
			var bar := _marks[k * 4 + j]
			bar.position = sides[j][0]
			(bar.mesh as BoxMesh).size = sides[j][1]
