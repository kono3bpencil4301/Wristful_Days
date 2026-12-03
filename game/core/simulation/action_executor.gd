class_name ActionExecutor
extends RefCounted

const ActionInstanceScript = preload("res://core/simulation/action_instance.gd")
const ActionDefScript = preload("res://core/simulation/action_def.gd")
const CharacterStateScript = preload("res://core/state/character_state.gd")
const GameClockScript = preload("res://core/clock/game_clock.gd")

var _definitions: Dictionary[StringName, ActionDefScript] = {}


func _init(definitions: Dictionary[StringName, ActionDefScript]) -> void:
	_definitions = definitions.duplicate()


func try_start(instance: ActionInstanceScript, now_minute: int) -> bool:
	if instance.status != ActionInstanceScript.Status.PENDING and instance.status != ActionInstanceScript.Status.PREPARING:
		return false
	if not _definitions.has(instance.definition_id):
		return false
	instance.status = ActionInstanceScript.Status.RUNNING
	instance.started_at = now_minute
	return true


func step(
	instance: ActionInstanceScript,
	characters: Dictionary[StringName, CharacterStateScript]
) -> bool:
	if instance.status != ActionInstanceScript.Status.RUNNING:
		return false
	if not _definitions.has(instance.definition_id):
		return fail(instance, &"missing_action_definition", instance.started_at + instance.progressed_minutes)

	var definition: ActionDefScript = _definitions[instance.definition_id]
	for actor_id: StringName in instance.participants:
		if not characters.has(actor_id):
			return fail(instance, &"missing_actor", instance.started_at + instance.progressed_minutes)
	for actor_id: StringName in instance.participants:
		var state: CharacterStateScript = characters[actor_id]
		if not state.apply_delta(definition.effect_per_tick):
			return fail(instance, &"invalid_action_effect", instance.started_at + instance.progressed_minutes)

	instance.progressed_minutes += GameClockScript.TICK_MINUTES
	if instance.progressed_minutes >= definition.duration_minutes:
		instance.status = ActionInstanceScript.Status.COMPLETED
		instance.finished_at = instance.started_at + instance.progressed_minutes
	return true


func cancel(instance: ActionInstanceScript, now_minute: int, reason: StringName) -> bool:
	if instance.is_terminal():
		return false
	instance.status = ActionInstanceScript.Status.CANCELED
	instance.finished_at = now_minute
	instance.finish_reason = reason
	return true


func fail(instance: ActionInstanceScript, reason: StringName, now_minute: int) -> bool:
	if instance.is_terminal():
		return false
	instance.status = ActionInstanceScript.Status.FAILED
	instance.finished_at = now_minute
	instance.finish_reason = reason
	return true
