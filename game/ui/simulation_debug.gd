extends Control

const ScheduleEntryScript = preload("res://core/simulation/schedule_entry.gd")
const SimulationControllerScript = preload("res://core/simulation/simulation_controller.gd")
const SimulationEngineScript = preload("res://core/simulation/simulation_engine.gd")

const ACTIONS: Array[StringName] = [
	&"sleep",
	&"rest",
	&"eat",
	&"train",
	&"stream",
	&"draw",
	&"practice",
	&"together",
	&"use_shared_pc"
]
const ACTION_LABELS: Dictionary[StringName, String] = {
	&"sleep": "睡觉 / Sleep",
	&"rest": "休息 / Rest",
	&"eat": "吃饭 / Eat",
	&"train": "训练 / Train",
	&"stream": "直播 / Stream",
	&"draw": "绘画 / Draw",
	&"practice": "练习 / Practice",
	&"together": "共同休闲 / Together",
	&"use_shared_pc": "使用共享电脑 / Shared PC"
}
const WEEKDAY_LABELS: Array[String] = ["一", "二", "三", "四", "五", "六", "日"]

@onready var _controller: SimulationControllerScript = %Controller
var _engine: SimulationEngineScript
var _clock_label: Label
var _sleep_label: Label
var _schedule_list: ItemList
var _resource_label: Label
var _event_log: RichTextLabel
var _autonomy_toggle: CheckBox
var _auto_sleep_toggle: CheckBox
var _speed_picker: OptionButton
var _pause_button: Button
var _stat_bars: Dictionary[StringName, Dictionary] = {}
var _action_labels: Dictionary[StringName, Label] = {}
var _persona_labels: Dictionary[StringName, Label] = {}
var _schedule_actor_picker: OptionButton
var _schedule_action_picker: OptionButton
var _schedule_policy_picker: OptionButton
var _schedule_hour: SpinBox
var _schedule_minute: SpinBox
var _weekday_toggles: Array[CheckBox] = []
var _event_lines: Array[String] = []
var _schedule_sequence: int = 1


func _ready() -> void:
	_engine = SimulationEngineScript.new()
	_controller.set_engine(_engine)
	_bind_interface()
	_engine.tick_committed.connect(_on_tick_committed)
	_controller.controller_state_changed.connect(_refresh_view)
	_refresh_view()


func _bind_interface() -> void:
	_clock_label = %ClockLabel
	_sleep_label = %SleepLabel
	_schedule_list = %ScheduleList
	_resource_label = %ResourceLabel
	_event_log = %EventLog
	_autonomy_toggle = %AutonomyToggle
	_auto_sleep_toggle = %AutoSleepToggle
	_speed_picker = %SpeedPicker
	_pause_button = %PauseButton
	_schedule_actor_picker = %ScheduleActorPicker
	_schedule_action_picker = %ScheduleActionPicker
	_schedule_policy_picker = %SchedulePolicyPicker
	_schedule_hour = %ScheduleHour
	_schedule_minute = %ScheduleMinute
	_weekday_toggles = [%Day0, %Day1, %Day2, %Day3, %Day4, %Day5, %Day6]
	_pause_button.pressed.connect(_on_pause_pressed)
	%StepButton.pressed.connect(_on_step_pressed)
	_speed_picker.item_selected.connect(_on_speed_selected)
	_auto_sleep_toggle.toggled.connect(_on_auto_sleep_toggled)
	_autonomy_toggle.toggled.connect(_on_autonomy_toggled)
	%AddSchedule.pressed.connect(_on_add_schedule_pressed)
	%RemoveSchedule.pressed.connect(_on_remove_schedule_pressed)
	for multiplier: int in [1, 2, 4, 8]:
		_speed_picker.add_item("%dx" % multiplier, multiplier)
	for action_id: StringName in ACTIONS:
		_schedule_action_picker.add_item(ACTION_LABELS[action_id])
		_schedule_action_picker.set_item_metadata(_schedule_action_picker.item_count - 1, action_id)
	_schedule_policy_picker.add_item("冲突跳过 / SKIP")
	_schedule_policy_picker.set_item_metadata(0, ScheduleEntryScript.MissPolicy.SKIP)
	_schedule_policy_picker.add_item("等待最多60分 / WAIT")
	_schedule_policy_picker.set_item_metadata(1, ScheduleEntryScript.MissPolicy.WAIT)
	for actor_id: StringName in [&"streamer", &"artist"]:
		var panel: Node = %Streamer if actor_id == &"streamer" else %Artist
		_stat_bars[actor_id] = {}
		for stat_id: StringName in [&"energy", &"hunger", &"mood", &"wrist_fatigue"]:
			var line: Node = panel.get_node("Stats/" + String(stat_id))
			_stat_bars[actor_id][stat_id] = {"bar": line.get_node("Bar"), "label": line.get_node("Value")}
		_action_labels[actor_id] = panel.get_node("ActionLabel")
		_persona_labels[actor_id] = panel.get_node("PersonaLabel")
		for button: Button in panel.get_node("Actions").get_children():
			var action_id: StringName = StringName(button.name)
			if action_id == &"cancel":
				button.pressed.connect(_on_cancel_pressed.bind(actor_id))
			else:
				button.pressed.connect(_on_action_pressed.bind(actor_id, action_id))


