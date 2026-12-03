extends Node

const GameClockScript = preload("res://core/clock/game_clock.gd")
const SimulationEngineScript = preload("res://core/simulation/simulation_engine.gd")

signal test_finished(passed: bool)


func _ready() -> void:
	if not _test_terminal_clock_and_action_cleanup():
		return
	if not _test_full_year_invariants():
		return
	print("T1 full-year tests passed: 105120 ticks, 364 days, 11 months, 1 year end")
	test_finished.emit(true)


func _test_terminal_clock_and_action_cleanup() -> bool:
	var final_minute: int = GameClockScript.END_MINUTE - GameClockScript.TICK_MINUTES
	var clock = GameClockScript.new(final_minute)
	var engine = SimulationEngineScript.new(clock)
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	engine.submit_command({
		"type": &"start_action",
		"actor_ids": [&"streamer"],
		"action_id": &"sleep"
	})
	if not _check(engine.step_tick(), "Final year tick should be accepted"):
		return false
	var snapshot: Dictionary = engine.get_snapshot()
	if not _check(snapshot["clock"]["finished"], "The final tick should finish the year"):
		return false
	if not _check(snapshot["scheduler"]["running_actions"].is_empty(), "Year end should cancel active actions"):
		return false
	if not _check(snapshot["scheduler"]["resource_owners"].is_empty(), "Year end should release all reservations"):
		return false
	if not _check(snapshot["event_counts"].get(&"year_finished", 0) == 1, "Year end should be emitted once"):
		return false
	if not _check(
		snapshot["event_counts"].get(&"day_changed", 0) == 0
			and snapshot["event_counts"].get(&"month_changed", 0) == 0,
		"Terminal transition must not emit normal day or month events"
	):
		return false
	if not _check(snapshot["event_counts"].get(&"action_canceled", 0) == 1, "Running action should be canceled at year end"):
		return false
	var before: Dictionary = engine.get_snapshot()
	if not _check(not engine.step_tick(), "Finished engine must reject further ticks"):
		return false
	return _check(engine.get_snapshot() == before, "Rejected terminal tick must not mutate state")


func _test_full_year_invariants() -> bool:
	var engine = SimulationEngineScript.new()
	if not _check(
		engine.submit_command({"type": &"set_autonomy", "enabled": false}),
		"Full-year fixture should disable autonomy deterministically"
	):
		return false
	var previous_minute: int = 0
	for tick_index: int in range(105120):
		if not engine.step_tick():
			return _fail_with_result("Engine stopped early at tick %d" % tick_index)
		var current_minute: int = engine.get_elapsed_minutes()
		if current_minute != previous_minute + GameClockScript.TICK_MINUTES:
			return _fail_with_result("Clock skipped or repeated a tick at iteration %d" % tick_index)
		previous_minute = current_minute
		for actor_id: StringName in [&"streamer", &"artist"]:
			var state: Dictionary = engine.get_character_snapshot(actor_id)
			if not _is_valid_stat(state["energy"]) or not _is_valid_stat(state["hunger"]) \
					or not _is_valid_stat(state["mood"]) or not _is_valid_stat(state["wrist_fatigue"]):
				return _fail_with_result("Character state escaped its finite bounds at tick %d" % tick_index)

	var snapshot: Dictionary = engine.get_snapshot()
	var counts: Dictionary = snapshot["event_counts"]
	if not _check(snapshot["clock"]["elapsed_minutes"] == GameClockScript.END_MINUTE, "Year should end at minute 525600"):
		return false
	if not _check(snapshot["clock"]["ticks_completed"] == 105120, "Year should contain exactly 105120 ticks"):
		return false
	if not _check(counts.get(&"day_changed", 0) == 364, "Year should emit 364 non-terminal day changes"):
		return false
	if not _check(counts.get(&"month_changed", 0) == 11, "Year should emit 11 non-terminal month changes"):
		return false
	if not _check(counts.get(&"year_finished", 0) == 1, "Year should emit exactly one terminal event"):
		return false
	if not _check(snapshot["scheduler"]["running_actions"].is_empty(), "No action should remain active"):
		return false
	if not _check(snapshot["scheduler"]["resource_owners"].is_empty(), "No resource should remain reserved"):
		return false
	var event_ids: Dictionary = {}
	for event: Dictionary in snapshot["recent_events"]:
		if event_ids.has(event["event_id"]):
			return _fail_with_result("Event IDs should be unique")
		event_ids[event["event_id"]] = true
	var finished_snapshot: Dictionary = engine.get_snapshot()
	if not _check(not engine.step_tick(), "Year-finished engine should refuse another tick"):
		return false
	return _check(engine.get_snapshot() == finished_snapshot, "Terminal state must remain frozen")


func _is_valid_stat(value: float) -> bool:
	return is_finite(value) and value >= 0.0 and value <= 100.0


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)


func _fail_with_result(message: String) -> bool:
	_fail(message)
	return false
