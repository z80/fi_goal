extends BoxContainer
## What a purchase really costs: the same future with and without it.

static var item := {}

var result := {"ready": false}
var with_down := true
var with_monthly := true
## The result for the "What if?" sliders; empty while they match the purchase.
var what_if := {}
var _price_slider: HSlider
var _price_label: Label
var _down_slider: HSlider
var _down_label: Label
var _what_if_text: Label


func title() -> String:
	return "True cost" if App.phone else "What does it really cost?"


func _ready() -> void:
	vertical = App.phone
	%Side.size_flags_stretch_ratio = 0.55
	if not App.phone:
		%Side.custom_minimum_size.x = 310
	Ui.style(%Loss, 40 if App.phone else 60, Palette.bad)
	for node: Label in [%Hint, %LossTitle, %SavingsTitle]:
		Ui.style(node, 13, Palette.faint)
	%LossTitle.visible = not App.phone
	%SavingsTitle.visible = not App.phone and App.book.sees_savings()
	%SavingsChart.visible = App.book.sees_savings()
	if App.phone:
		%LossChart.custom_minimum_size.y = 110
		%SavingsChart.custom_minimum_size.y = 110
	%LossChart.readout = _loss_readout
	%SavingsChart.readout = _savings_readout
	%LossChart.view_changed.connect(%SavingsChart.follow_x)
	%SavingsChart.view_changed.connect(%LossChart.follow_x)
	%LossChart.handle_moved.connect(func(_id: String, x: float) -> void:
		item.loss_date = Dates.text(Dates.from_x(x))
		_fill_loss()
		_show_what_if())
	%LossChart.handle_released.connect(func(_id: String, _x: float) -> void:
		if App.book.has("item", item.id) and App.book.may_write("item", item.id):
			App.change("item", item.id, {"loss_date": item.loss_date}))
	if item.is_empty() or (item.get("saved", false) and not App.book.has("item", item.id)):
		var saved := App.book.list("item", "date")
		item = saved[-1] if not saved.is_empty() else _new_item()
	App.book_changed.connect(func(kinds: Array) -> void:
		if App.book.has("item", item.id):
			item = App.book.fetch("item", item.id)
		if kinds.any(func(kind: String) -> bool: return kind != "purchase"):
			refresh())
	refresh()


func _new_item() -> Dictionary:
	var fresh := Schema.defaults("item")
	var today := Dates.today()
	var destinations := App.book.list("destination", "order")
	fresh.merge({"id": Book.new_id(), "name": "Car", "date": Dates.text(today), "loss_date": Dates.text(Dates.add_months(today, 180)),
		"dest": destinations[mini(1, destinations.size() - 1)].id if not destinations.is_empty() else ""}, true)
	return fresh


func refresh() -> void:
	_fill_bar()
	_fill_inputs()
	_fill_options()
	_fill_buttons()
	_fill_cheaper()
	request()


func _full_item(share := 1.0) -> Dictionary:
	var copy := item.duplicate(true)
	copy["skip_down"] = not with_down
	copy["skip_monthly"] = not with_monthly
	copy.status = "idea"
	copy.cents = roundi(item.cents * share)
	copy.down = roundi(item.down * share)
	return copy


func _request_for(wanted_item: Dictionary) -> Dictionary:
	var wanted := Forecast.prepare(App.book)
	wanted["chosen"] = App.chosen()
	wanted["paths"] = App.path_count()
	wanted["pace"] = "planned" if App.prefs.pace == "repeat" else App.prefs.pace
	wanted["items"] = App.book.list("item").filter(func(other: Dictionary) -> bool: return other.status != "idea" and other.id != item.id)
	wanted["item"] = wanted_item
	return wanted


func _simple() -> bool:
	return not App.book.sees_savings()


func request() -> void:
	if _simple():
		var settings := App.book.fetch("settings")
		_on_result(Forecast.simple_loss(_full_item(), settings.loss_return, settings.years))
		return
	App.worker.submit("purchase", Forecast.compute_purchase.bind(_request_for(_full_item())), _on_result)


