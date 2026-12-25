extends ScrollContainer
## Everything the forecast is based on, as cards that open forms.

var _all_entries := false


func title() -> String:
	return "Plan"


func _ready() -> void:
	%Columns.vertical = App.phone
	App.book_changed.connect(func(kinds: Array) -> void:
		if kinds.any(func(kind: String) -> bool: return kind != "purchase"):
			refresh())
	refresh()


func refresh() -> void:
	Ui.clear(%First)
	Ui.clear(%Second)
	if App.book.sees_savings():
		_checkpoints(%First)
		_goal(%First)
	_jobs(%First)
	if App.book.sees_savings():
		_destinations(%Second)
		_expenses(%Second)
	_bills(%Second)
	_trips(%Second)
	if App.book.sees_savings():
		_plans(%First)
		_assumptions(%Second)


func _card(parent: Control, heading: String, hint := "") -> VBoxContainer:
	var panel := PanelContainer.new()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	column.add_child(Ui.label(heading, 17))
	if hint != "":
		column.add_child(Ui.label(hint, 13, Palette.faint, true))
	parent.add_child(panel)
	return column


func _buttons(column: VBoxContainer, entries: Array) -> void:
	var line := HFlowContainer.new()
	for entry: Array in entries:
		line.add_child(Ui.button(entry[0], entry[1], 36.0))
	column.add_child(line)


func _saver(kind: String, id: String) -> Callable:
	return func(fields: Dictionary) -> String: return App.book.put(kind, id, fields)


func _remover(kind: String, id: String) -> Callable:
	if not App.book.has(kind, id) or not App.book.may_write(kind, id):
		return Callable()
	return func() -> void: App.report(App.book.remove(kind, id), "Deleted")


func _fresh(kind: String, values := {}) -> Dictionary:
	var record := Schema.defaults(kind)
	record.merge(values, true)
	record["id"] = Book.new_id()
	return record


func _date_or(text: String, fallback: String) -> String:
	return Dates.month_text(Dates.parse(text)) if text != "" else fallback


func _destination_options() -> Array:
	return App.book.list("destination", "order").map(func(record: Dictionary) -> Array: return [record.id, record.name])


func _person_options(first := []) -> Array:
	return first + App.book.list("person", "name").map(func(record: Dictionary) -> Array: return [record.id, record.name])


# ---------------------------------------------------------------- balances and deposits

func _ledger() -> Dictionary:
	return Reality.ledger(App.book.list("checkpoint", "date"), App.book.list("deposit", "date"), App.book.list("destination", "order"))


