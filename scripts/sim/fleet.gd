class_name Fleet
extends RefCounted
## The forklifts, their batteries and the charging station, ported from the 2D game
## (dockflow/core/simulation.py and entities.py: Forklift, _move_forklifts, send_to_charger,
## _charge, _stop, _recoveries; the numbers from config.py).
##
## The rules are the 2D game's:
##  - a battery drains one second per second of work (driving or handling), never while idle;
##  - a flat battery stops the forklift where it is; it recovers on its own after
##    self_repair_s with a quarter charge, or the player pays for a trip to the charger;
##  - a trip to the charger costs CHARGE_COST credits, or REPAIR_COST for a broken forklift,
##    whose repair adds a quarter of a full charge time at the station;
##  - a forklift carrying a pallet delivers it first; one on its way to a pallet leaves it;
##  - the station charges CHARGER_SLOTS forklifts at a time, the others queue;
##  - batteries start at staggered levels (100, 80, 60, 40 %).
## Two changes for 3D: time runs continuously (step(dt)), and the 3D clock is
## TWO_D_SECONDS_PER_SECOND times faster than the 2D game's seconds, so a battery lasts nine
## minutes of play instead of 90 and a full charge one minute. And a forklift keeps its charging point until it is full
## (in 2D the lowest-numbered forklifts at the station charge first).
##
## Until the whole simulation is ported, forklifts do demo work: fetch a pallet from a staging
## slot and take it to an exit door, earning CREDITS_PER_PALLET.

enum State { IDLE, TO_PICKUP, TO_DROP, TO_CHARGER, CHARGING, DOWN }

const TWO_D_SECONDS_PER_SECOND := 10.0
# dockflow/config.py, in the 2D game's seconds:
const BATTERY_CAPACITY_2D := 5400.0
const CHARGE_TIME_2D := 600.0
const SELF_REPAIR_2D := 2700.0
const FAILURE_MTBF_2D := 5400.0  ## mean time between breakdowns, whole fleet
const HANDLING_TIME_2D := 15.0
const CHARGER_SLOTS := 2
const CHARGE_COST := 20
const REPAIR_COST := 35
const CREDITS_PER_PALLET := 1
const SPEED_MPS := 5.0  ## the 3D forklifts' driving speed


class Forklift:
	var id: int
	var state := State.IDLE
	var position: Vector2  ## in cells, continuous; cell centres are whole numbers + 0.5
	var path: Array[Vector2i] = []
	var battery_s := INF
	var broken := false
	var down_until := -1.0
	var charge_requested := false
	var handling_left := 0.0
	var pickup := Vector2i(-1, -1)  ## the staging slot it is fetching from
	var carrying := false
	var drop := Vector2i(-1, -1)
	var heading := Vector2(0, 1)

	func _init(number: int, cell: Vector2i) -> void:
		id = number
		position = Vector2(cell) + Vector2(0.5, 0.5)

	var flat: bool:
		get:
			return battery_s <= 0.0

	var cell: Vector2i:
		get:
			return Vector2i(floori(position.x), floori(position.y))

	var working: bool:
		get:
			return state == State.TO_PICKUP or state == State.TO_DROP


var layout: TerminalLayout
var forklifts: Array[Forklift] = []
var events_enabled := true  ## batteries and charging; off, batteries are endless (2D experiments)
var battery_capacity_s := BATTERY_CAPACITY_2D / TWO_D_SECONDS_PER_SECOND
var charge_time_s := CHARGE_TIME_2D / TWO_D_SECONDS_PER_SECOND
var self_repair_s := SELF_REPAIR_2D / TWO_D_SECONDS_PER_SECOND
var handling_time_s := HANDLING_TIME_2D / TWO_D_SECONDS_PER_SECOND
var auto_charge_below := 0.2  ## send a forklift to charge (paying) below this level; 0: only the player
var demo_work := true  ## idle forklifts fetch pallets; tests turn it off
var random_events := true  ## breakdowns at random; tests turn them off
var failure_mtbf_s := FAILURE_MTBF_2D / TWO_D_SECONDS_PER_SECOND
var credits := 0  ## the 2D game starts at 0; the 3D demo gives some (see FleetView)
var credits_spent := 0
var now := 0.0
var notices: Array[String] = []  ## one-line news for the player, drained by the HUD
var _slots: Array[int] = []  ## forklift id at each charging point, -1 free
var _queue: Array[int] = []  ## forklift ids waiting at the station, first come first served
var _astar := AStarGrid2D.new()
var _rng := RandomNumberGenerator.new()
var _claimed := {}  ## staging cell -> forklift id


