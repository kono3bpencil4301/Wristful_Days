extends SceneTree

const TEST_SCRIPTS: Array[Script] = [
	preload("res://tests/smoke_test.gd"),
	preload("res://tests/character_state_test.gd"),
	preload("res://tests/persona_build_test.gd"),
	preload("res://tests/t1_action_test.gd"),
	preload("res://tests/t1_autonomy_test.gd"),
	preload("res://tests/t1_controller_test.gd"),
	preload("res://tests/t1_year_test.gd"),
	preload("res://tests/t2_projection_test.gd"),
	preload("res://tests/t2_grid_placement_test.gd"),
	preload("res://tests/t2_pathfinding_test.gd"),
	preload("res://tests/t2_movement_test.gd"),
	preload("res://tests/t2_interaction_test.gd"),
	preload("res://tests/t2_integration_test.gd"),
	preload("res://tests/t2_cleanup_boundary_test.gd"),
	preload("res://tests/t2_apartment_debug_test.gd"),
	preload("res://tests/t2_autonomy_7day_test.gd"),
	preload("res://tests/t2_actor_view_test.gd"),
	preload("res://tests/t2_interaction_lab_test.gd"),
	preload("res://tests/t2_stabilization_placement_test.gd"),
	preload("res://tests/t2_visual_stability_test.gd"),
	preload("res://tests/t2_stabilization_movement_test.gd"),
	preload("res://tests/t2_real_apartment_test.gd"),
	preload("res://tests/t2_stabilization_lifetime_test.gd")
]

var _next_test_index: int = 0


func _initialize() -> void:
	_run_next_test()


func _run_next_test() -> void:
	if _next_test_index >= TEST_SCRIPTS.size():
		print("All test modules passed")
		quit(0)
		return
	var test_node: Node = TEST_SCRIPTS[_next_test_index].new()
	test_node.test_finished.connect(_on_test_finished.bind(test_node))
	_next_test_index += 1
	root.add_child.call_deferred(test_node)


func _on_test_finished(passed: bool, test_node: Node) -> void:
	test_node.queue_free()
	if not passed:
		quit(1)
		return
	call_deferred("_run_next_test")