## One block per destination with its two actions, and the latest entries below.
func _checkpoints(parent: Control) -> void:
	var books := _ledger()
	var column := _card(parent, "Real balances", "Log money when you add it, and report a balance whenever you look it up. Both work on their own.")
	var today := Dates.today()
	var sum := 0
	for destination in App.book.list("destination", "order"):
		var reports: Array = books.reports[destination.id]
		var money: Array = books.money[destination.id]
		var last_day := today
		for entry: Dictionary in reports + money:
			last_day = maxi(last_day, entry.day)
		var cents: Variant = Reality.balance_on(books, destination.id, last_day)
		var note := "no balance reported yet"
		if cents != null:
			sum += cents
			note = "reported " + Dates.text(reports[-1].day)
			var since: int = cents - reports[-1].cents
			if since != 0:
				note += ", %s %s since" % [Money.full(absi(since)), "added" if since > 0 else "taken out"]
		var head := HBoxContainer.new()
		var dot := ColorRect.new()
		dot.color = Color(destination.color)
		dot.custom_minimum_size = Vector2(6, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(dot)
		var name_label := Ui.label(destination.name, 15)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		head.add_child(Ui.label(Money.full(cents) if cents != null else "-", 15))
		column.add_child(head)
		var line := HFlowContainer.new()
		if App.book.may_write("deposit", ""):
			var add := Ui.button("Add money", func() -> void: _edit_deposit(_fresh("deposit", {"dest": destination.id, "date": Dates.text(Dates.today())})), 34.0)
			add.tooltip_text = "Add money to " + destination.name
			line.add_child(add)
			var report := Ui.button("Report balance", func() -> void: _edit_report({}, destination.id), 34.0)
			report.tooltip_text = "Report the balance of " + destination.name
			line.add_child(report)
		line.add_child(Ui.label(note, 13, Palette.faint))
		column.add_child(line)
	column.add_child(HSeparator.new())
	column.add_child(Ui.row("Total", Money.full(sum), Palette.ink, 16))
	_entries(column)


## The newest reports and deposits; press one to correct or delete it.
func _entries(column: VBoxContainer) -> void:
	var names := {}
	for destination in App.book.list("destination"):
		names[destination.id] = destination
	var entries := []
	for deposit in App.book.list("deposit"):
		if names.has(deposit.dest):
			var text: String = ("Added to " if deposit.cents >= 0 else "Taken out of ") + names[deposit.dest].name
			entries.append([deposit.date, 1, text, absi(deposit.cents), deposit.note, func() -> void: _edit_deposit(deposit), deposit.dest])
	for checkpoint in App.book.list("checkpoint"):
		for id: String in checkpoint.balances:
			if names.has(id):
				entries.append([checkpoint.date, 0, "%s balance" % names[id].name, int(checkpoint.balances[id]), "", func() -> void: _edit_report(checkpoint, id), id])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return [a[0], a[1], a[2]] > [b[0], b[1], b[2]])
	if entries.is_empty():
		return
	column.add_child(Ui.label("Latest entries", 13, Palette.faint))
	for entry: Array in entries.slice(0, 40 if _all_entries else 6):
		column.add_child(Ui.entry("%s  %s" % [entry[0], entry[2]], Money.full(entry[3]), entry[4], entry[5], Color(names[entry[6]].color)))
	if entries.size() > 6 and not _all_entries:
		_buttons(column, [["Show older", func() -> void:
			_all_entries = true
			refresh.call_deferred()]])


func _edit_deposit(deposit: Dictionary) -> void:
	var destination := App.book.fetch("destination", deposit.dest)
	var values := deposit.duplicate(true)
	values["out"] = deposit.cents < 0
	values.cents = absi(deposit.cents)
	var logged: bool = not _ledger().money.get(deposit.dest, []).is_empty()
	# Accounts that are filled from the paycheck, such as a 401k, usually keep doing that.
	values["planned_too"] = destination.planned_too if logged else destination.open != "always"
	if not App.book.has("deposit", deposit.id):
		values.cents = null
		values["after_report"] = true
	Form.open("Add money to " + destination.name, values, [
		{"field": "cents", "label": "Amount", "type": "money"},
		{"field": "date", "label": "Date", "type": "date"},
		{"field": "after_report", "label": "Not yet part of the balance reported that day", "type": "bool",
			"when": func(v: Dictionary) -> bool: return _reported_on(deposit.dest, v.date)},
		{"field": "note", "label": "Note (optional)", "type": "text"},
		{"field": "out", "label": "I took this money out", "type": "bool"},
		{"field": "planned_too", "label": "Planned paycheck deposits also arrive by themselves", "type": "bool"},
		{"type": "note", "label": "Leave the last box empty if you log every deposit into %s yourself. Tick it if this is extra money on top of automatic deposits." % destination.name}],
		func(answer: Dictionary) -> String:
			if answer.cents <= 0:
				return "Enter an amount above zero."
			var changes := [{"k": "deposit", "r": deposit.id, "f": {"dest": deposit.dest, "cents": -answer.cents if answer.out else answer.cents, "date": answer.date, "note": answer.note,
				"after_report": answer.after_report and _reported_on(deposit.dest, answer.date)}}]
			if answer.planned_too != destination.planned_too:
				changes.append({"k": "destination", "r": destination.id, "f": {"planned_too": answer.planned_too}})
			return App.book.commit(changes), _remover("deposit", deposit.id))


