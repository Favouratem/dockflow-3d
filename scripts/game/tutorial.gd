class_name Tutorial
extends RefCounted
## The guided first shift of the 2D game (dockflow/ui/states/tutorial.py), in the 3D hall.
##
## The tutorial is a normal shift (Easy, manual doors, FIFO, seed 7, random events held back until
## the end, 150 starter credits, greedy strategy for A) with a panel on top. Each step explains one
## system, highlights it (HUD panels and places in the hall) and either waits for Enter / Next or
## for the player to do what it describes. Reading steps stop the clock; doing steps let it run where
## the action needs time. After the last step the panel closes and the player finishes the shift,
## which ends on the graded results screen (not recorded in the high scores).
##
## A step: {title, text, goal, done, runs, hud, world, enter}. done names the check method (empty:
## a reading step), hud lists Hud.hud_area() names, world names the method giving the places in the
## hall to highlight, enter names the method that sets the scene when the step starts.

const SEED := 7
const STARTER_CREDITS := 150
const AT_CHARGER := [Forklift.State.TO_CHARGER, Forklift.State.CHARGING]

static var _costs := ScenarioConfig.new()  ## default prices, for the texts

static var STEPS: Array[Dictionary] = [
	{"title": "Welcome, supervisor",
		"text": "You run one 8-hour shift of a cross-dock. Trucks bring pallets; your forklifts move each pallet straight to the outbound truck of its route before that truck leaves. This tutorial shows each part of the game in turn. Arrow keys or a right-drag move the view, the wheel zooms, Q and E turn it."},
	{"title": "The shift clock",
		"text": "The shift runs from 06:00 to 14:00. At 1x it lasts %d real minutes; 2 and 3 play at 2x and 4x. The clock is stopped while you read these steps." % [ScenarioConfig.new().shift_seconds / SimView.BASE_SPEED / 60],
		"goal": "Press 2 to switch to 2x speed", "done": "_speed_changed", "hud": ["clock"]},
	{"title": "The yard",
		"text": "Inbound trucks queue on the road outside the north gate, and a card for each appears in the yard on the left: the pallets on board, how long the truck has waited (red after 15 min) and a bar with the colours of the routes it carries.",
		"goal": "Wait for the first truck to arrive", "done": "_truck_waiting", "runs": true, "hud": ["yard"]},
	{"title": "Docking a truck",
		"text": "Click a truck card in the yard (or the truck itself), then a free IN door: the blue doors in the north wall. Tip: choose the door above the route most of its pallets go to, so the forklifts drive less.",
		"goal": "Dock a truck at an IN door", "done": "_truck_docked", "runs": true, "hud": ["yard"], "world": "_in_doors"},
	{"title": "Unloading and staging",
		"text": "A docked truck unloads one pallet at a time into the staging area: the yellow squares across the middle of the hall. The colour of a pallet's box is its route. Staging is limited: when it is full, unloading stops.",
		"goal": "Watch 5 pallets reach staging", "done": "_five_unloaded", "runs": true, "world": "_staging"},
	{"title": "Forklifts",
		"text": "Free forklifts pick pallets by themselves. A dark ring marks a pallet a forklift is coming for; the dots show its path; the box on its forks is the pallet it carries.",
		"goal": "Watch a forklift load its first pallet", "done": "_first_loaded", "runs": true, "world": "_floor"},
	{"title": "The forklift rule",
		"text": "The rule decides which pallet a free forklift takes next: fifo (longest waiting), edd (earliest departure), nearest, weighted. edd misses far fewer pallets when it is busy.",
		"goal": "Press D until the forklift rule is edd", "done": "_rule_is_edd", "hud": ["modes"]},
	{"title": "Outbound trucks",
		"text": "Each route has its own outbound truck at the red exit doors in the south wall. Above it: route, time left before it leaves (red under 5 min) and pallets loaded. A pallet still in staging when its truck leaves is missed. A new truck for the route then docks.",
		"world": "_outbound"},
	{"title": "Directing a forklift",
		"text": "You can overrule the rule. Click a forklift, then an exit door or its truck: the forklift now only carries pallets for that route and its tag shows it. Use it to rescue a truck that is about to leave.",
		"goal": "Click a forklift, then an outbound truck", "done": "_forklift_directed", "world": "_forklifts_and_outbound"},
	{"title": "Freeing a forklift",
		"text": "A dedicated forklift waits when its route has nothing to carry, so free it when the rush is over: click the selected forklift again, or press F to free all of them.",
		"goal": "Free the forklift (click it twice, or press F)", "done": "_forklifts_free", "world": "_forklifts"},
	{"title": "Credits",
		"text": "Each pallet loaded on time earns 1 credit (Credits on the dashboard). You spend credits at the charging station and on repairing jammed doors. For this tutorial you start with %d credits." % STARTER_CREDITS,
		"hud": ["credits"]},
	{"title": "Batteries",
		"text": "The percentage on each forklift's tag is its battery (green, then amber, then red). It drains while the forklift drives and lifts; at 0 % the forklift stops where it is and its pallet goes back to staging. The forklifts start with different charge levels.",
		"world": "_forklifts"},
	{"title": "The charging station",
		"text": "Click a forklift, then the charging station by the east wall (or press C): a charge costs %d credits and takes up to %d min; %d forklifts charge at once. A forklift carrying a pallet delivers it first." % [_costs.charge_cost, _costs.charge_time_s / 60, _costs.charger_slots],
		"goal": "Send a forklift to the charger", "done": "_sent_to_charger", "world": "_forklifts_and_charger"},
	{"title": "Breakdowns",
		"text": "Random events happen: a forklift has just broken down (its tag says BROKEN). It repairs itself after %d min, or send it to the charger to repair and charge it now for %d credits." % [_costs.forklift_self_repair_s / 60, _costs.repair_cost],
		"goal": "Send the broken forklift to the charger", "done": "_broken_at_charger", "world": "_broken_and_charger", "enter": "_break_one"},
	{"title": "Jammed doors",
		"text": "A door can jam and stay shut: no truck docks or loads there until it unjams by itself (%d-%d min). Click a jammed door to repair it at once for %d credits." % [_costs.door_jam_min_s / 60, _costs.door_jam_max_s / 60, _costs.door_repair_cost],
		"goal": "Click the jammed door to repair it", "done": "_door_repaired", "world": "_jammed_door", "enter": "_jam_one"},
	{"title": "The market station",
		"text": "Press M or click the purple MARKET kiosk in the south-east corner to shop with credits (the clock stops while it is open): turbo motors (+%d %% speed for all forklifts), an extra forklift, long-life batteries (+%d %%). Upgrades last until the end of the shift." % [_costs.speed_upgrade_pct, _costs.battery_upgrade_pct],
		"goal": "Open the market and buy an upgrade", "done": "_bought", "world": "_market"},
	{"title": "Automatic doors",
		"text": "Press A to hand the doors to a strategy: it docks every waiting truck for you, picking the cheapest free door. Press A again at any time to take the doors back.",
		"goal": "Press A to try automatic doors", "done": "_auto_doors", "hud": ["modes"]},
	{"title": "Dashboard and score",
		"text": "The dashboard shows the shift so far. Score = 10 per pallet on time, -25 per pallet missed, -0.1 per metre driven. Grade now shows the stars you would get if the shift ended at this moment.",
		"hud": ["kpis"]},
	{"title": "What victory looks like",
		"text": "At 14:00 your shift is graded. You win with at least one star:\n" + "\n".join(Grading.requirements()) + "\nTrucks left waiting count against you, so keep the yard moving."},
	{"title": "Your shift",
		"text": "Finish the shift and aim for 3 stars. Watch the sky: rain drains batteries faster and snow jams doors more often. Once you have over 50 credits a door can catch fire: press H, dial 112 and choose Feuer to send the fire engine (40 cr). P pauses, R restarts the tutorial, Esc goes back to the menu. Good luck!"},
]

