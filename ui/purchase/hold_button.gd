class_name HoldButton
extends Button
## A button that must be held down for a few seconds.

signal held

const SECONDS := 3.0

var _progress := 0.0


func _ready() -> void:
	set_process(false)
	button_down.connect(func() -> void: set_process(true))
	button_up.connect(_reset)
	add_theme_color_override("font_color", Palette.bad)


func _process(delta: float) -> void:
	_progress += delta / SECONDS
	queue_redraw()
	if _progress >= 1.0:
		_reset()
		held.emit()


func _reset() -> void:
	set_process(false)
	_progress = 0.0
	queue_redraw()


func _draw() -> void:
	if _progress > 0.0:
		draw_rect(Rect2(0, size.y - 5, size.x * _progress, 5), Palette.bad)
