class_name Dates
## Calendar dates as whole day numbers (days since 1970-01-01) and as "YYYY-MM-DD" text.

const NONE := -1000000
const MONTH_NAMES := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const DAY_NAMES := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]


static func from_parts(year: int, month: int, day: int) -> int:
	var y := year - (1 if month <= 2 else 0)
	var era := floori(y / 400.0)
	var year_of_era := y - era * 400
	var day_of_year := (153 * (month + (-3 if month > 2 else 9)) + 2) / 5 + day - 1
	var day_of_era := year_of_era * 365 + year_of_era / 4 - year_of_era / 100 + day_of_year
	return era * 146097 + day_of_era - 719468


## Returns year, month and day.
static func parts(day: int) -> Vector3i:
	var z := day + 719468
	var era := floori(z / 146097.0)
	var doe := z - era * 146097
	var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
	var doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
	var mp := (5 * doy + 2) / 153
	var month := mp + (3 if mp < 10 else -9)
	return Vector3i(yoe + era * 400 + (1 if month <= 2 else 0), month, doy - (153 * mp + 2) / 5 + 1)


static func days_in_month(year: int, month: int) -> int:
	if month == 2:
		return 29 if (year % 4 == 0 and year % 100 != 0) or year % 400 == 0 else 28
	return 30 if month in [4, 6, 9, 11] else 31


## Returns NONE when the text is not a real date.
static func parse(text: String) -> int:
	var pieces := text.strip_edges().split("-")
	if pieces.size() != 3:
		return NONE
	for piece in pieces:
		if not piece.is_valid_int():
			return NONE
	var year := pieces[0].to_int()
	var month := pieces[1].to_int()
	var day := pieces[2].to_int()
	if year < 1900 or year > 2200 or month < 1 or month > 12 or day < 1 or day > days_in_month(year, month):
		return NONE
	return from_parts(year, month, day)


static func text(day: int) -> String:
	var p := parts(day)
	return "%04d-%02d-%02d" % [p.x, p.y, p.z]


static func short_text(day: int) -> String:
	var p := parts(day)
	return "%s %d %s" % [DAY_NAMES[weekday(day)], p.z, MONTH_NAMES[p.y - 1]]


static func month_text(day: int) -> String:
	var p := parts(day)
	return "%s %d" % [MONTH_NAMES[p.y - 1], p.x]


static func today() -> int:
	return parse(Time.get_date_string_from_system())


## 0 is Monday, 6 is Sunday.
static func weekday(day: int) -> int:
	return posmod(day + 3, 7)


## Adds calendar months; a day that does not exist falls back to the last day of the month.
static func add_months(day: int, count: int) -> int:
	var p := parts(day)
	var months := p.x * 12 + p.y - 1 + count
	var year := floori(months / 12.0)
	var month := posmod(months, 12) + 1
	return from_parts(year, month, mini(p.z, days_in_month(year, month)))


## Position on a time axis: 2026.0 is 1 January 2026, and every month is 1/12 wide.
static func to_x(day: int) -> float:
	var p := parts(day)
	return p.x + (p.y - 1 + (p.z - 1.0) / days_in_month(p.x, p.y)) / 12.0


static func from_x(x: float) -> int:
	var months := x * 12.0
	var whole := floori(months + 0.0001)
	var year := floori(whole / 12.0)
	var month := posmod(whole, 12) + 1
	var length := days_in_month(year, month)
	return from_parts(year, month, clampi(roundi((months - whole) * length) + 1, 1, length))


static func years_between(from: int, to: int) -> float:
	return (to - from) / 365.25