func _on_result(value: Dictionary) -> void:
	result = value
	if not result.ready:
		for chart: ChartView in [%LossChart, %SavingsChart]:
			chart.series.clear()
			chart.handles.clear()
			chart.refresh()
		%LossChart.empty_text = "Report your balances on the Plan tab first."
		%Loss.text = ""
		%Hint.text = ""
		return
	%LossChart.empty_text = ""
	_fill_loss_series()
	%LossChart.snap_points = result.x
	var loss_day := clampi(Dates.parse(item.loss_date) if item.loss_date != "" else result.days[180], result.days[1], result.days[-1])
	if %LossChart._dragging < 0:
		%LossChart.handles.assign([{"id": "loss", "x": Dates.to_x(loss_day), "label": "Loss date", "color": Palette.ink}])
	%LossChart.set_time_range(result.x[0], result.x[-1])
	if not _simple():
		var with_item := PackedFloat64Array()
		for index in result.x.size():
			with_item.append(maxf(0.0, result.without[index] - result.chosen_loss.median[index]))
		%SavingsChart.y_log = App.prefs.log
		%SavingsChart.series.assign([
			{"id": "gap", "kind": "band", "color": Color(Palette.bad, 0.55), "x": result.x, "low": with_item, "high": result.without},
			{"id": "with", "kind": "line", "color": Palette.bad, "x": result.x, "y": with_item},
			{"id": "without", "kind": "line", "color": Palette.good, "x": result.x, "y": result.without}])
		%SavingsChart.snap_points = result.x
		%SavingsChart.set_time_range(result.x[0], result.x[-1])
	_fill_loss()
	_request_what_if()


## The loss of the purchase, and as a dashed line the loss with the "What if?" values.
func _fill_loss_series() -> void:
	if not result.ready:
		return
	var zeros := PackedFloat64Array()
	zeros.resize(result.x.size())
	var series: Array[Dictionary] = [
		{"id": "area", "kind": "band", "color": Color(Palette.bad, 0.35), "x": result.x, "low": zeros, "high": result.loss.median},
		{"id": "loss", "kind": "line", "color": Palette.bad, "x": result.x, "y": result.loss.median, "width": 3.0}]
	if not what_if.is_empty():
		series.append({"id": "what_if", "kind": "line", "color": Palette.ink, "x": what_if.x, "y": what_if.loss.median, "width": 2.5, "dash": 6.0})
	%LossChart.series = series
	%LossChart.refit()


func _loss_x() -> float:
	return %LossChart.handles[0].x if not %LossChart.handles.is_empty() else result.x[-1]


func _resale(at: float) -> float:
	return item.resale / 100.0 if at >= _loss_x() - 0.001 else 0.0


func _fill_loss() -> void:
	if not result.ready:
		return
	var x := _loss_x()
	var day := Dates.from_x(x)
	var lost := ChartView.value_at(result.x, result.loss.median, x) - _resale(x)
	var low := ChartView.value_at(result.x, result.loss.low, x) - _resale(x)
	var high := ChartView.value_at(result.x, result.loss.high, x) - _resale(x)
	var inflation: float = App.book.fetch("settings").inflation
	%Loss.text = Money.full_dollars(-lost)
	var hint := "gone by %s. That is %s in today's money." % [Dates.month_text(day), Money.full_dollars(lost / pow(1.0 + inflation, maxf(0.0, Dates.years_between(Dates.today(), day))))]
	if not _simple():
		hint += " Likely between %s and %s." % [Money.short(low), Money.short(high)]
		hint += "\n" + _consequence()
	var weekly := App.book.list("allowance", "from")
	if not weekly.is_empty() and weekly[-1].cents > 0:
		var per_week := Budget.yearly_allowance(weekly[-1]) / Budget.YEAR_DAYS * 7.0
		hint += "\nThe price alone is %d weeks of your allowance." % roundi(item.cents / per_week)
	%Hint.text = hint
	Ui.clear(%Receipt)
	var paid := ChartView.value_at(result.x, result.paid.paid, x)
	var interest := ChartView.value_at(result.x, result.paid.interest, x)
	%Receipt.add_child(Ui.label("%s, %s" % [item.name, Money.full(item.cents)], 16))
	%Receipt.add_child(Ui.row("Price%s paid by then" % (" and running costs" if item.running > 0 else ""), Money.full_dollars(paid - interest)))
	%Receipt.add_child(Ui.row("Loan interest", Money.full_dollars(interest)))
	%Receipt.add_child(Ui.row("Growth you gave up", Money.full_dollars(lost + _resale(x) - paid)))
	if item.resale > 0:
		%Receipt.add_child(Ui.row("Sold for", "-" + Money.full(item.resale)))
	%Receipt.add_child(HSeparator.new())
	%Receipt.add_child(Ui.row("True cost", Money.full_dollars(lost), Palette.bad, 17))
	var debt: float = result.paid.debt_at.call(day)
	if debt > 1.0:
		%Receipt.add_child(Ui.row("Still owed on that date", Money.full_dollars(debt)))


