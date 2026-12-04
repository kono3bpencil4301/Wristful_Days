extends Node
## 使用 apartment_debug 的真实 PackedScene 初始化，不另建家具配置。
signal test_finished(passed: bool)
@export_range(1, 365) var days: int = 1
const ActionInstanceScript = preload("res://core/simulation/action_instance.gd")
const IDS: Array[StringName] = [&"streamer", &"artist"]
const STATS: Array[StringName] = [&"energy", &"hunger", &"mood", &"wrist_fatigue"]
var counts: Dictionary = {}
var ranges: Dictionary = {}
var idle: Dictionary = {}
var idle_max: Dictionary = {}
var daily: Array[Dictionary] = []
var failure_reasons: Dictionary = {}
var path_failures: int = 0
var pending_ages: Dictionary = {}
var max_pending: int = 0
var previous_cells: Dictionary = {}
var previous_actions: Dictionary = {}
var errors: Array[String] = []
var max_static_memory: int = 0

func _ready() -> void:
	var scene = load("res://scenes/apartment/apartment_debug.tscn").instantiate()
	add_child(scene)
	var engine = scene.engine
	# 不在性能测量中重复刷新不可见界面，仍运行同一模拟、状态和初始布局。
	engine.tick_committed.disconnect(scene._on_tick_committed)
	engine.tick_committed.connect(_on_tick)
	engine.submit_command({"type": &"set_autonomy", "enabled": true})
	for actor_id: StringName in IDS:
		counts[actor_id] = {}
		ranges[actor_id] = {}
		idle[actor_id] = 0
		idle_max[actor_id] = 0
		previous_cells[actor_id] = scene.apartment.actors[actor_id].cell
		for stat: StringName in STATS:
			ranges[actor_id][stat] = {"min": 100.0, "max": 0.0}
	for day in range(days):
		var entry: Dictionary = {}
		for actor_id: StringName in IDS:
			entry[actor_id] = {"work": 0, "rest": 0, "eat": 0, "sleep": 0, "move": 0, "wait": 0, "idle": 0}
		daily.append(entry)
	var start_memory: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var started: int = Time.get_ticks_msec()
	for tick in range(days * 288):
		if not engine.step_tick():
			errors.append("unexpected stop at tick %d" % tick)
			break
	var elapsed: float = float(Time.get_ticks_msec() - started) / 1000.0
	var final: Dictionary = engine.get_snapshot()
	for actor_id: StringName in IDS:
		var actor_counts: Dictionary = counts[actor_id]
		var work: int = actor_counts.get(&"stream", 0) + actor_counts.get(&"train", 0) + actor_counts.get(&"draw", 0) + actor_counts.get(&"practice", 0) + actor_counts.get(&"use_shared_pc", 0)
		if work == 0: errors.append("%s did not work" % actor_id)
		if actor_counts.get(&"eat", 0) == 0: errors.append("%s did not finish eating" % actor_id)
		if actor_counts.get(&"sleep", 0) == 0: errors.append("%s did not finish sleeping" % actor_id)
		if idle_max[actor_id] >= 288: errors.append("%s idle for at least one day" % actor_id)
	if max_pending >= 288: errors.append("request blocked for at least one day")
	if path_failures > 0: errors.append("path failures occurred in the unchanged apartment")
	if not failure_reasons.is_empty(): errors.append("actions failed in the unchanged apartment")
	if days == 365 and (not final.clock.finished or not final.scheduler.running_actions.is_empty() or not final.scheduler.resource_owners.is_empty()):
		errors.append("year end retained running action or lock")
	var csv_path: String = "user://t2_real_apartment_%d_days.csv" % days
	var csv: FileAccess = FileAccess.open(csv_path, FileAccess.WRITE)
	if csv == null:
		errors.append("cannot write daily CSV")
	else:
		csv.store_csv_line(PackedStringArray(["day", "actor", "work_minutes", "rest_minutes", "eat_minutes", "sleep_minutes", "movement_minutes", "waiting_minutes", "idle_minutes"]))
		for index in range(days):
			for actor_id: StringName in IDS:
				var item: Dictionary = daily[index][actor_id]
				csv.store_csv_line(PackedStringArray([str(index + 1), str(actor_id), str(item.work), str(item.rest), str(item.eat), str(item.sleep), str(item.move), str(item.wait), str(item.idle)]))
		csv.close()
	print("REAL APARTMENT days=", days, " elapsed_s=", elapsed, " memory_static_start=", start_memory, " memory_static_max=", max_static_memory, " memory_static_end=", int(Performance.get_monitor(Performance.MEMORY_STATIC)))
	print("completed=", counts, " ranges=", ranges, " failures=", failure_reasons, " path_failures=", path_failures, " longest_pending_ticks=", max_pending, " longest_idle_ticks=", idle_max, " final_locks=", final.scheduler.resource_owners, " final_actions=", final.scheduler.running_actions.size())
	print("daily_csv=", ProjectSettings.globalize_path(csv_path))
	for error: String in errors: push_error(error)
	scene.queue_free()
	test_finished.emit(errors.is_empty())

