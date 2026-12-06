extends "res://tests/suite.gd"
## dockflow tests/test_strategies.py.


func _trucks(n: int, arrival := 0) -> Array:
	var out := []
	for i in n:
		var load: Array[Pallet] = [Pallet.new(i, 0)]
		out.append(InboundTruck.new(i, arrival, load))
	return out


func _doors(n: int) -> Array:
	var out := []
	for i in n:
		out.append(DockDoor.new(i, true, Vector2i(i, 0)))
	return out


func _ctx(matrix := []) -> FakeContext:
	var ctx := FakeContext.new()
	for i in matrix.size():
		for j in matrix[i].size():
			ctx.costs[Vector2i(i, j)] = float(matrix[i][j])
	return ctx


func _total(pairs: Array, ctx: FakeContext) -> float:
	var total := 0.0
	for p in pairs:
		total += ctx.door_cost(p[0], p[1])
	return total


func _random_matrix(rng: RandomNumberGenerator, rows: int, cols: int, top: int) -> Array:
	var m := []
	for i in rows:
		var row := []
		for j in cols:
			row.append(rng.randi_range(0, top))
		m.append(row)
	return m


func test_fcfs_pairs_queue_order_with_free_doors() -> void:
	var pairs := DoorStrategies.Fcfs.new().assign(_trucks(3), _doors(2), _ctx())
	check(pairs.map(func(p: Array) -> Vector2i: return Vector2i(p[0].id, p[1].id)) == [Vector2i(0, 0), Vector2i(1, 1)])


func test_greedy_vs_hungarian_on_the_textbook_example() -> void:
	# Truck 0 barely cares which door it gets; truck 1 cares a lot.
	var ctx := _ctx([[10, 12], [11, 30]])
	check(_total(DoorStrategies.Greedy.new().assign(_trucks(2), _doors(2), ctx), ctx) == 40)
	check(_total(DoorStrategies.Hungarian.new().assign(_trucks(2), _doors(2), ctx), ctx) == 23)


func test_hungarian_equals_brute_force_on_random_matrices() -> void:
	for shape: Vector2i in [Vector2i(5, 5), Vector2i(3, 5), Vector2i(5, 3), Vector2i(1, 4), Vector2i(4, 1)]:
		var rng := RandomNumberGenerator.new()
		rng.seed = shape.x + shape.y
		for i in 40:
			var m := _random_matrix(rng, shape.x, shape.y, 50)
			var pairs := DoorStrategies.hungarian(m)
			var rows := {}
			var cols := {}
			var total := 0.0
			for p in pairs:
				rows[p.x] = true
				cols[p.y] = true
				total += m[p.x][p.y]
			var n := mini(shape.x, shape.y)
			check(pairs.size() == n and rows.size() == n and cols.size() == n, str(shape))
			check(total == DoorStrategies.brute_force(m), "%s: %f vs %f" % [shape, total, DoorStrategies.brute_force(m)])


func test_own_hungarian_handles_floats_and_empty_input() -> void:
	check(DoorStrategies.hungarian([]).is_empty())
	var m := [[1.5, -2.0], [0.25, 3.0]]
	var total := 0.0
	for p in DoorStrategies.hungarian(m):
		total += m[p.x][p.y]
	check(total == DoorStrategies.brute_force(m))


func test_greedy_cost_never_below_hungarian() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 50:
		var ctx := _ctx(_random_matrix(rng, 5, 4, 40))
		var greedy := DoorStrategies.Greedy.new().assign(_trucks(5), _doors(4), ctx)
		var best := DoorStrategies.Hungarian.new().assign(_trucks(5), _doors(4), ctx)
		check(_total(greedy, ctx) >= _total(best, ctx))


func test_no_door_gets_two_trucks_and_no_door_left_idle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ctx := _ctx(_random_matrix(rng, 5, 3, 9))
	for name in DoorStrategies.NAMES:
		var pairs := DoorStrategies.make(name).assign(_trucks(5), _doors(3), ctx)
		var doors := {}
		var trucks := {}
		for p in pairs:
			doors[p[1].id] = true
			trucks[p[0].id] = true
		check(pairs.size() == 3 and doors.size() == 3 and trucks.size() == 3, name)


