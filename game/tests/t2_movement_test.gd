extends Node
signal test_finished(passed: bool)
const Grid = preload("res://core/spatial/grid_model.gd")
const Actor = preload("res://core/spatial/actor_spatial_state.gd")
const Movement = preload("res://core/spatial/movement_service.gd")
const Finder = preload("res://core/spatial/pathfinder.gd")
var failures: int = 0

func _ready() -> void:
	var grid = Grid.new(12, 3)
	var movement = Movement.new()
	for distance: int in [0, 1, 4, 5, 9]:
		var actor = Actor.new(&"test", Vector2i.ZERO)
		var route: Dictionary = Finder.new().find_path(grid, actor.cell, Vector2i(distance, 0))
		movement.set_path(actor, route.cells, grid.get_revision())
		var ticks: int = 0
		while actor.cell != actor.target_cell and ticks < 10:
			var result: Dictionary = movement.step_tick(actor, grid)
			_check(result.ok, "movement succeeds")
			ticks += 1
		_check(ticks == ceili(float(distance) / 4.0), "movement quantization %d" % distance)
	var actor = Actor.new(&"test", Vector2i.ZERO)
	var route: Dictionary = Finder.new().find_path(grid, actor.cell, Vector2i(9, 0))
	movement.set_path(actor, route.cells, grid.get_revision())
	grid.set_wall(Vector2i(1, 0), true)
	grid.revision += 1
	var changed: Dictionary = movement.step_tick(actor, grid)
	_check(changed.ok and changed.replanned and actor.cell != Vector2i(1, 0), "layout change replans")
	if failures == 0: print("T2 movement tests passed")
	test_finished.emit(failures == 0)

func _check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1
