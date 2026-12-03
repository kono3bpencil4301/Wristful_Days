class_name SimulationEngine
extends RefCounted

signal tick_committed(snapshot: Dictionary, events: Array)
signal command_submitted

const GameClockScript = preload("res://core/clock/game_clock.gd")
const CharacterStateScript = preload("res://core/state/character_state.gd")
const ActionCatalogScript = preload("res://core/simulation/action_catalog.gd")
const ActionDefScript = preload("res://core/simulation/action_def.gd")
const ActionSchedulerScript = preload("res://core/simulation/action_scheduler.gd")
const UtilityAIScript = preload("res://core/simulation/utility_ai.gd")
const ScheduleEntryScript = preload("res://core/simulation/schedule_entry.gd")
const PersonaBuildScript = preload("res://core/state/persona_build.gd")

const ACTORS: Array[StringName] = [&"streamer", &"artist"]
const MAX_EVENT_HISTORY: int = 256
const BASE_NEEDS_DELTA: Dictionary = {
	"hunger": 0.2
}

var _clock: GameClockScript
var _characters: Dictionary[StringName, CharacterStateScript] = {}
var _definitions: Dictionary[StringName, ActionDefScript] = {}
var _personas: Dictionary[StringName, PersonaBuildScript] = {}
var _scheduler: ActionSchedulerScript
var _spatial_port = null
var _utility_ai: UtilityAIScript
var _autonomy_enabled: bool = true
var _commands: Array[Dictionary] = []
var _command_history: Array[Dictionary] = []
var _seen_command_ids: Dictionary[StringName, bool] = {}
var _event_history: Array[Dictionary] = []
var _event_counts: Dictionary[StringName, int] = {}
var _next_command_sequence: int = 1
var _next_event_id: int = 1
var _ticks_completed: int = 0
var _is_stepping: bool = false


func _init(
	clock: GameClockScript = null,
	characters: Dictionary[StringName, CharacterStateScript] = {},
	definitions: Dictionary[StringName, ActionDefScript] = {},
	personas: Dictionary[StringName, PersonaBuildScript] = {}
) -> void:
	_clock = clock if clock != null else GameClockScript.new()
	_characters = _copy_character_states(characters)
	_definitions = _copy_action_definitions(definitions)
	if _definitions.is_empty():
		_definitions = ActionCatalogScript.make_default_definitions()
	_personas = _copy_personas(personas)
	_scheduler = ActionSchedulerScript.new(_definitions, _characters)
	_utility_ai = UtilityAIScript.new(_definitions, _personas)


func set_spatial_port(port) -> void:
	_spatial_port = port
	_scheduler.set_spatial_port(port)


func submit_command(command: Dictionary) -> bool:
	if is_finished():
		push_error("Cannot submit a command after the simulation has finished.")
		return false
	var command_type: StringName = StringName(command.get("type", &""))
	if not _is_supported_command(command_type):
		push_error("Unsupported simulation command type: %s." % command_type)
		return false
	var requested_id: StringName = StringName(command.get("command_id", &""))
	if requested_id != &"" and _seen_command_ids.has(requested_id):
		push_error("Duplicate simulation command ID: %s." % requested_id)
		return false
	if not _validate_command_shape(command_type, command):
		push_error("Invalid simulation command payload for type: %s." % command_type)
		return false

	var command_id: StringName = requested_id
	if command_id == &"":
		command_id = StringName("command_%08d" % _next_command_sequence)
	var queued_command: Dictionary = command.duplicate(true)
	queued_command["type"] = command_type
	queued_command["command_id"] = command_id
	queued_command["sequence"] = _next_command_sequence
	if command_type == &"start_action":
		queued_command["actor_ids"] = _as_actor_ids(command["actor_ids"])
		queued_command["action_id"] = StringName(command["action_id"])
	elif command_type == &"cancel_actor_action":
		queued_command["actor_id"] = StringName(command["actor_id"])
	elif command_type == &"remove_schedule_entry":
		queued_command["schedule_id"] = StringName(command["schedule_id"])
	elif command_type == &"add_schedule_entry":
		queued_command["entry"] = command["entry"].copy()
	_seen_command_ids[command_id] = true
	_commands.append(queued_command)
	_command_history.append(queued_command.duplicate(true))
	_next_command_sequence += 1
	command_submitted.emit()
	return true


