extends SceneTree
## Run with: Godot --headless --path <project> --script res://tests/run_tests.gd

var failures := 0
var checks := 0


func _initialize() -> void:
	var folder := OS.get_user_data_dir() + "/test_" + str(OS.get_process_id())
	test_dates()
	test_budget()
	test_storage(folder)
	test_owner(folder)
	test_merge(folder)
	test_simulator()
	test_purchase()
	test_reality()
	test_invite()
	test_pairing()
	test_year()
	test_leave_alone()
	remove_folder(folder)
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(title: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	if not passed:
		failures += 1
		print("FAIL  ", title, "  ", detail)
	else:
		print("ok    ", title)


func remove_folder(path: String) -> void:
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + name)
	for name in DirAccess.get_directories_at(path):
		remove_folder(path + "/" + name)
	DirAccess.remove_absolute(path)


func test_dates() -> void:
	var good := true
	var day := Dates.from_parts(1990, 1, 1)
	for step in 25000:
		var p := Dates.parts(day + step)
		good = good and Dates.from_parts(p.x, p.y, p.z) == day + step and Dates.parse(Dates.text(day + step)) == day + step
		good = good and Dates.from_x(Dates.to_x(day + step)) == day + step
	check("dates convert both ways for 68 years", good)
	check("epoch", Dates.parse("1970-01-01") == 0)
	check("weekday of 2026-12-26 is Saturday", Dates.weekday(Dates.parse("2026-12-26")) == 5)
	check("impossible date is refused", Dates.parse("2027-02-29") == Dates.NONE)
	check("31 January plus a month", Dates.text(Dates.add_months(Dates.parse("2027-01-31"), 1)) == "2027-02-28")
	check("money parses", Money.parse("$1,234.5") == 123450 and Money.parse("abc") == Money.INVALID and Money.parse("") == Money.INVALID)
	check("money prints", Money.full(123456789) == "$1,234,567.89" and Money.full(-5000) == "-$50")


func setup(fields: Dictionary) -> Dictionary:
	var result := Schema.defaults("allowance")
	result.merge(fields, true)
	return result


func test_budget() -> void:
	var weekly: Array[Dictionary] = [setup({"from": "2026-01-03"})]
	var period := Budget.period_at(weekly, Dates.parse("2026-12-24"))
	check("week runs Saturday to Friday", Dates.text(period.start) == "2026-12-19" and Dates.text(period.end - 1) == "2026-12-25")
	for case: Dictionary in [{"period": "week", "start_day": 5}, {"period": "month", "start_day": 31}, {"period": "month", "start_day": 1},
			{"period": "two_weeks", "anchor": "2026-01-10"}, {"period": "days", "days": 10, "anchor": "2026-01-03"}]:
		var fields := case.duplicate()
		fields["from"] = "2026-01-03"
		var setups: Array[Dictionary] = [setup(fields), setup({"from": "2028-02-16", "cents": 434800, "period": "month", "start_day": 29})]
		var day := Dates.parse("2026-01-03")
		var end := Dates.parse("2029-06-01")
		var good := true
		var current := Budget.period_at(setups, day)
		while day < end:
			var here := Budget.period_at(setups, day)
			good = good and here.start <= day and day < here.end
			if here.start != current.start:
				good = good and here.start == current.end
				current = here
			day += 1
		check("every day belongs to one period: " + str(case), good)
	var changed: Array[Dictionary] = [setup({"from": "2026-01-03"}), setup({"from": "2026-12-22", "period": "month", "start_day": 1, "cents": 434800})]
	var cut := Budget.period_at(changed, Dates.parse("2026-12-21"))
	check("an interrupted week is cut and reduced", cut.end - cut.start == 3 and cut.cents == roundi(100000 * 3 / 7.0), cut)
	var bill := Schema.defaults("bill")
	bill.merge({"cents": 60000, "every": 6, "unit": "months", "next": "2026-08-31"}, true)
	var due := Budget.bill_days(bill, Dates.parse("2026-01-01"), Dates.parse("2028-01-01"))
	check("half-yearly bill dates", due.size() == 3 and Dates.text(due[1]) == "2027-02-28" and Dates.text(due[2]) == "2027-08-31")
	check("half-yearly bill per year", is_equal_approx(Budget.yearly_bill(bill), 120000.0))
	var purchases: Array[Dictionary] = []
	for entry: Array in [["2026-12-19", 16400], ["2026-12-21", 90000], ["2026-12-22", 1]]:
		purchases.append({"id": str(purchases.size()), "date": entry[0], "minute": 600, "cents": entry[1]})
	var chart := Budget.burndown(100000, 7.0, purchases, Dates.parse("2026-12-19"), 5.0)
	var states := {}
	for part: Array in chart.parts:
		states[part[4]] = true
	check("overspend adds up to the cent", chart.left == 100000 - 16400 - 90000 - 1)
	check("burndown shows good, behind and over", states.size() == 3, states)
	check("burndown ends now", chart.parts[-1][2] == 5.0)


