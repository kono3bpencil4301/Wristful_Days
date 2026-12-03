class_name UtilityAI
extends RefCounted

const ActionDefScript = preload("res://core/simulation/action_def.gd")
const PersonaBuildScript = preload("res://core/state/persona_build.gd")
const MAX_PERSONA_BIAS: float = 0.15

var _definitions: Dictionary[StringName, ActionDefScript] = {}
var _personas: Dictionary[StringName, PersonaBuildScript] = {}


func _init(
	definitions: Dictionary[StringName, ActionDefScript],
	personas: Dictionary[StringName, PersonaBuildScript] = {}
) -> void:
	_definitions = definitions.duplicate()
	_personas = personas.duplicate()


func score_action(action_id: StringName, context: Dictionary) -> float:
	if not _definitions.has(action_id):
		return 0.0
	var definition: ActionDefScript = _definitions[action_id]
	var actor_id: StringName = StringName(context.get("actor_id", &""))
	var stats: Dictionary = context.get("character", {})
	var energy: float = clampf(float(stats.get("energy", 0.0)), 0.0, 100.0)
	var hunger: float = clampf(float(stats.get("hunger", 0.0)), 0.0, 100.0)
	var mood: float = clampf(float(stats.get("mood", 0.0)), 0.0, 100.0)
	var wrist_fatigue: float = clampf(float(stats.get("wrist_fatigue", 0.0)), 0.0, 100.0)
	var minute_of_day: int = int(context.get("minute_of_day", 0))
	var night_factor: float = 1.0 if minute_of_day >= 1320 or minute_of_day < 360 else 0.0
	var base_score: float = 0.0

	match definition.utility_category:
		&"eat":
			base_score = 0.9 * hunger / 100.0
		&"sleep":
			base_score = 0.65 * (1.0 - energy / 100.0) + 0.25 * night_factor
		&"rest":
			base_score = 0.55 * wrist_fatigue / 100.0 + 0.3 * (1.0 - energy / 100.0)
		&"work":
			base_score = 0.4 * energy / 100.0 + 0.2 * (1.0 - wrist_fatigue / 100.0)
		&"together":
			base_score = 0.35 * (1.0 - mood / 100.0) + 0.15

	var persona_bias: float = 0.0
	if _personas.has(actor_id):
		persona_bias = _personas[actor_id].get_action_bias(action_id, context)
	return clampf(base_score + clampf(persona_bias, -MAX_PERSONA_BIAS, MAX_PERSONA_BIAS), 0.0, 1.0)


func choose_action(context: Dictionary, feasible_action_ids: Array[StringName]) -> StringName:
	var sorted_ids: Array[StringName] = feasible_action_ids.duplicate()
	sorted_ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var chosen_id: StringName = &""
	var highest_score: float = -1.0
	for action_id: StringName in sorted_ids:
		var score: float = score_action(action_id, context)
		if score > highest_score:
			highest_score = score
			chosen_id = action_id
	return chosen_id
