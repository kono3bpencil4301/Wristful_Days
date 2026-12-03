class_name MovementService
extends RefCounted
## 每 Tick 推进逻辑格；场景插值只能读取提交后的轨迹。

const Pathfinder = preload("res://core/spatial/pathfinder.gd")
const DefaultConfig = preload("res://data/definitions/movement/default_movement.tres")
var edges_per_tick: int = 4
var _pathfinder = Pathfinder.new()

func _init(config = DefaultConfig) -> void:
	assert(config != null and config.edges_per_tick > 0)
	edges_per_tick = config.edges_per_tick

func set_path(actor, cells: Array, revision: int) -> bool:
	if cells.is_empty() or cells[0] != actor.cell:
		return false
	actor.path.clear()
	for cell: Vector2i in cells:
		actor.path.append(cell)
	actor.path_index = 0
	actor.path_layout_revision = revision
	actor.target_cell = actor.path[-1]
	actor.last_trajectory.clear()
	return true

func step_tick(actor, grid) -> Dictionary:
	actor.last_trajectory.clear()
	actor.last_trajectory.append(actor.cell)
	if actor.path.is_empty():
		return {"ok": false, "reason": &"missing_path"}
	var replanned: bool = false
	if actor.path_layout_revision != grid.get_revision():
		var route: Dictionary = _pathfinder.find_path(grid, actor.cell, actor.target_cell)
		if not route.ok:
			return {"ok": false, "reason": &"path_unreachable"}
		set_path(actor, route.cells, grid.get_revision())
		actor.last_trajectory.clear()
		actor.last_trajectory.append(actor.cell)
		replanned = true
	for i: int in range(maxi(0, edges_per_tick)):
		if actor.path_index + 1 >= actor.path.size():
			break
		var next_cell: Vector2i = actor.path[actor.path_index + 1]
		if not grid.is_walkable(next_cell) or absi(next_cell.x - actor.cell.x) + absi(next_cell.y - actor.cell.y) != 1:
			return {"ok": false, "reason": &"path_invalid"}
		actor.cell = next_cell
		actor.path_index += 1
		actor.last_trajectory.append(next_cell)
	return {"ok": true, "arrived": actor.cell == actor.target_cell, "replanned": replanned}

func clear(actor) -> void:
	actor.path.clear()
	actor.path_index = 0
	actor.target_cell = actor.cell
	actor.last_trajectory.clear()