func step_tick() -> bool:
	if _is_stepping:
		push_warning("SimulationEngine rejected a recursive Tick request from a callback.")
		return false
	_is_stepping = true
	var stepped: bool = _perform_tick()
	_is_stepping = false
	return stepped


func _perform_tick() -> bool:
	if is_finished():
		return false
	var now_minute: int = _clock.get_elapsed_minutes()
	var tick_events: Array[Dictionary] = []
	_process_commands(now_minute, tick_events)
	_append_events(tick_events, _scheduler.activate_prepared(now_minute))

	var calendar: Dictionary = _clock.get_calendar()
	var day_index: int = _clock.get_day_index()
	_append_events(tick_events, _scheduler.resolve_due(
		now_minute,
		day_index,
		int(calendar["weekday"])
	))
	_enqueue_autonomy(now_minute)
	_append_events(tick_events, _scheduler.try_start_ready_actions(now_minute))
	if not _apply_base_needs():
		_record_event(tick_events, &"simulation_error", now_minute, [], 0, {
			"reason": &"base_needs_rejected"
		})
		return false
	_append_events(tick_events, _scheduler.step_running(now_minute, _characters))

	var previous_calendar: Dictionary = _clock.get_calendar()
	var previous_day_index: int = _clock.get_day_index()
	if not _clock.advance_tick():
		return false
	_ticks_completed += 1
	var new_minute: int = _clock.get_elapsed_minutes()
	if _clock.is_finished():
		_append_events(tick_events, _scheduler.cancel_all(new_minute, &"year_finished"))
		_record_event(tick_events, &"year_finished", new_minute, [], 0, {})
	else:
		var current_calendar: Dictionary = _clock.get_calendar()
		if _clock.get_day_index() != previous_day_index:
			_record_event(tick_events, &"day_changed", new_minute, [], 0, {
				"calendar": current_calendar.duplicate()
			})
		if previous_calendar["month"] != current_calendar["month"]:
			_record_event(tick_events, &"month_changed", new_minute, [], 0, {
				"calendar": current_calendar.duplicate()
			})

	_store_and_emit(tick_events)
	return true


func get_snapshot() -> Dictionary:
	var character_snapshots: Dictionary[StringName, Dictionary] = {}
	var persona_snapshots: Dictionary[StringName, Dictionary] = {}
	for actor_id: StringName in _characters:
		character_snapshots[actor_id] = _characters[actor_id].snapshot()
		persona_snapshots[actor_id] = _personas[actor_id].snapshot()
	return {
		"clock": {
			"elapsed_minutes": _clock.get_elapsed_minutes(),
			"calendar": _clock.get_calendar().duplicate(),
			"finished": _clock.is_finished(),
			"ticks_completed": _ticks_completed
		},
		"characters": character_snapshots,
		"personas": persona_snapshots,
		"scheduler": _scheduler.get_snapshot(),
		"spatial": _spatial_port.snapshot() if _spatial_port != null else {},
		"autonomy_enabled": _autonomy_enabled,
		"event_counts": _event_counts.duplicate(),
		"recent_events": _copy_event_history()
	}


func is_finished() -> bool:
	return _clock.is_finished()


func both_sleeping() -> bool:
	return _scheduler.both_sleeping()


func get_elapsed_minutes() -> int:
	return _clock.get_elapsed_minutes()


func get_recent_events() -> Array[Dictionary]:
	return _copy_event_history()


func get_command_history() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for command: Dictionary in _command_history:
		var snapshot: Dictionary = command.duplicate(true)
		if command.get("type") == &"add_schedule_entry":
			snapshot["entry"] = command["entry"].snapshot()
		result.append(snapshot)
	return result


func get_character_snapshot(actor_id: StringName) -> Dictionary:
	if not _characters.has(actor_id):
		return {}
	return _characters[actor_id].snapshot()


func is_actor_busy(actor_id: StringName) -> bool:
	return _scheduler.is_actor_busy(actor_id)


func get_running_action_id(actor_id: StringName) -> StringName:
	return _scheduler.get_running_action_id(actor_id)


func get_running_instance_id(actor_id: StringName) -> int:
	return _scheduler.get_running_instance_id(actor_id)