var steps := STEPS  ## HarbourTutorial has its own
var view: SimView
var index := 0
var start_speed := 1
var broken_forklift: Forklift
var jammed_door: DockDoor
var message := ""

var active: bool:
	get:
		return index < steps.size()


func _init(sim_view: SimView) -> void:
	view = sim_view
	start_speed = view.speed


## Sets up the shift for the tutorial: called once the simulation exists.
func begin() -> void:
	var sim := view.sim
	sim.random_events = false  # only the staged events until the tutorial is over
	sim.config.special_cargo = false  # the plain rules while learning
	sim.config.breaks_enabled = false
	sim.credits = STARTER_CREDITS
	sim.door_strategy = DoorStrategies.make("greedy")  # used when the player presses A


func step() -> Dictionary:
	return steps[index] if active else {}


## Does the clock run during this step? Always after the tutorial.
func runs() -> bool:
	return not active or step().get("runs", false)


## Enter / Next: only for steps that wait for nothing but reading.
func next_step() -> void:
	if active and step().get("done", "") == "":
		_advance()


## Advances when the current step's goal is met; called after every input and frame.
func check() -> void:
	if not active:
		return
	var done: String = step().get("done", "")
	if done != "" and call(done):
		_advance()


func skip() -> void:
	index = steps.size()
	view.sim.random_events = true
	view.say("Tutorial skipped: finish the shift!")


func _advance() -> void:
	index += 1
	view.clear_selection()
	if not active:
		view.sim.random_events = true
		view.say("Tutorial done: finish the shift!")
		return
	view.sounds.play("load")
	var enter: String = step().get("enter", "")
	if enter != "":
		call(enter)
		view.sim.notices.clear()  # the panel explains it


