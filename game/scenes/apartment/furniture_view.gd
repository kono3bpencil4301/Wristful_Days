extends Node2D
## 家具视觉模板的原点是排序锚点，资源状态由逻辑层管理。
@export var instance_id: StringName

func set_projected_position(value: Vector2) -> void:
	position = value
