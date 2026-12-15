class_name HarbourSim
extends Simulation
## A shift at the harbour: the same clock, forklifts, batteries, breaks, credits and grade as the
## warehouse, with other things at its two ends.
##
##   - A ship moors at the berth (inbound door 0) and the crane takes its cargo off, LIFT pallets at a
##     time, onto the landing squares. With no room there the crane holds its load and waits.
##   - Vans (the outbound doors) carry config.van_capacity pallets of one route. A van leaves when it is
##     full or at its deadline; the next one needs config.van_gap_s to pull in.
##   - Forklifts take pallets straight to a van that is there and has room; while the landing squares
##     are crowded they stow pallets in the staging squares instead, to keep the crane working.
##   - Gusts of wind stop the crane for a while, and it can break down (a jammed inbound door).
##
## A pallet is missed if it is still on the quay when its van's deadline passes; cargo landed less than
## LATE_S before a deadline is booked on the van after it (Pallet.leaves_s).
##
## New events: GUST_STARTED, GUST_OVER, CRANE_LIFT, STOWED, CRANE_UPGRADE_BOUGHT. The others keep the
## warehouse's names: TRUCK_ARRIVED, DOCKED and TRUCK_EMPTY are about ships, TRUCK_DEPARTED about vans.

const LIFT := 4  ## pallets in one lift of the crane
const LATE_S := 900
const CROWDED := LIFT  ## with fewer free landing squares than this, clearing them comes first
const CRANE := "crane"  ## the market's faster crane


## A van: it stands at its bay from ready_s on.
class Van:
	extends OutboundTruck
	var ready_s := 0
	var capacity := 10

	func here(now_s: int) -> bool:
		return now_s >= ready_s

	func is_full() -> bool:
		return pallets.size() >= capacity


## The quay's floor: the first `landing` slots are the crane's landing squares, the rest is staging.
class QuayArea:
	extends StagingArea
	var landing := 0

	func _init(slot_cells: Array[Vector2i], landing_slots: int) -> void:
		super(slot_cells)
		landing = landing_slots

	func landing_free() -> int:
		return _slots.slice(0, landing).count(null)

	func is_landing(pallet: Pallet) -> bool:
		var slot := _slots.find(pallet)
		return slot >= 0 and slot < landing

	## The crane's lift goes down on free landing squares.
	func land(pallet: Pallet, now_s: int) -> void:
		for i in landing:
			if _slots[i] == null:
				put(i, pallet, now_s)
				return
		push_error("no free landing square")

	func put(slot: int, pallet: Pallet, now_s: int) -> void:
		_slots[slot] = pallet
		pallet.status = Pallet.Status.STAGED
		pallet.staged_since_s = now_s

	## The free staging slot nearest a cell, none of those in `taken`; -1 when there is none.
	func nearest_free(cell: Vector2i, taken := []) -> int:
		var best := -1
		var best_d := 0
		for i in range(landing, _slots.size()):
			if _slots[i] != null or taken.has(i):
				continue
			var d := absi(cells[i].x - cell.x) + absi(cells[i].y - cell.y)
			if best < 0 or d < best_d:
				best = i
				best_d = d
		return best

	## A pallet put down by a stopped forklift: in staging, or on a landing square if that is full.
	func add(pallet: Pallet, now_s: int, near: Variant = null) -> Vector2i:
		var slot := nearest_free(near if near != null else cells[0])
		if slot < 0:
			slot = _slots.find(null)
		if slot < 0:
			push_error("the quay is full")
			return Vector2i(-1, -1)
		put(slot, pallet, now_s)
		return cells[slot]


var quay: QuayArea
## What things are called here, for the panels and messages (RailSim has its own).
var words := {"carrier": "Ship", "carriers": "ships", "waiting": "At anchor", "machine": "the crane", "bay": "a van bay",
	"berth": "The berth is taken", "docks": "Ship %d moors at the quay", "dwell": "ship in port", "wait": "wait at anchor",
	"title": "Harbour", "floor": "Quay"}
var moor_left := 0  ## seconds until the ship is tied up and the crane can start
var lift_left := 0  ## seconds left of the crane's lift; 0 between lifts
var lift_total := 1
var holding := false  ## the load hangs over the quay, waiting for free landing squares
var gust_until := -1  ## the wind stops the crane until then
var _gust_rng := RandomNumberGenerator.new()


