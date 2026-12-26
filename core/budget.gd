class_name Budget
## Allowance periods, planned expenses and the real spending of a year.

const YEAR_DAYS := 365.25


## The setups must be sorted by "from". Returns start and end (exclusive), cents and the natural length in days.
static func period_at(setups: Array[Dictionary], day: int) -> Dictionary:
	if setups.is_empty():
		return {}
	var index := 0
	for position in setups.size():
		if Dates.parse(setups[position].from) <= day:
			index = position
	var setup := setups[index]
	var whole := _natural_period(setup, day)
	var start := whole.x
	var end := whole.y
	var from := Dates.parse(setup.from)
	if from != Dates.NONE and from <= day:
		start = maxi(start, from)
	if index + 1 < setups.size():
		end = mini(end, Dates.parse(setups[index + 1].from))
	var natural := whole.y - whole.x
	return {"start": start, "end": end, "cents": roundi(float(setup.cents) * (end - start) / natural), "natural": natural, "setup": setup}


static func _natural_period(setup: Dictionary, day: int) -> Vector2i:
	match setup.period:
		"week":
			var start := day - posmod(Dates.weekday(day) - int(setup.start_day), 7)
			return Vector2i(start, start + 7)
		"month":
			var parts := Dates.parts(day)
			var start := _month_start(parts.x, parts.y, setup.start_day)
			if start > day:
				var before := Dates.parts(Dates.from_parts(parts.x, parts.y, 1) - 1)
				return Vector2i(_month_start(before.x, before.y, setup.start_day), start)
			var after := Dates.parts(Dates.add_months(Dates.from_parts(parts.x, parts.y, 1), 1))
			return Vector2i(start, _month_start(after.x, after.y, setup.start_day))
	var length: int = 14 if setup.period == "two_weeks" else setup.days
	var anchor := Dates.parse(setup.anchor)
	if anchor == Dates.NONE:
		anchor = Dates.parse(setup.from)
	var begin := day - posmod(day - anchor, length)
	return Vector2i(begin, begin + length)


static func _month_start(year: int, month: int, start_day: int) -> int:
	return Dates.from_parts(year, month, clampi(start_day, 1, Dates.days_in_month(year, month)))


static func yearly_allowance(setup: Dictionary) -> float:
	var per_year := 12.0
	match setup.period:
		"week":
			per_year = YEAR_DAYS / 7.0
		"two_weeks":
			per_year = YEAR_DAYS / 14.0
		"days":
			per_year = YEAR_DAYS / setup.days
	return setup.cents * per_year


static func yearly_bill(bill: Dictionary) -> float:
	var per_year: float = {"once": 0.0, "weeks": YEAR_DAYS / 7.0, "months": 12.0, "years": 1.0}[bill.unit]
	return bill.cents * per_year / bill.every


static func yearly_total(setups: Array[Dictionary], bills: Array[Dictionary], trips: Array[Dictionary], only_paused := false) -> float:
	var total := 0.0
	if not setups.is_empty() and not only_paused:
		total += yearly_allowance(setups[-1])
	for bill in bills:
		if bill.pause or not only_paused:
			total += yearly_bill(bill)
	for trip in trips:
		if trip.yearly and (trip.pause or not only_paused):
			total += trip.cents
	return total


static func step_bill(bill: Dictionary, day: int, steps := 1) -> int:
	match bill.unit:
		"weeks":
			return day + 7 * bill.every * steps
		"months":
			return Dates.add_months(day, bill.every * steps)
	return Dates.add_months(day, 12 * bill.every * steps)


