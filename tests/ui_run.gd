extends Control
## Drives the real app: presses controls, types into forms, checks the results and saves pictures.
## Run with: Godot --path <project> res://tests/ui_run.tscn -- --data-dir <folder> --pictures <folder>

var main: Control
var failures := 0
var checks := 0
var pictures := ""


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	pictures = arguments[arguments.find("--pictures") + 1] if "--pictures" in arguments else ""
	start.call_deferred()


func start() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	get_window().content_scale_factor = 1.0
	await window(Vector2i(1280, 800))
	await allowance()
	await forecast()
	await purchase()
	await spending()
	await leave_alone()
	await tips()
	await plan()
	await family()
	await phone()
	print("%d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func check(title: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	if not passed:
		failures += 1
	print("ok    " if passed else "FAIL  ", title, "" if passed else "  " + str(detail))


func settle(frames := 5) -> void:
	for index in frames:
		await get_tree().process_frame


func window(wanted: Vector2i) -> void:
	get_window().size = wanted
	await settle(8)


func shell() -> Control:
	return main.get_child(0)


func screen() -> Control:
	return shell().screen


func shot(title: String) -> void:
	if pictures == "":
		return
	await settle(4)
	main.queue_redraw()
	for node in find_children("*", "ChartView", true, false):
		node.refresh()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pictures.path_join(title + ".png"))


func find_button(text: String) -> Button:
	var found: Button = null
	for node in find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and (node.text == text or node.text.strip_edges() == text):
			found = node
	return found


## A real click in the middle of the control.
func click(node: Control) -> void:
	var parent := node.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	if parent != null:
		parent.ensure_control_visible(node)
		await settle(2)
	var at := node.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
	await settle()


func press(text: String) -> void:
	var button := find_button(text)
	if button == null:
		check("there is a button named " + text, false)
		return
	await click(button)


func tab(text: String) -> void:
	await press(text)
	await settle()


func find_hint(text: String) -> Button:
	for node in find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and node.tooltip_text == text:
			return node
	check("there is a button for " + text, false)
	return null


func field_text(label_text: String) -> String:
	for node in form().find_children("*", "Label", true, false):
		if node.text == label_text:
			for edit in node.get_parent().find_children("*", "LineEdit", true, false):
				return edit.text
	return ""


func checked(label_text: String) -> bool:
	for node in form().find_children("*", "CheckBox", true, false):
		if node.text == label_text:
			return node.button_pressed
	return false


func pair_dialog() -> PairDialog:
	for node in App.dialogs.get_children():
		if node is PairDialog and not node.is_queued_for_deletion():
			return node
	return null


func form() -> Form:
	for node in App.dialogs.get_children():
		if node is Form and not node.is_queued_for_deletion():
			return node
	return null


## Fills the field below a label in the open form.
func fill(label_text: String, value: String) -> void:
	for node in form().find_children("*", "Label", true, false):
		if node.text == label_text:
			for edit in node.get_parent().find_children("*", "LineEdit", true, false):
				edit.text = value
				return
	check("the form has a field named " + label_text, false)


func wait_until(ready: Callable, title: String, seconds := 15.0) -> void:
	var started := Time.get_ticks_msec()
	while not ready.call():
		if Time.get_ticks_msec() - started > seconds * 1000.0:
			check(title, false, "timed out")
			return
		await get_tree().process_frame
	print("      %s: %d ms" % [title, Time.get_ticks_msec() - started])


func allowance() -> void:
	await tab("Allowance")
	var before := App.book.list("purchase").size()
	screen().get_node("%QuickAmount").text = "164.35"
	screen().get_node("%QuickText").text = "Groceries"
	await click(screen().get_node("%QuickAdd"))
	check("quick log adds a purchase", App.book.list("purchase").size() == before + 1)
	check("the amount left follows", screen().get_node("%Amount").text == "$835.65", screen().get_node("%Amount").text)
	var start: int = screen().period.start
	check("the period starts on a Saturday", Dates.weekday(start) == 5)
	var entries := [[0, 640, 88.0, "Dinner out"], [1, 700, 42.5, "Pharmacy"], [3, 900, 275.0, "Shoes"], [4, 800, 61.2, "Fuel"]]
	for entry: Array in entries:
		if start + entry[0] <= Dates.today():
			App.book.put("purchase", Book.new_id(), {"cents": roundi(entry[2] * 100), "date": Dates.text(start + entry[0]), "minute": entry[1], "category": entry[3]})
	await settle()
	screen().get_node("%Chart").set_hover(3.5)
	await shot("allowance")
	screen().get_node("%QuickAmount").text = "abc"
	before = App.book.list("purchase").size()
	await click(screen().get_node("%QuickAdd"))
	check("a wrong amount is not logged", App.book.list("purchase").size() == before)
	screen().get_node("%QuickAmount").text = "900"
	await click(screen().get_node("%QuickAdd"))
	check("overspending is shown", screen().get_node("%Total").text.begins_with("over"), screen().get_node("%Total").text)
	await shot("allowance_over")
	await press("Undo")
	check("undo removes the purchase", App.book.list("purchase").size() == before)
	await press("Set up")
	check("the setup form opens", form() != null)
	await shot("form_allowance")
	await press("Cancel")
	check("the form closes", form() == null)


