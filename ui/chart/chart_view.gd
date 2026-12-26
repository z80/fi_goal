class_name ChartView
extends Control
## The one chart widget used on every screen.
##
## It knows nothing about money or savings: a screen gives it series to draw, and it reports what the
## user does. Series are dictionaries with "id", "kind", "color" and, depending on the kind:
## line (x, y, width, dash, dots), band (x, low, high), segments (parts) or marker (x, y, label).

signal view_changed(x_range: Vector2)
signal handle_moved(id: String, x: float)
signal handle_released(id: String, x: float)

const PAD := Vector4(62, 26, 14, 30)  # left, top, right, bottom
const LONG_PRESS_SECONDS := 0.4
const TAP_SLOP := 12.0
const MOUSE_REACH := 6.0
const FINGER_REACH := 24.0

var series: Array[Dictionary] = []
## Vertical lines that can be dragged: {"id", "x", "label", "color"}.
var handles: Array[Dictionary] = []
var y_log := false
## The full extent and the visible part. The y axis is log10 of the value when y_log is on.
var bounds := Rect2(0, 0, 1, 1)
var view := Rect2(0, 0, 1, 1)
var min_span := 0.25
var snap_points := PackedFloat64Array()
## Names for whole units, such as weekdays. Without them the x axis shows years.
var x_labels := PackedStringArray()
## Called with x; returns lines of [color, text] for the reading.
var readout := Callable()
var empty_text := ""
var touch_mode := false
var hover_x := NAN
var pinned := false
var overlay := Control.new()

var _touches := {}
var _press_position := Vector2.ZERO
var _moved := false
var _scrubbing := false
var _dragging := -1
var _long_press := Timer.new()


func _ready() -> void:
	clip_contents = true
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	_long_press.one_shot = true
	_long_press.timeout.connect(_start_scrub)
	add_child(_long_press)
	mouse_exited.connect(func() -> void:
		if not pinned and _touches.is_empty():
			set_hover(NAN))


func refresh() -> void:
	queue_redraw()
	overlay.queue_redraw()


# ---------------------------------------------------------------- coordinates

func plot() -> Rect2:
	return Rect2(PAD.x, PAD.y, maxf(size.x - PAD.x - PAD.z, 1.0), maxf(size.y - PAD.y - PAD.w, 1.0))


func axis(value: float) -> float:
	return log(maxf(value, 1.0)) / log(10.0) if y_log else value


func to_screen(x: float, value: float) -> Vector2:
	var area := plot()
	return Vector2(
		area.position.x + (x - view.position.x) / view.size.x * area.size.x,
		area.end.y - (axis(value) - view.position.y) / view.size.y * area.size.y)


## x and the axis position (log10 of the value on a log axis) under a point.
func to_axis(point: Vector2) -> Vector2:
	var area := plot()
	return Vector2(
		view.position.x + (point.x - area.position.x) / area.size.x * view.size.x,
		view.position.y + (area.end.y - point.y) / area.size.y * view.size.y)


## Shows a fixed range, for example the burndown.
func fit(x_from: float, x_to: float, low: float, high: float) -> void:
	bounds = Rect2(x_from, axis(low), x_to - x_from, maxf(axis(high) - axis(low), 0.0001))
	view = bounds
	refresh()


## Sets the full time range. Keeps the visible one when it still fits, otherwise shows everything.
func set_time_range(x_from: float, x_to: float) -> void:
	var same := is_equal_approx(bounds.position.x, x_from) and is_equal_approx(bounds.size.x, x_to - x_from)
	bounds.position.x = x_from
	bounds.size.x = x_to - x_from
	if not same:
		view.position.x = x_from
		view.size.x = x_to - x_from
	refit()


func set_log(on: bool) -> void:
	y_log = on
	refit()


func show_x(x_from: float, x_to: float) -> void:
	view.position.x = maxf(x_from, bounds.position.x)
	view.size.x = maxf(minf(x_to, bounds.end.x) - view.position.x, min_span)
	refit()
	view_changed.emit(Vector2(view.position.x, view.end.x))


## Fits the value axis to the visible curves and leaves the time axis where it is.
func refit() -> void:
	var whole := _value_range(bounds.position.x, bounds.end.x)
	var seen := _value_range(view.position.x, view.end.x)
	bounds.position.y = minf(whole.x, seen.x)
	bounds.size.y = maxf(whole.y, seen.y) - bounds.position.y
	view.position.y = seen.x
	view.size.y = seen.y - seen.x
	refresh()


