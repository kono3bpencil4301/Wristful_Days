class_name ActorSpatialState
extends RefCounted
## 角色的逻辑位置和已提交的行走轨迹，与场景节点无关。

var actor_id: StringName
var cell: Vector2i
var facing: int = 0
var path: Array[Vector2i] = []
var path_index: int = 0
var path_layout_revision: int = 0
var target_cell: Vector2i
var last_trajectory: Array[Vector2i] = []

func _init(id: StringName = &"", initial_cell: Vector2i = Vector2i.ZERO) -> void:
	actor_id = id
	cell = initial_cell
	target_cell = initial_cell

func snapshot() -> Dictionary:
	return {"actor_id": actor_id, "cell": cell, "facing": facing, "path": path.duplicate(), "path_index": path_index, "target_cell": target_cell, "trajectory": last_trajectory.duplicate()}
