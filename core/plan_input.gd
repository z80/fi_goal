class_name PlanInput
## Turns records (goal, jobs, destinations, expenses, purchases) into plain monthly numbers for the simulator.

const KINDS := ["settings", "goal", "expenses", "breaks", "person", "job", "destination", "allowance", "bill", "trip"]
const NEVER := 1000000


## Copies everything a forecast depends on out of the book.
static func collect(book: Book) -> Dictionary:
	var source := {}
	for kind: String in KINDS:
		source[kind] = [book.fetch(kind)] if kind in Schema.SINGLE else book.list(kind)
	source.allowance = book.list("allowance", "from")
	source.destination = book.list("destination", "order")
	return source


## A saved plan keeps the same records inside one field; JSON turned its whole numbers into floats.
static func freeze(source: Dictionary, start: int, balances: Dictionary) -> Dictionary:
	return {"start": Dates.text(start), "balances": balances.duplicate(), "source": source.duplicate(true)}


static func thaw(data: Dictionary) -> Dictionary:
	var source := {}
	for kind: String in KINDS:
		var typed: Array[Dictionary] = []
		for record: Dictionary in data.source.get(kind, []):
			var fields := record.duplicate(true)
			var id: String = fields.id
			fields.erase("id")
			Schema.clean(kind, fields)
			fields.merge(Schema.defaults(kind))
			fields["id"] = id
			typed.append(fields)
		source[kind] = typed
	return source


## Balances are cents per destination id. Options: items, extra (dollars a month per destination while
## working), returns (yearly mean per destination) and still (no market movement).
static func build(source: Dictionary, start: int, balances: Dictionary, options := {}) -> Dictionary:
	var settings: Dictionary = source.settings[0]
	var months: int = settings.years * 12
	var destinations: Array = source.destination
	var count := destinations.size()
	var days := PackedInt32Array()
	var x := PackedFloat64Array()
	for month in months + 1:
		days.append(Dates.add_months(start, month))
		x.append(Dates.to_x(days[month]))
	var input := {
		"start_day": start, "months": months, "days": days, "x": x, "ids": PackedStringArray(),
		"start": PackedFloat64Array(), "mean": PackedFloat64Array(), "volatility": PackedFloat64Array(),
		"market": PackedInt32Array(), "open": PackedInt32Array(), "keep": PackedFloat64Array(),
		"inflow": PackedFloat64Array(), "need": PackedFloat64Array(), "pays": [], "markets": 2, "seed": settings.seed,
		"goal": goal_curve(source, days), "first_open": NEVER}
	input.inflow.resize(months * count)
	input.need.resize(months)
	var still: bool = options.get("still", false)
	for index in count:
		var destination: Dictionary = destinations[index]
		var open := _open_month(destination, source.person, days)
		input.ids.append(destination.id)
		input.start.append(int(balances.get(destination.id, 0)) / 100.0)
		input.mean.append(options.get("returns", {}).get(destination.id, destination.mean))
		input.volatility.append(0.0 if still else destination.volatility)
		input.market.append(0 if destination.market == "stocks" else 1)
		input.open.append(open)
		input.keep.append(1.0 - destination.tax)
		if open > 0:
			input.first_open = mini(input.first_open, open)
	_add_work(input, source, options.get("extra", {}))
	for item: Dictionary in options.get("items", []):
		_add_item(input, item)
	return input


static func goal_amount(goal: Dictionary) -> float:
	return goal.cents / 100.0 if goal.mode == "amount" else goal.cents / 100.0 / goal.rate


static func goal_curve(source: Dictionary, days: PackedInt32Array) -> PackedFloat64Array:
	var goal: Dictionary = source.goal[0]
	var amount := goal_amount(goal)
	var prices := _date_or(goal.prices_of, days[0])
	var result := PackedFloat64Array()
	for day in days:
		result.append(amount * pow(1.0 + source.settings[0].inflation, Dates.years_between(prices, day)))
	return result


static func _date_or(text: String, fallback: int) -> int:
	var day := Dates.parse(text)
	return fallback if day == Dates.NONE else day


static func _open_month(destination: Dictionary, people: Array, days: PackedInt32Array) -> int:
	if destination.open == "always":
		return 0
	var day := Dates.parse(destination.open_date)
	if destination.open == "age":
		for person: Dictionary in people:
			if person.id == destination.person and person.birth_month != "":
				day = Dates.add_months(Dates.parse(person.birth_month), roundi(destination.open_age * 12.0))
	if day == Dates.NONE:
		return 0
	for month in days.size():
		if days[month] >= day:
			return month
	return NEVER


## Share of the span [from, to) in which the job is active.
static func _active(job: Dictionary, from: int, to: int) -> float:
	var start := _date_or(job.start, -NEVER)
	var end := _date_or(job.end, NEVER)
	return maxf(0.0, mini(end, to) - maxi(start, from)) / (to - from)


static func _bonus_day(from: int, to: int, month: int) -> int:
	var year := Dates.parts(from).x
	for candidate in [year, year + 1]:
		var day := Dates.from_parts(candidate, month, 15)
		if day > from and day <= to:
			return day
	return Dates.NONE