func _init(scenario: ScenarioConfig, doors: DoorStrategies.Strategy = null, rule: DispatchRules.Rule = null,
		terminal: TerminalLayout = null) -> void:
	super(scenario, doors, rule, terminal if terminal != null else HarbourLayout.new())
	quay = QuayArea.new(layout.staging_cells, (layout as HarbourLayout).landing)
	staging = quay
	upgrades[CRANE] = 0
	_gust_rng.seed = config.seed * 7907 + 29
	arrivals.schedule = _ships()


## The shift's ships, about config.mean_interarrival_s apart, the first one soon after the start and
## none so late that it could not be unloaded.
func _ships() -> Array[InboundTruck]:
	var rng := RandomNumberGenerator.new()
	rng.seed = config.seed
	var out: Array[InboundTruck] = []
	var pallet_id := 0
	var t := 240.0
	while t < config.shift_seconds - 3000:
		var cargo: Array[Pallet] = []
		for i in rng.randi_range(config.min_pallets_per_truck, config.max_pallets_per_truck):
			cargo.append(Pallet.new(pallet_id, rng.randi_range(0, config.routes - 1)))
			pallet_id += 1
		out.append(InboundTruck.new(out.size(), int(t), cargo))
		t += config.mean_interarrival_s * rng.randf_range(0.85, 1.15)
	return out


## Seconds between two departures on a route, and what one takes.
func interval(_route: int) -> int:
	return config.departure_interval_s


func capacity(_route: int) -> int:
	return config.van_capacity


func van(route: int) -> Van:
	return outbound_doors[route].truck as Van


var ship: InboundTruck:
	get:
		return inbound_doors[0].truck as InboundTruck


var gusting: bool:
	get:
		return now < gust_until


## Seconds for one lift of the crane: shorter after the market's upgrade.
func lift_s() -> int:
	return config.crane_lift_s * 100 / (100 + config.crane_upgrade_pct * upgrades[CRANE])


## How far the crane is through its lift, 0 to 1 (1: the load is down, or held just above the quay).
func lift_progress() -> float:
	return 1.0 - float(lift_left) / lift_total if lift_left > 0 else 0.0


## What the crane is doing, for its label.
func crane_text() -> String:
	if inbound_doors[0].is_jammed:
		return "BROKEN %s  (click: repair %d cr)" % [_mmss(inbound_doors[0].jammed_until - now), config.door_repair_cost]
	if gusting:
		return "STOPPED BY WIND %s" % _mmss(gust_until - now)
	if ship == null:
		return "waiting for a ship"
	if moor_left > 0:
		return "ship mooring"
	return "NO ROOM: clear the landing squares" if holding else "unloading"


static func _mmss(seconds: int) -> String:
	return "%02d:%02d" % [maxi(seconds, 0) / 60, maxi(seconds, 0) % 60]


func door_name(door: DockDoor) -> String:
	return "the crane" if door.inbound else "van bay R%d" % (door.id + 1)


## What needs the player's attention here, for the HUD's banner.
func alert() -> String:
	if inbound_doors[0].is_jammed:
		return "The crane broke down!  Click it to repair it (%d cr), or wait %s" % [config.door_repair_cost, _mmss(inbound_doors[0].jammed_until - now)]
	if gusting:
		return "Strong wind: the crane stands still for %s" % _mmss(gust_until - now)
	return "The landing squares are full: the crane waits" if holding else ""


func jam_door(door: DockDoor, duration_s: int) -> void:
	super(door, duration_s)
	notices[-1] = "%s Click it to repair (%d cr)" % ["The crane broke down!" if door.inbound else "Van bay R%d is blocked!" % (door.id + 1), config.door_repair_cost]


# ----------------------------------------------------------------- market


func market() -> Array[Dictionary]:
	var list := super().filter(func(i: Dictionary) -> bool: return i.key != Market.FLOODLIGHTS)
	list.append({"key": CRANE, "name": "Faster crane", "description": "The crane lifts %d %% faster" % config.crane_upgrade_pct,
		"price": config.crane_upgrade_cost, "limit": 1})
	return list


## A campaign shift's upgrades from the level's shift before, the faster crane (or wagon crew) too.
func carry_over(start_credits: int, bought: Dictionary) -> void:
	super(start_credits, bought)
	upgrades[CRANE] = bought.get(CRANE, 0)


