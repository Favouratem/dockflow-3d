class_name Simulation
extends RefCounted
## One cross-dock shift: owns every entity and the clock, and advances one simulated second per
## step(). A port of the 2D game's dockflow/core/simulation.py, rule for rule; the same step()
## drives the 3D game and the tests.
##
## The phases of a step: arrivals, random events, recoveries, door assignment, unloading,
## dispatch, forklift moves, departures, then a KPI snapshot every snapshot_interval_s.
##
## events lists what happened, {sim_time_s, event, ...ids}, in time order; the view reads it.
## notices holds one-line news for the player; the view drains it.
## New in 3D: TRUCK_EMPTY, when an emptied inbound truck leaves its door; the weather (rain drains
## batteries faster, snow jams doors more often); and fires at the dock doors, which the player
## puts out by calling the fire brigade (FIRE_STARTED, FIRE_BRIGADE_CALLED, FIRE_DAMAGE, FIRE_OUT,
## WEATHER_CHANGED). Both come with the random events, on their own random numbers, so the 2D
## game's events happen at the same moments with them or without. The weather is planned for the
## whole shift at the start (weather_plan), so the HUD can show a forecast.
## Also new in 3D, each behind its own config switch (all off in ScenarioConfig.make, so the 2D
## game's tests see the 2D rules; ScenarioConfig.game turns them on):
##   - the clock and the dark: the late shift runs into the night, when unloading is slower unless
##     the market's yard floodlights are bought;
##   - special cargo: priority pallets (a score bonus on time) and reefer trucks whose chilled
##     pallets spoil if they wait too long (PRIORITY_LOADED, COLD_SPOILED);
##   - driver breaks: due every break_every_s; a driver past due drives slower and, past the grace
##     time, goes on break by themselves (BREAK_STARTED, BREAK_OVER);
##   - emergencies: a hurt driver needs the ambulance (DRIVER_INJURED, AMBULANCE_CALLED,
##     DRIVER_REPLACED); thieves in the yard need the police (THEFT_STARTED, PALLET_STOLEN,
##     POLICE_CALLED, THIEVES_CAUGHT, THIEVES_ESCAPED).

##   - the shift's best forklift protocol (Protocol; PROTOCOL_SETTLED, MANAGER_ADVICE).

enum Weather { CLEAR, RAIN, SNOW }
const WEATHER_NAMES := ["clear", "rain", "snow"]

var config: ScenarioConfig
var door_strategy: DoorStrategies.Strategy
var dispatch_rule: DispatchRules.Rule
var layout: TerminalLayout
var now := 0
var staging: StagingArea
var inbound_doors: Array[DockDoor] = []
var outbound_doors: Array[DockDoor] = []
var forklifts: Array[Forklift] = []
var arrivals: ArrivalGenerator
var yard: Array[InboundTruck] = []
var kpi: KpiTracker
var auto_doors := true  ## false: only the player's requests dock trucks
var random_events: bool
var credits := 0
var credits_earned := 0
var credits_spent := 0
var notices: PackedStringArray = []
var events: Array[Dictionary] = []
var upgrades := {Market.SPEED: 0, Market.FORKLIFT: 0, Market.BATTERY: 0, Market.FLOODLIGHTS: 0}
## Forklift id -> outbound route the player assigned it to; the others follow dispatch_rule.
var forklift_routes := {}
var weather := Weather.CLEAR
var weather_until := -1  ## when the rain or snow stops
var fire_door: DockDoor = null  ## the door on fire, or null
var fire_started_s := -1
var brigade_called_s := -1  ## -1 until the player calls the fire brigade
var fires := 0  ## fires this shift
var fire_losses := 0  ## pallets lost to fires
## The planned rain and snow: {start_s, end_s, kind} in time order (Weather values).
var weather_plan: Array[Dictionary] = []
var injured_forklift: Forklift = null  ## the forklift whose driver is hurt, or null
var ambulance_called_s := -1
var theft_door := -1  ## the exit door the thieves' van stands at, -1 when there are none
var theft_started_s := -1
var police_called_s := -1
## The player's actions that worked, in order, for the replay: {t, do, args} (act()).
var actions: Array[Dictionary] = []

var protocol: Protocol = null  ## null: no protocol to find in this shift

var _paths: Pathfinder
var _next_outbound_id := 0
var _manual_requests: Array = []  ## [truck, door]
var _event_rng := RandomNumberGenerator.new()
var _sky_rng := RandomNumberGenerator.new()  ## fires
var _plan_rng := RandomNumberGenerator.new()  ## the weather plan
var _help_rng := RandomNumberGenerator.new()  ## injuries and thefts
var _cargo_rng := RandomNumberGenerator.new()  ## priority and chilled pallets

var finished: bool:
	get:
		return now >= config.shift_seconds

var handling_time_s: int:
	get:
		return config.handling_time_s / boost

var charger_cell: Vector2i:
	get:
		return layout.charger_cell

var market_cell: Vector2i:
	get:
		return layout.market_cell

## A full battery, longer after the market's battery upgrade.
var battery_capacity_s: float:
	get:
		return config.battery_capacity_s * (100.0 + config.battery_upgrade_pct * upgrades[Market.BATTERY]) / 100.0

## Driving speed of every forklift: the base speed, raised by the market's turbo motors.
var speed_pct: int:
	get:
		return config.forklift_speed_pct * (100 + config.speed_upgrade_pct * upgrades[Market.SPEED]) / 100 * boost

## Protocol.BOOST while the forklifts follow the shift's best protocol, else 1.
var boost: int:
	get:
		return Protocol.BOOST if protocol != null and protocol.matches(dispatch_rule.name, now) else 1


