extends "res://tests/ui_run.gd"
## Takes the pictures of the user guide with a made-up family. First import tests/sample_family.json, then run
## Godot --path <project> res://tests/manual_pictures.tscn -- --data-dir <folder> --pictures <folder>


func start() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	get_window().content_scale_factor = 1.0
	App.sync.bind_address = "127.0.0.1"
	App.sync.port = 48941
	App.sync.find_port = 48942
	App.prefs.theme = "dark"
	await window(Vector2i(1280, 800))
	prepare()
	await settle(8)
	await allowance_pictures()
	await plan_pictures()
	await forecast_pictures()
	await purchase_pictures()
	await family_pictures()
	await phone_pictures()
	print("pictures taken, problems: ", failures)
	get_tree().quit(1 if failures > 0 else 0)


func picture(title: String) -> void:
	shell().get_node("%Notice").hide()
	for node in find_children("*", "Label", true, false):
		# The real address of this computer does not belong in the guide.
		for address: String in Sync.addresses():
			if address in node.text:
				node.text = "192.168.1.20"
	await shot(title)


func prepare() -> void:
	App.sync.share("Alex", "Miller family")
	var alex: String = App.book.meta.member_id
	var now := Time.get_unix_time_from_system()
	App.prefs["synced"] = int(now) - 1500
	Storage.write_safely(App.sync._file("devices.json"), JSON.stringify({"a": {"member": "sam", "last": now, "sees": ""}, "b": {"member": "kim", "last": now - 86400.0, "sees": ""}}))
	App.book.put("member", "sam", {"name": "Sam", "role": "editor", "savings": true, "color": Palette.MEMBER_COLORS[1]})
	App.book.put("member", "kim", {"name": "Kim", "role": "member", "savings": false, "color": Palette.MEMBER_COLORS[4]})
	var today := Dates.today()
	var start: int = Budget.period_at(App.book.list("allowance", "from"), today).start
	var week := [[0, 640, 142.3, "Groceries", alex], [1, 1130, 64.0, "Dinner out", "sam"], [2, 720, 38.9, "Pharmacy", "kim"],
		[3, 1015, 189.0, "Winter shoes", "sam"], [4, 800, 57.4, "Fuel", alex], [5, 560, 96.2, "Groceries", "kim"], [6, 500, 40.0, "Cinema", "kim"]]
	for entry: Array in week:
		if start + entry[0] <= today:
			App.book.put("purchase", Book.new_id(), {"cents": roundi(entry[2] * 100), "date": Dates.text(start + entry[0]), "minute": entry[1], "category": entry[3], "member": entry[4]})
	var this_year := Dates.parts(today).x
	for entry: Array in [["tax", "Property tax", 3800, "years", 1, "-10-15", "tax"], ["insurance", "Car insurance", 640, "months", 6, "-02-10", "insurance"],
			["registration", "Car registration", 180, "years", 1, "-05-20", "car"], ["visit", "Grandparents", 2500, "years", 1, "-07-04", "travel"], ["roof", "Roof repair", 1500, "once", 1, "-12-28", "home"]]:
		App.book.put("bill", entry[0], {"name": entry[1], "cents": entry[2] * 100, "unit": entry[3], "every": entry[4], "next": str(this_year) + entry[5], "area": entry[6]})
	# Everyday purchases over the year, so that the year view has something to show.
	var random := RandomNumberGenerator.new()
	random.seed = 4
	var day := Dates.from_parts(this_year, 3, 7)
	while day < start:
		App.book.put("purchase", Book.new_id(), {"cents": random.randi_range(80000, 108000), "date": Dates.text(day + 2), "category": "Groceries and more", "member": alex})
		day += 7
	for entry: Array in [["-10-14", 392500, "Property tax", "tax", "bill:tax", "-10-15", alex], ["-02-09", 64000, "Car insurance", "insurance", "bill:insurance", "-02-10", alex],
			["-08-10", 66800, "Car insurance", "insurance", "bill:insurance", "-08-10", alex], ["-05-18", 18000, "Car registration", "car", "bill:registration", "-05-20", "sam"],
			["-05-30", 64000, "Flights", "travel", "bill:visit", "-07-04", alex], ["-07-06", 118500, "Hotel", "travel", "bill:visit", "-07-04", "sam"],
			["-09-03", 43000, "Dentist", "medical", "outside", "", "sam"], ["-11-21", 28900, "Winter tires", "car", "outside", "", alex]]:
		App.book.put("purchase", Book.new_id(), {"date": str(this_year) + entry[0], "cents": entry[1], "category": entry[2], "area": entry[3], "charge": entry[4],
			"due": "" if entry[5] == "" else str(this_year) + entry[5], "member": entry[6]})
	App.book.put("deposit", Book.new_id(), {"dest": "brokerage", "cents": 200000, "date": Dates.text(today - 5)})


