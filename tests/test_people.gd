extends "res://tests/suite.gd"
## The people (Worker): every model has the animations and bones the poses use, and drivers get on and off.


func test_every_model_has_its_animations_and_bones() -> void:
	for kind: String in [Worker.PICKER, Worker.APPRENTICE, Worker.SUPERVISOR, Worker.POLICE, Worker.FIREFIGHTER, Worker.PARAMEDIC, Worker.PATROLLER, Worker.THIEF]:
		var worker := Worker.make(kind)
		var player: AnimationPlayer = worker.find_children("*", "AnimationPlayer", true, false)[0]
		for clip: String in ["Idle", "Walk", "Run"]:
			check(player.has_animation(clip), kind + " " + clip)
		var skeleton: Skeleton3D = worker.find_children("*", "Skeleton3D", true, false)[0]
		for bone: String in ["Head", "Spine1", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot"]:
			check(skeleton.find_bone(bone) >= 0, kind + " " + bone)
		worker.free()


func test_drivers_leave_the_forklift_for_a_break_and_when_hurt() -> void:
	var view := TerminalView.new()
	view.layout = RailLayout.new()
	var forklift := view.add_forklift(Vector2i(2, 2), 0)
	var driver: Worker = forklift.get_node("Driver")
	check(driver.pose == Worker.Pose.SIT and driver.position == TerminalView.SEAT)
	TerminalView.pose_driver(forklift, false, false)
	check(driver.pose == Worker.Pose.NONE and driver.position.x > 1.0 and driver.position.y == 0.0)
	TerminalView.pose_driver(forklift, false, true)
	check(driver.pose == Worker.Pose.SIT_FLOOR)
	TerminalView.pose_driver(forklift, true, false)
	check(driver.position == TerminalView.SEAT)
	view.free()


func test_the_medics_walk_their_path_out_and_back() -> void:
	var crew := EmergencyCrew.make(Worker.PARAMEDIC, Worker.PATROLLER)
	check(crew.people[0].find_children("*", "Skeleton3D", true, false).size() == 1)
	var van := Node3D.new()
	crew.at_home(van)
	var paths: Array = [[Vector3(10, 0, 0), Vector3(10, 0, 10)], [Vector3(-10, 0, 0), Vector3(-10, 0, 10)]]
	var there := false
	for i in 20:
		there = crew.follow(van, paths, Vector3(0, 0, 10), 1.0, 0.5)
	check(there and crew.people[0].position == Vector3(10, 0, 10) and crew.people[1].position == Vector3(-10, 0, 10))
	check(not crew.aboard)
	crew.come_back(van, 1.0, 10.0 / EmergencyCrew.RUN)  # back to the corner first, not straight through the wall
	check(crew.people[0].position == Vector3(10, 0, 0))
	for i in 20:
		crew.come_back(van, 1.0, 0.5)
	check(crew.aboard and not crew.people[0].visible)
	crew.free()
	van.free()


const CALM := {"door_failure_mtbf_s": 100000000, "forklift_failure_mtbf_s": 100000000,
	"weather_clear_mean_s": 100000000, "fire_mtbf_s": 100000000, "theft_mtbf_s": 100000000, "injury_mtbf_s": 100000000}


## A simulation with a theft at exit door 0 and the police called, and the responders watching it.
func _theft_scene() -> Array:
	var o := {"seed": 3, "events_enabled": true}
	o.merge(CALM, true)
	var sim := Simulation.new(ScenarioConfig.make(o))
	sim.credits = 500
	sim.start_theft(0)
	sim.call_police()
	var world := WorldMap.new()
	world.build(sim.layout)
	var responders := Responders.new()
	responders.setup(sim.layout, world)
	return [sim, responders, world]


func _drop_scene(scene: Array) -> void:
	(scene[1] as Responders).free()
	(scene[2] as WorldMap).free()


func _run(responders: Responders, sim: Simulation, seconds: float) -> void:
	for i in int(seconds / 0.05):
		responders.sync(sim, 0.0, 60.0, 0.05)


func test_caught_thieves_are_led_to_the_car() -> void:
	var scene := _theft_scene()
	var sim: Simulation = scene[0]
	var responders: Responders = scene[1]
	_run(responders, sim, 2.0)
	check(responders.thief_phase == "stealing" and responders.thieves.size() == 2, "they steal while the police come")
	check(responders.thieves[0].visible and responders.van.visible)
	# the police arrive mid-way, wherever the thieves stand
	sim.now = sim.police_arrive_s
	sim._help_arrives()
	responders.sync(sim, 0.0, 60.0, 0.05)
	check(responders.thief_phase == "caught", "caught: " + responders.thief_phase)
	for thief in responders.thieves:
		check(thief.pose == Worker.Pose.HANDS_UP, "hands up")
	var seen := {}
	var by_the_door := false
	for i in 400:
		var left: float = responders._arrest
		responders.sync(sim, 0.0, 60.0, 0.05)
		seen[responders.thief_phase] = true
		if responders.thief_phase == "aboard" and left > 0.3:
			by_the_door = true  # the thieves got in with the arrest time to spare: the officers reached the car's door
	check(seen.has("led"), "they were led to the car")
	check(seen.has("aboard"), "they got in")
	check(by_the_door, "they were aboard by the officers reaching the car, not by the timer")
	check(responders.thief_phase == "" and responders.police.progress <= 0.0, "the car is home again: " + responders.thief_phase)
	for thief in responders.thieves:
		check(not thief.visible, "no thief on the road")
	check(not responders.van.visible)
	_drop_scene(scene)


func test_escaped_thieves_drive_off() -> void:
	var scene := _theft_scene()
	var sim: Simulation = scene[0]
	var responders: Responders = scene[1]
	sim.police_called_s = -1  # nobody called
	_run(responders, sim, 1.0)
	var door := responders.van.position
	check(responders.thief_phase == "stealing")
	sim.now = sim.theft_started_s + sim.config.theft_max_s
	sim._help_arrives()
	check(sim.theft_door < 0 and sim.events[-1].event == "THIEVES_ESCAPED")
	responders.sync(sim, 0.0, 60.0, 0.05)
	check(responders.thief_phase == "escaping", "escaping: " + responders.thief_phase)
	var far := 0.0
	for i in 600:
		responders.sync(sim, 0.0, 60.0, 0.05)
		far = maxf(far, responders.van.position.distance_to(door))
	check(far > 10.0, "the van drove away from the door")
	check(not responders.van.visible and responders.thief_phase == "", "and is gone")
	for thief in responders.thieves:
		check(not thief.visible)
	_drop_scene(scene)


func test_reset_clears_the_arrest_and_the_carry() -> void:
	var scene := _theft_scene()
	var sim: Simulation = scene[0]
	var responders: Responders = scene[1]
	_run(responders, sim, 1.0)
	sim.now = sim.police_arrive_s
	sim._help_arrives()
	_run(responders, sim, 1.0)
	check(responders.thief_phase != "")
	responders.reset()
	check(responders.thief_phase == "")
	check(not responders.van.visible)
	for thief in responders.thieves:
		check(not thief.visible, "thieves hidden")
	check(responders.officers.aboard and responders.officers.people[0].visible, "officers home by the car")
	check(not responders.stretcher.visible and not responders.carrying, "no stretcher after a reset")
	_drop_scene(scene)


func test_the_stand_in_is_someone_else() -> void:
	var view := TerminalView.new()
	view.layout = RailLayout.new()
	for number in 2:
		var forklift := view.add_forklift(Vector2i(2, 2), number)
		var before: Worker = forklift.get_node("Driver")
		var kind := before.kind
		check(kind != "", "a driver knows its model")
		TerminalView.swap_driver(forklift)
		var after: Worker = forklift.get_node("Driver")
		check(after != before and after.kind != kind, "the other model: %s -> %s" % [kind, after.kind])
		check(after.kind in [Worker.PICKER, Worker.APPRENTICE])
		check(after.position == TerminalView.SEAT and after.pose == Worker.Pose.SIT, "seated")
	view.free()


## A simulation with a hurt driver, the ambulance called and arrived, and the medics at the driver's side.
func _injury_scene() -> Array:
	var o := {"seed": 3, "events_enabled": true}
	o.merge(CALM, true)
	var sim := Simulation.new(ScenarioConfig.make(o))
	sim.credits = 500
	sim.injure(sim.forklifts[0])
	sim.call_ambulance()
	var world := WorldMap.new()
	world.build(sim.layout)
	var responders := Responders.new()
	responders.setup(sim.layout, world)
	var cell := sim.layout.cell_to_world(sim.forklifts[0].position)
	responders.beside = cell
	responders.patient = cell + Vector3(1.25, 0, 0.2)
	responders.patient_kind = Worker.APPRENTICE
	sim.now = sim.ambulance_arrives_s + 20
	_run(responders, sim, 40.0)
	return [sim, responders, world]


func test_the_medics_carry_the_driver_to_the_ambulance() -> void:
	var scene := _injury_scene()
	var sim: Simulation = scene[0]
	var responders: Responders = scene[1]
	check(not responders.medics.aboard and not responders.carrying and not responders.stretcher.visible, "treating")
	sim.now = sim.ambulance_arrives_s + sim.config.treatment_s
	sim._help_arrives()
	responders.patient = Vector3.INF  # SimView stops reporting the patient once the injury is over
	check(sim.injured_forklift == null)
	responders.sync(sim, 0.0, 60.0, 0.05)
	check(responders.carrying and responders.stretcher.visible, "the stretcher comes out")
	var lying := responders.stretcher.get_node("Bed").get_children().filter(func(w: Node) -> bool: return (w as Worker).visible)
	check(lying.size() == 1 and (lying[0] as Worker).kind == Worker.APPRENTICE, "the hurt driver lies on it")
	var seen := false
	for i in 400:
		responders.sync(sim, 0.0, 60.0, 0.05)
		if responders.carrying and responders.stretcher.visible and responders.medics.people[0].visible:
			var mid := (responders.medics.people[0].position + responders.medics.people[1].position) / 2.0
			mid.y = 0.0
			check(responders.stretcher.position.distance_to(mid) < 0.01, "between the medics")
			check(responders.medics.people[0].pose == Worker.Pose.CARRY, "carrying")
			seen = true
		if responders.medics.aboard:
			break
	check(seen)
	check(responders.medics.aboard and not responders.carrying and not responders.stretcher.visible, "loaded")
	check(responders._loaded, "the patient is aboard")
	check(responders.ambulance.progress == 1.0, "still at the scene when loaded: %f" % responders.ambulance.progress)
	_run(responders, sim, 2.0)
	check(responders.ambulance.progress < 1.0, "the ambulance drives home")
	var starts := responders.ambulance.siren_starts
	check(responders.ambulance.siren_on, "the siren is on for the drive home")
	_run(responders, sim, 0.5)
	check(responders.ambulance.progress > 0.0)
	check(responders.ambulance.siren_on and responders.ambulance.siren_starts == starts, "the siren is started once, not every frame: %d -> %d, progress %f loaded %s" % [starts, responders.ambulance.siren_starts, responders.ambulance.progress, responders._loaded])
	_run(responders, sim, 400.0)
	check(responders.ambulance.progress <= 0.0 and responders.medics.aboard)
	_drop_scene(scene)


func test_a_new_call_clears_the_last_carry() -> void:
	var scene := _injury_scene()
	var sim: Simulation = scene[0]
	var responders: Responders = scene[1]
	responders.carrying = true
	responders._loaded = true
	responders.stretcher.visible = true
	_run(responders, sim, 0.1)  # the ambulance is called (amb_called)
	check(not responders.carrying and not responders._loaded and not responders.stretcher.visible, "cleared")
	_drop_scene(scene)


func test_a_new_theft_shows_both_thieves() -> void:
	var scene := _theft_scene()
	var sim: Simulation = scene[0]
	var responders: Responders = scene[1]
	responders.thieves[0].visible = true  # one left over from the last theft
	responders.thieves[1].visible = false
	_run(responders, sim, 0.1)
	check(responders.thieves[0].visible and responders.thieves[1].visible, "both thieves are there")
	_drop_scene(scene)
