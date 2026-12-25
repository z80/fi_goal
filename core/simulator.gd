class_name Simulator
extends RefCounted
## Monte Carlo simulation of every destination, month by month.
##
## The random market history depends only on the seed, so two scenarios see exactly the same markets
## and differ only by what was changed. Work is split into chunks that run on all processor cores.

const CHUNK := 250

static var _history := {}
static var _history_lock := Mutex.new()

var input: Dictionary
var paths := 0
var balances: Array[PackedFloat32Array] = []
var ran_out: Array[PackedInt32Array] = []


## Do not call from the main thread for many paths; it waits until the work is done.
static func run(simulation_input: Dictionary, path_count: int) -> Simulator:
	var simulator := Simulator.new()
	simulator.input = simulation_input
	simulator.paths = path_count
	var chunks := path_count / CHUNK
	simulator.balances.resize(chunks)
	simulator.ran_out.resize(chunks)
	if not simulation_input.ids.is_empty():
		_in_parallel(simulator._simulate_chunk, chunks)
	return simulator


static func _in_parallel(work: Callable, count: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, count, -1, true))


## Random numbers for one chunk, made once and then reused.
static func shocks(random_seed: int, chunk: int, months: int, markets: int) -> PackedFloat32Array:
	var key := Vector4i(random_seed, chunk, months, markets)
	_history_lock.lock()
	var known: PackedFloat32Array = _history.get(key, PackedFloat32Array())
	_history_lock.unlock()
	if not known.is_empty():
		return known
	var random := RandomNumberGenerator.new()
	random.seed = hash([random_seed, chunk])
	var values := PackedFloat32Array()
	values.resize(CHUNK * months * markets)
	for index in values.size():
		values[index] = random.randfn()
	_history_lock.lock()
	for other: Vector4i in _history.keys():
		if other.x != random_seed or other.z != months or other.w != markets:
			_history.erase(other)
	_history[key] = values
	_history_lock.unlock()
	return values


func _simulate_chunk(chunk: int) -> void:
	var months: int = input.months
	var markets: int = input.markets
	var count: int = input.ids.size()
	var z := shocks(input.seed, chunk, months, markets)
	var output := PackedFloat32Array()
	output.resize(CHUNK * (months + 1) * count)
	var empty_from := PackedInt32Array()
	empty_from.resize(CHUNK)
	empty_from.fill(PlanInput.NEVER)
	var drift := PackedFloat64Array()
	var spread := PackedFloat64Array()
	for index in count:
		var sigma: float = input.volatility[index]
		drift.append((input.mean[index] - 0.5 * sigma * sigma) / 12.0)
		spread.append(sigma * sqrt(1.0 / 12.0))
	var market: PackedInt32Array = input.market
	var inflow: PackedFloat64Array = input.inflow
	var need: PackedFloat64Array = input.need
	var open: PackedInt32Array = input.open
	var keep: PackedFloat64Array = input.keep
	var start: PackedFloat64Array = input.start
	var pay_dest := PackedInt32Array()
	var pay_amounts: Array[PackedFloat64Array] = []
	for pay: Dictionary in input.pays:
		pay_dest.append(pay.dest)
		pay_amounts.append(pay.amounts)
	var pay_total := PackedFloat64Array()
	pay_total.resize(months + 1)
	for amounts in pay_amounts:
		for month in months + 1:
			pay_total[month] += amounts[month]
	var now := PackedFloat64Array()
	now.resize(count)
	var write := 0
	var read := 0
	for path in CHUNK:
		for index in count:
			now[index] = start[index]
		for month in months + 1:
			var due := 0.0
			if month > 0:
				var row := (month - 1) * count
				for index in count:
					now[index] = now[index] * exp(drift[index] + spread[index] * z[read + market[index]]) + inflow[row + index]
				read += markets
				due = need[month - 1]
			if pay_total[month] > 0.0:
				for number in pay_dest.size():
					var amount := pay_amounts[number][month]
					var source := pay_dest[number]
					if source >= 0:
						var taken := minf(now[source], amount / keep[source])
						now[source] -= taken
						amount -= taken * keep[source]
					due += amount
			if due > 0.0:
				for index in count:
					if open[index] <= month and now[index] > 0.0:
						var taken := minf(now[index], due / keep[index])
						now[index] -= taken
						due -= taken * keep[index]
						if due <= 0.005:
							break
				if due > 0.5 and empty_from[path] == PlanInput.NEVER:
					empty_from[path] = month
			for index in count:
				output[write] = now[index]
				write += 1
	balances[chunk] = output
	ran_out[chunk] = empty_from


