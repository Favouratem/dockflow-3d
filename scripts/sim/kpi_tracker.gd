class_name KpiTracker
extends RefCounted
## Counters collected during a shift, and the final KPIs (dockflow/core/kpi.py).

var shift_seconds: int
var forklifts: int
var cell_length_m: float
var travel_penalty_per_m := 0.1  ## score points lost per metre driven
var unloaded := 0
var loaded := 0
var missed := 0
var dwell_times_s: Array[int] = []
var yard_waits_s: Array[int] = []
var forklift_busy_s := 0
var cells_travelled := 0
var snapshots: Array[Dictionary] = []
var bonus := 0.0  ## 3D: score points for priority pallets on time
var priority_loaded := 0
var spoiled := 0  ## chilled pallets lost (also counted as missed)
var stolen := 0  ## pallets the thieves took (also counted as missed)


func _init(shift: int, fleet: int, cell_m: float) -> void:
	shift_seconds = shift
	forklifts = fleet
	cell_length_m = cell_m


## Final KPIs. Times in minutes, distance in metres.
func results(still_staged: int) -> Dictionary:
	var travel_m := cells_travelled * cell_length_m
	var rate := 100.0 * loaded / unloaded if unloaded else 0.0
	var hours := shift_seconds / 3600.0
	return {
		"pallets_unloaded": unloaded,
		"pallets_loaded": loaded,
		"pallets_missed": missed,
		"pallets_still_staged": still_staged,
		"on_time_rate_pct": snappedf(rate, 0.01),
		"avg_dwell_min": snappedf(mean(dwell_times_s) / 60.0, 0.01),
		"p95_dwell_min": snappedf(percentile(dwell_times_s, 95) / 60.0, 0.01),
		"avg_yard_wait_min": snappedf(mean(yard_waits_s) / 60.0, 0.01),
		"forklift_utilisation_pct": snappedf(100.0 * forklift_busy_s / (forklifts * shift_seconds), 0.01),
		"travel_m": snappedf(travel_m, 0.1),
		"throughput_per_h": snappedf(loaded / hours, 0.01),
		"score": snappedf(10 * loaded - 25 * missed - travel_penalty_per_m * travel_m + bonus, 0.1),
		"priority_loaded": priority_loaded,
		"spoiled": spoiled,
		"stolen": stolen,
	}


static func mean(values: Array[int]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0
	for v in values:
		total += v
	return float(total) / values.size()


## Nearest-rank percentile.
static func percentile(values: Array[int], pct: float) -> float:
	if values.is_empty():
		return 0.0
	var ordered := values.duplicate()
	ordered.sort()
	var rank := maxi(1, ceili(ordered.size() * pct / 100.0))
	return float(ordered[rank - 1])
