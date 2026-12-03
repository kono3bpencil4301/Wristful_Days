extends Node
## 主公寓的固定控件通过按钮驱动真实命令；不替代图形人工验收。
signal test_finished(passed: bool)
var failures: int = 0

func _ready() -> void:
	var scene = load("res://scenes/apartment/apartment_debug.tscn").instantiate()
	add_child(scene)
	_check(scene.apartment.furniture.size() == 7, "初始家具数量")
	var finder = preload("res://core/spatial/pathfinder.gd").new()
	for id in scene.apartment.furniture:
		var item = scene.apartment.furniture[id]
		var definition = scene.apartment.definitions[item.type_id]
		for cell: Vector2i in item.occupied_cells(definition):
			_check(scene.apartment.grid.get_owner(cell) == id, "家具占地 " + str(id))
		for slot in definition.slots:
			var target: Vector2i = item.slot_cell(slot)
			_check(scene.apartment.grid.is_walkable(target), "槽位可走 " + str(id))
			_check(finder.find_path(scene.apartment.grid, scene.apartment.entrance, target).ok, "槽位可达 " + str(id))
	_check(scene.furniture_views.size() == 7, "初始家具视图与状态一致")
	var revision_before: int = scene.apartment.grid.revision
	scene._queue_placement({"operation": &"remove", "instance_id": &"bed_01"})
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	_check(scene.apartment.furniture.has(&"bed_01") and scene.apartment.grid.revision == revision_before, "不得移除最后的睡眠设施")
	scene.get_node("CanvasLayer/Panel/Contents/Actions/Stream").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Actions/Draw").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	_check(scene.engine.get_snapshot().scheduler.running_actions.size() == 2, "直播和绘画均被调度")
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Cancel").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Actions/Together").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	_check(scene.engine.get_snapshot().scheduler.running_actions.size() == 1, "共同休闲被调度")
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Cancel").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	scene.get_node("CanvasLayer/Panel/Contents/Placement/Place").pressed.emit()
	var before_preview: Dictionary = scene.apartment.snapshot()
	scene.map_view.cell_hovered.emit(Vector2i(4, 4))
	_check(scene.map_view.preview_ok and scene.map_view.preview_cells.size() == 2, "合法摆放预览高亮完整占地")
	scene.map_view.cell_hovered.emit(Vector2i(7, 1))
	_check(not scene.map_view.preview_ok and "不可放置" in scene.info_label.text, "非法预览显示原因")
	_check(scene.apartment.snapshot() == before_preview, "悬浮预览不改变空间状态")
	scene.map_view.hovered = Vector2i(4, 4)
	scene.map_view.has_hover = true
	scene.get_node("CanvasLayer/Panel/Contents/Placement/Rotate").pressed.emit()
	_check(scene.map_view.preview_cells.has(Vector2i(4, 5)), "旋转实时更新占地")
	_check(scene.apartment.snapshot() == before_preview, "旋转预览不改变空间状态")
	scene.rotation_deg = 0
	scene._handle_apartment_cell(Vector2i(4, 4))
	_check(scene.apartment.grid.get_owner(Vector2i(4, 4)) == &"", "暂停下装修未提交")
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	_check(scene.apartment.grid.get_owner(Vector2i(4, 4)) != &"", "单步后装修提交")
	_check(scene.furniture_views.size() == 8, "家具视图随提交更新")
	scene.get_node("CanvasLayer/Panel/Contents/Placement/Select").pressed.emit()
	scene._handle_apartment_cell(Vector2i(4, 4))
	scene.get_node("CanvasLayer/Panel/Contents/Placement/Move").pressed.emit()
	before_preview = scene.apartment.snapshot()
	scene.map_view.cell_hovered.emit(Vector2i(5, 4))
	_check(scene.map_view.preview_ok and scene.map_view.preview_cells.has(Vector2i(6, 4)), "移动预览高亮目标占地")
	_check(scene.apartment.snapshot() == before_preview, "移动预览不改变家具或占地")
	var moved_id: StringName = scene.selected_id
	scene.get_node("CanvasLayer/Panel/Contents/Placement/Rotate").pressed.emit()
	scene._handle_apartment_cell(Vector2i(5, 4))
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	var item = scene.apartment.furniture[moved_id]
	var view = scene.furniture_views[moved_id]
	_check(item.anchor_cell == Vector2i(5, 4) and item.rotation_deg == 90, "移动旋转命令已提交")
	_check(view.get_visual_offsets().has(Vector2i.ZERO) and view.get_visual_offsets().has(Vector2i(0, 1)), "多格视觉占地跟随旋转")
	_check(view.get_visual_offsets().size() == item.occupied_cells(scene.apartment.definitions[item.type_id]).size(), "视觉格数与逻辑占地一致")
	_check(view.position.is_equal_approx(scene.map_view.position + scene.map_view.projection.cell_center(item.anchor_cell)), "视觉锚点跟随逻辑位置")
	var expected_angle: float = scene.map_view.projection.grid_to_local(Vector2.DOWN).angle()
	_check(is_equal_approx(view.facing.rotation, expected_angle), "朝向标记随逻辑旋转")
	scene.rotation_deg = 0
	var type_buttons: Dictionary = {
		"Block": &"lab_block", "Bed": &"lab_bed", "Stream": &"stream_station", "Draw": &"draw_station",
		"Sofa": &"sofa", "Dining": &"dining", "Rest": &"rest_chair", "Shared": &"shared_pc"
	}
	for button_name: String in type_buttons:
		scene.get_node("CanvasLayer/Panel/Contents/FurnitureTypes/" + button_name).pressed.emit()
		_check(scene.selected_type == type_buttons[button_name], "家具类型按钮选择 " + button_name)
		scene.map_view.cell_hovered.emit(Vector2i(10, 7))
		var expected = scene.apartment.definitions[scene.selected_type].footprint.size()
		_check(scene.map_view.preview_cells.size() == expected and scene.map_view.preview_ok, "家具类型预览 " + button_name)
	scene.get_node("CanvasLayer/Panel/Contents/FurnitureTypes/Rest").pressed.emit()
	scene._handle_apartment_cell(Vector2i(10, 7))
	scene.get_node("CanvasLayer/Panel/Contents/Controls/Step").pressed.emit()
	var new_id: StringName = scene.apartment.grid.get_owner(Vector2i(10, 7))
	_check(new_id != &"" and scene.apartment.furniture[new_id].type_id == &"rest_chair", "已选家具类型随命令放置")
	scene.queue_free()
	if failures == 0: print("T2 apartment debug UI tests passed")
	test_finished.emit(failures == 0)

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
