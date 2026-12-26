extends VBoxContainer
## Original plan, real balances and the forecast from today, with draggable dates.

const LAYERS := [["plan", "Original plan"], ["plan_range", "   its range"], ["real", "Real balances"],
	["today", "Forecast from today"], ["today_range", "   its range"], ["goal", "Goal"]]

var result := {"ready": false}
var _checkpoints: Array[Dictionary] = []


func title() -> String:
	return "Forecast"


func _ready() -> void:
	%Side.visible = not App.phone
	%Chips.visible = App.phone
	%Side.custom_minimum_size.x = 250
	%Card3.visible = not App.phone
	for number in [1, 2, 3]:
		Ui.style(get_node("%%Name%d" % number), 12, Palette.faint)
		Ui.style(get_node("%%Note%d" % number), 12, Palette.faint)
		Ui.style(get_node("%%Value%d" % number), 20 if App.phone else 24, Palette.ink)
	%Chart.y_log = App.prefs.log
	%Chart.readout = _readout
	%Chart.handle_moved.connect(_on_handle.bind(true))
	%Chart.handle_released.connect(_on_handle.bind(false))
	for entry: Array in [["So far", 0.0], ["5 years", 5.0], ["10 years", 10.0], ["All", 1000.0]]:
		var button := Ui.button(entry[0], func() -> void: _show_range(entry[1]), 34.0)
		if App.phone:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%Ranges.add_child(Help.on(button, "forecast:ranges"))
	for part: Array in [[1, "goal"], [2, "gap"], [3, "out"]]:
		for label in ["Name", "Value", "Note"]:
			Help.on(get_node("%%%s%d" % [label, part[0]]), "forecast:" + part[1])
	App.book_changed.connect(func(kinds: Array) -> void:
		if kinds.any(func(kind: String) -> bool: return kind != "purchase"):
			_build_options()
			request())
	_build_options()
	request()


func _show_range(years: float) -> void:
	if result.ready:
		var start: float = %Chart.bounds.position.x
		%Chart.show_x(start, result.real_x[-1] + 0.25 if years == 0.0 else start + years)


# ---------------------------------------------------------------- options

func _layer_color(id: String) -> Color:
	return {"plan": Palette.plan, "real": Palette.ink, "today": Palette.forecast, "goal": Palette.good}[id.trim_suffix("_range")]


## Expenses during breaks are taken from savings, or not; a quick look without touching the plan.
func _alone_box() -> CheckBox:
	var fixed: bool = App.book.fetch("breaks").mode == "covered"
	var box := Ui.check("Leave savings alone", App.prefs.alone or fixed, func(on: bool) -> void:
		App.prefs.alone = on
		App.save_prefs()
		request())
	box.disabled = fixed
	Help.on(box, "forecast:alone_fixed" if fixed else "forecast:alone")
	return box


func _build_options() -> void:
	Ui.clear(%Options)
	Ui.clear(%Chips)
	var counted: Array[Control] = []
	for destination in App.book.list("destination", "order"):
		var box: CheckBox = Ui.check(destination.name, not destination.id in App.prefs.excluded, func(_on: bool) -> void: pass)
		Help.on(box, "forecast:count")
		box.toggled.connect(func(on: bool) -> void:
			if App.set_chosen(destination.id, on):
				request()
			else:
				box.set_pressed_no_signal(true))
		counted.append(box)
	var others: Array[Control] = [Ui.label("Curves", 13, Palette.faint)]
	for layer: Array in LAYERS:
		others.append(Help.on(Ui.check(layer[1], App.prefs.layers[layer[0]], func(on: bool) -> void:
			App.prefs.layers[layer[0]] = on
			App.save_prefs()
			_fill_chart(), _layer_color(layer[0])), "forecast:goal_line" if layer[0] == "goal" else "forecast:" + layer[0]))
	others.append(Help.on(Ui.check("Log scale", App.prefs.log, func(on: bool) -> void:
		App.prefs.log = on
		App.save_prefs()
		%Chart.set_log(on)), "forecast:log"))
	others.append(Help.on(Ui.check("Median instead of geometric mean", App.prefs.median, func(on: bool) -> void:
		App.prefs.median = on
		App.save_prefs()
		_fill_chart()), "forecast:median"))
	others.append(Help.on(Ui.label("Forecast assumes", 13, Palette.faint), "forecast:pace"))
	others.append(Ui.options([["planned", "As planned"], ["pace", "My real pace"], ["repeat", "The past repeats"]], App.prefs.pace, func(value: String) -> void:
		App.prefs.pace = value
		App.save_prefs()
		request()))
	if not App.phone:
		%Options.add_child(Ui.label("Count in the total", 13, Palette.faint))
		for node in counted:
			%Options.add_child(node)
		%Options.add_child(HSeparator.new())
		%Options.add_child(_alone_box())
		%Options.add_child(HSeparator.new())
		for node in others:
			%Options.add_child(node)
		return
	for node in counted:
		%Chips.add_child(node)
	%Chips.add_child(_alone_box())
	%Chips.add_child(Ui.button("Curves", func() -> void: _open_curves()))
	for node in others:
		node.queue_free()


