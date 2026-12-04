class_name ActionScheduler
extends RefCounted

const ActionDefScript = preload("res://core/simulation/action_def.gd")
const ActionInstanceScript = preload("res://core/simulation/action_instance.gd")
const ActionExecutorScript = preload("res://core/simulation/action_executor.gd")
const ResourceReservationsScript = preload("res://core/simulation/resource_reservations.gd")
const ScheduleEntryScript = preload("res://core/simulation/schedule_entry.gd")
const GameClockScript = preload("res://core/clock/game_clock.gd")
const CharacterStateScript = preload("res://core/state/character_state.gd")
const ACTORS: Array[StringName] = [&"streamer", &"artist"]

var _definitions: Dictionary[StringName, ActionDefScript] = {}
var _characters: Dictionary[StringName, CharacterStateScript] = {}
var _executor: ActionExecutorScript
var _reservations: ResourceReservationsScript
var _instances: Dictionary[int, ActionInstanceScript] = {}
var _running_by_actor: Dictionary[StringName, int] = {}
var _requests: Array[Dictionary] = []
var _schedules: Array[ScheduleEntryScript] = []
var _occurrences: Dictionary[StringName, bool] = {}
var _spatial_port = null
var _next_request_id: int = 1
var _next_instance_id: int = 1


func _init(
	definitions: Dictionary[StringName, ActionDefScript],
	characters: Dictionary[StringName, CharacterStateScript],
	reservations: ResourceReservationsScript = null
) -> void:
	_definitions = definitions.duplicate()
	_characters = characters.duplicate()
	_executor = ActionExecutorScript.new(_definitions)
	_reservations = reservations if reservations != null else ResourceReservationsScript.new()


func set_spatial_port(port) -> void:
	_spatial_port = port
	if port != null: port.bind_reservations(_reservations)


func enqueue_action(
	actor_ids: Array[StringName],
	action_id: StringName,
	now_minute: int,
	priority: int = 100,
	source: StringName = &"player"
) -> bool:
	if not _is_valid_action_request(actor_ids, action_id):
		return false
	return _append_request(actor_ids, action_id, now_minute, priority, source, -1, -1, &"")


func add_schedule_entry(entry: ScheduleEntryScript) -> bool:
	if entry == null or not entry.is_valid() or not _is_valid_action_request(entry.participants, entry.action_id):
		return false
	for existing: ScheduleEntryScript in _schedules:
		if existing.schedule_id == entry.schedule_id:
			return false
	_schedules.append(entry.copy())
	return true


func remove_schedule_entry(schedule_id: StringName) -> bool:
	for index: int in range(_schedules.size()):
		if _schedules[index].schedule_id == schedule_id:
			_schedules.remove_at(index)
			return true
	return false