func test_storage(folder: String) -> void:
	var path := folder + "/a"
	var book := Book.open(path)
	check("purchase is accepted", book.put("purchase", "p1", {"cents": 1234, "date": "2026-12-24", "category": "Food"}) == "")
	check("wrong amount is refused", book.put("purchase", "p2", {"cents": 12.5}) != "" and not book.has("purchase", "p2"))
	check("unknown field is refused", book.put("purchase", "p2", {"oops": 1}) != "")
	book.put("purchase", "p1", {"cents": 2000})
	book.undo()
	check("undo restores the amount", book.fetch("purchase", "p1").cents == 1234)
	book.undo()
	check("undo removes a new record", not book.has("purchase", "p1"))
	book.put("purchase", "p3", {"cents": 777, "date": "2026-12-24"})
	book.storage.close()
	var again := Book.open(path)
	check("data survives a crash without closing", again.fetch("purchase", "p3").cents == 777 and typeof(again.fetch("purchase", "p3").cents) == TYPE_INT)
	again.close()
	var file := FileAccess.open(path + "/journal.jsonl", FileAccess.READ_WRITE)
	file.seek_end()
	file.store_string('{"id":"half","k":"purch')
	file.close()
	var third := Book.open(path)
	check("a half-written change is ignored", third.fetch("purchase", "p3").cents == 777)
	third.put("purchase", "p4", {"cents": 5, "date": "2026-12-24"})
	third.close()
	DirAccess.remove_absolute(path + "/snapshot.json")
	var fourth := Book.open(path)
	check("the snapshot can be rebuilt", fourth.fetch("purchase", "p4").cents == 5 and fourth.fetch("purchase", "p3").cents == 777)
	for index in 450:
		fourth.put("purchase", "many%d" % index, {"cents": index, "date": "2026-12-24"})
	fourth.storage.close()
	var fifth := Book.open(path)
	check("450 purchases are kept", fifth.list("purchase").size() == 452)
	var copy := Book.open(folder + "/copy")
	check("export and import", copy.import_records(JSON.parse_string(JSON.stringify(fifth.export_records()))) == "" and copy.list("purchase").size() == 452)
	copy.close()
	fifth.close()


func test_owner(folder: String) -> void:
	var book := Book.open(folder + "/owner")
	book.put("member", "pat", {"name": "Pat", "role": "owner"})
	book.meta.merge({"mode": "master", "member_id": "pat"}, true)
	check("the only owner cannot be removed", book.remove("member", "pat") != "" and book.has("member", "pat"))
	check("not by undo either", book.undo() != "" and book.has("member", "pat"))
	check("nor become a member", book.put("member", "pat", {"role": "member"}) != "")
	check("other changes to the owner work", book.put("member", "pat", {"name": "Patricia"}) == "")
	book.put("member", "anna", {"name": "Anna", "role": "owner"})
	check("with two owners one can go", book.put("member", "pat", {"role": "member"}) == "")
	book.close()