func _init(terminal: TerminalLayout, count: int = 4, seed_value: int = 3) -> void:
	layout = terminal
	_rng.seed = seed_value
	_slots.resize(CHARGER_SLOTS)
	_slots.fill(-1)
	_astar.region = Rect2i(0, 0, layout.width, layout.height)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	for y in layout.height:
		for x in layout.width:
			_astar.set_point_solid(Vector2i(x, y), not layout.is_walkable(Vector2i(x, y)))
	for i in count:
		var f := Forklift.new(i, layout.forklift_homes[i % layout.forklift_homes.size()])
		f.battery_s = battery_capacity_s * (1.0 - 0.2 * (i % 4))  # staggered, as in 2D
		forklifts.append(f)


# ------------------------------------------------------------------ the player's actions


## Credits for a visit to the charging station: a repair costs more than a charge.
func charge_price(f: Forklift) -> int:
	return REPAIR_COST if f.broken else CHARGE_COST


## Pays for a charge (or repair) and sends the forklift to the station. Refused when events are
## off, it is already going or charging, or there are not enough credits.
func send_to_charger(f: Forklift) -> bool:
	if not events_enabled or not forklifts.has(f):
		return false
	if f.charge_requested or f.state == State.TO_CHARGER or f.state == State.CHARGING:
		return false
	var price := charge_price(f)
	if credits < price:
		return false
	credits -= price
	credits_spent += price
	if f.state == State.TO_DROP:
		f.charge_requested = true  # after this delivery
	else:
		if f.state == State.TO_PICKUP:
			_release(f)  # the claimed pallet is free for others again
		_go_to_charger(f)
	return true


## A breakdown (random events, tests).
func break_forklift(f: Forklift) -> void:
	f.broken = true
	if f.state == State.TO_CHARGER or f.state == State.CHARGING:
		return  # already paid: it is towed on to the charger
	_stop(f)
	notices.append("Forklift %d broke down! Send it to the charger (%d cr)" % [f.id + 1, REPAIR_COST])


## Battery level from 0 to 1 (1 when batteries are off).
func level(f: Forklift) -> float:
	return 1.0 if not events_enabled else clampf(f.battery_s / battery_capacity_s, 0.0, 1.0)


## Where a forklift stands at the station: 0 .. CHARGER_SLOTS - 1 a charging point,
## CHARGER_SLOTS + n the n-th place in the queue, -1 not at the station.
func station_spot(f: Forklift) -> int:
	var slot := _slots.find(f.id)
	if slot >= 0:
		return slot
	var place := _queue.find(f.id)
	return CHARGER_SLOTS + place if place >= 0 else -1


func is_charging(f: Forklift) -> bool:
	return _slots.has(f.id)


# ------------------------------------------------------------------ time


func step(dt: float) -> void:
	now += dt
	_random_breakdowns(dt)
	_recoveries()
	_dispatch()
	for f in forklifts:
		_move(f, dt)


func _random_breakdowns(dt: float) -> void:
	if not (events_enabled and random_events) or _rng.randf() >= dt / failure_mtbf_s:
		return
	var working: Array[Forklift] = []
	for f in forklifts:
		if f.state != State.DOWN and f.state != State.TO_CHARGER and f.state != State.CHARGING:
			working.append(f)
	if not working.is_empty():
		break_forklift(working[_rng.randi_range(0, working.size() - 1)])


func _recoveries() -> void:
	for f in forklifts:
		if f.state == State.DOWN and f.down_until >= 0.0 and now >= f.down_until:
			f.broken = false
			f.battery_s = maxf(f.battery_s, 0.25 * battery_capacity_s)
			f.down_until = -1.0
			f.state = State.IDLE
			notices.append("Forklift %d is back in service" % (f.id + 1))


func _dispatch() -> void:
	for f in forklifts:
		if events_enabled and auto_charge_below > 0.0 and (level(f) < auto_charge_below or f.broken):
			send_to_charger(f)  # paid as if the player sent it; quietly refused without the credits
		if f.state != State.IDLE:
			continue
		if f.charge_requested:
			_go_to_charger(f)
		elif demo_work:
			_demo_job(f)


