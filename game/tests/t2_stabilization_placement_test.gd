extends Node
## 装修事务稳定性回归：预览不能与任意合法家具 ID 冲突。
signal test_finished(passed: bool)
var failures: int = 0

func _ready() -> void:
	_test_preview_reserved_id()
	_test_rejected_transactions()
	_test_reachability_and_rotations()
	_test_competing_slot_actions()
	_test_namespaced_ids_do_not_false_lock()
	_test_ambiguous_resource_keys()
	if failures == 0:
		print("T2.11 placement stability passed")
	test_finished.emit(failures == 0)

func _test_preview_reserved_id() -> void:
	var grid := GridModel.new(8, 8)
	var apt := ApartmentState.new(grid, Vector2i.ZERO)
	var bed := FurnitureDef.new()
	bed.type_id = &"bed"
	bed.footprint = [Vector2i.ZERO]
	var slot := InteractionSlotDef.new()
	slot.slot_id = &"sleep"
	slot.offset = Vector2i(0, 1)
	slot.capabilities = [&"sleep_slot"]
	bed.slots = [slot]
	var block := FurnitureDef.new()
	block.type_id = &"block"
	block.footprint = [Vector2i.ZERO]
	apt.definitions[bed.type_id] = bed
	apt.definitions[block.type_id] = block
	apt.required_capabilities = [&"sleep_slot"]
	var service := PlacementService.new(apt)
	_check(service.apply({"operation": &"place", "instance_id": &"__preview__", "type_id": &"bed", "anchor": Vector2i(3, 3)}).ok, "fixture bed accepted")
	var before := apt.snapshot()
	var preview := service.preview_place(&"block", Vector2i(5, 3), 0)
	_check(preview.ok, "preview must not hide an existing __preview__ ID")
	_check(apt.snapshot() == before, "preview must not modify state")
	var commit := service.apply({"operation": &"place", "instance_id": &"block1", "type_id": &"block", "anchor": Vector2i(5, 3), "layout_revision": preview.layout_revision})
	_check(commit.ok == preview.ok, "preview result must agree with unchanged-layout commit")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _test_rejected_transactions() -> void:
	var grid := GridModel.new(7, 7)
	var apt := ApartmentState.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = Vector2i(1, 1)
	var bed := FurnitureDef.new()
	bed.type_id = &"bed"
	bed.footprint = [Vector2i.ZERO]
	var slot := InteractionSlotDef.new()
	slot.slot_id = &"sleep"
	slot.offset = Vector2i(0, 1)
	slot.capabilities = [&"sleep_slot"]
	bed.slots = [slot]
	var block := FurnitureDef.new()
	block.type_id = &"block"
	block.footprint = [Vector2i.ZERO]
	var long := FurnitureDef.new()
	long.type_id = &"long"
	long.footprint = [Vector2i.ZERO, Vector2i.RIGHT]
	for definition in [bed, block, long]: apt.definitions[definition.type_id] = definition
	apt.required_capabilities = [&"sleep_slot"]
	var locks := ResourceReservations.new()
	var service := PlacementService.new(apt, locks)
	# Seed before enabling the minimum facility constraint.
	apt.required_capabilities.clear()
	_check(service.apply({"operation": &"place", "instance_id": &"bed1", "type_id": &"bed", "anchor": Vector2i(4, 3)}).ok, "bed fixture")
	apt.required_capabilities = [&"sleep_slot"]
	var before := apt.snapshot()
	var candidates: Array[Dictionary] = [
		{"operation": &"place", "instance_id": &"outside", "type_id": &"long", "anchor": Vector2i(6, 6)},
		{"operation": &"place", "instance_id": &"overlap", "type_id": &"block", "anchor": Vector2i(4, 3)},
		{"operation": &"place", "instance_id": &"entry", "type_id": &"block", "anchor": Vector2i.ZERO},
		{"operation": &"place", "instance_id": &"actor", "type_id": &"block", "anchor": Vector2i(1, 1)},
		{"operation": &"place", "instance_id": &"slot", "type_id": &"block", "anchor": Vector2i(4, 4)},
		{"operation": &"remove", "instance_id": &"bed1"},
		{"operation": &"move", "instance_id": &"bed1", "anchor": Vector2i(3, 3), "layout_revision": 0},
		{"operation": &"place", "instance_id": &"bed1", "type_id": &"block", "anchor": Vector2i(3, 3)}
	]
	for command: Dictionary in candidates:
		_check(not service.apply(command).ok, "invalid transaction rejected: " + str(command))
		_check(apt.snapshot() == before, "failed transaction preserves complete layout")
	var lock_ids: Array[StringName] = [&"furniture:bed1:slot:sleep"]
	_check(locks.try_reserve(lock_ids, 42), "slot reservation succeeds")
	_check(not service.preview_move(&"bed1", Vector2i(3, 3), 0).ok, "reserved furniture preview rejected")
	_check(not service.apply({"operation": &"move", "instance_id": &"bed1", "anchor": Vector2i(3, 3)}).ok, "reserved furniture move rejected")
	_check(not service.apply({"operation": &"remove", "instance_id": &"bed1"}).ok, "reserved furniture removal rejected")
	_check(apt.snapshot() == before and locks.get_owner(lock_ids[0]) == 42, "reservation and layout unchanged")
	locks.release_owned_by(42)
	# Failed attempts above must not append undo entries.
	apt.required_capabilities.clear()
	_check(service.undo().ok and apt.furniture.is_empty(), "undo history contains only successful transaction")