func get_action_duration_minutes(action_id: StringName) -> int:
	if not _definitions.has(action_id):
		return 0
	return _definitions[action_id].duration_minutes


func get_action_participant_count(action_id: StringName) -> int:
	if not _definitions.has(action_id):
		return 0
	return _definitions[action_id].participant_count


func _process_commands(now_minute: int, events: Array[Dictionary]) -> void:
	for command: Dictionary in _commands:
		var command_id: StringName = command["command_id"]
		var command_type: StringName = command["type"]
		var accepted: bool = false
		match command_type:
			&"start_action":
				accepted = _scheduler.enqueue_action(
					command["actor_ids"],
					command["action_id"],
					now_minute,
					int(command.get("priority", 100)),
					&"player"
				)
			&"cancel_action":
				var canceled: Dictionary = _scheduler.cancel_action(
					int(command["instance_id"]),
					now_minute,
					&"player"
				)
				if not canceled.is_empty():
					_append_event(events, canceled)
					accepted = true
			&"cancel_actor_action":
				var canceled_actor: Dictionary = _scheduler.cancel_actor_action(
					command["actor_id"],
					now_minute,
					&"player"
				)
				if not canceled_actor.is_empty():
					_append_event(events, canceled_actor)
					accepted = true
			&"add_schedule_entry":
				accepted = _scheduler.add_schedule_entry(command["entry"])
			&"remove_schedule_entry":
				accepted = _scheduler.remove_schedule_entry(command["schedule_id"])
			&"place_furniture":
				if _spatial_port != null:
					var result: Dictionary = _spatial_port.apply_placement(command["placement"])
					accepted = result.get("ok", false)
					var event_type: StringName = &"layout_changed" if accepted else &"placement_rejected"
					_record_event(events, event_type, now_minute, [], 0, result)
			&"set_autonomy":
				_autonomy_enabled = command["enabled"]
				accepted = true
		_record_event(events, &"command_resolved", now_minute, [], 0, {
			"command_id": command_id,
			"command_type": command_type,
			"accepted": accepted
		})
	_commands.clear()


func _enqueue_autonomy(now_minute: int) -> void:
	if not _autonomy_enabled:
		return
	var calendar: Dictionary = _clock.get_calendar()
	for actor_id: StringName in ACTORS:
		if not _characters.has(actor_id) or _scheduler.is_actor_busy(actor_id):
			continue
		if _scheduler.has_pending_request_for_actor(actor_id):
			continue
		var feasible: Array[StringName] = _scheduler.get_feasible_action_ids(actor_id)
		if feasible.is_empty():
			continue
		var context: Dictionary = {
			"actor_id": actor_id,
			"character": _characters[actor_id].snapshot(),
			"minute_of_day": int(calendar["hour"]) * 60 + int(calendar["minute"])
		}
		var action_id: StringName = _utility_ai.choose_action(context, feasible)
		if action_id == &"":
			continue
		var definition: ActionDefScript = _definitions[action_id]
		var participants: Array[StringName] = [actor_id]
		if definition.participant_count > 1:
			for candidate: StringName in ACTORS:
				if candidate != actor_id and not _scheduler.is_actor_busy(candidate) \
						and not _scheduler.has_pending_request_for_actor(candidate):
					participants.append(candidate)
					break
		if participants.size() == definition.participant_count:
			_scheduler.enqueue_action(participants, action_id, now_minute, 10, &"autonomy")


func _apply_base_needs() -> bool:
	for actor_id: StringName in ACTORS:
		if not _characters.has(actor_id):
			continue
		var delta: Dictionary = BASE_NEEDS_DELTA.duplicate()
		if not _scheduler.is_actor_sleeping(actor_id):
			delta["energy"] = -0.1
		if not _characters[actor_id].apply_delta(delta):
			return false
	return true


func _validate_command_shape(command_type: StringName, command: Dictionary) -> bool:
	match command_type:
		&"start_action":
			return command.has("actor_ids") and command["actor_ids"] is Array \
				and _as_actor_ids(command["actor_ids"]).size() == command["actor_ids"].size() \
				and command.get("action_id", &"") != &""
		&"cancel_action":
			return int(command.get("instance_id", 0)) > 0
		&"cancel_actor_action":
			return _characters.has(StringName(command.get("actor_id", &"")))
		&"add_schedule_entry":
			return command.get("entry") is ScheduleEntryScript and command["entry"].is_valid()
		&"remove_schedule_entry":
			return command.get("schedule_id", &"") != &""
		&"set_autonomy":
			return typeof(command.get("enabled")) == TYPE_BOOL
		&"place_furniture":
			return _spatial_port != null and command.get("placement") is Dictionary
	return false


