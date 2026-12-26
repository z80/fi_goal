class_name Palette
## Colors and the shared theme. Each color keeps one meaning on every screen.

static var dark := true
static var back := Color("14171c")
static var panel := Color("1d2129")
static var raised := Color("2a303a")
static var hover := Color("353d4a")
static var grid := Color("2a303a")
static var ink := Color("e8eaed")
static var faint := Color("8b93a1")
static var plan := Color("5b8def")
static var forecast := Color("f2a33a")
static var good := Color("4cc38a")
static var bad := Color("ff5a5f")
static var handle := Color("c4a7ff")

const MEMBER_COLORS := ["5b8def", "f2a33a", "4cc38a", "c4a7ff", "ff8fa3", "5fd4d6"]


static func use(is_dark: bool) -> void:
	dark = is_dark
	back = Color("14171c") if dark else Color("f3f5f8")
	panel = Color("1d2129") if dark else Color("ffffff")
	raised = Color("2a303a") if dark else Color("e1e6ed")
	hover = Color("353d4a") if dark else Color("d3dae4")
	grid = Color("2a303a") if dark else Color("dde2e9")
	ink = Color("e8eaed") if dark else Color("1a1d23")
	faint = Color("8b93a1") if dark else Color("5f6875")
	plan = Color("5b8def") if dark else Color("2f63cc")
	forecast = Color("f2a33a") if dark else Color("b96a00")
	good = Color("4cc38a") if dark else Color("1d8a55")
	bad = Color("ff5a5f") if dark else Color("d0252b")
	handle = Color("c4a7ff") if dark else Color("7a4fd0")


static func box(color: Color, margin: float, radius := 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 15
	for type in ["Label", "CheckBox", "Button", "LineEdit", "OptionButton", "CheckButton"]:
		theme.set_color("font_color", type, ink)
	for type in ["Button", "OptionButton", "CheckBox"]:
		for state in ["font_hover_color", "font_focus_color", "font_hover_pressed_color", "font_pressed_color"]:
			theme.set_color(state, type, ink)
		theme.set_color("font_disabled_color", type, faint)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_placeholder_color", "LineEdit", faint)
	theme.set_color("caret_color", "LineEdit", ink)
	theme.set_stylebox("panel", "PanelContainer", box(panel, 14))
	for type in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, box(raised, 10, 8))
		theme.set_stylebox("hover", type, box(hover, 10, 8))
		theme.set_stylebox("pressed", type, box(Color("4a7ce0"), 10, 8))
		theme.set_stylebox("hover_pressed", type, box(Color("4a7ce0"), 10, 8))
		theme.set_stylebox("disabled", type, box(Color(raised, 0.4), 10, 8))
		theme.set_stylebox("focus", type, _outline())
	var field := box(back, 10, 8)
	field.border_color = hover
	field.set_border_width_all(1)
	theme.set_stylebox("normal", "LineEdit", field)
	theme.set_stylebox("read_only", "LineEdit", field)
	theme.set_stylebox("focus", "LineEdit", _outline())
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		theme.set_stylebox(state, "CheckBox", box(Color.TRANSPARENT, 5))
	theme.set_stylebox("focus", "CheckBox", _outline())
	for state in ["checked", "unchecked"]:
		theme.set_icon(state, "CheckBox", _check_icon(state == "checked"))
	var tip := box(raised, 10, 8)
	tip.border_color = hover
	tip.set_border_width_all(1)
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", ink)
	theme.set_font_size("font_size", "TooltipLabel", 14)
	theme.set_stylebox("panel", "PopupMenu", box(raised, 8, 8))
	theme.set_stylebox("hover", "PopupMenu", box(hover, 6, 6))
	theme.set_color("font_color", "PopupMenu", ink)
	theme.set_color("font_hover_color", "PopupMenu", ink)
	theme.set_constant("v_separation", "PopupMenu", 12)
	theme.set_constant("separation", "BoxContainer", 10)
	theme.set_constant("separation", "VBoxContainer", 8)
	theme.set_constant("separation", "HBoxContainer", 10)
	return theme


static func _outline() -> StyleBoxFlat:
	var style := box(Color.TRANSPARENT, 10, 8)
	style.draw_center = false
	style.border_color = plan
	style.set_border_width_all(1)
	return style


static func _check_icon(on: bool) -> ImageTexture:
	var image := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	image.fill(Color("aab2c0") if dark else Color("6b7482"))
	if on:
		for step in 11:
			image.fill_rect(Rect2i(3 + step, 8 + step if step < 4 else 14 - step, 2, 3), panel)
	else:
		image.fill_rect(Rect2i(2, 2, 14, 14), panel)
	return ImageTexture.create_from_image(image)
