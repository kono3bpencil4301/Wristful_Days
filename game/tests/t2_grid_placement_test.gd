extends Node

signal test_finished(passed: bool)

func _ready() -> void:
	var g := GridModel.new(5, 5)
	if not (not g.is_floor(Vector2i(-1, 0))):
		push_error("t2_grid_placement_test.gd failed at check 5")
		test_finished.emit(false)
		return
	g.set_wall(Vector2i(1, 1), true)
	if not (not g.is_walkable(Vector2i(1, 1))):
		push_error("t2_grid_placement_test.gd failed at check 7")
		test_finished.emit(false)
		return
	var a := ApartmentState.new(g, Vector2i.ZERO)
	a.actors[&"streamer"] = Vector2i(0, 1)
	var d := FurnitureDef.new()
	d.type_id = &"desk"
	d.footprint = [Vector2i.ZERO, Vector2i(1, 0)]
	a.definitions[d.type_id] = d
	var service := PlacementService.new(a)
	var snapshot := a.snapshot()
	if not (not service.preview_place(&"desk", Vector2i(4, 4), 0).ok):
		push_error("t2_grid_placement_test.gd failed at check 16")
		test_finished.emit(false)
		return
	if not (a.snapshot() == snapshot):
		push_error("t2_grid_placement_test.gd failed at check 17")
		test_finished.emit(false)
		return
	var cmd := {"operation": &"place", "instance_id": &"desk_1", "type_id": &"desk", "anchor": Vector2i(2, 2), "rotation": 0}
	if not (service.apply(cmd).ok):
		push_error("t2_grid_placement_test.gd failed at check 19")
		test_finished.emit(false)
		return
	if not (g.revision == 1 and g.get_owner(Vector2i(3, 2)) == &"desk_1"):
		push_error("t2_grid_placement_test.gd failed at check 20")
		test_finished.emit(false)
		return
	var before := a.snapshot()
	if not (not service.apply(cmd).ok and a.snapshot() == before):
		push_error("t2_grid_placement_test.gd failed at check 22")
		test_finished.emit(false)
		return
	if not (service.apply({"operation": &"move", "instance_id": &"desk_1", "anchor": Vector2i(2, 2), "rotation": 90}).ok):
		push_error("t2_grid_placement_test.gd failed at check 23")
		test_finished.emit(false)
		return
	if not (g.get_owner(Vector2i(3, 2)) == &"" and g.get_owner(Vector2i(2, 3)) == &"desk_1"):
		push_error("t2_grid_placement_test.gd failed at check 24")
		test_finished.emit(false)
		return
	if not (not service.apply({"operation": &"remove", "instance_id": &"desk_1", "layout_revision": 0}).ok):
		push_error("t2_grid_placement_test.gd failed at check 25")
		test_finished.emit(false)
		return
	if not (service.apply({"operation": &"remove", "instance_id": &"desk_1"}).ok):
		push_error("t2_grid_placement_test.gd failed at check 26")
		test_finished.emit(false)
		return
	if not (g.revision == 3 and g.get_owner(Vector2i(2, 2)) == &""):
		push_error("t2_grid_placement_test.gd failed at check 27")
		test_finished.emit(false)
		return
	if service.apply(cmd).ok:
		push_error("Removed instance ID must not be reused")
		test_finished.emit(false)
		return
	if not service.undo().ok or g.get_owner(Vector2i(2, 2)) != &"desk_1":
		push_error("Undo remove must restore the instance")
		test_finished.emit(false)
		return
	if not service.undo().ok or g.get_owner(Vector2i(3, 2)) != &"desk_1":
		push_error("Undo move must restore original footprint")
		test_finished.emit(false)
		return
	print("T2 grid and placement passed")
	test_finished.emit(true)