func test_merge(folder: String) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var operations := []
	for index in 200:
		var fields := {}
		if random.randf() < 0.6:
			fields["cents"] = random.randi_range(0, 9999)
		if random.randf() < 0.5:
			fields["note"] = "n%d" % index
		if random.randf() < 0.3:
			fields["date"] = "2026-12-%02d" % random.randi_range(1, 31)
			fields["minute"] = random.randi_range(0, 1439)
		operations.append({"id": "op%03d" % index, "k": "purchase", "r": "r%d" % random.randi_range(0, 5), "f": fields,
			"t": random.randi_range(1, 60), "by": "", "s": index + 1, "g": "", "del": random.randf() < 0.1})
	var results := []
	for attempt in 4:
		var book := Book.open(folder + "/merge%d" % attempt)
		var order := operations.duplicate(true)
		if attempt > 0:
			seed(attempt)
			order.shuffle()
		book.receive(order)
		book.receive(order.slice(0, 50))
		results.append(JSON.stringify(book.export_records(), "", true))
		book.close()
	check("any order and duplicates give the same result", results[0] == results[1] and results[1] == results[2] and results[2] == results[3])
	var pair := Book.open(folder + "/pair")
	pair.receive([{"id": "b", "k": "goal", "r": "goal", "f": {"cents": 200, "mode": "amount", "prices_of": "2026-01-01"}, "t": 20.0, "by": "", "s": 0, "g": ""}])
	pair.receive([{"id": "a", "k": "goal", "r": "goal", "f": {"cents": 100, "mode": "income", "rate": 0.04}, "t": 10.0, "by": "", "s": 0, "g": ""}])
	var goal := pair.fetch("goal")
	check("the latest edit wins, per group", goal.cents == 200 and goal.mode == "amount" and goal.rate == 0.04)
	pair.close()


## The settings of fi_goal.py: independent markets, 3 years of contributions, 3.0% withdrawal rate.
func python_source(mode: String) -> Dictionary:
	var source := {"allowance": [] as Array[Dictionary], "bill": [] as Array[Dictionary], "trip": [] as Array[Dictionary], "person": [] as Array[Dictionary]}
	for kind in Schema.SINGLE:
		source[kind] = [Schema.defaults(kind)]
	source.goal[0].merge({"mode": "income", "cents": 7000000, "rate": 0.03}, true)
	source.breaks[0].mode = mode
	source["destination"] = []
	for entry: Array in [["hysa", 0.033, 0.005, "always"], ["brokerage", 0.10, 0.15, "always"], ["401k", 0.10, 0.15, "date"]]:
		var destination := Schema.defaults("destination")
		destination.merge({"id": entry[0], "mean": entry[1], "volatility": entry[2], "open": entry[3], "open_date": "2199-01-01"}, true)
		source.destination.append(destination)
	var job := Schema.defaults("job")
	job.merge({"id": "job", "start": "2020-01-01", "end": "2028-12-01", "contributions": {
		"hysa": {"bonus": 100000, "bonus_month": 7}, "brokerage": {"paycheck": 350000, "bonus": 3900000, "bonus_month": 7},
		"401k": {"paycheck": 140000, "bonus": 700000, "bonus_month": 7}}}, true)
	source["job"] = [job]
	return source


const START_BALANCES := {"hysa": 4000000, "brokerage": 50000000, "401k": 40000000}


