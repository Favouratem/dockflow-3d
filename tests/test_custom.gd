extends "res://tests/suite.gd"
## The player's own terminals and shifts: the saved form, the validator, the editor's draft, the
## library's files, and playing (and replaying) a custom shift.

const ROOT := "user://test_custom/"


func _wide() -> LayoutDraft:
	var d := LayoutDraft.standard()
	d.resize(21, 18)
	return d


func _says(d: LayoutDraft, words: String) -> bool:
	return d.layout().problems().any(func(p: Dictionary) -> bool: return words in p.text)


func test_the_standard_hall_goes_through_the_saved_form() -> void:
	var hall := TerminalLayout.new(4, 4, 24)
	var saved := JSON.stringify(hall.to_dict())
	var back := TerminalLayout.from_dict(JSON.parse_string(saved))
	check(back.problems().is_empty(), str(back.problems()))
	check(back.walkable == hall.walkable)
	check(back.inbound_doors == hall.inbound_doors and back.outbound_doors == hall.outbound_doors)
	check(back.staging_cells == hall.staging_cells and back.pillars == hall.pillars)
	check(back.charger_cell == hall.charger_cell and back.market_cell == hall.market_cell)
	check(TerminalLayout.key(hall.to_dict()) == TerminalLayout.key(JSON.parse_string(saved)))
	check(TerminalLayout.key({}) == "")


func test_broken_data_gives_no_crash() -> void:
	check(TerminalLayout.from_dict({}) == null)
	check(TerminalLayout.from_dict({"width": "x", "height": 3}) == null)
	var odd := TerminalLayout.from_dict({"width": 999, "height": 1, "staging": [[1], "a", [500, 2], [2, 2], [2, 2]], "inbound": ["q", -4, 5], "charger": 7})
	check(odd.width == TerminalLayout.MAX_SIZE.x and odd.height == TerminalLayout.MIN_SIZE.y)
	check(odd.staging_cells.size() == 1 and odd.inbound_doors.size() == 1)
	check(odd.charger_cell == TerminalLayout.NOWHERE and not odd.problems().is_empty())


func test_the_validator_finds_what_is_wrong() -> void:
	var d := LayoutDraft.standard()
	check(d.layout().problems().is_empty())
	for x in d.inbound.duplicate():
		d.use(LayoutDraft.ERASE, Vector2i(x, 0))
	check(_says(d, "Add an IN door"))
	d = LayoutDraft.standard()
	for x in range(1, d.width - 1):  # a wall right across the hall
		d.use(LayoutDraft.WALL, Vector2i(x, 6))
	check(_says(d, "cannot reach"))
	d.use(LayoutDraft.ERASE, Vector2i(7, 6))
	check(d.layout().problems().is_empty(), "one gap is enough")
	d = LayoutDraft.standard()
	d.use(LayoutDraft.STAGING, Vector2i(13, 3))
	check(_says(d, "above and below the charging station"))
	d = LayoutDraft.standard()
	for cell: Vector2i in d.cells.keys():
		if d.cells[cell] in [LayoutDraft.HOME, LayoutDraft.MARKET, LayoutDraft.STAGING]:
			d.cells.erase(cell)
	check(_says(d, "Add the market") and _says(d, "Add a forklift bay") and _says(d, "Add staging"))


func test_doors_keep_their_distance_and_stay_in_their_walls() -> void:
	var d := LayoutDraft.standard()
	check(d.refusal(LayoutDraft.IN, Vector2i(3, 9)) != "", "next to a door")
	check(not d.use(LayoutDraft.IN, Vector2i(3, 9)))
	d.use(LayoutDraft.ERASE, Vector2i(5, 0))
	check(str(d.inbound) == "[2, 8, 11]")
	check(d.use(LayoutDraft.IN, Vector2i(5, 9)), "any row: the door goes in the wall")
	check(str(d.inbound) == "[2, 5, 8, 11]", str(d.inbound))
	check(d.refusal(LayoutDraft.WALL, Vector2i(0, 3)) != "")


func test_there_is_one_charger_and_it_stays_at_the_east_wall() -> void:
	var d := _wide()
	check(d.count(LayoutDraft.CHARGER) == 1 and d.cells.get(Vector2i(19, 2)) == LayoutDraft.CHARGER)
	d.use(LayoutDraft.CHARGER, Vector2i(4, 9))
	check(d.count(LayoutDraft.CHARGER) == 1 and d.cells.get(Vector2i(19, 9)) == LayoutDraft.CHARGER)
	d.resize(12, 18)
	check(d.cells.get(Vector2i(10, 9)) == LayoutDraft.CHARGER)
	check(str(d.inbound) == "[2, 5, 8]")


func test_undo_and_redo() -> void:
	var d := LayoutDraft.standard()
	var first := JSON.stringify(d.to_dict())
	d.begin()
	d.use(LayoutDraft.WALL, Vector2i(2, 8))
	d.use(LayoutDraft.WALL, Vector2i(3, 8))
	check(d.commit())
	var second := JSON.stringify(d.to_dict())
	d.begin()
	check(not d.commit(), "nothing changed: no step")
	d.undo()
	check(JSON.stringify(d.to_dict()) == first, "a drag is one step")
	d.redo()
	check(JSON.stringify(d.to_dict()) == second)
	check(not d.can_redo())


