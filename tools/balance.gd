extends SceneTree
## Plays full shifts of the 3D game's presets, headless, and prints the KPIs, so the
## presets can be tuned. A simple player sends forklifts to charge below 15 %, repairs jammed doors
## and calls the fire brigade, the ambulance and the police; it sends drivers on break when due.
## It prints the fires, rainy and snowy hours, spoiled and stolen pallets and priority bonus too.
## calm turns the random events off; late plays the late shift (14:00-22:00, into the dark).
##   godot --headless --path . --script res://tools/balance.gd [-- seeds=3] [calm] [late]

func _init() -> void:
	var seeds := 3
	var random_events := true
	var start := 6
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seeds="):
			seeds = int(arg.trim_prefix("seeds="))
		elif arg == "calm":
			random_events = false
		elif arg == "late":
			start = 14
	for difficulty in ScenarioConfig.DIFFICULTIES:
		for pair in [["greedy", "edd"], ["fcfs", "fifo"]]:
			for s in seeds:
				var started := Time.get_ticks_msec()
				var sim := Simulation.new(ScenarioConfig.game(difficulty, s + 1, true, start), DoorStrategies.make(pair[0]), DispatchRules.make(pair[1]))
				sim.random_events = random_events
				var wet := 0
				var snowy := 0
				while not sim.finished:
					sim.step()
					wet += 1 if sim.weather == Simulation.Weather.RAIN else 0
					snowy += 1 if sim.weather == Simulation.Weather.SNOW else 0
					sim.call_fire_brigade()
					sim.call_ambulance()
					sim.call_police()
					if sim.is_dark() and sim.can_buy(Market.FLOODLIGHTS):
						sim.buy(Market.FLOODLIGHTS)
					for d in sim.inbound_doors + sim.outbound_doors:
						if d.is_jammed:
							sim.repair_door(d)
					for f in sim.forklifts:
						if (f.state == Forklift.State.DOWN or sim.level(f) < 0.15) and f.state != Forklift.State.TO_CHARGER and f.state != Forklift.State.CHARGING:
							sim.send_to_charger(f)
						elif sim.is_tired(f) and f.state == Forklift.State.IDLE:
							sim.send_on_break(f)
				var r := sim.results()
				print("%-9s %-6s %-4s seed %d: on time %5.1f %%  loaded %4d missed %3d staged %2d  yard %2d  util %4.1f %%  credits %4d  %s  fires %d (lost %d)  rain %.1f h  snow %.1f h  spoiled %d  stolen %d  bonus %d  (%d ms)" % [
					difficulty, pair[0], pair[1], s + 1, r.on_time_rate_pct, r.pallets_loaded, r.pallets_missed,
					r.pallets_still_staged, sim.yard.size(), r.forklift_utilisation_pct, sim.credits, sim.grade().star_text,
					sim.fires, sim.fire_losses, wet / 3600.0, snowy / 3600.0, sim.kpi.spoiled, sim.kpi.stolen, sim.kpi.bonus, Time.get_ticks_msec() - started])
	quit()