func buy(key: String) -> bool:
	if key != CRANE:
		return super(key)
	if not can_buy(key):
		return false
	var item: Dictionary = market().filter(func(i: Dictionary) -> bool: return i.key == key)[0]
	_spend(item.price)
	upgrades[CRANE] += 1
	_log("CRANE_UPGRADE_BOUGHT")
	notices.append("Bought: " + item.name)
	return true


# ----------------------------------------------------------------- ships and the crane


func _arrivals() -> void:
	for truck in arrivals.release(now):
		if config.special_cargo:  # by the pallet: a whole ship of chilled cargo would be lost at once
			for p in truck.pallets:
				var roll := _cargo_rng.randi_range(1, 100)
				p.priority = roll <= config.priority_pct
				p.cold = not p.priority and roll <= config.priority_pct + config.cold_truck_pct
		yard.append(truck)
		_log("TRUCK_ARRIVED", {"truck_id": truck.id})
		notices.append("%s %d is in with %d pallets" % [words.carrier, truck.id + 1, truck.pallets.size()])


func _dock(truck: InboundTruck, door: DockDoor) -> void:
	super(truck, door)
	moor_left = config.moor_s
	lift_left = 0
	holding = false


func _unload() -> void:
	var door := inbound_doors[0]
	if ship == null:
		return
	door.busy_s += 1
	if moor_left > 0:
		moor_left -= 1
		return
	if door.blocked or gusting:
		return
	if lift_left == 0:
		lift_total = lift_s()
		lift_left = lift_total
		_log("CRANE_LIFT", {"truck_id": ship.id})
	var load := mini(LIFT, ship.pallets.size())
	if lift_left == 1 and quay.landing_free() < load:
		holding = true
		return
	holding = false
	lift_left -= 1
	if lift_left > 0:
		return
	for i in load:
		_land(ship.take_pallet(), door)
	if ship.is_empty:
		_release_ship(door)


func _release_ship(door: DockDoor) -> void:
	var leaving := ship
	door.undock()
	leaving.empty_s = now
	kpi.dwell_times_s.append(now - leaving.arrival_s)
	_log("TRUCK_EMPTY", {"truck_id": leaving.id, "door_id": door.id})


## Puts a pallet on a landing square (slot; -1 for any free one) and books it on its van.
func _land(pallet: Pallet, door: DockDoor, slot := -1) -> void:
	pallet.unloaded_s = now
	pallet.leaves_s = van(pallet.route).deadline_s
	if pallet.leaves_s - now < LATE_S:
		pallet.leaves_s += interval(pallet.route)
	pallet.due_s = pallet.leaves_s
	if pallet.priority:
		pallet.due_s -= config.priority_lead_s
	if pallet.cold:
		pallet.due_s = mini(pallet.due_s, now + config.cold_limit_s)
	if slot >= 0:
		quay.put(slot, pallet, now)
	else:
		quay.land(pallet, now)
	kpi.unloaded += 1
	_log("PALLET_UNLOADED", {"truck_id": ship.id, "pallet_id": pallet.id, "door_id": door.id})


# ----------------------------------------------------------------- forklifts


## Room left in a route's van for another pallet, counting those already on their way to it.
func _has_room(route: int) -> bool:
	var v := van(route)
	if not v.here(now + 20) or outbound_doors[route].blocked:
		return false
	var coming := 0
	for f in forklifts:
		if f.stow_slot < 0 and ((f.carried != null and f.carried.route == route) or (f.target != null and f.target.route == route)):
			coming += 1
	return v.pallets.size() + coming < v.capacity


func _dispatch() -> void:
	for forklift in forklifts:
		if forklift.state != Forklift.State.IDLE:
			continue
		if forklift.charge_requested:
			_go_to_charger(forklift)
			continue
		if forklift.break_requested:
			_go_on_break(forklift)
			continue
		var waiting := staging.unclaimed()
		var loadable := waiting.filter(func(p: Pallet) -> bool:
			return _has_room(p.route) and forklift_routes.get(forklift.id, p.route) == p.route)
		var crowded := quay.landing_free() < CROWDED
		if crowded:
			var landed := loadable.filter(quay.is_landing)
			if not landed.is_empty():
				loadable = landed
			elif _stow(forklift, waiting):
				continue
		if loadable.is_empty():
			continue
		var pallet := dispatch_rule.select(forklift, loadable, self)
		if pallet != null:
			forklift.assign(pallet, path(forklift.position, staging.cell_of(pallet)), handling_time_s)


