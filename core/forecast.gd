class_name Forecast
## Everything the Forecast and Purchase screens show, calculated on the worker thread.

const PREVIEW_PATHS := 1000
const KEEP := 4

static var _runs := {}
static var _order: Array = []


## Reads the book on the main thread; the result holds copies only.
static func prepare(book: Book) -> Dictionary:
	var books := Reality.ledger(book.list("checkpoint", "date"), book.list("deposit", "date"), book.list("destination", "order"))
	var points := Reality.points(books)
	var plans := book.list("saved_plan", "date")
	var request := {"source": PlanInput.collect(book), "points": points, "books": books, "plan": plans[-1].data if not plans.is_empty() else {}, "items": []}
	request["ready"] = not points.is_empty() and not request.source.destination.is_empty()
	return request


static func _run(input: Dictionary, paths: int) -> Simulator:
	var key := [hash(input), paths]
	if _runs.has(key):
		_order.erase(key)
		_order.append(key)
		return _runs[key]
	var result := Simulator.run(input, paths)
	_runs[key] = result
	_order.append(key)
	while _order.size() > KEEP:
		_runs.erase(_order.pop_front())
	return result


## "Leave savings alone": living expenses are never taken out, as if somebody else paid them.
static func leave_alone(source: Dictionary) -> Dictionary:
	var copy := source.duplicate()
	var breaks: Dictionary = source.breaks[0].duplicate(true)
	breaks.mode = "covered"
	copy.breaks = [breaks]
	return copy


static func today_input(request: Dictionary, items: Array) -> Dictionary:
	var last: Dictionary = request.points[-1]
	var options := {}
	if request.get("pace", "planned") != "planned":
		options = Reality.pace_options(request.books, request.source, request.pace == "repeat")
	options["items"] = items
	var source: Dictionary = leave_alone(request.source) if request.get("alone", false) else request.source
	return PlanInput.build(source, last.day, last.balances, options)


static func compute(request: Dictionary) -> Dictionary:
	if not request.ready:
		return {"ready": false}
	var chosen: Array = request.chosen
	var paths: int = request.paths
	var points: Array[Dictionary] = request.points
	var input := today_input(request, request.items)
	var repeat_past: bool = request.get("pace", "planned") == "repeat"
	var run := _run(input, Simulator.CHUNK if repeat_past else paths)
	var today := run.summarize(chosen)
	var result := {"ready": true, "today": today, "goal": input.goal, "goal_x": input.x, "preview": paths <= PREVIEW_PATHS, "repeat": repeat_past}
	result["goal_date"] = _date_at(input, Simulator.crossing(today.mid, input.goal))
	result["runs_out"] = run.ran_out_before(mini(input.first_open, input.months + 1))
	result["first_open"] = input.first_open
	var target := Dates.parse(request.source.goal[0].target_date)
	if target != Dates.NONE and target > input.start_day and target <= input.days[-1]:
		result["target"] = {"day": target, "chance": ChartView.value_at(input.x, today.chance, Dates.to_x(target))}
	var real_x := PackedFloat64Array()
	var real_y := PackedFloat64Array()
	for point in points:
		real_x.append(Dates.to_x(point.day))
		real_y.append(Reality.total(point.balances, chosen))
	result["real_x"] = real_x
	result["real_y"] = real_y
	if not request.plan.is_empty():
		_add_plan(result, request, chosen, paths)
	return result


static func _date_at(input: Dictionary, month: int) -> int:
	return input.days[month] if month >= 0 else Dates.NONE


static func _add_plan(result: Dictionary, request: Dictionary, chosen: Array, paths: int) -> void:
	var source := PlanInput.thaw(request.plan)
	if request.get("alone", false):
		source = leave_alone(source)
	var start := Dates.parse(request.plan.start)
	var input := PlanInput.build(source, start, request.plan.balances)
	var run := _run(input, paths)
	var curves := run.summarize(chosen)
	var points: Array[Dictionary] = request.points
	var ranks := []
	for index in points.size():
		var at: float = (Dates.to_x(points[index].day) - input.x[0]) * 12.0
		ranks.append(run.rank(chosen, at, result.real_y[index]) if at > 0.01 and at < input.months else -1.0)
	result["plan"] = curves
	result["plan_goal_date"] = _date_at(input, Simulator.crossing(curves.mid, input.goal))
	result["ranks"] = ranks
	if input.x[0] < result.goal_x[0]:
		var days: PackedInt32Array = input.days.duplicate()
		var x: PackedFloat64Array = input.x.duplicate()
		while x[-1] < result.today.x[-1]:
			days.append(Dates.add_months(start, days.size()))
			x.append(Dates.to_x(days[-1]))
		result["goal"] = PlanInput.goal_curve(request.source, days)
		result["goal_x"] = x
	var last: Dictionary = points[-1]
	var gap: float = result.real_y[-1] - ChartView.value_at(input.x, curves.mid, result.real_x[-1])
	var saving := 0.0
	for id: String in chosen:
		var saved := Reality.saved_since(request.books, request.source.job, id, start)
		saving += saved.dollars - Reality.planned_deposits(source.job, id, start, saved.day)
	result["gap"] = {"total": gap, "saving": saving, "market": gap - saving, "day": last.day}


