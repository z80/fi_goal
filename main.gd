extends Control
## Applies the theme and the screen scale, then shows the shell.

const SHELL := preload("res://ui/shell.tscn")


func _ready() -> void:
	if "--import-file" in OS.get_cmdline_user_args() and DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	get_window().min_size = Vector2i(360, 560)
	_apply_scale()
	Palette.use(App.is_dark())
	RenderingServer.set_default_clear_color(Palette.back)
	theme = Palette.make_theme()
	add_child(SHELL.instantiate())
	DisplayServer.set_system_theme_change_callback(func() -> void:
		if App.prefs.theme == "system":
			get_tree().reload_current_scene.call_deferred())


## Sizes are in units of 1/96 inch on a desktop and 1/160 inch on a phone, whatever the pixel density.
func _apply_scale() -> void:
	var factor := 1.0
	if OS.has_feature("mobile"):
		factor = DisplayServer.screen_get_dpi() / 160.0
	elif DisplayServer.get_name() != "headless":
		factor = DisplayServer.screen_get_dpi() / 96.0
	get_window().content_scale_factor = clampf(factor, 1.0, 4.0)
