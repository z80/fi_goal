class_name Reality
## Compares checkpoints with the plan: what was really saved, what the market did, and the pace so far.

## How unsure we are of the planned return, in points per year.
const PRIOR := 0.02


## Everything known about the real accounts: reported balances and logged deposits, by destination.
## A report is {"day", "cents", "added" (planned deposits written down with it, or -1)}.
## Money is {"day", "cents", "after"}; "after" means it is not part of a balance reported on the same day.
static func ledger(checkpoints: Array[Dictionary], deposits: Array[Dictionary], destinations: Array[Dictionary]) -> Dictionary:
	var result := {"reports": {}, "money": {}, "planned_too": {}, "days": []}
	for destination in destinations:
		result.reports[destination.id] = []
		result.money[destination.id] = []
		result.planned_too[destination.id] = destination.planned_too
	for checkpoint in checkpoints:
		var day := Dates.parse(checkpoint.date)
		for id: String in checkpoint.balances:
			if day == Dates.NONE or not result.reports.has(id):
				continue
			var reports: Array = result.reports[id]
			var added := -1
			if checkpoint.added.has(id):
				# The written-down amount counts only while the report before is still the same one.
				var since: String = checkpoint.since.get(id, "")
				if since == "" or (not reports.is_empty() and Dates.text(reports[-1].day) == since):
					added = int(checkpoint.added[id])
			if not reports.is_empty() and reports[-1].day == day:
				reports.pop_back()
			reports.append({"day": day, "cents": int(checkpoint.balances[id]), "added": added})
			if not day in result.days:
				result.days.append(day)
	for deposit in deposits:
		var day := Dates.parse(deposit.date)
		if day != Dates.NONE and result.money.has(deposit.dest):
			result.money[deposit.dest].append({"day": day, "cents": deposit.cents, "after": deposit.get("after_report", false)})
	result.days.sort()
	return result


static func is_after(entry: Dictionary, report_day: int) -> bool:
	return entry.day > report_day or (entry.day == report_day and entry.after)


## What is in one account on a day: the last reported balance plus the money added after it, in cents.
## Returns null before the first report.
static func balance_on(books: Dictionary, destination: String, day: int) -> Variant:
	var report := {}
	for candidate: Dictionary in books.reports.get(destination, []):
		if candidate.day <= day:
			report = candidate
	if report.is_empty():
		return null
	var cents: int = report.cents
	for entry: Dictionary in books.money[destination]:
		if is_after(entry, report.day) and entry.day <= day:
			cents += entry.cents
	return cents