func test_simulator() -> void:
	var start := Dates.parse("2025-12-01")
	for case: Array in [["savings", 18.83, 1351000.0, 7771000.0], ["covered", 8.83, 2765000.0, 10536000.0]]:
		var input := PlanInput.build(python_source(case[0]), start, START_BALANCES)
		input.market = PackedInt32Array([0, 1, 2])
		input.markets = 3
		var began := Time.get_ticks_msec()
		var result := Simulator.run(input, 10000)
		var simulated := Time.get_ticks_msec()
		var curves := result.summarize(["hysa", "brokerage", "401k"])
		var finished := Time.get_ticks_msec()
		Simulator.run(input, 10000)
		print("      timing: first run %d ms, statistics %d ms, repeat run %d ms" % [simulated - began, finished - simulated, Time.get_ticks_msec() - finished])
		var years := Simulator.crossing(curves.mid, input.goal) / 12.0
		check("goal year matches fi_goal.py, " + case[0], absf(years - case[1]) < 0.45, years)
		check("5%% and 95%% after 14.5 years match, %s" % case[0], absf(curves.low[174] / case[2] - 1.0) < 0.05 and absf(curves.high[174] / case[3] - 1.0) < 0.05,
			[curves.low[174], curves.high[174]])
	var still := PlanInput.build(python_source("savings"), start, START_BALANCES, {"still": true})
	var flat := Simulator.run(still, 250).summarize(["brokerage"])
	var expected := 500000.0
	for month in 12:
		expected = expected * exp(0.10 / 12.0) + 3500.0 * 26.0 / 12.0 + (39000.0 if month == 7 else 0.0)
	check("without volatility the first year equals a hand calculation", absf(flat.mid[12] - expected) < 1.0, [flat.mid[12], expected])
	var endless := python_source("savings")
	endless.job[0].end = ""
	var split := endless.duplicate(true)
	split.job[0].end = "2027-03-10"
	split.job.append(split.job[0].duplicate(true))
	split.job[1].merge({"id": "next", "start": "2027-03-10", "end": ""}, true)
	var one := PlanInput.build(endless, start, START_BALANCES)
	var two := PlanInput.build(split, start, START_BALANCES)
	var same: bool = one.need == two.need
	for index in one.inflow.size():
		same = same and absf(one.inflow[index] - two.inflow[index]) < 0.01
	check("a break of zero length changes nothing", same)
	var shared := python_source("savings")
	shared.job[0].end = ""
	shared.job[0].merge({"covers_all": false, "covers": 3500000}, true)
	shared.job.append(shared.job[0].duplicate(true))
	shared.job[1].merge({"id": "partner", "end": "2026-12-01", "contributions": {}}, true)
	shared.settings[0].inflation = 0.0
	var pair := PlanInput.build(shared, start, START_BALANCES)
	check("two half incomes cover everything, one covers half", absf(pair.need[5]) < 0.01 and absf(pair.need[20] - 35000.0 / 12.0) < 0.01, [pair.need[5], pair.need[20]])
	var income := Schema.defaults("goal")
	income.merge({"mode": "income", "cents": 8050000, "rate": 0.035}, true)
	check("$80,500 a year at 3.5% needs $2.3M", absf(PlanInput.goal_amount(income) - 2300000.0) < 0.01)
	var salary := python_source("savings")
	salary.settings[0].inflation = 0.0
	salary.destination[1].share = 1.0
	salary.job = [Schema.defaults("job")]
	salary.job[0].merge({"id": "s", "method": "salary", "salary": 12000000, "tax": 0.25, "plan_share": 0.1, "plan_dest": "401k"}, true)
	var paid := PlanInput.build(salary, start, START_BALANCES)
	check("salary is split into plan, expenses and savings", absf(paid.inflow[2] - 1000.0) < 0.01 and absf(paid.inflow[1] - (9000.0 * 0.75 - 70000.0 / 12.0)) < 0.01, paid.inflow.slice(0, 3))


func car() -> Dictionary:
	var item := Schema.defaults("item")
	item.merge({"id": "car", "dest": "brokerage", "date": "2025-12-01"}, true)
	return item


func test_purchase() -> void:
	check("monthly payment", absf(PlanInput.monthly_payment(car()) - 704.38) < 0.01, PlanInput.monthly_payment(car()))
	var start := Dates.parse("2025-12-01")
	var source := python_source("covered")
	var all := ["hysa", "brokerage", "401k"]
	var base := Simulator.run(PlanInput.build(source, start, START_BALANCES), 10000)
	var with_car := Simulator.run(PlanInput.build(source, start, START_BALANCES, {"items": [car()]}), 10000)
	var loss := base.loss_against(with_car, all)
	var expected := 9000.0 * exp(1.0)
	for payment in range(1, 61):
		expected += PlanInput.monthly_payment(car()) * exp(0.10 * (10.0 - payment / 12.0))
	check("average loss after 10 years matches the formula", absf(loss.mean[120] / expected - 1.0) < 0.015, [loss.mean[120], expected])
	var free := car()
	free.merge({"cents": 0, "down": 0}, true)
	var nothing := Simulator.run(PlanInput.build(source, start, START_BALANCES, {"items": [free]}), 1000)
	var same := true
	for chunk in 4:
		same = same and nothing.balances[chunk] == base.balances[chunk]
	check("a free purchase changes nothing on every path", same)
	var bought := car()
	bought.merge({"status": "bought", "date": "2024-12-01"}, true)
	var later := PlanInput.build(source, start, START_BALANCES, {"items": [bought]})
	var sum := 0.0
	for amount in later.pays[0].amounts:
		sum += amount
	check("a car bought last year leaves 48 payments", absf(sum - 48 * PlanInput.monthly_payment(car())) < 0.01, sum)


func destination_named(id: String, planned_too := false) -> Dictionary:
	var record := Schema.defaults("destination")
	record.merge({"id": id, "planned_too": planned_too}, true)
	return record


func report(date: String, balances: Dictionary, added := {}, since := {}) -> Dictionary:
	return {"id": date, "date": date, "balances": balances, "added": added, "since": since}


