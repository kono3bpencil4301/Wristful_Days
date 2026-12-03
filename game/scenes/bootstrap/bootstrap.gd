extends Control


func _on_enter_pressed() -> void:
	var error: Error = get_tree().change_scene_to_file("res://ui/simulation_debug.tscn")
	if error != OK:
		push_error("无法打开模拟调试界面：%s。" % error_string(error))


func _on_quit_pressed() -> void:
	get_tree().quit()