func _refresh_view() -> void:
	if not is_inside_tree() or _engine == null:
		return
	var snapshot: Dictionary = _engine.get_snapshot()
	var clock: Dictionary = snapshot["clock"]
	var calendar: Dictionary = clock["calendar"]
	_clock_label.text = "%04d-%02d-%02d %02d:%02d · 星期%d · Tick %d / 105120" % [
		calendar["year"],
		calendar["month"],
		calendar["day"],
		calendar["hour"],
		calendar["minute"],
		int(calendar["weekday"]) + 1,
		clock["ticks_completed"]
	]
	_pause_button.text = "继续" if _controller.is_paused() else "暂停"
	_pause_button.disabled = bool(clock["finished"])
	_speed_picker.select(_speed_picker.get_item_index(_controller.get_base_speed()))
	_sleep_label.text = "有效倍率 %dx%s" % [
		_controller.get_effective_speed(),
		"（睡眠快进）" if _controller.is_sleep_fast_forward_active() else ""
	]
	for actor_id: StringName in [&"streamer", &"artist"]:
		var state: Dictionary = snapshot["characters"][actor_id]
		for stat_id: StringName in _stat_bars[actor_id]:
			var widgets: Dictionary = _stat_bars[actor_id][stat_id]
			var value: float = state[stat_id]
			widgets["bar"].value = value
			widgets["label"].text = "%.1f" % value
		_action_labels[actor_id].text = _format_current_action(
			actor_id,
			snapshot["scheduler"]["running_actions"]
		)
		_persona_labels[actor_id].text = _format_persona(snapshot["personas"][actor_id])

	var selected_schedule_id: StringName = &""
	var selected_items: PackedInt32Array = _schedule_list.get_selected_items()
	if not selected_items.is_empty():
		selected_schedule_id = _schedule_list.get_item_metadata(selected_items[0])
	_schedule_list.clear()
	for schedule: Dictionary in snapshot["scheduler"]["schedules"]:
		_schedule_list.add_item("%s · %02d:%02d · %s · %s · 周%s" % [
			schedule["schedule_id"],
			int(schedule["start_minute_of_day"]) / 60,
			int(schedule["start_minute_of_day"]) % 60,
			ACTION_LABELS.get(schedule["action_id"], String(schedule["action_id"])),
			", ".join(schedule["participants"]),
			", ".join(_weekday_names(schedule["weekdays"]))
		])
		_schedule_list.set_item_metadata(_schedule_list.item_count - 1, schedule["schedule_id"])
		if schedule["schedule_id"] == selected_schedule_id:
			_schedule_list.select(_schedule_list.item_count - 1)
	var owners: Dictionary = snapshot["scheduler"]["resource_owners"]
	var resources: Array[String] = []
	var resource_ids: Array = owners.keys()
	resource_ids.sort()
	for resource_id: StringName in resource_ids:
		resources.append("%s → action #%d" % [resource_id, owners[resource_id]])
	var pending: Array = snapshot["scheduler"]["pending_requests"]
	var pending_text: Array[String] = []
	for request: Dictionary in pending:
		pending_text.append("%s (%s) · %s" % [
			request["action_id"],
			", ".join(request["actor_ids"]),
			request["block_reason"] if request["block_reason"] != &"" else "待仲裁"
		])
	_resource_label.text = "资源占用：%s\n待执行请求：%s" % [
		", ".join(resources) if not resources.is_empty() else "无",
		", ".join(pending_text) if not pending_text.is_empty() else "无"
	]
	_event_log.text = "\n".join(_event_lines)


func _format_current_action(actor_id: StringName, running: Array) -> String:
	var instance_id: int = _engine.get_running_instance_id(actor_id)
	if instance_id == 0:
		return "当前：空闲 / IDLE"
	for instance: Dictionary in running:
		if instance["instance_id"] != instance_id:
			continue
		var remaining: int = maxi(
			_engine.get_action_duration_minutes(instance["definition_id"]) - int(instance["progressed_minutes"]),
			0
		)
		return "当前：%s · 剩余 %d 分钟" % [
			ACTION_LABELS.get(instance["definition_id"], String(instance["definition_id"])),
			remaining
		]
	return "当前：行动状态未找到"


