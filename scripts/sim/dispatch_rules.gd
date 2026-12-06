class_name DispatchRules
extends RefCounted
## Forklift dispatching rules: which staged pallet an idle forklift collects next
## (dockflow/strategies/dispatch.py). The context (the Simulation, or a fake in tests) offers
## now, handling_time_s, distance(a, b), cell_of(pallet) and drop_cell(route).

const NAMES := ["fifo", "edd", "nearest", "weighted"]
const TITLES := {"fifo": "FIFO", "edd": "Earliest due date", "nearest": "Nearest pallet", "weighted": "Weighted score"}


static func make(rule_name: String) -> Rule:
	match rule_name:
		"fifo":
			return Fifo.new()
		"edd":
			return Edd.new()
		"nearest":
			return Nearest.new()
		"weighted":
			return Weighted.new()
	push_error("unknown dispatch rule " + rule_name)
	return null


class Rule:
	extends RefCounted
	var name := "abstract"

	## The chosen unclaimed pallet, or null when there is nothing to do.
	func select(forklift: Forklift, candidates: Array[Pallet], ctx: Object) -> Pallet:
		var available: Array[Pallet] = candidates.filter(func(p: Pallet) -> bool: return p.claimed_by < 0)
		return choose(forklift, available, ctx) if not available.is_empty() else null

	## Chooses among unclaimed pallets (never empty).
	func choose(_forklift: Forklift, _available: Array[Pallet], _ctx: Object) -> Pallet:
		return null

	## The pallet with the smallest key; keys are arrays compared element by element.
	static func lowest(pallets: Array[Pallet], key: Callable) -> Pallet:
		var best: Pallet = null
		var best_key: Array = []
		for p in pallets:
			var k: Array = key.call(p)
			if best == null or less(k, best_key):
				best = p
				best_key = k
		return best

	static func less(a: Array, b: Array) -> bool:
		for i in a.size():
			if a[i] != b[i]:
				return a[i] < b[i]
		return false


## Baseline: the pallet that has waited longest in staging.
class Fifo:
	extends Rule
	func _init() -> void:
		name = "fifo"

	func choose(_forklift: Forklift, available: Array[Pallet], _ctx: Object) -> Pallet:
		return lowest(available, func(p: Pallet) -> Array: return [p.staged_since_s, p.id])


## The pallet whose outbound truck departs soonest.
class Edd:
	extends Rule
	func _init() -> void:
		name = "edd"

	func choose(_forklift: Forklift, available: Array[Pallet], _ctx: Object) -> Pallet:
		return lowest(available, func(p: Pallet) -> Array: return [p.due_s, p.staged_since_s, p.id])


## The pallet with the shortest path from the forklift.
class Nearest:
	extends Rule
	func _init() -> void:
		name = "nearest"

	func choose(forklift: Forklift, available: Array[Pallet], ctx: Object) -> Pallet:
		return lowest(available, func(p: Pallet) -> Array: return [ctx.distance(forklift.position, ctx.cell_of(p)), p.id])


## Lowest w_slack * slack + w_travel * travel; pallets that cannot make it are skipped.
## travel = cells to the pallet + cells from it to its outbound door;
## slack = seconds left before departure after that trip and both handling times.
class Weighted:
	extends Rule
	var w_slack: float
	var w_travel: float

	func _init(slack_weight := 1.0, travel_weight := 5.0) -> void:
		name = "weighted"
		w_slack = slack_weight
		w_travel = travel_weight

	func choose(forklift: Forklift, available: Array[Pallet], ctx: Object) -> Pallet:
		var chosen: Pallet = null
		var best: Array = []
		for pallet in available:
			var cell: Vector2i = ctx.cell_of(pallet)
			var travel: int = ctx.distance(forklift.position, cell) + ctx.distance(cell, ctx.drop_cell(pallet.route))
			var slack: int = pallet.due_s - ctx.now - travel - 2 * ctx.handling_time_s
			if slack < 0:
				continue
			var key := [w_slack * slack + w_travel * travel, pallet.id]
			if chosen == null or less(key, best):
				best = key
				chosen = pallet
		return chosen