func _reported_on(id: String, date: String) -> bool:
	return _ledger().reports.get(id, []).any(func(report: Dictionary) -> bool: return Dates.text(report.day) == date)


## Reports the balance of one destination. An existing checkpoint may hold several; only this one is changed.
func _edit_report(checkpoint: Dictionary, id: String) -> void:
	var fresh := checkpoint.is_empty()
	var destination := App.book.fetch("destination", id)
	var books := _ledger()
	var values := {"date": Dates.text(Dates.today()) if fresh else checkpoint.date, "cents": null if fresh else int(checkpoint.balances[id])}
	Form.open("Balance of " + destination.name, values, [
		{"field": "cents", "label": "Balance", "type": "money", "live_hint": func(v: Dictionary) -> String:
			var day := Dates.parse(v.date)
			var known: Variant = Reality.balance_on(books, id, day) if day != Dates.NONE else null
			return "" if known == null else "so far: %s" % Money.full(known)},
		{"field": "date", "label": "Date", "type": "date"},
		{"type": "note", "label": "Enter what the account shows now. Money you already logged for this day counts as included."}],
		func(answer: Dictionary) -> String: return App.book.commit(_report_changes(checkpoint, id, answer.date, answer.cents)),
		Callable() if fresh or not App.book.may_write("checkpoint", checkpoint.id) else func() -> void:
			App.report(App.book.commit(_without(checkpoint, id)), "Deleted"))


## The changes that remove one destination from a checkpoint.
func _without(checkpoint: Dictionary, id: String) -> Array:
	if checkpoint.balances.size() <= 1:
		return [{"k": "checkpoint", "r": checkpoint.id, "f": {}, "del": true}]
	var fields := {}
	for map in ["balances", "added", "since"]:
		fields[map] = checkpoint[map].duplicate(true)
		fields[map].erase(id)
	return [{"k": "checkpoint", "r": checkpoint.id, "f": fields}]


func _report_changes(checkpoint: Dictionary, id: String, date: String, cents: int) -> Array:
	var changes := []
	var target := Book.new_id()
	var fields := {"date": date, "balances": {}, "added": {}, "since": {}}
	if not checkpoint.is_empty():
		if checkpoint.date == date or checkpoint.balances.size() == 1:
			target = checkpoint.id
			for map in ["balances", "added", "since"]:
				fields[map] = checkpoint[map].duplicate(true)
		else:
			changes = _without(checkpoint, id)
	fields.balances[id] = cents
	fields.added.erase(id)
	fields.since.erase(id)
	# The deposits planned since the report before are written down, so changing a job later does not rewrite the past.
	var previous := Dates.NONE
	for other in App.book.list("checkpoint", "date"):
		if other.id != checkpoint.get("id", "") and other.balances.has(id):
			if other.date == date:
				# A second report for the same day replaces the first one.
				changes.append_array(_without(other, id))
			elif other.date < date:
				previous = Dates.parse(other.date)
	if previous != Dates.NONE:
		fields.added[id] = roundi(Reality.planned_deposits(App.book.list("job"), id, previous, Dates.parse(date)) * 100.0)
		fields.since[id] = Dates.text(previous)
	changes.append({"k": "checkpoint", "r": target, "f": fields})
	# A balance that was just looked up includes everything logged for that day so far.
	if checkpoint.is_empty():
		for deposit in App.book.list("deposit"):
			if deposit.dest == id and deposit.date == date and deposit.after_report:
				changes.append({"k": "deposit", "r": deposit.id, "f": {"date": date, "after_report": false}})
	return changes


# ---------------------------------------------------------------- goal