func forecast() -> void:
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "first full forecast")
	await settle()
	var result: Dictionary = screen().result
	print("      goal ", result.goal_date if result.goal_date == Dates.NONE else Dates.text(result.goal_date), " plan ", result.plan_goal_date,
		" runs out ", result.runs_out, " gap ", result.gap, " ranks ", result.ranks)
	check("the gap to the plan is close to the earlier estimate", absf(result.gap.total + 59000.0) < 6000.0, result.gap)
	check("the gap splits into saving and market", absf(result.gap.saving + result.gap.market - result.gap.total) < 0.01)
	check("running out matches the earlier estimate of 20%", absf(result.runs_out - 0.197) < 0.025, result.runs_out)
	check("rank matches the earlier estimate of 36%", absf(result.ranks[-1] - 0.36) < 0.04, result.ranks[-1])
	var chart: ChartView = screen().get_node("%Chart")
	chart.set_hover(2030.5)
	await shot("forecast")
	var old: Dictionary = result
	await click(find_button("401k"))
	await wait_until(func() -> bool: return screen().result != old, "without the 401k")
	check("the total leaves out the 401k", absf(screen().result.real_y[-1] - 700696.0) < 0.01, screen().result.real_y[-1])
	await click(find_button("401k"))
	await wait_until(func() -> bool: return absf(screen().result.real_y[-1] - 1163084.0) < 0.01, "with the 401k again")
	# Drag "Current job ends" with the mouse, two years to the right.
	var handle := chart.handles[0]
	var at := chart.global_position + Vector2(chart.to_screen(handle.x, 1.0).x, chart.size.y / 2.0)
	var target := chart.global_position + Vector2(chart.to_screen(handle.x + 4.0, 1.0).x, chart.size.y / 2.0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	get_viewport().push_input(down, true)
	var previews := 0
	var seen: Dictionary = screen().result
	for step in 20:
		var move := InputEventMouseMotion.new()
		move.position = at.lerp(target, (step + 1) / 20.0)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(move, true)
		await get_tree().process_frame
		await get_tree().process_frame
		if screen().result != seen:
			seen = screen().result
			previews += 1
	check("the forecast follows while dragging", previews >= 3, previews)
	var up := down.duplicate()
	up.pressed = false
	up.position = target
	get_viewport().push_input(up, true)
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "full forecast after the drag")
	check("the job end was saved", App.book.fetch("job", "job").end.begins_with("2031-1"), App.book.fetch("job", "job").end)
	await settle()
	chart.set_hover(NAN)
	App.prefs.layers.plan_range = true
	screen()._fill_chart()
	await shot("forecast_dragged")
	await press("So far")
	chart.set_hover(screen().result.real_x[-1])
	await shot("forecast_so_far")
	App.prefs.layers.plan_range = false
	await press("Undo")
	check("undo restores the job end", App.book.fetch("job", "job").end == "2027-12-01")
	for pace in ["pace", "repeat", "planned"]:
		App.prefs.pace = pace
		var last: Dictionary = screen().result
		screen().request()
		await wait_until(func() -> bool: return screen().result != last, "assumption " + pace)
		print("      goal date with ", pace, ": ", screen().get_node("%Value1").text)
		if pace == "repeat":
			await shot("forecast_repeat")


