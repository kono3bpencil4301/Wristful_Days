extends Node2D
## 交互实验读取真实规划和锁表；绘制数据是逻辑快照，不驱动模拟。
const Catalog = preload("res://core/simulation/action_catalog.gd")
@onready var debug = $Apartment
@onready var info: Label = %InteractionInfo
var plan: Dictionary = {}
var selected_action: StringName = &"sleep"

func _ready() -> void:
	debug.engine.tick_committed.connect(_on_tick)
	_plan(&"sleep")

func _on_tick(_snapshot: Dictionary, _events: Array) -> void:
	_plan(selected_action)

func _plan(action_id: StringName) -> void:
	selected_action = action_id
	var definitions: Dictionary = Catalog.make_default_definitions()
	var actors: Array[StringName] = [&"streamer"]
	if action_id == &"together": actors.append(&"artist")
	plan = debug.spatial_port.resolver.plan(actors, definitions[action_id], debug.apartment, debug.spatial_port.placement.reservations)
	_show_status()
	queue_redraw()

func _show_status() -> void:
	var slot_lines: Array[String] = []
	for id in debug.apartment.furniture:
		var piece = debug.apartment.furniture[id]
		var definition = debug.apartment.definitions[piece.type_id]
		for slot in definition.slots:
			slot_lines.append("%s/%s %s %s" % [id, slot.slot_id, piece.slot_cell(slot), str(slot.capabilities)])
	info.text = "行动：%s\n规划：%s\n锁所有者：%s\n槽位：\n%s" % [selected_action, str(plan), str(debug.engine.get_snapshot().scheduler.resource_owners), "\n".join(slot_lines)]

func _draw() -> void:
	if not is_instance_valid(debug) or debug.apartment == null: return
	var map = debug.map_view
	for id in debug.apartment.furniture:
		var piece = debug.apartment.furniture[id]
		for slot in debug.apartment.definitions[piece.type_id].slots:
			draw_circle(map.position + map.projection.cell_center(piece.slot_cell(slot)), 6.0, Color(1.0, 0.82, 0.3))
	for actor in debug.apartment.actors.values():
		var committed: PackedVector2Array = []
		for cell: Vector2i in actor.path:
			committed.append(map.position + map.projection.cell_center(cell))
		if committed.size() > 1: draw_polyline(committed, Color(0.85, 0.45, 1.0), 3.0)
	for assignment in plan.get("assignments", []):
		var points: PackedVector2Array = []
		for cell: Vector2i in assignment.path:
			points.append(map.position + map.projection.cell_center(cell))
		if points.size() > 1: draw_polyline(points, Color(0.25, 0.85, 1.0), 4.0)
		if not points.is_empty(): draw_circle(points[-1], 9.0, Color(0.25, 0.85, 1.0))

func _on_sleep_plan() -> void: _plan(&"sleep")
func _on_stream_plan() -> void: _plan(&"stream")
func _on_together_plan() -> void: _plan(&"together")
