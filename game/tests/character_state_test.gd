extends Node


signal test_finished(passed: bool)


func _ready() -> void:
	var state: CharacterState = CharacterState.new()
	state.actor_id = &"streamer"

	state.energy = 120.0
	state.hunger = -5.0
	state.mood = 50.25
	state.wrist_fatigue = 100.0

	if not is_equal_approx(state.energy, 100.0):
		_fail("Energy should be clamped to 100")
		return
	if not is_equal_approx(state.hunger, 0.0):
		_fail("Hunger should be clamped to 0")
		return

	var deltas: Dictionary = {
		"energy": 5.0,
		"hunger": 15.0,
		"mood": -0.25,
		"wrist_fatigue": 1.0
	}
	if not state.apply_delta(deltas):
		_fail("Valid stat deltas should be applied")
		return
	if not is_equal_approx(state.energy, 100.0):
		_fail("Applying energy delta should respect the upper bound")
		return
	if not is_equal_approx(state.hunger, 15.0):
		_fail("Applying hunger delta should update the stat")
		return
	if not is_equal_approx(state.mood, 50.0):
		_fail("Applying mood delta should update the stat")
		return
	if not is_equal_approx(state.wrist_fatigue, 100.0):
		_fail("Applying wrist fatigue delta should respect the upper bound")
		return

	var snapshot: Dictionary = state.snapshot()
	if snapshot.get("actor_id") != &"streamer":
		_fail("Snapshot should include actor_id")
		return
	snapshot["energy"] = 0.0
	if not is_equal_approx(state.energy, 100.0):
		_fail("Snapshot changes should not mutate the state")
		return

	print("Character state test passed")
	test_finished.emit(true)


func _fail(message: String) -> void:
	push_error(message)
	test_finished.emit(false)