func allowance_pictures() -> void:
	shell()._open("Allowance")
	await settle()
	screen().get_node("%Chart").set_hover(3.6)
	await picture("allowance")
	await click(entry_named("Winter shoes"))
	await picture("purchase_form")
	await press("Cancel")
	await press("Set up")
	await picture("allowance_setup")
	await press("Cancel")
	await tab("Spending")
	screen().get_node("%Chart").set_hover(Dates.to_x(Dates.today() - 100))
	await picture("spending")
	await click(find_hint("Log a payment for Roof repair"))
	await picture("log_payment")
	await press("Cancel")


## Rows in lists are buttons without text; their labels are inside.
func entry_named(text: String) -> Button:
	for node in find_children("*", "Label", true, false):
		if text in node.text and node.is_visible_in_tree() and node.get_parent().get_parent() is Button:
			return node.get_parent().get_parent()
	check("there is an entry " + text, false)
	return null


func plan_pictures() -> void:
	await tab("Plan")
	await picture("plan")
	await click(find_hint("Add money to Brokerage"))
	fill("Amount", "2,000")
	await picture("add_money")
	await press("Cancel")
	await click(find_hint("Report the balance of Brokerage"))
	await picture("report_balance")
	await press("Cancel")
	await press("Add planned expense")
	fill("Name", "Property tax")
	fill("Amount each time", "3,800")
	await picture("planned_expense")
	await press("Cancel")
	await press("Edit goal")
	await picture("goal")
	await press("Cancel")
	await press("Allocation")
	await picture("allocation")
	await press("Cancel")


func forecast_pictures() -> void:
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "forecast")
	await settle()
	print("      goal ", screen().get_node("%Value1").text, " ", screen().get_node("%Note1").text, " | ", screen().get_node("%Name2").text, " ", screen().get_node("%Value2").text, " ", screen().get_node("%Note2").text, " | ", screen().get_node("%Value3").text)
	screen().get_node("%Chart").set_hover(2032.5)
	await picture("forecast")
	App.prefs.layers.plan_range = true
	screen()._build_options()
	screen()._fill_chart()
	await press("So far")
	screen().get_node("%Chart").set_hover(Dates.to_x(Dates.parse("2026-12-05")))
	await picture("forecast_so_far")
	App.prefs.layers.plan_range = false
	screen()._build_options()
	App.prefs.alone = true
	screen().request()
	await get_tree().create_timer(2.0).timeout
	await press("All")
	screen().get_node("%Chart").set_hover(NAN)
	screen()._build_options()
	await picture("forecast_alone")
	App.prefs.alone = false


func purchase_pictures() -> void:
	await tab("Purchase")
	screen().item.merge({"cents": 3000000, "down": 600000}, true)
	screen().refresh()
	await get_tree().create_timer(2.0).timeout
	screen()._price_slider.value = 0.6
	await wait_until(func() -> bool: return not screen().what_if.is_empty(), "what if")
	await get_tree().create_timer(1.0).timeout
	print("      ", screen().get_node("%Loss").text, " | ", screen()._what_if_text.text)
	await picture("purchase")


func family_pictures() -> void:
	await tab("Family")
	await picture("family")
	await click(entry_named("Kim"))
	await picture("person")
	await press("Invite a device")
	App.sync.pairing = {"guest": 5, "key": "ab".repeat(32), "device": "Kim's phone", "part": "", "number": "482 913", "state": "number"}
	App.sync.pairing_changed.emit()
	await picture("pair")
	await press("Close")


func phone_pictures() -> void:
	await window(Vector2i(412, 860))
	shell()._open("Allowance")
	await settle()
	await picture("phone_allowance")
	await tab("Spending")
	await picture("phone_spending")
	await tab("Forecast")
	await wait_until(func() -> bool: return screen().result.ready and not screen().result.preview, "phone forecast")
	await picture("phone_forecast")
	await tab("Family")
	PairDialog.open()
	await settle()
	pair_dialog()._pairing.number = "482 913"
	pair_dialog()._pairing.family = "Miller family"
	pair_dialog()._pairing._set_state("number")
	await picture("phone_pair")
	await press("Close")
