class_name Pathfinder
extends RefCounted
## Grid path-finding for forklifts (dockflow/pathfinding.py): shortest 4-connected paths with
## a Manhattan heuristic, by Godot's AStarGrid2D, plus a breadth-first reference for the tests.
## Paths include the start and the goal cells.

var _grid := AStarGrid2D.new()
var _cache := {}  ## Vector4i(start, goal) -> Array[Vector2i]


func _init(walkable: Array) -> void:
	var h := walkable.size()
	var w: int = walkable[0].size() if h else 0
	_grid.region = Rect2i(0, 0, w, h)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_grid.update()
	for y in h:
		for x in w:
			if not walkable[y][x]:
				_grid.set_point_solid(Vector2i(x, y))


## Cached shortest path, start and goal included; empty when there is none.
func path(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var key := Vector4i(start.x, start.y, goal.x, goal.y)
	if not _cache.has(key):
		var found: Array[Vector2i] = []
		if _grid.is_in_boundsv(start) and _grid.is_in_boundsv(goal) \
				and not _grid.is_point_solid(start) and not _grid.is_point_solid(goal):
			found = _grid.get_id_path(start, goal)
		_cache[key] = found
	var copy: Array[Vector2i] = _cache[key].duplicate()
	return copy


## Cells from start to goal, -1 when unreachable.
func distance(start: Vector2i, goal: Vector2i) -> int:
	return path(start, goal).size() - 1


## Breadth-first reference: a shortest path, or empty.
static func bfs(walkable: Array, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not (_open(walkable, start) and _open(walkable, goal)):
		return out
	var came_from := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var current := queue[head]
		head += 1
		if current == goal:
			var cell := goal
			while cell != start:
				out.append(cell)
				cell = came_from[cell]
			out.append(start)
			out.reverse()
			return out
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt := current + step
			if _open(walkable, nxt) and not came_from.has(nxt):
				came_from[nxt] = current
				queue.append(nxt)
	return out


static func _open(walkable: Array, cell: Vector2i) -> bool:
	return cell.y >= 0 and cell.y < walkable.size() and cell.x >= 0 and cell.x < walkable[0].size() and walkable[cell.y][cell.x]
