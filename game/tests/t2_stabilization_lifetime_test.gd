extends Node
## 验证终止行动被回收，同时旧 ID 的公开取消语义和重演保持不变。
signal test_finished(passed: bool)
var failures: int = 0

func _ready() -> void:
	var first := _scenario()
	var second := _scenario()
	_check(first == second, "terminal cleanup must preserve deterministic replay")
	if failures == 0: print("T2.11 terminal action lifetime passed")
	test_finished.emit(failures == 0)

func _scenario() -> Dictionary:
	var engine := SimulationEngine.new()
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	engine.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"rest"})
	engine.step_tick()
	var completed_id: int = engine.get_running_instance_id(&"streamer")
	_check(completed_id > 0, "rest started")
	for i: int in range(5): engine.step_tick()
	_check(engine.get_running_instance_id(&"streamer") == 0, "rest completes")
	_check(not engine._scheduler._instances.has(completed_id), "completed instance reclaimed")
	_check(engine._scheduler.cancel_action(completed_id, 30).is_empty(), "completed ID cannot be canceled")

	engine.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	engine.step_tick()
	var canceled_id: int = engine.get_running_instance_id(&"streamer")
	_check(canceled_id > completed_id, "next action ID increases")
	engine.submit_command({"type": &"cancel_actor_action", "actor_id": &"streamer"})
	engine.step_tick()
	_check(not engine._scheduler._instances.has(canceled_id), "canceled instance reclaimed")
	_check(engine._scheduler.cancel_action(canceled_id, 40).is_empty(), "canceled ID cannot be canceled again")

	var grid := GridModel.new(12, 4)
	var apartment := ApartmentState.new(grid, Vector2i.ZERO)
	apartment.actors[&"streamer"] = ActorSpatialState.new(&"streamer", Vector2i.ZERO)
	var bed := FurnitureDef.new()
	bed.type_id = &"bed"
	bed.footprint = [Vector2i.ZERO]
	var slot := InteractionSlotDef.new()
	slot.slot_id = &"sleep"
	slot.offset = Vector2i(0, 1)
	slot.capabilities = [&"sleep_slot"]
	bed.slots = [slot]
	apartment.definitions[bed.type_id] = bed
	apartment.furniture[&"bed"] = FurnitureInstance.new(&"bed", &"bed", Vector2i(9, 0))
	engine.set_spatial_port(SpatialActionPort.new(apartment))
	engine.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"sleep"})
	engine.step_tick()
	var failed_id: int = engine.get_running_instance_id(&"streamer")
	_check(failed_id > canceled_id, "failed fixture enters preparation")
	for y: int in range(4): grid.set_wall(Vector2i(5, y), true)
	grid.revision += 1
	engine.step_tick()
	_check(engine.get_snapshot().event_counts.get(&"action_failed", 0) == 1, "path failure emits once")
	_check(not engine._scheduler._instances.has(failed_id), "failed instance reclaimed")
	_check(engine._scheduler.cancel_action(failed_id, 50).is_empty(), "failed ID cannot be canceled")
	_check(engine._scheduler._instances.is_empty(), "no ended instances remain")
	_check(engine.get_snapshot().scheduler.resource_owners.is_empty(), "resource locks released")
	return {"snapshot": engine.get_snapshot(), "commands": engine.get_command_history()}

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
