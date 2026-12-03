extends Node

const SimulationControllerScript = preload("res://core/simulation/simulation_controller.gd")
const SimulationEngineScript = preload("res://core/simulation/simulation_engine.gd")
const GameClockScript = preload("res://core/clock/game_clock.gd")

signal test_finished(passed: bool)


func _ready() -> void:
	if not _test_accumulator_pause_and_speed():
		return
	if not _test_sleep_fast_forward_and_command_interrupt():
		return
	if not _test_sleep_fast_forward_matches_tick_replay():
		return
	if not _test_tick_budget_keeps_backlog():
		return
	print("T1 controller tests passed")
	test_finished.emit(true)


func _test_accumulator_pause_and_speed() -> bool:
	var one_x_engine = SimulationEngineScript.new()
	one_x_engine.submit_command({"type": &"set_autonomy", "enabled": false})
	var one_x_controller = SimulationControllerScript.new()
	one_x_controller.set_engine(one_x_engine)
	add_child(one_x_controller)
	one_x_controller._process(1.9)
	if not _check(one_x_engine.get_elapsed_minutes() == 0, "1.9 seconds at 1x should not complete a tick"):
		return false
	one_x_controller._process(0.1)
	if not _check(one_x_engine.get_elapsed_minutes() == 5, "The remaining 0.1 seconds should complete one tick"):
		return false
	one_x_controller.set_paused(true)
	one_x_controller._process(10.0)
	if not _check(one_x_engine.get_elapsed_minutes() == 5, "Paused time must not advance the simulation"):
		return false
	one_x_controller.set_paused(false)
	one_x_controller._process(2.0)
	if not _check(one_x_engine.get_elapsed_minutes() == 10, "Resuming must not catch up paused time"):
		return false
	one_x_controller.queue_free()

	var four_second_engine = SimulationEngineScript.new()
	four_second_engine.submit_command({"type": &"set_autonomy", "enabled": false})
	var four_second_controller = SimulationControllerScript.new()
	four_second_controller.set_engine(four_second_engine)
	four_second_controller.set_speed(1)
	add_child(four_second_controller)
	four_second_controller._process(4.0)

	var two_x_engine = SimulationEngineScript.new()
	two_x_engine.submit_command({"type": &"set_autonomy", "enabled": false})
	var two_x_controller = SimulationControllerScript.new()
	two_x_controller.set_engine(two_x_engine)
	if not _check(two_x_controller.set_speed(2), "2x speed should be supported"):
		return false
	if not _check(two_x_controller.set_speed(8), "8x speed should be supported"):
		return false
	two_x_controller.set_speed(2)
	add_child(two_x_controller)
	two_x_controller._process(2.0)
	var equivalent: bool = (
		four_second_engine.get_elapsed_minutes() == 10
		and two_x_engine.get_elapsed_minutes() == 10
	)
	four_second_controller.queue_free()
	two_x_controller.queue_free()
	return _check(equivalent, "1x over four seconds and 2x over two seconds should both run two ticks")


func _test_sleep_fast_forward_and_command_interrupt() -> bool:
	var engine = SimulationEngineScript.new()
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	engine.submit_command({
		"type": &"start_action",
		"actor_ids": [&"streamer"],
		"action_id": &"sleep"
	})
	engine.submit_command({
		"type": &"start_action",
		"actor_ids": [&"artist"],
		"action_id": &"sleep"
	})
	if not _check(engine.step_tick() and engine.both_sleeping(), "Sleep fast-forward requires both running sleep actions"):
		return false
	var controller = SimulationControllerScript.new()
	controller.set_engine(engine)
	add_child(controller)
	if not _check(controller.is_sleep_fast_forward_active(), "Both sleepers should enable automatic fast-forward"):
		return false
	if not _check(controller.get_effective_speed() == 32, "Sleep acceleration should use the configured multiplier"):
		return false
	controller._process(2.0)
	if not _check(engine.get_elapsed_minutes() == 165, "Two real seconds during sleep should process 32 ticks"):
		return false
	if not _check(
		engine.submit_command({
			"type": &"cancel_actor_action",
			"actor_id": &"streamer"
		}),
		"Wake/cancel command should queue during sleep"
	):
		return false
	if not _check(controller.get_effective_speed() == 1, "A pending command should immediately leave sleep acceleration"):
		return false
	controller._process(2.0)
	if not _check(not engine.both_sleeping(), "Canceling one sleeper should disable the shared multiplier"):
		return false
	controller.set_paused(true)
	var elapsed_before_step: int = engine.get_elapsed_minutes()
	if not _check(controller.step_once(), "Manual single-step should work while paused"):
		return false
	var advanced: bool = engine.get_elapsed_minutes() == elapsed_before_step + 5
	controller.queue_free()
	return _check(advanced, "Manual step should advance exactly one tick")