func test_reality() -> void:
	var source := python_source("savings")
	var brokerage: Array[Dictionary] = [destination_named("brokerage")]
	var from := Dates.parse("2025-12-01")
	var reports: Array[Dictionary] = [report("2025-12-01", {"brokerage": 50000000})]
	var money: Array[Dictionary] = []
	var value := 500000.0
	for step in 4:
		var to := Dates.add_months(from, 3)
		value *= exp(0.07 * Dates.years_between(from, to))
		for days in [10, 45, 80]:
			value += 8000.0 * exp(0.07 * Dates.years_between(from + days, to))
			money.append({"dest": "brokerage", "cents": 800000, "date": Dates.text(from + days)})
		reports.append(report(Dates.text(to), {"brokerage": roundi(value * 100.0)}))
		from = to
	var seen := Reality.observe(Reality.ledger(reports, money, brokerage), source.job, "brokerage")
	check("logged deposits and a known return are found again", absf(seen.rate - 0.07) < 0.0001 and absf(seen.real - 96000.0) < 0.01, seen)
	check("planned deposits for a year", absf(Reality.planned_deposits(source.job, "brokerage", Dates.parse("2025-12-01"), Dates.parse("2026-12-01")) - (91000.0 * 365 / 365.25 + 39000.0)) < 1.0)
	check("one year of returns gets about 2% weight", absf(Reality.weight(1.06, 0.15) - 0.019) < 0.001)

	# Separate reports and deposits for two accounts.
	var two: Array[Dictionary] = [destination_named("brokerage"), destination_named("401k", true)]
	var some: Array[Dictionary] = [report("2026-01-01", {"brokerage": 100000, "401k": 200000}), report("2026-03-01", {"brokerage": 150000}),
		report("2026-04-01", {"401k": 260000}), report("2026-05-01", {"brokerage": 170000})]
	var added: Array[Dictionary] = [{"dest": "brokerage", "cents": 30000, "date": "2026-02-10"}, {"dest": "401k", "cents": 5000, "date": "2026-03-15"},
		{"dest": "brokerage", "cents": 10000, "date": "2026-05-01"}, {"dest": "brokerage", "cents": 7000, "date": "2026-05-20"}, {"dest": "401k", "cents": -1000, "date": "2026-05-25"}]
	var books := Reality.ledger(some, added, two)
	check("a balance grows with money added after the report", Reality.balance_on(books, "brokerage", Dates.parse("2026-06-01")) == 177000)
	check("money added on the day of a report is part of it", Reality.balance_on(books, "brokerage", Dates.parse("2026-05-01")) == 170000)
	check("money taken out is subtracted", Reality.balance_on(books, "401k", Dates.parse("2026-06-01")) == 259000)
	check("no balance before the first report", Reality.balance_on(books, "brokerage", Dates.parse("2025-12-31")) == null)
	var points := Reality.points(books)
	check("one point per report day and one for the newest money", points.size() == 5 and Dates.text(points[-1].day) == "2026-05-25" and points[-1].balances == {"brokerage": 177000, "401k": 259000}, points)
	check("accounts reported on different days keep their own balance", points[1].balances == {"brokerage": 150000, "401k": 200000}, points[1])
	check("only logged money counts once logging starts", absf(Reality.flow_sum(Reality.flows(books, source.job, "brokerage", 1)) - 300.0) < 0.001 and absf(Reality.flow_sum(Reality.flows(books, source.job, "brokerage", 2)) - 100.0) < 0.001)
	var same_day: Array[Dictionary] = [{"dest": "brokerage", "cents": 500, "date": "2026-01-01", "after_report": true}, {"dest": "brokerage", "cents": 900, "date": "2026-03-01", "after_report": false}]
	var ordered := Reality.ledger(some, same_day, two)
	check("money logged after a report on the same day comes on top", Reality.balance_on(ordered, "brokerage", Dates.parse("2026-01-01")) == 100500 and Reality.balance_on(ordered, "brokerage", Dates.parse("2026-03-01")) == 150000)
	check("and counts as saved exactly once", absf(Reality.flow_sum(Reality.flows(ordered, source.job, "brokerage", 1)) - 14.0) < 0.001)
	var planned := Reality.planned_deposits(source.job, "401k", Dates.parse("2026-01-01"), Dates.parse("2026-04-01"))
	check("automatic deposits keep counting beside logged extra money", absf(Reality.flow_sum(Reality.flows(books, source.job, "401k", 1)) - planned - 50.0) < 0.001)
	var frozen: Array[Dictionary] = [report("2026-01-01", {"brokerage": 100}), report("2026-03-01", {"brokerage": 200}, {"brokerage": 4200}, {"brokerage": "2026-01-01"})]
	check("written-down planned deposits are used", absf(Reality.flow_sum(Reality.flows(Reality.ledger(frozen, [], brokerage), source.job, "brokerage", 1)) - 42.0) < 0.001)
	frozen.insert(1, report("2026-02-01", {"brokerage": 150}))
	var recalculated := Reality.flow_sum(Reality.flows(Reality.ledger(frozen, [], brokerage), source.job, "brokerage", 2))
	check("a report added in between does not count deposits twice", absf(recalculated - Reality.planned_deposits(source.job, "brokerage", Dates.parse("2026-02-01"), Dates.parse("2026-03-01"))) < 0.001, recalculated)
	var saved := Reality.saved_since(books, source.job, "brokerage", Dates.parse("2026-01-01"))
	check("everything saved since the plan began", absf(saved.dollars - 470.0) < 0.001 and Dates.text(saved.day) == "2026-05-20", saved)

	# The down payment slider: more down means less interest, and the whole price down means no loan.
	var item := car()
	item.down = item.cents
	check("the whole price down leaves no payments", PlanInput.monthly_payment(item) == 0.0)
	var all_down := PlanInput.build(source, from, START_BALANCES, {"items": [item]})
	item.months = 0
	check("and equals paying at once", all_down.pays[0].amounts == PlanInput.build(source, from, START_BALANCES, {"items": [item]}).pays[0].amounts)
	item = car()
	item.down = 0
	var no_down := PlanInput.build(source, from, START_BALANCES, {"items": [item]})
	check("no down payment starts with nothing paid", no_down.pays[0].amounts[0] == 0.0 and absf(no_down.pays[0].amounts[1] - PlanInput.monthly_payment(item)) < 0.001)


