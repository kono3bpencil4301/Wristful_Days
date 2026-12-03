class_name GridModel
extends RefCounted
## 网格为固定阻挡及家具占地的真值；人物独立于静态寻路阻挡。

var width: int
var height: int
var revision: int = 0
var _invalid: Dictionary = {}
var _walls: Dictionary = {}
var _owners: Dictionary = {}
var _blocking: Dictionary = {}

func _init(grid_width: int = 12, grid_height: int = 10) -> void:
	assert(grid_width > 0 and grid_height > 0)
	width = grid_width
	height = grid_height

func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func is_floor(cell: Vector2i) -> bool:
	return is_inside(cell) and not _invalid.has(cell)

func is_walkable(cell: Vector2i) -> bool:
	return is_floor(cell) and not _walls.has(cell) and not _blocking.has(cell)

func get_owner(cell: Vector2i) -> StringName:
	return _owners.get(cell, &"")

func get_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for delta: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
		var next := cell + delta
		if is_walkable(next):
			result.append(next)
	return result

func get_revision() -> int:
	return revision

func set_floor(cell: Vector2i, value: bool) -> void:
	assert(is_inside(cell))
	if value: _invalid.erase(cell)
	else: _invalid[cell] = true

func set_wall(cell: Vector2i, value: bool) -> void:
	assert(is_inside(cell))
	if value: _walls[cell] = true
	else: _walls.erase(cell)

func is_wall(cell: Vector2i) -> bool:
	return _walls.has(cell)

func set_occupancy(cells: Array[Vector2i], owner: StringName, blocks: bool) -> void:
	for cell in cells:
		_owners[cell] = owner
		if blocks: _blocking[cell] = true
		else: _blocking.erase(cell)

func clear_owner(owner: StringName) -> void:
	for cell: Vector2i in _owners.keys():
		if _owners[cell] == owner:
			_owners.erase(cell)
			_blocking.erase(cell)

func copy_grid() -> GridModel:
	var copy := GridModel.new(width, height)
	copy._invalid = _invalid.duplicate()
	copy._walls = _walls.duplicate()
	copy._owners = _owners.duplicate()
	copy._blocking = _blocking.duplicate()
	copy.revision = revision
	return copy

func snapshot() -> Dictionary:
	return {"width": width, "height": height, "invalid": _invalid.duplicate(), "walls": _walls.duplicate(), "owners": _owners.duplicate(), "blocking": _blocking.duplicate(), "revision": revision}
