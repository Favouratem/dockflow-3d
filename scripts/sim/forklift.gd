class_name Forklift
extends RefCounted
## Carries one pallet at a time: idle -> to pickup -> to drop -> idle (dockflow/core/entities.py).

enum State { IDLE, TO_PICKUP, TO_DROP, TO_CHARGER, CHARGING, DOWN, TO_BREAK, ON_BREAK }

var id: int
var position: Vector2i
var state := State.IDLE
var path: Array[Vector2i] = []
var target: Pallet = null
var carried: Pallet = null
var cells_travelled := 0
var busy_s := 0
var handling_left := 0
var battery_s := INF  ## seconds of work left; infinite when batteries are off
var broken := false
var down_until := -1  ## when a DOWN forklift recovers on its own
var charge_requested := false  ## go to the charger once the current delivery is done
## 3D: the driver. Breaks are due at break_due_s; break_requested sends them after this delivery.
var break_due_s := -1
var break_until := -1
var break_requested := false
var injured := false  ## the driver is hurt: the forklift waits for the ambulance
var home := Vector2i.ZERO  ## the forklift's bay, where its driver takes breaks
var speed_pct := 100  ## cells per 100 seconds of driving
var move_credit := 0  ## driving progress towards the next cell, in percent
## 3D: the shift's record (the fleet dashboard): pallets loaded by kind, breaks taken, times the
## driver was hurt, and times it was stuck at a closed (jammed or burning) exit door with a pallet for it.
var moved_normal := 0
var moved_priority := 0
var moved_cold := 0
var breaks_taken := 0
var injuries := 0
var door_stops := 0
var stow_slot := -1  ## harbour: the staging slot it is taking a landed pallet to; -1 for a van
var waiting_at_door := false  ## stuck now at its pallet's closed exit door
## 3D only: the cells entered during the last step, for drawing the drive between steps.
var moved: Array[Vector2i] = []

var flat: bool:
	get:
		return battery_s <= 0.0


func _init(forklift_id: int, cell: Vector2i, speed := 100) -> void:
	id = forklift_id
	position = cell
	home = cell
	speed_pct = speed


## Sends an idle forklift to fetch a staged pallet along path (current cell first).
func assign(pallet: Pallet, route: Array[Vector2i], handling_s := 0) -> bool:
	if state != State.IDLE:
		return false
	pallet.claimed_by = id
	target = pallet
	path = route.slice(1)
	handling_left = handling_s
	state = State.TO_PICKUP
	return true


func pick_up(pallet: Pallet, path_to_drop: Array[Vector2i], now_s: int, handling_s := 0) -> bool:
	if carried != null:
		return false
	pallet.status = Pallet.Status.CARRIED
	pallet.picked_s = now_s
	carried = pallet
	target = null
	path = path_to_drop.slice(1)
	handling_left = handling_s
	state = State.TO_DROP
	return true


## The pallet put down; null when the forklift carries nothing.
func drop() -> Pallet:
	var pallet := carried
	if pallet == null:
		return null
	carried = null
	reset()
	return pallet


## Abandons the current task and becomes idle.
func reset() -> void:
	if target != null:
		target.claimed_by = -1
	target = null
	carried = null
	path = []
	handling_left = 0
	waiting_at_door = false
	stow_slot = -1
	state = State.IDLE


## Spends one second: moves along the path, or handles the pallet once the path is done.
## True when the path and the handling time are both finished.
func advance() -> bool:
	if not path.is_empty():
		move_credit += speed_pct
		while move_credit >= 100 and not path.is_empty():
			position = path.pop_front()
			moved.append(position)
			cells_travelled += 1
			move_credit -= 100
		if path.is_empty():
			move_credit = 0
		return path.is_empty() and handling_left == 0
	if handling_left > 0:
		handling_left -= 1
		return handling_left == 0
	return true