func test_the_library_keeps_files_apart() -> void:
	Library.root = ROOT
	for kind: String in [Library.LAYOUTS, Library.SCENARIOS]:
		for title in Library.names(kind):
			Library.remove(kind, title)
	check(Library.store(Library.LAYOUTS, "Big: hall?", _wide().to_dict()))
	check(str(Library.names(Library.LAYOUTS)) == str(["Big: hall?"]))
	check(Library.terminal_error("Big: hall?") == "" and Library.terminal_error("Gone") != "")
	check(Library.terminal(Library.STANDARD).is_empty())
	check(Library.name_error(Library.LAYOUTS, "BIG: hall?") != "", "only the case differs")
	check(Library.name_error(Library.LAYOUTS, "BIG: hall?", "Big: hall?") == "", "but it may keep its own")
	check(Library.name_error(Library.LAYOUTS, "") != "" and Library.name_error(Library.LAYOUTS, "standard hall") != "")
	check(Library.unique_name(Library.LAYOUTS, "Big: hall?") == "Big: hall? 2")
	Library.store(Library.SCENARIOS, "con", CustomShift.clean({}))  # a name Windows keeps for itself
	check(Library.fetch(Library.SCENARIOS, "con").get("name") == "con")
	Library.remove(Library.SCENARIOS, "con")
	Library.remove(Library.LAYOUTS, "Big: hall?")
	check(Library.names(Library.LAYOUTS).is_empty() and Library.names(Library.SCENARIOS).is_empty())
	Library.root = "user://"


func test_a_custom_shift_becomes_a_config() -> void:
	var saved := JSON.stringify({"forklifts": 5, "hours": 10, "start": 14, "arrival_min": 4, "pallets": "10-18", "weather": "snow",
		"emergencies": "none", "credits": 200, "stars": "strict", "special": "none", "breaks": "off"})
	var c := CustomShift.config(JSON.parse_string(saved), 3)
	check(c.errors().is_empty(), str(c.errors()))
	check(c.forklifts == 5 and c.shift_seconds == 36000 and c.start_hour == 14 and c.mean_interarrival_s == 240.0)
	check(c.min_pallets_per_truck == 10 and c.max_pallets_per_truck == 18 and c.forced_weather == "snow")
	check(not c.emergencies and not c.special_cargo and not c.breaks_enabled and c.events_enabled)
	check(Simulation.new(c).credits == 200)
	var odd := CustomShift.clean({"forklifts": 99, "weather": 4, "pallets": null})
	check(odd.forklifts == 3 and odd.weather == "forecast" and odd.pallets == "6-14")
	for field in CustomShift.FIELDS:  # every choice of every field can be played
		for value: Variant in field.values:
			check(CustomShift.config({field.key: value}, 1).errors().is_empty(), "%s %s" % [field.key, value])


func test_star_goals() -> void:
	check(Grading.shift_grade(97.0, 0).stars == 2 and Grading.shift_grade(97.0, 0, "strict").stars == 2)
	check(Grading.shift_grade(90.0, 0).stars == 1 and Grading.shift_grade(90.0, 0, "strict").stars == 0)
	check(Grading.shift_grade(81.0, 0).stars == 0 and Grading.shift_grade(81.0, 0, "relaxed").stars == 1)
	check("91.5" in Grading.next_goal(Grading.shift_grade(50.0, 0, "strict")))


## Uneven doors, an inner wall with gaps, six exits: full shifts with every event and every door
## strategy.
func test_shifts_on_a_custom_terminal() -> void:
	var d := _wide()
	d.use(LayoutDraft.OUT, Vector2i(14, 17))
	d.use(LayoutDraft.OUT, Vector2i(17, 17))
	d.use(LayoutDraft.ERASE, Vector2i(5, 0))
	for x in range(1, 20):
		if x % 6 != 0:
			d.use(LayoutDraft.WALL, Vector2i(x, 13))
	var hall := d.layout()
	check(hall.problems().is_empty(), str(hall.problems()))
	for strategy: String in DoorStrategies.NAMES:
		var c := CustomShift.config({"forklifts": 6, "emergencies": "often", "special": "a lot"}, 4)
		c.inbound_doors = hall.inbound_doors.size()
		c.outbound_doors = hall.outbound_doors.size()
		c.staging_slots = hall.staging_cells.size()
		check(c.inbound_doors == 3 and c.outbound_doors == 6)
		var sim := Simulation.new(c, DoorStrategies.make(strategy), DispatchRules.make("edd"), hall)
		var r := sim.run()
		check(r.pallets_loaded > 0, "%s: %s" % [strategy, r])
		for f in sim.forklifts:
			check(hall.is_walkable(f.position))


## A replay file brings back the terminal and the shift's setup as they were played.
func test_a_replay_keeps_the_terminal_and_the_shift() -> void:
	var hall := _wide().to_dict()
	var setup := CustomShift.clean({"name": "Night", "forklifts": 4, "hours": 2})
	var sim := Simulation.new(CustomShift.config(setup, 9))
	sim.run()
	var dir := ROOT + "replays"
	var path := Replays.save({"difficulty": "custom", "custom": setup, "layout": hall, "seed": 9, "door": "greedy", "rule": "edd"}, sim, {}, dir)
	var data := Replays.load_file(path)
	check(TerminalLayout.key(data.options.layout) == TerminalLayout.key(hall))
	check(str(CustomShift.clean(data.options.custom)) == str(setup))
	check("Night" in Replays.describe(data))
	DirAccess.remove_absolute(path)
