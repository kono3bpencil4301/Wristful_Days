class_name SpatialActionPort
extends RefCounted
## 调度器使用的空间适配器；家具预约由 T1 唯一资源表管理。
const Resolver = preload("res://core/spatial/interaction_resolver.gd")
const Placement = preload("res://core/spatial/placement_service.gd")
const Movement = preload("res://core/spatial/movement_service.gd")
var apartment
var placement = null
var resolver = Resolver.new()
var movement = Movement.new()

func _init(state = null) -> void:
	apartment = state

func bind_reservations(reservations) -> void:
	placement = Placement.new(apartment, reservations)

func apply_placement(command: Dictionary) -> Dictionary:
	if placement == null: return {"ok": false, "reason": &"unbound"}
	return placement.apply(command)

func plan(actor_ids: Array[StringName], definition, reservations) -> Dictionary:
	return resolver.plan(actor_ids, definition, apartment, reservations)

func begin_preparation(plan_data: Dictionary) -> bool:
	if int(plan_data.layout_revision) != apartment.grid.get_revision(): return false
	# 先检查全部参与者，再提交路径；失败时不能留下半套准备状态。
	for choice in plan_data.assignments:
		if not apartment.actors.has(choice.actor_id) or choice.path.is_empty(): return false
		if choice.path[0] != apartment.actors[choice.actor_id].cell: return false
	for choice in plan_data.assignments:
		movement.set_path(apartment.actors[choice.actor_id], choice.path, apartment.grid.get_revision())
	return true

func step_preparation(actor_ids: Array[StringName]) -> Dictionary:
	var arrived: Array[StringName] = []
	var all_arrived: bool = true
	var replanned: bool = false
	for actor_id in actor_ids:
		var actor = apartment.actors[actor_id]
		var before: bool = actor.cell == actor.target_cell
		var result: Dictionary = movement.step_tick(actor, apartment.grid)
		if not result.ok: return result
		if result.arrived and not before: arrived.append(actor_id)
		if not result.arrived: all_arrived = false
		if result.replanned: replanned = true
	return {"ok": true, "arrived": arrived, "all_arrived": all_arrived, "replanned": replanned}

func all_arrived(actor_ids: Array[StringName]) -> bool:
	for actor_id in actor_ids:
		if apartment.actors[actor_id].cell != apartment.actors[actor_id].target_cell: return false
	return true

func clear_preparation(actor_ids: Array[StringName]) -> void:
	for actor_id in actor_ids:
		if apartment.actors.has(actor_id): movement.clear(apartment.actors[actor_id])

func snapshot() -> Dictionary:
	var actors: Dictionary = {}
	for id in apartment.actors: actors[id] = apartment.actors[id].snapshot()
	return {"actors": actors, "layout_revision": apartment.grid.get_revision()}
