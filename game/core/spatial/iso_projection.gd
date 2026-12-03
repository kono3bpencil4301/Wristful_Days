class_name IsoProjection
extends RefCounted
## 二轴测坐标适配器：坐标均在地图局部空间，镜头变换由视图处理。

var tile_size: Vector2
var origin: Vector2

func _init(size: Vector2 = Vector2(64, 32), screen_origin: Vector2 = Vector2.ZERO) -> void:
	assert(size.x > 0 and size.y > 0)
	tile_size = size
	origin = screen_origin

func grid_to_local(point: Vector2) -> Vector2:
	return origin + Vector2((point.x - point.y) * tile_size.x / 2.0, (point.x + point.y) * tile_size.y / 2.0)

func local_to_grid(point: Vector2) -> Vector2:
	var p := point - origin
	return Vector2(p.x / tile_size.x + p.y / tile_size.y, p.y / tile_size.y - p.x / tile_size.x)

func cell_center(cell: Vector2i) -> Vector2:
	return grid_to_local(Vector2(cell) + Vector2(0.5, 0.5))

func pick_cell(local_point: Vector2) -> Vector2i:
	var p := local_to_grid(local_point)
	return Vector2i(floori(p.x), floori(p.y))

func cell_corners(cell: Vector2i) -> PackedVector2Array:
	var p := Vector2(cell)
	return PackedVector2Array([grid_to_local(p), grid_to_local(p + Vector2.RIGHT), grid_to_local(p + Vector2.ONE), grid_to_local(p + Vector2.DOWN)])