func purchase() -> void:
	await tab("Purchase")
	await wait_until(func() -> bool: return screen().result.ready, "first purchase result")
	await settle()
	print("      ", screen().get_node("%Loss").text, " ", screen().get_node("%Hint").text)
	await shot("purchase")
	var before: String = screen().get_node("%Loss").text
	await click(find_button("Down payment"))
	await wait_until(func() -> bool: return screen().get_node("%Loss").text != before, "without the down payment")
	await click(find_button("Down payment"))
	await wait_until(func() -> bool: return screen().get_node("%Loss").text == before, "with the down payment")
	check("the sliders start at the purchase itself", screen().what_if.is_empty() and screen()._price_slider.value == 1.0 and absf(screen()._down_slider.value - 0.2) < 0.001)
	for case: Array in [[1.0, 0.0], [1.0, 1.0], [0.5, 0.2]]:
		var last: Dictionary = screen().what_if
		screen()._price_slider.value = case[0]
		screen()._down_slider.value = case[1]
		await wait_until(func() -> bool: return screen().what_if != last and not screen().what_if.is_empty(), "what if " + str(case))
		await get_tree().create_timer(1.0).timeout
		print("      price ", case[0], " down ", case[1], ": ", screen()._price_label.text, " | ", screen()._down_label.text, " | ", screen()._what_if_text.text)
		if case[1] == 1.0:
			await shot("purchase_all_down")
			check("the whole price down leaves nothing per month", "$0 a month" in screen()._down_label.text, screen()._down_label.text)
	await shot("purchase_what_if")
	screen()._price_slider.value = 1.0
	screen()._down_slider.value = 0.2
	await get_tree().create_timer(1.0).timeout
	check("moving the sliders back clears the comparison", screen().what_if.is_empty() and screen()._what_if_text.text == "Move a slider to compare.")
	await press("Edit")
	fill("Price", "30000")
	await shot("form_purchase")
	await press("Save")
	await wait_until(func() -> bool: return screen().item.cents == 3000000 and screen().get_node("%Loss").text != before, "a cheaper car")
	await press("Sleep on it")
	check("the idea is saved and nothing more can be done with it", App.book.list("item").size() == 1 and find_button("Sleep on it") == null)
	check("ideas do not touch the allowance", App.book.list("purchase").all(func(purchase: Dictionary) -> bool: return purchase.charge == "allowance"))
	await settle()


func spending() -> void:
	await tab("Spending")
	var today := Dates.today()
	var this_year := Dates.parts(today).x
	App.book.put("bill", "tax", {"name": "Property tax", "cents": 420000, "unit": "years", "every": 1, "next": "%d-11-10" % this_year, "area": "tax"})
	App.book.put("bill", "trip", {"name": "Grandparents", "cents": 250000, "unit": "once", "next": Dates.text(today), "area": "travel"})
	await settle()
	check("planned expenses are listed", screen().view.due.size() == 2, screen().view.due.size())
	await click(find_hint("Log a payment for Property tax"))
	check("the planned amount is filled in", field_text("Amount") == "4200" and field_text("What for") == "Property tax", field_text("Amount"))
	fill("Amount", "4,315.20")
	fill("Date paid", "%d-11-12" % this_year)
	await shot("form_payment")
	await press("Save")
	check("the real amount counts", screen().view.outside[2] == 431520, screen().view.outside)
	check("and belongs to the plan", screen().view.due[0].spent == 431520 or screen().view.due[1].spent == 431520)
	for amount in ["640", "425"]:
		await click(find_hint("Log a payment for Grandparents"))
		fill("Amount", amount)
		await press("Save")
	check("a trip collects several payments", screen().view.outside[2] == 431520 + 106500, screen().view.outside)
	await press("Log a payment")
	fill("What for", "Dentist")
	fill("Amount", "330")
	await press("Save")
	check("unplanned payments work too", screen().view.payments.size() == 4 and screen().view.outside[2] == 431520 + 106500 + 33000)
	await shot("spending")
	var week: Dictionary = Budget.period_at(App.book.list("allowance", "from"), today)
	check("large payments stay out of the allowance", App.book.list("purchase").filter(func(purchase: Dictionary) -> bool: return purchase.charge == "allowance" and Dates.parse(purchase.date) >= week.start).all(func(purchase: Dictionary) -> bool: return purchase.cents < 100000))
	await press("<")
	check("other years can be opened", screen().get_node("%Year").text == str(this_year - 1))
	await press(">")
	# A large purchase logged in the wrong place moves over.
	App.book.put("purchase", "wrong", {"cents": 5000000, "date": Dates.text(today), "category": "car", "charge": "allowance"})
	await tab("Allowance")
	check("a wrong purchase ruins the week", screen().get_node("%Total").text.begins_with("over"))
	App.book.put("purchase", "wrong", {"charge": "outside", "due": ""})
	await settle()
	check("moved outside, the week is fine again", not screen().get_node("%Total").text.begins_with("over"))
	App.book.remove("purchase", "wrong")
	# Trips from older versions become planned expenses together with their payments.
	App.book.put("trip", "old", {"name": "Old trip", "cents": 90000, "from": "2026-08-01", "to": "2026-08-09", "yearly": true})
	App.book.put("purchase", "flight", {"cents": 30000, "date": "2026-07-02", "category": "Flight", "charge": "trip:old"})
	var book_id: String = App.prefs.book
	App.open_book(book_id)
	var converted := App.book.fetch("bill", "old")
	var flight := App.book.fetch("purchase", "flight")
	check("an old trip becomes a planned expense", App.book.list("trip").is_empty() and converted.name == "Old trip" and converted.unit == "years" and converted.area == "travel" and converted.next == "2026-08-01", converted)
	check("and keeps its payment", flight.charge == "bill:old" and flight.due == "2026-08-01" and flight.cents == 30000, flight)
	App.book.commit([{"k": "bill", "r": "old", "f": {}, "del": true}, {"k": "purchase", "r": "flight", "f": {}, "del": true}])