func _goal(parent: Control) -> void:
	var goal := App.book.fetch("goal")
	var amount := PlanInput.goal_amount(goal)
	var column := _card(parent, "Goal")
	var prices := " in %s money" % _date_or(goal.prices_of, "today's")
	column.add_child(Ui.row("Amount", Money.full_dollars(amount) + prices))
	column.add_child(Ui.row("Supports", "%s a year at %s" % [Money.full_dollars(amount * goal.rate), Ui.percent(goal.rate, 2)]))
	var inflation: float = App.book.fetch("settings").inflation
	var today := amount * pow(1.0 + inflation, Dates.years_between(Dates.parse(goal.prices_of), Dates.today())) if goal.prices_of != "" else amount
	column.add_child(Ui.row("In today's money", Money.full_dollars(today)))
	column.add_child(Ui.row("Target date", _date_or(goal.target_date, "none")))
	if App.book.may_write("goal", "goal"):
		_buttons(column, [["Edit goal", _edit_goal]])


func _edit_goal() -> void:
	var goal := App.book.fetch("goal")
	goal["income"] = goal.cents if goal.mode == "income" else roundi(goal.cents * goal.rate)
	goal["amount"] = goal.cents if goal.mode == "amount" else roundi(goal.cents / goal.rate)
	var by_amount := func(v: Dictionary) -> bool: return v.mode == "amount"
	Form.open("Goal", goal, [
		{"field": "mode", "label": "I know", "type": "choice", "options": [["amount", "the amount I need"], ["income", "the yearly income I want"]]},
		{"field": "amount", "label": "Amount", "type": "money", "when": by_amount},
		{"field": "income", "label": "Yearly passive income", "type": "money", "when": func(v: Dictionary) -> bool: return v.mode == "income"},
		{"field": "prices_of", "label": "In prices of", "type": "date"},
		{"field": "rate", "label": "Safe withdrawal rate", "type": "percent"},
		{"field": "target_date", "label": "Target date (optional)", "type": "date", "optional": true}],
		func(fields: Dictionary) -> String:
			fields["cents"] = fields.amount if fields.mode == "amount" else fields.income
			fields.erase("amount")
			fields.erase("income")
			return App.book.put("goal", "goal", fields))


# ---------------------------------------------------------------- jobs

func _jobs(parent: Control) -> void:
	var column := _card(parent, "Work", "Time without a job is a break. Dates can also be dragged on the forecast." if App.book.sees_savings() else "")
	var people := {}
	for person in App.book.list("person"):
		people[person.id] = person.name
	for job in App.book.list("job", "start"):
		var span := "%s to %s" % [_date_or(job.start, "now"), _date_or(job.end, "no end")]
		column.add_child(Ui.entry("%s: %s" % [people.get(job.person, "?"), job.name], span, "", func() -> void: _edit_job(job)))
	var entries := [["Add job", func() -> void:
		var own := App.book.people_of(App.book.meta.member_id)
		_edit_job(_fresh("job", {"name": "New job", "method": "salary", "start": Dates.text(Dates.today()), "prices_of": Dates.text(Dates.today()),
			"person": own[0] if not own.is_empty() else (App.book.list("person")[0].id if not App.book.list("person").is_empty() else "")}))]]
	if App.book.may_write("breaks", "breaks") and App.book.sees_savings():
		entries.append(["People", _edit_people])
		entries.append(["During breaks", _edit_breaks])
	_buttons(column, entries)