func _init(scenario: ScenarioConfig, doors: DoorStrategies.Strategy = null, rule: DispatchRules.Rule = null,
		terminal: TerminalLayout = null) -> void:
	config = scenario
	var problems := config.errors()
	assert(problems.is_empty(), "; ".join(problems))
	door_strategy = doors if doors != null else DoorStrategies.Fcfs.new()
	dispatch_rule = rule if rule != null else DispatchRules.Fifo.new()
	layout = terminal if terminal != null else TerminalLayout.new(config.inbound_doors, config.outbound_doors, config.staging_slots)
	assert(layout.inbound_doors.size() == config.inbound_doors and layout.outbound_doors.size() == config.outbound_doors,
		"the layout has other door counts than the config")
	assert(layout.staging_cells.size() >= config.staging_slots, "the layout has too few staging slots")
	if config.protocol_seed > 0:
		protocol = Protocol.new(config.protocol_seed)
	_paths = Pathfinder.new(layout.walkable)
	staging = StagingArea.new(layout.staging_cells.slice(0, config.staging_slots))
	for i in layout.inbound_doors.size():
		inbound_doors.append(DockDoor.new(i, true, layout.inbound_doors[i]))
	for i in layout.outbound_doors.size():
		outbound_doors.append(DockDoor.new(i, false, layout.outbound_doors[i]))
	for route in outbound_doors.size():
		outbound_doors[route].dock(_new_outbound_truck(route, config.departure_interval_s + route * config.departure_stagger_s))
	var homes := layout.forklift_homes
	for i in config.forklifts:
		forklifts.append(Forklift.new(i, homes[i % homes.size()], speed_pct))
	if config.events_enabled:
		# Staggered start levels, so the forklifts do not all need the charger at once.
		for i in forklifts.size():
			forklifts[i].battery_s = config.battery_capacity_s * (1.0 - 0.2 * (i % 4))
	arrivals = ArrivalGenerator.new(config)
	kpi = KpiTracker.new(config.shift_seconds, config.forklifts, config.cell_length_m)
	kpi.travel_penalty_per_m = config.travel_penalty_per_m
	# Random events use their own generator: arrivals are identical with events on or off.
	random_events = config.events_enabled
	credits = config.start_credits
	_event_rng.seed = config.seed * 7919 + 17
	_sky_rng.seed = config.seed * 104729 + 31
	_plan_rng.seed = config.seed * 31337 + 5
	_help_rng.seed = config.seed * 65537 + 11
	_cargo_rng.seed = config.seed * 271 + 3
	if config.breaks_enabled:
		for i in forklifts.size():
			forklifts[i].break_due_s = config.break_every_s + (i % 4) * 600  # staggered
	_plan_weather()


# ----------------------------------------------------------------- public interface


## Runs the rest of the shift without drawing and returns the KPIs.
func run() -> Dictionary:
	while not finished:
		step()
	return results()


## Advances the simulation by one simulated second.
func step() -> void:
	if finished:
		return
	for f in forklifts:
		f.moved.clear()
	_protocol()
	_arrivals()
	_random_events()
	_recoveries()
	_breaks()
	_assign_doors()
	_unload()
	_spoil()
	_dispatch()
	_move_forklifts()
	_departures()
	if now % config.snapshot_interval_s == 0:
		kpi.snapshots.append(snapshot())
	now += 1


## The protocol shows whether it matches once it has settled; half way the manager has a suggestion.
func _protocol() -> void:
	if protocol == null:
		return
	var rule := dispatch_rule.name
	if now == protocol.since_s + Protocol.SETTLE_S:
		var match_ := rule == protocol.best
		protocol.tried[rule] = match_
		_log("PROTOCOL_SETTLED", {"rule": rule, "match": match_})
		notices.append(("Protocol %s matches today! Forklifts and credits x%d" % [rule, Protocol.BOOST]) if match_ else "Protocol %s is no match today: try another (D)" % rule)
	if boost > 1:
		protocol.matched_s += 1
	if now == config.shift_seconds / 2:
		_log("MANAGER_ADVICE", {"rule": protocol.advise()})


## Queues the player's choice; applied at the start of the next step. False (nothing queued)
## when the truck is not waiting or the door is not free.
func request_dock(truck: InboundTruck, door: DockDoor) -> bool:
	if not yard.has(truck) or not door.available or not door.inbound:
		return false
	for r in _manual_requests:
		if r[0] == truck or r[1] == door:
			return false
	_manual_requests.append([truck, door])
	return true


## Dedicates a forklift to one outbound route, or releases it with route -1. A dedicated forklift
## only fetches pallets for that route and waits when there are none.
func assign_forklift(forklift: Forklift, route: int) -> bool:
	if not forklifts.has(forklift):
		return false
	if route < 0:
		forklift_routes.erase(forklift.id)
		return true
	if route >= outbound_doors.size():
		return false
	forklift_routes[forklift.id] = route
	return true


# ----------------------------------------------------------------- charging and repairs


## Credits for a visit to the charging station: a repair costs more than a charge.
func charge_price(forklift: Forklift) -> int:
	return config.repair_cost if forklift.broken else config.charge_cost


## Pays for a charge (or repair) and sends the forklift to the charging station. A forklift
## carrying a pallet delivers it first; one on its way to a pallet leaves it. Refused when
## events are off, the forklift is already going or charging, or the player cannot pay.
func send_to_charger(forklift: Forklift) -> bool:
	if not config.events_enabled or not forklifts.has(forklift):
		return false
	if forklift.charge_requested or forklift.state == Forklift.State.TO_CHARGER or forklift.state == Forklift.State.CHARGING:
		return false
	if forklift.injured or forklift.state == Forklift.State.TO_BREAK or forklift.state == Forklift.State.ON_BREAK:
		return false
	var price := charge_price(forklift)
	if credits < price:
		return false
	_spend(price)
	if forklift.state == Forklift.State.TO_DROP:
		forklift.charge_requested = true  # after this delivery
	else:
		if forklift.state == Forklift.State.TO_PICKUP:
			forklift.reset()  # the claimed pallet is free for others again
		_go_to_charger(forklift)
	return true