## The places in the hall this step points at, as floor rectangles (world X/Z).
func world_areas() -> Array[Rect2]:
	var method: String = step().get("world", "") if active else ""
	var out: Array[Rect2] = []
	if method != "":
		out.assign(call(method))
	return out


# ------------------------------------------------------------------ checks


func _speed_changed() -> bool:
	return view.speed != start_speed


func _truck_waiting() -> bool:
	return not view.sim.yard.is_empty()


func _truck_docked() -> bool:
	return view.sim.inbound_doors.any(func(d: DockDoor) -> bool: return not d.is_free)


func _five_unloaded() -> bool:
	return view.sim.kpi.unloaded >= 5


func _first_loaded() -> bool:
	return view.sim.kpi.loaded >= 1


func _rule_is_edd() -> bool:
	return view.sim.dispatch_rule.name == "edd"


func _forklift_directed() -> bool:
	return not view.sim.forklift_routes.is_empty()


func _forklifts_free() -> bool:
	return view.sim.forklift_routes.is_empty()


func _sent_to_charger() -> bool:
	return view.sim.forklifts.any(func(f: Forklift) -> bool: return AT_CHARGER.has(f.state) or f.charge_requested)


func _broken_at_charger() -> bool:
	return broken_forklift != null and AT_CHARGER.has(broken_forklift.state)


func _door_repaired() -> bool:
	return jammed_door != null and not jammed_door.is_jammed


func _bought() -> bool:
	return view.sim.upgrades.values().any(func(n: int) -> bool: return n > 0)


func _auto_doors() -> bool:
	return view.sim.auto_doors


# ------------------------------------------------------------------ staged events


func _break_one() -> void:
	for f in view.sim.forklifts:
		if not AT_CHARGER.has(f.state):
			broken_forklift = f
			break
	if broken_forklift != null:
		view.sim.break_forklift(broken_forklift)


func _jam_one() -> void:
	var free := view.sim.inbound_doors.filter(func(d: DockDoor) -> bool: return d.is_free)
	jammed_door = free[-1] if not free.is_empty() else view.sim.inbound_doors[-1]
	view.sim.jam_door(jammed_door, _costs.door_jam_max_s)


# ------------------------------------------------------------------ places to highlight


func _cell_rect(cell: Vector2i, grow := 0.0) -> Rect2:
	var s := TerminalLayout.CELL_SIZE
	return Rect2(cell.x * s + view.layout.origin.x, cell.y * s + view.layout.origin.z, s, s).grow(grow)


func _in_doors() -> Array:
	var r := _cell_rect(view.sim.inbound_doors[0].position)
	for d in view.sim.inbound_doors:
		r = r.merge(_cell_rect(d.position))
	return [r.grow_individual(1.0, 22.0, 1.0, 0.0)]


func _outbound() -> Array:
	var r := _cell_rect(view.sim.outbound_doors[0].position)
	for d in view.sim.outbound_doors:
		r = r.merge(_cell_rect(d.position))
	return [r.grow_individual(1.0, 0.0, 1.0, 22.0)]


func _staging() -> Array:
	var cells := view.sim.staging.cells
	var r := _cell_rect(cells[0])
	for c in cells:
		r = r.merge(_cell_rect(c))
	return [r.grow(0.3)]


func _floor() -> Array:
	var layout := view.layout
	return [Rect2(0, 0, layout.width * TerminalLayout.CELL_SIZE, layout.height * TerminalLayout.CELL_SIZE).grow(-0.5)]


func _forklifts() -> Array:
	var out: Array = []
	for node in view.terminal.forklifts:
		out.append(Rect2(node.position.x - 1.4, node.position.z - 1.4, 2.8, 2.8))
	return out


func _forklifts_and_outbound() -> Array:
	return _forklifts() + _outbound()


func _charger() -> Array:
	var a := view.terminal.station.spot_position(0)
	var b := view.terminal.station.spot_position(ChargingStation.SLOTS - 1)
	return [Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).grow(2.2)]


func _forklifts_and_charger() -> Array:
	return _forklifts() + _charger()


func _broken_and_charger() -> Array:
	var out := _charger()
	if broken_forklift != null and broken_forklift.id < view.terminal.forklifts.size():
		var p := view.terminal.forklifts[broken_forklift.id].position
		out.append(Rect2(p.x - 1.8, p.z - 1.8, 3.6, 3.6))
	return out


func _jammed_door() -> Array:
	if jammed_door == null:
		return []
	return [_cell_rect(jammed_door.position).grow_individual(1.0, 14.0, 1.0, 1.0)]


func _market() -> Array:
	return [_cell_rect(view.layout.market_cell, 0.4)]
