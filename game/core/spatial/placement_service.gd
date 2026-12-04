class_name PlacementService
extends RefCounted
## 家具装修事务：在副本网格校验，提交时重新校验，成功才改变布局版本。
signal layout_changed(revision: int)
var apartment: ApartmentState
var reservations: ResourceReservations
var _undo_history: Array[Dictionary] = []

func _init(state: ApartmentState, resource_table: ResourceReservations = null) -> void:
	apartment = state
	reservations = resource_table

func preview_place(type_id: StringName, anchor: Vector2i, rotation: int) -> Dictionary:
	return _validate(FurnitureInstance.new(&"__preview__", type_id, anchor, rotation), &"")

func preview_move(instance_id: StringName, anchor: Vector2i, rotation: int) -> Dictionary:
	if not apartment.furniture.has(instance_id): return _result(false, &"unknown_instance", [])
	var old: FurnitureInstance = apartment.furniture[instance_id]
	if _busy(instance_id): return _result(false, &"resource_busy", [])
	return _validate(FurnitureInstance.new(instance_id, old.type_id, anchor, rotation), instance_id)

func apply(command: Dictionary) -> Dictionary:
	if command.has("layout_revision") and command["layout_revision"] != apartment.grid.revision:
		return _result(false, &"stale_revision", [])
	var operation: StringName = command.get("operation", &"")
	var id: StringName = command.get("instance_id", &"")
	if id == &"": return _result(false, &"invalid_id", [])
	var result: Dictionary
	var candidate: FurnitureInstance
	match operation:
		&"place":
			if apartment.furniture.has(id) or apartment.used_furniture_ids.has(id): return _result(false, &"duplicate_id", [])
			candidate = FurnitureInstance.new(id, command.get("type_id", &""), command.get("anchor", Vector2i.ZERO), command.get("rotation", 0))
			result = _validate(candidate, &"")
		&"move":
			if not apartment.furniture.has(id): return _result(false, &"unknown_instance", [])
			if _busy(id): return _result(false, &"resource_busy", [])
			var old: FurnitureInstance = apartment.furniture[id]
			candidate = FurnitureInstance.new(id, old.type_id, command.get("anchor", old.anchor_cell), command.get("rotation", old.rotation_deg))
			result = _validate(candidate, id)
		&"remove":
			if not apartment.furniture.has(id): return _result(false, &"unknown_instance", [])
			if _busy(id): return _result(false, &"resource_busy", [])
			result = _validate(null, id)
		_:
			return _result(false, &"invalid_command", [])
	if not result.ok: return result
	var previous: FurnitureInstance = apartment.furniture.get(id)
	if operation != &"place":
		apartment.grid.clear_owner(id)
		apartment.furniture.erase(id)
	if candidate != null:
		var definition: FurnitureDef = apartment.definitions[candidate.type_id]
		apartment.furniture[id] = candidate
		apartment.used_furniture_ids[id] = true
		apartment.grid.set_occupancy(candidate.occupied_cells(definition), id, definition.blocks_walk)
	apartment.grid.revision += 1
	_undo_history.append({"id": id, "operation": operation, "previous": previous})
	layout_changed.emit(apartment.grid.revision)
	result.layout_revision = apartment.grid.revision
	return result

# 撤销仍须通过当前布局与占用校验，失败不改变历史或布局。
func undo() -> Dictionary:
	if _undo_history.is_empty(): return _result(false, &"nothing_to_undo", [])
	var entry: Dictionary = _undo_history.back()
	var id: StringName = entry.id
	if _busy(id): return _result(false, &"resource_busy", [])
	var previous: FurnitureInstance = entry.previous
	var ignored: StringName = id if apartment.furniture.has(id) else &""
	var result := _validate(previous, ignored)
	if not result.ok: return result
	if ignored != &"":
		apartment.grid.clear_owner(id)
		apartment.furniture.erase(id)
	if previous != null:
		var definition: FurnitureDef = apartment.definitions[previous.type_id]
		apartment.furniture[id] = previous
		apartment.grid.set_occupancy(previous.occupied_cells(definition), id, definition.blocks_walk)
	_undo_history.pop_back()
	apartment.grid.revision += 1
	result.layout_revision = apartment.grid.revision
	layout_changed.emit(apartment.grid.revision)
	return result