func _format_persona(persona: Dictionary) -> String:
	var attribute_labels: Dictionary[StringName, String] = {
		&"discipline": "自律",
		&"focus": "专注",
		&"sociability": "社交",
		&"creativity": "创意",
		&"resilience": "韧性",
		&"practicality": "生活力"
	}
	var values: Array[String] = []
	var attributes: Dictionary = persona["attributes"]
	for attribute_id: StringName in attributes:
		values.append("%s%d" % [
			attribute_labels.get(attribute_id, String(attribute_id)),
			attributes[attribute_id]
		])
	values.sort()
	var traits: Array[StringName] = persona["trait_ids"]
	return "人格原型（非定案）：%s · 点数 %d/%d · Traits %s" % [
		" / ".join(values),
		persona["allocated_points"],
		persona["allocated_points"] + persona["remaining_points"],
		", ".join(traits) if not traits.is_empty() else "无"
	]


func _on_action_pressed(actor_id: StringName, action_id: StringName) -> void:
	var actor_ids: Array[StringName] = [actor_id]
	if _engine.get_action_participant_count(action_id) == 2:
		actor_ids = [&"streamer", &"artist"]
	_engine.submit_command({
		"type": &"start_action",
		"actor_ids": actor_ids,
		"action_id": action_id,
		"priority": 100
	})


func _on_cancel_pressed(actor_id: StringName) -> void:
	_engine.submit_command({
		"type": &"cancel_actor_action",
		"actor_id": actor_id
	})


func _on_add_schedule_pressed() -> void:
	var action_id: StringName = _schedule_action_picker.get_selected_metadata()
	var actor_selection: int = _schedule_actor_picker.get_selected_id()
	var participants: Array[StringName] = []
	match actor_selection:
		0:
			participants = [&"streamer"]
		1:
			participants = [&"artist"]
		2:
			participants = [&"streamer", &"artist"]
	if action_id == &"together":
		participants = [&"streamer", &"artist"]
	var weekdays: Array[int] = []
	for weekday: int in range(_weekday_toggles.size()):
		if _weekday_toggles[weekday].button_pressed:
			weekdays.append(weekday)
	var entry: ScheduleEntryScript = ScheduleEntryScript.new()
	entry.schedule_id = StringName("debug_schedule_%04d" % _schedule_sequence)
	entry.weekdays = weekdays
	entry.start_minute_of_day = int(_schedule_hour.value) * 60 + int(_schedule_minute.value)
	entry.action_id = action_id
	entry.participants = participants
	entry.miss_policy = _schedule_policy_picker.get_selected_metadata()
	_schedule_sequence += 1
	if not entry.is_valid():
		push_error("日程无效：请检查星期、行动参与人数与行动资格。")
		return
	_engine.submit_command({"type": &"add_schedule_entry", "entry": entry})


func _on_remove_schedule_pressed() -> void:
	var selected: PackedInt32Array = _schedule_list.get_selected_items()
	if selected.is_empty():
		return
	var schedule_id: StringName = _schedule_list.get_item_metadata(selected[0])
	_engine.submit_command({
		"type": &"remove_schedule_entry",
		"schedule_id": schedule_id
	})


func _on_pause_pressed() -> void:
	_controller.set_paused(not _controller.is_paused())


func _on_step_pressed() -> void:
	_controller.step_once()


func _on_speed_selected(index: int) -> void:
	_controller.set_speed(_speed_picker.get_item_id(index))


func _on_auto_sleep_toggled(enabled: bool) -> void:
	_controller.set_auto_sleep_fast_forward_enabled(enabled)


func _on_autonomy_toggled(enabled: bool) -> void:
	_engine.submit_command({"type": &"set_autonomy", "enabled": enabled})


func _on_tick_committed(_snapshot: Dictionary, events: Array) -> void:
	for event: Dictionary in events:
		var actor_text: String = ", ".join(event["actor_ids"])
		_event_lines.append(
			"#%d %05d · %s · %s · %s" % [
				event["event_id"],
				event["minute"],
				event["type"],
				actor_text,
				event["payload"].get("action_id", "")
			]
		)
	while _event_lines.size() > 20:
		_event_lines.pop_front()


func _stat_label(stat_id: StringName) -> String:
	match stat_id:
		&"energy":
			return "精力 / Energy"
		&"hunger":
			return "饥饿 / Hunger"
		&"mood":
			return "心情 / Mood"
		&"wrist_fatigue":
			return "手腕疲劳 / Wrist"
	return String(stat_id)


func _weekday_names(weekdays: Array) -> Array[String]:
	var result: Array[String] = []
	for weekday: int in weekdays:
		result.append(WEEKDAY_LABELS[weekday])
	return result
