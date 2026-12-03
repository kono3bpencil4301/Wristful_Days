class_name GameClock
extends RefCounted

const TICK_MINUTES: int = 5
const MINUTES_PER_DAY: int = 1440
const END_MINUTE: int = 525600
const DAYS_IN_MONTH: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var _elapsed_minutes: int = 0


func _init(initial_elapsed_minutes: int = 0) -> void:
    assert(
        initial_elapsed_minutes >= 0
            and initial_elapsed_minutes <= END_MINUTE
            and initial_elapsed_minutes % TICK_MINUTES == 0,
        "Initial game time must be an in-range multiple of the simulation tick."
    )
    _elapsed_minutes = initial_elapsed_minutes


func advance_tick() -> bool:
    if is_finished():
        return false
    _elapsed_minutes = mini(_elapsed_minutes + TICK_MINUTES, END_MINUTE)
    return true

func get_elapsed_minutes() -> int:
    return _elapsed_minutes

func get_day_index() -> int:
    return _elapsed_minutes / MINUTES_PER_DAY

static func is_leap_year(year: int) -> bool:
    return year % 400 == 0 or (year % 4 == 0 and year % 100 != 0)

func get_calendar() -> Dictionary:
    var total_days: int = get_day_index()
    var year: int = 2018
    var month: int = 1

    # 减掉完整的年
    while true:
        var y_days: int = 366 if is_leap_year(year) else 365
        if total_days < y_days:
            break
        total_days -= y_days
        year += 1

    # 减掉完整的月，算出当月第几天
    while true:
        var m_len: int = DAYS_IN_MONTH[month - 1]
        if month == 2 and is_leap_year(year):
            m_len = 29
        if total_days < m_len:
            break
        total_days -= m_len
        month += 1

    var day: int = total_days + 1
    var day_minutes: int = _elapsed_minutes % MINUTES_PER_DAY
    var hour: int = day_minutes / 60
    var minute: int = day_minutes % 60
    var weekday: int = get_day_index() % 7

    return {
        "year": year,
        "month": month,
        "day": day,
        "hour": hour,
        "minute": minute,
        "weekday": weekday
    }

func is_finished() -> bool:
    return _elapsed_minutes >= END_MINUTE


func get_finished() -> bool:
    return is_finished()