func test_invite() -> void:
	var good := true
	var typos := 0
	var crypto := Crypto.new()
	for index in 200:
		var pin := crypto.generate_random_bytes(16).hex_encode()
		var secret := crypto.generate_random_bytes(10).hex_encode()
		var book := crypto.generate_random_bytes(8).hex_encode()
		var text := Invite.write(pin, secret, book, "192.168.50.244")
		var expected := {"pin": pin, "secret": secret, "book": book.left(6), "address": "192.168.50.244"}
		good = good and Invite.read(text) == expected and Invite.read(" " + text.to_lower().replace("-", " ") + "\n") == expected
		good = good and Invite.read(text.replace("0", "O").replace("1", "l")) == expected and Invite.read(text.replace("-", "").trim_prefix("FG")) == expected
		var place := 3 + (index * 7) % 60
		var other := "7" if text[place] != "7" else "8"
		if text[place] != "-" and Invite.read(text.left(place) + other + text.substr(place + 1)).has("error"):
			typos += 1
		elif text[place] == "-":
			typos += 1
	check("invites survive spaces, small letters and look-alikes", good)
	check("every typing mistake is noticed", typos == 200, typos)
	check("a missing letter is explained", "should have" in Invite.read(Invite.write("00".repeat(16), "11".repeat(10), "22".repeat(8), "").left(-1)).error)
	print("      an invite looks like ", Invite.write(crypto.generate_random_bytes(16).hex_encode(), crypto.generate_random_bytes(10).hex_encode(), "abcdef", "192.168.1.20"))


func test_pairing() -> void:
	var own := PairMath.random_hex(16)
	var master := PairMath.random_hex(16)
	var key := PairMath.random_hex(32).sha256_text()
	var number := PairMath.number_for("certificate", key, own, master)
	check("the pairing number has six digits", number.length() == 7 and number.replace(" ", "").is_valid_int(), number)
	check("line ends around the certificate do not matter", number == PairMath.number_for("certificate\n", key, own, master))
	var changed := 0
	for index in 300:
		var fake := PairMath.random_hex(16)
		if PairMath.number_for("other certificate", key, own, fake) != number and PairMath.number_for("certificate", fake.sha256_text(), own, master) != number:
			changed += 1
	check("another certificate or key gives another number", changed >= 299, changed)
	check("the promise covers certificate, key and random part", PairMath.promise("a", key, master) != PairMath.promise("b", key, master)
		and PairMath.promise("a", key, master) != PairMath.promise("a", own, master) and PairMath.promise("a", key, master) != PairMath.promise("a", key, own))


