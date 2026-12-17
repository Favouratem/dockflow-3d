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
	_drop_scene(scene)
