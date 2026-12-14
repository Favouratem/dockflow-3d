class_name RailTutorial
extends HarbourTutorial
## The rail terminal's short tutorial: the train and its wagons, trucks and vans, the day's protocol and the manager.

static var RAIL_STEPS: Array[Dictionary] = [
	{"title": "Welcome to the rail terminal",
		"text": "Freight trains bring the cargo here; 53 ft trucks and vans collect it. This short tutorial shows what differs from the warehouse. Arrow keys or a right-drag move the view, the wheel zooms, Q and E turn it."},
	{"title": "Trains",
		"text": "A train has %d wagons with cargo for all routes, and has a card on the left. One train at a time stands at the platform; the next one waits at the signal. Trains can run late." % RailLayout.WAGONS,
		"goal": "Wait for the first train to stop", "done": "_ship_moored", "runs": true, "hud": ["yard"]},
	{"title": "The wagon crews",
		"text": "Every wagon has its own crew. They put the pallets on the %d orange squares beside their wagon; when those are full, that wagon waits. Keep the squares clear along the whole train." % RailLayout.SQUARES,
		"goal": "Watch the first pallets come down", "done": "_first_lift", "runs": true, "world": "_landing"},
	{"title": "Trucks and vans",
		"text": "R1 and R2 are 53 ft trucks: %d pallets, one an hour. R3 and R4 are vans: %d pallets, one every half hour. They leave when they are full or at their time; pallets that should have been on them are then missed." % [_costs.truck_capacity, _costs.van_capacity],
		"goal": "Watch a forklift load one", "done": "_first_loaded", "runs": true, "world": "_outbound"},
	{"title": "The protocol of the day",
		"text": "In every shift one forklift rule works best. Follow it and the forklifts work twice as fast and earn twice the credits. The clue on the right fits two rules. D changes the rule; after %d minutes you see whether it matches." % (Protocol.SETTLE_S / 60),
		"goal": "Press D to try another rule", "done": "_rule_changed", "hud": ["modes"], "enter": "_note_rule"},
	{"title": "The shift manager",
		"text": "Half way through the shift the manager comes in, studies the numbers and suggests a rule. Take it (Y) or not (N): they are right only about %d times in 10." % (Protocol.ADVICE_PCT / 10)},
	{"title": "A stuck wagon",
		"text": "A wagon's door can stick, as one does now: only that wagon stops. It comes free in time, or click the train to repair it at once for %d credits." % _costs.door_repair_cost,
		"goal": "Click the train to repair the door", "done": "_door_repaired", "world": "_landing", "enter": "_break_crane"},
	{"title": "Your shift",
		"text": "Charging (C), breaks (B) and the market (M) work as in the warehouse; the market here also sells bigger wagon crews. You win with at least one star:\n" + "\n".join(Grading.requirements()) + "\nFinish the shift. Good luck!"},
]

var _rule_was := ""


func _init(sim_view: SimView) -> void:
	super(sim_view)
	steps = RAIL_STEPS


func _note_rule() -> void:
	_rule_was = view.sim.dispatch_rule.name


func _rule_changed() -> bool:
	return view.sim.dispatch_rule.name != _rule_was


func _outbound() -> Array:
	return view.sim.outbound_doors.map(func(d: DockDoor) -> Rect2:
		return _cell_rect(d.position).grow_individual(0.9, 0.0, 0.9, 19.0 if RailSim.is_truck(d.id) else 8.0))