func _value_range(x_from: float, x_to: float) -> Vector2:
	var low := INF
	var high := -INF
	for item in series:
		if not item.get("visible", true) or not item.kind in ["line", "band"]:
			continue
		var xs: PackedFloat64Array = item.x
		var lows: PackedFloat64Array = item.low if item.kind == "band" else item.y
		var highs: PackedFloat64Array = item.high if item.kind == "band" else item.y
		for index in xs.size():
			if xs[index] >= x_from - 0.09 and xs[index] <= x_to + 0.09:
				low = minf(low, lows[index])
				high = maxf(high, highs[index])
	if high <= 0.0:
		return Vector2(0, 1)
	if y_log:
		# An empty account has no place on a log axis, so the axis stops at 1/1000 of the top.
		low = maxf(low, high / 1000.0)
		var room := maxf((axis(high) - axis(low)) * 0.05, 0.01)
		return Vector2(axis(low) - room, axis(high) + room)
	if low < high * 0.5:
		low = minf(low, 0.0)
	var margin := (high - low) * 0.05
	return Vector2(low - (margin if low > 0.0 else 0.0), high + margin)


func set_view(next: Rect2) -> void:
	next.size.x = clampf(next.size.x, minf(min_span, bounds.size.x), bounds.size.x)
	next.size.y = clampf(next.size.y, bounds.size.y / 400.0, bounds.size.y)
	next.position.x = clampf(next.position.x, bounds.position.x, bounds.end.x - next.size.x)
	next.position.y = clampf(next.position.y, bounds.position.y, bounds.end.y - next.size.y)
	if next == view:
		return
	view = next
	refresh()
	view_changed.emit(Vector2(view.position.x, view.end.x))


## For charts that share a time axis: connect the other chart's view_changed to this.
func follow_x(x_range: Vector2) -> void:
	view.position.x = x_range.x
	view.size.x = x_range.y - x_range.x
	refresh()


func pan(pixels: Vector2) -> void:
	var area := plot()
	var next := view
	next.position.x -= pixels.x / area.size.x * view.size.x
	next.position.y += pixels.y / area.size.y * view.size.y
	set_view(next)


## Zooms while the point under the pointer stays where it is.
func zoom(at: Vector2, factor: Vector2) -> void:
	var anchor := to_axis(at)
	var next := Rect2()
	next.size.x = clampf(view.size.x / factor.x, minf(min_span, bounds.size.x), bounds.size.x)
	next.size.y = clampf(view.size.y / factor.y, bounds.size.y / 400.0, bounds.size.y)
	next.position.x = anchor.x - (anchor.x - view.position.x) * next.size.x / view.size.x
	next.position.y = anchor.y - (anchor.y - view.position.y) * next.size.y / view.size.y
	set_view(next)


# ---------------------------------------------------------------- reading and handles

func set_hover(x: float) -> void:
	hover_x = x if is_nan(x) else _snap(x)
	overlay.queue_redraw()


func _snap(x: float) -> float:
	x = clampf(x, bounds.position.x, bounds.end.x)
	if snap_points.is_empty():
		return x
	var index := snap_points.bsearch(x)
	if index <= 0:
		return snap_points[0]
	if index >= snap_points.size():
		return snap_points[-1]
	return snap_points[index] if snap_points[index] - x < x - snap_points[index - 1] else snap_points[index - 1]


func _handle_near(point: Vector2, reach: float) -> int:
	var best := -1
	for index in handles.size():
		var distance := absf(to_screen(handles[index].x, 1.0).x - point.x)
		if distance <= reach:
			best = index
			reach = distance
	return best


func _move_handle(point: Vector2) -> void:
	var handle := handles[_dragging]
	handle.x = _snap(to_axis(point).x)
	overlay.queue_redraw()
	handle_moved.emit(handle.id, handle.x)


func _drop_handle() -> void:
	if _dragging >= 0 and _dragging < handles.size():
		handle_released.emit(handles[_dragging].id, handles[_dragging].x)
	_dragging = -1


func _get_tooltip(at: Vector2) -> String:
	if not Help.enabled:
		return ""
	if _handle_near(at, MOUSE_REACH) >= 0:
		return Help.break_lines(Help.TEXTS["chart:handle"])
	if at.y > plot().end.y:
		return Help.break_lines(Help.TEXTS["chart:years"])
	if at.x < plot().position.x:
		return Help.break_lines(Help.TEXTS["chart:values"])
	return ""


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	# Touches also arrive as fake mouse events; those are for buttons, not for the chart.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			pan(event.relative)
		elif _dragging >= 0:
			_move_handle(event.position)
		else:
			mouse_default_cursor_shape = Control.CURSOR_HSIZE if _handle_near(event.position, MOUSE_REACH) >= 0 else Control.CURSOR_ARROW
			if not pinned:
				set_hover(to_axis(event.position).x if plot().has_point(event.position) else NAN)
	elif event is InputEventScreenTouch:
		touch_mode = true
		_touch(event)
	elif event is InputEventScreenDrag:
		_touch_drag(event)
	elif event is InputEventMagnifyGesture:
		zoom(event.position, Vector2.ONE * event.factor)
	else:
		return
	accept_event()