func leave_alone() -> void:
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "forecast")
	var goal := App.book.export_records()
	var before: Dictionary = screen().result
	await click(find_button("Leave savings alone"))
	await wait_until(func() -> bool: return screen().result != before, "savings left alone")
	await settle()
	var alone: Dictionary = screen().result
	check("untouched savings end higher", alone.today.mid[-1] > before.today.mid[-1] * 2.0, [alone.today.mid[-1], before.today.mid[-1]])
	check("the original plan follows the switch", alone.plan.mid[-1] > before.plan.mid[-1] * 2.0)
	check("the balance today is the same", alone.real_y == before.real_y and absf(alone.today.mid[0] - before.today.mid[0]) < 0.01)
	print("      goal ", screen().get_node("%Value1").text, ", ", screen().get_node("%Value3").text)
	await shot("forecast_alone")
	await click(find_button("Leave savings alone"))
	await wait_until(func() -> bool: return screen().result.today.mid == before.today.mid, "savings used again")
	check("the switch changes nothing in the book", App.book.export_records() == goal)


func tips() -> void:
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "forecast for the tips")
	await settle()
	var missing := []
	for node in shell().find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and node.tooltip_text == "" and not node is OptionButton:
			missing.append(node.text)
	check("every button on the forecast is explained", missing.is_empty(), missing)
	check("chart lines are explained", screen().get_node("%Chart")._get_tooltip(Vector2(screen().get_node("%Chart").to_screen(screen().get_node("%Chart").handles[0].x, 1.0).x, 200)) != "")
	var used := FileAccess.get_file_as_string("res://ui/parts/help.gd")
	check("no line of a tip is too long", Array(Help.TEXTS.values()).all(func(text: String) -> bool: return Array(Help.break_lines(text).split("\n")).all(func(line: String) -> bool: return line.length() <= 60)), used.length())
	get_viewport().gui_embed_subwindows = true
	var target := find_button("Leave savings alone")
	for step in 3:
		var motion := InputEventMouseMotion.new()
		motion.position = target.get_global_rect().get_center() + Vector2(step, 0)
		motion.global_position = motion.position
		motion.relative = Vector2(1, 0)
		get_viewport().push_input(motion, true)
		await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout
	await shot("tooltip")
	App.prefs.tips = false
	await tab("Forecast")
	check("the texts can be switched off", find_button("Leave savings alone").tooltip_text == "")
	App.prefs.tips = true