## Pays to unjam a door at once.
func repair_door(door: DockDoor) -> bool:
	if not door.is_jammed or credits < config.door_repair_cost:
		return false
	_spend(config.door_repair_cost)
	_unjam(door)
	return true


## Makes a door fail to open (the random events, and tests).
func jam_door(door: DockDoor, duration_s: int) -> void:
	door.jammed_until = now + duration_s
	_log("INBOUND_DOOR_JAMMED" if door.inbound else "OUTBOUND_DOOR_JAMMED", {"door_id": door.id})
	var label := "IN %d" % (door.id + 1) if door.inbound else "Outbound R%d" % (door.id + 1)
	notices.append("%s door jammed! Click it to repair (%d cr)" % [label, config.door_repair_cost])


## A breakdown (the random events, and tests).
func break_forklift(forklift: Forklift) -> void:
	forklift.broken = true
	_stop(forklift)
	_log("FORKLIFT_BROKE_DOWN", {"forklift_id": forklift.id})
	notices.append("Forklift %d broke down! Send it to the charger (%d cr)" % [forklift.id + 1, config.repair_cost])


## Where a forklift is at the charging station: 0 .. charger_slots - 1 is a charging point, higher
## numbers its place in the queue; -1 when it is not at the station. The 2D game charges the first
## charger_slots forklifts at the station in fleet order.
func station_spot(forklift: Forklift) -> int:
	if forklift.state != Forklift.State.CHARGING:
		return -1
	var spot := 0
	for f in forklifts:
		if f == forklift:
			return spot
		if f.state == Forklift.State.CHARGING:
			spot += 1
	return -1


func is_charging(forklift: Forklift) -> bool:
	var spot := station_spot(forklift)
	return spot >= 0 and spot < config.charger_slots


## Battery level from 0 to 1 (1 when batteries are off).
func level(forklift: Forklift) -> float:
	return clampf(forklift.battery_s / battery_capacity_s, 0.0, 1.0)


# ----------------------------------------------------------------- weather and fires


## The time of day as hours (6.5 is 06:30), past 24 on a shift through midnight.
func clock_hour() -> float:
	return config.start_hour + now / 3600.0


func is_dark() -> bool:
	return Market.is_dark_hour(config, clock_hour())


## Seconds to unload one pallet now: longer in the dark without the yard floodlights.
func unload_time_s() -> int:
	if is_dark() and upgrades[Market.FLOODLIGHTS] == 0:
		return config.unload_time_s * config.dark_unload_pct / 100
	return config.unload_time_s


## The next rain or snow from now: the spell under way, or the next one; {} for a dry rest of shift.
func forecast() -> Dictionary:
	for spell in weather_plan:
		if spell.end_s > now:
			return spell
	return {}


## Credits and market upgrades brought from an earlier day of a campaign week.
func carry_over(start_credits: int, bought: Dictionary) -> void:
	credits = start_credits
	for i in bought.get(Market.FORKLIFT, 0):
		upgrades[Market.FORKLIFT] += 1
		_add_forklift()
	upgrades[Market.SPEED] = bought.get(Market.SPEED, 0)
	upgrades[Market.BATTERY] = bought.get(Market.BATTERY, 0)
	upgrades[Market.FLOODLIGHTS] = bought.get(Market.FLOODLIGHTS, 0)
	for f in forklifts:
		f.speed_pct = speed_pct
		if config.events_enabled:
			f.battery_s = battery_capacity_s  # a new day starts charged


# ----------------------------------------------------------------- driver breaks


## A driver past their break: they drive slower until they have had it.
func is_tired(forklift: Forklift) -> bool:
	return config.breaks_enabled and forklift.break_due_s >= 0 and now >= forklift.break_due_s \
		and forklift.state != Forklift.State.ON_BREAK


## Sends a driver on break now (or after the pallet on the forks is delivered). Refused while the
## forklift is down, charging or already on its way to a break.
func send_on_break(forklift: Forklift) -> bool:
	if not config.breaks_enabled or not forklifts.has(forklift):
		return false
	match forklift.state:
		Forklift.State.DOWN, Forklift.State.TO_CHARGER, Forklift.State.CHARGING, Forklift.State.TO_BREAK, Forklift.State.ON_BREAK:
			return false
		Forklift.State.TO_DROP:
			forklift.break_requested = true
		_:
			forklift.reset()
			_go_on_break(forklift)
	return true


func _go_on_break(forklift: Forklift) -> void:
	forklift.break_requested = false
	forklift.path = path(forklift.position, forklift.home).slice(1)
	forklift.handling_left = 0
	forklift.state = Forklift.State.TO_BREAK
	_log("DRIVER_TO_BREAK", {"forklift_id": forklift.id})


## Breaks that are over; drivers far past due who stop whatever they do.
func _breaks() -> void:
	if not config.breaks_enabled:
		return
	for f in forklifts:
		if f.state == Forklift.State.ON_BREAK:
			if now >= f.break_until:
				f.state = Forklift.State.IDLE
				f.break_until = -1
				f.break_due_s = now + config.break_every_s
				_log("BREAK_OVER", {"forklift_id": f.id})
			continue
		if f.break_due_s >= 0 and now >= f.break_due_s + config.break_grace_s and not f.break_requested \
				and f.state != Forklift.State.TO_BREAK and send_on_break(f):
			if f.carried != null:  # dropped where it stands, as the 2D game's breakdowns do
				_stop(f)
				f.state = Forklift.State.IDLE
				f.down_until = -1
				_go_on_break(f)
			notices.append("Forklift %d's driver went on break by themselves" % (f.id + 1))


