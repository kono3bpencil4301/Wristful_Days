class_name InteractionSlotDef
extends Resource
## 家具类型的交互位定义；offset 与朝向绕实例锚点旋转。
@export var slot_id: StringName
@export var offset: Vector2i
@export var facing: int = 0
@export var capabilities: Array[StringName] = []
