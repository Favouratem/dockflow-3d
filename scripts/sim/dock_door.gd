class_name DockDoor
extends RefCounted
## A dock door at a fixed grid cell, occupied by at most one truck.

var id: int
var inbound: bool
var position: Vector2i
var truck: RefCounted = null  ## an InboundTruck or an OutboundTruck
var busy_s := 0
var jammed_until := -1  ## a random event: the door will not open until then
var burning := false  ## a fire (new in 3D): nothing passes until it is out

var is_free: bool:
	get:
		return truck == null

var is_jammed: bool:
	get:
		return jammed_until >= 0

## Jammed or on fire: no pallet passes.
var blocked: bool:
	get:
		return jammed_until >= 0 or burning

## Free and working: a truck can dock here.
var available: bool:
	get:
		return truck == null and jammed_until < 0 and not burning


func _init(door_id: int, is_inbound: bool, cell: Vector2i) -> void:
	id = door_id
	inbound = is_inbound
	position = cell


func dock(new_truck: RefCounted) -> bool:
	if truck != null:
		return false
	truck = new_truck
	new_truck.door_id = id
	return true


## The truck that leaves; null when the door is empty.
func undock() -> RefCounted:
	var leaving := truck
	if leaving != null:
		leaving.door_id = -1
	truck = null
	return leaving