# ----------------------------------------------------------------- special cargo


## Chilled pallets that waited too long in staging spoil.
func _spoil() -> void:
	if not config.special_cargo:
		return
	for pallet in staging.pallets():
		if pallet.cold and now - pallet.unloaded_s >= config.cold_limit_s:
			for f in forklifts:
				if f.target == pallet:
					f.reset()
			staging.remove(pallet)
			_miss(pallet)
			kpi.spoiled += 1
			_log("COLD_SPOILED", {"pallet_id": pallet.id})
			notices.append("A chilled pallet spoiled in staging")


# ----------------------------------------------------------------- ambulance and police


## A driver hurt: the forklift stops until the ambulance has been and a stand-in takes over.
func injure(forklift: Forklift) -> void:
	if injured_forklift != null:
		return
	forklift.injured = true
	forklift.charge_requested = false  # a paid charge is lost: nobody drives it there
	forklift.break_requested = false
	_stop(forklift)
	forklift.down_until = -1
	injured_forklift = forklift
	ambulance_called_s = -1
	forklift.injuries += 1
	_log("DRIVER_INJURED", {"forklift_id": forklift.id})
	notices.append("Forklift %d's driver is hurt! Click the HOSPITAL to call an ambulance (%d cr)" % [forklift.id + 1, config.ambulance_cost])


func call_ambulance() -> bool:
	if injured_forklift == null or ambulance_called_s >= 0 or credits < config.ambulance_cost:
		return false
	_spend(config.ambulance_cost)
	ambulance_called_s = now
	_log("AMBULANCE_CALLED", {"forklift_id": injured_forklift.id})
	notices.append("Ambulance on its way (%d cr)" % config.ambulance_cost)
	return true


var ambulance_arrives_s: int:
	get:
		return ambulance_called_s + config.ambulance_response_s if ambulance_called_s >= 0 else -1


## Thieves park at an exit door's yard and carry off staged pallets until caught or gone.
func start_theft(door_id: int) -> void:
	if theft_door >= 0:
		return
	theft_door = door_id
	theft_started_s = now
	police_called_s = -1
	_log("THEFT_STARTED", {"door_id": door_id})
	notices.append("Thieves in the yard at EXIT %d! Click the POLICE station (%d cr)" % [door_id + 1, config.police_cost])


func call_police() -> bool:
	if theft_door < 0 or police_called_s >= 0 or credits < config.police_cost:
		return false
	_spend(config.police_cost)
	police_called_s = now
	_log("POLICE_CALLED", {"door_id": theft_door})
	notices.append("Police on their way (%d cr)" % config.police_cost)
	return true


var police_arrive_s: int:
	get:
		return police_called_s + config.police_response_s if police_called_s >= 0 else -1


func _emergencies() -> void:
	if not config.emergencies:
		return
	if injured_forklift == null and _help_rng.randf() < 1.0 / config.injury_mtbf_s:
		var working: Array[Forklift] = forklifts.filter(func(f: Forklift) -> bool:
			return f.state in [Forklift.State.IDLE, Forklift.State.TO_PICKUP, Forklift.State.TO_DROP])
		if not working.is_empty():
			injure(working[_help_rng.randi_range(0, working.size() - 1)])
	if theft_door < 0 and staging.size() >= config.theft_min_staged and _help_rng.randf() < 1.0 / config.theft_mtbf_s:
		start_theft(_help_rng.randi_range(0, outbound_doors.size() - 1))


func _help_arrives() -> void:
	if injured_forklift != null and ambulance_called_s >= 0 and now >= ambulance_arrives_s + config.treatment_s:
		var f := injured_forklift
		f.injured = false
		f.state = Forklift.State.IDLE
		f.down_until = -1
		injured_forklift = null
		ambulance_called_s = -1
		_log("DRIVER_REPLACED", {"forklift_id": f.id})
		notices.append("A stand-in driver takes over forklift %d" % (f.id + 1))
	if theft_door < 0:
		return
	if police_called_s >= 0 and now >= police_arrive_s:
		_log("THIEVES_CAUGHT", {"door_id": theft_door})
		notices.append("The police caught the thieves")
		_end_theft()
	elif now >= theft_started_s + config.theft_max_s:
		_log("THIEVES_ESCAPED", {"door_id": theft_door})
		notices.append("The thieves got away")
		_end_theft()
	elif now > theft_started_s and (now - theft_started_s) % config.theft_every_s == 0:
		var door := outbound_doors[theft_door].position
		var nearest: Pallet = null
		var best := INF
		for pallet in staging.pallets():
			var d := Vector2(staging.cell_of(pallet) - door).length()
			if d < best:
				best = d
				nearest = pallet
		if nearest != null:
			for f in forklifts:
				if f.target == nearest:
					f.reset()
			staging.remove(nearest)
			_miss(nearest)
			kpi.stolen += 1
			_log("PALLET_STOLEN", {"pallet_id": nearest.id, "door_id": theft_door})


func _end_theft() -> void:
	theft_door = -1
	theft_started_s = -1
	police_called_s = -1


# ----------------------------------------------------------------- the player's actions