func _edit_job(job: Dictionary) -> void:
	if App.book.has("job", job.id) and not App.book.may_write("job", job.id):
		App.notice.emit("You cannot change this job.", true)
		return
	var entered := func(v: Dictionary) -> bool: return v.method == "entered"
	var salary := func(v: Dictionary) -> bool: return v.method == "salary"
	var fields := [
		{"field": "name", "label": "Name", "type": "text", "required": true},
		{"field": "person", "label": "Whose", "type": "choice", "options": _person_options()},
		{"field": "start", "label": "Starts (empty = already running)", "type": "date", "optional": true},
		{"field": "end", "label": "Ends, for example a layoff (empty = never)", "type": "date", "optional": true},
		{"field": "severance", "label": "Severance paid at the end", "type": "money"},
		{"field": "method", "label": "Savings from this job", "type": "choice", "options": [["entered", "I enter the contributions"], ["salary", "Worked out from the salary"]]},
		{"field": "covers_all", "label": "This job also pays all household expenses", "type": "bool", "when": entered},
		{"field": "covers", "label": "Household expenses it pays per year", "type": "money", "when": func(v: Dictionary) -> bool: return v.method == "entered" and not v.covers_all}]
	for destination in App.book.list("destination", "order"):
		fields.append({"field": "contributions/" + destination.id, "label": destination.name, "type": "contribution", "when": entered})
	fields.append_array([
		{"field": "salary", "label": "Yearly salary before taxes", "type": "money", "when": salary},
		{"field": "prices_of", "label": "Salary in prices of", "type": "date", "optional": true, "when": salary},
		{"field": "raise", "label": "Yearly raise", "type": "percent", "when": salary},
		{"field": "tax", "label": "Taxes and deductions", "type": "percent", "when": salary},
		{"field": "plan_share", "label": "Share of salary into a retirement account", "type": "percent", "when": salary}])
	if not _destination_options().is_empty():
		fields.append({"field": "plan_dest", "label": "Which account", "type": "choice", "options": _destination_options(), "when": salary})
	Form.open("Job", job, fields, func(answer: Dictionary) -> String:
		if answer.start != "" and answer.end != "" and answer.end < answer.start:
			return "The job ends before it starts."
		return App.book.put("job", job.id, answer), _remover("job", job.id))


func _edit_people() -> void:
	var values := {}
	var fields := []
	var people := App.book.list("person", "name")
	people.append(_fresh("person"))
	for index in people.size():
		var person := people[index]
		values["name" + person.id] = person.name
		values["birth" + person.id] = person.birth_month
		var added := index == people.size() - 1
		fields.append({"field": "name" + person.id, "label": "Add a person" if added else "Name", "type": "text"})
		fields.append({"field": "birth" + person.id, "label": "Birth month, for accounts that open at an age (optional)", "type": "date", "optional": true, "hint": "1985-06-01"})
	Form.open("People", values, fields, func(answer: Dictionary) -> String:
		var changes := []
		for person in people:
			var name: String = answer["name" + person.id]
			if name != "" and (name != person.name or answer["birth" + person.id] != person.birth_month):
				changes.append({"k": "person", "r": person.id, "f": {"name": name, "birth_month": answer["birth" + person.id]}})
		return App.book.commit(changes))


func _edit_breaks() -> void:
	Form.open("During breaks", App.book.fetch("breaks"), [
		{"field": "mode", "label": "Expenses not paid by any income", "type": "choice", "options": [["savings", "come from savings"], ["covered", "are covered some other way"]]},
		{"field": "income", "label": "Other yearly income", "type": "money"},
		{"field": "income_from", "label": "Other income from (empty = always)", "type": "date", "optional": true},
		{"field": "income_to", "label": "Other income until (empty = always)", "type": "date", "optional": true}], _saver("breaks", "breaks"))


# ---------------------------------------------------------------- destinations

func _destinations(parent: Control) -> void:
	var column := _card(parent, "Saving destinations", "Spent in this order.")
	for destination in App.book.list("destination", "order"):
		var note := "%s a year, varies %s" % [Ui.percent(destination.mean), Ui.percent(destination.volatility)]
		var open := "open" if destination.open == "always" else ("from " + _date_or(destination.open_date, "?") if destination.open == "date" else "at age %s" % String.num(destination.open_age, 1))
		column.add_child(Ui.entry(destination.name, open, "" if App.phone else note, func() -> void: _edit_destination(destination), Color(destination.color)))
	if App.book.may_write("destination", ""):
		_buttons(column, [["Add destination", func() -> void: _edit_destination(_fresh("destination", {"order": App.book.list("destination").size() + 1}))],
			["Allocation", func() -> void: AllocationEditor.open()]])


