class_name Ui
## Small helpers for building controls in code.


static func label(text: String, font_size := 15, color := Color.TRANSPARENT, wrap := false) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", Palette.ink if color.a == 0.0 else color)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func style(node: Label, font_size: int, color: Color) -> void:
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)


static func button(text: String, action: Callable, height := 40.0) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size.y = 48.0 if App.phone else height
	node.pressed.connect(action)
	return node


static func check(text: String, on: bool, action: Callable, color := Color.TRANSPARENT) -> CheckBox:
	var node := CheckBox.new()
	node.text = text
	node.button_pressed = on
	if App.phone:
		node.custom_minimum_size.y = 44
	if color.a > 0.0:
		for state in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
			node.add_theme_color_override(state, color)
	node.toggled.connect(action)
	return node


static func options(entries: Array, selected: Variant, action: Callable) -> OptionButton:
	var node := OptionButton.new()
	node.fit_to_longest_item = false
	node.clip_text = true
	node.custom_minimum_size.y = 48.0 if App.phone else 40.0
	for entry: Array in entries:
		node.add_item(entry[1])
		node.set_item_metadata(node.item_count - 1, entry[0])
		if entry[0] == selected:
			node.select(node.item_count - 1)
	node.item_selected.connect(func(index: int) -> void: action.call(node.get_item_metadata(index)))
	return node


static func row(left: String, right: String, color := Color.TRANSPARENT, font_size := 14) -> HBoxContainer:
	var node := HBoxContainer.new()
	var name_label := label(left, font_size, Palette.faint if color.a == 0.0 else color)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.add_child(name_label)
	node.add_child(label(right, font_size, color))
	return node


## A row that can be pressed.
static func entry(left: String, right: String, note: String, action: Callable, mark := Color.TRANSPARENT) -> Button:
	var node := Button.new()
	node.custom_minimum_size.y = 48.0 if App.phone else 38.0
	node.add_theme_stylebox_override("normal", Palette.box(Color.TRANSPARENT, 6, 6))
	node.pressed.connect(action)
	var line := HBoxContainer.new()
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 6
	line.offset_right = -6
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mark.a > 0.0:
		var dot := ColorRect.new()
		dot.color = mark
		dot.custom_minimum_size = Vector2(6, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(dot)
	var name_label := label(left, 14)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	if note != "":
		line.add_child(label(note, 12, Palette.faint))
	line.add_child(label(right, 14))
	node.add_child(line)
	return node


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func percent(value: float, digits := 1) -> String:
	return String.num(value * 100.0, digits) + "%"


static func date_text(day: int) -> String:
	return "" if day == Dates.NONE else Dates.month_text(day)