## Everything the player can do, by name with plain arguments (ids, keys), so a shift can be
## recorded and played again: the same seed and the same actions at the same simulated seconds
## give the same shift. Returns whether it worked; only actions that worked are recorded.
##   dock [truck_id, door_id], assign [forklift_id, route], charge [forklift_id],
##   repair [inbound, door_id], brigade, ambulance, police, buy [key], rule [name],
##   auto_doors [on], break [forklift_id]
func act(action: String, args := []) -> bool:
	var ok := false
	match action:
		"dock":
			for truck in yard:
				if truck.id == args[0]:
					ok = request_dock(truck, inbound_doors[args[1]])
		"assign":
			ok = assign_forklift(forklifts[args[0]], args[1])
		"charge":
			ok = send_to_charger(forklifts[args[0]])
		"repair":
			ok = repair_door((inbound_doors if args[0] else outbound_doors)[args[1]])
		"brigade":
			ok = call_fire_brigade()
		"ambulance":
			ok = call_ambulance()
		"police":
			ok = call_police()
		"buy":
			ok = buy(args[0])
		"rule":
			if protocol != null and args[0] != dispatch_rule.name:
				protocol.since_s = now
			dispatch_rule = DispatchRules.make(args[0])
			ok = true
		"auto_doors":
			auto_doors = args[0]
			ok = true
		"break":
			ok = send_on_break(forklifts[args[0]])
		_:
			push_warning("unknown action " + action)
	if ok:
		actions.append({"t": now, "do": action, "args": args})
	return ok


## Battery seconds used per second of work: more in the rain.
func battery_drain() -> float:
	return config.rain_battery_drain_pct / 100.0 if weather == Weather.RAIN else 1.0


## Starts rain or snow for duration_s, or clears the sky (the random events, and tests).
func set_weather(kind: Weather, duration_s := 0) -> void:
	weather = kind
	weather_until = now + duration_s if kind != Weather.CLEAR else -1
	_log("WEATHER_CHANGED", {"weather": WEATHER_NAMES[kind]})
	match kind:
		Weather.RAIN: notices.append("Rain: forklift batteries drain faster")
		Weather.SNOW: notices.append("Snow: the dock doors jam more often")
		_: notices.append("The sky clears")


## Sets a dock door on fire (the random events, and tests). Nothing passes the door until the
## fire is out; the player calls the fire brigade at the fire station.
func start_fire(door: DockDoor) -> void:
	if fire_door != null:
		return
	fire_door = door
	door.burning = true
	fire_started_s = now
	brigade_called_s = -1
	fires += 1
	_log("FIRE_STARTED", {"door_id": door.id, "inbound": door.inbound})
	notices.append("FIRE at the %s door! Click the FIRE STATION to call the fire brigade (%d cr)" % [door_name(door), config.fire_call_cost])


## Pays the fire brigade, whose engine drives from the fire station and puts the fire out.
## Refused when nothing burns, the brigade is already on its way, or the player cannot pay.
func call_fire_brigade() -> bool:
	if fire_door == null or brigade_called_s >= 0 or credits < config.fire_call_cost:
		return false
	_spend(config.fire_call_cost)
	brigade_called_s = now
	_log("FIRE_BRIGADE_CALLED", {"door_id": fire_door.id})
	notices.append("Fire brigade on its way (%d cr)" % config.fire_call_cost)
	return true


## When the fire engine reaches the fire: -1 when it has not been called.
var brigade_arrives_s: int:
	get:
		return brigade_called_s + config.fire_response_s if brigade_called_s >= 0 else -1


## When the fire will be out: put out by the brigade, or burnt out by itself.
var fire_out_s: int:
	get:
		if fire_door == null:
			return -1
		var burnt_out := fire_started_s + config.fire_burnout_s
		return mini(burnt_out, brigade_arrives_s + config.fire_extinguish_s) if brigade_called_s >= 0 else burnt_out


func door_name(door: DockDoor) -> String:
	return "IN %d" % (door.id + 1) if door.inbound else "EXIT %d" % (door.id + 1)


## Plans the shift's rain and snow: clear spells of random length (mean weather_clear_mean_s),
## then rain or snow of weather_min_s .. weather_max_s; or one spell all shift (forced_weather); or
## "showers": the same random spells, all of them rain.
func _plan_weather() -> void:
	weather_plan.clear()
	match config.forced_weather:
		"rain", "snow":
			weather_plan.append({"start_s": 0, "end_s": config.shift_seconds, "kind": WEATHER_NAMES.find(config.forced_weather)})
			return
		"clear":
			return
	var showers: bool = config.forced_weather == "showers"
	var t := 0.0
	while true:
		t += -log(1.0 - _plan_rng.randf()) * config.weather_clear_mean_s
		if t >= config.shift_seconds:
			return
		var kind := Weather.SNOW if _plan_rng.randi_range(1, 100) <= config.snow_chance_pct else Weather.RAIN
		if showers:
			kind = Weather.RAIN
		var length := _plan_rng.randi_range(config.weather_min_s, config.weather_max_s)
		weather_plan.append({"start_s": int(t), "end_s": int(t) + length, "kind": kind})
		t += length


func _weather_events() -> void:
	if weather != Weather.CLEAR:
		if now >= weather_until:
			set_weather(Weather.CLEAR)
		return
	var spell := forecast()
	if not spell.is_empty() and spell.start_s <= now:
		set_weather(spell.kind, spell.end_s - now)


## A burning door: every fire_damage_s the staged pallet nearest it is lost; then it goes out.
func _burn() -> void:
	if fire_door == null:
		return
	if now >= fire_out_s:
		var put_out := brigade_called_s >= 0 and now >= brigade_arrives_s + config.fire_extinguish_s
		_log("FIRE_OUT", {"door_id": fire_door.id, "brigade": put_out})
		notices.append(("The fire brigade put out the fire at %s" if put_out else "The fire at %s burnt out") % door_name(fire_door))
		fire_door.burning = false
		fire_door = null
		fire_started_s = -1
		brigade_called_s = -1
		return
	var spraying := brigade_called_s >= 0 and now >= brigade_arrives_s
	var burning_for := now - fire_started_s
	if spraying or burning_for == 0 or burning_for % config.fire_damage_s != 0:
		return
	var nearest: Pallet = null
	var best := INF
	for pallet in staging.pallets():
		var d := Vector2(staging.cell_of(pallet) - fire_door.position).length()
		if d < best:
			best = d
			nearest = pallet
	if nearest != null:
		for f in forklifts:
			if f.target == nearest:
				f.reset()  # it was on its way to that pallet
		staging.remove(nearest)
		_miss(nearest)
		fire_losses += 1
		_log("FIRE_DAMAGE", {"pallet_id": nearest.id, "door_id": fire_door.id})
		notices.append("The fire destroyed a pallet near %s" % door_name(fire_door))