func resolve_due(now_minute: int, day_index: int, weekday: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var minute_of_day: int = now_minute % GameClockScript.MINUTES_PER_DAY
	for entry: ScheduleEntryScript in _sorted_schedules():
		if entry.start_minute_of_day != minute_of_day or not entry.weekdays.has(weekday):
			continue
		var occurrence_id: StringName = StringName(
			"%s:%d:%d" % [entry.schedule_id, day_index, entry.start_minute_of_day]
		)
		if _occurrences.has(occurrence_id):
			continue
		_occurrences[occurrence_id] = true
		var deadline: int = -1
		if entry.miss_policy == ScheduleEntryScript.MissPolicy.WAIT:
			deadline = now_minute + entry.wait_limit_minutes
		if not _append_request(
			entry.participants,
			entry.action_id,
			now_minute,
			entry.priority,
			&"schedule",
			entry.miss_policy,
			deadline,
			occurrence_id
		):
			events.append(_event(
				&"schedule_rejected",
				now_minute,
				entry.participants,
				0,
				{"schedule_id": entry.schedule_id}
			))
	return events


func try_start_ready_actions(now_minute: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var retained: Array[Dictionary] = []
	for request: Dictionary in _sorted_requests():
		var source: StringName = request["source"]
		var miss_policy: int = request["miss_policy"]
		var deadline: int = request["deadline"]
		var actors: Array[StringName] = request["actor_ids"]
		var action_id: StringName = request["action_id"]
		var definition: ActionDefScript = _definitions[action_id]
		if not _can_start(actors, definition):
			request["block_reason"] = _get_block_reason(actors, definition)
			if source == &"schedule" and (
					miss_policy == ScheduleEntryScript.MissPolicy.SKIP
					or (
						miss_policy == ScheduleEntryScript.MissPolicy.WAIT
						and now_minute >= deadline
					)
			):
				var reason: StringName = &"conflict"
				if miss_policy == ScheduleEntryScript.MissPolicy.WAIT:
					reason = &"wait_expired"
				events.append(_miss_event(request, now_minute, reason))
			else:
				retained.append(request)
			continue

		var instance: ActionInstanceScript = ActionInstanceScript.new()
		instance.instance_id = _next_instance_id
		instance.definition_id = action_id
		instance.participants = actors.duplicate()
		var plan: Dictionary = {}
		var resources: Array[StringName] = definition.resource_ids.duplicate()
		if _spatial_port != null and definition.required_capability != &"":
			plan = _spatial_port.plan(actors, definition, _reservations)
			if not plan.get("ok", false):
				retained.append(request)
				continue
			for choice in plan.assignments:
				var id: StringName = choice.resource
				if not resources.has(id): resources.append(id)
				instance.spatial_resources.append(id)
				var device: StringName = choice.get("device", &"")
				if device != &"" and not resources.has(device):
					resources.append(device)
					instance.spatial_resources.append(device)
		if not _reservations.try_reserve(resources, instance.instance_id):
			retained.append(request)
			continue
		instance.accepted_at = now_minute
		if not plan.is_empty():
			if not _spatial_port.begin_preparation(plan):
				_reservations.release_owned_by(instance.instance_id)
				retained.append(request)
				continue
			if not _spatial_port.all_arrived(actors):
				instance.status = ActionInstanceScript.Status.PREPARING
		if instance.status == ActionInstanceScript.Status.PENDING and not _executor.try_start(instance, now_minute):
			_reservations.release_owned_by(instance.instance_id)
			retained.append(request)
			continue

		_next_instance_id += 1
		_instances[instance.instance_id] = instance
		for actor_id: StringName in actors:
			_running_by_actor[actor_id] = instance.instance_id
		var event_type: StringName = &"action_preparing" if instance.status == ActionInstanceScript.Status.PREPARING else &"action_started"
		events.append(_event(
			event_type,
			now_minute,
			actors,
			instance.instance_id,
			{"action_id": action_id, "source": source}
		))
	_requests = retained
	return events


func activate_prepared(now_minute: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var ids: Array[int] = _active_instance_ids()
	for id: int in ids:
		var instance: ActionInstanceScript = _instances[id]
		if instance.status == ActionInstanceScript.Status.PREPARING and _spatial_port.all_arrived(instance.participants):
			if _executor.try_start(instance, now_minute):
				events.append(_event(&"action_started", now_minute, instance.participants, id, {"action_id": instance.definition_id}))
	return events


func step_running(
	now_minute: int,
	characters: Dictionary[StringName, CharacterStateScript]
) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var instance_ids: Array[int] = _active_instance_ids()
	for instance_id: int in instance_ids:
		var instance: ActionInstanceScript = _instances[instance_id]
		if instance.status == ActionInstanceScript.Status.PREPARING:
			var movement_result: Dictionary = _spatial_port.step_preparation(instance.participants)
			instance.preparation_minutes += GameClockScript.TICK_MINUTES
			if not movement_result.get("ok", false):
				_executor.fail(instance, movement_result.get("reason", &"path_failed"), now_minute + GameClockScript.TICK_MINUTES)
				_release_instance(instance)
				events.append(_event(&"action_failed", now_minute + GameClockScript.TICK_MINUTES, instance.participants, instance_id, {"action_id": instance.definition_id, "reason": instance.finish_reason}))
			else:
				for actor_id in movement_result.arrived:
					events.append(_event(&"actor_arrived", now_minute + GameClockScript.TICK_MINUTES, [actor_id], instance_id, {}))
			continue
		if instance.status != ActionInstanceScript.Status.RUNNING:
			continue
		if not _executor.step(instance, characters):
			if instance.status == ActionInstanceScript.Status.FAILED:
				_release_instance(instance)
				events.append(_event(
					&"action_failed",
					now_minute + GameClockScript.TICK_MINUTES,
					instance.participants,
					instance_id,
					{"action_id": instance.definition_id, "reason": instance.finish_reason}
				))
			continue
		if instance.status == ActionInstanceScript.Status.COMPLETED:
			_release_instance(instance)
			events.append(_event(
				&"action_completed",
				now_minute + GameClockScript.TICK_MINUTES,
				instance.participants,
				instance_id,
				{"action_id": instance.definition_id}
			))
	return events


func cancel_action(instance_id: int, now_minute: int, reason: StringName = &"canceled") -> Dictionary:
	if not _instances.has(instance_id):
		return {}
	var instance: ActionInstanceScript = _instances[instance_id]
	if not _executor.cancel(instance, now_minute, reason):
		return {}
	_release_instance(instance)
	return _event(
		&"action_canceled",
		now_minute,
		instance.participants,
		instance_id,
		{"action_id": instance.definition_id, "reason": reason}
	)


func cancel_actor_action(actor_id: StringName, now_minute: int, reason: StringName) -> Dictionary:
	if _running_by_actor.has(actor_id):
		return cancel_action(_running_by_actor[actor_id], now_minute, reason)
	for index: int in range(_requests.size()):
		var request: Dictionary = _requests[index]
		if not request["actor_ids"].has(actor_id):
			continue
		_requests.remove_at(index)
		return _event(
			&"action_request_canceled",
			now_minute,
			request["actor_ids"],
			0,
			{
				"request_id": request["request_id"],
				"action_id": request["action_id"],
				"reason": reason
			}
		)
	return {}


func cancel_all(now_minute: int, reason: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var instance_ids: Array[int] = _active_instance_ids()
	for instance_id: int in instance_ids:
		var event: Dictionary = cancel_action(instance_id, now_minute, reason)
		if not event.is_empty():
			events.append(event)
	_requests.clear()
	return events


func is_actor_busy(actor_id: StringName) -> bool:
	return _running_by_actor.has(actor_id)


func is_actor_sleeping(actor_id: StringName) -> bool:
	if not _running_by_actor.has(actor_id):
		return false
	var instance: ActionInstanceScript = _instances[_running_by_actor[actor_id]]
	return instance.status == ActionInstanceScript.Status.RUNNING and instance.definition_id == &"sleep"


func both_sleeping() -> bool:
	return is_actor_sleeping(&"streamer") and is_actor_sleeping(&"artist")


func get_running_instance_id(actor_id: StringName) -> int:
	return _running_by_actor.get(actor_id, 0)


func get_running_action_id(actor_id: StringName) -> StringName:
	if not _running_by_actor.has(actor_id):
		return &""
	return _instances[_running_by_actor[actor_id]].definition_id


func has_pending_request_for_actor(actor_id: StringName) -> bool:
	for request: Dictionary in _requests:
		if request["actor_ids"].has(actor_id):
			return true
	return false


func get_feasible_action_ids(actor_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if is_actor_busy(actor_id) or not _characters.has(actor_id):
		return result
	var action_ids: Array[StringName] = _definitions.keys()
	action_ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for action_id: StringName in action_ids:
		var definition: ActionDefScript = _definitions[action_id]
		var character: CharacterStateScript = _characters[actor_id]
		if definition.utility_category == &"work" and (
				character.energy <= CharacterStateScript.MIN_STAT_VALUE
				or character.wrist_fatigue >= CharacterStateScript.MAX_STAT_VALUE
		):
			continue
		var participants: Array[StringName] = _feasible_participants(actor_id, definition)
		if participants.size() != definition.participant_count:
			continue
		if _can_start(participants, definition):
			result.append(action_id)
	return result


func get_snapshot() -> Dictionary:
	var running: Array[Dictionary] = []
	var instance_ids: Array[int] = _active_instance_ids()
	for instance_id: int in instance_ids:
		var instance: ActionInstanceScript = _instances[instance_id]
		if instance.status == ActionInstanceScript.Status.RUNNING or instance.status == ActionInstanceScript.Status.PREPARING:
			running.append(instance.snapshot())
	var schedules: Array[Dictionary] = []
	for entry: ScheduleEntryScript in _sorted_schedules():
		schedules.append(entry.snapshot())
	var requests: Array[Dictionary] = []
	for request: Dictionary in _sorted_requests():
		requests.append({
			"request_id": request["request_id"],
			"action_id": request["action_id"],
			"actor_ids": request["actor_ids"].duplicate(),
			"source": request["source"],
			"priority": request["priority"],
			"requested_at": request["requested_at"],
			"deadline": request["deadline"],
			"block_reason": request.get("block_reason", &"")
		})
	return {
		"running_actions": running,
		"pending_requests": requests,
		"resource_owners": _reservations.snapshot(),
		"actor_running_instances": _running_by_actor.duplicate(),
		"schedules": schedules
	}


func _append_request(
	actor_ids: Array[StringName],
	action_id: StringName,
	now_minute: int,
	priority: int,
	source: StringName,
	miss_policy: int,
	deadline: int,
	occurrence_id: StringName
) -> bool:
	if not _is_valid_action_request(actor_ids, action_id):
		return false
	var normalized_actors: Array[StringName] = actor_ids.duplicate()
	normalized_actors.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	_requests.append({
		"request_id": _next_request_id,
		"actor_ids": normalized_actors,
		"action_id": action_id,
		"priority": priority,
		"source": source,
		"requested_at": now_minute,
		"miss_policy": miss_policy,
		"deadline": deadline,
		"occurrence_id": occurrence_id
	})
	_next_request_id += 1
	return true


func _is_valid_action_request(actor_ids: Array[StringName], action_id: StringName) -> bool:
	if not _definitions.has(action_id):
		return false
	var definition: ActionDefScript = _definitions[action_id]
	if not definition.validate() or actor_ids.size() != definition.participant_count:
		return false
	var seen: Dictionary = {}
	for actor_id: StringName in actor_ids:
		if not _characters.has(actor_id) or seen.has(actor_id):
			return false
		if not definition.allowed_actor_ids.is_empty() and not definition.allowed_actor_ids.has(actor_id):
			return false
		seen[actor_id] = true
	return true


func _can_start(actor_ids: Array[StringName], definition: ActionDefScript) -> bool:
	for actor_id: StringName in actor_ids:
		if is_actor_busy(actor_id):
			return false
	if not _reservations.can_reserve(definition.resource_ids, 2147483647): return false
	if _spatial_port != null and definition.required_capability != &"":
		return _spatial_port.plan(actor_ids, definition, _reservations).get("ok", false)
	return true


func _get_block_reason(actor_ids: Array[StringName], definition: ActionDefScript) -> StringName:
	for actor_id: StringName in actor_ids:
		if is_actor_busy(actor_id):
			return &"actor_busy"
	if not _reservations.can_reserve(definition.resource_ids, 2147483647):
		return &"resource_busy"
	if _spatial_port != null and definition.required_capability != &"":
		var plan: Dictionary = _spatial_port.plan(actor_ids, definition, _reservations)
		if not plan.get("ok", false):
			return StringName(plan.get("reason", &"spatial_unavailable"))
	return &"unknown"


func _feasible_participants(actor_id: StringName, definition: ActionDefScript) -> Array[StringName]:
	var result: Array[StringName] = [actor_id]
	if definition.participant_count == 1:
		return result
	for candidate: StringName in ACTORS:
		if candidate == actor_id or not _characters.has(candidate) or is_actor_busy(candidate):
			continue
		if not definition.allowed_actor_ids.is_empty() and not definition.allowed_actor_ids.has(candidate):
			continue
		result.append(candidate)
		if result.size() == definition.participant_count:
			return result
	result.clear()
	return result


func _release_instance(instance: ActionInstanceScript) -> void:
	if _spatial_port != null and not instance.spatial_resources.is_empty():
		_spatial_port.clear_preparation(instance.participants)
	_reservations.release_owned_by(instance.instance_id)
	for actor_id: StringName in instance.participants:
		if _running_by_actor.get(actor_id, 0) == instance.instance_id:
			_running_by_actor.erase(actor_id)
	# 终结结果已经转为事件；旧 ID 的重复取消仍返回空，避免保留全部历史实例。
	_instances.erase(instance.instance_id)


func _miss_event(request: Dictionary, now_minute: int, reason: StringName) -> Dictionary:
	return _event(
		&"schedule_missed",
		now_minute,
		request["actor_ids"],
		0,
		{
			"action_id": request["action_id"],
			"occurrence_id": request["occurrence_id"],
			"reason": reason
		}
	)


func _event(
	event_type: StringName,
	minute: int,
	actor_ids: Array[StringName],
	instance_id: int,
	payload: Dictionary
) -> Dictionary:
	return {
		"type": event_type,
		"minute": minute,
		"actor_ids": actor_ids.duplicate(),
		"instance_id": instance_id,
		"payload": payload.duplicate(true)
	}


func _sorted_requests() -> Array[Dictionary]:
	var result: Array[Dictionary] = _requests.duplicate()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["priority"] != b["priority"]:
			return a["priority"] > b["priority"]
		return a["request_id"] < b["request_id"]
	)
	return result


func _sorted_schedules() -> Array[ScheduleEntryScript]:
	var result: Array[ScheduleEntryScript] = _schedules.duplicate()
	result.sort_custom(func(a: ScheduleEntryScript, b: ScheduleEntryScript) -> bool:
		return String(a.schedule_id) < String(b.schedule_id)
	)
	return result


# 每位角色最多认领一个实例；联合行动须去重，再排序以保持原有结算顺序。
func _active_instance_ids() -> Array[int]:
	var seen: Dictionary = {}
	var ids: Array[int] = []
	for id: int in _running_by_actor.values():
		if not seen.has(id):
			seen[id] = true
			ids.append(id)
	ids.sort()
	return ids