func test_hungarian_bonus_prevents_starvation() -> void:
	# Truck 0 is always more expensive, but has waited far past the threshold.
	var none: Array[Pallet] = []
	var trucks := [InboundTruck.new(0, 0, none), InboundTruck.new(1, 3000, none)]
	var ctx := _ctx([[100], [10]])
	ctx.now = 3600
	check(DoorStrategies.Hungarian.new(1800, 1.0).assign(trucks, _doors(1), ctx)[0][0].id == 0)
	ctx.now = 1000  # nobody starving yet: the cheapest truck wins
	trucks[1].arrival_s = 0
	check(DoorStrategies.Hungarian.new(1800).assign(trucks, _doors(1), ctx)[0][0].id == 1)


func test_hungarian_with_nothing_to_assign() -> void:
	check(DoorStrategies.Hungarian.new().assign([], _doors(2), _ctx()).is_empty())
	check(DoorStrategies.Hungarian.new().assign(_trucks(2), [], _ctx()).is_empty())


# ------------------------------------------------------------------ dispatch rules


func _staged(id: int, route := 0, staged := 0, due := 1000) -> Pallet:
	var p := Pallet.new(id, route)
	p.staged_since_s = staged
	p.due_s = due
	return p


func _pallets(list: Array) -> Array[Pallet]:
	var out: Array[Pallet] = []
	out.assign(list)
	return out


func test_fifo_picks_longest_waiting_and_skips_claimed() -> void:
	var old := _staged(1, 0, 10)
	var new := _staged(2, 0, 20)
	var claimed := _staged(3, 0, 0)
	claimed.claimed_by = 7
	check(DispatchRules.Fifo.new().select(Forklift.new(0, Vector2i.ZERO), _pallets([new, claimed, old]), _ctx()) == old)


func test_every_rule_returns_null_for_empty_or_all_claimed() -> void:
	var claimed := _staged(1)
	claimed.claimed_by = 0
	for name in DispatchRules.NAMES:
		var rule := DispatchRules.make(name)
		check(rule.select(Forklift.new(0, Vector2i.ZERO), _pallets([]), _ctx()) == null, name)
		check(rule.select(Forklift.new(0, Vector2i.ZERO), _pallets([claimed]), _ctx()) == null, name)


func test_edd_picks_earliest_deadline() -> void:
	var late := _staged(1, 0, 0, 900)
	var soon := _staged(2, 0, 50, 300)
	check(DispatchRules.Edd.new().select(Forklift.new(0, Vector2i.ZERO), _pallets([late, soon]), _ctx()) == soon)


func test_nearest_picks_shortest_distance() -> void:
	var far := _staged(1)
	var near := _staged(2)
	var ctx := _ctx()
	ctx.cells = {1: Vector2i(9, 9), 2: Vector2i(1, 1)}
	check(DispatchRules.Nearest.new().select(Forklift.new(0, Vector2i.ZERO), _pallets([far, near]), ctx) == near)


func test_weighted_skips_pallets_that_cannot_make_their_deadline() -> void:
	var doomed := _staged(1, 0, 0, 5)
	var feasible := _staged(2, 1, 0, 500)
	var ctx := _ctx()
	ctx.cells = {1: Vector2i(1, 0), 2: Vector2i(5, 0)}
	ctx.drops = {0: Vector2i(1, 10), 1: Vector2i(5, 10)}
	var rule := DispatchRules.Weighted.new()
	check(rule.select(Forklift.new(0, Vector2i.ZERO), _pallets([doomed, feasible]), ctx) == feasible)
	check(rule.select(Forklift.new(0, Vector2i.ZERO), _pallets([doomed]), ctx) == null)


func test_weighted_trades_slack_against_travel() -> void:
	var urgent_far := _staged(1, 0, 0, 200)
	var relaxed_near := _staged(2, 0, 0, 5000)
	var ctx := _ctx()
	ctx.cells = {1: Vector2i(20, 0), 2: Vector2i(1, 0)}
	ctx.drops = {0: Vector2i(0, 0)}
	var f := Forklift.new(0, Vector2i.ZERO)
	check(DispatchRules.Weighted.new(1, 0).select(f, _pallets([urgent_far, relaxed_near]), ctx) == urgent_far)
	check(DispatchRules.Weighted.new(0, 1).select(f, _pallets([urgent_far, relaxed_near]), ctx) == relaxed_near)
