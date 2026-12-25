extends BoxContainer
## The burndown of the allowance or of one trip, quick logging, purchases and upcoming bills.

var day := Dates.today()
## "allowance" or "trip:<id>".
var charge := "allowance"
var period := {}
var purchases: Array[Dictionary] = []


func title() -> String:
	return "Allowance"


func _ready() -> void:
	vertical = App.phone
	if App.phone:
		%Head.reparent(%HeadSlot)
		%Quick.reparent(%QuickSlot)
		%Side.size_flags_stretch_ratio = 0.45
	else:
		%Side.custom_minimum_size.x = 340
	for node: Control in [%QuickAmount, %QuickText, %QuickAdd]:
		node.custom_minimum_size.y = 48
	%QuickAdd.custom_minimum_size.x = 70
	%Back.pressed.connect(func() -> void: _move(-1))
	%Next.pressed.connect(func() -> void: _move(1))
	%QuickAdd.pressed.connect(_quick_add)
	%QuickAmount.text_submitted.connect(func(_text: String) -> void: _quick_add())
	%QuickText.text_submitted.connect(func(_text: String) -> void: _quick_add())
	%Chart.readout = _readout
	App.book_changed.connect(func(_kinds: Array) -> void: refresh())
	refresh()


func _move(direction: int) -> void:
	day = period.end if direction > 0 else period.start - 1
	refresh()


func refresh() -> void:
	var book := App.book
	if charge.begins_with("trip:") and not book.has("trip", charge.substr(5)):
		charge = "allowance"
	if charge == "allowance":
		period = Budget.period_at(book.list("allowance", "from"), day)
	else:
		var trip := book.fetch("trip", charge.substr(5))
		var start := Dates.parse(trip.from)
		period = {"start": start, "end": maxi(Dates.parse(trip.to), start) + 1, "cents": trip.cents}
	%Back.visible = charge == "allowance"
	%Next.visible = charge == "allowance"
	_fill_which()
	purchases = book.list("purchase").filter(func(purchase: Dictionary) -> bool:
		if purchase.charge != charge:
			return false
		var when := Dates.parse(purchase.date)
		return charge != "allowance" or (when >= period.start and when < period.end))
	purchases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [a.date, a.minute, a.id] < [b.date, b.minute, b.id])
	_draw_chart()
	_fill_lists()


func _fill_which() -> void:
	Ui.clear(%Which)
	var entries := [["allowance", "Allowance"]]
	for trip in App.book.list("trip", "from"):
		if Dates.parse(trip.from) != Dates.NONE and Dates.parse(trip.to) >= Dates.today() - 60:
			entries.append(["trip:" + trip.id, trip.name])
	if entries.size() > 1:
		var choice := Ui.options(entries, charge, func(value: String) -> void:
			charge = value
			refresh.call_deferred())
		choice.custom_minimum_size.x = 104 if App.phone else 120
		%Which.add_child(choice)
	if App.book.may_write("allowance", "") and charge == "allowance" and not App.phone:
		%Which.add_child(Ui.button("Set up", _edit_setup))


func _now() -> float:
	var clock := Time.get_time_dict_from_system()
	return Dates.today() - period.start + (clock.hour * 60 + clock.minute) / 1440.0


