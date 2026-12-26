extends BoxContainer
## Large payments outside the allowance, and what a whole year was planned to cost and really costs.

const AREAS := {"insurance": "Insurance", "tax": "Taxes", "home": "Home", "car": "Car", "medical": "Medical", "travel": "Travel", "other": "Other"}

static var year := 0

var view := {}


func title() -> String:
	return "Spending"


static func area_options() -> Array:
	return AREAS.keys().map(func(area: String) -> Array: return [area, AREAS[area]])


func _ready() -> void:
	vertical = App.phone
	if year == 0:
		year = Dates.parts(Dates.today()).x
	if App.phone:
		%Table.reparent(%Lists)
		%Side.size_flags_stretch_ratio = 1.3
	else:
		%Side.custom_minimum_size.x = 380
	%Back.pressed.connect(func() -> void: _go(-1))
	%Next.pressed.connect(func() -> void: _go(1))
	%Log.pressed.connect(func() -> void: open_payment({}, {}))
	%Chart.readout = _readout
	Help.on(%Amount, "spending:year")
	Help.on(%Logged, "spending:year")
	Help.on(%Hint, "spending:plan")
	Help.on(%Log, "spending:log")
	App.book_changed.connect(func(_kinds: Array) -> void: refresh())
	refresh()


func _go(direction: int) -> void:
	year += direction
	refresh()


func refresh() -> void:
	view = Budget.year_view(App.book.list("allowance", "from"), App.book.list("bill"), App.book.list("purchase"), year, Dates.today())
	%Year.text = str(year)
	Ui.style(%Year, 17, Palette.ink)
	%Log.visible = App.book.may_write("purchase", "")
	_fill_head()
	_fill_chart()
	_fill_table()
	_fill_lists()


static func _dollars(cents: float) -> String:
	return Money.full_dollars(cents / 100.0)


func _fill_head() -> void:
	var real: int = view.everyday[2] + view.outside[2]
	var planned: float = view.everyday[1] + view.outside[1]
	var over := real > planned
	%Amount.text = _dollars(real)
	Ui.style(%Amount, 32 if App.phone else 40, Palette.forecast if over else Palette.good)
	Ui.style(%Logged, 14, Palette.faint)
	Ui.style(%Hint, 14, Palette.faint)
	%Logged.text = "logged so far" if view.now < view.end else "logged"
	if planned <= 0.0 and real == 0:
		%Hint.text = "Nothing planned or logged for %d yet." % year
	else:
		%Hint.text = "%s %s than planned%s." % [_dollars(absf(planned - real)), "more" if over else "less", " up to today" if view.now < view.end else ""]


func _fill_chart() -> void:
	%Chart.visible = view.plan[-1] > 0.0 or view.real[-1] > 0.0
	%Chart.series.assign([
		{"id": "plan", "kind": "line", "color": Palette.plan, "x": view.x, "y": view.plan, "dash": 5.0},
		{"id": "real", "kind": "line", "color": Palette.ink, "x": view.real_x, "y": view.real, "width": 2.5}])
	%Chart.min_span = 0.08
	%Chart.set_time_range(view.x[0], view.x[-1])


func _readout(x: float) -> Array:
	var lines := [[Palette.ink, Dates.short_text(Dates.from_x(x))]]
	var real := ChartView.value_at(view.real_x, view.real, x)
	if not is_nan(real):
		lines.append([Palette.ink, "Logged  " + Money.full_dollars(real)])
	lines.append([Palette.plan, "Planned  " + Money.full_dollars(ChartView.value_at(view.x, view.plan, x))])
	return lines


func _fill_table() -> void:
	Ui.clear(%Table)
	%Table.add_child(Ui.row("", "logged of planned%s" % (" up to today" if view.now < view.end else ""), Palette.faint, 12))
	var everyday := Ui.row("Everyday, from the allowance", "%s of %s" % [_dollars(view.everyday[2]), _dollars(view.everyday[1])], Palette.ink)
	%Table.add_child(Help.on(everyday, "spending:everyday"))
	%Table.add_child(Ui.row("Large payments", "%s of %s" % [_dollars(view.outside[2]), _dollars(view.outside[1])], Palette.ink))
	for area: String in AREAS:
		if view.areas.has(area) and view.areas[area][1] > 0:
			%Table.add_child(Ui.row("    " + AREAS[area], _dollars(view.areas[area][1])))
	%Table.add_child(Help.on(Ui.row("Planned for the whole year", _dollars(view.everyday[0] + view.outside[0])), "spending:projected"))
	if view.allowance_from != Dates.NONE and view.allowance_from > view.start:
		%Table.add_child(Ui.label("Everyday money is planned from %s on, when you began logging." % Dates.text(view.allowance_from), 12, Palette.faint, true))
	if App.book.sees_savings():
		var expenses := App.book.fetch("expenses")
		if expenses.mode == "total":
			%Table.add_child(Help.on(Ui.row("Yearly expenses in the forecast", Money.full(expenses.cents)), "spending:forecast"))


# ---------------------------------------------------------------- lists