# ----------------------------------------------------------------- market


func market() -> Array[Dictionary]:
	return Market.items(config)


func can_buy(key: String) -> bool:
	for item in market():
		if item.key == key:
			return config.events_enabled and upgrades[key] < item.limit and credits >= item.price
	return false


## Buys one market item with credits; false when it is sold out or too expensive.
func buy(key: String) -> bool:
	if not can_buy(key):
		return false
	var item: Dictionary = market().filter(func(i: Dictionary) -> bool: return i.key == key)[0]
	var old_capacity := battery_capacity_s
	_spend(item.price)
	upgrades[key] += 1
	if key == Market.SPEED:
		for f in forklifts:
			f.speed_pct = speed_pct
		_log("SPEED_UPGRADE_BOUGHT")
	elif key == Market.FLOODLIGHTS:
		_log("FLOODLIGHTS_BOUGHT")
	elif key == Market.BATTERY:
		var extra := battery_capacity_s - old_capacity
		for f in forklifts:
			f.battery_s += extra  # the bigger battery comes charged
		_log("BATTERY_UPGRADE_BOUGHT")
	else:
		_add_forklift()
	notices.append("Bought: " + item.name)
	return true


func _add_forklift() -> void:
	var homes := layout.forklift_homes
	var new_id := forklifts.size()
	var f := Forklift.new(new_id, homes[new_id % homes.size()], speed_pct)
	f.battery_s = battery_capacity_s
	if config.breaks_enabled:
		f.break_due_s = now + config.break_every_s
	forklifts.append(f)
	kpi.forklifts += 1  # utilisation counts the bigger fleet
	_log("FORKLIFT_BOUGHT", {"forklift_id": new_id})


## KPIs so far, for the HUD (utilisation over the elapsed time, not the shift).
func live_kpis() -> Dictionary:
	var elapsed := maxi(1, now)
	var cells := 0
	for f in forklifts:
		cells += f.cells_travelled
	var travel_m := cells * config.cell_length_m
	return {
		"on_time": kpi.loaded,
		"missed": kpi.missed,
		"on_time_rate_pct": 100.0 * kpi.loaded / kpi.unloaded if kpi.unloaded else 0.0,
		"yard_queue": yard.size(),
		"utilisation_pct": 100.0 * kpi.forklift_busy_s / (forklifts.size() * elapsed),
		"score": 10 * kpi.loaded - 25 * kpi.missed - config.travel_penalty_per_m * travel_m + kpi.bonus,
		"credits": credits,
	}


## The shift's grade: final once the shift is over, else the grade if it ended now. During the
## shift only decided pallets (loaded or missed) count, so pallets on their way are no failures.
func grade() -> Dictionary:
	var rate: float
	if finished:
		rate = 100.0 * kpi.loaded / kpi.unloaded if kpi.unloaded else 0.0
	else:
		var decided := kpi.loaded + kpi.missed
		rate = 100.0 * kpi.loaded / decided if decided else 100.0
	return Grading.shift_grade(rate, yard.size(), config.star_goals)


func results() -> Dictionary:
	kpi.cells_travelled = 0
	for f in forklifts:
		kpi.cells_travelled += f.cells_travelled
	return kpi.results(pallets_in_process())


## Pallets unloaded but neither loaded nor missed: in staging or on a forklift.
func pallets_in_process() -> int:
	var carried := 0
	for f in forklifts:
		if f.carried != null:
			carried += 1
	return staging.size() + carried


func snapshot() -> Dictionary:
	var busy := 0
	for f in forklifts:
		if f.state != Forklift.State.IDLE:
			busy += 1
	var occupied := 0
	for d in inbound_doors:
		if not d.is_free:
			occupied += 1
	return {"sim_time_s": now, "trucks_in_yard": yard.size(), "pallets_in_staging": staging.size(),
		"busy_forklifts": busy, "doors_occupied": occupied}


# ----------------------------------------------------------------- decision context


func distance(start: Vector2i, goal: Vector2i) -> int:
	return path(start, goal).size() - 1


func cell_of(pallet: Pallet) -> Vector2i:
	return staging.cell_of(pallet)


func drop_cell(route: int) -> Vector2i:
	return outbound_doors[route].position


func door_cost(truck: InboundTruck, door: DockDoor) -> float:
	var counts := {}
	for p in truck.pallets:
		counts[p.route] = counts.get(p.route, 0) + 1
	var total := 0
	for r: int in counts:
		total += counts[r] * distance(door.position, drop_cell(r))
	return float(total)


