class_name RailSim
extends HarbourSim
## A shift at the rail terminal. As the harbour, with a freight train for the ship:
##
##   - A train has WAGONS wagons. At each a crew puts one pallet every config.wagon_unload_s on the wagon's
##     own landing squares, so the forklifts can work along the whole platform. A wagon without a free
##     square waits.
##   - Bays 1 and 2 take 53 ft trucks (config.truck_capacity pallets, one every config.departure_interval_s);
##     the others vans (config.van_capacity, every config.van_interval_s). More cargo goes to the trucks.
##   - With random events a train may run late, and a wagon's door can stick (the jammed inbound door): only
##     that wagon stops until the player pays for the repair or it comes free.
##
## Own events: TRAIN_LATE. CRANE_LIFT and the gusts of the harbour do not happen here.

const CREW_TITLE := "Bigger wagon crews"
const TRUCK_SHARE_PCT := 36  ## of the cargo goes on each truck route, the rest on the vans'

var wagon_timers: Array[int] = []  ## seconds until each wagon's next pallet is down
var stuck_wagon := -1
var late := {}  ## train id -> {due, late_s}


func _init(scenario: ScenarioConfig, doors: DoorStrategies.Strategy = null, rule: DispatchRules.Rule = null,
		terminal: TerminalLayout = null) -> void:
	super(scenario, doors, rule, terminal if terminal != null else RailLayout.new())
	words = {"carrier": "Train", "carriers": "trains", "waiting": "At the signal", "machine": "the train", "bay": "a truck or van bay",
		"berth": "The platform is taken", "docks": "Train %d stops at the platform", "dwell": "train at platform", "wait": "wait at signal",
		"title": "Rail terminal", "floor": "Platform"}
	wagon_timers.resize(RailLayout.WAGONS)
	for route in outbound_doors.size():  # the shift's first trucks and vans leave one after another
		van(route).deadline_s = interval(route) + (route % RailLayout.TRUCK_BAYS) * interval(route) / 2


static func is_truck(route: int) -> bool:
	return route < RailLayout.TRUCK_BAYS


func interval(route: int) -> int:
	return config.departure_interval_s if is_truck(route) else config.van_interval_s


func capacity(route: int) -> int:
	return config.truck_capacity if is_truck(route) else config.van_capacity


## The shift's trains: each with its wagons' cargo, some of them late.
func _ships() -> Array[InboundTruck]:
	var rng := RandomNumberGenerator.new()
	rng.seed = config.seed
	var out: Array[InboundTruck] = []
	var pallet_id := 0
	var due := 240.0
	while due < config.shift_seconds - 3000:
		var cargo: Array[Pallet] = []
		var each := rng.randi_range(config.min_pallets_per_truck, config.max_pallets_per_truck) / RailLayout.WAGONS
		for i in each * RailLayout.WAGONS:
			var roll := rng.randi_range(1, 100)
			var route := (0 if roll <= TRUCK_SHARE_PCT else 1) if roll <= 2 * TRUCK_SHARE_PCT else 2 + roll % 2
			var pallet := Pallet.new(pallet_id, route)
			pallet.wagon = i % RailLayout.WAGONS
			cargo.append(pallet)
			pallet_id += 1
		var delay := rng.randi_range(300, 720) if rng.randi_range(1, 100) <= config.late_train_pct and not out.is_empty() else 0
		if not config.events_enabled:
			delay = 0
		if delay > 0:
			late[out.size()] = {"due": int(due), "late_s": delay}
		out.append(InboundTruck.new(out.size(), int(due) + delay, cargo))
		due += config.mean_interarrival_s * rng.randf_range(0.9, 1.1)
	return out


## The pallets still on a wagon of a train.
static func wagon_cargo(train: InboundTruck, wagon: int) -> Array[Pallet]:
	return train.pallets.filter(func(p: Pallet) -> bool: return p.wagon == wagon)


## How far a wagon's crew is with its next pallet, 0 to 1.
func wagon_progress(wagon: int) -> float:
	return 1.0 - float(wagon_timers[wagon]) / lift_s() if ship != null and moor_left == 0 else 0.0