func plan() -> void:
	await tab("Plan")
	await shot("plan")
	# The imported balances are from 2026-12-24; report today's so the test does not depend on the date.
	App.book.put("checkpoint", App.book.list("checkpoint", "date")[-1].id, {"date": Dates.text(Dates.today())})
	await settle()
	await click(find_hint("Add money to Brokerage"))
	fill("Amount", "3,500")
	await shot("form_deposit")
	await press("Save")
	check("money is logged for one account", App.book.list("deposit").size() == 1 and App.book.list("deposit")[0].dest == "brokerage" and App.book.list("deposit")[0].cents == 350000)
	check("money added after today's report shows in the total", Reality.balance_on(screen()._ledger(), "brokerage", Dates.today()) == 65400000, Reality.balance_on(screen()._ledger(), "brokerage", Dates.today()))
	await click(find_hint("Report the balance of Brokerage"))
	fill("Balance", "655,000")
	await press("Save")
	check("a balance reported later the same day includes it", Reality.balance_on(screen()._ledger(), "brokerage", Dates.today()) == 65500000, Reality.balance_on(screen()._ledger(), "brokerage", Dates.today()))
	await press("Undo")
	check("undo brings back both", Reality.balance_on(screen()._ledger(), "brokerage", Dates.today()) == 65400000, Reality.balance_on(screen()._ledger(), "brokerage", Dates.today()))
	await click(find_hint("Add money to 401k"))
	check("a 401k expects automatic deposits by itself", checked("Planned paycheck deposits also arrive by themselves"))
	fill("Amount", "0")
	await press("Save")
	check("an empty amount is refused", form() != null and App.book.list("deposit").size() == 1)
	await press("Cancel")
	App.book.put("deposit", App.book.list("deposit")[0].id, {"date": Dates.text(Dates.today() + 10)})
	await settle()
	await shot("plan_balances")
	var books: Dictionary = screen()._ledger()
	check("the balance includes the logged money", Reality.balance_on(books, "brokerage", Dates.today() + 10) == 65400000, Reality.balance_on(books, "brokerage", Dates.today() + 10))
	await click(find_hint("Report the balance of HYSA"))
	fill("Balance", "51,000")
	fill("Date", Dates.text(Dates.today() + 20))
	await shot("form_report")
	await press("Save")
	check("a balance is reported for one account only", App.book.list("checkpoint").size() == 5 and App.book.list("checkpoint", "date")[-1].balances == {"hysa": 5100000}, App.book.list("checkpoint", "date")[-1])
	await click(find_hint("Report the balance of HYSA"))
	fill("Balance", "51,500")
	fill("Date", Dates.text(Dates.today() + 20))
	await press("Save")
	check("a second report on that day replaces the first", App.book.list("checkpoint").size() == 5 and Reality.balance_on(screen()._ledger(), "hysa", Dates.today() + 20) == 5150000)
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "forecast after separate entries")
	check("the forecast starts from the new total", absf(screen().result.real_y[-1] - (51500.0 + 654000.0 + 462388.0)) < 0.01, screen().result.real_y[-1])
	await tab("Plan")
	await press("Edit goal")
	for node in form().find_children("*", "OptionButton", true, false):
		node.select(1)
		node.item_selected.emit(1)
	await settle()
	fill("Yearly passive income", "70000")
	await press("Save")
	check("an income of $70,000 at 3.5% needs $2,000,000", absf(PlanInput.goal_amount(App.book.fetch("goal")) - 2000000.0) < 0.01, App.book.fetch("goal"))
	await press("Add planned expense")
	fill("Name", "Car insurance")
	fill("Amount each time", "640")
	for node in form().find_children("*", "OptionButton", true, false):
		for index in node.item_count:
			if node.get_item_metadata(index) is String and node.get_item_metadata(index) == "months":
				node.select(index)
				node.item_selected.emit(index)
	await settle()
	fill("Number of weeks, months or years between payments", "6")
	fill("First date", "2027-02-12")
	await shot("form_planned")
	await press("Save")
	check("a planned expense is added", App.book.list("bill").size() == 3 and App.book.list("bill").any(func(bill: Dictionary) -> bool: return bill.cents == 64000 and bill.unit == "months" and bill.every == 6), App.book.list("bill"))
	await press("Add job")
	await shot("form_job")
	await press("Cancel")
	await press("Allocation")
	await shot("allocation")
	await press("Cancel")
	var parts := AllocationEditor.rebalance({"a": 0.5, "b": 0.3, "c": 0.2}, {"b": true}, "a", 0.6)
	check("allocation keeps the locked share and the total", is_equal_approx(parts.b, 0.3) and is_equal_approx(parts.a + parts.b + parts.c, 1.0) and is_equal_approx(parts.a, 0.6), parts)
	var cents := AllocationEditor.split(490001, {"a": 1.0 / 3, "b": 1.0 / 3, "c": 1.0 / 3})
	check("allocation adds up to the cent", cents.a + cents.b + cents.c == 490001)
	await tab("Allowance")
	await shot("allowance_bills")


