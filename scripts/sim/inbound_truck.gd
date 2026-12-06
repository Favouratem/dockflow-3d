class_name InboundTruck
extends RefCounted
## Arrives with pallets and is unloaded one pallet at a time.

var id: int
var arrival_s: int
var pallets: Array[Pallet] = []
var door_id := -1
var docked_s := -1
var empty_s := -1
var unload_timer := 0
var cold := false  ## 3D: a reefer truck, every pallet chilled

var is_empty: bool:
	get:
		return pallets.is_empty()


func _init(truck_id: int, arrival: int, load: Array[Pallet]) -> void:
	id = truck_id
	arrival_s = arrival
	pallets = load.duplicate()


## Removes and returns the next pallet to unload; null (and an error) when empty.
func take_pallet() -> Pallet:
	if pallets.is_empty():
		push_error("inbound truck %d is already empty" % id)
		return null
	return pallets.pop_front()
