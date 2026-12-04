extends Node2D
## 可视化实验只使用纯逻辑接口；固定节点在场景中编辑。
const Apartment = preload("res://core/spatial/apartment_state.gd")
const ActorState = preload("res://core/spatial/actor_spatial_state.gd")
const Movement = preload("res://core/spatial/movement_service.gd")
const Port = preload("res://core/spatial/spatial_action_port.gd")
const Instance = preload("res://core/spatial/furniture_instance.gd")
const SimEngine = preload("res://core/simulation/simulation_engine.gd")
const FurnitureTemplate = preload("res://scenes/apartment/furniture_view.tscn")
const DepthSorter = preload("res://scenes/apartment/depth_sorter.gd")
const ExampleBed = preload("res://data/definitions/furniture/lab_bed.tres")
const Placement = preload("res://core/spatial/placement_service.gd")
const ExampleBlock = preload("res://data/definitions/furniture/lab_block.tres")
@export var lab_title: String = "公寓与交互调试（原型）"
@export var lab_mode: String = "apartment"
@onready var title_label: Label = %Title
@onready var info_label: Label = %Info
@onready var map_view: Node2D = %FloorLayer
var apartment
var placement
var rotation_deg: int = 0
var next_id: int = 1
var selected_id: StringName = &""
var lab_actor = ActorState.new(&"streamer", Vector2i.ZERO)
var movement = Movement.new()
var depth_artist: bool = false
@onready var streamer_view: Node2D = $DepthRoot/Streamer
@onready var artist_view: Node2D = $DepthRoot/Artist
@onready var controller = $SimulationController
var engine
var edit_mode: String = "select"
var selected_type: StringName = &"lab_block"
var spatial_port
var furniture_views: Dictionary = {}
var previous_actor_cells: Dictionary = {}

func _ready() -> void:
	title_label.text = lab_title
	apartment = Apartment.new(map_view.grid, Vector2i.ZERO)
	apartment.definitions[&"lab_block"] = ExampleBlock
	placement = Placement.new(apartment)
	map_view.cell_selected.connect(_on_cell_selected)
	map_view.cell_hovered.connect(_on_cell_hovered)
	if lab_mode in ["apartment", "integration"]:
		_setup_simulation()
	else:
		controller.set_paused(true)
	info_label.text = _instructions()

func _instructions() -> String:
	match lab_mode:
		"projection": return "左键拾取，显示局部投影坐标与逆变换。"
		"grid", "pathfinding": return "左键设路径终点；右键切换墙格。起点为 (0, 0)。"
		"furniture", "placement": return "左键放置双格家具；R 旋转，Delete 删除最后家具。"
		"movement": return "左键设定移动目标；空格推进一个 5 分钟 Tick。"
		"depth": return "左键移动角色锚点；R 切换角色。Y-sort 为占位排序。"
		"apartment", "integration": return "操作命令进入模拟队列；暂停时单步提交。选择家具后可移动或移除。"
		_: return "当前为基础网格/寻路视图，尚未接入本项模拟。"