func _edit_destination(destination: Dictionary) -> void:
	var colors := []
	for index in Palette.MEMBER_COLORS.size():
		colors.append([Palette.MEMBER_COLORS[index], ["Blue", "Orange", "Green", "Purple", "Pink", "Teal"][index]])
	Form.open("Saving destination", destination, [
		{"field": "name", "label": "Name", "type": "text", "required": true},
		{"field": "color", "label": "Color", "type": "choice", "options": colors},
		{"field": "person", "label": "Belongs to", "type": "choice", "options": _person_options([["", "Everyone"]])},
		{"field": "market", "label": "Moves with", "type": "choice", "options": [["stocks", "Stocks"], ["cash", "Cash and savings rates"]]},
		{"field": "mean", "label": "Average return per year", "type": "percent"},
		{"field": "volatility", "label": "Volatility per year", "type": "percent"},
		{"field": "open", "label": "Can be spent", "type": "choice", "options": [["always", "Any time"], ["date", "From a date"], ["age", "From an age"]]},
		{"field": "open_date", "label": "From", "type": "date", "when": func(v: Dictionary) -> bool: return v.open == "date"},
		{"field": "open_age", "label": "Age of the owner (needs a birth month)", "type": "num", "when": func(v: Dictionary) -> bool: return v.open == "age"},
		{"field": "order", "label": "Spending order (1 = first)", "type": "int"},
		{"field": "tax", "label": "Tax when taking money out", "type": "percent"},
		{"field": "share", "label": "Share of money left over from salaries", "type": "percent"}],
		_saver("destination", destination.id), _remover("destination", destination.id))


# ---------------------------------------------------------------- expenses, bills, trips

func _expenses(parent: Control) -> void:
	var expenses := App.book.fetch("expenses")
	var itemized := Budget.yearly_total(App.book.list("allowance", "from"), App.book.list("bill"), App.book.list("trip"))
	var column := _card(parent, "Yearly expenses")
	column.add_child(Ui.row("Used in the forecast", Money.full(expenses.cents) if expenses.mode == "total" else Money.full_dollars(itemized / 100.0)))
	column.add_child(Ui.row("Allowance, bills and yearly trips", Money.full_dollars(itemized / 100.0)))
	if expenses.mode == "total" and expenses.cents > itemized:
		column.add_child(Ui.row("Not itemized yet", Money.full_dollars((expenses.cents - itemized) / 100.0)))
	if App.book.may_write("expenses", "expenses"):
		_buttons(column, [["Edit", func() -> void:
			var total := func(v: Dictionary) -> bool: return v.mode == "total"
			Form.open("Yearly expenses", expenses, [
				{"field": "mode", "label": "The forecast uses", "type": "choice", "options": [["total", "One yearly total"], ["itemized", "Allowance, bills and trips"]]},
				{"field": "cents", "label": "Yearly total", "type": "money", "when": total},
				{"field": "prices_of", "label": "In prices of", "type": "date", "when": total}], _saver("expenses", "expenses"))]])


func _bills(parent: Control) -> void:
	var column := _card(parent, "Bills", "" if not App.book.list("bill").is_empty() else "Car registration, insurance and other regular bills. They stay out of the allowance.")
	for bill in App.book.list("bill", "next"):
		column.add_child(Ui.entry(bill.name, Money.full(bill.cents), "next " + bill.next, func() -> void: _edit_bill(bill)))
	if App.book.may_write("bill", ""):
		_buttons(column, [["Add bill", func() -> void: _edit_bill(_fresh("bill", {"next": Dates.text(Dates.today())}))]])


