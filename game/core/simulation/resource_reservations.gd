class_name ResourceReservations
extends RefCounted

var _owners: Dictionary[StringName, int] = {}


# 同一资源表负责生成空间资源键；编码分隔符防止不同家具或槽位碰撞。
static func furniture_slot_id(furniture_id: StringName, slot_id: StringName) -> StringName:
	return StringName("furniture:%s:slot:%s" % [_encode_component(furniture_id), _encode_component(slot_id)])


static func furniture_device_id(furniture_id: StringName) -> StringName:
	return StringName("furniture:%s:device" % _encode_component(furniture_id))


static func _encode_component(value: StringName) -> String:
	return String(value).replace("%", "%25").replace(":", "%3A")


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