## Sends a forklift to move the nearest landed pallet to a staging square.
func _stow(forklift: Forklift, waiting: Array[Pallet]) -> bool:
	var taken := forklifts.map(func(f: Forklift) -> int: return f.stow_slot)
	var best: Pallet = null
	var best_d := 0
	for p in waiting:
		if quay.is_landing(p):
			var d := distance(forklift.position, staging.cell_of(p))
			if best == null or d < best_d:
				best = p
				best_d = d
	if best == null:
		return false
	var slot := quay.nearest_free(staging.cell_of(best), taken)
	if slot < 0:
		return false
	forklift.assign(best, path(forklift.position, staging.cell_of(best)), handling_time_s)
	forklift.stow_slot = slot
	return true


func _pick(forklift: Forklift) -> void:
	if forklift.stow_slot < 0:
		super(forklift)
		return
	var pallet := forklift.target
	staging.remove(pallet)
	forklift.pick_up(pallet, path(forklift.position, quay.cells[forklift.stow_slot]), now, handling_time_s)
	_log("PICKED", {"pallet_id": pallet.id, "forklift_id": forklift.id})


func _drop_off(forklift: Forklift) -> void:
	if forklift.stow_slot >= 0:
		var slot := forklift.stow_slot
		if quay.pallet_at(slot) != null:  # a stopped forklift left its pallet there
			slot = quay.nearest_free(forklift.position, forklifts.map(func(f: Forklift) -> int: return f.stow_slot))
			if slot >= 0:
				forklift.stow_slot = slot
				forklift.path = path(forklift.position, quay.cells[slot]).slice(1)
			return
		var pallet := forklift.drop()
		pallet.claimed_by = -1
		quay.put(slot, pallet, now)
		_log("STOWED", {"pallet_id": pallet.id, "forklift_id": forklift.id})
		return
	var v := van(forklift.carried.route)
	if not v.here(now) or v.is_full():
		forklift.waiting_at_door = true  # for the next van
		return
	super(forklift)


# ----------------------------------------------------------------- vans


func _new_outbound_truck(route: int, deadline_s: int) -> OutboundTruck:
	var v := Van.new(_next_outbound_id, route, deadline_s)
	v.capacity = capacity(route)
	v.ready_s = now + config.van_gap_s if now > 0 else 0
	_next_outbound_id += 1
	return v


func _departures() -> void:
	for route in outbound_doors.size():
		var door := outbound_doors[route]
		var v := van(route)
		var late := v.deadline_s <= now
		if not late and not (v.is_full() and not door.blocked):
			continue
		door.undock()
		_log("TRUCK_DEPARTED", {"truck_id": v.id, "door_id": door.id, "pallets": v.pallets.size()})
		if late:
			_leave_behind(route)
		var next := v.deadline_s
		if late or next <= now + config.van_gap_s:
			next += interval(route)
		door.dock(_new_outbound_truck(route, next))


## At a deadline: the pallets booked on that van and still on the quay are missed.
func _leave_behind(route: int) -> void:
	for pallet in staging.by_route(route):
		if pallet.leaves_s > now:
			continue
		for f in forklifts:
			if f.target == pallet:
				f.reset()
		staging.remove(pallet)
		_miss(pallet)
	for f in forklifts:
		if f.carried != null and f.carried.route == route and f.carried.leaves_s <= now:
			var pallet := f.carried
			f.reset()
			_miss(pallet)


# ----------------------------------------------------------------- wind


func _random_events() -> void:
	super()
	if not random_events:
		return
	if gust_until == now:
		_log("GUST_OVER")
		notices.append("The wind drops: the crane works again")
	var gap := config.gust_mtbf_s / (3.0 if weather != Weather.CLEAR else 1.0)
	if not gusting and _gust_rng.randf() < 1.0 / gap:
		start_gust(_gust_rng.randi_range(config.gust_min_s, config.gust_max_s))


## Wind too strong for the crane (the random events, and tests).
func start_gust(duration_s: int) -> void:
	gust_until = now + duration_s
	_log("GUST_STARTED")
	notices.append("Strong wind! The crane must stop for %d min" % ceili(duration_s / 60.0))
