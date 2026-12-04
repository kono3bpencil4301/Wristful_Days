extends RefCounted
## 在投影 Y 相同时按稳定 ID 排序；不影响逻辑坐标。

## Godot Y-sort 以树顺序打破相同 Y；先按唯一 ID 排列根节点，避免重建顺序改变结果。
## 只在增删节点后调用，复杂度 O(n log n)。不叠加 z_index 改变 Y-sort 规则。
static func stabilize_children(root: Node) -> void:
	var children: Array[Node] = []
	children.assign(root.get_children())
	children.sort_custom(func(a: Node, b: Node) -> bool:
		return String(a.get_meta("depth_id", a.name)) < String(b.get_meta("depth_id", b.name)))
	for index: int in range(children.size()):
		root.move_child(children[index], index)

static func ordered(items: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = items.duplicate(true)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: float = float(a.get("y", 0.0))
		var by: float = float(b.get("y", 0.0))
		# 近似相等不具传递性，不能用于排序比较器。
		return str(a.get("id", "")) < str(b.get("id", "")) if ay == by else ay < by
	)
	return result
