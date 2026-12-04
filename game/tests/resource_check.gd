extends SceneTree
## 检查仓库场景及资源可加载；场景实例化不代表视觉验收。

var checked: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	_scan("res://")
	for failure: String in failures:
		push_error(failure)
	print("Scene/resource check: %d checked, %d failures" % [checked, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _scan(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		failures.append("Cannot open directory: " + path)
		return
	for name: String in dir.get_files():
		if not (name.ends_with(".tscn") or name.ends_with(".tres")):
			continue
		var resource_path: String = path.path_join(name)
		checked += 1
		for dependency: String in ResourceLoader.get_dependencies(resource_path):
			var parts: PackedStringArray = dependency.split("::")
			var dependency_path: String = parts[parts.size() - 1]
			if not ResourceLoader.exists(dependency_path):
				failures.append("Missing dependency %s in %s" % [dependency_path, resource_path])
		var resource: Resource = ResourceLoader.load(resource_path)
		if resource == null:
			failures.append("Failed to load: " + resource_path)
		elif name.ends_with(".tscn"):
			var scene: PackedScene = resource as PackedScene
			if scene == null or not scene.can_instantiate():
				failures.append("Cannot instantiate: " + resource_path)
			else:
				var instance: Node = scene.instantiate()
				if instance == null:
					failures.append("Instantiation failed: " + resource_path)
				else:
					instance.free()
	for name: String in dir.get_directories():
		if not name.begins_with("."):
			_scan(path.path_join(name))
