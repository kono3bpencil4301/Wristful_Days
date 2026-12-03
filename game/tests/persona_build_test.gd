extends Node

const PersonaBuildScript = preload("res://core/state/persona_build.gd")
const PersonaConfigScript = preload("res://core/state/persona_config.gd")


signal test_finished(passed: bool)


func _ready() -> void:
	print("Running persona build test")
	var config: PersonaConfigScript = PersonaConfigScript.new()
	var build: PersonaBuildScript = PersonaBuildScript.new(config)
	if not _check(build.get_attributes().size() == 6, "Default config should define six attributes"):
		return
	if not _check(build.get_allocated_points() == 6, "Attributes should start at their configured minimum"):
		return
	if not _check(build.get_remaining_points() == 24, "Unspent points should remain available"):
		return

	var original_attributes: Dictionary = build.get_attributes()
	if not _check(not build.try_set_attribute(&"discipline", 0), "Values below the configured minimum should fail"):
		return
	if not _check(not build.try_set_attribute(&"discipline", 11), "Values above the configured maximum should fail"):
		return
	if not _check(not build.try_set_attribute(&"unknown", 5), "Unknown attribute IDs should fail"):
		return
	if not _check(build.get_attributes() == original_attributes, "Rejected attribute changes should not mutate the build"):
		return

	if not _check(build.try_set_attribute(&"discipline", 5), "A valid partial allocation should succeed"):
		return
	if not _check(not build.is_valid_for_start(), "An under-budget build should not be startable"):
		return
	for attribute_id: StringName in config.attribute_ids:
		if attribute_id != &"discipline" and not build.try_set_attribute(attribute_id, 5):
			_fail("Valid attribute allocation should succeed")
			return
	if not _check(build.is_valid_for_start(), "A full valid allocation should be startable"):
		return
	original_attributes = build.get_attributes()
	if not _check(not build.try_set_attribute(&"discipline", 6), "Over-budget attribute changes should fail"):
		return
	if not _check(build.get_attributes() == original_attributes, "Rejected budget changes should not mutate the build"):
		return
	
	var alternate_config: PersonaConfigScript = PersonaConfigScript.new()
	alternate_config.attribute_ids.append(&"adaptability")
	alternate_config.min_attribute_value = 1
	alternate_config.max_attribute_value = 1
	alternate_config.attribute_budget = 7
	var alternate_build: PersonaBuildScript = PersonaBuildScript.new(alternate_config)
	if not _check(
		alternate_build.is_valid_for_start(),
		"Attribute IDs, dimension count, bounds, and budget should be configurable"
	):
		return

	var selected_traits: Array[StringName] = [&"night_owl", &"cuddly"]
	if not _check(build.try_set_traits(selected_traits), "Known traits within the limit should succeed"):
		return
	var original_traits: Array[StringName] = build.get_trait_ids()
	if not _check(not build.try_set_traits([&"night_owl", &"night_owl"]), "Duplicate traits should fail"):
		return
	if not _check(not build.try_set_traits([&"night_owl", &"unknown"]), "Unknown traits should fail"):
		return
	if not _check(
		not build.try_set_traits([&"night_owl", &"cuddly", &"planner"]),
		"Trait selections above the configured limit should fail"
	):
		return
	if not _check(build.get_trait_ids() == original_traits, "Rejected trait changes should not mutate the build"):
		return

	var conflict_config: PersonaConfigScript = PersonaConfigScript.new()
	conflict_config.mutually_exclusive_trait_groups = [
		PackedStringArray(["night_owl", "cuddly"])
	]
	var conflict_build: PersonaBuildScript = PersonaBuildScript.new(conflict_config)
	if not _check(
		not conflict_build.try_set_traits([&"night_owl", &"cuddly"]),
		"Mutually exclusive traits should fail"
	):
		return
	if not _check(conflict_build.get_trait_ids().is_empty(), "Rejected mutually exclusive traits should not be stored"):
		return

	var bias_config: PersonaConfigScript = PersonaConfigScript.new()
	bias_config.trait_action_biases = {
		&"night_owl": {&"autonomous_work": 0.1},
		&"planner": {&"autonomous_work": 0.1, &"sleep": -0.3}
	}
	var bias_build: PersonaBuildScript = PersonaBuildScript.new(bias_config)
	if not _check(
		bias_build.try_set_traits([&"night_owl", &"planner"]),
		"Traits with configured action biases should be selectable"
	):
		return
	var context: Dictionary = {
		"trait_bias_multipliers": {&"night_owl": 0.5}
	}
	var work_bias: float = bias_build.get_action_bias(&"autonomous_work", context)
	if not _check(is_equal_approx(work_bias, 0.15), "Combined action bias should respect its configured bound"):
		return
	if not _check(
		is_equal_approx(work_bias, bias_build.get_action_bias(&"autonomous_work", context)),
		"Identical builds and contexts should produce deterministic bias"
	):
		return
	if not _check(
		is_equal_approx(bias_build.get_action_bias(&"sleep", {}), -0.15),
		"Negative action bias should respect its configured bound"
	):
		return

	var snapshot: Dictionary = build.snapshot()
	snapshot["attributes"]["discipline"] = 1
	snapshot["trait_ids"].clear()
	if not _check(build.get_attributes() == original_attributes, "Snapshot changes should not mutate attributes"):
		return
	if not _check(build.get_trait_ids() == original_traits, "Snapshot changes should not mutate selected traits"):
		return

	print("Persona build test passed")
	test_finished.emit(true)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)