func expense(fields: Dictionary) -> Dictionary:
	var result := Schema.defaults("bill")
	result.merge(fields, true)
	return result


func payment(id: String, date: String, cents: int, charge := "allowance", due := "", area := "other") -> Dictionary:
	var result := Schema.defaults("purchase")
	result.merge({"id": id, "date": date, "cents": cents, "charge": charge, "due": due, "area": area}, true)
	return result


func test_year() -> void:
	var setups: Array[Dictionary] = [setup({"from": "2025-11-29"})]
	var bills: Array[Dictionary] = [expense({"id": "tax", "cents": 400000, "unit": "years", "every": 1, "next": "2027-04-10", "area": "tax"}),
		expense({"id": "car", "cents": 60000, "unit": "months", "every": 6, "next": "2027-02-01", "area": "insurance"}),
		expense({"id": "trip", "cents": 250000, "unit": "once", "next": "2027-07-05", "area": "travel"})]
	var entries: Array[Dictionary] = [payment("a", "2027-01-05", 5000), payment("b", "2027-01-20", 7000),
		payment("c", "2027-02-03", 61200, "bill:car", "2027-02-01", "insurance"), payment("d", "2027-03-01", 90000, "bill:trip", "2027-07-05", "travel"),
		payment("e", "2027-03-02", 16500, "bill:trip", "2027-07-05", "travel"), payment("f", "2027-03-10", 33000, "outside", "", "medical"), payment("g", "2026-12-30", 100)]
	var view := Budget.year_view(setups, bills, entries, 2027, Dates.parse("2027-04-10"))
	check("everyday money of the year", view.everyday[2] == 12000, view.everyday)
	check("a year of $1,000 weeks", absf(view.everyday[0] - 100000.0 * 365 / 7) < 1.0 and absf(view.everyday[1] - 100000.0 * 100 / 7) < 1.0, view.everyday)
	check("large payments are kept apart", view.outside[2] == 61200 + 106500 + 33000, view.outside)
	check("planned for the year and up to today", view.outside[0] == 400000 + 120000 + 250000 and view.outside[1] == 400000 + 60000, view.outside)
	check("every due date is listed once", view.due.map(func(row: Dictionary) -> String: return row.bill.id + " " + Dates.text(row.day)) == ["car 2027-02-01", "tax 2027-04-10", "trip 2027-07-05", "car 2027-08-01"])
	check("several payments add up for one trip", view.due[2].spent == 106500 and not view.due[2].open and view.due[1].open and view.due[3].open)
	check("areas compare plan and reality", view.areas.insurance == [120000, 61200] and view.areas.medical == [0, 33000] and view.areas.tax == [400000, 0], view.areas)
	check("the chart ends at the same totals", absf(view.plan[-1] * 100.0 - view.everyday[0] - view.outside[0]) < 1.0 and absf(view.real[-1] * 100.0 - view.everyday[2] - view.outside[2]) < 0.01 and view.x.size() == 366 and view.real.size() == 101)
	var before := Budget.year_view(setups, bills, entries, 2026, Dates.parse("2027-04-10"))
	check("months before the first purchase are not planned", Dates.text(before.allowance_from) == "2026-12-26" and absf(before.everyday[0] - 100000.0 * 6 / 7) < 1.0, before.everyday)
	var none: Array[Dictionary] = []
	var empty := Budget.year_view(setups, none, none, 2027, Dates.parse("2027-04-10"))
	check("an unused year is empty", empty.everyday == [0.0, 0.0, 0] and empty.due.is_empty() and empty.plan[-1] == 0.0)
	check("a one-off is not a yearly cost", Budget.yearly_bill(bills[2]) == 0.0 and is_equal_approx(Budget.yearly_bill(bills[1]), 120000.0))


func test_leave_alone() -> void:
	var source := python_source("savings")
	var original := source.duplicate(true)
	var alone := PlanInput.build(Forecast.leave_alone(source), Dates.parse("2025-12-01"), START_BALANCES)
	var covered := PlanInput.build(python_source("covered"), Dates.parse("2025-12-01"), START_BALANCES)
	check("leaving savings alone equals covered expenses", alone.need == covered.need and alone.inflow == covered.inflow and alone.need[200] == 0.0)
	check("and does not change the plan", source == original)