func _consequence() -> String:
	if result.goal_before != Dates.NONE:
		if result.goal_after == Dates.NONE:
			return "The goal moves from %s to never." % Dates.month_text(result.goal_before)
		var months := roundi(Dates.years_between(result.goal_before, result.goal_after) * 12.0)
		return "Goal reached in %s instead of %s: %d months later." % [Dates.month_text(result.goal_after), Dates.month_text(result.goal_before), months] if months > 0 else "The goal date stays %s." % Dates.month_text(result.goal_before)
	return "The goal is not reached either way. Chance of running out before locked accounts open: %s instead of %s." % [Ui.percent(result.out_after), Ui.percent(result.out_before)]


# ---------------------------------------------------------------- controls

func _fill_bar() -> void:
	Ui.clear(%Bar)
	var entries := []
	var listed := false
	for saved in App.book.list("item", "date"):
		entries.append([saved.id, "%s (%s)" % [saved.name, saved.status]])
		listed = listed or saved.id == item.id
	if not listed:
		entries.append([item.id, item.name + " (new)"])
	var choice := Ui.options(entries, item.id, func(id: String) -> void:
		if App.book.has("item", id):
			item = App.book.fetch("item", id)
			refresh.call_deferred())
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%Bar.add_child(choice)
	%Bar.add_child(Ui.button("Edit", _edit))
	%Bar.add_child(Ui.button("New", func() -> void:
		item = _new_item()
		refresh.call_deferred()))


func _fill_inputs() -> void:
	Ui.clear(%Inputs)
	var names := {}
	for destination in App.book.list("destination"):
		names[destination.id] = destination.name
	for line: Array in [["Price", Money.full(item.cents)], ["Date", Dates.month_text(Dates.parse(item.date)) if item.date != "" else "today"],
			["Down payment", Money.full(item.down if item.months > 0 else item.cents)], ["Loan rate", Ui.percent(item.apr, 2) if item.months > 0 else "none"],
			["Months", str(item.months) if item.months > 0 else "paid at once"], ["Monthly payment", Money.full(roundi(PlanInput.monthly_payment(item) * 100.0))],
			["Paid from", names.get(item.dest, "first available")]]:
		if line[0] == "Paid from" and _simple():
			continue
		%Inputs.add_child(Ui.row(line[0], line[1]))


func _fill_options() -> void:
	Ui.clear(%Options)
	%Options.add_child(Ui.check("Down payment", with_down, func(on: bool) -> void:
		with_down = on
		request()))
	%Options.add_child(Ui.check("Monthly costs", with_monthly, func(on: bool) -> void:
		with_monthly = on
		request()))
	if _simple() or App.phone:
		return
	for destination in App.book.list("destination", "order"):
		var box: CheckBox = Ui.check(destination.name, not destination.id in App.prefs.excluded, func(_on: bool) -> void: pass)
		box.toggled.connect(func(on: bool) -> void:
			if App.set_chosen(destination.id, on):
				request()
			else:
				box.set_pressed_no_signal(true))
		%Options.add_child(box)
	%Options.add_child(Ui.check("Log scale", App.prefs.log, func(on: bool) -> void:
		App.prefs.log = on
		App.save_prefs()
		%SavingsChart.set_log(on)))