func _draw_chart() -> void:
	var length := float(period.end - period.start)
	var data := Budget.burndown(period.cents, length, purchases, period.start, _now())
	var total: float = period.cents / 100.0
	var left: float = data.left / 100.0
	var colors := {"good": Palette.good, "behind": Palette.forecast, "over": Palette.bad}
	var parts := []
	for part: Array in data.parts:
		parts.append([part[0], part[1], part[2], part[3], colors[part[4]]])
	var ideal := {"id": "ideal", "kind": "line", "color": Color(Palette.faint, 0.8), "width": 1.5,
		"x": PackedFloat64Array([0.0, length]), "y": PackedFloat64Array([total, 0.0])}
	var steps := {"id": "left", "kind": "segments", "color": Palette.good, "parts": parts}
	%Chart.series.assign([ideal, steps])
	var names := PackedStringArray()
	for index in int(length):
		var parts_of_day := Dates.parts(period.start + index)
		names.append(Dates.DAY_NAMES[Dates.weekday(period.start + index)] if length <= 14 else str(parts_of_day.z))
	%Chart.x_labels = names
	%Chart.min_span = 0.25
	%Chart.fit(0.0, length, minf(0.0, left * 1.05), maxf(total, 1.0))
	%Period.text = "%s to %s" % [Dates.short_text(period.start), Dates.short_text(period.end - 1)]
	if App.phone:
		%Period.text = "%s - %s" % [Dates.short_text(period.start).substr(4), Dates.short_text(period.end - 1).substr(4)]

	var now := _now()
	var current := now >= 0.0 and now < length
	var state := Palette.bad if left < 0.0 else (Palette.good if left >= data.ideal / 100.0 else Palette.forecast)
	%Amount.text = Money.full(data.left)
	Ui.style(%Amount, 40, state)
	%Total.text = ("left of " if left >= 0.0 else "over, of ") + Money.full(period.cents)
	if left < 0.0:
		%Amount.text = Money.full(-data.left)
	Ui.style(%Total, 14, Palette.faint)
	var hint := ""
	if left < 0.0:
		var average: float = App.book.fetch("settings").loss_return
		hint = "Invested instead, this overspend would typically be about %s in 10 years." % Money.full_dollars(Forecast.grown(-left, average, 10.0))
	elif current:
		var days := maxi(1, period.end - Dates.today())
		var gap: int = data.left - data.ideal
		hint = "%s %s pace. " % [Money.full_dollars(absf(gap / 100.0)), "ahead of" if gap >= 0 else "below"]
		if days == 1:
			hint += "Last day: press Sync together before closing." if App.book.meta.mode != "private" else "Last day of this period."
		else:
			hint += "%s a day for %d days." % [Money.full_dollars(floorf(left / days)), days]
	elif now >= length:
		hint = "This period is closed. It finished with %s left." % Money.full(data.left)
	%Hint.text = hint
	Ui.style(%Hint, 14, Palette.faint)
	%Quick.visible = App.book.may_write("purchase", "")


func _fill_lists() -> void:
	Ui.clear(%Lists)
	if purchases.is_empty():
		%Lists.add_child(Ui.label("Nothing logged yet.", 14, Palette.faint))
	for index in range(purchases.size() - 1, -1, -1):
		var purchase := purchases[index]
		var name := " ".join([purchase.category, purchase.note].filter(func(text: String) -> bool: return text != ""))
		var who := ""
		var mark := Color.TRANSPARENT
		if App.book.has("member", purchase.member):
			var member := App.book.fetch("member", purchase.member)
			who = member.name
			mark = Color(member.color)
		%Lists.add_child(Ui.entry("%s  %s" % [Dates.short_text(Dates.parse(purchase.date)), name if name != "" else "Purchase"],
			Money.full(purchase.cents), who, func() -> void: _edit(purchase), mark))
	_fill_bills()
	if App.phone and charge == "allowance" and App.book.may_write("allowance", ""):
		%Lists.add_child(Ui.button("Set up the allowance", _edit_setup))


func _fill_bills() -> void:
	var bills := App.book.list("bill")
	if bills.is_empty():
		return
	var yearly := 0.0
	var upcoming := []
	for bill in bills:
		yearly += Budget.yearly_bill(bill)
		for due in Budget.bill_days(bill, Dates.today() - 60, Dates.today() + 120).slice(0, 1):
			upcoming.append([due, bill])
	upcoming.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	%Lists.add_child(HSeparator.new())
	%Lists.add_child(Ui.label("Upcoming bills. Set aside %s a week." % Money.full(roundi(yearly / Budget.YEAR_DAYS * 7.0 / 100.0) * 100), 13, Palette.faint, true))
	for entry: Array in upcoming:
		var bill: Dictionary = entry[1]
		var line := HBoxContainer.new()
		var text := Ui.row("%s  %s" % [Dates.short_text(entry[0]), bill.name], Money.full(bill.cents), Palette.bad if entry[0] < Dates.today() else Color.TRANSPARENT)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(text)
		if App.book.may_write("bill", bill.id):
			line.add_child(Ui.button("Paid", func() -> void: _pay(bill, entry[0]), 32.0))
		%Lists.add_child(line)


func _pay(bill: Dictionary, due: int) -> void:
	App.report(App.book.commit([
		{"k": "purchase", "r": Book.new_id(), "f": {"cents": bill.cents, "date": Dates.text(Dates.today()), "category": bill.name,
			"member": App.book.meta.member_id, "charge": "bill:" + bill.id}},
		{"k": "bill", "r": bill.id, "f": {"next": Dates.text(Budget.step_bill(bill, due)), "every": bill.every, "unit": bill.unit}}]), bill.name + " paid")


