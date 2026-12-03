class_name ResourceReservations
extends RefCounted

var _owners: Dictionary[StringName, int] = {}


func can_reserve(ids: Array[StringName], instance_id: int) -> bool:
	if instance_id <= 0:
		return false
	var requested: Dictionary = {}
	for resource_id: StringName in ids:
		if resource_id == &"" or requested.has(resource_id):
			return false
		requested[resource_id] = true
		if _owners.has(resource_id) and _owners[resource_id] != instance_id:
			return false
	return true


func try_reserve(ids: Array[StringName], instance_id: int) -> bool:
	if not can_reserve(ids, instance_id):
		return false
	for resource_id: StringName in ids:
		_owners[resource_id] = instance_id
	return true


func release_owned_by(instance_id: int) -> void:
	var released: Array[StringName] = []
	for resource_id: StringName in _owners:
		if _owners[resource_id] == instance_id:
			released.append(resource_id)
	for resource_id: StringName in released:
		_owners.erase(resource_id)


func is_reserved(resource_id: StringName) -> bool:
	return _owners.has(resource_id)


func get_owner(resource_id: StringName) -> int:
	return _owners.get(resource_id, 0)


func snapshot() -> Dictionary:
	return _owners.duplicate()
