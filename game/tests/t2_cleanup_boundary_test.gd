extends Node
## 集成边界：年度终止、双人行动取消及途中路径失效必须释放双方路径和资源。
signal test_finished(passed: bool)
const Grid = preload("res://core/spatial/grid_model.gd")
const Apartment = preload("res://core/spatial/apartment_state.gd")
const Actor = preload("res://core/spatial/actor_spatial_state.gd")
const Furniture = preload("res://core/spatial/furniture_def.gd")
const Instance = preload("res://core/spatial/furniture_instance.gd")
const Slot = preload("res://core/spatial/interaction_slot_def.gd")
const Port = preload("res://core/spatial/spatial_action_port.gd")
const SimEngine = preload("res://core/simulation/simulation_engine.gd")
const Clock = preload("res://core/clock/game_clock.gd")
var failures: int = 0

func _ready() -> void:
	_test_year_end_preparing()
	_test_year_end_running()
	_test_joint_cancel()
	_test_joint_path_failure()
	if failures == 0: print("T2 integration cleanup boundaries passed")
	test_finished.emit(failures == 0)

func _fixture(minute: int, close: bool = false) -> Dictionary:
	var grid = Grid.new(20, 5)
	var apt = Apartment.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = Actor.new(&"streamer", Vector2i(12, 1) if close else Vector2i(0, 0))
	apt.actors[&"artist"] = Actor.new(&"artist", Vector2i(13, 1) if close else Vector2i(0, 1))
	var furniture = Furniture.new()
	furniture.type_id = &"sofa"
	furniture.footprint.append(Vector2i.ZERO)
	for index in range(2):
		var slot = Slot.new()
		slot.slot_id = StringName("slot_%d" % index)
		slot.offset = Vector2i(index, 1)
		slot.capabilities.append(&"together_slot")
		slot.capabilities.append(&"sleep_slot")
		furniture.slots.append(slot)
	apt.definitions[furniture.type_id] = furniture
	var instance = Instance.new(&"sofa_1", &"sofa", Vector2i(12, 0))
	apt.furniture[instance.instance_id] = instance
	grid.set_occupancy(instance.occupied_cells(furniture), instance.instance_id, true)
	var engine = SimEngine.new(Clock.new(minute))
	engine.set_spatial_port(Port.new(apt))
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	return {"engine": engine, "apartment": apt, "grid": grid}

func _start(engine, action: StringName, actors: Array) -> void:
	engine.submit_command({"type": &"start_action", "actor_ids": actors, "action_id": action})

func _check_clean(fixture: Dictionary, label: String) -> void:
	var snapshot: Dictionary = fixture.engine.get_snapshot()
	_check(snapshot.scheduler.resource_owners.is_empty(), label + ": resources released")
	_check(snapshot.scheduler.running_actions.is_empty(), label + ": no running actions")
	for actor in fixture.apartment.actors.values():
		_check(actor.path.is_empty(), label + ": path cleared")
		_check(actor.target_cell == actor.cell, label + ": target reset")

func _test_year_end_preparing() -> void:
	var fixture := _fixture(Clock.END_MINUTE - 5)
	_start(fixture.engine, &"together", [&"streamer", &"artist"])
	fixture.engine.step_tick()
	_check(fixture.engine.is_finished(), "preparing: year ended")
	_check(fixture.engine.get_snapshot().event_counts.get(&"action_preparing", 0) == 1, "preparing: action was in transit before year end")
	_check_clean(fixture, "preparing year end")
	_check(fixture.engine.get_snapshot().event_counts.get(&"year_finished", 0) == 1, "preparing: exactly one year event")

func _test_year_end_running() -> void:
	var fixture := _fixture(Clock.END_MINUTE - 10, true)
	_start(fixture.engine, &"together", [&"streamer", &"artist"])
	fixture.engine.step_tick()
	var before: Dictionary = fixture.engine.get_snapshot()
	_check(before.scheduler.resource_owners.size() == 2, "running: two slots reserved")
	_check(before.scheduler.running_actions.size() == 1, "running: joint action active")
	_check(before.event_counts.get(&"action_started", 0) == 1, "running: action executed before year end")
	fixture.engine.step_tick()
	_check(fixture.engine.is_finished(), "running: year ended")
	_check_clean(fixture, "running year end")
	_check(fixture.engine.get_snapshot().event_counts.get(&"year_finished", 0) == 1, "running: exactly one year event")

func _test_joint_cancel() -> void:
	var fixture := _fixture(0)
	_start(fixture.engine, &"together", [&"streamer", &"artist"])
	fixture.engine.step_tick()
	_check(fixture.engine.get_snapshot().scheduler.resource_owners.size() == 2, "joint cancel: both slots reserved")
	fixture.engine.submit_command({"type": &"cancel_actor_action", "actor_id": &"streamer"})
	fixture.engine.step_tick()
	_check_clean(fixture, "joint cancel")

func _test_joint_path_failure() -> void:
	var fixture := _fixture(0)
	_start(fixture.engine, &"together", [&"streamer", &"artist"])
	fixture.engine.step_tick()
	_check(fixture.engine.get_snapshot().scheduler.resource_owners.size() == 2, "path failure: both slots reserved")
	# 模拟布局提交后的通行变化；将墙横跨地图且推进 revision。
	for y in range(5): fixture.grid.set_wall(Vector2i(5, y), true)
	fixture.grid.revision += 1
	fixture.engine.step_tick()
	_check_clean(fixture, "joint path failure")
	_check(fixture.engine.get_snapshot().event_counts.get(&"action_failed", 0) == 1, "path failure emits one failure")

func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1
