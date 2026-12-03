extends Node
signal test_finished(passed: bool)
const Grid = preload("res://core/spatial/grid_model.gd")
const Apartment = preload("res://core/spatial/apartment_state.gd")
const Actor = preload("res://core/spatial/actor_spatial_state.gd")
const Furniture = preload("res://core/spatial/furniture_def.gd")
const Instance = preload("res://core/spatial/furniture_instance.gd")
const Slot = preload("res://core/spatial/interaction_slot_def.gd")
const Definition = preload("res://core/simulation/action_def.gd")
const Reservations = preload("res://core/simulation/resource_reservations.gd")
const Resolver = preload("res://core/spatial/interaction_resolver.gd")
var failed: int = 0

func _ready() -> void:
	var grid = Grid.new(8, 4)
	var apt = Apartment.new(grid, Vector2i.ZERO)
	apt.actors[&"streamer"] = Actor.new(&"streamer", Vector2i(0,0))
	apt.actors[&"artist"] = Actor.new(&"artist", Vector2i(0,1))
	var furniture = Furniture.new()
	furniture.type_id = &"sofa"
	for i: int in range(2):
		var slot = Slot.new()
		slot.slot_id = StringName("slot_%d" % i)
		slot.offset = Vector2i(i, 1)
		slot.capabilities.append(&"together_slot")
		furniture.slots.append(slot)
	apt.definitions[&"sofa"] = furniture
	apt.furniture[&"sofa_a"] = Instance.new(&"sofa_a", &"sofa", Vector2i(4,0))
	var definition = Definition.new()
	definition.required_capability = &"together_slot"
	var reservations = Reservations.new()
	var resolver = Resolver.new()
	var actors: Array[StringName] = [&"streamer", &"artist"]
	var result: Dictionary = resolver.plan(actors, definition, apt, reservations)
	_check(result.ok, "joint targets reachable")
	if result.ok:
		_check(result.assignments[0].resource != result.assignments[1].resource, "different slots for joint action")
		_check(result.assignments[0].cell != result.assignments[1].cell, "different cells for joint action")
	var locked: Array[StringName] = [&"furniture:sofa_a:slot:slot_0"]
	reservations.try_reserve(locked, 1)
	_check(not resolver.plan(actors, definition, apt, reservations).ok, "single free slot cannot serve two actors")
	_check(reservations.snapshot().size() == 1, "planning never reserves partial targets")
	reservations.release_owned_by(1)
	furniture.exclusive_device = true
	var device: Array[StringName] = [&"furniture:sofa_a:device"]
	reservations.try_reserve(device, 2)
	_check(not resolver.plan(actors, definition, apt, reservations).ok, "device lock excludes all slots")
	reservations.release_owned_by(2)
	for y: int in range(4): grid.set_wall(Vector2i(2,y), true)
	_check(not resolver.plan(actors, definition, apt, reservations).ok, "unreachable slots rejected")
	_check(reservations.snapshot().is_empty(), "failed plan leaves no reservations")
	if failed == 0: print("T2 interaction tests passed")
	test_finished.emit(failed == 0)

func _check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failed += 1
