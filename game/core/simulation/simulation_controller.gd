class_name SimulationController
extends Node

signal controller_state_changed

const SimulationEngineScript = preload("res://core/simulation/simulation_engine.gd")

@export_range(0.01, 60.0, 0.01) var seconds_per_tick: float = 2.0
@export_range(1, 256, 1) var max_ticks_per_frame: int = 64
@export_range(2, 128, 1) var sleep_speed_multiplier: int = 32

var _engine: SimulationEngineScript
var _base_speed: int = 1
var _paused: bool = false
var _auto_sleep_fast_forward_enabled: bool = true
var _sleep_fast_forward_blocked: bool = false
var _tick_credit: float = 0.0
var _pending_real_seconds: float = 0.0
var _command_revision: int = 0


func _ready() -> void:
	if _engine == null:
		_engine = SimulationEngineScript.new()
	_engine.command_submitted.connect(_on_command_submitted)


func _process(delta: float) -> void:
	if _paused or _engine == null or _engine.is_finished():
		return
	if not is_finite(delta) or delta < 0.0:
		push_error("SimulationController received invalid frame delta.")
		return
	if not is_finite(seconds_per_tick) or seconds_per_tick <= 0.0:
		push_error("seconds_per_tick must be a positive finite value.")
		return

	var remaining_seconds: float = _pending_real_seconds + delta
	_pending_real_seconds = 0.0
	var completed_this_frame: int = 0
	while remaining_seconds > 0.0 and completed_this_frame < max_ticks_per_frame:
		var effective_speed: int = get_effective_speed()
		if effective_speed <= 0:
			_pending_real_seconds = remaining_seconds
			break
		var ticks_per_second: float = float(effective_speed) / seconds_per_tick
		var needed_seconds: float = (1.0 - _tick_credit) / ticks_per_second
		if remaining_seconds + 0.0000001 < needed_seconds:
			_tick_credit += remaining_seconds * ticks_per_second
			remaining_seconds = 0.0
			break
		remaining_seconds = maxf(remaining_seconds - needed_seconds, 0.0)
		_tick_credit = 0.0
		var command_revision_before_tick: int = _command_revision
		if not _engine.step_tick():
			if not _engine.is_finished():
				_pending_real_seconds = remaining_seconds
			break
		if _command_revision == command_revision_before_tick:
			_sleep_fast_forward_blocked = false
		completed_this_frame += 1
		if _engine.is_finished():
			_pending_real_seconds = 0.0
			_tick_credit = 0.0
			break
	if completed_this_frame >= max_ticks_per_frame:
		_pending_real_seconds = remaining_seconds
	if completed_this_frame > 0:
		controller_state_changed.emit()


func set_engine(engine: SimulationEngineScript) -> void:
	if engine == null:
		push_error("SimulationController requires a valid SimulationEngine.")
		return
	if _engine != null and _engine.command_submitted.is_connected(_on_command_submitted):
		_engine.command_submitted.disconnect(_on_command_submitted)
	_engine = engine
	if is_inside_tree() and not _engine.command_submitted.is_connected(_on_command_submitted):
		_engine.command_submitted.connect(_on_command_submitted)
	controller_state_changed.emit()


func get_engine() -> SimulationEngineScript:
	return _engine


func set_paused(value: bool) -> void:
	if _paused == value:
		return
	_paused = value
	controller_state_changed.emit()


func is_paused() -> bool:
	return _paused


func set_speed(multiplier: int) -> bool:
	if multiplier not in [1, 2, 4, 8]:
		return false
	_base_speed = multiplier
	controller_state_changed.emit()
	return true


func get_base_speed() -> int:
	return _base_speed


func get_effective_speed() -> int:
	if _paused or _engine == null or _engine.is_finished():
		return 0
	if _auto_sleep_fast_forward_enabled and not _sleep_fast_forward_blocked \
			and _engine.both_sleeping():
		return maxi(_base_speed, sleep_speed_multiplier)
	return _base_speed


func set_auto_sleep_fast_forward_enabled(value: bool) -> void:
	if _auto_sleep_fast_forward_enabled == value:
		return
	_auto_sleep_fast_forward_enabled = value
	controller_state_changed.emit()


func is_auto_sleep_fast_forward_enabled() -> bool:
	return _auto_sleep_fast_forward_enabled


func is_sleep_fast_forward_active() -> bool:
	return get_effective_speed() > _base_speed


func step_once() -> bool:
	if not _paused or _engine == null:
		return false
	var command_revision_before_tick: int = _command_revision
	var stepped: bool = _engine.step_tick()
	if stepped:
		if _command_revision == command_revision_before_tick:
			_sleep_fast_forward_blocked = false
		if _engine.is_finished():
			_pending_real_seconds = 0.0
			_tick_credit = 0.0
		controller_state_changed.emit()
	return stepped


func get_tick_credit() -> float:
	return _tick_credit


func get_pending_real_seconds() -> float:
	return _pending_real_seconds


func _on_command_submitted() -> void:
	_command_revision += 1
	_sleep_fast_forward_blocked = true
	controller_state_changed.emit()