## Share of paths that could not pay an expense before the given month.
func ran_out_before(month: int) -> float:
	var failed := 0
	for chunk in ran_out:
		for value in chunk:
			if value < month:
				failed += 1
	return float(failed) / maxi(paths, 1)


# ---------------------------------------------------------------- statistics

## Curves for the total of the chosen destinations: low (5%), mid (geometric mean), median, high (95%)
## and chance (share of paths at or above the goal). An empty path counts as one dollar in the geometric mean.
func summarize(chosen: Array) -> Dictionary:
	var columns := _columns(chosen)
	var result := {"x": input.x}
	for key in ["low", "mid", "median", "high", "chance"]:
		var curve := PackedFloat64Array()
		curve.resize(input.months + 1)
		result[key] = curve
	if columns.is_empty():
		return result
	var rows: Array[PackedFloat64Array] = []
	rows.resize(input.months + 1)
	var work := func(month: int) -> void:
		var values := _totals(month, columns)
		var logs := 0.0
		var reached := 0
		var goal: float = input.goal[month]
		for value in values:
			logs += log(maxf(value, 1.0))
			if value >= goal:
				reached += 1
		values.sort()
		rows[month] = PackedFloat64Array([percentile(values, 0.05), exp(logs / values.size()),
			percentile(values, 0.5), percentile(values, 0.95), float(reached) / values.size()])
	_in_parallel(work, input.months + 1)
	var number := 0
	for key in ["low", "mid", "median", "high", "chance"]:
		for month in input.months + 1:
			result[key][month] = rows[month][number]
		number += 1
	return result


## Share of simulated totals below the value at a point in time, given in months from the start.
func rank(chosen: Array, at: float, value: float) -> float:
	var columns := _columns(chosen)
	var month := clampi(floori(at), 0, input.months - 1)
	var part := clampf(at - month, 0.0, 1.0)
	var before := _totals(month, columns)
	var after := _totals(month + 1, columns)
	var below := 0
	for index in before.size():
		if lerpf(before[index], after[index], part) < value:
			below += 1
	return float(below) / maxi(before.size(), 1)


## Compares two runs path by path: how much less the other one has, for each month.
func loss_against(other: Simulator, chosen: Array) -> Dictionary:
	var columns := _columns(chosen)
	var rows: Array[PackedFloat64Array] = []
	rows.resize(input.months + 1)
	var work := func(month: int) -> void:
		var mine := _totals(month, columns)
		var theirs := other._totals(month, columns)
		var sum := 0.0
		for index in mine.size():
			mine[index] -= theirs[index]
			sum += mine[index]
		mine.sort()
		rows[month] = PackedFloat64Array([percentile(mine, 0.05), percentile(mine, 0.5), percentile(mine, 0.95), sum / mine.size()])
	_in_parallel(work, input.months + 1)
	var result := {"x": input.x}
	var number := 0
	for key in ["low", "median", "high", "mean"]:
		var curve := PackedFloat64Array()
		for row in rows:
			curve.append(row[number])
		result[key] = curve
		number += 1
	return result


func _columns(chosen: Array) -> PackedInt32Array:
	var columns := PackedInt32Array()
	for index in input.ids.size():
		if input.ids[index] in chosen:
			columns.append(index)
	return columns


func _totals(month: int, columns: PackedInt32Array) -> PackedFloat64Array:
	var count: int = input.ids.size()
	var stride: int = (input.months + 1) * count
	var result := PackedFloat64Array()
	result.resize(paths)
	var write := 0
	for chunk in balances:
		var read := month * count
		for path in CHUNK:
			var total := 0.0
			for column in columns:
				total += chunk[read + column]
			result[write] = total
			write += 1
			read += stride
	return result


static func percentile(sorted: PackedFloat64Array, share: float) -> float:
	var at := share * (sorted.size() - 1)
	var low := floori(at)
	return lerpf(sorted[low], sorted[mini(low + 1, sorted.size() - 1)], at - low)


## First point where the curve reaches the goal, as a month number, or -1.
static func crossing(curve: PackedFloat64Array, goal: PackedFloat64Array) -> int:
	for month in curve.size():
		if curve[month] >= goal[month] and goal[month] > 0.0:
			return month
	return -1
