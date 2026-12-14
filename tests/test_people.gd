extends "res://tests/suite.gd"
## The people (Worker): every model has the animations and bones the poses use, and drivers get on and off.


func test_every_model_has_its_animations_and_bones() -> void:
	for kind: String in [Worker.PICKER, Worker.APPRENTICE, Worker.SUPERVISOR, Worker.POLICE, Worker.FIREFIGHTER]:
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