func family() -> void:
	App.sync.bind_address = "127.0.0.1"
	App.sync.port = 48941
	App.sync.find_port = 48942
	await press("Sync")
	check("Sync on a private book leads to the Family tab", screen().title() == "Family" and not App.sync.on)
	await press("Share this book")
	fill("Your name", "Pat")
	await press("Save")
	check("the book is shared and this app is the master", App.book.meta.mode == "master" and App.book.me().name == "Pat", App.book.meta)
	check("sharing cannot be half undone", not App.book.can_undo() and App.book.me().role == "owner")
	await press("Add a person")
	fill("Name", "Ben")
	await shot("form_member")
	await press("Save")
	await settle()
	check("adding a person opens the invitation", pair_dialog() != null and App.sync.inviting != "" and App.sync.on)
	await shot("pair_waiting")
	App.sync.pairing = {"guest": 5, "key": "ab".repeat(32), "device": "Pixel 9", "part": "", "number": "482 913", "state": "number"}
	App.sync.pairing_changed.emit()
	await shot("pair_number")
	check("the number and both answers are shown", find_button("Yes, they match") != null and find_button("No") != null)
	await press("Yes, they match")
	check("yes registers the device", App.sync.pairing.state == "accepted")
	App.sync.stop_inviting()
	App.sync.start_inviting(App.sync.inviting)
	await press("Use a code instead")
	check("the code is still available", form() != null and form().get_node("%Title").text == "Invite for Ben", form())
	await shot("form_invite")
	await press("Copy")
	check("the copied invite can be read", Invite.read(DisplayServer.clipboard_get()).has("pin"), DisplayServer.clipboard_get())
	App.sync.set_on(false)
	await settle()
	await press("Sync")
	check("Sync stays down and listens", App.sync.on and App.sync.status == "Waiting for others", [App.sync.status, App.sync.problem])
	await shot("family")
	await press("Sync")
	check("Sync is up again", not App.sync.on)
	App.prefs.theme = "light"
	Palette.use(false)
	RenderingServer.set_default_clear_color(Palette.back)
	main.theme = Palette.make_theme()
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "light forecast")
	await shot("light_forecast")
	await tab("Allowance")
	await shot("light_allowance")
	Palette.use(true)
	RenderingServer.set_default_clear_color(Palette.back)
	main.theme = Palette.make_theme()
	# What Ben would see without savings access.
	for member in App.book.list("member"):
		if member.name == "Ben":
			App.book.meta.member_id = member.id
			App.book.meta.mode = "joined"
	App.book_changed.emit(["member"])
	await settle(8)
	check("the Forecast tab is absent without savings access", find_button("Forecast") == null)
	await tab("Purchase")
	await settle()
	check("the simple planner shows a loss", screen().result.ready and screen().get_node("%Loss").text.begins_with("-$"), screen().get_node("%Loss").text)
	check("and no savings chart", not screen().get_node("%SavingsChart").visible)
	await shot("purchase_simple")
	App.book.meta.mode = "private"
	App.book_changed.emit(["member"])
	await settle(8)


func phone() -> void:
	await window(Vector2i(412, 860))
	check("the narrow window uses the phone layout", App.phone)
	await tab("Allowance")
	await shot("phone_allowance")
	await tab("Spending")
	await shot("phone_spending")
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready, "phone forecast")
	await shot("phone_forecast")
	await tab("Purchase")
	await wait_until(func() -> bool: return screen().result.ready, "phone purchase")
	await shot("phone_purchase")
	PairDialog.open()
	await settle()
	check("a phone can look for a master", pair_dialog() != null and pair_dialog()._pairing.state == "looking")
	pair_dialog()._pairing.number = "482 913"
	pair_dialog()._pairing.family = "Our savings"
	pair_dialog()._pairing._set_state("number")
	await shot("phone_pair")
	await press("Close")
	await tab("Plan")
	await shot("phone_plan")
	await press("Edit goal")
	await shot("phone_form")
	await press("Cancel")
	for node in find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and node.get_global_rect().end.x > 413.0 and not node.get_parent() is ScrollContainer and not node is ScrollBar:
			check("nothing is wider than the phone", false, [node.get_path(), node.get_global_rect()])
			break