func _test_sleep_fast_forward_matches_tick_replay() -> bool:
	var slow_engine = _make_sleeping_engine()
	if not _check(slow_engine.step_tick(), "Manual fixture should start both sleep actions"):
		return false
	for tick: int in range(95):
		if not _check(slow_engine.step_tick(), "Manual sleep replay should keep advancing"):
			return false

	var fast_engine = _make_sleeping_engine()
	if not _check(fast_engine.step_tick(), "Fast-forward fixture should start both sleep actions"):
		return false
	var controller = SimulationControllerScript.new()
	controller.set_engine(fast_engine)
	add_child(controller)
	if not _check(controller.get_effective_speed() == 32, "Sleep replay should activate the configured multiplier"):
		return false
	controller._process(5.9375)
	controller._process(0.0)
	var fast_snapshot: Dictionary = fast_engine.get_snapshot()
	var slow_snapshot: Dictionary = slow_engine.get_snapshot()
	if not _check(
		fast_engine.get_elapsed_minutes() == 1860,
		"Fast-forward should process 95 post-start ticks; got minute %d" % fast_engine.get_elapsed_minutes()
	):
		return false
	if not _check(
		fast_snapshot["event_counts"].get(&"day_changed", 0) == 1,
		"Fast-forward should preserve the midnight event"
	):
		return false
	controller.queue_free()
	if not _check(
		is_equal_approx(controller.get_pending_real_seconds(), 0.0),
		"Sleep replay should process its retained time budget"
	):
		return false
	if not _check(
		fast_snapshot["clock"] == slow_snapshot["clock"],
		"Fast-forward and manual replay should end at the same clock state"
	):
		return false
	if not _check(
		fast_snapshot["characters"] == slow_snapshot["characters"],
		"Fast-forward and manual replay should end with identical character state"
	):
		return false
	if not _check(
		fast_snapshot["scheduler"] == slow_snapshot["scheduler"],
		"Fast-forward and manual replay should end with identical action/resource state"
	):
		return false
	if not _check(
		fast_snapshot["event_counts"] == slow_snapshot["event_counts"],
		"Fast-forward should preserve event counts"
	):
		return false

	var single_sleeper = SimulationEngineScript.new()
	single_sleeper.submit_command({"type": &"set_autonomy", "enabled": false})
	single_sleeper.submit_command({
		"type": &"start_action",
		"actor_ids": [&"streamer"],
		"action_id": &"sleep"
	})
	if not _check(single_sleeper.step_tick(), "Single-sleeper fixture should start"):
		return false
	var single_controller = SimulationControllerScript.new()
	single_controller.set_engine(single_sleeper)
	add_child(single_controller)
	var stays_at_base_speed: bool = single_controller.get_effective_speed() == 1
	single_controller.queue_free()
	return _check(stays_at_base_speed, "One sleeping actor must not accelerate world time")


func _test_tick_budget_keeps_backlog() -> bool:
	var engine = SimulationEngineScript.new()
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	var controller = SimulationControllerScript.new()
	controller.set_engine(engine)
	add_child(controller)
	controller._process(200.0)
	if not _check(engine.get_elapsed_minutes() == 320, "One frame should respect the 64-tick budget"):
		return false
	if not _check(is_equal_approx(controller.get_pending_real_seconds(), 72.0), "Unprocessed real time must be retained"):
		return false
	controller._process(0.0)
	var caught_up: bool = (
		engine.get_elapsed_minutes() == 500
		and is_equal_approx(controller.get_pending_real_seconds(), 0.0)
	)
	controller.queue_free()
	return _check(caught_up, "Retained real-time debt should process on later frames")


func _make_sleeping_engine() -> SimulationEngineScript:
	var engine = SimulationEngineScript.new(GameClockScript.new(1380))
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	for actor_id: StringName in [&"streamer", &"artist"]:
		engine.submit_command({
			"type": &"start_action",
			"actor_ids": [actor_id],
			"action_id": &"sleep"
		})
	return engine


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)