func _fill_buttons() -> void:
	Ui.clear(%Buttons)
	if not App.book.may_write("item", item.id):
		%Buttons.add_child(Ui.label("Only you see this. Ask an editor to share it.", 13, Palette.faint, true))
		return
	var wait := Ui.button("Sleep on it" if item.status == "idea" else "Back to idea", func() -> void:
		if _store({"status": "idea"}):
			App.notice.emit("Saved as an idea", false), 48.0)
	var commit := HoldButton.new()
	commit.text = {"idea": "Hold to commit", "planned": "Hold: bought it", "bought": "Bought"}[item.status]
	commit.disabled = item.status == "bought"
	commit.custom_minimum_size.y = 48
	commit.held.connect(func() -> void:
		var next: String = "planned" if item.status == "idea" else "bought"
		if _store({"status": next}):
			App.notice.emit("Marked as " + next, false))
	for button: Button in [wait, commit]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%Buttons.add_child(button)


func _store(changes: Dictionary) -> bool:
	var fields := item.duplicate(true)
	for extra in ["id", "saved", "skip_down", "skip_monthly"]:
		fields.erase(extra)
	fields.merge(changes, true)
	item.merge(changes, true)
	return App.change("item", item.id, fields)


func _edit() -> void:
	var destinations := []
	for destination in App.book.list("destination", "order"):
		destinations.append([destination.id, destination.name])
	var loan := func(v: Dictionary) -> bool: return v.months > 0
	var fields := [
		{"field": "name", "label": "What", "type": "text", "required": true},
		{"field": "cents", "label": "Price", "type": "money"},
		{"field": "date", "label": "Purchase date", "type": "date"},
		{"field": "months", "label": "Number of monthly payments (0 = paid at once)", "type": "int"},
		{"field": "down", "label": "Down payment", "type": "money", "when": loan},
		{"field": "apr", "label": "Loan rate per year", "type": "percent", "when": loan},
		{"field": "running", "label": "Other monthly costs, such as insurance and fuel", "type": "money"},
		{"field": "loss_date", "label": "Loss date", "type": "date"},
		{"field": "resale", "label": "Sold for on the loss date", "type": "money"}]
	if not destinations.is_empty():
		fields.insert(6, {"field": "dest", "label": "Paid from", "type": "choice", "options": destinations})
	var saved := App.book.has("item", item.id)
	Form.open("Purchase", item, fields, func(answer: Dictionary) -> String:
		if answer.down > answer.cents:
			return "The down payment is larger than the price."
		item.merge(answer, true)
		if saved:
			return App.book.put("item", item.id, answer)
		refresh.call_deferred()
		return "",
		(func() -> void:
			App.report(App.book.remove("item", item.id), "Deleted")
			item = _new_item()
			refresh.call_deferred()) if saved and App.book.may_write("item", item.id) else Callable())


## Two sliders: another price, and another down payment from nothing to the whole price.
func _fill_cheaper() -> void:
	Ui.clear(%Cheaper)
	%Cheaper.add_child(Ui.label("What if?", 17))
	_price_label = Ui.label("", 14)
	_price_slider = _what_if_slider(0.1, 1.0)
	_down_label = Ui.label("", 14, Color.TRANSPARENT, true)
	_down_slider = _what_if_slider(0.0, float(item.down) / item.cents if item.cents > 0 else 0.0)
	_down_slider.editable = item.months > 0
	_what_if_text = Ui.label("", 14, Palette.faint, true)
	for node: Control in [_price_label, _price_slider, _down_label, _down_slider, _what_if_text]:
		%Cheaper.add_child(node)
	what_if = {}
	_show_what_if_labels()


