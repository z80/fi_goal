extends Control
## Menu, title, undo and sync around the current screen. Rearranges itself for narrow windows.

const PHONE_WIDTH := 700.0
const SCREENS := {
	"Allowance": preload("res://ui/allowance/allowance_screen.tscn"),
	"Spending": preload("res://ui/spending/spending_screen.tscn"),
	"Forecast": preload("res://ui/forecast/forecast_screen.tscn"),
	"Purchase": preload("res://ui/purchase/purchase_screen.tscn"),
	"Plan": preload("res://ui/plan/plan_screen.tscn"),
	"Family": preload("res://ui/family/family_screen.tscn"),
}

static var current := "Allowance"

var screen: Control
var _keyboard := 0


func _ready() -> void:
	App.dialogs = %Dialogs
	App.phone = size.x < PHONE_WIDTH
	App.notice.connect(_show_notice)
	App.book_changed.connect(func(_kinds: Array) -> void: _refresh_top())
	%Undo.pressed.connect(func() -> void: App.report(App.book.undo(), "Undone"))
	%Sync.toggled.connect(_on_sync)
	App.sync.state_changed.connect(_refresh_top)
	resized.connect(_on_resized)
	_arrange()
	_open(current)


func _on_resized() -> void:
	var phone := size.x < PHONE_WIDTH
	if phone != App.phone:
		App.phone = phone
		_arrange()
		_open(current)


func _process(_delta: float) -> void:
	# Keeps the fields visible above the phone's keyboard.
	var height := DisplayServer.virtual_keyboard_get_height() if OS.has_feature("mobile") else 0
	if height != _keyboard:
		_keyboard = height
		%Margin.offset_bottom = -height / get_window().content_scale_factor
		%Dialogs.offset_bottom = %Margin.offset_bottom


func _arrange() -> void:
	Help.enabled = App.prefs.tips and not App.phone
	%Body.vertical = App.phone
	%Tabs.vertical = not App.phone
	%Body.move_child(%Tabs, 1 if App.phone else 0)
	for side in ["left", "top", "right", "bottom"]:
		%Margin.add_theme_constant_override("margin_" + side, 10 if App.phone else 16)
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		%Margin.add_theme_constant_override("margin_top", 10 + int(safe.position.y / get_window().content_scale_factor))
	%Undo.visible = not App.phone
	%Tabs.add_theme_constant_override("separation", 3 if App.phone else 6)
	Help.on(%Undo, "undo")
	Help.on(%Sync, "sync")
	Help.on(%Status, "status")


func open_names() -> Array:
	return SCREENS.keys().filter(func(title: String) -> bool: return title != "Forecast" or App.book.sees_savings())


func _open(title: String) -> void:
	Help.enabled = App.prefs.tips and not App.phone
	if not title in open_names():
		title = "Allowance"
	current = title
	Ui.clear(%Tabs)
	for name: String in open_names():
		var tab := Ui.button(name, func() -> void: _open.call_deferred(name), 42.0)
		tab.toggle_mode = true
		tab.button_pressed = name == title
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if App.phone:
			tab.add_theme_font_size_override("font_size", 11)
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				var tight: StyleBoxFlat = get_theme_stylebox(state, "Button").duplicate()
				tight.set_content_margin_all(2)
				tab.add_theme_stylebox_override(state, tight)
		else:
			tab.custom_minimum_size.x = 120
		Help.on(tab, "tab:" + name)
		%Tabs.add_child(tab)
	Ui.clear(%Screen)
	screen = SCREENS[title].instantiate()
	%Screen.add_child(screen)
	%Title.text = screen.title()
	_refresh_top()


func _on_sync(pressed: bool) -> void:
	if pressed and App.book.meta.mode == "private":
		%Sync.set_pressed_no_signal(false)
		App.notice.emit("Share this book or join a family first.", false)
		_open("Family")
		return
	if pressed != App.sync.on:
		App.sync.set_on(pressed)


func _refresh_top() -> void:
	%Undo.disabled = not App.book.can_undo()
	%Sync.visible = App.book.meta.mode != "private" or not App.phone
	%Sync.set_pressed_no_signal(App.sync.on)
	var text := App.sync.status
	var color := Palette.faint
	if not App.sync.on and App.book.meta.mode != "private":
		var last: int = App.prefs.get("synced", 0)
		var age := Time.get_unix_time_from_system() - last
		text = "Not synced yet" if last == 0 else "Synced " + _ago(age)
		if age > 2 * 86400:
			color = Palette.forecast
	%Status.text = text
	Ui.style(%Status, 12, color)
	# Tabs follow the rights, which can change during a sync.
	if %Tabs.get_child_count() > 0 and %Tabs.get_child_count() != open_names().size():
		_open.call_deferred(current)


static func _ago(seconds: float) -> String:
	if seconds < 90:
		return "just now"
	if seconds < 5400:
		return "%d minutes ago" % roundi(seconds / 60.0)
	if seconds < 129600:
		return "%d hours ago" % roundi(seconds / 3600.0)
	return "%d days ago" % roundi(seconds / 86400.0)


func _show_notice(message: String, is_error: bool) -> void:
	%NoticeText.text = message
	Ui.style(%NoticeText, 14, Palette.bad if is_error else Palette.ink)
	%Notice.show()
	await get_tree().create_timer(6.0 if is_error else 2.5).timeout
	if is_instance_valid(self) and %NoticeText.text == message:
		%Notice.hide()
