class_name Worker
extends Node3D
## One of the player's rigged people (assets/models/people). They face +Z and stand on their origin.
## Move the node and it walks or runs by itself, turned the way it goes; the pose (Pose) sets what the arms and
## legs do on top of that: carry a load, read a tablet, talk, sit at a wheel.

enum Pose { NONE, CARRY, READ, TALK, SIT, SIT_FLOOR, HANDS_UP }

const PICKER := "order-picker-base"
const APPRENTICE := "warehouse-apprentice-base"
const SUPERVISOR := "shift-supervisor-base"
const POLICE := "police-officer"
const FIREFIGHTER := "firefighter"
const THIEF := "egg-poacher"  ## the thieves; its file has no animations either
const PARAMEDIC := "paramedic"
const PATROLLER := "piste-patroller"  ## the ambulance's second medic, in rescue red
const STRIDE := 1.5  ## metres a second the Walk animation shows
const RUN_STRIDE := 3.6

var kind := ""  ## which model it is (PICKER ...)
var pose := Pose.NONE
var turns := true  ## faces the way it moves
var rest_yaw := 0.0  ## ... and this way when it stands (in its parent)
var tablet: Node3D

var _anim: AnimationPlayer
var _last := Vector3.INF
var _speed := 0.0


static func make(kind: String, size := 1.0) -> Worker:
	var worker := Worker.new()
	worker._setup(kind, size)
	return worker


func _setup(model_kind: String, size: float) -> void:
	kind = model_kind
	var model := Models.scene("res://assets/models/people/%s.glb" % kind)
	model.scale = Vector3.ONE * size
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		(part.mesh.surface_get_material(0) as BaseMaterial3D).vertex_color_use_as_albedo = true  # its own colours
	if kind == FIREFIGHTER or kind == THIEF:
		_lend_animations(model)
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in ["Idle", "Walk", "Run"]:
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play("Idle")
	_anim.seek(randf() * 2.0)  # not all in step
	var limbs := Limbs.new()
	limbs.worker = self
	(model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(limbs)


## The firefighter's and the thief's files have no animations: they move like the police officer, who has the same skeleton.
static func _lend_animations(model: Node3D) -> void:
	var lender := Models.scene("res://assets/models/people/%s.glb" % POLICE)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model.add_child(player)
	player.add_animation_library("", (lender.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library(""))
	lender.free()


## Gives them a tablet, shown while they read or talk.
func give_tablet() -> void:
	tablet = Node3D.new()
	_anim.get_parent().add_child(tablet)
	for part: Array in [[Vector3(0.27, 0.19, 0.014), Color8(34, 38, 46), 0.0], [Vector3(0.24, 0.16, 0.004), Color8(170, 214, 244), 0.008]]:
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		node.mesh = mesh
		node.material_override = Models.material(part[1])
		node.position.z = part[2]
		tablet.add_child(node)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := Vector3.ZERO if _last == Vector3.INF else position - _last
	_last = position
	moved.y = 0.0
	_speed = lerpf(_speed, minf(moved.length() / delta, 9.0), minf(1.0, 10.0 * delta))
	if turns:
		var yaw := atan2(moved.x, moved.z) if moved.length() / delta > 0.3 else rest_yaw
		rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, 10.0 * delta))
	var clip := "Idle"
	if pose != Pose.SIT and pose != Pose.SIT_FLOOR and _speed > 0.25:
		clip = "Walk" if _speed < 3.0 else "Run"
	if _anim.current_animation != clip:
		_anim.play(clip, 0.2)
	_anim.speed_scale = 1.0 if clip == "Idle" else clampf(_speed / (STRIDE if clip == "Walk" else RUN_STRIDE), 0.5, 2.0)


## Turns single bones after the animation, about the body's own axes (x: to its left, y: up, z: forward).
class Limbs:
	extends SkeletonModifier3D

	var worker: Worker
	var _weight := 0.0
	var _shown := Pose.NONE

	func _process_modification_with_delta(delta: float) -> void:
		if worker.pose != _shown and _weight > 0.0 and worker.pose == Pose.NONE:
			_weight = maxf(0.0, _weight - 5.0 * delta)  # let go slowly
		else:
			if worker.pose != _shown:
				_shown = worker.pose
			_weight = minf(1.0, _weight + 5.0 * delta)
		if _weight <= 0.0:
			_shown = worker.pose
		var t := Time.get_ticks_msec() / 1000.0
		match _shown:
			Pose.CARRY:
				_arms(-35.0, -50.0, 0.0)
			Pose.READ:
				_arms(-22.0, -78.0, 42.0)
				_turn("RightForeArm", Vector3(-9.0 * absf(sin(t * 6.5)), 8.0 * sin(t * 2.3), 0))  # tapping
				_turn("Head", Vector3(24.0, 5.0 * sin(t * 1.6), 0))
			Pose.TALK:
				_turn("LeftArm", Vector3(-28, 0, 0))
				_turn("LeftForeArm", Vector3(-70, -42, 0))
				_turn("RightArm", Vector3(-38.0 + 8.0 * sin(t * 2.1), 0, -10))
				_turn("RightForeArm", Vector3(-72.0 + 20.0 * sin(t * 4.3), 25.0 * sin(t * 2.7), 0))
				_turn("Head", Vector3(5.0 * sin(t * 3.4), 8.0 * sin(t * 1.1), 0))
			Pose.HANDS_UP:  # both upper arms out and up, the forearms straight up
				_turn("LeftArm", Vector3(0, 0, 75.0 + 4.0 * sin(t * 3.1)))
				_turn("RightArm", Vector3(0, 0, -75.0 - 4.0 * sin(t * 3.1)))
				_turn("LeftForeArm", Vector3(0, 0, 80.0))
				_turn("RightForeArm", Vector3(0, 0, -80.0))
				_turn("Head", Vector3(-6, 0, 0))
			Pose.SIT, Pose.SIT_FLOOR:
				var floor := _shown == Pose.SIT_FLOOR
				for side: String in ["Left", "Right"]:
					_turn(side + "UpLeg", Vector3(-82.0 if not floor else -100.0, 0, 0))
					_turn(side + "Leg", Vector3(78.0 if not floor else 50.0, 0, 0))
					if floor:
						_turn(side + "Foot", Vector3(45.0, 0, 0))
				if floor:
					_turn("Spine1", Vector3(14, 0, 0))
					_turn("Head", Vector3(18, 0, 0))
					_arms(-45.0, -20.0, 8.0)
				else:
					_arms(-40.0, -45.0, 10.0)
		if worker.tablet != null:
			worker.tablet.visible = _shown == Pose.READ or _shown == Pose.TALK
			var skeleton := get_skeleton()
			var hand := skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin
			worker.tablet.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-140.0), 0, 0)), hand + Vector3(-0.1, 0.07, 0.06))

	## Both arms alike: the upper arm, the forearm, and how far the hands come together (degrees).
	func _arms(upper: float, fore: float, inward: float) -> void:
		_turn("LeftArm", Vector3(upper, 0, 0))
		_turn("RightArm", Vector3(upper, 0, 0))
		_turn("LeftForeArm", Vector3(fore, -inward, 0))
		_turn("RightForeArm", Vector3(fore, inward, 0))

	func _turn(bone: String, degrees: Vector3) -> void:
		var skeleton := get_skeleton()
		var index := skeleton.find_bone(bone)
		var at := skeleton.get_bone_global_pose(index)
		at.basis = Basis.from_euler(degrees * PI / 180.0 * _weight) * at.basis
		skeleton.set_bone_global_pose(index, at)
