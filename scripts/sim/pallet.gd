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
var leaves_s := -1  ## harbour: the deadline of the van it is booked on
var wagon := -1  ## rail: the wagon it comes on
var claimed_by := -1  ## forklift id
var priority := false  ## 3D: an urgent pallet, worth a bonus on time
var cold := false  ## 3D: a chilled pallet from a reefer truck: it spoils after cold_limit_s in staging


func _init(pallet_id: int, pallet_route: int) -> void:
	id = pallet_id
	route = pallet_route