func _busy(id: StringName) -> bool:
	if reservations == null: return false
	# ID 可包含命名空间分隔符；前缀匹配会把另一件家具的锁误认为本件。
	if reservations.is_reserved(ResourceReservations.furniture_device_id(id)):
		return true
	if not apartment.furniture.has(id):
		return false
	var item: FurnitureInstance = apartment.furniture[id]
	if not apartment.definitions.has(item.type_id):
		return false
	var definition: FurnitureDef = apartment.definitions[item.type_id]
	for slot: InteractionSlotDef in definition.slots:
		if slot != null and reservations.is_reserved(ResourceReservations.furniture_slot_id(id, slot.slot_id)):
			return true
	return false

func _validate(candidate: FurnitureInstance, ignored_id: StringName) -> Dictionary:
	var grid := apartment.grid.copy_grid()
	if ignored_id != &"": grid.clear_owner(ignored_id)
	var cells: Array[Vector2i] = []
	if candidate != null:
		if not apartment.definitions.has(candidate.type_id): return _result(false, &"unknown_type", cells)
		var definition: FurnitureDef = apartment.definitions[candidate.type_id]
		if not definition.allowed_rotations.has(candidate.rotation_deg) or candidate.rotation_deg not in [0, 90, 180, 270]:
			return _result(false, &"invalid_rotation", cells)
		cells = candidate.occupied_cells(definition)
		if cells.is_empty(): return _result(false, &"empty_footprint", cells)
		var seen := {}
		for cell in cells:
			if seen.has(cell): return _result(false, &"duplicate_cell", cells)
			seen[cell] = true
			if not grid.is_floor(cell) or grid.is_wall(cell): return _result(false, &"out_of_bounds", cells)
			if cell == apartment.entrance or grid.get_owner(cell) != &"": return _result(false, &"overlap", cells)
			for actor in apartment.actors.values():
				var actor_cell: Vector2i = actor if actor is Vector2i else actor.cell
				if cell == actor_cell: return _result(false, &"actor_present", cells)
		grid.set_occupancy(cells, candidate.instance_id, definition.blocks_walk)
	# 预览使用临时 ID：不得以该 ID 为键覆盖同名真实家具。
	var pieces: Array[FurnitureInstance] = []
	for id in apartment.furniture:
		if id != ignored_id:
			pieces.append(apartment.furniture[id])
	if candidate != null:
		pieces.append(candidate)
	var targets: Array[Vector2i] = []
	var capabilities := {}
	for instance: FurnitureInstance in pieces:
		var definition: FurnitureDef = apartment.definitions[instance.type_id]
		var ids := {}
		var positions := {}
		for slot in definition.slots:
			if slot == null or slot.slot_id == &"" or ids.has(slot.slot_id): return _result(false, &"invalid_slot", cells)
			ids[slot.slot_id] = true
			var pos := instance.slot_cell(slot)
			if positions.has(pos) or not grid.is_walkable(pos): return _result(false, &"blocked_slot", cells)
			positions[pos] = true
			targets.append(pos)
			for capability in slot.capabilities: capabilities[capability] = true
	for required in apartment.required_capabilities:
		if not capabilities.has(required): return _result(false, &"required_capability_missing", cells)
	for actor in apartment.actors.values():
		var actor_cell: Vector2i = actor if actor is Vector2i else actor.cell
		targets.append(actor_cell)
	var finder := GridPathfinder.new()
	if not grid.is_walkable(apartment.entrance): return _result(false, &"unreachable", cells)
	for target in targets:
		if not finder.find_path(grid, apartment.entrance, target).ok: return _result(false, &"unreachable", cells)
	return _result(true, &"", cells)

func _result(ok: bool, reason: StringName, cells: Array) -> Dictionary:
	return {"ok": ok, "reason": reason, "cells": cells.duplicate(), "layout_revision": apartment.grid.revision}
