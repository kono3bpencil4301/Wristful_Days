extends Node
signal test_finished(passed: bool)
## S07：真实空间和默认 Utility AI；默认七天，独立入口可指定天数。
const Grid = preload("res://core/spatial/grid_model.gd")
const Apartment = preload("res://core/spatial/apartment_state.gd")
const Actor = preload("res://core/spatial/actor_spatial_state.gd")
const Furniture = preload("res://core/spatial/furniture_def.gd")
const Instance = preload("res://core/spatial/furniture_instance.gd")
const Slot = preload("res://core/spatial/interaction_slot_def.gd")
const Port = preload("res://core/spatial/spatial_action_port.gd")
const SimEngine = preload("res://core/simulation/simulation_engine.gd")
var completions: Dictionary = {&"streamer": {}, &"artist": {}}
var failure_reasons: Dictionary = {}
var failures: Array[String] = []
@export var days: int = 7
var ranges: Dictionary = {}
var pending_age: Dictionary = {}
var max_blocked: int = 0
var block_reasons: Dictionary = {}
var idle_current: Dictionary = {&"streamer": 0, &"artist": 0}
var idle_max: Dictionary = {&"streamer": 0, &"artist": 0}

func _ready() -> void:
	var grid = Grid.new(12, 10)
	var apt = Apartment.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = Actor.new(&"streamer", Vector2i(1, 1))
	apt.actors[&"artist"] = Actor.new(&"artist", Vector2i(1, 2))
	_add_furniture(apt, &"stream_pc", Vector2i(3,2), [&"stream_workstation"], 1, true)
	_add_furniture(apt, &"draw_pc", Vector2i(6,2), [&"draw_workstation"], 1, true)
	_add_furniture(apt, &"shared_pc", Vector2i(9,2), [&"shared_workstation"], 1, true)
	_add_furniture(apt, &"bed", Vector2i(4,6), [&"sleep_slot"], 2, false)
	_add_furniture(apt, &"table", Vector2i(7,6), [&"eat_slot"], 2, false)
	_add_furniture(apt, &"sofa", Vector2i(10,6), [&"rest_slot", &"together_slot"], 2, false)
	var engine = SimEngine.new()
	engine.set_spatial_port(Port.new(apt))
	engine.tick_committed.connect(_on_tick)
	for actor_id: StringName in [&"streamer", &"artist"]:
		ranges[actor_id] = {}
		for stat: StringName in [&"energy", &"hunger", &"mood", &"wrist_fatigue"]:
			ranges[actor_id][stat] = {"min": 100.0, "max": 0.0}
	var started_ms: int = Time.get_ticks_msec()
	for tick: int in range(days * 288):
		if not engine.step_tick():
			failures.append("Tick %d failed" % tick)
			break

	print("S07 days: ", days, "; elapsed seconds: ", (Time.get_ticks_msec() - started_ms) / 1000.0, "; longest idle ticks by actor: ", idle_max)
	print("S07 completions by actor: ", completions)
	print("S07 state ranges: ", ranges)
	print("S07 failure reasons: ", failure_reasons, "; pending reasons by tick: ", block_reasons, "; longest pending ticks: ", max_blocked)
	for actor_id: StringName in [&"streamer", &"artist"]:
		var c: Dictionary = completions[actor_id]
		var work: int = c.get(&"stream", 0) + c.get(&"train", 0) + c.get(&"draw", 0) + c.get(&"practice", 0) + c.get(&"use_shared_pc", 0)
		if work == 0: failures.append("%s did not complete work" % actor_id)
		if c.get(&"eat", 0) == 0: failures.append("%s did not eat" % actor_id)
		if c.get(&"sleep", 0) == 0: failures.append("%s did not sleep" % actor_id)
	# 固定夹具的七天回放基线：确保调度优化不改变已完成行动与空闲时间。
	if days == 7:
		var expected: Dictionary = {&"streamer": {&"stream": 64, &"sleep": 7, &"eat": 10, &"rest": 37}, &"artist": {&"draw": 74, &"sleep": 7, &"eat": 10, &"rest": 38}}
		if completions != expected: failures.append("seven-day replay completion counts changed")
		if idle_max != {&"streamer": 13, &"artist": 1}: failures.append("seven-day replay idle lengths changed")
	if max_blocked >= 288: failures.append("a pending request blocked for at least one game day")
	for actor_id: StringName in [&"streamer", &"artist"]:
		if idle_max[actor_id] >= 288: failures.append("%s idle for at least one game day" % actor_id)
	for error: String in failures: push_error(error)
	if failures.is_empty(): print("T2 autonomy passed for ", days, " days")
	test_finished.emit(failures.is_empty())

func _on_tick(snapshot: Dictionary, events: Array) -> void:
	for actor_id: StringName in [&"streamer", &"artist"]:
		for stat: StringName in [&"energy", &"hunger", &"mood", &"wrist_fatigue"]:
			var value: float = snapshot.characters[actor_id][stat]
			if not is_finite(value) or value < 0.0 or value > 100.0: failures.append("invalid state %s:%s" % [actor_id, stat])
			ranges[actor_id][stat].min = minf(ranges[actor_id][stat].min, value)
			ranges[actor_id][stat].max = maxf(ranges[actor_id][stat].max, value)
	for actor_id: StringName in [&"streamer", &"artist"]:
		if snapshot.scheduler.actor_running_instances.has(actor_id):
			idle_current[actor_id] = 0
		else:
			idle_current[actor_id] += 1
			idle_max[actor_id] = maxi(idle_max[actor_id], idle_current[actor_id])
	var active_requests: Dictionary = {}
	for request: Dictionary in snapshot.scheduler.pending_requests:
		var id: int = request.request_id
		active_requests[id] = true
		pending_age[id] = pending_age.get(id, 0) + 1
		max_blocked = maxi(max_blocked, pending_age[id])
		var reason: StringName = request.block_reason
		block_reasons[reason] = block_reasons.get(reason, 0) + 1
	for id in pending_age.keys():
		if not active_requests.has(id): pending_age.erase(id)
	for event: Dictionary in events:
		if event.type == &"action_completed":
			for actor_id: StringName in event.actor_ids:
				var id: StringName = event.payload.action_id
				completions[actor_id][id] = completions[actor_id].get(id, 0) + 1
		elif event.type == &"action_failed":
			var reason: StringName = event.payload.get("reason", &"unknown")
			failure_reasons[reason] = failure_reasons.get(reason, 0) + 1

func _add_furniture(apt, id: StringName, position: Vector2i, capabilities: Array[StringName], count: int, exclusive: bool) -> void:
	var definition = Furniture.new()
	definition.type_id = id
	definition.footprint.append(Vector2i.ZERO)
	definition.exclusive_device = exclusive
	for i: int in range(count):
		var slot = Slot.new()
		slot.slot_id = StringName("slot_%d" % i)
		slot.offset = Vector2i(i, 1)
		slot.capabilities.assign(capabilities)
		definition.slots.append(slot)
	apt.definitions[id] = definition
	var furniture = Instance.new(id, id, position)
	apt.furniture[id] = furniture
	apt.grid.set_occupancy(furniture.occupied_cells(definition), id, true)
