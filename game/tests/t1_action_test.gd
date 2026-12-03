extends Node

const ActionCatalogScript = preload("res://core/simulation/action_catalog.gd")
const ActionDefScript = preload("res://core/simulation/action_def.gd")
const ActionExecutorScript = preload("res://core/simulation/action_executor.gd")
const ActionInstanceScript = preload("res://core/simulation/action_instance.gd")
const ActionSchedulerScript = preload("res://core/simulation/action_scheduler.gd")
const CharacterStateScript = preload("res://core/state/character_state.gd")
const ResourceReservationsScript = preload("res://core/simulation/resource_reservations.gd")
const ScheduleEntryScript = preload("res://core/simulation/schedule_entry.gd")
const SimulationEngineScript = preload("res://core/simulation/simulation_engine.gd")
const GameClockScript = preload("res://core/clock/game_clock.gd")

signal test_finished(passed: bool)

var _recursive_engine: SimulationEngineScript
var _recursive_attempt: bool = true


func _ready() -> void:
	if not _test_executor_lifecycle():
		return
	if not _test_scheduler_contention_and_joint_actions():
		return
	if not _test_schedule_occurrences():
		return
	if not _test_wait_expiration_and_atomic_reservations():
		return
	if not _test_engine_commands_and_determinism():
		return
	print("T1 action and scheduler tests passed")
	test_finished.emit(true)


func _test_executor_lifecycle() -> bool:
	var definitions = ActionCatalogScript.make_default_definitions()
	var state: CharacterStateScript = CharacterStateScript.new()
	state.actor_id = &"streamer"
	var characters: Dictionary[StringName, CharacterStateScript] = {&"streamer": state}
	var executor = ActionExecutorScript.new(definitions)
	var instance: ActionInstanceScript = ActionInstanceScript.new()
	instance.instance_id = 1
	instance.definition_id = &"rest"
	instance.participants = [&"streamer"]
	if not _check(executor.try_start(instance, 0), "Pending action should start once"):
		return false
	for tick: int in range(6):
		if not _check(executor.step(instance, characters), "Running action should advance"):
			return false
	if not _check(instance.status == ActionInstanceScript.Status.COMPLETED, "30-minute action should finish after six ticks"):
		return false
	if not _check(instance.finished_at == 30, "Completion timestamp should include all six intervals"):
		return false
	if not _check(not executor.try_start(instance, 30), "Terminal action must not restart"):
		return false
	if not _check(not executor.cancel(instance, 30, &"again"), "Completed action cannot be canceled"):
		return false
	if not _check(is_equal_approx(state.energy, 84.8), "Rest effect should be applied once per tick"):
		return false

	var canceled: ActionInstanceScript = ActionInstanceScript.new()
	canceled.instance_id = 2
	canceled.definition_id = &"rest"
	canceled.participants = [&"streamer"]
	if not _check(executor.try_start(canceled, 30), "Second action should start"):
		return false
	if not _check(executor.cancel(canceled, 35, &"player"), "Running action should cancel"):
		return false
	if not _check(not executor.step(canceled, characters), "Canceled action must not progress"):
		return false
	return _check(
		not executor.try_start(canceled, 35),
		"Canceled action must remain terminal"
	)


