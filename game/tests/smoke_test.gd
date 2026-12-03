extends Node


signal test_finished(passed: bool)


func _ready() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path, "PackedScene"):
		_fail("Main scene is missing: " + scene_path)
		return
	var scene: PackedScene = load(scene_path) as PackedScene
	if scene == null:
		_fail("Main scene failed to load")
		return
	var instance: Node = scene.instantiate()
	if instance == null:
		_fail("Main scene failed to instantiate")
		return
	if instance.get_node_or_null("Center/Content/Quit") == null:
		instance.free()
		_fail("Quit button is missing")
		return
	if instance.get_node_or_null("Center/Content/EnterSimulation") == null:
		instance.free()
		_fail("Simulation debug entry button is missing")
		return
	instance.free()
	if not ResourceLoader.exists("res://ui/simulation_debug.tscn", "PackedScene"):
		_fail("Simulation debug scene is missing")
		return
	var debug_scene: PackedScene = load("res://ui/simulation_debug.tscn") as PackedScene
	if debug_scene == null:
		_fail("Simulation debug scene failed to load")
		return
	var debug_instance: Node = debug_scene.instantiate()
	if debug_instance == null:
		_fail("Simulation debug scene failed to instantiate")
		return
	debug_instance.free()
	print("Smoke test passed: bootstrap and simulation debug scenes load")
	test_finished.emit(true)


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)
