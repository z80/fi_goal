class_name Form
extends Control
## A dialog that edits one record. Fields are described by dictionaries with "field", "label" and "type":
## money, percent, int, num, text, date, bool, choice, contribution, note or code (large text to read).
## "live_hint" is a function that gives the hint from the current values.
## A field such as "balances/hysa" edits one entry of a map. "when" hides a field depending on the others.

const SCENE := preload("res://ui/parts/form.tscn")

var _fields: Array = []
var _values := {}
var _rows: Array[Control] = []
var _editors: Array = []
var _save: Callable


static func open(title: String, values: Dictionary, fields: Array, save: Callable, remove := Callable(), remove_text := "Delete") -> Form:
	var form: Form = SCENE.instantiate()
	App.dialogs.add_child(form)
	form._build(title, values, fields, save, remove, remove_text)
	return form


func _build(title: String, values: Dictionary, fields: Array, save: Callable, remove: Callable, remove_text: String) -> void:
	_values = values.duplicate(true)
	_fields = fields
	_save = save
	%Title.text = title
	%Panel.custom_minimum_size.x = minf(520.0, size.x - 20.0)
	%Cancel.pressed.connect(queue_free)
	%Save.pressed.connect(_on_save)
	%Remove.visible = remove.is_valid()
	%Remove.text = remove_text
	%Remove.add_theme_color_override("font_color", Palette.bad)
	%Remove.pressed.connect(func() -> void:
		if %Remove.text != "Really?":
			%Remove.text = "Really?"
			return
		remove.call()
		queue_free())
	Ui.style(%Error, 14, Palette.bad)
	for field: Dictionary in fields:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		_editors.append(_make(field, row))
		if Help.FIELDS.has(field.label):
			for node in row.get_children():
				if node is Label or node is CheckBox:
					Help.set_text(node, Help.FIELDS[field.label])
		%Fields.add_child(row)
		_rows.append(row)
	_update_visibility()
	_fit.call_deferred()