func _what_if_slider(lowest: float, value: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = lowest
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size.y = 36
	slider.value_changed.connect(func(_value: float) -> void:
		_show_what_if_labels()
		_request_what_if())
	return slider


## The item with the values of the two sliders.
func _what_if_item() -> Dictionary:
	var copy := _full_item()
	copy.cents = roundi(item.cents * _price_slider.value / 100.0) * 100
	copy.down = item.down if is_equal_approx(_down_slider.value, _start_share()) and _price_slider.value == 1.0 else roundi(copy.cents * _down_slider.value / 100.0) * 100
	return copy


func _start_share() -> float:
	return snappedf(float(item.down) / item.cents, 0.01) if item.cents > 0 else 0.0


func _is_unchanged() -> bool:
	return _price_slider.value == 1.0 and (item.months <= 0 or is_equal_approx(_down_slider.value, _start_share()))


func _show_what_if_labels() -> void:
	var other := _what_if_item()
	_price_label.text = "Price: %s" % Money.full(other.cents)
	if item.months <= 0:
		_down_label.text = "Down payment: paid at once"
	else:
		_down_label.text = "Down payment: %s, then %s a month" % [Money.full(other.down), Money.full(roundi(PlanInput.monthly_payment(other) * 100.0))]


func _request_what_if() -> void:
	if _is_unchanged():
		what_if = {}
		_fill_loss_series()
		_show_what_if()
		return
	var other := _what_if_item()
	if _simple():
		var settings := App.book.fetch("settings")
		_on_what_if(Forecast.simple_loss(other, settings.loss_return, settings.years))
		return
	App.worker.submit("what_if", Forecast.compute_purchase.bind(_request_for(other)), _on_what_if)


func _on_what_if(value: Dictionary) -> void:
	if not value.ready or not result.ready or _is_unchanged():
		return
	what_if = value
	_fill_loss_series()
	_show_what_if()


func _show_what_if() -> void:
	if not result.ready:
		_what_if_text.text = ""
		return
	if what_if.is_empty():
		_what_if_text.text = "Move a slider to compare."
		Ui.style(_what_if_text, 14, Palette.faint)
		return
	var x := _loss_x()
	var saved := ChartView.value_at(result.x, result.loss.median, x) - ChartView.value_at(what_if.x, what_if.loss.median, x)
	var by := Dates.month_text(Dates.from_x(x))
	_what_if_text.text = "You lose %s %s by %s." % [Money.full_dollars(absf(saved)), "less" if saved >= 0.0 else "more", by]
	if not _simple() and absf(what_if.out_after - result.out_after) >= 0.001:
		_what_if_text.text += " Chance of running out before locked accounts open: %s instead of %s." % [Ui.percent(what_if.out_after), Ui.percent(result.out_after)]
	Ui.style(_what_if_text, 14, Palette.good if saved >= 0.0 else Palette.bad)


# ---------------------------------------------------------------- reading

func _loss_readout(x: float) -> Array:
	if not result.ready:
		return []
	var lines := [[Palette.ink, Dates.month_text(Dates.from_x(x))], [Palette.bad, "Lost  " + Money.short(ChartView.value_at(result.x, result.loss.median, x))]]
	if not _simple():
		lines.append([Palette.faint, "  range %s to %s" % [Money.short(ChartView.value_at(result.x, result.loss.low, x)), Money.short(ChartView.value_at(result.x, result.loss.high, x))]])
	if not what_if.is_empty():
		lines.append([Palette.ink, "What if  " + Money.short(ChartView.value_at(what_if.x, what_if.loss.median, x))])
	return lines


func _savings_readout(x: float) -> Array:
	if not result.ready or %SavingsChart.series.size() < 3:
		return []
	return [[Palette.ink, Dates.month_text(Dates.from_x(x))],
		[Palette.good, "Don't buy  " + Money.short(ChartView.value_at(result.x, %SavingsChart.series[2].y, x))],
		[Palette.bad, "Buy it  " + Money.short(ChartView.value_at(result.x, %SavingsChart.series[1].y, x))]]
