extends "res://tests/suite.gd"
## The shift's best forklift protocol: how it is drawn, its clue, the bonus and the manager's advice.


func _sim(protocol_seed := 1, rule := "", harbour := false) -> Simulation:
	var c := ScenarioConfig.harbour("normal", 3, false) if harbour else ScenarioConfig.game("normal", 3, false)
	c.breaks_enabled = false
	c.protocol_seed = protocol_seed
	var chosen := DispatchRules.make(rule if rule != "" else Protocol.new(protocol_seed).best)
	return HarbourSim.new(c, null, chosen) if harbour else Simulation.new(c, null, chosen)


func _wrong(protocol_seed := 1) -> String:
	var best := Protocol.new(protocol_seed).best
	return DispatchRules.NAMES[(DispatchRules.NAMES.find(best) + 1) % 4]


func test_the_draw_is_fair_and_the_manager_is_right_three_times_in_ten() -> void:
	var counts := {}
	var right := 0
	var n := 4000
	for i in n:
		var p := Protocol.new(1 + i * 7919)
		counts[p.best] = counts.get(p.best, 0) + 1
		right += int(p.advice == p.best)
		check(Protocol.CLUES.find_key(p.clue).contains(p.best), "the clue fits")
		check(p.advice in DispatchRules.NAMES)
	for rule in DispatchRules.NAMES:
		check(absf(float(counts[rule]) / n - 0.25) < 0.03, "%s %d" % [rule, counts[rule]])
	check(absf(100.0 * right / n - Protocol.ADVICE_PCT) < 3.0, "right %.1f %%" % (100.0 * right / n))


func test_the_right_protocol_doubles_pace_and_credits_once_settled() -> void:
	for harbour in [false, true]:
		var sim := _sim(1, "", harbour)
		var speed := sim.speed_pct
		var handling := sim.handling_time_s
		check(sim.boost == 1)
		for i in Protocol.SETTLE_S - 1:
			sim.step()
		check(sim.boost == 1, "still settling")
		run_until(sim, func() -> bool: return sim.boost == 2, 5)
		check(sim.speed_pct == speed * 2 and sim.handling_time_s == handling / 2)
		sim.step()
		check(events(sim, "PROTOCOL_SETTLED").size() == 1 and events(sim, "PROTOCOL_SETTLED")[0].match)
		var credits := sim.credits
		var loaded := sim.kpi.loaded
		run_until(sim, func() -> bool: return sim.kpi.loaded >= loaded + 5, 8000)
		check(sim.credits - credits == 2 * (sim.kpi.loaded - loaded), "%d for %d" % [sim.credits - credits, sim.kpi.loaded - loaded])


func test_a_wrong_protocol_is_the_normal_game() -> void:
	var plain := ScenarioConfig.game("normal", 3, false)
	plain.breaks_enabled = false
	var wrong := _sim(1, _wrong())
	var normal := Simulation.new(plain, null, DispatchRules.make(_wrong()))
	check(wrong.run() == normal.run())
	check(wrong.credits == normal.credits and wrong.protocol.matched_s == 0)


func test_switching_settles_again() -> void:
	var sim := _sim()
	for i in 700:
		sim.step()
	check(sim.boost == 2)
	sim.act("rule", [sim.protocol.best])
	check(sim.boost == 2, "the same rule again changes nothing")
	sim.act("rule", [_wrong()])
	check(sim.boost == 1)
	for i in 700:
		sim.step()
	check(sim.protocol.tried[_wrong()] == false)
	sim.act("rule", [sim.protocol.best])
	check(sim.boost == 1, "settles anew")
	for i in 601:
		sim.step()
	check(sim.boost == 2)


func test_the_manager_comes_half_way() -> void:
	var sim := _sim()
	run_until(sim, func() -> bool: return not events(sim, "MANAGER_ADVICE").is_empty(), sim.config.shift_seconds)
	check(absi(sim.now - sim.config.shift_seconds / 2) <= 1)
	check(events(sim, "MANAGER_ADVICE")[0].rule == sim.protocol.advice)


func test_no_protocol_without_a_seed() -> void:
	var sim := Simulation.new(ScenarioConfig.game("easy", 2))
	check(sim.protocol == null and sim.boost == 1)