func _mouse_button(event: InputEventMouseButton) -> void:
	touch_mode = false
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not event.pressed:
			return
		var strength: float = event.factor if event.factor > 0.0 else 1.0
		var amount := pow(1.2, strength if event.button_index == MOUSE_BUTTON_WHEEL_UP else -strength)
		var area := plot()
		var factor := Vector2.ONE * amount
		if event.shift_pressed or event.position.y > area.end.y:
			factor.y = 1.0
		elif event.ctrl_pressed or event.position.x < area.position.x:
			factor.x = 1.0
		zoom(event.position, factor)
		if not pinned:
			set_hover(to_axis(event.position).x)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			pinned = false
			set_view(bounds)
		elif event.pressed:
			_dragging = _handle_near(event.position, MOUSE_REACH)
			if _dragging < 0:
				pinned = not pinned
				set_hover(to_axis(event.position).x)
		else:
			_drop_handle()


func _touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_press_position = event.position
			_moved = false
			_scrubbing = false
			_dragging = _handle_near(event.position, FINGER_REACH)
			if _dragging < 0:
				_long_press.start(LONG_PRESS_SECONDS)
		else:
			_long_press.stop()
			_moved = true
			_dragging = -1
		return
	_touches.erase(event.index)
	_long_press.stop()
	if event.double_tap:
		pinned = false
		set_hover(NAN)
		set_view(bounds)
	elif not _moved and not _scrubbing and _dragging < 0:
		pinned = not pinned
		set_hover(to_axis(event.position).x if pinned else NAN)
	if _touches.is_empty():
		_drop_handle()


## A finger lifted outside the chart must not stay counted.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not event.pressed and _touches.has(event.index):
		if not get_global_rect().has_point(event.position):
			_touches.erase(event.index)
			_long_press.stop()
			if _touches.is_empty():
				_drop_handle()


func _start_scrub() -> void:
	if _touches.size() == 1 and not _moved:
		_scrubbing = true
		pinned = true
		set_hover(to_axis(_touches.values()[0]).x)


func _touch_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		return
	if _touches.size() >= 2:
		var keys := _touches.keys()
		var first: Vector2 = _touches[keys[0]]
		var second: Vector2 = _touches[keys[1]]
		_touches[event.index] = event.position
		var new_first: Vector2 = _touches[keys[0]]
		var new_second: Vector2 = _touches[keys[1]]
		var center := (first + second) / 2.0
		zoom(center, Vector2.ONE * new_first.distance_to(new_second) / maxf(first.distance_to(second), 1.0))
		pan((new_first + new_second) / 2.0 - center)
		return
	_touches[event.index] = event.position
	if _dragging >= 0:
		_move_handle(event.position)
	elif _scrubbing:
		set_hover(to_axis(event.position).x)
	elif _moved:
		pan(event.relative)
	elif event.position.distance_to(_press_position) > TAP_SLOP:
		_moved = true
		_long_press.stop()
		pan(event.position - _press_position)


# ---------------------------------------------------------------- drawing

func _y_ticks() -> PackedFloat64Array:
	var ticks := PackedFloat64Array()
	var low := view.position.y
	var high := view.end.y
	if y_log:
		for power in range(floori(low), ceili(high) + 1):
			for lead in [1.0, 2.0, 5.0]:
				var value: float = lead * pow(10.0, power)
				if axis(value) >= low and axis(value) <= high:
					ticks.append(value)
		if ticks.size() >= 3:
			return ticks
		ticks.clear()
		low = pow(10.0, low)
		high = pow(10.0, high)
	var rough := (high - low) / maxf(plot().size.y / 55.0, 2.0)
	var step := pow(10.0, floorf(log(rough) / log(10.0)))
	for lead in [1.0, 2.0, 5.0, 10.0]:
		if step * lead >= rough:
			step *= lead
			break
	var value := ceilf(low / step) * step
	while value <= high:
		ticks.append(value)
		value += step
	return ticks