func _test_reachability_and_rotations() -> void:
	var grid := GridModel.new(5, 3)
	grid.set_wall(Vector2i(2, 0), true)
	grid.set_wall(Vector2i(2, 2), true)
	var apt := ApartmentState.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = Vector2i(4, 1)
	var block := FurnitureDef.new()
	block.type_id = &"block"
	block.footprint = [Vector2i.ZERO]
	apt.definitions[block.type_id] = block
	var service := PlacementService.new(apt)
	var before := apt.snapshot()
	_check(not service.apply({"operation": &"place", "instance_id": &"gate", "type_id": &"block", "anchor": Vector2i(2, 1)}).ok, "blocking only path rejected")
	_check(apt.snapshot() == before, "blocking path rejection is atomic")
	var definition := FurnitureDef.new()
	definition.footprint = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN]
	var instance := FurnitureInstance.new(&"shape", &"shape", Vector2i(3, 3))
	var original: Array[Vector2i] = instance.occupied_cells(definition)
	instance.rotation_deg = 90
	_check(instance.occupied_cells(definition).has(Vector2i(3, 4)), "90 degree footprint")
	instance.rotation_deg = 180
	_check(instance.occupied_cells(definition).has(Vector2i(2, 3)), "180 degree footprint")
	instance.rotation_deg = 270
	_check(instance.occupied_cells(definition).has(Vector2i(3, 2)), "270 degree footprint")
	instance.rotation_deg = 360
	_check(instance.occupied_cells(definition) == original, "four turns restore footprint")

func _test_competing_slot_actions() -> void:
	var grid := GridModel.new(8, 4)
	var apt := ApartmentState.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = ActorSpatialState.new(&"streamer", Vector2i(0, 0))
	apt.actors[&"artist"] = ActorSpatialState.new(&"artist", Vector2i(0, 1))
	var bed := FurnitureDef.new()
	bed.type_id = &"bed"
	bed.footprint = [Vector2i.ZERO]
	var slot := InteractionSlotDef.new()
	slot.slot_id = &"single"
	slot.offset = Vector2i(0, 1)
	slot.capabilities = [&"sleep_slot"]
	bed.slots = [slot]
	apt.definitions[bed.type_id] = bed
	var item := FurnitureInstance.new(&"bed1", &"bed", Vector2i(6, 1))
	apt.furniture[item.instance_id] = item
	grid.set_occupancy(item.occupied_cells(bed), item.instance_id, true)
	var engine := SimulationEngine.new()
	engine.set_spatial_port(SpatialActionPort.new(apt))
	engine.submit_command({"type": &"set_autonomy", "enabled": false})
	engine.submit_command({"type": &"start_action", "action_id": &"sleep", "actor_ids": [&"streamer"]})
	engine.submit_command({"type": &"start_action", "action_id": &"sleep", "actor_ids": [&"artist"]})
	engine.step_tick()
	var snapshot := engine.get_snapshot()
	_check(snapshot.scheduler.running_actions.size() == 1, "one slot permits only one active action")
	_check(snapshot.scheduler.pending_requests.size() == 1, "competing request waits")
	_check(snapshot.scheduler.resource_owners.size() == 1, "one slot has one owner")
	_check(not engine.both_sleeping(), "travelling is not simultaneous sleep")
	engine.submit_command({"type": &"cancel_actor_action", "actor_id": &"streamer"})
	engine.step_tick()
	snapshot = engine.get_snapshot()
	_check(snapshot.scheduler.running_actions.size() == 1, "second actor acquires after release")
	_check(snapshot.scheduler.actor_running_instances.has(&"artist"), "waiting artist became active")
	engine.submit_command({"type": &"cancel_actor_action", "actor_id": &"artist"})
	engine.step_tick()
	_check(engine.get_snapshot().scheduler.resource_owners.is_empty(), "final cancellation releases unique slot")