func _on_tick(snapshot: Dictionary, events: Array) -> void:
	var day: int = mini((int(snapshot.clock.elapsed_minutes) - 1) / 1440, days - 1)
	var current_actions: Dictionary = {}
	for action: Dictionary in snapshot.scheduler.running_actions:
		for actor_id: StringName in action.participants:
			current_actions[actor_id] = action
	var stopped: Dictionary = {}
	for event: Dictionary in events:
		if event.type == &"action_completed":
			for actor_id: StringName in event.actor_ids:
				var id: StringName = event.payload.action_id
				counts[actor_id][id] = counts[actor_id].get(id, 0) + 1
		elif event.type == &"action_failed":
			var reason: StringName = event.payload.get("reason", &"unknown")
			failure_reasons[reason] = failure_reasons.get(reason, 0) + 1
			if reason in [&"path_unreachable", &"path_invalid", &"missing_path"]: path_failures += 1
		if event.type in [&"action_completed", &"action_canceled", &"action_failed"]:
			for actor_id: StringName in event.actor_ids: stopped[actor_id] = true
	for actor_id: StringName in IDS:
		for stat: StringName in STATS:
			var value: float = snapshot.characters[actor_id][stat]
			if not is_finite(value) or value < 0 or value > 100: errors.append("invalid state")
			ranges[actor_id][stat].min = minf(ranges[actor_id][stat].min, value)
			ranges[actor_id][stat].max = maxf(ranges[actor_id][stat].max, value)
		var cell: Vector2i = snapshot.spatial.actors[actor_id].cell
		if cell != previous_cells[actor_id]:
			daily[day][actor_id].move += 5
			idle[actor_id] = 0
		else:
			var action: Dictionary = current_actions.get(actor_id, previous_actions.get(actor_id, {}) if stopped.has(actor_id) else {})
			if action.is_empty():
				daily[day][actor_id].idle += 5
				idle[actor_id] += 1
				idle_max[actor_id] = maxi(idle_max[actor_id], idle[actor_id])
			elif action.status == ActionInstanceScript.Status.PREPARING:
				daily[day][actor_id].wait += 5
				idle[actor_id] = 0
			else:
				var category: String = "work"
				if action.definition_id in [&"rest", &"eat", &"sleep"]: category = str(action.definition_id)
				if action.definition_id == &"together": category = "rest"
				daily[day][actor_id][category] += 5
				idle[actor_id] = 0
		previous_cells[actor_id] = cell
	previous_actions = current_actions
	var active: Dictionary = {}
	for request: Dictionary in snapshot.scheduler.pending_requests:
		active[request.request_id] = true
		pending_ages[request.request_id] = pending_ages.get(request.request_id, 0) + 1
		max_pending = maxi(max_pending, pending_ages[request.request_id])
	for id in pending_ages.keys():
		if not active.has(id): pending_ages.erase(id)
	max_static_memory = maxi(max_static_memory, int(Performance.get_monitor(Performance.MEMORY_STATIC)))
