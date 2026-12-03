class_name ActionCatalog
extends RefCounted

const ActionDefScript = preload("res://core/simulation/action_def.gd")


static func make_default_definitions() -> Dictionary[StringName, ActionDefScript]:
	var definitions: Dictionary[StringName, ActionDefScript] = {}
	_add(definitions, &"sleep", 480, 1, [], [&"streamer", &"artist"], {
		"energy": 1.5,
		"wrist_fatigue": -1.0
	}, &"sleep")
	_add(definitions, &"rest", 30, 1, [], [&"streamer", &"artist"], {
		"energy": 0.8,
		"wrist_fatigue": -1.0
	}, &"rest")
	_add(definitions, &"eat", 20, 1, [], [&"streamer", &"artist"], {
		"hunger": -10.0
	}, &"eat")
	_add(definitions, &"train", 30, 1, [&"streamer_pc"], [&"streamer"], {
		"energy": -0.4,
		"wrist_fatigue": 0.6
	}, &"work")
	_add(definitions, &"stream", 60, 1, [&"streamer_pc"], [&"streamer"], {
		"energy": -0.5,
		"wrist_fatigue": 0.7
	}, &"work")
	_add(definitions, &"draw", 60, 1, [&"artist_tablet"], [&"artist"], {
		"energy": -0.4,
		"wrist_fatigue": 0.6
	}, &"work")
	_add(definitions, &"practice", 30, 1, [&"artist_tablet"], [&"artist"], {
		"energy": -0.3,
		"wrist_fatigue": 0.5
	}, &"work")
	_add(definitions, &"together", 30, 2, [], [&"streamer", &"artist"], {
		"mood": 0.8
	}, &"together")
	_add(definitions, &"use_shared_pc", 30, 1, [&"shared_pc"], [&"streamer", &"artist"], {
		"energy": -0.3,
		"wrist_fatigue": 0.3
	}, &"work")
	var capabilities: Dictionary = {&"sleep": &"sleep_slot", &"rest": &"rest_slot", &"eat": &"eat_slot", &"train": &"stream_workstation", &"stream": &"stream_workstation", &"draw": &"draw_workstation", &"practice": &"draw_workstation", &"together": &"together_slot", &"use_shared_pc": &"shared_workstation"}
	for id in capabilities:
		definitions[id].required_capability = capabilities[id]
	return definitions


static func _add(
	definitions: Dictionary[StringName, ActionDefScript],
	action_id: StringName,
	duration_minutes: int,
	participant_count: int,
	resource_ids: Array[StringName],
	allowed_actor_ids: Array[StringName],
	effect_per_tick: Dictionary,
	utility_category: StringName
) -> void:
	var definition: ActionDefScript = ActionDefScript.new()
	definition.action_id = action_id
	definition.duration_minutes = duration_minutes
	definition.participant_count = participant_count
	definition.resource_ids = resource_ids
	definition.allowed_actor_ids = allowed_actor_ids
	definition.effect_per_tick = effect_per_tick
	definition.utility_category = utility_category
	definitions[action_id] = definition