func _on_cell_selected(cell: Vector2i) -> void:
	match lab_mode:
		"apartment", "integration":
			_handle_apartment_cell(cell)
		"projection":
			var center: Vector2 = map_view.projection.cell_center(cell)
			info_label.text = "格：%s   中心局部坐标：%s\n逆投影：%s" % [cell, center, map_view.projection.local_to_grid(center)]
		"grid", "pathfinding":
			info_label.text = "目标：%s   可行走：%s\n路径：%s" % [cell, map_view.grid.is_walkable(cell), str(map_view.path)]
		"movement":
			var route: Dictionary = map_view.pathfinder.find_path(map_view.grid, lab_actor.cell, cell)
			if route.ok: movement.set_path(lab_actor, route.cells, map_view.grid.get_revision())
			info_label.text = "角色：%s  目标：%s\n按空格推进 Tick；路径：%s" % [lab_actor.cell, cell, str(route.cells)]
		"depth":
			var view: Node2D = artist_view if depth_artist else streamer_view
			view.position = map_view.position + map_view.projection.cell_center(cell)
			info_label.text = "角色脚底锚点：%s\nR 切换；分片遮挡效果待人工检查。" % cell
		"furniture", "placement":
			var id: StringName = StringName("lab_%03d" % next_id)
			var preview: Dictionary = placement.preview_place(&"lab_block", cell, rotation_deg)
			if preview.ok:
				var outcome: Dictionary = placement.apply({"operation": &"place", "instance_id": id, "type_id": &"lab_block", "anchor": cell, "rotation": rotation_deg, "layout_revision": preview.layout_revision})
				if outcome.ok:
					selected_id = id
					next_id += 1
				info_label.text = "放置 %s：%s" % [id, str(outcome)]
			else:
				info_label.text = "无法放置：%s" % str(preview.reason)
			map_view.queue_redraw()
		_:
			info_label.text = "选中格：%s\n%s" % [cell, _instructions()]

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if lab_mode == "movement" and event.keycode == KEY_SPACE:
		var step_result: Dictionary = movement.step_tick(lab_actor, map_view.grid)
		streamer_view.position = map_view.position + map_view.projection.cell_center(lab_actor.cell)
		map_view.path_start = lab_actor.cell
		info_label.text = "当前格：%s   Tick 轨迹：%s\n结果：%s" % [lab_actor.cell, str(lab_actor.last_trajectory), str(step_result)]
		return
	if lab_mode == "depth" and event.keycode == KEY_R:
		depth_artist = not depth_artist
		info_label.text = "当前角色：%s；左键移动视觉锚点" % ("artist" if depth_artist else "streamer")
		return
	if lab_mode not in ["furniture", "placement"]: return
	if event.keycode == KEY_R:
		rotation_deg = (rotation_deg + 90) % 360
		info_label.text = "当前朝向：%d°" % rotation_deg
	elif event.keycode == KEY_DELETE and selected_id != &"":
		var result: Dictionary = placement.apply({"operation": &"remove", "instance_id": selected_id})
		info_label.text = "移除：%s" % str(result)
		if result.ok: selected_id = &""
		map_view.queue_redraw()

func _setup_simulation() -> void:
	apartment.actors[&"streamer"] = ActorState.new(&"streamer", Vector2i(0, 0))
	apartment.actors[&"artist"] = ActorState.new(&"artist", Vector2i(0, 1))
	map_view.allow_wall_edit = false
	apartment.required_capabilities.append_array([&"sleep_slot", &"eat_slot", &"rest_slot", &"stream_workstation", &"draw_workstation"])
	var initial: Array = [
		["lab_bed", "bed_01", Vector2i(7, 1)],
		["stream_station", "stream_01", Vector2i(4, 1)],
		["draw_station", "draw_01", Vector2i(1, 4)],
		["sofa", "sofa_01", Vector2i(7, 5)],
		["dining", "dining_01", Vector2i(3, 7)],
		["rest_chair", "rest_01", Vector2i(1, 7)],
		["shared_pc", "shared_01", Vector2i(9, 5)]
	]
	for item: Array in initial:
		var definition = load("res://data/definitions/furniture/%s.tres" % item[0])
		apartment.definitions[StringName(item[0])] = definition
		var furniture = Instance.new(StringName(item[1]), StringName(item[0]), item[2])
		apartment.furniture[furniture.instance_id] = furniture
		apartment.grid.set_occupancy(furniture.occupied_cells(definition), furniture.instance_id, definition.blocks_walk)
	_sync_furniture()
	engine = SimEngine.new()
	spatial_port = Port.new(apartment)
	engine.set_spatial_port(spatial_port)
	placement = spatial_port.placement
	controller.set_engine(engine)
	controller.set_paused(true)
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	engine.tick_committed.connect(_on_tick_committed)
	for pair: Array in [[&"streamer", streamer_view], [&"artist", artist_view]]:
		var start_cell: Vector2i = apartment.actors[pair[0]].cell
		previous_actor_cells[pair[0]] = start_cell
		pair[1].bind_visual_clock(controller)
		pair[1].set_projected_position(map_view.position + map_view.projection.cell_center(start_cell))

