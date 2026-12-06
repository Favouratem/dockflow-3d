class_name Pallet
extends RefCounted
## One pallet and the moments it passes through the terminal (dockflow/core/entities.py).
## -1 stands for the 2D game's None.

enum Status { ON_TRUCK, STAGED, CARRIED, LOADED, MISSED }

var id: int
var route: int
var status := Status.ON_TRUCK
var due_s := -1
var unloaded_s := -1
var staged_since_s := -1
var picked_s := -1
var loaded_s := -1
var claimed_by := -1  ## forklift id


func _init(pallet_id: int, pallet_route: int) -> void:
	id = pallet_id
	route = pallet_route
