class_name PersonaConfig
extends Resource

@export var attribute_ids: Array[StringName] = [
	&"discipline",
	&"focus",
	&"sociability",
	&"creativity",
	&"resilience",
	&"practicality"
]
@export var min_attribute_value: int = 1
@export var max_attribute_value: int = 10
@export var attribute_budget: int = 30

@export var trait_ids: Array[StringName] = [
	&"night_owl",
	&"daydreamer",
	&"homebody",
	&"cuddly",
	&"planner"
]
@export var max_trait_count: int = 2
@export var mutually_exclusive_trait_groups: Array[PackedStringArray] = []
@export var trait_action_biases: Dictionary = {}
@export var max_action_bias: float = 0.15


func validate() -> bool:
	if attribute_ids.is_empty() or not _has_unique_nonempty_ids(attribute_ids):
		return _reject("人格属性 ID 必须非空且不能重复。")
	if min_attribute_value > max_attribute_value:
		return _reject("人格属性下限不能大于上限。")
	if attribute_budget < min_attribute_value * attribute_ids.size():
		return _reject("人格预算低于所有属性的最低分总和。")
	if attribute_budget > max_attribute_value * attribute_ids.size():
		return _reject("人格预算超过所有属性的最高分总和。")
	if not _has_unique_nonempty_ids(trait_ids):
		return _reject("Trait ID 必须非空且不能重复。")
	if max_trait_count < 0 or max_trait_count > trait_ids.size():
		return _reject("Trait 数量上限配置无效。")
	if not is_finite(max_action_bias) or max_action_bias < 0.0:
		return _reject("行动偏置上限必须是非负有限数值。")

	for group: PackedStringArray in mutually_exclusive_trait_groups:
		if group.size() < 2:
			return _reject("互斥 Trait 组至少需要两个成员。")
		var group_ids: Dictionary = {}
		for raw_trait_id: String in group:
			var trait_id: StringName = StringName(raw_trait_id)
			if not trait_ids.has(trait_id) or group_ids.has(trait_id):
				return _reject("互斥 Trait 组只能包含不重复的已注册 Trait。")
			group_ids[trait_id] = true

	for raw_trait_id: Variant in trait_action_biases:
		if typeof(raw_trait_id) != TYPE_STRING and typeof(raw_trait_id) != TYPE_STRING_NAME:
			return _reject("行动偏置配置中的 Trait ID 必须是字符串。")
		var trait_id: StringName = StringName(raw_trait_id)
		if not trait_ids.has(trait_id):
			return _reject("行动偏置配置引用了未知 Trait：%s。" % trait_id)
		var action_biases: Variant = trait_action_biases[raw_trait_id]
		if typeof(action_biases) != TYPE_DICTIONARY:
			return _reject("每个 Trait 的行动偏置必须是 Dictionary。")
		for raw_action_id: Variant in action_biases:
			if typeof(raw_action_id) != TYPE_STRING and typeof(raw_action_id) != TYPE_STRING_NAME:
				return _reject("行动偏置配置中的行动 ID 必须是字符串。")
			var raw_weight: Variant = action_biases[raw_action_id]
			if (typeof(raw_weight) != TYPE_INT and typeof(raw_weight) != TYPE_FLOAT) \
					or not is_finite(float(raw_weight)):
				return _reject("行动偏置权重必须是有限数值。")
	return true


static func _has_unique_nonempty_ids(ids: Array[StringName]) -> bool:
	var seen: Dictionary = {}
	for id: StringName in ids:
		if id == &"" or seen.has(id):
			return false
		seen[id] = true
	return true


func _reject(message: String) -> bool:
	push_error("PersonaConfig 无效：%s" % message)
	return false