## The free landing square of a wagon, or -1.
func wagon_square(wagon: int) -> int:
	for i in RailLayout.SQUARES:
		var slot := wagon * RailLayout.SQUARES + i
		if quay.pallet_at(slot) == null:
			return slot
	return -1


## Seconds a crew needs for one pallet: shorter after the market's upgrade.
func lift_s() -> int:
	return config.wagon_unload_s * 100 / (100 + config.crane_upgrade_pct * upgrades[CRANE])


func crane_text() -> String:
	var stuck := ""
	if inbound_doors[0].is_jammed:
		stuck = "WAGON %d STUCK %s  (click: repair %d cr)" % [stuck_wagon + 1, _mmss(inbound_doors[0].jammed_until - now), config.door_repair_cost]
	if ship == null:
		return "waiting for a train" if stuck == "" else stuck
	if moor_left > 0:
		return "train stopping"
	if stuck != "":
		return stuck
	return "NO ROOM: clear the platform" if holding else "unloading"


func door_name(door: DockDoor) -> String:
	return "wagon %d" % (stuck_wagon + 1) if door.inbound else "bay R%d" % (door.id + 1)


func alert() -> String:
	if inbound_doors[0].is_jammed:
		return "The door of wagon %d is stuck!  Click the train to repair it (%d cr), or wait %s" % [stuck_wagon + 1, config.door_repair_cost, _mmss(inbound_doors[0].jammed_until - now)]
	return "The platform is full: the wagon crews wait" if holding else ""


func jam_door(door: DockDoor, duration_s: int) -> void:
	if door.inbound:
		stuck_wagon = _gust_rng.randi_range(0, RailLayout.WAGONS - 1)
		if ship != null:  # one with cargo, if there is one
			for i in RailLayout.WAGONS:
				if not wagon_cargo(ship, stuck_wagon).is_empty():
					break
				stuck_wagon = (stuck_wagon + 1) % RailLayout.WAGONS
	super(door, duration_s)
	notices[-1] = "%s Click it to repair (%d cr)" % ["The door of wagon %d is stuck!" % (stuck_wagon + 1) if door.inbound else "Bay R%d is blocked!" % (door.id + 1), config.door_repair_cost]


func market() -> Array[Dictionary]:
	var list := super()
	list[-1].name = CREW_TITLE
	list[-1].description = "The wagons are unloaded %d %% faster" % config.crane_upgrade_pct
	return list


func _arrivals() -> void:
	for id: int in late:
		if late[id].due == now:
			_log("TRAIN_LATE", {"truck_id": id})
			notices.append("Train %d is running %d min late" % [id + 1, late[id].late_s / 60])
	super()


func _dock(truck: InboundTruck, door: DockDoor) -> void:
	super(truck, door)
	for i in wagon_timers.size():
		wagon_timers[i] = lift_s()


func _unload() -> void:
	var door := inbound_doors[0]
	if ship == null:
		return
	door.busy_s += 1
	if moor_left > 0:
		moor_left -= 1
		return
	if door.burning:
		return
	var waiting := 0
	var working := 0
	for w in RailLayout.WAGONS:
		var cargo := wagon_cargo(ship, w)
		if cargo.is_empty() or (door.is_jammed and w == stuck_wagon):
			continue
		working += 1
		if wagon_timers[w] > 1:
			wagon_timers[w] -= 1
			continue
		var square := wagon_square(w)
		if square < 0:
			waiting += 1
			continue
		ship.pallets.erase(cargo[0])
		_land(cargo[0], door, square)
		wagon_timers[w] = lift_s()
	holding = working > 0 and waiting == working
	if ship.is_empty:
		_release_ship(door)


## A wagon's door sticks only while a train stands here.
func _can_jam(door: DockDoor) -> bool:
	return not door.inbound or ship != null


func _random_events() -> void:
	super()
	gust_until = -1  # no crane, no wind to mind
