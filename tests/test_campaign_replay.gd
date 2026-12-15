extends "res://tests/suite.gd"
## The campaign tour (Campaign) and recorded shifts (Simulation.act, Replays).

const TMP := "user://test_tmp_replays"


func _cleanup() -> void:
	if DirAccess.dir_exists_absolute(TMP):
		for n in DirAccess.get_files_at(TMP):
			DirAccess.remove_absolute(TMP + "/" + n)
		DirAccess.remove_absolute(TMP)


## Plays a shift with a few player actions at fixed seconds; returns the simulation.
func _played(seed_value: int) -> Simulation:
	var sim := Simulation.new(ScenarioConfig.game("normal", seed_value))
	while not sim.finished:
		match sim.now:
			300:
				sim.act("assign", [0, 2])
			900:
				sim.act("rule", ["nearest"])
			1500:
				sim.credits += 0
				sim.act("buy", [Market.SPEED])
			2400:
				sim.act("break", [1])
			4000:
				sim.act("assign", [0, -1])
		sim.call_fire_brigade()  # not through act: a replay must not need it ...
		sim.step()
	return sim


func _replayed(seed_value: int, actions: Array) -> Simulation:
	var sim := Simulation.new(ScenarioConfig.game("normal", seed_value))
	var next := 0
	while not sim.finished:
		while next < actions.size() and actions[next].t <= sim.now:
			sim.act(actions[next].do, actions[next].args)
			next += 1
		sim.call_fire_brigade()  # ... so the test does the same here
		sim.step()
	return sim


func test_act_records_only_what_worked() -> void:
	var sim := Simulation.new(ScenarioConfig.game("normal", 2))
	check(sim.act("assign", [0, 1]))
	check(not sim.act("repair", [true, 0]), "nothing jammed")
	check(not sim.act("ambulance"), "nobody hurt")
	check(sim.act("rule", ["fifo"]) and sim.dispatch_rule.name == "fifo")
	check(sim.act("auto_doors", [false]) and not sim.auto_doors)
	check(sim.actions.size() == 3, str(sim.actions))
	check(sim.actions[0] == {"t": 0, "do": "assign", "args": [0, 1]})


func test_a_replay_plays_the_same_shift() -> void:
	var played := _played(5)
	check(played.actions.size() >= 4, str(played.actions))
	var again := _replayed(5, played.actions)
	check(again.results() == played.results(), "%s\n%s" % [again.results(), played.results()])
	check(again.events.size() == played.events.size())


func test_replay_files_round_trip() -> void:
	_cleanup()
	var played := _played(6)
	var options := {"difficulty": "normal", "door": "greedy", "rule": "edd", "events": true, "seed": 6, "replay": {"x": 1}}
	var path := Replays.save(options, played, {}, TMP)
	check(path != "" and FileAccess.file_exists(path))
	var found := Replays.list(TMP)
	check(found.size() == 1)
	var data := found[0]
	check(data.options.seed == 6 and data.options.seed is int)
	check(not data.options.has("replay"), "only the shift's options are kept")
	check(data.actions.size() == played.actions.size())
	check(data.actions[0].t is int and data.actions[0].args[0] is int)
	var again := _replayed(6, data.actions)
	check(again.results() == played.results(), "the same shift from the file")
	check(Replays.describe(data).contains("Normal"))
	_cleanup()


func test_old_replays_are_pruned() -> void:
	_cleanup()
	var sim := Simulation.new(ScenarioConfig.game("easy", 1))
	for i in Replays.KEEP + 3:
		Replays.save({"seed": 1}, sim, {}, TMP)
	check(Replays.list(TMP).size() == Replays.KEEP)
	_cleanup()


