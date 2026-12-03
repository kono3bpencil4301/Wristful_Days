class_name FurnitureDef
extends Resource
## 共享只读家具类型配置；实例位置不会写入此资源。
@export var type_id: StringName
@export var footprint: Array[Vector2i] = []
@export var blocks_walk: bool = true
# 设备资源独占，床等双人家具保持关闭。
@export var exclusive_device: bool = false
@export var allowed_rotations: Array[int] = [0, 90, 180, 270]
@export var slots: Array[InteractionSlotDef] = []
