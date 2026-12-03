class_name ApartmentState
extends RefCounted
## 公寓数据：网格、实例与角色逻辑位置，不引用视图节点。
var apartment_id: StringName = &"prototype"
var grid: GridModel
var entrance: Vector2i
var furniture: Dictionary = {}
# 已使用的实例 ID 保留到本局结束，删除后不复用。
var used_furniture_ids: Dictionary = {}
var definitions: Dictionary = {}
var actors: Dictionary = {}
var required_capabilities: Array[StringName] = []

func _init(model: GridModel = null, entrance_cell: Vector2i = Vector2i.ZERO) -> void:
	grid = model if model != null else GridModel.new()
	entrance = entrance_cell

func get_layout_revision() -> int:
	return grid.get_revision()

func snapshot() -> Dictionary:
	var pieces := {}
	for id: StringName in furniture:
		var item: FurnitureInstance = furniture[id]
		pieces[id] = {"type_id": item.type_id, "anchor_cell": item.anchor_cell, "rotation_deg": item.rotation_deg}
	var actor_snapshots := {}
	for id in actors:
		var actor = actors[id]
		actor_snapshots[id] = actor if actor is Vector2i else actor.snapshot()
	return {"apartment_id": apartment_id, "entrance": entrance, "grid": grid.snapshot(), "furniture": pieces, "actors": actor_snapshots, "used_furniture_ids": used_furniture_ids.duplicate(), "layout_revision": grid.revision}
