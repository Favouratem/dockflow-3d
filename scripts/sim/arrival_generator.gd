class_name ArrivalGenerator
extends RefCounted
## Builds the whole shift's inbound schedule up front from one seed (dockflow/core/arrivals.py).
## Exponential inter-arrival times, uniform pallet counts and routes. The same seed gives the
## same schedule (not the 2D game's: Godot's generator is not Python's).

var schedule: Array[InboundTruck] = []
var _next := 0


func _init(config: ScenarioConfig) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = config.seed
	var pallet_id := 0
	var t := 0.0
	while true:
		t += -log(1.0 - rng.randf()) * config.mean_interarrival_s
		var arrival := int(t)
		if arrival >= config.shift_seconds:
			break
		var count := rng.randi_range(config.min_pallets_per_truck, config.max_pallets_per_truck)
		var pallets: Array[Pallet] = []
		for i in count:
			pallets.append(Pallet.new(pallet_id, rng.randi_range(0, config.routes - 1)))
			pallet_id += 1
		schedule.append(InboundTruck.new(schedule.size(), arrival, pallets))


## The trucks whose arrival time has come, each exactly once.
func release(now_s: int) -> Array[InboundTruck]:
	var released: Array[InboundTruck] = []
	while _next < schedule.size() and schedule[_next].arrival_s <= now_s:
		released.append(schedule[_next])
		_next += 1
	return released
