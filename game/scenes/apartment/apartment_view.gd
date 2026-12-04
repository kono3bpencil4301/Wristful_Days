extends Node2D
## 地砖与调试标记只展示逻辑数据；鼠标坐标先转换为此节点局部坐标。
const IsoProjectionScript = preload("res://core/spatial/iso_projection.gd")
const Grid = preload("res://core/spatial/grid_model.gd")
const Pathfinder = preload("res://core/spatial/pathfinder.gd")
@export var grid_size: Vector2i = Vector2i(12, 10)
var projection = IsoProjectionScript.new()
var grid = Grid.new(12, 10)
var pathfinder = Pathfinder.new()
var path: Array[Vector2i] = []
var path_start: Vector2i = Vector2i.ZERO
var allow_wall_edit: bool = true
var hovered: Vector2i = Vector2i(-1, -1)
var has_hover: bool = false
var preview_cells: Array[Vector2i] = []
var preview_ok: bool = false
var selected: Vector2i = Vector2i(-1, -1)
signal cell_selected(cell: Vector2i)
signal cell_hovered(cell: Vector2i)
signal grid_changed

## 输入事件的位置属于视口坐标；逆变换包含画布伸缩、相机及节点自身变换。
func viewport_to_cell(viewport_position: Vector2) -> Vector2i:
	return projection.pick_cell(get_global_transform_with_canvas().affine_inverse() * viewport_position)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hovered = viewport_to_cell(event.position)
		has_hover = true
		cell_hovered.emit(hovered)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell: Vector2i = viewport_to_cell(event.position)
		if cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y:
			selected = cell
			var result: Dictionary = pathfinder.find_path(grid, path_start, cell)
			path.clear()
			for point: Vector2i in result.get("cells", []):
				path.append(point)
			cell_selected.emit(cell)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var cell: Vector2i = viewport_to_cell(event.position)
		if allow_wall_edit and grid.is_inside(cell) and cell != path_start:
			grid.set_wall(cell, not grid.is_wall(cell))
			var result: Dictionary = pathfinder.find_path(grid, path_start, selected)
			path.clear()
			for point: Vector2i in result.get("cells", []):
				path.append(point)
			grid_changed.emit()
			queue_redraw()

func _draw() -> void:
	for y: int in range(grid_size.y):
		for x: int in range(grid_size.x):
			var c: Vector2i = Vector2i(x, y)
			var p: Vector2 = Vector2(c)
			var corners: PackedVector2Array = PackedVector2Array([
				projection.grid_to_local(p), projection.grid_to_local(p + Vector2(1, 0)),
				projection.grid_to_local(p + Vector2.ONE), projection.grid_to_local(p + Vector2(0, 1))])
			var color: Color = Color(0.25, 0.30, 0.33)
			if grid.is_wall(c): color = Color(0.48, 0.2, 0.2)
			if grid.get_owner(c) != &"": color = Color(0.55, 0.38, 0.22)
			if path.has(c): color = Color(0.25, 0.5, 0.4)
			if c == hovered: color = Color(0.46, 0.55, 0.57)
			if c == selected: color = Color(0.7, 0.58, 0.3)
			draw_colored_polygon(corners, color)
			draw_polyline(PackedVector2Array([corners[0], corners[1], corners[2], corners[3], corners[0]]), Color(0.7, 0.75, 0.75), 1.0)
	for cell: Vector2i in preview_cells:
		var corners: PackedVector2Array = projection.cell_corners(cell)
		var preview_color: Color = Color(0.2, 0.95, 0.55, 0.55) if preview_ok else Color(1.0, 0.2, 0.2, 0.6)
		draw_colored_polygon(corners, preview_color)
		draw_polyline(PackedVector2Array([corners[0], corners[1], corners[2], corners[3], corners[0]]), Color.WHITE, 3.0)


## 预览只绘制传入占地，不触碰网格和家具状态。
func set_placement_preview(cells: Array, legal: bool) -> void:
	preview_cells.clear()
	preview_cells.assign(cells)
	preview_ok = legal
	queue_redraw()