static func _add_work(input: Dictionary, source: Dictionary, extra: Dictionary) -> void:
	var settings: Dictionary = source.settings[0]
	var expenses: Dictionary = source.expenses[0]
	var breaks: Dictionary = source.breaks[0]
	var months: int = input.months
	var days: PackedInt32Array = input.days
	var count: int = input.ids.size()
	var shares := PackedFloat64Array()
	var share_sum := 0.0
	for destination: Dictionary in source.destination:
		shares.append(destination.share)
		share_sum += destination.share
	var paused := Budget.yearly_total(source.allowance, source.bill, source.trip, true)
	for month in months:
		var from := days[month]
		var to := days[month + 1]
		var working := 0.0
		var covered := 0.0
		var cover_all := 0.0
		var pool := 0.0
		for job: Dictionary in source.job:
			var active := _active(job, from, to)
			var end := Dates.parse(job.end)
			if job.severance > 0 and end > from and end <= to and count > 0:
				input.inflow[month * count] += job.severance / 100.0
			if active <= 0.0:
				continue
			working = minf(1.0, working + active)
			if job.method == "salary":
				var years := Dates.years_between(_date_or(job.prices_of, from), to)
				var raised := maxf(0.0, Dates.years_between(maxi(_date_or(job.start, from), input.start_day), to))
				var salary: float = job.salary / 100.0 / 12.0 * active * pow(1.0 + settings.inflation, minf(years, 0.0) if job["raise"] != 0.0 else 0.0)
				salary *= pow(1.0 + job["raise"], floorf(raised))
				var saved: float = salary * job.plan_share
				var target: int = input.ids.find(job.plan_dest)
				if target >= 0:
					input.inflow[month * count + target] += saved
				else:
					saved = 0.0
				pool += (salary - saved) * (1.0 - job.tax)
				continue
			if job.covers_all:
				cover_all = minf(1.0, cover_all + active)
			else:
				covered += job.covers / 100.0 / 12.0 * active
			for index in count:
				var rule: Dictionary = job.contributions.get(input.ids[index], {})
				if rule.is_empty():
					continue
				var amount: float = (rule.get("paycheck", 0) * 26.0 / 12.0 + rule.get("monthly", 0)) / 100.0 * active
				var bonus_day := _bonus_day(from, to, clampi(int(rule.get("bonus_month", 7)), 1, 12))
				if rule.get("bonus", 0) != 0 and bonus_day != Dates.NONE and _active(job, bonus_day, bonus_day + 1) > 0.0:
					amount += rule.bonus / 100.0
				input.inflow[month * count + index] += amount
		for index in count:
			input.inflow[month * count + index] += extra.get(input.ids[index], 0.0) * working
		if breaks.income > 0:
			var span := {"start": breaks.income_from, "end": breaks.income_to}
			pool += breaks.income / 100.0 * _active(span, from, to)
		var spending := 0.0
		var prices := _date_or(expenses.prices_of, days[0])
		if expenses.mode == "total":
			spending = expenses.cents / 100.0 / 12.0
			if working <= 0.0:
				spending -= paused / 100.0 / 12.0
		else:
			spending = Budget.yearly_allowance(source.allowance[-1]) / 1200.0 if not source.allowance.is_empty() else 0.0
			for bill: Dictionary in source.bill:
				if not (bill.pause and working <= 0.0):
					spending += Budget.bill_days(bill, from, to).size() * bill.cents / 100.0
			for trip: Dictionary in source.trip:
				if not (trip.pause and working <= 0.0):
					spending += Budget.trip_days(trip, from, to).size() * trip.cents / 100.0
			prices = days[0]
		spending = maxf(spending, 0.0) * pow(1.0 + settings.inflation, Dates.years_between(prices, to))
		var left := pool - maxf(0.0, spending * (1.0 - cover_all) - covered)
		if left >= 0.0:
			for index in count:
				var share := shares[index] / share_sum if share_sum > 0.0 else (1.0 if index == 0 else 0.0)
				input.inflow[month * count + index] += left * share
		elif breaks.mode == "savings":
			input.need[month] = -left


static func monthly_payment(item: Dictionary) -> float:
	var debt := maxf(0.0, (item.cents - item.down) / 100.0)
	if item.months <= 0 or debt <= 0.0:
		return 0.0
	var rate: float = item.apr / 12.0
	return debt / item.months if rate <= 0.0 else debt * rate / (1.0 - pow(1.0 + rate, -item.months))


## A purchase takes money from its destination first and from the others when that is empty.
## The options "skip_down" and "skip_monthly" leave out one part.
static func _add_item(input: Dictionary, item: Dictionary) -> void:
	var months: int = input.months
	var days: PackedInt32Array = input.days
	var day := _date_or(item.date, days[0])
	if item.status == "idea":
		day = maxi(day, days[0])
	var amounts := PackedFloat64Array()
	amounts.resize(months + 1)
	var down: float = item.cents / 100.0 if item.months <= 0 else minf(item.down, item.cents) / 100.0
	if not item.get("skip_down", false):
		_put_at(amounts, days, day, down, item.status == "idea")
	if not item.get("skip_monthly", false):
		var payment := monthly_payment(item)
		for index in item.months:
			_put_at(amounts, days, Dates.add_months(day, index + 1), payment, false)
		if item.running > 0:
			for index in months:
				_put_at(amounts, days, Dates.add_months(day, index + 1), item.running / 100.0, false)
	input.pays.append({"dest": input.ids.find(item.dest), "amounts": amounts})


static func _put_at(amounts: PackedFloat64Array, days: PackedInt32Array, day: int, amount: float, at_start: bool) -> void:
	if day < days[0] or (day == days[0] and not at_start) or day > days[-1]:
		return
	if day == days[0]:
		amounts[0] += amount
		return
	amounts[days.bsearch(day)] += amount