## Cached shortest path, start and goal included.
func path(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var found := _paths.path(start, goal)
	assert(not found.is_empty(), "no path from %s to %s: the layout is broken" % [start, goal])
	return found


func outbound_truck(route: int) -> OutboundTruck:
	return outbound_doors[route].truck


# ----------------------------------------------------------------- step phases


func _new_outbound_truck(route: int, deadline_s: int) -> OutboundTruck:
	var truck := OutboundTruck.new(_next_outbound_id, route, deadline_s)
	_next_outbound_id += 1
	return truck


func _arrivals() -> void:
	for truck in arrivals.release(now):
		if config.special_cargo:
			truck.cold = _cargo_rng.randi_range(1, 100) <= config.cold_truck_pct
			for p in truck.pallets:
				p.cold = truck.cold
				p.priority = not truck.cold and _cargo_rng.randi_range(1, 100) <= config.priority_pct
		yard.append(truck)
		_log("TRUCK_ARRIVED", {"truck_id": truck.id})


func _assign_doors() -> void:
	for r in _manual_requests:
		if yard.has(r[0]) and r[1].available:
			_dock(r[0], r[1])
	_manual_requests.clear()
	if not auto_doors:
		return
	var free: Array = inbound_doors.filter(func(d: DockDoor) -> bool: return d.available)
	if free.is_empty() or yard.is_empty():
		return
	for pair in door_strategy.assign(yard.duplicate(), free, self):
		assert(yard.has(pair[0]) and pair[1].is_free, door_strategy.name + " returned an invalid assignment")
		_dock(pair[0], pair[1])


func _dock(truck: InboundTruck, door: DockDoor) -> void:
	yard.erase(truck)
	door.dock(truck)
	truck.docked_s = now
	truck.unload_timer = unload_time_s()
	kpi.yard_waits_s.append(now - truck.arrival_s)
	_log("DOCKED", {"truck_id": truck.id, "door_id": door.id})


func _unload() -> void:
	for door in inbound_doors:
		var truck := door.truck as InboundTruck
		if truck == null:
			continue
		door.busy_s += 1
		if door.blocked:
			continue  # the door will not open, or burns: unloading waits
		truck.unload_timer = maxi(0, truck.unload_timer - 1)
		if truck.unload_timer == 0 and not truck.is_empty and staging.has_space:
			var pallet := truck.take_pallet()
			pallet.unloaded_s = now
			pallet.due_s = outbound_truck(pallet.route).deadline_s
			if pallet.priority:
				pallet.due_s -= config.priority_lead_s  # the rules fetch it sooner
			if pallet.cold:
				pallet.due_s = mini(pallet.due_s, now + config.cold_limit_s)
			staging.add(pallet, now, door.position)
			kpi.unloaded += 1
			truck.unload_timer = unload_time_s()
			_log("PALLET_UNLOADED", {"truck_id": truck.id, "pallet_id": pallet.id, "door_id": door.id})
		if truck.is_empty:
			door.undock()
			truck.empty_s = now
			kpi.dwell_times_s.append(now - truck.arrival_s)
			_log("TRUCK_EMPTY", {"truck_id": truck.id, "door_id": door.id})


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
		var candidates := staging.unclaimed()
		if candidates.is_empty():
			return  # nothing left to claim for the other idle forklifts either
		if forklift_routes.has(forklift.id):
			var route: int = forklift_routes[forklift.id]
			candidates = candidates.filter(func(p: Pallet) -> bool: return p.route == route)
			if candidates.is_empty():
				continue  # waits for a pallet of its own route
		var pallet := dispatch_rule.select(forklift, candidates, self)
		if pallet == null:
			continue  # the rule may reject every pallet for this forklift only
		forklift.assign(pallet, path(forklift.position, staging.cell_of(pallet)), handling_time_s)


func _move_forklifts() -> void:
	var charging := 0
	for forklift in forklifts:
		forklift.speed_pct = speed_pct * (config.tired_speed_pct if is_tired(forklift) else 100) / 100
		match forklift.state:
			Forklift.State.IDLE, Forklift.State.DOWN, Forklift.State.ON_BREAK:
				continue
			Forklift.State.TO_BREAK:
				if forklift.advance():
					forklift.state = Forklift.State.ON_BREAK
					forklift.break_until = now + config.break_s
					forklift.breaks_taken += 1
					_log("BREAK_STARTED", {"forklift_id": forklift.id})
				continue
			Forklift.State.TO_CHARGER:
				if forklift.advance():
					forklift.state = Forklift.State.CHARGING
					# A repair takes a quarter of a full charge, even with a full battery.
					forklift.handling_left = config.charge_time_s / 4 if forklift.broken else 0
				continue
			Forklift.State.CHARGING:
				if charging < config.charger_slots:  # the others queue at the station
					charging += 1
					_charge(forklift)
				continue
		forklift.busy_s += 1
		kpi.forklift_busy_s += 1
		if config.events_enabled:
			forklift.battery_s -= battery_drain()
			if forklift.flat:
				_stop(forklift)
				_log("FORKLIFT_BATTERY_EMPTY", {"forklift_id": forklift.id})
				notices.append("Forklift %d battery empty! Send it to the charger (%d cr)" % [forklift.id + 1, config.charge_cost])
				continue
		if not forklift.advance():
			continue
		if forklift.state == Forklift.State.TO_PICKUP:
			_pick(forklift)
		else:
			_drop_off(forklift)


## A forklift at its staged pallet takes it up, for its truck.
func _pick(forklift: Forklift) -> void:
	var pallet := forklift.target
	staging.remove(pallet)
	forklift.pick_up(pallet, path(forklift.position, drop_cell(pallet.route)), now, handling_time_s)
	_log("PICKED", {"pallet_id": pallet.id, "forklift_id": forklift.id})


## A forklift at its pallet's door loads the truck, or waits at a jammed or burning door with the
## pallet on the forks.
func _drop_off(forklift: Forklift) -> void:
	if outbound_doors[forklift.carried.route].blocked:
		if not forklift.waiting_at_door:
			forklift.waiting_at_door = true
			forklift.door_stops += 1
		return
	var pallet := forklift.drop()
	if pallet.priority:
		forklift.moved_priority += 1
	elif pallet.cold:
		forklift.moved_cold += 1
	else:
		forklift.moved_normal += 1
	var truck := outbound_truck(pallet.route)
	truck.load(pallet, now)
	kpi.loaded += 1
	if pallet.priority:
		kpi.priority_loaded += 1
		kpi.bonus += config.priority_bonus
		_log("PRIORITY_LOADED", {"pallet_id": pallet.id})
	credits += config.credits_per_pallet * boost
	credits_earned += config.credits_per_pallet * boost
	_log("LOADED", {"pallet_id": pallet.id, "truck_id": truck.id, "forklift_id": forklift.id})


func _departures() -> void:
	for route in outbound_doors.size():
		var door := outbound_doors[route]
		var truck := outbound_truck(route)
		if truck.deadline_s > now:
			continue
		door.undock()
		_log("TRUCK_DEPARTED", {"truck_id": truck.id, "door_id": door.id, "pallets": truck.pallets.size()})
		for pallet in staging.by_route(route):
			staging.remove(pallet)
			_miss(pallet)
		for f in forklifts:
			if f.carried != null and f.carried.route == route:
				_miss(f.carried)
				f.reset()
			elif f.target != null and f.target.route == route:
				f.reset()
		door.dock(_new_outbound_truck(route, truck.deadline_s + config.departure_interval_s))


func _miss(pallet: Pallet) -> void:
	pallet.status = Pallet.Status.MISSED
	pallet.claimed_by = -1
	kpi.missed += 1
	_log("PALLET_MISSED", {"pallet_id": pallet.id})


# ----------------------------------------------------------------- events and charging


func _can_jam(_door: DockDoor) -> bool:
	return true


func _random_events() -> void:
	if not random_events:
		return
	_weather_events()
	_emergencies()
	if fire_door == null and credits > config.fire_min_credits and _sky_rng.randf() < 1.0 / config.fire_mtbf_s:
		var doors: Array[DockDoor] = []
		for d in inbound_doors + outbound_doors:
			if not d.is_jammed:
				doors.append(d)
		if not doors.is_empty():
			start_fire(doors[_sky_rng.randi_range(0, doors.size() - 1)])
	var door_mtbf := float(config.door_failure_mtbf_s)
	if weather == Weather.SNOW:
		door_mtbf /= config.snow_door_failure_factor
	if _event_rng.randf() < 1.0 / door_mtbf:
		var doors: Array[DockDoor] = []
		for d in inbound_doors + outbound_doors:
			if not d.is_jammed and _can_jam(d):
				doors.append(d)
		if not doors.is_empty():
			var door := doors[_event_rng.randi_range(0, doors.size() - 1)]
			jam_door(door, _event_rng.randi_range(config.door_jam_min_s, config.door_jam_max_s))
	if _event_rng.randf() < 1.0 / config.forklift_failure_mtbf_s:
		var working: Array[Forklift] = forklifts.filter(func(f: Forklift) -> bool:
			return f.state != Forklift.State.DOWN and f.state != Forklift.State.TO_CHARGER and f.state != Forklift.State.CHARGING)
		if not working.is_empty():
			break_forklift(working[_event_rng.randi_range(0, working.size() - 1)])


## Jammed doors and stopped forklifts fix themselves when their time is up; fires burn; the
## ambulance and the police arrive.
func _recoveries() -> void:
	_burn()
	_help_arrives()
	for door in inbound_doors + outbound_doors:
		if door.jammed_until >= 0 and now >= door.jammed_until:
			_unjam(door)
	for f in forklifts:
		if f.state == Forklift.State.DOWN and f.down_until >= 0 and now >= f.down_until:
			f.broken = false
			f.battery_s = maxf(f.battery_s, 0.25 * battery_capacity_s)
			f.down_until = -1
			f.state = Forklift.State.IDLE
			notices.append("Forklift %d is back in service" % (f.id + 1))


func _unjam(door: DockDoor) -> void:
	door.jammed_until = -1
	_log("INBOUND_DOOR_FIXED" if door.inbound else "OUTBOUND_DOOR_FIXED", {"door_id": door.id})


func _spend(amount: int) -> void:
	credits -= amount
	credits_spent += amount


## Stops a forklift where it is; its pallet goes back to staging (missed if staging is full).
func _stop(forklift: Forklift) -> void:
	var pallet := forklift.carried
	var paid_charge := forklift.charge_requested
	forklift.reset()
	if pallet != null:
		pallet.claimed_by = -1
		if staging.has_space:
			staging.add(pallet, now, forklift.position)
		else:
			_miss(pallet)
	forklift.state = Forklift.State.DOWN
	forklift.down_until = now + config.forklift_self_repair_s
	if paid_charge:  # already paid for the charger: towed there now
		_go_to_charger(forklift)


func _go_to_charger(forklift: Forklift) -> void:
	forklift.charge_requested = false
	forklift.down_until = -1
	forklift.path = path(forklift.position, charger_cell).slice(1)
	forklift.handling_left = 0
	forklift.state = Forklift.State.TO_CHARGER
	_log("FORKLIFT_TO_CHARGER", {"forklift_id": forklift.id})


func _charge(forklift: Forklift) -> void:
	var capacity := battery_capacity_s
	forklift.battery_s = minf(capacity, forklift.battery_s + capacity / config.charge_time_s)
	if forklift.handling_left > 0:
		forklift.handling_left -= 1
	if forklift.battery_s >= capacity and forklift.handling_left == 0:
		forklift.broken = false
		forklift.state = Forklift.State.IDLE
		_log("FORKLIFT_CHARGED", {"forklift_id": forklift.id})
		notices.append("Forklift %d is charged and back to work" % (forklift.id + 1))


func _log(event: String, data := {}) -> void:
	var entry := {"sim_time_s": now, "event": event}
	entry.merge(data)
	events.append(entry)
