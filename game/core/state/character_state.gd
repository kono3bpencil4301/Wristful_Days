class_name CharacterState
extends RefCounted

const MIN_STAT_VALUE: float = 0.0
const MAX_STAT_VALUE: float = 100.0
const STAT_KEYS: Array[StringName] = [&"energy", &"hunger", &"mood", &"wrist_fatigue"]

var actor_id: StringName

var energy: float = 80.0:
	set(value):
		if not is_finite(value):
			push_error("energy 必须是有限数值。")
			return
		energy = clampf(value, MIN_STAT_VALUE, MAX_STAT_VALUE)

var hunger: float = 20.0:
	set(value):
		if not is_finite(value):
			push_error("hunger 必须是有限数值。")
			return
		hunger = clampf(value, MIN_STAT_VALUE, MAX_STAT_VALUE)

var mood: float = 70.0:
	set(value):
		if not is_finite(value):
			push_error("mood 必须是有限数值。")
			return
		mood = clampf(value, MIN_STAT_VALUE, MAX_STAT_VALUE)

var wrist_fatigue: float = 0.0:
	set(value):
		if not is_finite(value):
			push_error("wrist_fatigue 必须是有限数值。")
			return
		wrist_fatigue = clampf(value, MIN_STAT_VALUE, MAX_STAT_VALUE)


func apply_delta(delta_values: Dictionary) -> bool:
	var validated_deltas: Dictionary[StringName, float] = {}
	for raw_key: Variant in delta_values:
		if typeof(raw_key) != TYPE_STRING and typeof(raw_key) != TYPE_STRING_NAME:
			push_error("角色状态增量的字段名必须是字符串。")
			return false

		var key: StringName = StringName(raw_key)
		if not STAT_KEYS.has(key):
			push_error("未知的角色状态字段：%s。" % key)
			return false
		if validated_deltas.has(key):
			push_error("角色状态增量包含重复字段：%s。" % key)
			return false

		var raw_delta: Variant = delta_values[raw_key]
		if typeof(raw_delta) != TYPE_INT and typeof(raw_delta) != TYPE_FLOAT:
			push_error("角色状态增量必须是数值：%s。" % key)
			return false

		var delta: float = float(raw_delta)
		if not is_finite(delta):
			push_error("角色状态增量必须是有限数值：%s。" % key)
			return false
		validated_deltas[key] = delta

	for key: StringName in validated_deltas:
		match key:
			&"energy":
				energy += validated_deltas[key]
			&"hunger":
				hunger += validated_deltas[key]
			&"mood":
				mood += validated_deltas[key]
			&"wrist_fatigue":
				wrist_fatigue += validated_deltas[key]
	return true


func snapshot() -> Dictionary:
	return {
		"actor_id": actor_id,
		"energy": energy,
		"hunger": hunger,
		"mood": mood,
		"wrist_fatigue": wrist_fatigue
	}