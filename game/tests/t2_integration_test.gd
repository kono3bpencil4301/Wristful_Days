extends Node
signal test_finished(passed: bool)
const Grid = preload("res://core/spatial/grid_model.gd")
const Apartment = preload("res://core/spatial/apartment_state.gd")
const Actor = preload("res://core/spatial/actor_spatial_state.gd")
const Furniture = preload("res://core/spatial/furniture_def.gd")
const Instance = preload("res://core/spatial/furniture_instance.gd")
const Slot = preload("res://core/spatial/interaction_slot_def.gd")
const Port = preload("res://core/spatial/spatial_action_port.gd")
const Clock = preload("res://core/clock/game_clock.gd")
const SimEngine = preload("res://core/simulation/simulation_engine.gd")
var failed: int = 0

func _ready() -> void:
	var grid = Grid.new(12, 4)
	var apt = Apartment.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = Actor.new(&"streamer", Vector2i(0, 0))
	apt.actors[&"artist"] = Actor.new(&"artist", Vector2i(0, 1))
	var bed = Furniture.new()
	bed.type_id = &"bed"
	bed.footprint.append(Vector2i.ZERO)
	var left = Slot.new()
	left.slot_id = &"left"
	left.offset = Vector2i(0, 1)
	left.capabilities.append(&"sleep_slot")
	var right = Slot.new()
	right.slot_id = &"right"
	right.offset = Vector2i(1, 1)
	right.capabilities.append(&"sleep_slot")
	bed.slots.append(left)
	bed.slots.append(right)
	apt.definitions[bed.type_id] = bed
	apt.furniture[&"bed1"] = Instance.new(&"bed1", &"bed", Vector2i(7, 0))
	var engine = SimEngine.new()
	engine.set_spatial_port(Port.new(apt))
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	engine.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	engine.submit_command({"type": &"start_action", "actor_ids": [&"artist"], "action_id": &"sleep"})
	engine.step_tick()
	engine.submit_command({"type": &"place_furniture", "placement": {"operation": &"remove", "instance_id": &"bed1"}})
	var s: Dictionary = engine.get_snapshot()
	_check(not engine.both_sleeping(), "travelling is not sleeping")
	_check(s.scheduler.running_actions.size() == 2, "both actions accepted")
	if s.scheduler.running_actions.size() == 2:
		_check(s.scheduler.running_actions[0].progressed_minutes == 0, "no effects during movement")
		_check(s.scheduler.resource_owners.size() == 2, "distinct bed slots reserved")
	engine.step_tick()
	_check(apt.furniture.has(&"bed1"), "reserved furniture cannot be removed")
	_check(not engine.both_sleeping(), "arrival is not yet sleeping")
	engine.step_tick()
	_check(engine.both_sleeping(), "sleep starts at next boundary")
	engine.submit_command({"type": &"cancel_actor_action", "actor_id": &"streamer"})
	engine.step_tick()
	_check(not engine.both_sleeping(), "cancel stops sleep fast forward")
	_check(engine.get_snapshot().scheduler.resource_owners.size() == 1, "cancel releases only its slot")
	# 一个全高阻隔使床不可达：排队原因应保留空间规划返回的明确原因。
	apt.actors[&"streamer"].cell = Vector2i(0, 0)
	apt.actors[&"artist"].cell = Vector2i(0, 1)
	for y: int in range(4): grid.set_wall(Vector2i(2, y), true)
	var isolated = SimEngine.new()
	isolated.set_spatial_port(Port.new(apt))
	isolated.submit_command({"type": &"set_autonomy", "enabled": false})
	isolated.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	isolated.step_tick()
	var pending: Array = isolated.get_snapshot().scheduler.pending_requests
	_check(pending.size() == 1, "unreachable action remains pending")
	if pending.size() == 1:
		_check(pending[0].block_reason == &"no_reachable_slot", "unreachable action reports spatial reason")
	_check(isolated.get_snapshot().scheduler.resource_owners.is_empty(), "unreachable action does not reserve")
	# 半套联合路径不应在准备事务失败时写入任何角色。
	for y: int in range(4): grid.set_wall(Vector2i(2, y), false)
	var port = Port.new(apt)
	var bad_plan: Dictionary = {"layout_revision": grid.get_revision(), "assignments": [
		{"actor_id": &"streamer", "path": [Vector2i(0,0), Vector2i(1,0)]},
		{"actor_id": &"artist", "path": [Vector2i(9,9)]}]}
	_check(not port.begin_preparation(bad_plan), "partial invalid plan rejected")
	_check(apt.actors[&"streamer"].path.is_empty(), "failed preparation has no partial path")
	# 前往途中取消应停留在当前格并释放槽位。
	var canceled = SimEngine.new()
	canceled.set_spatial_port(Port.new(apt))
	canceled.submit_command({"type": &"set_autonomy", "enabled": false})
	canceled.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	canceled.step_tick()
	var stopped_at: Vector2i = apt.actors[&"streamer"].cell
	canceled.submit_command({"type": &"cancel_actor_action", "actor_id": &"streamer"})
	canceled.step_tick()
	_check(apt.actors[&"streamer"].cell == stopped_at, "cancel preserves last reached cell")
	_check(canceled.get_snapshot().scheduler.resource_owners.is_empty(), "travel cancellation releases slot")
	_check(apt.actors[&"streamer"].path.is_empty(), "travel cancellation clears path")
	# 布局变化后路径完全隔断，行动失败而不是瞬移，并释放预约。
	apt.actors[&"streamer"].cell = Vector2i(0,0)
	var blocked = SimEngine.new()
	blocked.set_spatial_port(Port.new(apt))
	blocked.submit_command({"type": &"set_autonomy", "enabled": false})
	blocked.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	blocked.step_tick()
	stopped_at = apt.actors[&"streamer"].cell
	for y: int in range(4): grid.set_wall(Vector2i(5,y), true)
	grid.revision += 1
	blocked.step_tick()
	_check(apt.actors[&"streamer"].cell == stopped_at, "failed replan does not teleport")
	_check(blocked.get_snapshot().scheduler.resource_owners.is_empty(), "failed replan releases slot")
	_check(blocked.get_snapshot().event_counts.get(&"action_failed", 0) == 1, "failed replan recorded")
	# 跨年时仍在路上，准备动作与预约全部结束。
	for y: int in range(4): grid.set_wall(Vector2i(5,y), false)
	grid.revision += 1
	apt.actors[&"streamer"].cell = Vector2i(0,0)
	var ending = SimEngine.new(Clock.new(Clock.END_MINUTE - 5))
	ending.set_spatial_port(Port.new(apt))
	ending.submit_command({"type": &"set_autonomy", "enabled": false})
	ending.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	ending.step_tick()
	_check(ending.is_finished(), "year ends while travelling")
	_check(ending.get_snapshot().scheduler.resource_owners.is_empty(), "year end releases reservations")
	_check(ending.get_snapshot().scheduler.running_actions.is_empty(), "year end cancels preparation")
	_check(apt.actors[&"streamer"].path.is_empty(), "year end clears path")
	_check(not ending.step_tick(), "year end refuses further ticks")
	if failed == 0: print("T2 integration test passed")
	test_finished.emit(failed == 0)

func _check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failed += 1