func _test_namespaced_ids_do_not_false_lock() -> void:
	var grid := GridModel.new(9, 8)
	var apt := ApartmentState.new(grid, Vector2i.ZERO)
	var bed := FurnitureDef.new()
	bed.type_id = &"bed"
	bed.footprint = [Vector2i.ZERO]
	var slot := InteractionSlotDef.new()
	slot.slot_id = &"sleep"
	slot.offset = Vector2i(0, 1)
	slot.capabilities = [&"sleep_slot"]
	bed.slots = [slot]
	apt.definitions[bed.type_id] = bed
	var locks := ResourceReservations.new()
	var service := PlacementService.new(apt, locks)
	_check(service.apply({"operation": &"place", "instance_id": &"bed", "type_id": &"bed", "anchor": Vector2i(3, 3)}).ok, "first bed setup")
	_check(service.apply({"operation": &"place", "instance_id": &"bed:extra", "type_id": &"bed", "anchor": Vector2i(6, 3)}).ok, "namespaced bed setup")
	var lock_ids: Array[StringName] = [ResourceReservations.furniture_slot_id(&"bed:extra", &"sleep")]
	_check(locks.try_reserve(lock_ids, 9), "second bed lock setup")
	_check(service.preview_move(&"bed", Vector2i(3, 4), 0).ok, "second bed lock must not lock prefix ID bed")
	_check(not service.preview_move(&"bed:extra", Vector2i(6, 4), 0).ok, "locked bed remains protected")

func _test_ambiguous_resource_keys() -> void:
	var grid := GridModel.new(9, 7)
	var apt := ApartmentState.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = ActorSpatialState.new(&"streamer", Vector2i.ZERO)
	for definition_data: Array in [[&"a", &"p:slot:q"], [&"b", &"q"]]:
		var definition := FurnitureDef.new()
		definition.type_id = definition_data[0]
		definition.footprint = [Vector2i.ZERO]
		var slot := InteractionSlotDef.new()
		slot.slot_id = definition_data[1]
		slot.offset = Vector2i(0, 1)
		slot.capabilities = [&"sleep_slot"]
		definition.slots = [slot]
		apt.definitions[definition.type_id] = definition
	apt.furniture[&"bed"] = FurnitureInstance.new(&"bed", &"a", Vector2i(3, 2))
	apt.furniture[&"bed:slot:p"] = FurnitureInstance.new(&"bed:slot:p", &"b", Vector2i(6, 2))
	var locks := ResourceReservations.new()
	_check(ResourceReservations.furniture_slot_id(&"bed", &"p:slot:q") != ResourceReservations.furniture_slot_id(&"bed:slot:p", &"q"), "encoded keys uniquely identify components")
	_check(ResourceReservations.furniture_slot_id(&"bed%3Aextra", &"sleep") != ResourceReservations.furniture_slot_id(&"bed:extra", &"sleep"), "percent escape cannot alias separator")
	_check(ResourceReservations.furniture_slot_id(&"bed", &"sleep") == &"furniture:bed:slot:sleep", "ordinary ID remains compatible")
	var lock_ids: Array[StringName] = [ResourceReservations.furniture_slot_id(&"bed", &"p:slot:q")]
	_check(locks.try_reserve(lock_ids, 1), "first ambiguous-form resource reserved")
	var action := ActionDef.new()
	action.required_capability = &"sleep_slot"
	var actors: Array[StringName] = [&"streamer"]
	var plan: Dictionary = InteractionResolver.new().plan(actors, action, apt, locks)
	_check(plan.ok, "different namespaced instance and slot must not share a lock")
