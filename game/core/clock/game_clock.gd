class_name GameClock
extends RefCounted

const TICK_MINUTES: int = 5
const MINUTES_PER_DAY: int = 1440
const END_MINUTES: int = 525600
const DAYS_IN_MONTH: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var _elapsed_minutes: int = 0

func advance_tick() -> bool:
    # TODO: 成功推进一个tick，返回true，到终点返回false
    if get_finished():
        return false
    _elapsed_minutes += TICK_MINUTES
    return true

func get_elapsed_minutes() -> int:
    return _elapsed_minutes

func get_day_index() -> int:
    return floori(float(_elapsed_minutes) / MINUTES_PER_DAY)

static func is_leap_year(year: int) -> bool:
    return year % 400 == 0 or (year % 4 == 0 and year % 100 != 0)

func get_calendar() -> Dictionary:
    var total_days: int = get_day_index()
    var year: int = 2018
    var month: int = 1

    # 减掉完整的年
    while true:
        var y_days := 366 if is_leap_year(year) else 365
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
    var hour: int = floori(float(day_minutes) / 60.0)
    var minute: int = day_minutes % 60
    var weekday: int = (get_day_index() + 1) % 7

    return {
        "year": year,
        "month": month,
        "day": day,
        "hour": hour,
        "minute": minute,
        "weekday": weekday
    }

func get_finished() -> bool:
    # TODO: 判断是否已经到达终点
    if _elapsed_minutes >= END_MINUTES:
        return true
    return false