func _is_supported_command(command_type: StringName) -> bool:
	return command_type in [
		&"start_action",
		&"cancel_action",
		&"cancel_actor_action",
		&"add_schedule_entry",
		&"remove_schedule_entry",
		&"set_autonomy",
		&"place_furniture"
	]


func _as_actor_ids(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for value: Variant in values:
		if typeof(value) != TYPE_STRING and typeof(value) != TYPE_STRING_NAME:
			return []
		result.append(StringName(value))
	return result


func _copy_character_states(
	source: Dictionary[StringName, CharacterStateScript]
) -> Dictionary[StringName, CharacterStateScript]:
	var result: Dictionary[StringName, CharacterStateScript] = {}
	for actor_id: StringName in source:
		assert(ACTORS.has(actor_id), "Character ID is not a supported T1 actor.")
	for actor_id: StringName in ACTORS:
		var state: CharacterStateScript = CharacterStateScript.new()
		state.actor_id = actor_id
		if source.has(actor_id):
			var source_state: CharacterStateScript = source[actor_id]
			assert(source_state != null, "Character state cannot be null.")
			state.energy = source_state.energy
			state.hunger = source_state.hunger
			state.mood = source_state.mood
			state.wrist_fatigue = source_state.wrist_fatigue
		result[actor_id] = state
	return result


func _copy_action_definitions(
	source: Dictionary[StringName, ActionDefScript]
) -> Dictionary[StringName, ActionDefScript]:
	var result: Dictionary[StringName, ActionDefScript] = {}
	for action_id: StringName in source:
		var definition: ActionDefScript = source[action_id].duplicate(true) as ActionDefScript
		assert(definition != null, "Action definition could not be copied.")
		assert(definition.action_id == action_id, "Action definition key must match its stable ID.")
		assert(definition.validate(), "Invalid action definition: %s." % action_id)
		result[action_id] = definition
	return result


func _copy_personas(
	source: Dictionary[StringName, PersonaBuildScript]
) -> Dictionary[StringName, PersonaBuildScript]:
	var result: Dictionary[StringName, PersonaBuildScript] = {}
	for actor_id: StringName in ACTORS:
		if source.has(actor_id):
			assert(source[actor_id] != null, "PersonaBuild cannot be null.")
			result[actor_id] = source[actor_id].copy()
		else:
			result[actor_id] = PersonaBuildScript.new()
	for actor_id: StringName in source:
		assert(ACTORS.has(actor_id), "Persona ID is not a supported T1 actor.")
	return result


func _append_events(target: Array[Dictionary], events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		_append_event(target, event)


func _append_event(target: Array[Dictionary], event: Dictionary) -> void:
	_record_event(
		target,
		event["type"],
		int(event["minute"]),
		event["actor_ids"],
		int(event["instance_id"]),
		event["payload"]
	)


func _record_event(
	target: Array[Dictionary],
	event_type: StringName,
	minute: int,
	actor_ids: Array,
	instance_id: int,
	payload: Dictionary
) -> void:
	var event: Dictionary = {
		"event_id": _next_event_id,
		"minute": minute,
		"type": event_type,
		"actor_ids": actor_ids.duplicate(),
		"instance_id": instance_id,
		"payload": payload.duplicate(true)
	}
	_next_event_id += 1
	target.append(event)
	_event_counts[event_type] = _event_counts.get(event_type, 0) + 1


func _store_and_emit(events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		_event_history.append(event.duplicate(true))
	while _event_history.size() > MAX_EVENT_HISTORY:
		_event_history.pop_front()
	if not tick_committed.get_connections().is_empty():
		var emitted_events: Array = events.duplicate(true)
		tick_committed.emit(get_snapshot(), emitted_events)


func _copy_event_history() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: Dictionary in _event_history:
		result.append(event.duplicate(true))
	return result