func _on_tick_committed(snapshot: Dictionary, events: Array) -> void:
	_update_actors(events)
	_sync_furniture()
	map_view.queue_redraw()
	if map_view.has_hover: _update_preview(map_view.hovered, false)
	var last_result: String = ""
	for event: Dictionary in events:
		if event.type in [&"layout_changed", &"placement_rejected"]:
			last_result = "\n装修：%s" % str(event.payload)

	info_label.text = "分钟：%d   双方实际睡眠：%s\n行动：%s\n资源：%s" % [snapshot.clock.elapsed_minutes, engine.both_sleeping(), str(snapshot.scheduler.running_actions), str(snapshot.scheduler.resource_owners)] + last_result

func _sync_furniture() -> void:
	var changed: bool = false
	for id in furniture_views.keys():
		if not apartment.furniture.has(id):
			furniture_views[id].queue_free()
			furniture_views.erase(id)
			changed = true
	for id in apartment.furniture:
		if not furniture_views.has(id):
			var view = FurnitureTemplate.instantiate()
			view.instance_id = id
			view.set_meta("depth_id", "furniture:" + String(id))
			$DepthRoot.add_child(view)
			furniture_views[id] = view
			changed = true
		var item = apartment.furniture[id]
		furniture_views[id].position = map_view.position + map_view.projection.cell_center(item.anchor_cell)
		furniture_views[id].configure(item, apartment.definitions[item.type_id], map_view.projection)
	if changed:
		DepthSorter.stabilize_children($DepthRoot)

func _update_actors(events: Array) -> void:
	var stopped: Dictionary = {}
	var year_finished: bool = false
	for event: Dictionary in events:
		if event.type == &"year_finished":
			year_finished = true
		elif event.type in [&"action_canceled", &"action_failed"]:
			for actor_id: StringName in event.actor_ids:
				stopped[actor_id] = true
	for pair: Array in [[&"streamer", streamer_view], [&"artist", artist_view]]:
		var actor = apartment.actors[pair[0]]
		if year_finished or stopped.has(pair[0]):
			# 逻辑已提交的格为真值，取消后不再播放旧轨迹。
			pair[1].set_projected_position(map_view.position + map_view.projection.cell_center(actor.cell))
			previous_actor_cells[pair[0]] = actor.cell
			continue
		if previous_actor_cells.get(pair[0]) == actor.cell: continue
		var points: PackedVector2Array = []
		for cell: Vector2i in actor.last_trajectory:
			points.append(map_view.position + map_view.projection.cell_center(cell))
		if points.is_empty(): points.append(map_view.position + map_view.projection.cell_center(actor.cell))
		pair[1].play_committed_trajectory(points)
		previous_actor_cells[pair[0]] = actor.cell

func _on_pause_pressed() -> void:
	if engine != null: controller.set_paused(not controller.is_paused())

func _on_step_pressed() -> void:
	if engine != null: controller.step_once()

func _on_sleep_pressed() -> void:
	if engine == null: return
	for actor: StringName in [&"streamer", &"artist"]:
		engine.submit_command({"type": &"start_action", "actor_ids": [actor], "action_id": &"sleep"})
	info_label.text = "睡眠命令已排队；暂停时需单步或继续。"

func _on_cancel_pressed() -> void:
	if engine == null: return
	for actor: StringName in [&"streamer", &"artist"]:
		engine.submit_command({"type": &"cancel_actor_action", "actor_id": actor})
	info_label.text = "取消命令已排队。"

func _queue_action(actor_ids: Array, action_id: StringName) -> void:
	if engine == null: return
	engine.submit_command({"type": &"start_action", "actor_ids": actor_ids, "action_id": action_id})
	info_label.text = "行动 %s 已排队；暂停时单步或继续。" % action_id

func _on_stream_pressed() -> void:
	_queue_action([&"streamer"], &"stream")

