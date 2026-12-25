class_name AllocationEditor
extends Control
## Splits what one job saves per paycheck between destinations. Moving one slider rescales the unlocked others.

var job: Dictionary
var total := 0
var shares := {}
var locked := {}
var _rows := {}
var _total_edit: LineEdit
var _updating := false


static func open() -> void:
	var jobs := App.book.list("job").filter(func(record: Dictionary) -> bool:
		return record.method == "entered" and App.book.may_write("job", record.id) and (record.end == "" or Dates.parse(record.end) > Dates.today()))
	if jobs.is_empty() or App.book.list("destination").is_empty():
		App.notice.emit("Allocation needs a job with entered contributions.", true)
		return
	var editor := AllocationEditor.new()
	editor.job = jobs[0]
	App.dialogs.add_child(editor)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(520.0, get_viewport_rect().size.x - 20.0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_child(Ui.label("Allocation per paycheck", 19))
	column.add_child(Ui.label("%s. Yearly bonuses are edited in the job itself." % job.name, 13, Palette.faint, true))
	for destination in App.book.list("destination", "order"):
		var cents := int(job.contributions.get(destination.id, {}).get("paycheck", 0))
		shares[destination.id] = float(cents)
		locked[destination.id] = false
		total += cents
	column.add_child(Ui.label("Total per paycheck", 13, Palette.faint))
	_total_edit = LineEdit.new()
	_total_edit.text = Money.plain(total)
	_total_edit.custom_minimum_size.y = 44
	_total_edit.text_changed.connect(func(text: String) -> void:
		var cents := Money.parse(text)
		if cents != Money.INVALID and cents >= 0:
			total = cents
			_show())
	column.add_child(_total_edit)
	for id: String in shares:
		shares[id] = shares[id] / total if total > 0 else 1.0 / shares.size()
	for destination in App.book.list("destination", "order"):
		column.add_child(_row(destination))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_child(Ui.button("Cancel", queue_free, 46.0))
	buttons.add_child(Ui.button("Save", _save, 46.0))
	column.add_child(buttons)
	_show()


func _row(destination: Dictionary) -> VBoxContainer:
	var box := VBoxContainer.new()
	var head := HBoxContainer.new()
	var name_label := Ui.label(destination.name, 14)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	var amount := Ui.label("", 14)
	head.add_child(name_label)
	head.add_child(amount)
	head.add_child(Ui.check("Lock", false, func(on: bool) -> void: locked[destination.id] = on))
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.001
	slider.custom_minimum_size.y = 36
	slider.value_changed.connect(func(value: float) -> void:
		if not _updating:
			shares = rebalance(shares, locked, destination.id, value)
			_show())
	box.add_child(head)
	box.add_child(slider)
	_rows[destination.id] = [amount, slider]
	return box


## Gives one destination a new share and spreads the difference over the unlocked others.
static func rebalance(current: Dictionary, fixed: Dictionary, id: String, value: float) -> Dictionary:
	var result := current.duplicate()
	var held := 0.0
	var free := []
	var free_sum := 0.0
	for other: String in current:
		if other == id:
			continue
		if fixed.get(other, false):
			held += current[other]
		else:
			free.append(other)
			free_sum += current[other]
	result[id] = clampf(value, 0.0, maxf(0.0, 1.0 - held))
	if free.is_empty():
		result[id] = 1.0 - held
		return result
	var left: float = maxf(0.0, 1.0 - held - result[id])
	for other: String in free:
		result[other] = left * (current[other] / free_sum if free_sum > 0.0 else 1.0 / free.size())
	return result


## Whole cents that add up exactly to the total.
static func split(cents: int, parts: Dictionary) -> Dictionary:
	var result := {}
	var given := 0
	var largest := ""
	for id: String in parts:
		result[id] = floori(cents * parts[id] + 0.0001)
		given += result[id]
		if largest == "" or parts[id] > parts[largest]:
			largest = id
	if largest != "":
		result[largest] += cents - given
	return result


func _show() -> void:
	_updating = true
	var cents := split(total, shares)
	for id: String in _rows:
		_rows[id][0].text = "%s  %s" % [Money.full(cents[id]), Ui.percent(shares[id])]
		_rows[id][1].value = shares[id]
	_updating = false


func _save() -> void:
	var contributions: Dictionary = job.contributions.duplicate(true)
	var cents := split(total, shares)
	for id: String in cents:
		var rule: Dictionary = contributions.get(id, {})
		rule["paycheck"] = cents[id]
		contributions[id] = rule
	if App.report(App.book.put("job", job.id, {"contributions": contributions}), "Allocation saved"):
		queue_free()