func _fill_lists() -> void:
	for node in %Lists.get_children():
		if node != %Table:
			%Lists.remove_child(node)
			node.queue_free()
	var yearly := 0.0
	for bill in App.book.list("bill"):
		yearly += Budget.yearly_bill(bill)
	%Lists.add_child(Help.on(Ui.label("Planned for %d" % year, 16), "spending:due"))
	if view.due.is_empty():
		%Lists.add_child(Ui.label("Nothing planned. Add insurance, taxes or trips on the Plan tab under \"Planned expenses\".", 13, Palette.faint, true))
	elif yearly > 0.0:
		%Lists.add_child(Help.on(Ui.label("Set aside %s a week for what comes back regularly." % _dollars(yearly / Budget.YEAR_DAYS * 7.0), 13, Palette.faint, true), "spending:aside"))
	for row: Dictionary in view.due:
		%Lists.add_child(_due_row(row))
	%Lists.add_child(HSeparator.new())
	%Lists.add_child(Help.on(Ui.label("Paid in %d" % year, 16), "spending:payments"))
	if view.payments.is_empty():
		%Lists.add_child(Ui.label("No large payments logged yet.", 13, Palette.faint))
	for payment: Dictionary in view.payments:
		var who := ""
		var mark := Color.TRANSPARENT
		if App.book.has("member", payment.member):
			var member := App.book.fetch("member", payment.member)
			who = member.name
			mark = Color(member.color)
		var name: String = " ".join([payment.category, payment.note].filter(func(text: String) -> bool: return text != ""))
		%Lists.add_child(Ui.entry("%s  %s" % [Dates.short_text(Dates.parse(payment.date)).substr(4), name if name != "" else AREAS[payment.area]],
			Money.full(payment.cents), who, func() -> void: open_payment(payment, {}), mark))


func _due_row(row: Dictionary) -> HBoxContainer:
	var bill: Dictionary = row.bill
	var late: bool = row.open and row.day < Dates.today()
	var line := HBoxContainer.new()
	var amount := Money.full(bill.cents) if row.open else "%s of %s" % [Money.full(row.spent), Money.full(bill.cents)]
	var color := Palette.bad if late else (Palette.faint if not row.open and row.spent <= bill.cents else Palette.ink)
	if row.spent > bill.cents:
		color = Palette.forecast
	var text := Ui.row("%s  %s" % [Dates.short_text(row.day).substr(4), bill.name], amount, color)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	if App.book.may_write("purchase", ""):
		var pay := Ui.button("Pay" if row.open else "Add", func() -> void: open_payment({}, row), 32.0)
		pay.custom_minimum_size.x = 56
		pay.tooltip_text = "Log a payment for " + bill.name
		line.add_child(pay)
	return line


# ---------------------------------------------------------------- one payment

## Edits a logged payment, or logs a new one, for a planned expense when a row of the plan is given.
static func open_payment(payment: Dictionary, row: Dictionary) -> void:
	var fresh := payment.is_empty()
	if not fresh and not App.book.may_write("purchase", payment.id):
		App.notice.emit("Only %s or an editor can change this." % App.book.fetch("member", payment.member).name, true)
		return
	var values := payment.duplicate(true)
	if fresh:
		values = Schema.defaults("purchase")
		values.merge({"id": Book.new_id(), "date": Dates.text(Dates.today()), "charge": "outside", "cents": null}, true)
		if not row.is_empty():
			values.merge({"category": row.bill.name, "area": row.bill.area, "charge": "bill:" + row.bill.id, "due": Dates.text(row.day)}, true)
			if row.open:
				values.cents = row.bill.cents
	values["link"] = _link(values)
	Form.open("Log a payment" if fresh else "Payment", values, [
		{"field": "category", "label": "What for", "type": "text", "required": true},
		{"field": "cents", "label": "Amount", "type": "money"},
		{"field": "date", "label": "Date paid", "type": "date"},
		{"field": "area", "label": "Category", "type": "choice", "options": area_options()},
		{"field": "link", "label": "Belongs to", "type": "choice", "options": _links(values)},
		{"field": "note", "label": "Note (optional)", "type": "text"}],
		func(answer: Dictionary) -> String:
			var parts: PackedStringArray = answer.link.split("|")
			answer.erase("link")
			answer["charge"] = parts[0]
			answer["due"] = parts[1] if parts.size() > 1 else ""
			if fresh:
				if answer.cents <= 0:
					return "Enter an amount above zero."
				answer["member"] = App.book.meta.member_id
			return App.book.put("purchase", values.id, answer),
		Callable() if fresh else func() -> void: App.report(App.book.remove("purchase", values.id), "Deleted"))


static func _link(purchase: Dictionary) -> String:
	return purchase.charge + ("|" + purchase.due if purchase.charge.begins_with("bill:") else "")


## Planned expenses around the date of the payment that it could belong to.
static func _links(purchase: Dictionary) -> Array:
	var entries := [["outside", "Nothing planned"], ["allowance", "The allowance (everyday)"]]
	var day := Dates.parse(purchase.date)
	var own := _link(purchase)
	var known := own in ["outside", "allowance"]
	var dates := []
	for bill in App.book.list("bill"):
		for due in Budget.bill_days(bill, day - 200, day + 370):
			dates.append([due, "bill:%s|%s" % [bill.id, Dates.text(due)], "%s, %s" % [bill.name, Dates.month_text(due)]])
	dates.sort_custom(func(a: Array, b: Array) -> bool: return [a[0], a[2]] < [b[0], b[2]])
	for entry: Array in dates:
		entries.append([entry[1], entry[2]])
		known = known or entry[1] == own
	if not known:
		entries.append([own, "An expense that is no longer planned"])
	return entries