func _draw() -> void:
	var font := get_theme_default_font()
	var area := plot()
	for value in _y_ticks():
		var y := to_screen(view.position.x, value).y
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Palette.grid)
		draw_string(font, Vector2(0, y + 4), Money.tick(value), HORIZONTAL_ALIGNMENT_RIGHT, PAD.x - 8, 12, Palette.faint)
	if x_labels.is_empty():
		_draw_time_ticks(font, area)
	else:
		for index in x_labels.size() + 1:
			var x := to_screen(index, 1.0).x
			if x < area.position.x - 1 or x > area.end.x + 1:
				continue
			draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Palette.grid)
		for index in x_labels.size():
			var middle := to_screen(index + 0.5, 1.0).x
			if middle > area.position.x and middle < area.end.x:
				draw_string(font, Vector2(middle - 40, area.position.y - 9), x_labels[index], HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Palette.ink)
	for item in series:
		if item.get("visible", true):
			_draw_series(item, area)
	draw_line(Vector2(area.position.x, area.end.y), area.end, Palette.faint)
	if empty_text != "":
		draw_multiline_string(font, area.get_center() - Vector2(area.size.x * 0.4, 10), empty_text, HORIZONTAL_ALIGNMENT_CENTER, area.size.x * 0.8, 15, -1, Palette.faint)