func _edit_bill(bill: Dictionary) -> void:
	if not App.book.may_write("bill", bill.id):
		return
	Form.open("Bill", bill, [
		{"field": "name", "label": "Name", "type": "text", "required": true},
		{"field": "cents", "label": "Amount each time", "type": "money"},
		{"field": "every", "label": "Every", "type": "int"},
		{"field": "unit", "label": "Unit", "type": "choice", "options": [["weeks", "weeks"], ["months", "months"], ["years", "years"]]},
		{"field": "next", "label": "Next due", "type": "date"},
		{"field": "until", "label": "Last date (optional)", "type": "date", "optional": true},
		{"field": "pause", "label": "Not needed while nobody works", "type": "bool"}], _saver("bill", bill.id), _remover("bill", bill.id))


func _trips(parent: Control) -> void:
	var column := _card(parent, "Trips", "" if not App.book.list("trip").is_empty() else "Each trip gets its own budget and burndown.")
	for trip in App.book.list("trip", "from"):
		column.add_child(Ui.entry(trip.name, Money.full(trip.cents), trip.from + (" yearly" if trip.yearly else ""), func() -> void: _edit_trip(trip)))
	if App.book.may_write("trip", ""):
		_buttons(column, [["Add trip", func() -> void:
			_edit_trip(_fresh("trip", {"from": Dates.text(Dates.today()), "to": Dates.text(Dates.today() + 7)}))]])


func _edit_trip(trip: Dictionary) -> void:
	if not App.book.may_write("trip", trip.id):
		return
	Form.open("Trip", trip, [
		{"field": "name", "label": "Name", "type": "text", "required": true},
		{"field": "cents", "label": "Budget", "type": "money"},
		{"field": "from", "label": "First day", "type": "date"},
		{"field": "to", "label": "Last day", "type": "date"},
		{"field": "yearly", "label": "Every year", "type": "bool"},
		{"field": "pause", "label": "Not taken while nobody works", "type": "bool"}],
		func(fields: Dictionary) -> String:
			if fields.to < fields.from:
				return "The trip ends before it starts."
			return App.book.put("trip", trip.id, fields), _remover("trip", trip.id))


# ---------------------------------------------------------------- saved plans and assumptions

func _plans(parent: Control) -> void:
	var column := _card(parent, "Original plan", "A frozen copy to compare yourself with. Later changes affect only the forecast.")
	var plans := App.book.list("saved_plan", "date")
	for index in range(plans.size() - 1, -1, -1):
		var plan := plans[index]
		column.add_child(Ui.entry(plan.name, "from " + str(plan.data.get("start", "?")), "used now" if index == plans.size() - 1 else "", func() -> void:
			Form.open("Saved plan", plan, [{"field": "name", "label": "Name", "type": "text", "required": true}], _saver("saved_plan", plan.id), _remover("saved_plan", plan.id))))
	if App.book.may_write("saved_plan", ""):
		_buttons(column, [["Make today's plan the new one", _save_plan]])


func _save_plan() -> void:
	var points := Reality.points(_ledger())
	if points.is_empty():
		App.notice.emit("Report your balances first.", true)
		return
	var data := PlanInput.freeze(PlanInput.collect(App.book), points[-1].day, points[-1].balances)
	App.report(App.book.put("saved_plan", Book.new_id(), {"name": "Plan of " + Dates.text(Dates.today()), "date": Dates.text(Dates.today()), "data": data}), "Plan saved")


func _assumptions(parent: Control) -> void:
	var settings := App.book.fetch("settings")
	var column := _card(parent, "Assumptions")
	column.add_child(Ui.row("Inflation", Ui.percent(settings.inflation)))
	column.add_child(Ui.row("Years shown", str(settings.years)))
	if App.book.may_write("settings", "settings"):
		_buttons(column, [["Edit", func() -> void:
			Form.open("Assumptions", settings, [
				{"field": "inflation", "label": "Inflation per year", "type": "percent"},
				{"field": "years", "label": "Years to simulate", "type": "int"},
				{"field": "loss_return", "label": "Average return used for simple loss estimates", "type": "percent"}], _saver("settings", "settings"))]])