## Due days from the given day up to, but not including, the end day.
static func bill_days(bill: Dictionary, from: int, to: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var first := Dates.parse(bill.next)
	var until := Dates.parse(bill.until)
	if first == Dates.NONE:
		return result
	for step in (1 if bill.unit == "once" else 3000):
		var day := step_bill(bill, first, step)
		if day >= to or (until != Dates.NONE and day > until):
			break
		if day >= from:
			result.append(day)
	return result


static func trip_days(trip: Dictionary, from: int, to: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var first := Dates.parse(trip.from)
	if first == Dates.NONE:
		return result
	for step in (60 if trip.yearly else 1):
		var day := Dates.add_months(first, step * 12)
		if day >= from and day < to:
			result.append(day)
	return result


## Points for the burndown: the steps of the money left, split where the line crosses the ideal pace.
## Each part is [x1, dollars1, x2, dollars2, state] with state "good", "behind" or "over".
static func burndown(total_cents: int, length: float, purchases: Array[Dictionary], start: int, now: float) -> Dictionary:
	var ordered := purchases.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a.date, a.minute, a.id] < [b.date, b.minute, b.id])
	var total := total_cents / 100.0
	var left_cents := total_cents
	var parts := []
	var from := 0.0
	var stops := []
	for purchase: Dictionary in ordered:
		stops.append([Dates.parse(purchase.date) - start + purchase.minute / 1440.0, purchase.cents])
	now = clampf(now, 0.0, length)
	if stops.is_empty() or now > stops[-1][0]:
		stops.append([now, 0])
	for stop: Array in stops:
		var at: float = clampf(stop[0], from, length)
		var left := left_cents / 100.0
		var turn := at
		if left >= 0.0 and total > 0.0:
			turn = clampf(length * (1.0 - left / total), from, at)
		if turn > from:
			parts.append([from, left, turn, left, "over" if left < 0.0 else "behind"])
		if at > turn:
			parts.append([turn, left, at, left, "good"])
		left_cents -= int(stop[1])
		if int(stop[1]) != 0:
			var after := left_cents / 100.0
			var ideal := total * (1.0 - at / length)
			parts.append([at, left, at, after, "over" if after < 0.0 else ("good" if after >= ideal else "behind")])
		from = at
	return {"parts": parts, "left": left_cents, "ideal": roundi(total_cents * (1.0 - now / length))}


## Planned and real spending of one calendar year.
##
## Everyday money counts from the period of the first logged purchase, so months before the app was used
## do not look like savings. Only logged money counts as real. All amounts are cents.
## "due" lists every planned expense of the year with what was paid for it.
static func year_view(setups: Array[Dictionary], bills: Array[Dictionary], purchases: Array[Dictionary], year: int, today: int) -> Dictionary:
	var start := Dates.from_parts(year, 1, 1)
	var end := Dates.from_parts(year + 1, 1, 1)
	var now := clampi(today + 1, start, end)
	var length := end - start
	var plan := PackedFloat64Array()
	var real := PackedFloat64Array()
	plan.resize(length)
	real.resize(length)
	var result := {"start": start, "end": end, "now": now, "allowance_from": Dates.NONE, "everyday": [0.0, 0.0, 0], "outside": [0.0, 0.0, 0], "areas": {}, "due": [], "payments": []}

	var first := Dates.NONE
	for purchase in purchases:
		var day := Dates.parse(purchase.date)
		if purchase.charge == "allowance" and day != Dates.NONE and (first == Dates.NONE or day < first):
			first = day
	if first != Dates.NONE and first < end and not setups.is_empty():
		var day := maxi(start, period_at(setups, first).start)
		result.allowance_from = day
		while day < end:
			var period := period_at(setups, day)
			var share: float = float(period.cents) / (period.end - period.start)
			for index in range(day, mini(period.end, end)):
				plan[index - start] += share
				result.everyday[0] += share
				if index < now:
					result.everyday[1] += share
			day = period.end

	var paid := {}
	for purchase in purchases:
		var day := Dates.parse(purchase.date)
		if purchase.charge.begins_with("bill:"):
			var key: String = purchase.charge.substr(5) + "|" + purchase.due
			paid[key] = int(paid.get(key, 0)) + int(purchase.cents)
		if day < start or day >= end:
			continue
		real[day - start] += purchase.cents
		if purchase.charge == "allowance":
			result.everyday[2] += int(purchase.cents)
		else:
			result.outside[2] += int(purchase.cents)
			result.areas.get_or_add(purchase.area, [0, 0])[1] += int(purchase.cents)
			result.payments.append(purchase)
	for bill in bills:
		for day in bill_days(bill, start, end):
			var spent: int = paid.get(bill.id + "|" + Dates.text(day), 0)
			result.due.append({"bill": bill, "day": day, "spent": spent, "open": spent == 0})
			plan[day - start] += bill.cents
			result.outside[0] += bill.cents
			result.areas.get_or_add(bill.area, [0, 0])[0] += bill.cents
			if day < now:
				result.outside[1] += bill.cents
	result.due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.day < b.day)
	result.payments.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [a.date, a.minute, a.id] > [b.date, b.minute, b.id])

	# Running totals in dollars for the chart, one point per day.
	var x := PackedFloat64Array([Dates.to_x(start)])
	var planned := PackedFloat64Array([0.0])
	var real_x := PackedFloat64Array([Dates.to_x(start)])
	var spent_so_far := PackedFloat64Array([0.0])
	for index in length:
		x.append(Dates.to_x(start + index + 1))
		planned.append(planned[-1] + plan[index] / 100.0)
		if start + index < now:
			real_x.append(x[-1])
			spent_so_far.append(spent_so_far[-1] + real[index] / 100.0)
	result.merge({"x": x, "plan": planned, "real_x": real_x, "real": spent_so_far})
	return result
