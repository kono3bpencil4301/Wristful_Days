extends Node2D
## 以配置中的旋转占地为准，逐格实例化几何占位模板。
## 原点为锚点格中心；朝向标记沿投影后的逻辑 x 方向旋转。
const TileTemplate = preload("res://scenes/apartment/furniture_tile_view.tscn")
@export var instance_id: StringName
@onready var tiles_root: Node2D = $Tiles
@onready var facing: Polygon2D = $Facing
var _tiles: Dictionary = {}

func set_projected_position(value: Vector2) -> void:
	position = value

func configure(instance, definition, projection) -> void:
	var cells: Array[Vector2i] = instance.occupied_cells(definition)
	var offsets: Array[Vector2i] = []
	for cell: Vector2i in cells:
		offsets.append(cell - instance.anchor_cell)
	for offset: Vector2i in _tiles.keys():
		if not offsets.has(offset):
			_tiles[offset].queue_free()
			_tiles.erase(offset)
	for offset: Vector2i in offsets:
		if not _tiles.has(offset):
			var tile: Node2D = TileTemplate.instantiate()
			tiles_root.add_child(tile)
			_tiles[offset] = tile
		_tiles[offset].position = projection.grid_to_local(Vector2(offset)) - projection.grid_to_local(Vector2.ZERO)
		_tiles[offset].scale = projection.tile_size / Vector2(64.0, 32.0)
		# 相邻占地格共用边，隐藏内部侧面以避免家具被画成分离的小块。
		_tiles[offset].get_node("FrontAnchor/Front/LeftFace").visible = not offsets.has(offset + Vector2i.DOWN)
		_tiles[offset].get_node("FrontAnchor/Front/RightFace").visible = not offsets.has(offset + Vector2i.RIGHT)
	var direction: Vector2i = instance.rotated_offset(Vector2i.RIGHT)
	var visual_direction: Vector2 = projection.grid_to_local(Vector2(direction)) - projection.grid_to_local(Vector2.ZERO)
	facing.rotation = visual_direction.angle()

func get_visual_offsets() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in _tiles:
		result.append(offset)
	return result
