extends Node
signal test_finished(passed: bool)
## 验证视口转换、输入位置及同 Y 排序前的稳定树顺序。
const Floor = preload("res://scenes/apartment/apartment_view.gd")
const Sorter = preload("res://scenes/apartment/depth_sorter.gd")
const TileScene = preload("res://scenes/apartment/furniture_tile_view.tscn")
const FurnitureScene = preload("res://scenes/apartment/furniture_view.tscn")
const FurnitureInstanceScript = preload("res://core/spatial/furniture_instance.gd")
const Block = preload("res://data/definitions/furniture/lab_block.tres")
const DepthLab = preload("res://scenes/labs/t2/lab_depth.tscn")
var failures: int = 0

func _ready() -> void:
	var root := Node2D.new()
	add_child(root)
	for id: String in ["z", "b", "a"]:
		var child := Node2D.new()
		child.name = id
		child.set_meta("depth_id", id)
		root.add_child(child)
	Sorter.stabilize_children(root)
	_check(root.get_child(0).name == &"a" and root.get_child(2).name == &"z", "equal Y stable ID ordering")
	root.move_child(root.get_child(0), 2)
	Sorter.stabilize_children(root)
	_check(root.get_child(0).name == &"a", "restores order after insertion order changes")
	var tile: Node2D = TileScene.instantiate()
	_check(tile.y_sort_enabled and tile.has_node("BackAnchor/Top") and tile.has_node("FrontAnchor/Front"), "tile has independently sortable back and front")
	_check(tile.get_node("BackAnchor").position.y < tile.get_node("FrontAnchor").position.y, "back anchor sorts behind front anchor")
	tile.free()
	root.queue_free()
	# 使用真实家具模板和投影坐标检查排序锚点；这是结构测试，不等于像素验收。
	var depth := Node2D.new()
	depth.y_sort_enabled = true
	add_child(depth)
	var furniture = FurnitureScene.instantiate()
	furniture.set_meta("depth_id", "furniture:a")
	depth.add_child(furniture)
	var second = FurnitureScene.instantiate()
	second.set_meta("depth_id", "furniture:b")
	depth.add_child(second)
	var actor := Node2D.new()
	actor.set_meta("depth_id", "actor:streamer")
	depth.add_child(actor)
	var other := Node2D.new()
	other.set_meta("depth_id", "actor:artist")
	depth.add_child(other)
	var projection := IsoProjection.new()
	var instance = FurnitureInstanceScript.new(&"a", &"lab_block", Vector2i(4, 4), 0)
	furniture.position = projection.cell_center(instance.anchor_cell)
	furniture.configure(instance, Block, projection)
	second.position = furniture.position
	second.configure(FurnitureInstanceScript.new(&"b", &"lab_block", Vector2i(4, 4), 0), Block, projection)
	_check(depth.y_sort_enabled and furniture.y_sort_enabled and furniture.tiles_root.y_sort_enabled, "nested furniture fragments participate in the same Y-sort")
	var first_tile: Node2D = furniture._tiles[Vector2i.ZERO]
	var y: float = furniture.position.y + first_tile.position.y
	var back_y: float = y + first_tile.get_node("BackAnchor").position.y
	var front_y: float = y + first_tile.get_node("FrontAnchor").position.y
	var behind_y: float = projection.cell_center(Vector2i(3, 3)).y
	var ahead_y: float = projection.cell_center(Vector2i(5, 5)).y
	var side_y: float = projection.cell_center(Vector2i(3, 5)).y
	_check(behind_y < back_y and back_y < side_y and side_y < front_y and front_y < ahead_y, "actor behind, beside, within, and in front of furniture has expected projected anchors")
	actor.position.y = side_y
	other.position.y = side_y
	Sorter.stabilize_children(depth)
	_check(depth.get_child(0) == other and depth.get_child(1) == actor, "same-Y actors use stable IDs independent of insertion order")
	_check(depth.get_child(2) == furniture and depth.get_child(3) == second, "overlapping furniture uses stable IDs")
	instance.rotation_deg = 90
	furniture.configure(instance, Block, projection)
	_check(furniture.get_visual_offsets().has(Vector2i(0, 1)), "rotation moves second fragment to rotated footprint")
	var rotated_tile: Node2D = furniture._tiles[Vector2i(0, 1)]
	var expected_offset: Vector2 = projection.cell_center(Vector2i(4, 5)) - projection.cell_center(Vector2i(4, 4))
	_check(rotated_tile.position.is_equal_approx(expected_offset), "rotated fragment anchor follows rotated cell projection")
	# 四个朝向都以逻辑占地驱动视觉片，不取图片中心作为排序锚点。
	for angle: int in [0, 90, 180, 270]:
		instance.rotation_deg = angle
		furniture.configure(instance, Block, projection)
		var expected_cells: Array[Vector2i] = instance.occupied_cells(Block)
		_check(furniture.get_visual_offsets().size() == expected_cells.size(), "all footprint fragments exist after rotation %d" % angle)
		for cell: Vector2i in expected_cells:
			var offset: Vector2i = cell - instance.anchor_cell
			_check(furniture.get_visual_offsets().has(offset), "fragment corresponds to occupied cell %s at rotation %d" % [cell, angle])
			if furniture._tiles.has(offset):
				var fragment: Node2D = furniture._tiles[offset]
				_check(fragment.get_node("FrontAnchor/Front/LeftFace").visible == not expected_cells.has(cell + Vector2i.DOWN), "internal left face follows footprint")
				_check(fragment.get_node("FrontAnchor/Front/RightFace").visible == not expected_cells.has(cell + Vector2i.RIGHT), "internal right face follows footprint")
			if furniture._tiles.has(offset):
				var actual: Vector2 = furniture.position + furniture._tiles[offset].position
				_check(actual.is_equal_approx(projection.cell_center(cell)), "fragment depth anchor follows projection at %s" % cell)
	depth.queue_free()
	var lab: Node = DepthLab.instantiate()
	var lab_projection := IsoProjection.new()
	var lab_floor: Node2D = lab.get_node("FloorLayer")
	var lab_table: Node2D = lab.get_node("DepthRoot/SplitFurniture")
	var lab_bed: Node2D = lab.get_node("DepthRoot/SecondFurniture")
	var table_center: Vector2 = lab_projection.local_to_grid(lab_table.position - lab_floor.position)
	var bed_center: Vector2 = lab_projection.local_to_grid(lab_bed.position - lab_floor.position)
	_check(table_center.is_equal_approx(table_center.round()) and bed_center.is_equal_approx(bed_center.round()), "lab furniture centers align to the logical grid")
	var table_cells: Array[Vector2i] = []
	for x: int in [-1, 0]:
		for grid_y: int in [-1, 0]:
			table_cells.append(Vector2i(table_center) + Vector2i(x, grid_y))
	for x: int in [-1, 0]:
		for grid_y: int in [-1, 0]:
			_check(not table_cells.has(Vector2i(bed_center) + Vector2i(x, grid_y)), "lab table and bed footprints do not overlap")
	_check(lab.has_node("DepthRoot/TallBack/TallShape"), "occlusion lab includes a tall object")
	for furniture_name: String in ["SplitFurniture", "SecondFurniture"]:
		var furniture_root: Node2D = lab.get_node("DepthRoot/" + furniture_name)
		_check(furniture_root.y_sort_enabled, "multi-cell furniture participates in Y-sort")
		for tile_name: String in ["BackTile", "LeftTile", "RightTile", "FrontTile"]:
			var fragment: Node2D = furniture_root.get_node(tile_name)
			_check(fragment.y_sort_enabled and fragment.has_node("BackAnchor/Top") and fragment.has_node("FrontAnchor/Front"), "each occupied cell has independent front/back anchors")
		_check(furniture_root.get_node("BackTile").position.y < furniture_root.get_node("FrontTile").position.y, "front and back tiles use different depth anchors")
	_check(lab.get_node("DepthRoot/SplitFurniture").modulate != lab.get_node("DepthRoot/SecondFurniture").modulate, "bed and table use distinguishable placeholder colors")
	lab.free()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var world := Node2D.new()
	viewport.add_child(world)
	var floor = Floor.new()
	floor.position = Vector2(140, 90)
	floor.scale = Vector2(1.2, 1.2)
	world.add_child(floor)
	var camera := Camera2D.new()
	world.add_child(camera)
	camera.position = Vector2(230, 120)
	camera.zoom = Vector2(1.7, 1.7)
	camera.make_current()
	await get_tree().process_frame
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(800, 450)]:
		viewport.size = size
		camera.position += Vector2(27, -19)
		camera.zoom = Vector2.ONE * (float(size.x) / 800.0)
		await get_tree().process_frame
		for cell: Vector2i in [Vector2i(-3, -2), Vector2i.ZERO, Vector2i(4, 3)]:
			var local: Vector2 = floor.projection.cell_center(cell)
			var point: Vector2 = floor.get_global_transform_with_canvas() * local
			_check(floor.viewport_to_cell(point) == cell, "pick center with camera, scale, and viewport %s at %s" % [size, cell])
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = floor.get_global_transform_with_canvas() * floor.projection.cell_center(Vector2i(4, 3))
	floor._unhandled_input(event)
	_check(floor.selected == Vector2i(4, 3), "input uses event position rather than hardware mouse position")
	# 通过 Viewport 分发，验证 UI 消费鼠标后地图不会收到 unhandled_input。
	var overlay := CanvasLayer.new()
	viewport.add_child(overlay)
	var blocker := Button.new()
	blocker.position = event.position - Vector2(20, 20)
	blocker.size = Vector2(40, 40)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(blocker)
	floor.selected = Vector2i(-1, -1)
	viewport.push_input(event, true)
	await get_tree().process_frame
	_check(floor.selected == Vector2i(-1, -1), "UI consumes click before floor receives it")
	var p: Vector2 = floor.projection.grid_to_local(Vector2(2.0, 3.5))
	_check(floor.projection.pick_cell(p + Vector2(0.001, 0)) != floor.projection.pick_cell(p - Vector2(0.001, 0)), "adjacent cells share a deterministic boundary")
	viewport.queue_free()
	if failures == 0: print("T2 visual sorting and viewport picking passed")
	test_finished.emit(failures == 0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
