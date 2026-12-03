extends Node

const ActionCatalogScript = preload("res://core/simulation/action_catalog.gd")
const SimulationEngineScript = preload("res://core/simulation/simulation_engine.gd")
const UtilityAIScript = preload("res://core/simulation/utility_ai.gd")
const CharacterStateScript = preload("res://core/state/character_state.gd")
const PersonaBuildScript = preload("res://core/state/persona_build.gd")
const PersonaConfigScript = preload("res://core/state/persona_config.gd")

signal test_finished(passed: bool)


func _ready() -> void:
	if not _test_scores_and_stable_ties():
		return
	if not _test_initial_models_are_isolated():
		return
	if not _test_autonomy_respects_player_requests():
		return
	print("T1 autonomy tests passed")
	test_finished.emit(true)


func _test_scores_and_stable_ties() -> bool:
	var definitions = ActionCatalogScript.make_default_definitions()
	var ai = UtilityAIScript.new(definitions)
	var context: Dictionary = {
		"actor_id": &"streamer",
		"character": {
			"energy": 80.0,
			"hunger": 100.0,
			"mood": 50.0,
			"wrist_fatigue": 0.0
		},
		"minute_of_day": 600
	}
	if not _check(
		is_equal_approx(ai.score_action(&"eat", context), 0.9),
		"Maximum hunger should produce the expected prototype food score"
	):
		return false
	var feasible: Array[StringName] = [&"train", &"stream"]
	if not _check(
		ai.choose_action(context, feasible) == &"stream",
		"Equal scores should resolve by stable action ID order"
	):
		return false
	return _check(
		ai.choose_action(context, []) == &"",
		"No feasible actions should return an empty ID"
	)


func _test_autonomy_respects_player_requests() -> bool:
	var engine = SimulationEngineScript.new()
	if not _check(
		engine.submit_command({
			"type": &"start_action",
			"actor_ids": [&"streamer"],
			"action_id": &"rest",
			"priority": 100
		}),
		"Player action should queue while autonomy is enabled"
	):
		return false
	if not _check(engine.step_tick(), "Engine should process player request"):
		return false
	var streamer_action: StringName = engine.get_running_action_id(&"streamer")
	if not _check(streamer_action == &"rest", "Autonomy must not replace a player action"):
		return false
	return _check(
		engine.get_running_action_id(&"artist") != &"",
		"Unassigned partner should remain eligible for autonomous behavior"
	)


func _test_initial_models_are_isolated() -> bool:
	var config: PersonaConfigScript = PersonaConfigScript.new()
	config.trait_action_biases = {&"night_owl": {&"sleep": 0.1}}
	var persona: PersonaBuildScript = PersonaBuildScript.new(config)
	if not _check(persona.try_set_traits([&"night_owl"]), "Configured trait should be selectable"):
		return false
	config.trait_action_biases.clear()
	if not _check(
		is_equal_approx(persona.get_action_bias(&"sleep", {}), 0.1),
		"PersonaBuild should own an immutable copy of its configuration"
	):
		return false

	var character: CharacterStateScript = CharacterStateScript.new()
	character.actor_id = &"streamer"
	var characters: Dictionary[StringName, CharacterStateScript] = {&"streamer": character}
	var personas: Dictionary[StringName, PersonaBuildScript] = {&"streamer": persona}
	var engine = SimulationEngineScript.new(null, characters, {}, personas)
	character.energy = 5.0
	persona.try_set_traits([])
	var first_snapshot: Dictionary = engine.get_snapshot()
	if not _check(
		first_snapshot["characters"][&"streamer"]["energy"] == 80.0,
		"Engine must copy initial runtime character state"
	):
		return false
	if not _check(
		first_snapshot["personas"][&"streamer"]["trait_ids"] == [&"night_owl"],
		"Engine must copy the initial persona build"
	):
		return false
	first_snapshot["personas"][&"streamer"]["trait_ids"].clear()
	return _check(
		engine.get_snapshot()["personas"][&"streamer"]["trait_ids"] == [&"night_owl"],
		"Snapshot mutation must not affect engine-owned persona state"
	)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)
