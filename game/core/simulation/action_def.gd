class_name ActionDef
extends Resource

const GameClockScript = preload("res://core/clock/game_clock.gd")
const CharacterStateScript = preload("res://core/state/character_state.gd")

@export var action_id: StringName
@export var required_capability: StringName = &""
@export var duration_minutes: int = 30
@export var participant_count: int = 1
@export var resource_ids: Array[StringName] = []
@export var allowed_actor_ids: Array[StringName] = []
@export var effect_per_tick: Dictionary = {}
@export var utility_category: StringName


func validate() -> bool:
	if action_id == &"":
		return _reject("Action ID cannot be empty.")
	if duration_minutes <= 0 or duration_minutes % GameClockScript.TICK_MINUTES != 0:
		return _reject("Action duration must be a positive multiple of the simulation tick.")
	if participant_count <= 0:
		return _reject("Action participant count must be positive.")
	if not _unique_ids(resource_ids) or not _unique_ids(allowed_actor_ids):
		return _reject("Action resource and actor IDs must be unique.")
	if not allowed_actor_ids.is_empty() and allowed_actor_ids.size() < participant_count:
		return _reject("Action has fewer allowed actors than required participants.")

	for raw_key: Variant in effect_per_tick:
		if typeof(raw_key) != TYPE_STRING and typeof(raw_key) != TYPE_STRING_NAME:
			return _reject("Action effect keys must be character stat IDs.")
		var key: StringName = StringName(raw_key)
		if not CharacterStateScript.STAT_KEYS.has(key):
			return _reject("Action effect contains an unknown character stat.")
		var raw_value: Variant = effect_per_tick[raw_key]
		if (typeof(raw_value) != TYPE_INT and typeof(raw_value) != TYPE_FLOAT) \
				or not is_finite(float(raw_value)):
			return _reject("Action effect values must be finite numbers.")
	return true


func snapshot() -> Dictionary:
	return {
		"action_id": action_id,
		"required_capability": required_capability,
		"duration_minutes": duration_minutes,
		"participant_count": participant_count,
		"resource_ids": resource_ids.duplicate(),
		"allowed_actor_ids": allowed_actor_ids.duplicate(),
		"effect_per_tick": effect_per_tick.duplicate(true),
		"utility_category": utility_category
	}


func _unique_ids(ids: Array[StringName]) -> bool:
	var seen: Dictionary = {}
	for id: StringName in ids:
		if id == &"" or seen.has(id):
			return false
		seen[id] = true
	return true


func _reject(message: String) -> bool:
	push_error("Invalid ActionDef '%s': %s" % [action_id, message])
	return false
