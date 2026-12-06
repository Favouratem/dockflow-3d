extends "res://tests/suite.gd"
## The campaign week (Campaign) and recorded shifts (Simulation.act, Replays).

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


func test_the_campaign_week() -> void:
	var c := Campaign.new()
	check(c.day == 0 and not c.finished)
	var monday := c.options_for_day({"door": "manual", "rule": "fifo"})
	check(monday.difficulty == "easy" and monday.weather == "clear" and monday.door == "manual")
	check(not monday.has("carry"), "Monday starts fresh")
	check(Campaign.DAYS[2].weather == "snow" and Campaign.DAYS[3].start == 14 and Campaign.DAYS[4].difficulty == "rush_hour")
	# A won day carries its credits, times 10 plus its stars, and its upgrades.
	var sim := Simulation.new(ScenarioConfig.game("easy", 1, false))
	sim.run()
	check(sim.grade().won, "an easy calm shift is won by the automatic rules")
	sim.credits = 123
	sim.upgrades[Market.SPEED] = 1
	var stars: int = sim.grade().stars
	check(c.finish_day(sim))
	var carried := 123 * (10 + stars)
	check(c.day == 1 and c.credits == carried and c.upgrades == {Market.SPEED: 1}, str(c.credits))
	check(c.last_left == 123 and c.last_multiplier == 10 + stars)
	check(Campaign.credit_multiplier(0) == 10 and Campaign.credit_multiplier(3) == 13)
	var tuesday := c.options_for_day({})
	check(tuesday.carry.credits == carried and tuesday.carry.upgrades[Market.SPEED] == 1)
	check(tuesday.seed != monday.seed)
	# A lost day does not move the week on.
	var lost := Simulation.new(ScenarioConfig.game("normal", 1))
	lost.kpi.missed = 1000
	check(not lost.grade().won)
	check(not c.finish_day(lost) and c.day == 1)
	for i in 4:
		c.finish_day(sim)
	check(c.finished and c.days.size() == 5)
	check(c.best_week == c.week_score and c.week_score > 0)
	c.new_week()
	check(c.week == 2 and c.day == 0 and c.days.is_empty() and c.credits == -1)


func test_the_campaign_is_saved() -> void:
	var path := "user://test_campaign.json"
	var c := Campaign.new()
	c.week = 3
	c.day = 2
	c.credits = 77
	c.upgrades = {Market.FLOODLIGHTS: 1}
	c.days.append({"score": 400.0, "stars": 2, "on_time_rate_pct": 96.0})
	c.save(path)
	var back := Campaign.load_from(path)
	check(back.week == 3 and back.day == 2 and back.credits == 77)
	check(back.upgrades == {Market.FLOODLIGHTS: 1})
	check(back.days.size() == 1 and back.days[0].stars == 2)
	DirAccess.remove_absolute(path)
	check(Campaign.load_from(path).week == 1, "a missing file is a new campaign")


func test_carried_credits_and_upgrades_start_the_day() -> void:
	var sim := Simulation.new(ScenarioConfig.game("normal", 1, true, 14))
	sim.carry_over(250, {Market.BATTERY: 1})
	check(sim.credits == 250)
	for f in sim.forklifts:
		check(is_equal_approx(f.battery_s, sim.battery_capacity_s), "a new day starts charged")
