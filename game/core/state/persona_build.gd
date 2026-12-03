class_name PersonaBuild
extends RefCounted

const PersonaConfigScript = preload("res://core/state/persona_config.gd")

var _config: PersonaConfigScript
var _config_is_valid: bool = false
var _attributes: Dictionary[StringName, int] = {}
var _trait_ids: Array[StringName] = []


func _init(config: PersonaConfigScript = null) -> void:
	if config == null:
		_config = PersonaConfigScript.new()
	else:
		_config = config.duplicate(true) as PersonaConfigScript
		assert(_config != null, "PersonaConfig must be copyable.")
	_config_is_valid = _config.validate()
	if not _config_is_valid:
		return
	for id: StringName in _config.attribute_ids:
		_attributes[id] = _config.min_attribute_value


func try_set_attribute(id: StringName, value: int) -> bool:
	if not _config_is_valid or not _attributes.has(id):
		return false
	if value < _config.min_attribute_value or value > _config.max_attribute_value:
		return false

	var projected_total: int = get_allocated_points() - _attributes[id] + value
	if projected_total > _config.attribute_budget:
		return false
	_attributes[id] = value
	return true


func try_set_traits(ids: Array[StringName]) -> bool:
	if not _config_is_valid or not _are_traits_valid(ids):
		return false
	_trait_ids = ids.duplicate()
	return true


func is_valid_for_start() -> bool:
	if not _config_is_valid or _attributes.size() != _config.attribute_ids.size():
		return false
	for id: StringName in _config.attribute_ids:
		if not _attributes.has(id):
			return false
		var value: int = _attributes[id]
		if value < _config.min_attribute_value or value > _config.max_attribute_value:
			return false
	if get_allocated_points() != _config.attribute_budget:
		return false
	return _are_traits_valid(_trait_ids)


func get_allocated_points() -> int:
	var total: int = 0
	for id: StringName in _attributes:
		total += _attributes[id]
	return total


func get_remaining_points() -> int:
	return _config.attribute_budget - get_allocated_points()


func get_attributes() -> Dictionary:
	return _attributes.duplicate()


func get_trait_ids() -> Array[StringName]:
	return _trait_ids.duplicate()


func snapshot() -> Dictionary:
	return {
		"attributes": get_attributes(),
		"trait_ids": get_trait_ids(),
		"allocated_points": get_allocated_points(),
		"remaining_points": get_remaining_points()
	}


func copy() -> PersonaBuild:
	var config_copy: PersonaConfigScript = _config.duplicate(true) as PersonaConfigScript
	var result: PersonaBuild = PersonaBuild.new(config_copy)
	if not _config_is_valid:
		return result
	for id: StringName in _config.attribute_ids:
		if not result.try_set_attribute(id, _attributes[id]):
			push_error("PersonaBuild could not copy configured attribute: %s." % id)
			return result
	if not result.try_set_traits(_trait_ids):
		push_error("PersonaBuild could not copy configured Traits.")
	return result


func get_action_bias(action_id: StringName, context: Dictionary) -> float:
	if not _config_is_valid:
		return 0.0

	var multipliers: Dictionary = {}
	if context.has("trait_bias_multipliers"):
		var raw_multipliers: Variant = context["trait_bias_multipliers"]
		if typeof(raw_multipliers) != TYPE_DICTIONARY:
			push_error("trait_bias_multipliers 必须是 Dictionary。")
			return 0.0
		multipliers = raw_multipliers

	var total_bias: float = 0.0
	for trait_id: StringName in _trait_ids:
		var action_biases: Variant = _get_named_value(
			_config.trait_action_biases, trait_id, {}
		)
		if typeof(action_biases) != TYPE_DICTIONARY:
			push_error("Trait 行动偏置配置必须是 Dictionary：%s。" % trait_id)
			return 0.0
		if not action_biases.has(action_id) and not action_biases.has(String(action_id)):
			continue

		var raw_weight: Variant = _get_named_value(action_biases, action_id, 0.0)
		var raw_multiplier: Variant = _get_named_value(multipliers, trait_id, 1.0)
		if (typeof(raw_weight) != TYPE_INT and typeof(raw_weight) != TYPE_FLOAT) \
				or not is_finite(float(raw_weight)):
			push_error("Trait 行动偏置权重必须是有限数值：%s。" % trait_id)
			return 0.0
		if (typeof(raw_multiplier) != TYPE_INT and typeof(raw_multiplier) != TYPE_FLOAT) \
				or not is_finite(float(raw_multiplier)):
			push_error("Trait 行动偏置倍率必须是有限数值：%s。" % trait_id)
			return 0.0

		var weight: float = clampf(float(raw_weight), -_config.max_action_bias, _config.max_action_bias)
		var multiplier: float = clampf(float(raw_multiplier), 0.0, 1.0)
		total_bias = clampf(
			total_bias + weight * multiplier,
			-_config.max_action_bias,
			_config.max_action_bias
		)
	return total_bias


func _are_traits_valid(ids: Array[StringName]) -> bool:
	if ids.size() > _config.max_trait_count:
		return false
	var selected: Dictionary = {}
	for id: StringName in ids:
		if not _config.trait_ids.has(id) or selected.has(id):
			return false
		selected[id] = true

	for group: PackedStringArray in _config.mutually_exclusive_trait_groups:
		var selected_count: int = 0
		for raw_trait_id: String in group:
			if selected.has(StringName(raw_trait_id)):
				selected_count += 1
		if selected_count > 1:
			return false
	return true


static func _get_named_value(values: Dictionary, id: StringName, default_value: Variant) -> Variant:
	if values.has(id):
		return values[id]
	return values.get(String(id), default_value)