## The real balances over time: one point per day with a report, and one for money added after the last report.
static func points(books: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var days: Array = books.days.duplicate()
	if days.is_empty():
		return result
	var last: int = days[-1]
	for destination: String in books.money:
		for entry: Dictionary in books.money[destination]:
			if balance_on(books, destination, entry.day) != null:
				last = maxi(last, entry.day)
	if last > days[-1]:
		days.append(last)
	for day: int in days:
		var balances := {}
		for destination: String in books.reports:
			var cents: Variant = balance_on(books, destination, day)
			if cents != null:
				balances[destination] = cents
		result.append({"day": day, "balances": balances})
	return result


static func total(balances: Dictionary, chosen: Array) -> float:
	var sum := 0
	for id: String in chosen:
		sum += int(balances.get(id, 0))
	return sum / 100.0


## Planned deposits in dollars into one destination after the first day, up to and including the last.
static func planned_deposits(jobs: Array, destination: String, from: int, to: int) -> float:
	var sum := 0.0
	for job: Dictionary in jobs:
		var rule: Dictionary = job.contributions.get(destination, {})
		if job.method != "entered" or rule.is_empty() or to <= from:
			continue
		var years := PlanInput._active(job, from, to) * Dates.years_between(from, to)
		sum += (rule.get("paycheck", 0) * 26.0 + rule.get("monthly", 0) * 12.0) / 100.0 * years
		for year in range(Dates.parts(from).x, Dates.parts(to).x + 1):
			var day := Dates.from_parts(year, clampi(int(rule.get("bonus_month", 7)), 1, 12), 15)
			if day > from and day <= to and PlanInput._active(job, day, day + 1) > 0.0:
				sum += rule.get("bonus", 0) / 100.0
	return sum


## Money that went into one account after one report and up to the next, as [day, dollars] entries.
##
## Without logged deposits the planned ones are assumed. From the first span with a logged deposit on,
## only logged money counts, unless the planned deposits keep arriving by themselves ("planned_too").
static func flows(books: Dictionary, jobs: Array, destination: String, index: int) -> Array:
	var reports: Array = books.reports[destination]
	var from: int = reports[index - 1].day
	var to: int = reports[index].day
	var result := []
	var logging := false
	for entry: Dictionary in books.money[destination]:
		logging = logging or not is_after(entry, to)
		if is_after(entry, from) and not is_after(entry, to):
			result.append([entry.day, entry.cents / 100.0])
	if not logging or books.planned_too[destination]:
		var planned: float = reports[index].added / 100.0 if reports[index].added != -1 else planned_deposits(jobs, destination, from, to)
		# Planned deposits are spread evenly between the two reports.
		for step in 12:
			result.append([from + (to - from) * (step + 0.5) / 12.0, planned / 12.0])
	return result


static func flow_sum(entries: Array) -> float:
	var sum := 0.0
	for entry: Array in entries:
		sum += entry[1]
	return sum


## Money saved into one account after a day, up to the last thing known about it.
## Returns the dollars and the last known day.
static func saved_since(books: Dictionary, jobs: Array, destination: String, start: int) -> Dictionary:
	var reports: Array = books.reports.get(destination, [])
	var result := {"dollars": 0.0, "day": start}
	for index in range(1, reports.size()):
		if reports[index].day > start:
			result.dollars += flow_sum(flows(books, jobs, destination, index).filter(func(entry: Array) -> bool: return entry[0] > start))
			result.day = reports[index].day
	if reports.is_empty():
		return result
	for entry: Dictionary in books.money[destination]:
		if is_after(entry, reports[-1].day) and entry.day > start:
			result.dollars += entry.cents / 100.0
			result.day = maxi(result.day, entry.day)
	return result


## Real and planned deposits, and the yearly return that explains the rest, for one destination.
static func observe(books: Dictionary, jobs: Array, destination: String) -> Dictionary:
	var result := {"years": 0.0, "real": 0.0, "planned": 0.0, "rate": 0.0}
	var reports: Array = books.reports.get(destination, [])
	if reports.size() < 2 or reports[-1].day - reports[0].day < 30:
		return result
	var last: int = reports[-1].day
	result.years = Dates.years_between(reports[0].day, last)
	result.planned = planned_deposits(jobs, destination, reports[0].day, last)
	var entries := []
	for index in range(1, reports.size()):
		entries.append_array(flows(books, jobs, destination, index))
	result.real = flow_sum(entries)
	var low := -3.0
	var high := 3.0
	for step in 60:
		var rate := (low + high) / 2.0
		var value: float = reports[0].cents / 100.0 * exp(rate * result.years)
		for entry: Array in entries:
			value += entry[1] * exp(rate * (last - entry[0]) / 365.25)
		if value < reports[-1].cents / 100.0:
			low = rate
		else:
			high = rate
	result.rate = (low + high) / 2.0
	return result


static func weight(years: float, volatility: float) -> float:
	return years * PRIOR * PRIOR / maxf(years * PRIOR * PRIOR + volatility * volatility, 1e-9)


## Options for PlanInput.build that follow the real pace, or simply repeat the past.
static func pace_options(books: Dictionary, source: Dictionary, repeat_past: bool) -> Dictionary:
	var extra := {}
	var returns := {}
	for destination: Dictionary in source.destination:
		var seen := observe(books, source.job, destination.id)
		if seen.years <= 0.0:
			continue
		extra[destination.id] = (seen.real - seen.planned) / seen.years / 12.0
		var share := 1.0 if repeat_past else weight(seen.years, maxf(destination.volatility, 0.02))
		returns[destination.id] = lerpf(destination.mean, seen.rate, share)
	return {"extra": extra, "returns": returns, "still": repeat_past}
