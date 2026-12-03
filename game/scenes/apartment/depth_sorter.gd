extends RefCounted
## 在投影 Y 相同时按稳定 ID 排序；不影响逻辑坐标。
static func ordered(items: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = items.duplicate(true)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: float = float(a.get("y", 0.0))
		var by: float = float(b.get("y", 0.0))
		return str(a.get("id", "")) < str(b.get("id", "")) if is_equal_approx(ay, by) else ay < by
	)
	return result
