class_name ScheduleEntry
extends RefCounted

enum MissPolicy {
	SKIP,
	WAIT
}

var schedule_id: StringName
var weekdays: Array[int] = []
var start_minute_of_day: int = 0
var action_id: StringName
var participants: Array[StringName] = []
var priority: int = 50
var miss_policy: MissPolicy = MissPolicy.SKIP
var wait_limit_minutes: int = 60


func is_valid() -> bool:
	if schedule_id == &"" or action_id == &"" or participants.is_empty():
		return false
	if start_minute_of_day < 0 or start_minute_of_day > 1435 or start_minute_of_day % 5 != 0:
		return false
	if wait_limit_minutes < 0 or wait_limit_minutes % 5 != 0:
		return false
	if weekdays.is_empty():
		return false
	var seen_days: Dictionary = {}
	for weekday: int in weekdays:
		if weekday < 0 or weekday > 6 or seen_days.has(weekday):
			return false
		seen_days[weekday] = true
	var seen_actors: Dictionary = {}
	for actor_id: StringName in participants:
		if actor_id == &"" or seen_actors.has(actor_id):
			return false
		seen_actors[actor_id] = true
	return true


func copy() -> ScheduleEntry:
	var result: ScheduleEntry = ScheduleEntry.new()
	result.schedule_id = schedule_id
	result.weekdays = weekdays.duplicate()
	result.start_minute_of_day = start_minute_of_day
	result.action_id = action_id
	result.participants = participants.duplicate()
	result.priority = priority
	result.miss_policy = miss_policy
	result.wait_limit_minutes = wait_limit_minutes
	return result


func snapshot() -> Dictionary:
	return {
		"schedule_id": schedule_id,
		"weekdays": weekdays.duplicate(),
		"start_minute_of_day": start_minute_of_day,
		"action_id": action_id,
		"participants": participants.duplicate(),
		"priority": priority,
		"miss_policy": miss_policy,
		"wait_limit_minutes": wait_limit_minutes
	}