## On a phone the switches open in a dialog.
func _open_curves() -> void:
	var fields := []
	var values := {"log": App.prefs.log, "median": App.prefs.median, "pace": App.prefs.pace}
	for layer: Array in LAYERS:
		values[layer[0]] = App.prefs.layers[layer[0]]
		fields.append({"field": layer[0], "label": layer[1].strip_edges() if not layer[0].ends_with("_range") else ("Plan range" if layer[0] == "plan_range" else "Forecast range"), "type": "bool"})
	fields.append_array([
		{"field": "log", "label": "Log scale", "type": "bool"},
		{"field": "median", "label": "Median instead of geometric mean", "type": "bool"},
		{"field": "pace", "label": "Forecast assumes", "type": "choice", "options": [["planned", "As planned"], ["pace", "My real pace"], ["repeat", "The past repeats"]]}])
	Form.open("Curves", values, fields, func(chosen: Dictionary) -> String:
		for layer: Array in LAYERS:
			App.prefs.layers[layer[0]] = chosen[layer[0]]
		for key in ["log", "median", "pace"]:
			App.prefs[key] = chosen[key]
		App.save_prefs()
		%Chart.y_log = App.prefs.log
		request()
		return "")


# ---------------------------------------------------------------- calculation

func request(change := Callable(), preview := false) -> void:
	var wanted := Forecast.prepare(App.book)
	_checkpoints = wanted.points
	if change.is_valid():
		change.call(wanted.source)
	wanted["chosen"] = App.chosen()
	wanted["pace"] = App.prefs.pace
	wanted["alone"] = App.prefs.alone
	wanted["paths"] = mini(Forecast.PREVIEW_PATHS, App.path_count()) if preview else App.path_count()
	if not result.ready and wanted.paths > Forecast.PREVIEW_PATHS:
		var quick := wanted.duplicate()
		quick.paths = Forecast.PREVIEW_PATHS
		App.worker.submit("forecast_first", Forecast.compute.bind(quick), _on_result)
	App.worker.submit("forecast", Forecast.compute.bind(wanted), _on_result)


func _on_result(value: Dictionary) -> void:
	result = value
	if not result.ready:
		%Chart.series.clear()
		%Chart.handles.clear()
		%Chart.empty_text = "Report your balances on the Plan tab to see the forecast."
		%Chart.refresh()
		return
	%Chart.empty_text = ""
	_fill_cards()
	_fill_handles()
	_fill_chart()


func _fill_cards() -> void:
	%Name1.text = "Goal reached"
	%Value1.text = Dates.month_text(result.goal_date) if result.goal_date != Dates.NONE else "Not by %d" % Dates.parts(_last_day()).x
	Ui.style(%Value1, 20 if App.phone else 24, Palette.forecast)
	%Note1.text = ""
	if result.has("plan"):
		%Note1.text = "plan: " + (Dates.month_text(result.plan_goal_date) if result.plan_goal_date != Dates.NONE else "not reached")
	if result.has("target"):
		%Note1.text = "%d%% chance by %s" % [roundi(result.target.chance * 100.0), Dates.month_text(result.target.day)]
	if result.has("gap"):
		var gap: Dictionary = result.gap
		%Name2.text = "Ahead of plan" if gap.total >= 0.0 else "Behind plan"
		%Value2.text = Money.short(absf(gap.total))
		%Note2.text = "saving %s, market %s" % [_signed(gap.saving), _signed(gap.market)]
	else:
		%Name2.text = "Real balance"
		%Value2.text = Money.short(result.real_y[-1])
		%Note2.text = "no plan saved yet"
	%Name3.text = "Runs out before locked accounts open" if result.first_open < PlanInput.NEVER else "Money runs out"
	%Value3.text = _share(result.runs_out)
	%Note3.text = "all accounts, living off savings"
	if App.prefs.alone or App.book.fetch("breaks").mode == "covered":
		%Name3.text = "Savings are left alone"
		%Value3.text = "Nothing taken out"
		%Note3.text = "living expenses are paid some other way"


func _last_day() -> int:
	return Dates.from_x(result.today.x[-1])


func _signed(value: float) -> String:
	return ("+" if value >= 0.0 else "") + Money.short(value)


func _share(value: float) -> String:
	return "under 0.1%" if value < 0.001 else Ui.percent(value)