func _quick_add() -> void:
	var cents := Money.parse(%QuickAmount.text)
	if cents == Money.INVALID or cents == 0:
		App.notice.emit("Enter an amount first, such as 24.50", true)
		%QuickAmount.grab_focus()
		return
	var clock := Time.get_time_dict_from_system()
	var today := Dates.today()
	var inside: bool = today >= period.start and today < period.end
	var when: int = today if inside or charge != "allowance" else period.start
	var fields := {"cents": cents, "category": %QuickText.text.strip_edges(), "date": Dates.text(when),
		"minute": clock.hour * 60 + clock.minute if when == today else 720, "member": App.book.meta.member_id, "charge": charge}
	if App.change("purchase", Book.new_id(), fields):
		%QuickAmount.clear()
		%QuickText.clear()
		%QuickAmount.release_focus()
		%QuickText.release_focus()
		App.notice.emit("%s logged" % Money.full(cents), false)


func _charges() -> Array:
	var entries := [["allowance", "Allowance"]]
	for trip in App.book.list("trip", "from"):
		entries.append(["trip:" + trip.id, "Trip: " + trip.name])
	for bill in App.book.list("bill", "name"):
		entries.append(["bill:" + bill.id, "Bill: " + bill.name])
	return entries


func _edit(purchase: Dictionary) -> void:
	if not App.book.may_write("purchase", purchase.id):
		App.notice.emit("Only %s or an editor can change this." % App.book.fetch("member", purchase.member).name, true)
		return
	Form.open("Purchase", purchase, [
		{"field": "cents", "label": "Amount", "type": "money"},
		{"field": "category", "label": "What for", "type": "text"},
		{"field": "note", "label": "Note", "type": "text"},
		{"field": "date", "label": "Date", "type": "date"},
		{"field": "charge", "label": "Counts against", "type": "choice", "options": _charges()}],
		func(fields: Dictionary) -> String: return App.book.put("purchase", purchase.id, fields),
		func() -> void: App.report(App.book.remove("purchase", purchase.id), "Deleted"))


func _edit_setup() -> void:
	var setups := App.book.list("allowance", "from")
	var values: Dictionary = setups[-1] if not setups.is_empty() else Schema.defaults("allowance")
	values.from = Dates.text(period.end)
	values["weekday"] = values.start_day if values.period == "week" else 5
	values["monthday"] = clampi(values.start_day, 1, 31) if values.period == "month" else 1
	if values.anchor == "":
		values.anchor = values.from
	var weekdays := []
	for index in 7:
		weekdays.append([index, ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][index]])
	Form.open("Allowance", values, [
		{"field": "cents", "label": "Amount per period", "type": "money"},
		{"field": "period", "label": "Period", "type": "choice", "options": [["week", "Weekly"], ["two_weeks", "Every two weeks"], ["month", "Monthly"], ["days", "Own number of days"]]},
		{"field": "weekday", "label": "Starts on", "type": "choice", "options": weekdays, "when": func(v: Dictionary) -> bool: return v.period == "week"},
		{"field": "monthday", "label": "Starts on day of the month", "type": "int", "when": func(v: Dictionary) -> bool: return v.period == "month"},
		{"field": "days", "label": "Number of days", "type": "int", "when": func(v: Dictionary) -> bool: return v.period == "days"},
		{"field": "anchor", "label": "A day on which a period starts", "type": "date", "when": func(v: Dictionary) -> bool: return v.period in ["two_weeks", "days"]},
		{"field": "from", "label": "Use this from", "type": "date"},
		{"type": "note", "label": "$1,000 a week is about $4,348 a month. Earlier periods keep their own amount."}],
		func(fields: Dictionary) -> String:
			fields["start_day"] = fields.weekday if fields.period == "week" else (clampi(fields.monthday, 1, 31) if fields.period == "month" else 0)
			fields.erase("weekday")
			fields.erase("monthday")
			var id := Book.new_id()
			for setup in setups:
				if setup.from == fields.from:
					id = setup.id
			return App.book.put("allowance", id, fields))


func _readout(x: float) -> Array:
	var length := float(period.end - period.start)
	var at := clampi(int(x), 0, int(length) - 1)
	var left: int = period.cents
	var bought := []
	for purchase in purchases:
		var when: float = clampf(Dates.parse(purchase.date) - period.start + purchase.minute / 1440.0, 0.0, length)
		if when <= x:
			left -= purchase.cents
		if int(when) == at and bought.size() < 6:
			bought.append([Palette.faint, "%s  %s" % [purchase.category if purchase.category != "" else "Purchase", Money.full(purchase.cents)]])
	var ideal: float = period.cents / 100.0 * (1.0 - x / length)
	var lines := [[Palette.ink, Dates.short_text(period.start + at)]]
	if x <= maxf(_now(), 0.0) or _now() >= length:
		lines.append([Palette.bad if left < 0 else (Palette.good if left / 100.0 >= ideal else Palette.forecast), "Left  " + Money.full(left)])
	lines.append([Palette.faint, "Pace  " + Money.full_dollars(ideal)])
	return lines + bought
