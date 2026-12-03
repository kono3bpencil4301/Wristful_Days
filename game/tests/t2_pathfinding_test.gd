extends Node

signal test_finished(passed: bool)

func _ready() -> void:
	var finder := GridPathfinder.new()
	var g := GridModel.new(5, 5)
	if not (finder.find_path(g, Vector2i.ZERO, Vector2i(4, 4)).cost == 8):
		push_error("t2_pathfinding_test.gd failed at check 6")
		test_finished.emit(false)
		return
	if not (finder.find_path(g, Vector2i.ZERO, Vector2i.ZERO).cost == 0):
		push_error("t2_pathfinding_test.gd failed at check 7")
		test_finished.emit(false)
		return
	var random := RandomNumberGenerator.new()
	random.seed = 23
	for iteration in range(100):
		var grid := GridModel.new(6, 6)
		for y in range(6):
			for x in range(6):
				if Vector2i(x,y) != Vector2i.ZERO and Vector2i(x,y) != Vector2i(5,5) and random.randf() < 0.3:
					grid.set_wall(Vector2i(x,y), true)
		var result := finder.find_path(grid, Vector2i.ZERO, Vector2i(5,5))
		var expected := _bfs(grid, Vector2i.ZERO, Vector2i(5,5))
		if not (result.cost == expected):
			push_error("t2_pathfinding_test.gd failed at check 18")
			test_finished.emit(false)
			return
		if not (result == finder.find_path(grid, Vector2i.ZERO, Vector2i(5,5))):
			push_error("t2_pathfinding_test.gd failed at check 19")
			test_finished.emit(false)
			return
		if result.ok:
			for i in range(1, result.cells.size()):
				var diff: Vector2i = result.cells[i] - result.cells[i - 1]
				if not (absi(diff.x) + absi(diff.y) == 1 and grid.is_walkable(result.cells[i])):
					push_error("t2_pathfinding_test.gd failed at check 23")
					test_finished.emit(false)
					return
	print("T2 deterministic A* vs BFS passed: 100 maps")
	test_finished.emit(true)

func _bfs(grid: GridModel, start: Vector2i, goal: Vector2i) -> int:
	var queue: Array[Vector2i] = [start]
	var distance := {start: 0}
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		if cell == goal: return distance[cell]
		for next in grid.get_neighbors(cell):
			if not distance.has(next):
				distance[next] = distance[cell] + 1
				queue.append(next)
	return -1
