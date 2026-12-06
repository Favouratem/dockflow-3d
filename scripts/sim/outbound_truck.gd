class_name OutboundTruck
extends RefCounted
## Serves one route and departs at a fixed deadline.

var id: int
var route: int
var deadline_s: int
var pallets: Array[Pallet] = []
var door_id := -1


func _init(truck_id: int, truck_route: int, deadline: int) -> void:
	id = truck_id
	route = truck_route
	deadline_s = deadline


## Loads a pallet for this truck's route; false for a pallet of another route.
func load(pallet: Pallet, now_s: int) -> bool:
	if pallet.route != route:
		return false
	pallet.status = Pallet.Status.LOADED
	pallet.loaded_s = now_s
	pallets.append(pallet)
	return true
