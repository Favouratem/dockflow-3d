class_name StagingArea
extends RefCounted
## A limited number of floor slots holding unloaded pallets (dockflow/core/layout.py).

var cells: Array[Vector2i] = []
var _slots: Array = []  ## Pallet or null per cell

var capacity: int:
	get:
		return _slots.size()

var has_space: bool:
	get:
		return _slots.has(null)


func _init(slot_cells: Array[Vector2i]) -> void:
	cells = slot_cells.duplicate()
	_slots.resize(cells.size())


func size() -> int:
	return _slots.size() - _slots.count(null)


## Puts a pallet in a free slot and returns its cell, or (-1, -1) when full. With near (a
## Vector2i, the inbound door), the free slot closest to it is used; otherwise the first free one.
func add(pallet: Pallet, now_s: int, near: Variant = null) -> Vector2i:
	var index := -1
	var best := 0
	for i in _slots.size():
		if _slots[i] != null:
			continue
		if near == null:
			index = i
			break
		var d: int = absi(cells[i].x - near.x) + absi(cells[i].y - near.y)
		if index < 0 or d < best:
			index = i
			best = d
	if index < 0:
		push_error("staging area is full (%d slots)" % capacity)
		return Vector2i(-1, -1)
	_slots[index] = pallet
	pallet.status = Pallet.Status.STAGED
	pallet.staged_since_s = now_s
	return cells[index]


func remove(pallet: Pallet) -> bool:
	var index := _slots.find(pallet)
	if index < 0:
		return false
	_slots[index] = null
	return true


func cell_of(pallet: Pallet) -> Vector2i:
	var index := _slots.find(pallet)
	return cells[index] if index >= 0 else Vector2i(-1, -1)


## The slot index of a staged pallet, -1 if it is not staged.
func slot_of(pallet: Pallet) -> int:
	return _slots.find(pallet)


func pallet_at(slot: int) -> Pallet:
	return _slots[slot]


func pallets() -> Array[Pallet]:
	var out: Array[Pallet] = []
	for p in _slots:
		if p != null:
			out.append(p)
	return out


func by_route(route: int) -> Array[Pallet]:
	return pallets().filter(func(p: Pallet) -> bool: return p.route == route)


func unclaimed() -> Array[Pallet]:
	return pallets().filter(func(p: Pallet) -> bool: return p.claimed_by < 0)