## The purchase planner: the same markets with and without the purchase.
static func compute_purchase(request: Dictionary) -> Dictionary:
	if not request.ready:
		return {"ready": false}
	var input := today_input(request, request.items)
	var base := _run(input, request.paths)
	var with_item := _run(today_input(request, request.items + [request.item]), request.paths)
	var all := Array(input.ids)
	var chosen: Array = request.chosen
	var before := base.summarize(chosen)
	var after := with_item.summarize(chosen)
	var bridge := mini(input.first_open, input.months + 1)
	var result := {
		"ready": true, "x": input.x, "days": input.days, "loss": base.loss_against(with_item, all),
		"chosen_loss": base.loss_against(with_item, chosen), "without": before.median,
		"goal_before": _date_at(input, Simulator.crossing(before.mid, input.goal)),
		"goal_after": _date_at(input, Simulator.crossing(after.mid, input.goal)),
		"out_before": base.ran_out_before(bridge), "out_after": with_item.ran_out_before(bridge)}
	result["paid"] = paid_curves(request.item, input.days)
	return result


## Money handed over and loan interest paid by each date.
static func paid_curves(item: Dictionary, days: PackedInt32Array) -> Dictionary:
	var start := maxi(Dates.parse(item.date), days[0]) if Dates.parse(item.date) != Dates.NONE else days[0]
	var paid := PackedFloat64Array()
	var interest := PackedFloat64Array()
	paid.resize(days.size())
	interest.resize(days.size())
	var payment := PlanInput.monthly_payment(item)
	var total: float = 0.0 if item.get("skip_down", false) else (item.cents if item.months <= 0 else mini(item.down, item.cents)) / 100.0
	var charged := 0.0
	var debt: float = maxf(0.0, (item.cents - item.down) / 100.0) if item.months > 0 else 0.0
	var number := 0
	for index in days.size():
		while number < item.months and Dates.add_months(start, number + 1) <= days[index]:
			number += 1
			var part: float = debt * item.apr / 12.0
			debt -= payment - part
			if not item.get("skip_monthly", false):
				charged += part
				total += payment
		var running := 0.0
		if item.running > 0 and days[index] > start and not item.get("skip_monthly", false):
			running = item.running / 100.0 * floorf(Dates.years_between(start, days[index]) * 12.0 + 0.05)
		paid[index] = total + running if days[index] >= start else 0.0
		interest[index] = charged
	return {"paid": paid, "interest": interest, "debt_at": func(day: int) -> float: return _debt_at(item, start, day)}


static func _debt_at(item: Dictionary, start: int, day: int) -> float:
	var debt: float = maxf(0.0, (item.cents - item.down) / 100.0) if item.months > 0 else 0.0
	var payment := PlanInput.monthly_payment(item)
	for number in item.months:
		if Dates.add_months(start, number + 1) > day:
			break
		debt -= payment - debt * item.apr / 12.0
	return maxf(debt, 0.0)


## For people who may not see savings: the loss from the average return alone.
static func simple_loss(item: Dictionary, average: float, years: int) -> Dictionary:
	var start := Dates.today()
	var days := PackedInt32Array()
	var x := PackedFloat64Array()
	for month in years * 12 + 1:
		days.append(Dates.add_months(start, month))
		x.append(Dates.to_x(days[month]))
	var paid := paid_curves(item, days)
	var loss := PackedFloat64Array()
	var total := 0.0
	var before := 0.0
	for index in days.size():
		total = total * exp(average / 12.0 if index > 0 else 0.0) + paid.paid[index] - before
		before = paid.paid[index]
		loss.append(total)
	return {"ready": true, "x": x, "days": days, "loss": {"x": x, "low": loss, "median": loss, "high": loss, "mean": loss}, "paid": paid}


## One yearly amount left to grow, for the cost of an overspend.
static func grown(dollars: float, average: float, years: float) -> float:
	return dollars * exp(average * years)
