extends Node
signal test_finished(passed: bool)
var failed: bool = false
func _ready() -> void:
	var lab = load("res://scenes/labs/t2/lab_interaction.tscn").instantiate()
	add_child(lab)
	lab._on_together_plan()
	_check(lab.plan.ok and lab.plan.assignments.size() == 2, "双人交互有两个目标")
	if lab.plan.ok and lab.plan.assignments.size() == 2:
		_check(lab.plan.assignments[0].cell != lab.plan.assignments[1].cell, "双人槽位不同")
	lab.debug._on_sleep_pressed()
	lab.debug._on_step_pressed()
	_check(lab.debug.engine.get_snapshot().scheduler.resource_owners.size() == 2, "睡眠锁被显示的数据源记录")
	lab._on_sleep_plan()
	_check(not lab.plan.ok, "被占用的槽位不能再次预览认领")
	lab.debug._on_cancel_pressed()
	lab.debug._on_step_pressed()
	lab._on_sleep_plan()
	_check(lab.plan.ok, "取消后槽位释放")
	lab.queue_free()
	if not failed: print("T2 interaction lab test passed")
	test_finished.emit(not failed)
func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
