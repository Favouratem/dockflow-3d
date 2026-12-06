class_name DoorStrategies
extends RefCounted
## Door assignment: which waiting truck docks at which free inbound door
## (dockflow/strategies/door_assignment.py). The cost of docking truck t at door d is the
## forklift travel its pallets will cause: sum over routes r of n(t, r) * dist(d, door of r).
## A strategy returns pairs [truck, door]; each truck and door appears at most once.

const NAMES := ["fcfs", "greedy", "hungarian"]
const TITLES := {"fcfs": "First come, first served", "greedy": "Greedy", "hungarian": "Hungarian"}


static func make(strategy_name: String) -> Strategy:
	match strategy_name:
		"fcfs":
			return Fcfs.new()
		"greedy":
			return Greedy.new()
		"hungarian":
			return Hungarian.new()
	push_error("unknown door strategy " + strategy_name)
	return null


class Strategy:
	extends RefCounted
	var name := "abstract"

	func assign(_waiting: Array, _free_doors: Array, _ctx: Object) -> Array:
		return []


## Baseline: the first truck in the queue gets the first free door.
class Fcfs:
	extends Strategy
	func _init() -> void:
		name = "fcfs"

	func assign(waiting: Array, free_doors: Array, _ctx: Object) -> Array:
		var pairs := []
		for i in mini(waiting.size(), free_doors.size()):
			pairs.append([waiting[i], free_doors[i]])
		return pairs


## In queue order, each truck takes the free door with the lowest cost.
class Greedy:
	extends Strategy
	func _init() -> void:
		name = "greedy"

	func assign(waiting: Array, free_doors: Array, ctx: Object) -> Array:
		var remaining := free_doors.duplicate()
		var pairs := []
		for truck in waiting:
			if remaining.is_empty():
				break
			var best: Object = null
			var best_cost := INF
			for door in remaining:
				var cost: float = ctx.door_cost(truck, door)
				if best == null or cost < best_cost or (cost == best_cost and door.id < best.id):
					best = door
					best_cost = cost
			remaining.erase(best)
			pairs.append([truck, best])
		return pairs


## Matches all waiting trucks and free doors at once with minimal total cost. Trucks that have
## waited longer than starvation_s get a bonus growing with the extra wait, so an expensive
## truck cannot be skipped forever.
class Hungarian:
	extends Strategy
	var starvation_s: int
	var bonus_per_s: float

	func _init(starvation := 1800, bonus := 1.0) -> void:
		name = "hungarian"
		starvation_s = starvation
		bonus_per_s = bonus

	func assign(waiting: Array, free_doors: Array, ctx: Object) -> Array:
		if waiting.is_empty() or free_doors.is_empty():
			return []
		var cost := []
		for t in waiting:
			var row := []
			for d in free_doors:
				row.append(ctx.door_cost(t, d) - _bonus(t, ctx.now))
			cost.append(row)
		var pairs := []
		for p: Vector2i in DoorStrategies.hungarian(cost):
			pairs.append([waiting[p.x], free_doors[p.y]])
		return pairs

	func _bonus(truck: Object, now: int) -> float:
		var overdue: int = now - truck.arrival_s - starvation_s
		return bonus_per_s * overdue if overdue > 0 else 0.0


## Minimum-cost assignment of rows to columns (rectangular allowed): Kuhn-Munkres with
## potentials, O(n^2 m). Returns Vector2i(row, column) pairs, min(rows, columns) of them, by row.
static func hungarian(cost: Array) -> Array[Vector2i]:
	var pairs: Array[Vector2i] = []
	if cost.is_empty() or cost[0].is_empty():
		return pairs
	var transposed: bool = cost.size() > cost[0].size()
	var a := cost
	if transposed:
		a = []
		for j in cost[0].size():
			var col := []
			for i in cost.size():
				col.append(cost[i][j])
			a.append(col)
	var n := a.size()
	var m: int = a[0].size()
	var u := PackedFloat64Array()
	u.resize(n + 1)
	var v := PackedFloat64Array()
	v.resize(m + 1)
	var owner := PackedInt32Array()
	owner.resize(m + 1)
	var way := PackedInt32Array()
	way.resize(m + 1)
	for i in range(1, n + 1):
		owner[0] = i
		var j0 := 0
		var min_v := PackedFloat64Array()
		min_v.resize(m + 1)
		min_v.fill(INF)
		var used := []
		used.resize(m + 1)
		used.fill(false)
		while true:
			used[j0] = true
			var i0 := owner[j0]
			var delta := INF
			var j1 := 0
			for j in range(1, m + 1):
				if used[j]:
					continue
				var reduced: float = a[i0 - 1][j - 1] - u[i0] - v[j]
				if reduced < min_v[j]:
					min_v[j] = reduced
					way[j] = j0
				if min_v[j] < delta:
					delta = min_v[j]
					j1 = j
			for j in m + 1:
				if used[j]:
					u[owner[j]] += delta
					v[j] -= delta
				else:
					min_v[j] -= delta
			j0 = j1
			if owner[j0] == 0:
				break
		while j0 != 0:
			var j1 := way[j0]
			owner[j0] = owner[j1]
			j0 = j1
	for j in range(1, m + 1):
		if owner[j] != 0:
			pairs.append(Vector2i(owner[j] - 1, j - 1) if not transposed else Vector2i(j - 1, owner[j] - 1))
	pairs.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.x < q.x)
	return pairs


## Optimal total cost by trying every matching: the reference for tests, small inputs only.
static func brute_force(cost: Array) -> float:
	var n := cost.size()
	var m: int = cost[0].size()
	if n > m:
		var t := []
		for j in m:
			var col := []
			for i in n:
				col.append(cost[i][j])
			t.append(col)
		return brute_force(t)
	return _best(cost, 0, [], INF)


static func _best(cost: Array, row: int, taken: Array, best: float) -> float:
	if row == cost.size():
		var total := 0.0
		for i in taken.size():
			total += cost[i][taken[i]]
		return minf(best, total)
	for col in cost[0].size():
		if not taken.has(col):
			best = _best(cost, row + 1, taken + [col], best)
	return best