func test_the_campaign_tour() -> void:
	check(Campaign.SHIFTS.size() == 21)
	var kinds := {}
	for s: Dictionary in Campaign.SHIFTS:
		kinds["%d %d %s" % [s.level, s.start, s.weather]] = true
	check(kinds.size() == 21, "every level has every kind once")
	for level in 3:
		for start_weather: Array in [[6, "clear"], [6, "rain"], [6, "snow"], [21, "clear"], [21, "rain"], [21, "snow"], [14, "showers"]]:
			check(kinds.has("%d %d %s" % [level, start_weather[0], start_weather[1]]), str(level, start_weather))
	var c := Campaign.new()
	check(c.order.size() == 21 and c.day == 0 and not c.finished)
	var sorted := c.order.duplicate()
	sorted.sort()
	check(sorted == range(21), "each shift once a round")
	check(c.order != range(21), "not in the list's order")
	check(Campaign.new().order == c.order, "the same round has the same order")
	var round_two := Campaign.new()
	round_two.week = 2
	round_two.draw_order()
	check(round_two.order != c.order, "a new round, a new order")
	check(Campaign.difficulty_for(1) == "easy" and Campaign.difficulty_for(2) == "normal" and Campaign.difficulty_for(3) == "rush_hour" and Campaign.difficulty_for(9) == "rush_hour")
	var first := c.options_for_day({"door": "manual", "rule": "fifo"})
	var shift: Dictionary = c.shift()
	check(first.difficulty == "easy" and first.door == "manual" and first.start == shift.start and first.weather == shift.weather)
	check(first.layout == Campaign.LEVELS[shift.level].layout and first.seed == 100 + c.order[0] + 1)
	check(not first.has("carry"), "a level's first shift starts fresh")
	# A won shift leaves its credits, times 10 plus its stars, and its upgrades with its level.
	var sim := Simulation.new(ScenarioConfig.game("easy", 1, false))
	sim.run()
	check(sim.grade().won, "an easy calm shift is won by the automatic rules")
	sim.credits = 123
	sim.upgrades[Market.SPEED] = 1
	var stars: int = sim.grade().stars
	check(c.finish_day(sim))
	var carried := 123 * (10 + stars)
	check(c.day == 1 and c.last_left == 123 and c.last_multiplier == 10 + stars)
	check(Campaign.credit_multiplier(0) == 10 and Campaign.credit_multiplier(3) == 13)
	check(c.wallet(shift.level).credits == carried and c.wallet(shift.level).upgrades == {Market.SPEED: 1})
	# The next shift of the same level brings them along; another level's does not.
	var same := -1
	var other := -1
	for i in range(1, 21):
		var level: int = Campaign.SHIFTS[c.order[i]].level
		if level == shift.level and same < 0:
			same = i
		if level != shift.level and other < 0:
			other = i
	c.day = other
	check(not c.options_for_day({}).has("carry") and c.options_for_day({}).layout == Campaign.LEVELS[Campaign.SHIFTS[c.order[other]].level].layout)
	c.day = same
	var later := c.options_for_day({})
	check(later.carry.credits == carried and later.carry.upgrades[Market.SPEED] == 1 and later.seed != first.seed)
	c.day = 1
	# A lost shift does not move the round on.
	var lost := Simulation.new(ScenarioConfig.game("normal", 1))
	lost.kpi.missed = 1000
	check(not lost.grade().won)
	check(not c.finish_day(lost) and c.day == 1)
	for i in 20:
		c.finish_day(sim)
	check(c.finished and c.days.size() == 21 and c.days[0].shift == c.order[0])
	check(c.best_week == c.round_score and c.round_score > 0)
	check(c.day_lines(0).size() == 7 and c.day_lines(2).size() == 7)
	var old_order := c.order.duplicate()
	c.new_week()
	check(c.week == 2 and c.day == 0 and c.days.is_empty() and c.wallets.is_empty() and c.order != old_order)
	check(c.options_for_day({}).difficulty == "normal")


func test_the_campaign_is_saved() -> void:
	var path := "user://test_campaign.json"
	var c := Campaign.new()
	c.week = 3
	c.draw_order()
	c.day = 2
	c.wallets["1"] = {"credits": 77, "upgrades": {Market.FLOODLIGHTS: 1}}
	c.days.append({"score": 400.0, "stars": 2, "on_time_rate_pct": 96.0, "shift": c.order[0]})
	c.days.append({"score": 300.0, "stars": 1, "on_time_rate_pct": 90.0, "shift": c.order[1]})
	c.save(path)
	var back := Campaign.load_from(path)
	check(back.week == 3 and back.day == 2 and back.order == c.order)
	check(back.wallet(1).credits == 77 and back.wallet(1).upgrades == {Market.FLOODLIGHTS: 1})
	check(back.days.size() == 2 and back.days[0].stars == 2 and back.days[1].shift == c.order[1])
	# A save of the old Monday-to-Friday week keeps its week and best, and starts the tour.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"week": 1, "day": 5, "credits": 900, "upgrades": {Market.SPEED: 1},
		"best_week": 999.0, "days": [{"score": 1, "stars": 1}, {"score": 2, "stars": 2}, {"score": 3, "stars": 1}, {"score": 4, "stars": 3}, {"score": 5, "stars": 1}]}))
	file.close()
	var old := Campaign.load_from(path)
	check(old.week == 1 and old.day == 0 and old.days.is_empty() and old.best_week == 999.0 and not old.finished)
	check(old.options_for_day({}).has("difficulty") and old.wallets.is_empty())
	DirAccess.remove_absolute(path)
	check(Campaign.load_from(path).week == 1, "a missing file is a new campaign")


func test_carried_credits_and_upgrades_start_the_day() -> void:
	var sim := Simulation.new(ScenarioConfig.game("normal", 1, true, 14))
	sim.carry_over(250, {Market.BATTERY: 1})
	check(sim.credits == 250)
	for f in sim.forklifts:
		check(is_equal_approx(f.battery_s, sim.battery_capacity_s), "a new day starts charged")
