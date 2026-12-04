extends Node
signal test_finished(passed: bool)
var failed: int = 0

func _ready() -> void:
	var scene = load("res://scenes/apartment/apartment_debug.tscn").instantiate()
	add_child(scene)
	scene.controller.set_paused(false)
	scene.engine.submit_command({"type": &"start_action", "actor_ids": [&"streamer"], "action_id": &"stream"})
	scene.engine.step_tick()
	var actor = scene.apartment.actors[&"streamer"]
	var view = scene.streamer_view
	var target = scene.map_view.position + scene.map_view.projection.cell_center(actor.cell)
	_check(view.position != target, "walking visualization starts before committed endpoint")
	view._process(0.25)
	scene.engine.submit_command({"type": &"cancel_actor_action", "actor_id": &"streamer"})
	scene.engine.step_tick()
	_check(view.position.is_equal_approx(target), "cancel snaps to last committed cell")
	var previous: Vector2 = view.position
	view._process(1.0)
	_check(view.position.is_equal_approx(previous), "cancel clears remaining visual trajectory")

	# 静止逻辑格收到失败或年末事件时，也必须丢弃尚未播放完的轨迹。
	var logical_cell: Vector2i = actor.cell
	var logical_position: Vector2 = scene.map_view.position + scene.map_view.projection.cell_center(logical_cell)
	for end_event: Dictionary in [
		{"type": &"action_failed", "actor_ids": [&"streamer"]},
		{"type": &"year_finished", "actor_ids": []}
	]:
		view.play_committed_trajectory(PackedVector2Array([logical_position - Vector2(20, 0), logical_position]))
		scene._update_actors([end_event])
		_check(view.position.is_equal_approx(logical_position), "failure/year end snaps to committed cell")
		view._process(1.0)
		_check(view.position.is_equal_approx(logical_position), "failure/year end clears remaining trajectory")

	# 暂停冻结中途插值；恢复后沿同一已提交轨迹继续。
	view.play_committed_trajectory(PackedVector2Array([logical_position, logical_position + Vector2(20, 0)]))
	scene.controller.set_paused(true)
	var paused_at: Vector2 = view.position
	view._process(1.0)
	_check(view.position.is_equal_approx(paused_at), "pause freezes visual movement")
	scene.controller.set_paused(false)
	view._process(0.5)
	_check(view.position.x > paused_at.x, "resume continues committed trajectory")
	# 重新规划的轨迹取代旧轨迹，绘制不会延续旧目标。
	view.play_committed_trajectory(PackedVector2Array([logical_position, logical_position + Vector2(0, 20)]))
	view._process(4.0)
	_check(view.position.is_equal_approx(logical_position + Vector2(0, 20)), "new trajectory replaces old target")
	_check(actor.cell == logical_cell, "visual interpolation leaves logical cell unchanged")
	scene.queue_free()
	if failed == 0: print("T2 movement cancellation visual passed")
	test_finished.emit(failed == 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error(message)
