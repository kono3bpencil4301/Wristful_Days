extends SceneTree


func _initialize() -> void:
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
	instance.free()
	print("Smoke test passed: main scene and quit button load")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
