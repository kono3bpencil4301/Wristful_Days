extends Node

signal test_finished(passed: bool)

func _ready() -> void:
	var p := IsoProjection.new()
	if not (p.grid_to_local(Vector2(1, 0)).is_equal_approx(Vector2(32, 16))):
		push_error("t2_projection_test.gd failed at check 5")
		test_finished.emit(false)
		return
	if not (p.grid_to_local(Vector2(0, 1)).is_equal_approx(Vector2(-32, 16))):
		push_error("t2_projection_test.gd failed at check 6")
		test_finished.emit(false)
		return
	if not (p.grid_to_local(Vector2(2, 1)).is_equal_approx(Vector2(32, 48))):
		push_error("t2_projection_test.gd failed at check 7")
		test_finished.emit(false)
		return
	if not (p.cell_center(Vector2i.ZERO).is_equal_approx(Vector2(0, 16))):
		push_error("t2_projection_test.gd failed at check 8")
		test_finished.emit(false)
		return
	if not (p.pick_cell(Vector2(-16, -8)) == Vector2i(-1, 0)):
		push_error("t2_projection_test.gd failed at check 9")
		test_finished.emit(false)
		return
	for x in range(-20, 21):
		for y in range(-20, 21):
			var q := Vector2(x * 0.37, y * 0.71)
			if not (p.local_to_grid(p.grid_to_local(q)).distance_to(q) < 0.0001):
				push_error("t2_projection_test.gd failed at check 13")
				test_finished.emit(false)
				return
	print("T2 projection passed")
	test_finished.emit(true)