func _on_draw_pressed() -> void:
	_queue_action([&"artist"], &"draw")

func _on_together_pressed() -> void:
	_queue_action([&"streamer", &"artist"], &"together")

func _on_furniture_type_pressed(type_id: String) -> void:
	selected_type = StringName(type_id)
	edit_mode = "place"
	info_label.text = "已选家具类型：%s；点击目标格。" % selected_type
	if map_view.has_hover: _update_preview(map_view.hovered)

func _on_place_pressed() -> void:
	edit_mode = "place"
	info_label.text = "选择目标格，放置 %s；当前朝向 %d°。" % [selected_type, rotation_deg]
	if map_view.has_hover: _update_preview(map_view.hovered)

func _on_select_pressed() -> void:
	edit_mode = "select"
	map_view.set_placement_preview([], false)
	info_label.text = "点击已占用格选择家具。"

func _on_move_pressed() -> void:
	edit_mode = "move"
	info_label.text = "点击已选家具的新锚点。"
	if map_view.has_hover: _update_preview(map_view.hovered)

func _on_rotate_pressed() -> void:
	rotation_deg = (rotation_deg + 90) % 360
	info_label.text = "摆放朝向：%d°；移动家具时生效。" % rotation_deg
	if map_view.has_hover: _update_preview(map_view.hovered)

func _on_remove_pressed() -> void:
	if engine == null or selected_id == &"": return
	_queue_placement({"operation": &"remove", "instance_id": selected_id})

func _on_cell_hovered(cell: Vector2i) -> void:
	if lab_mode in ["apartment", "integration"]: _update_preview(cell)

func _update_preview(cell: Vector2i, show_message: bool = true) -> void:
	if engine == null: return
	var result: Dictionary = {}
	var candidate = null
	if edit_mode == "place":
		result = placement.preview_place(selected_type, cell, rotation_deg)
		candidate = Instance.new(&"__preview__", selected_type, cell, rotation_deg)
	elif edit_mode == "move" and selected_id != &"" and apartment.furniture.has(selected_id):
		result = placement.preview_move(selected_id, cell, rotation_deg)
		var original = apartment.furniture[selected_id]
		candidate = Instance.new(selected_id, original.type_id, cell, rotation_deg)
	if candidate == null:
		map_view.set_placement_preview([], false)
		return
	var cells: Array[Vector2i] = candidate.occupied_cells(apartment.definitions[candidate.type_id])
	map_view.set_placement_preview(cells, bool(result.get("ok", false)))
	if show_message:
		var status: String = "可放置" if result.get("ok", false) else "不可放置：%s" % str(result.get("reason", "unknown"))
		info_label.text = "预览 %s · %d° · %s\n点击排队，提交时重新校验。" % [cell, rotation_deg, status]

func _handle_apartment_cell(cell: Vector2i) -> void:
	if edit_mode == "select":
		selected_id = apartment.grid.get_owner(cell)
		info_label.text = "选择：%s" % selected_id
		return
	var command: Dictionary = {}
	var preview: Dictionary = {}
	if edit_mode == "place":
		preview = placement.preview_place(selected_type, cell, rotation_deg)
		command = {"operation": &"place", "instance_id": StringName("user_%d" % next_id), "type_id": selected_type, "anchor": cell, "rotation": rotation_deg}
		next_id += 1
	elif edit_mode == "move" and selected_id != &"":
		preview = placement.preview_move(selected_id, cell, rotation_deg)
		command = {"operation": &"move", "instance_id": selected_id, "anchor": cell, "rotation": rotation_deg}
	if command.is_empty():
		info_label.text = "请先选择家具。"
	elif not preview.ok:
		info_label.text = "预览拒绝：%s" % str(preview.reason)
	else:
		command["layout_revision"] = preview.layout_revision
		_queue_placement(command)

func _queue_placement(command: Dictionary) -> void:
	engine.submit_command({"type": &"place_furniture", "placement": command})
	info_label.text = "装修已排队；恢复或单步后提交并重新校验。"

func _on_exit_pressed() -> void:
	get_tree().quit()