func _draw_time_ticks(font: Font, area: Rect2) -> void:
	var step := 10.0
	for candidate in [1.0 / 12.0, 0.25, 0.5, 1.0, 2.0, 5.0]:
		if candidate / view.size.x * area.size.x >= 62.0:
			step = candidate
			break
	var index := ceili(view.position.x / step - 0.001)
	while index * step <= view.end.x:
		var value := index * step
		var x := to_screen(value, 1.0).x
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Palette.grid)
		var label := Dates.month_text(Dates.from_x(value)) if step < 1.0 else str(roundi(value))
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(font, Vector2(clampf(x - width / 2.0, 0.0, size.x - width), area.end.y + 19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.faint)
		index += 1


func _draw_series(item: Dictionary, area: Rect2) -> void:
	# Clip to the plot by limiting drawn points, so lines never cover the axis labels.
	var color: Color = item.color
	match item.kind:
		"band":
			for index in item.x.size() - 1:
				var corners := PackedVector2Array([
					to_screen(item.x[index], item.high[index]), to_screen(item.x[index + 1], item.high[index + 1]),
					to_screen(item.x[index + 1], item.low[index + 1]), to_screen(item.x[index], item.low[index])])
				corners = _clip_quad(corners, area)
				if corners.size() == 4:
					draw_primitive(corners, PackedColorArray([color, color, color, color]), PackedVector2Array())
			for edge in [item.low, item.high]:
				var outline := PackedVector2Array()
				for index in item.x.size():
					outline.append(to_screen(item.x[index], edge[index]))
				_draw_path(outline, Color(color, minf(color.a * 2.0, 1.0)), 1.5, 0.0, area)
		"line":
			var points := PackedVector2Array()
			for index in item.x.size():
				points.append(to_screen(item.x[index], item.y[index]))
			_draw_path(points, color, item.get("width", 2.0), item.get("dash", 0.0), area)
			if item.get("dots", false):
				for point in points:
					if area.grow(1).has_point(point):
						draw_circle(point, 4.5, color, true, -1.0, true)
		"segments":
			for segment in item.parts:
				_draw_path(PackedVector2Array([
					to_screen(segment[0], segment[1]), to_screen(segment[2], segment[3])]), segment[4], 3.0, 0.0, area)
		"marker":
			var spot := to_screen(item.x, item.y)
			if area.has_point(spot):
				draw_circle(spot, 7.0, color, true, -1.0, true)
				draw_circle(spot, 3.0, Palette.back, true, -1.0, true)
				draw_string(get_theme_default_font(), spot + Vector2(-190, -14), item.label, HORIZONTAL_ALIGNMENT_RIGHT, 184, 13, color)


func _clip_quad(corners: PackedVector2Array, area: Rect2) -> PackedVector2Array:
	if corners[1].x <= area.position.x or corners[0].x >= area.end.x:
		return PackedVector2Array()
	var left := clampf((area.position.x - corners[0].x) / (corners[1].x - corners[0].x), 0.0, 1.0)
	var right := clampf((area.end.x - corners[0].x) / (corners[1].x - corners[0].x), 0.0, 1.0)
	var clipped := PackedVector2Array([
		corners[0].lerp(corners[1], left), corners[0].lerp(corners[1], right),
		corners[3].lerp(corners[2], right), corners[3].lerp(corners[2], left)])
	for index in 4:
		clipped[index].y = clampf(clipped[index].y, area.position.y, area.end.y)
	return clipped


func _draw_path(points: PackedVector2Array, color: Color, width: float, dash: float, area: Rect2) -> void:
	var carried := 0.0
	for index in points.size() - 1:
		var from := points[index]
		var to := points[index + 1]
		var length := from.distance_to(to)
		var drawn := dash <= 0.0 or fmod(carried, dash * 2.0) < dash
		carried += length
		if not drawn and length < dash:
			continue
		var clipped := _clip_line(from, to, area)
		if clipped.size() == 2:
			if dash > 0.0 and length >= dash:
				draw_dashed_line(clipped[0], clipped[1], color, width, dash, true, true)
			else:
				draw_line(clipped[0], clipped[1], color, width, true)


func _clip_line(from: Vector2, to: Vector2, area: Rect2) -> PackedVector2Array:
	var delta := to - from
	var start := 0.0
	var finish := 1.0
	for edge in [[-delta.x, from.x - area.position.x], [delta.x, area.end.x - from.x],
			[-delta.y, from.y - area.position.y], [delta.y, area.end.y - from.y]]:
		if is_zero_approx(edge[0]):
			if edge[1] < 0.0:
				return PackedVector2Array()
		elif edge[0] < 0.0:
			start = maxf(start, edge[1] / edge[0])
		else:
			finish = minf(finish, edge[1] / edge[0])
	if start > finish:
		return PackedVector2Array()
	return PackedVector2Array([from + delta * start, from + delta * finish])


static func value_at(xs: PackedFloat64Array, ys: PackedFloat64Array, x: float) -> float:
	if xs.is_empty() or x < xs[0] - 0.001 or x > xs[-1] + 0.001:
		return NAN
	var index := clampi(xs.bsearch(x), 1, xs.size() - 1)
	var share := clampf((x - xs[index - 1]) / (xs[index] - xs[index - 1]), 0.0, 1.0)
	return lerpf(ys[index - 1], ys[index], share)


func _draw_overlay() -> void:
	var font := get_theme_default_font()
	var area := plot()
	var taken := {}
	for handle in handles:
		var x := to_screen(handle.x, 1.0).x
		if x < area.position.x or x > area.end.x:
			continue
		overlay.draw_dashed_line(Vector2(x, area.position.y), Vector2(x, area.end.y), handle.color, 2.0, 6.0)
		var width := font.get_string_size(handle.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18
		var tab := Rect2(clampf(x - width / 2, area.position.x, area.end.x - width), area.end.y - 24, width, 22)
		# Labels that would overlap move up a row.
		var level := 0
		while taken.has(level) and taken[level].any(func(other: Rect2) -> bool: return other.grow(4).position.x < tab.end.x and other.grow(4).end.x > tab.position.x):
			level += 1
		taken.get_or_add(level, []).append(tab)
		tab.position.y -= level * 26
		overlay.draw_rect(tab, handle.color)
		overlay.draw_string(font, tab.position + Vector2(9, 16), handle.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.back)
	if is_nan(hover_x):
		return
	var cross := to_screen(hover_x, 1.0).x
	if cross < area.position.x - 1 or cross > area.end.x + 1:
		return
	overlay.draw_line(Vector2(cross, area.position.y), Vector2(cross, area.end.y), Color(Palette.ink, 0.5))
	for item in series:
		if item.kind == "line" and item.get("visible", true):
			var value := value_at(item.x, item.y, hover_x)
			if not is_nan(value):
				var spot := to_screen(hover_x, value)
				if area.has_point(spot):
					overlay.draw_circle(spot, 5.0, item.color, true, -1.0, true)
		elif item.kind == "segments":
			for part in item.parts:
				if part[0] <= hover_x and hover_x < part[2]:
					overlay.draw_circle(to_screen(hover_x, part[1]), 5.0, part[4], true, -1.0, true)
	if not readout.is_valid():
		return
	var lines: Array = readout.call(hover_x)
	var box_width := 0.0
	for line in lines:
		box_width = maxf(box_width, font.get_string_size(line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var box := Rect2(cross + 14, area.position.y + 8, box_width + 24, lines.size() * 20 + 12)
	if touch_mode:
		# Kept at the top so a finger never covers it.
		box.position = Vector2(area.position.x + 6 if cross > area.get_center().x else area.end.x - box.size.x - 6, area.position.y + 4)
	elif box.end.x > area.end.x:
		box.position.x = cross - 14 - box.size.x
	overlay.draw_rect(box, Color(Palette.panel, 0.96))
	overlay.draw_rect(box, Palette.hover, false, 1.0)
	for index in lines.size():
		overlay.draw_string(font, box.position + Vector2(12, 22 + index * 20), lines[index][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, lines[index][0])