func _test_scheduler_contention_and_joint_actions() -> bool:
	var definitions = ActionCatalogScript.make_default_definitions()
	var characters := _make_characters()
	var scheduler = ActionSchedulerScript.new(definitions, characters)
	if not _check(scheduler.enqueue_action([&"streamer"], &"use_shared_pc", 0), "First shared-PC request should queue"):
		return false
	if not _check(scheduler.enqueue_action([&"artist"], &"use_shared_pc", 0), "Second shared-PC request should queue"):
		return false
	var starts: Array[Dictionary] = scheduler.try_start_ready_actions(0)
	if not _check(starts.size() == 1, "Only one action can reserve the shared PC"):
		return false
	if not _check(scheduler.is_actor_busy(&"streamer"), "First equal-priority request should win deterministically"):
		return false
	if not _check(not scheduler.is_actor_busy(&"artist"), "Losing actor must remain idle"):
		return false
	var held_id: int = scheduler.get_running_instance_id(&"streamer")
	if not _check(not scheduler.cancel_action(held_id + 100, 5).size(), "Unknown instance cancellation should fail"):
		return false
	if not _check(not scheduler.cancel_action(held_id, 5).is_empty(), "Running shared-PC action should cancel"):
		return false
	starts = scheduler.try_start_ready_actions(5)
	if not _check(starts.size() == 1 and scheduler.is_actor_busy(&"artist"), "Released resource should start the waiting actor"):
		return false
	var pending_cancel: Dictionary = scheduler.cancel_actor_action(&"artist", 10, &"player")
	if not _check(
		pending_cancel.get("type") == &"action_canceled" or pending_cancel.get("type") == &"action_request_canceled",
		"Actor cancellation should apply to a running or pending action"
	):
		return false

	var joint_scheduler = ActionSchedulerScript.new(definitions, _make_characters())
	if not _check(joint_scheduler.enqueue_action([&"streamer", &"artist"], &"together", 0), "Joint action should queue"):
		return false
	starts = joint_scheduler.try_start_ready_actions(0)
	if not _check(starts.size() == 1, "Joint action should start as one instance"):
		return false
	if not _check(
		joint_scheduler.get_running_instance_id(&"streamer") == joint_scheduler.get_running_instance_id(&"artist"),
		"Both actors must reference the same joint instance"
	):
		return false
	if not _check(
		joint_scheduler.enqueue_action([&"streamer"], &"together", 0) == false,
		"Wrong participant count must be rejected"
	):
		return false
	return _check(
		joint_scheduler.cancel_actor_action(&"artist", 5, &"player").size() > 0
			and not joint_scheduler.is_actor_busy(&"streamer"),
		"Canceling either participant must release the joint action for both"
	)


func _test_schedule_occurrences() -> bool:
	var scheduler = ActionSchedulerScript.new(
		ActionCatalogScript.make_default_definitions(),
		_make_characters()
	)
	var entry: ScheduleEntryScript = ScheduleEntryScript.new()
	entry.schedule_id = &"monday_rest"
	entry.weekdays = [0]
	entry.start_minute_of_day = 0
	entry.action_id = &"rest"
	entry.participants = [&"streamer"]
	entry.miss_policy = ScheduleEntryScript.MissPolicy.WAIT
	if not _check(scheduler.add_schedule_entry(entry), "Valid schedule should be accepted"):
		return false
	if not _check(scheduler.resolve_due(0, 0, 0).is_empty(), "First due schedule should queue without rejection"):
		return false
	if not _check(scheduler.resolve_due(0, 0, 0).is_empty(), "Same occurrence must not be queued twice"):
		return false
	if not _check(scheduler.try_start_ready_actions(0).size() == 1, "Due schedule should start when available"):
		return false
	if not _check(scheduler.resolve_due(10080, 7, 0).is_empty(), "Next Monday should create a new occurrence"):
		return false
	return _check(
		scheduler.has_pending_request_for_actor(&"streamer"),
		"Next week's action should wait behind the running instance"
	)


func _test_wait_expiration_and_atomic_reservations() -> bool:
	var definitions = ActionCatalogScript.make_default_definitions()
	var scheduler = ActionSchedulerScript.new(definitions, _make_characters())
	scheduler.enqueue_action([&"streamer"], &"rest", 0)
	if not _check(scheduler.try_start_ready_actions(0).size() == 1, "Blocking action should start"):
		return false
	var waiting_entry: ScheduleEntryScript = ScheduleEntryScript.new()
	waiting_entry.schedule_id = &"wait_then_miss"
	waiting_entry.weekdays = [0]
	waiting_entry.action_id = &"rest"
	waiting_entry.participants = [&"streamer"]
	waiting_entry.miss_policy = ScheduleEntryScript.MissPolicy.WAIT
	waiting_entry.wait_limit_minutes = 10
	if not _check(scheduler.add_schedule_entry(waiting_entry), "WAIT schedule should be valid"):
		return false
	scheduler.resolve_due(0, 0, 0)
	var missed: Array[Dictionary] = scheduler.try_start_ready_actions(10)
	if not _check(
		missed.size() == 1 and missed[0]["type"] == &"schedule_missed",
		"WAIT schedule should record a miss at its deadline"
	):
		return false

	var joint_definition: ActionDefScript = ActionDefScript.new()
	joint_definition.action_id = &"joint_resources"
	joint_definition.duration_minutes = 5
	joint_definition.participant_count = 2
	joint_definition.allowed_actor_ids = [&"streamer", &"artist"]
	joint_definition.resource_ids = [&"available_a", &"blocked_b"]
	definitions[&"joint_resources"] = joint_definition
	var reservations = ResourceReservationsScript.new()
	if not _check(reservations.try_reserve([&"blocked_b"], 99), "Test resource should be occupied"):
		return false
	var joint_scheduler = ActionSchedulerScript.new(definitions, _make_characters(), reservations)
	if not _check(
		joint_scheduler.enqueue_action([&"streamer", &"artist"], &"joint_resources", 0),
		"Joint action request should queue"
	):
		return false
	if not _check(joint_scheduler.try_start_ready_actions(0).is_empty(), "Blocked joint action must not partly start"):
		return false
	if not _check(
		reservations.is_reserved(&"blocked_b")
			and not reservations.is_reserved(&"available_a")
			and not joint_scheduler.is_actor_busy(&"streamer")
			and not joint_scheduler.is_actor_busy(&"artist"),
		"Failed reservation must leave every requested resource and actor untouched"
	):
		return false
	reservations.release_owned_by(99)
	if not _check(joint_scheduler.try_start_ready_actions(5).size() == 1, "Joint action should start after all resources are free"):
		return false
	var joint_id: int = joint_scheduler.get_running_instance_id(&"streamer")
	if not _check(
		reservations.get_owner(&"available_a") == joint_id
			and reservations.get_owner(&"blocked_b") == joint_id,
		"All joint resources should be owned by one instance"
	):
		return false
	if not _check(
		not joint_scheduler.cancel_actor_action(&"streamer", 10, &"player").is_empty(),
		"Canceling one participant should terminate the joint action"
	):
		return false
	return _check(
		not reservations.is_reserved(&"available_a")
			and not reservations.is_reserved(&"blocked_b"),
		"Joint cancellation should release all resources"
	)


