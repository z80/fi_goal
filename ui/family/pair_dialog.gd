class_name PairDialog
extends Control
## Joining without typing. On the master it invites one person; on the other device it looks for a master.

var member := {}
var _pairing: Pairing
var _was_on := false
var _title: Label
var _hint: Label
var _number: Label
var _problem: Label
var _yes: Button
var _no: Button
var _other: Button


## With a member this is the master's side.
static func open(invited := {}) -> PairDialog:
	var dialog := PairDialog.new()
	dialog.member = invited
	App.dialogs.add_child(dialog)
	return dialog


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
	panel.custom_minimum_size.x = minf(460.0, get_viewport_rect().size.x - 20.0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	_title = Ui.label("", 19)
	_hint = Ui.label("", 14, Palette.faint, true)
	_number = Ui.label("", 48, Palette.good)
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_problem = Ui.label("", 14, Palette.bad, true)
	for node: Label in [_title, _hint, _number, _problem]:
		column.add_child(node)
	_yes = Ui.button("Yes, they match", _answer.bind(true), 48.0)
	_no = Ui.button("No", _answer.bind(false), 48.0)
	var answers := HBoxContainer.new()
	for button: Button in [_no, _yes]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		answers.add_child(button)
	column.add_child(answers)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	_other = Ui.button("Use a code instead", _use_code, 44.0)
	bottom.add_child(_other)
	bottom.add_child(Ui.button("Close", close, 44.0))
	column.add_child(bottom)
	if member.is_empty():
		_pairing = Pairing.new()
		_pairing.changed.connect(_refresh)
		add_child(_pairing)
	else:
		_was_on = App.sync.on
		App.sync.pairing_changed.connect(_refresh)
		App.sync.start_inviting(member.id)
	_refresh()


func _refresh() -> void:
	if is_queued_for_deletion():
		return
	var number := ""
	_problem.text = ""
	if _pairing != null:
		_title.text = "Join a family"
		number = _pairing.number
		_problem.text = _pairing.problem
		if number != "":
			_hint.text = "%s: does the master show the same number?" % _pairing.family
		else:
			_hint.text = "Looking for the master on this Wi-Fi. On the master, open Family, press your name and then \"Invite a device\"."
	else:
		var pairing: Dictionary = App.sync.pairing
		_title.text = "Invite a device for " + member.name
		_hint.text = "On the other device, open Family and press \"Join a family\". Both must be on the same Wi-Fi."
		match pairing.get("state", ""):
			"number":
				number = pairing.number
				_hint.text = "%s wants to join. Does it show the same number?" % (pairing.device if pairing.device != "" else "A device")
			"accepted":
				_hint.text = "Confirmed. Now press \"Yes, they match\" on the other device."
			"joined":
				App.notice.emit("%s has joined" % member.name, false)
				close()
				return
		if not App.sync.on:
			_problem.text = App.sync.problem
	_number.text = number
	_number.visible = number != ""
	_yes.get_parent().visible = number != ""
	_problem.visible = _problem.text != ""
	_other.visible = number == ""


func _answer(same: bool) -> void:
	if _pairing == null:
		App.sync.answer_pairing(same)
	elif same:
		_pairing.accept()
		queue_free()
	else:
		_pairing.refuse()


func _use_code() -> void:
	var invited := member
	close()
	App.dialogs.get_parent().screen.use_code(invited)


func close() -> void:
	if _pairing == null:
		var joined: bool = App.sync.pairing.get("state", "") in ["accepted", "joined"]
		App.sync.stop_inviting()
		# Listening goes on when a device is about to sync, or when it was on before.
		if not joined and not _was_on:
			App.sync.set_on(false)
	queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		close()
