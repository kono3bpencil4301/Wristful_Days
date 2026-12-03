extends Node2D
## 角色脚底为原点；只对已提交的 Tick 轨迹做视觉插值，不驱动模拟。
@export var actor_id: StringName = &"streamer"
var _clock: Node
var _trajectory: PackedVector2Array = []
var _progress: float = 1.0

func bind_visual_clock(controller: Node) -> void:
	_clock = controller

func set_projected_position(value: Vector2) -> void:
	_trajectory.clear()
	_progress = 1.0
	position = value

# 每次提交覆盖旧轨迹；追赶或高速多个 Tick 的中间帧可被跳过。
# 暂停时手动单步直接显示已提交终点，避免在暂停后继续插值。
func play_committed_trajectory(points: PackedVector2Array) -> void:
	if points.is_empty(): return
	_trajectory = points.duplicate()
	if points.size() == 1 or _clock == null or _clock.get_effective_speed() <= 0:
		_progress = 1.0
		position = points[-1]
		return
	_progress = 0.0
	position = points[0]

func _process(delta: float) -> void:
	if _clock == null or not is_finite(delta) or delta <= 0.0: return
	var speed: int = _clock.get_effective_speed()
	if speed <= 0 or _clock.seconds_per_tick <= 0.0: return
	advance_visual(delta * float(speed) / _clock.seconds_per_tick)

# 以 Tick 分数推进，仅用于绘制；路径每条边按等长分配插值时间。
func advance_visual(tick_fraction: float) -> void:
	if _progress >= 1.0 or _trajectory.size() < 2 or not is_finite(tick_fraction) or tick_fraction <= 0.0: return
	_progress = minf(1.0, _progress + tick_fraction)
	var edges: int = _trajectory.size() - 1
	var scaled: float = _progress * float(edges)
	var index: int = mini(floori(scaled), edges - 1)
	position = _trajectory[index].lerp(_trajectory[index + 1], scaled - float(index))