func _test_engine_commands_and_determinism() -> bool:
	var first = SimulationEngineScript.new()
	var second = SimulationEngineScript.new()
	for engine in [first, second]:
		if not _check(engine.submit_command({"type": &"set_autonomy", "enabled": false}), "Autonomy setting should queue"):
			return false
		if not _check(
			engine.submit_command({
				"type": &"start_action",
				"actor_ids": [&"streamer", &"artist"],
				"action_id": &"together"
			}),
			"Joint action command should queue"
		):
			return false
		if not _check(engine.get_elapsed_minutes() == 0, "Submitting commands must not advance time"):
			return false
	for tick: int in range(6):
		if not _check(first.step_tick() and second.step_tick(), "Engine should advance deterministically"):
			return false
	var first_snapshot: Dictionary = first.get_snapshot()
	var second_snapshot: Dictionary = second.get_snapshot()
	if not _check(first_snapshot == second_snapshot, "Identical command histories should produce identical snapshots"):
		return false
	if not _check(
		first_snapshot["clock"]["elapsed_minutes"] == 30,
		"Six successful ticks should advance exactly thirty game minutes"
	):
		return false
	if not _check(
		first_snapshot["event_counts"].get(&"action_completed", 0) == 1,
		"Joint action should complete once"
	):
		return false
	var recursive_engine = SimulationEngineScript.new()
	_recursive_engine = recursive_engine
	_recursive_attempt = true
	recursive_engine.submit_command({"type": &"set_autonomy", "enabled": false})
	recursive_engine.tick_committed.connect(_on_recursive_tick)
	if not _check(recursive_engine.step_tick(), "Initial non-recursive Tick should succeed"):
		return false
	if not _check(not _recursive_attempt, "Tick callbacks must not recursively advance the engine"):
		return false
	if not _check(
		recursive_engine.get_elapsed_minutes() == GameClockScript.TICK_MINUTES,
		"Recursive Tick rejection must preserve one-step time semantics"
	):
		return false
	var before: Dictionary = first.get_snapshot()
	if not _check(first.step_tick(), "Active engine should accept another tick"):
		return false
	return _check(
		first.get_snapshot()["clock"]["elapsed_minutes"] == before["clock"]["elapsed_minutes"] + 5,
		"Each accepted tick should advance time exactly once"
	)


func _make_characters() -> Dictionary[StringName, CharacterStateScript]:
	var result: Dictionary[StringName, CharacterStateScript] = {}
	for actor_id: StringName in [&"streamer", &"artist"]:
		var state: CharacterStateScript = CharacterStateScript.new()
		state.actor_id = actor_id
		result[actor_id] = state
	return result


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _on_recursive_tick(_snapshot: Dictionary, _events: Array) -> void:
	_recursive_attempt = _recursive_engine.step_tick()


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)