func _fit() -> void:
	var wanted: float = %Fields.get_combined_minimum_size().y + 6
	%Scroll.custom_minimum_size.y = minf(wanted, size.y - 190.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		queue_free()
		accept_event()


static func read_path(values: Dictionary, path: String) -> Variant:
	var node: Variant = values
	for step in path.split("/"):
		if not node is Dictionary or not node.has(step):
			return null
		node = node[step]
	return node


## Adds the control for a field and returns a Callable that gives [value, error].
func _make(field: Dictionary, row: VBoxContainer) -> Callable:
	var value: Variant = read_path(_values, field.get("field", ""))
	if field.type == "note":
		row.add_child(Ui.label(field.label, 13, Palette.faint, true))
		return Callable()
	if field.type == "code":
		row.add_child(Ui.label(field.label, 14 if App.phone else 18, Palette.good))
		return Callable()
	if field.type == "bool":
		var box := Ui.check(field.label, value == true, func(_on: bool) -> void: _update_visibility())
		row.add_child(box)
		return func() -> Array: return [box.button_pressed, ""]
	row.add_child(Ui.label(field.label, 13, Palette.faint))
	if field.type == "choice":
		var choice := Ui.options(field.options, value, func(_value: Variant) -> void: _update_visibility())
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(choice)
		return func() -> Array: return [choice.get_selected_metadata() if choice.selected >= 0 else field.options[0][0], ""]
	if field.type == "contribution":
		return _make_contribution(value if value is Dictionary else {}, row)
	var line := _line(field.get("hint", ""), field.type)
	row.add_child(line)
	match field.type:
		"money":
			line.text = Money.plain(int(value)) if value != null else ""
			return func() -> Array:
				if line.text.strip_edges() == "" and field.get("optional", false):
					return [null, ""]
				var cents := Money.parse(line.text)
				return [cents, "" if cents != Money.INVALID else "%s: enter an amount such as 1,250.00" % field.label]
		"percent":
			line.text = String.num(value * 100.0, 3)
			return func() -> Array:
				var text := line.text.replace("%", "").strip_edges()
				return [text.to_float() / 100.0, "" if text.is_valid_float() else "%s: enter a percentage" % field.label]
		"int", "num":
			line.text = str(value) if field.type == "int" else String.num(value, 2)
			return func() -> Array:
				var text := line.text.strip_edges()
				if field.type == "int":
					return [text.to_int(), "" if text.is_valid_int() else "%s: enter a whole number" % field.label]
				return [text.to_float(), "" if text.is_valid_float() else "%s: enter a number" % field.label]
		"date":
			line.text = value if value != null else ""
			line.placeholder_text = field.get("hint", "YYYY-MM-DD")
			line.text_changed.connect(func(_text: String) -> void: _update_visibility())
			row.remove_child(line)
			var pair := HBoxContainer.new()
			pair.add_child(line)
			var today := Ui.button("Today", func() -> void: line.text = Dates.text(Dates.today()))
			pair.add_child(today)
			row.add_child(pair)
			return func() -> Array:
				var text := line.text.strip_edges()
				if text == "" and field.get("optional", false):
					return ["", ""]
				if Dates.parse(text) == Dates.NONE:
					return [text, "%s: enter a date such as 2026-12-31" % field.label]
				return [text, ""]
	line.text = value if value != null else ""
	if field.get("paste", false):
		# Takes the text straight from the clipboard, without the keyboard in between.
		row.add_child(Ui.button("Paste", func() -> void: line.text = DisplayServer.clipboard_get().strip_edges()))
	return func() -> Array:
		var text := line.text.strip_edges()
		return [text, "%s is missing" % field.label if text == "" and field.get("required", false) else ""]


func _line(hint: String, type: String) -> LineEdit:
	var line := LineEdit.new()
	line.placeholder_text = hint
	line.custom_minimum_size.y = 48.0 if App.phone else 40.0
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.select_all_on_focus = true
	if type in ["money", "percent", "int", "num"]:
		line.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	line.text_submitted.connect(func(_text: String) -> void: _on_save())
	return line


func _make_contribution(value: Dictionary, row: VBoxContainer) -> Callable:
	var line := GridContainer.new()
	line.columns = 4
	row.add_child(line)
	var edits: Array[LineEdit] = []
	for part: Array in [["paycheck", "Per paycheck"], ["monthly", "Per month"], ["bonus", "Yearly bonus"]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(Ui.label(part[1], 12, Palette.faint))
		var edit := _line("0", "money")
		edit.text = Money.plain(int(value[part[0]])) if int(value.get(part[0], 0)) != 0 else ""
		column.add_child(edit)
		line.add_child(column)
		edits.append(edit)
	var months := []
	for index in 12:
		months.append([index + 1, Dates.MONTH_NAMES[index]])
	var month := Ui.options(months, int(value.get("bonus_month", 7)), func(_value: Variant) -> void: pass)
	month.custom_minimum_size.x = 76
	var last := VBoxContainer.new()
	last.add_child(Ui.label("Bonus in", 12, Palette.faint))
	last.add_child(month)
	line.add_child(last)
	return func() -> Array:
		var result := {"bonus_month": month.get_selected_metadata()}
		var names := ["paycheck", "monthly", "bonus"]
		for index in 3:
			var cents := 0 if edits[index].text.strip_edges() == "" else Money.parse(edits[index].text)
			if cents == Money.INVALID:
				return [null, "Enter contributions as amounts, or leave them empty"]
			result[names[index]] = cents
		return [result, ""]


func _read_all() -> Dictionary:
	var result := _values.duplicate(true)
	var error := ""
	for index in _fields.size():
		var editor: Callable = _editors[index]
		if not editor.is_valid():
			continue
		var answer: Array = editor.call()
		if answer[1] != "" and _rows[index].visible and error == "":
			error = answer[1]
		if answer[1] != "":
			continue
		var steps: PackedStringArray = _fields[index].field.split("/")
		var node := result
		for step in steps.slice(0, -1):
			if not node.get(step, null) is Dictionary:
				node[step] = {}
			node = node[step]
		if answer[0] == null:
			node.erase(steps[-1])
		else:
			node[steps[-1]] = answer[0]
	return {"values": result, "error": error}


func _update_visibility() -> void:
	if _rows.size() < _fields.size():
		return
	var values: Dictionary = _read_all().values
	for index in _fields.size():
		if _fields[index].has("when"):
			_rows[index].visible = _fields[index].when.call(values)
		if _fields[index].has("live_hint"):
			_rows[index].find_children("*", "LineEdit", true, false)[0].placeholder_text = _fields[index].live_hint.call(values)
	_fit.call_deferred()


## Only fields that the form edits are passed on, so untouched ones keep their own edit time.
func _on_save() -> void:
	var answer := _read_all()
	if answer.error != "":
		%Error.text = answer.error
		return
	var fields := {}
	for index in _fields.size():
		if _fields[index].has("field"):
			var top: String = _fields[index].field.split("/")[0]
			fields[top] = answer.values.get(top)
	var error: String = _save.call(fields)
	if error != "":
		%Error.text = error
		return
	queue_free()
