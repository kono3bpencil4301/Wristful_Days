class_name InteractionResolver
extends RefCounted
## 枚举交互槽和可达路径；单次行动内所有参与者的槽位互不相同。
## 小规模家具时枚举复杂度为 O(S^P * pathfinding)，P 为参与者数。
const Pathfinder = preload("res://core/spatial/pathfinder.gd")
var _pathfinder = Pathfinder.new()

func plan(actor_ids: Array[StringName], action_def, apartment, reservations) -> Dictionary:
	var candidates: Array = []
	var ids: Array = apartment.furniture.keys()
	ids.sort()
	for id in ids:
		var item = apartment.furniture[id]
		if not apartment.definitions.has(item.type_id):
			continue
		var definition = apartment.definitions[item.type_id]
		for slot in definition.slots:
			if not slot.capabilities.has(action_def.required_capability):
				continue
			var resource: StringName = ResourceReservations.furniture_slot_id(id, slot.slot_id)
			if reservations.is_reserved(resource):
				continue
			var device: StringName = ResourceReservations.furniture_device_id(id) if definition.exclusive_device else &""
			if device != &"" and reservations.is_reserved(device): continue
			candidates.append({"furniture": id, "slot": slot.slot_id, "cell": item.slot_cell(slot), "resource": resource, "device": device})
	candidates.sort_custom(func(a, b): return str(a.resource) < str(b.resource))
	var choices: Array = []
	_search(actor_ids, apartment, candidates, 0, [], choices)
	if choices.is_empty():
		return {"ok": false, "reason": &"no_reachable_slot"}
	choices.sort_custom(func(a, b):
		if a.same != b.same: return a.same > b.same
		if a.cost != b.cost: return a.cost < b.cost
		return a.key < b.key)
	var best: Dictionary = choices[0]
	best["ok"] = true
	best["layout_revision"] = apartment.grid.get_revision()
	return best

func _search(actor_ids: Array[StringName], apartment, candidates: Array, index: int, selected: Array, choices: Array) -> void:
	if index == actor_ids.size():
		var total: int = 0
		var same: bool = true
		var key: String = ""
		for choice in selected:
			total += choice.cost
			key += str(choice.resource) + ";"
			if choice.furniture != selected[0].furniture: same = false
		choices.append({"assignments": selected.duplicate(true), "cost": total, "same": same, "key": key})
		return
	var actor_id: StringName = actor_ids[index]
	if not apartment.actors.has(actor_id): return
	for candidate in candidates:
		var duplicate: bool = false
		for previous in selected:
			if previous.resource == candidate.resource or previous.cell == candidate.cell: duplicate = true
		if duplicate: continue
		var route: Dictionary = _pathfinder.find_path(apartment.grid, apartment.actors[actor_id].cell, candidate.cell)
		if not route.ok: continue
		var choice: Dictionary = candidate.duplicate()
		choice["actor_id"] = actor_id
		choice["path"] = route.cells
		choice["cost"] = route.cost
		selected.append(choice)
		_search(actor_ids, apartment, candidates, index + 1, selected, choices)
		selected.pop_back()