func _fill_chart() -> void:
	if not result.ready:
		return
	var layers: Dictionary = App.prefs.layers
	var middle: String = "median" if App.prefs.median else "mid"
	var today: Dictionary = result.today
	var series: Array[Dictionary] = []
	if result.has("plan"):
		series.append({"id": "plan_range", "kind": "band", "color": Color(Palette.plan, 0.2), "x": result.plan.x, "low": result.plan.low, "high": result.plan.high})
	if not result.repeat:
		series.append({"id": "today_range", "kind": "band", "color": Color(Palette.forecast, 0.17), "x": today.x, "low": today.low, "high": today.high})
	series.append({"id": "goal", "kind": "line", "color": Palette.good, "x": result.goal_x, "y": result.goal, "dash": 9.0})
	if result.has("plan"):
		series.append({"id": "plan", "kind": "line", "color": Palette.plan, "x": result.plan.x, "y": result.plan[middle], "dash": 5.0})
	series.append({"id": "today", "kind": "line", "color": Palette.forecast, "x": today.x, "y": today[middle], "width": 2.5, "dash": 3.0 if result.repeat else 0.0})
	series.append({"id": "real", "kind": "line", "color": Palette.ink, "x": result.real_x, "y": result.real_y, "width": 2.5, "dots": true})
	if result.goal_date != Dates.NONE and middle == "mid":
		var at := Dates.to_x(result.goal_date)
		series.append({"id": "today", "kind": "marker", "color": Palette.forecast, "x": at, "y": ChartView.value_at(today.x, today.mid, at),
			"label": "Goal " + Dates.month_text(result.goal_date)})
	for item in series:
		item["visible"] = layers[item.id]
	%Chart.series = series
	var points := PackedFloat64Array(result.goal_x)
	points.append_array(today.x)
	points.append_array(result.real_x)
	points.sort()
	%Chart.snap_points = points
	%Chart.set_time_range(minf(result.goal_x[0], result.real_x[0]), today.x[-1])


# ---------------------------------------------------------------- draggable dates

func _fill_handles() -> void:
	if %Chart._dragging >= 0:
		return
	var handles: Array[Dictionary] = []
	for job in App.book.list("job"):
		if job.end != "" and App.book.may_write("job", job.id):
			handles.append({"id": "end:" + job.id, "x": Dates.to_x(Dates.parse(job.end)), "label": job.name + " ends", "color": Palette.handle})
		if job.start != "" and Dates.parse(job.start) > Dates.today() and App.book.may_write("job", job.id):
			handles.append({"id": "start:" + job.id, "x": Dates.to_x(Dates.parse(job.start)), "label": job.name + " starts", "color": Palette.handle})
	for destination in App.book.list("destination", "order"):
		if destination.open == "date" and App.book.may_write("destination", destination.id):
			handles.append({"id": "open:" + destination.id, "x": Dates.to_x(Dates.parse(destination.open_date)), "label": destination.name + " opens",
				"color": Color(destination.color) if Palette.dark else Color(destination.color).darkened(0.35)})
	%Chart.handles = handles


func _on_handle(id: String, x: float, moving: bool) -> void:
	var part := id.get_slice(":", 0)
	var record := id.substr(part.length() + 1)
	var date := Dates.text(Dates.from_x(x))
	var field: String = {"end": "end", "start": "start", "open": "open_date"}[part]
	var kind := "destination" if part == "open" else "job"
	if moving:
		request(func(source: Dictionary) -> void:
			for item: Dictionary in source[kind]:
				if item.id == record:
					item[field] = date, true)
		return
	var fields := {field: date}
	if kind == "job":
		var job := App.book.fetch("job", record)
		fields = {"start": job.start, "end": job.end}
		fields[field] = date
	else:
		fields["open"] = "date"
	if App.book.fetch(kind, record)[field] != date:
		App.change(kind, record, fields)


# ---------------------------------------------------------------- reading

func _readout(x: float) -> Array:
	if not result.ready:
		return []
	var layers: Dictionary = App.prefs.layers
	var middle: String = "median" if App.prefs.median else "mid"
	var lines := [[Palette.ink, Dates.month_text(Dates.from_x(x))]]
	var real := ChartView.value_at(result.real_x, result.real_y, x)
	if layers.real and not is_nan(real):
		lines.append([Palette.ink, "Real  " + Money.short(real)])
		for index in _checkpoints.size():
			if absf(result.real_x[index] - x) < 0.001:
				lines[0][1] = Dates.text(_checkpoints[index].day)
				if result.has("ranks") and result.ranks[index] >= 0.0:
					lines.append([Palette.faint, "  better than %d%% of plan outcomes" % roundi(result.ranks[index] * 100.0)])
	for entry: Array in [["today", "Forecast  ", Palette.forecast], ["plan", "Plan  ", Palette.plan]]:
		if not result.has(entry[0]):
			continue
		var curve: Dictionary = result[entry[0]]
		var value := ChartView.value_at(curve.x, curve[middle], x)
		if is_nan(value):
			continue
		if layers[entry[0]]:
			lines.append([entry[2], entry[1] + Money.short(value)])
		if layers[entry[0] + "_range"] and not (entry[0] == "today" and result.repeat):
			lines.append([Palette.faint, "  range %s to %s" % [Money.short(ChartView.value_at(curve.x, curve.low, x)), Money.short(ChartView.value_at(curve.x, curve.high, x))]])
		if entry[0] == "today" and layers.goal and not result.repeat:
			lines.append([Palette.faint, "  %d%% chance of being at the goal" % roundi(ChartView.value_at(curve.x, curve.chance, x) * 100.0)])
	if layers.goal:
		lines.append([Palette.good, "Goal  " + Money.short(ChartView.value_at(result.goal_x, result.goal, x))])
	return lines