func _move(f: Forklift, dt: float) -> void:
	match f.state:
		State.IDLE, State.DOWN:
			return
		State.TO_CHARGER:
			if _advance(f, dt):  # towed if flat: no battery used
				f.state = State.CHARGING
				f.handling_left = charge_time_s / 4.0 if f.broken else 0.0  # a repair
				_queue.append(f.id)
			return
		State.CHARGING:
			_charge(f, dt)
			return
	if events_enabled:
		f.battery_s -= dt
		if f.flat:
			_stop(f)
			notices.append("Forklift %d battery empty! Send it to the charger (%d cr)" % [f.id + 1, CHARGE_COST])
			return
	if not _advance(f, dt):
		return
	if f.state == State.TO_PICKUP:
		_claimed.erase(f.pickup)
		f.carrying = true
		f.state = State.TO_DROP
		f.path = _path(f.cell, f.drop)
		f.handling_left = handling_time_s
	else:
		f.carrying = false
		credits += CREDITS_PER_PALLET
		f.state = State.IDLE


## Charging points are taken first come, first served; the others wait in the queue.
func _charge(f: Forklift, _dt: float) -> void:
	var slot := _slots.find(f.id)
	if slot < 0:
		var free := _slots.find(-1)
		if free < 0 or _queue.front() != f.id:
			return
		_queue.pop_front()
		_slots[free] = f.id
		slot = free
	f.battery_s = minf(battery_capacity_s, f.battery_s + battery_capacity_s / charge_time_s * _dt)
	if f.handling_left > 0.0:
		f.handling_left = maxf(0.0, f.handling_left - _dt)
	if f.battery_s >= battery_capacity_s and f.handling_left == 0.0:
		f.broken = false
		f.state = State.IDLE
		_slots[slot] = -1
		notices.append("Forklift %d is charged and back to work" % (f.id + 1))


## Drives along the path, then spends handling_left; true once both are done.
func _advance(f: Forklift, dt: float) -> bool:
	var distance := SPEED_MPS / TerminalLayout.CELL_SIZE * dt  # cells
	while distance > 0.0 and not f.path.is_empty():
		var target := Vector2(f.path[0]) + Vector2(0.5, 0.5)
		var to_go := f.position.distance_to(target)
		if to_go > 0.001:
			f.heading = (target - f.position) / to_go
		if to_go <= distance:
			f.position = target
			f.path.pop_front()
			distance -= to_go
		else:
			f.position += f.heading * distance
			distance = 0.0
	if not f.path.is_empty():
		return false
	if f.handling_left > 0.0:
		f.handling_left -= dt
		return f.handling_left <= 0.0
	return true


func _go_to_charger(f: Forklift) -> void:
	f.charge_requested = false
	f.down_until = -1.0
	f.handling_left = 0.0
	f.carrying = false
	f.path = _path(f.cell, layout.charger_cell)
	f.state = State.TO_CHARGER


## Stops a forklift where it is; its pallet goes back to staging (as in 2D).
func _stop(f: Forklift) -> void:
	var paid_charge := f.charge_requested
	f.charge_requested = false
	_release(f)
	f.path.clear()
	f.handling_left = 0.0
	f.carrying = false
	f.state = State.DOWN
	f.down_until = now + self_repair_s
	if paid_charge:  # already paid for the charger: towed there now
		_go_to_charger(f)


func _release(f: Forklift) -> void:
	if _claimed.get(f.pickup, -1) == f.id:
		_claimed.erase(f.pickup)
	f.pickup = Vector2i(-1, -1)


func _demo_job(f: Forklift) -> void:
	var free: Array[Vector2i] = []
	for cell in layout.staging_cells:
		if not _claimed.has(cell):
			free.append(cell)
	if free.is_empty() or layout.outbound_doors.is_empty():
		return
	f.pickup = free[_rng.randi_range(0, free.size() - 1)]
	_claimed[f.pickup] = f.id
	f.drop = layout.outbound_doors[_rng.randi_range(0, layout.outbound_doors.size() - 1)]
	f.path = _path(f.cell, f.pickup)
	f.handling_left = handling_time_s
	f.state = State.TO_PICKUP


func _path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for p in _astar.get_id_path(from, to, true):
		cells.append(p)
	if not cells.is_empty() and cells[0] == from:
		cells.pop_front()
	return cells
