extends SceneTree
## 独立耗时测试入口：-- --days=30 或 --days=365；默认七天。
func _initialize() -> void:
	var test = load("res://tests/t2_autonomy_7day_test.gd").new()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--days="):
			var value: String = argument.trim_prefix("--days=")
			if not value.is_valid_int() or int(value) < 1 or int(value) > 365:
				push_error("days must be an integer in 1..365")
				quit(1)
				return
			test.days = int(value)
	test.test_finished.connect(func(passed: bool): quit(0 if passed else 1))
	root.add_child.call_deferred(test)
