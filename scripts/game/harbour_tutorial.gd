class_name HarbourTutorial
extends Tutorial
## The harbour's short tutorial: what differs from the warehouse. The clock, batteries, the charging
## station and the market work as there and are only mentioned.

static var HARBOUR_STEPS: Array[Dictionary] = [
	{"title": "Welcome to the harbour",
		"text": "Ships bring the cargo here, a crane takes it off and your forklifts load it into vans. This short tutorial shows what differs from the warehouse. Arrow keys or a right-drag move the view, the wheel zooms, Q and E turn it."},
	{"title": "Ships",
		"text": "Ships come in from the west and wait at anchor; each has a card on the left with its pallets and the colours of their routes. One ship at a time moors at the quay.",
		"goal": "Wait for the first ship to moor", "done": "_ship_moored", "runs": true, "hud": ["yard"]},
	{"title": "The crane",
		"text": "The crane lifts %d pallets at a time onto the landing squares between its legs. When they are full, the crane stops with its load in the air until the forklifts make room." % HarbourSim.LIFT,
		"goal": "Watch the first lift come down", "done": "_first_lift", "runs": true, "world": "_landing"},
	{"title": "Landing squares and staging",
		"text": "Forklifts take a pallet straight to its van if the van has room. When the landing squares get crowded, they move pallets to the staging squares instead, so that the crane can go on.",
		"goal": "Watch a forklift load a van", "done": "_first_loaded", "runs": true, "world": "_staging"},
	{"title": "Vans",
		"text": "Each bay serves one route. Above it: the time left, and the pallets in the van. A van takes %d pallets and leaves when it is full, or at its time. Pallets that should have been on it and are still on the quay then are missed. The next van needs about %d minutes to pull in." % [_costs.van_capacity, _costs.van_gap_s / 60],
		"world": "_outbound"},
	{"title": "Directing a forklift",
		"text": "Click a forklift, then a van bay: it now only carries that route. Click it again to free it. D changes the rule the free forklifts follow; edd (earliest departure first) misses the fewest pallets.",
		"goal": "Click a forklift, then a van bay", "done": "_forklift_directed", "world": "_forklifts_and_outbound"},
	{"title": "Wind and breakdowns",
		"text": "Strong wind stops the crane for a few minutes; that happens more often in the rain. The crane can also break down, as it has now: it repairs itself in time, or click it to repair it at once for %d credits." % _costs.door_repair_cost,
		"goal": "Click the crane to repair it", "done": "_door_repaired", "world": "_landing", "enter": "_break_crane"},
	{"title": "Your shift",
		"text": "Charging (C), breaks (B) and the market (M) work as in the warehouse; the market here also sells a faster crane. You win with at least one star:\n" + "\n".join(Grading.requirements()) + "\nShips left waiting count against you. Finish the shift. Good luck!"},
]


func _init(sim_view: SimView) -> void:
	super(sim_view)
	steps = HARBOUR_STEPS


func _ship_moored() -> bool:
	var harbour := view.sim as HarbourSim
	return harbour.ship != null and harbour.moor_left == 0


func _first_lift() -> bool:
	return view.sim.kpi.unloaded > 0


func _break_crane() -> void:
	jammed_door = view.sim.inbound_doors[0]
	view.sim.jam_door(jammed_door, _costs.door_jam_max_s)


func _landing() -> Array:
	var cells := view.layout.staging_cells
	return [_cell_rect(cells[0]).merge(_cell_rect(cells[(view.layout as HarbourLayout).landing - 1])).grow(0.6)]


func _outbound() -> Array:
	return view.sim.outbound_doors.map(func(d: DockDoor) -> Rect2: return _cell_rect(d.position).grow_individual(0.9, 0.0, 0.9, 8.0))
