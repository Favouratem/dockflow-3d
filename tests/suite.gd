extends RefCounted
## Shared helpers for the test suites; run_tests.gd sets runner.

var runner: Object


func check(condition: bool, message := "") -> void:
	runner.call("check", condition, message)


## Steps the simulation until condition() holds; a failure if it never does.
func run_until(sim: Simulation, condition: Callable, limit := 20000) -> bool:
	for i in limit:
		if condition.call():
			return true
		sim.step()
	check(false, "condition never met")
	return false


func events(sim: Simulation, name: String) -> Array[Dictionary]:
	return sim.events.filter(func(e: Dictionary) -> bool: return e.event == name)


func first(items: Array, condition: Callable) -> Variant:
	for item in items:
		if condition.call(item):
			return item
	return null


func conserved(r: Dictionary) -> bool:
	return r.pallets_unloaded == r.pallets_loaded + r.pallets_missed + r.pallets_still_staged


## A DecisionContext with hand-set costs and Manhattan distances (the 2D tests' FakeContext).
class FakeContext:
	extends RefCounted
	var now := 0
	var handling_time_s := 0
	var costs := {}  ## Vector2i(truck id, door id) -> cost
	var cells := {}  ## pallet id -> cell
	var drops := {}  ## route -> cell

	func distance(a: Vector2i, b: Vector2i) -> int:
		return absi(a.x - b.x) + absi(a.y - b.y)

	func cell_of(pallet: Pallet) -> Vector2i:
		return cells[pallet.id]

	func drop_cell(route: int) -> Vector2i:
		return drops[route]

	func door_cost(truck: Object, door: Object) -> float:
		return costs[Vector2i(truck.id, door.id)]
