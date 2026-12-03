class_name FurnitureInstance
extends RefCounted
## 家具实例仅持有身份与可变空间状态。
var instance_id: StringName
var type_id: StringName
var anchor_cell: Vector2i
var rotation_deg: int

func _init(id: StringName = &"", type: StringName = &"", anchor: Vector2i = Vector2i.ZERO, rotation: int = 0) -> void:
	instance_id = id
	type_id = type
	anchor_cell = anchor
	rotation_deg = rotation

func rotated_offset(offset: Vector2i) -> Vector2i:
	var result := offset
	for i in range(posmod(rotation_deg, 360) / 90):
		result = Vector2i(-result.y, result.x)
	return result

func occupied_cells(definition: FurnitureDef) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for offset in definition.footprint:
		cells.append(anchor_cell + rotated_offset(offset))
	return cells

func slot_cell(slot: InteractionSlotDef) -> Vector2i:
	return anchor_cell + rotated_offset(slot.offset)
