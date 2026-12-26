extends ScrollContainer
## Sharing, members, invites, books, history and the look of the app.


func title() -> String:
	return "Family"


func _ready() -> void:
	%Columns.vertical = App.phone
	App.book_changed.connect(func(_kinds: Array) -> void: refresh())
	App.sync.state_changed.connect(refresh)
	refresh()


func refresh() -> void:
	Ui.clear(%First)
	Ui.clear(%Second)
	_sharing(%First)
	if App.book.meta.mode != "private":
		_members(%First)
	_books(%Second)
	_history(%Second)
	_look(%Second)


func _card(parent: Control, heading: String, help: String, hint := "") -> VBoxContainer:
	var panel := PanelContainer.new()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	column.add_child(Help.on(Ui.label(heading, 17), help))
	if hint != "":
		column.add_child(Ui.label(hint, 13, Palette.faint, true))
	parent.add_child(panel)
	return column


func _buttons(column: VBoxContainer, entries: Array) -> void:
	var line := HFlowContainer.new()
	for entry: Array in entries:
		line.add_child(Ui.button(entry[0], entry[1], 36.0))
	column.add_child(line)


# ---------------------------------------------------------------- sharing

func _sharing(parent: Control) -> void:
	var mode: String = App.book.meta.mode
	if mode == "private":
		var column := _card(parent, "Only on this device", "family:sharing", "Share this book to budget together. This app then becomes the master that the others sync with on your home Wi-Fi.")
		_buttons(column, [["Share this book", _share], ["Join a family", func() -> void: PairDialog.open()]])
		return
	var name: String = App.book.fetch("settings").name
	if mode == "master":
		var column := _card(parent, "%s: this app is the master" % name, "family:sharing", "Press Sync here and on the other devices. They exchange changes while the buttons are down.")
		column.add_child(Ui.row("Address of this device", ", ".join(Sync.addresses()) if not Sync.addresses().is_empty() else "no network"))
		_sync_lines(column)
		return
	var column := _card(parent, "%s: joined" % name, "family:sharing", "Press Sync here and on the master while both are on the home Wi-Fi.")
	column.add_child(Ui.row("Changes waiting to be sent", str(App.book.unsynced().size())))
	_sync_lines(column)
	var entries := [["Master's address", _address], ["Join again", func() -> void: PairDialog.open()]]
	if App.book.me().role == "owner":
		entries.append(["Make this device the master", _take_over])
	_buttons(column, entries)


func _sync_lines(column: VBoxContainer) -> void:
	if App.sync.on:
		column.add_child(Ui.label(App.sync.status, 14, Palette.good, true))
	if App.sync.problem != "":
		column.add_child(Ui.label(App.sync.problem, 14, Palette.bad, true))


func _share() -> void:
	Form.open("Share this book", {"owner": "", "name": "Our savings"}, [
		{"field": "owner", "label": "Your name", "type": "text", "required": true},
		{"field": "name", "label": "Name of the family book", "type": "text", "required": true}],
		func(fields: Dictionary) -> String:
			App.sync.share(fields.owner, fields.name)
			return "")


## The way with a code, when the devices do not find each other.
func use_code(member: Dictionary) -> void:
	if member.is_empty():
		_join()
	else:
		_show_invite(member.id)


func _join() -> void:
	Form.open("Join a family", {"invite": ""}, [
		{"type": "note", "label": "Paste or type the invite from the master. Capitals, spaces and dashes do not matter. Your private book stays separate."},
		{"field": "invite", "label": "Invite", "type": "text", "required": true, "paste": true, "hint": "FG-..."}],
		func(fields: Dictionary) -> String:
			var error := App.sync.join(fields.invite)
			if error == "":
				App.notice.emit("Press Sync on this device and on the master.", false)
			return error)


func _address() -> void:
	Form.open("Master's address", {"address": App.book.meta.get("address", "")}, [
		{"type": "note", "label": "Only needed when the devices do not find each other. The master shows its address on its Family tab."},
		{"field": "address", "label": "Address", "type": "text", "hint": "192.168.1.20"}],
		func(fields: Dictionary) -> String:
			if fields.address != "" and not fields.address.is_valid_ip_address():
				return "Enter an address such as 192.168.1.20"
			App.book.meta["address"] = fields.address
			App.book.save_meta()
			return "")


func _take_over() -> void:
	Form.open("Make this device the master", {}, [
		{"type": "note", "label": "Do this when the old master is lost or you want to replace it. Sync with the old master first if you still can. Afterwards everybody, including the old master, needs a new invite. Changes they have not sent yet are kept."}],
		func(_fields: Dictionary) -> String:
			App.sync.take_over()
			return "")


# ---------------------------------------------------------------- members

func _members(parent: Control) -> void:
	var column := _card(parent, "People", "family:people")
	var owner: bool = App.book.me().role == "owner"
	var seen := App.sync.last_seen() if App.book.meta.mode == "master" else {}
	for member in App.book.list("member", "name"):
		var note: String = member.role + (", sees savings" if Access.has_savings(member) else "")
		var last := ""
		if member.id == App.book.meta.member_id:
			last = "you"
		elif seen.has(member.id):
			last = Dates.short_text(int((seen[member.id] + Time.get_time_zone_from_system().bias * 60) / 86400.0))
		elif App.book.meta.mode == "master":
			last = "not joined yet"
		column.add_child(Ui.entry(member.name, last, note, func() -> void: _edit_member(member), Color(member.color)))
	if owner:
		if App.book.meta.mode == "master":
			_buttons(column, [["Add a person", func() -> void: _edit_member({})]])
		else:
			column.add_child(Ui.label("New people are invited on the master.", 13, Palette.faint, true))


func _edit_member(member: Dictionary) -> void:
	if App.book.me().role != "owner":
		return
	var fresh := member.is_empty()
	if fresh:
		member = Schema.defaults("member")
		member["id"] = Book.new_id()
		member.color = Palette.MEMBER_COLORS[App.book.list("member").size() % Palette.MEMBER_COLORS.size()]
	var own: bool = member.id == App.book.meta.member_id
	var fields := [{"field": "name", "label": "Name", "type": "text", "required": true}]
	if not own:
		fields.append_array([
			{"field": "role", "label": "Role", "type": "choice", "options": [["member", "Member: logs purchases"], ["editor", "Editor: also changes the budget"], ["owner", "Owner: everything"]]},
			{"field": "savings", "label": "May see savings, incomes and the goal", "type": "bool", "when": func(v: Dictionary) -> bool: return v.role != "owner"}])
	var renew := func() -> void:
		(func() -> void: PairDialog.open(App.book.fetch("member", member.id))).call_deferred()
	fields.append({"type": "note", "label": "An editor needs savings access to change the goal and accounts."})
	Form.open("Add a person" if fresh else member.name, member, fields, func(answer: Dictionary) -> String:
		var changes := [{"k": "member", "r": member.id, "f": answer.merged({"color": member.color})}]
		if fresh:
			changes.append({"k": "person", "r": Book.new_id(), "f": {"name": answer.name, "member": member.id}})
		var error := App.book.commit(changes)
		if error == "" and fresh and App.book.meta.mode == "master":
			renew.call()
		return error,
		(func() -> void: App.report(App.book.remove("member", member.id), "Removed")) if not fresh and not own else Callable(), "Remove")
	if not fresh and App.book.meta.mode == "master":
		var buttons: HBoxContainer = App.dialogs.get_child(-1).get_node("%Buttons") if App.dialogs.get_child(-1).has_node("%Buttons") else null
		if buttons != null:
			buttons.add_child(Ui.button("Invite a device", func() -> void:
				App.dialogs.get_child(-1).queue_free()
				renew.call(), 46.0))


func _show_invite(member_id: String) -> void:
	var text := App.sync.invite(member_id)
	var groups := text.split("-")
	var readable := "-".join(groups.slice(0, 8)) + "-\n" + "-".join(groups.slice(8))
	Form.open("Invite for " + App.book.fetch("member", member_id).name, {}, [
		{"type": "note", "label": "In the app on the other device: Family, Join a family. Send the invite privately or type it there. It works once, for one device, within 24 hours."},
		{"type": "code", "label": readable},
		{"type": "note", "label": "Then press Sync on both devices."}],
		func(_fields: Dictionary) -> String:
			DisplayServer.clipboard_set(text)
			App.notice.emit("Invite copied", false)
			return "")
	var form: Form = App.dialogs.get_child(-1)
	form.get_node("%Save").text = "Copy"


# ---------------------------------------------------------------- books

func _books(parent: Control) -> void:
	var column := _card(parent, "Books", "family:books")
	var entries := []
	for id: String in App.prefs.books:
		var name := id
		if id == App.prefs.book:
			name = _book_name(App.book.fetch("settings").name, App.book.meta.mode)
		else:
			var meta := Storage.read_json(App.root + "books/" + id + "/meta.json")
			var snapshot := Storage.read_json(App.root + "books/" + id + "/snapshot.json")
			name = _book_name(snapshot.get("records", {}).get("settings", {}).get("settings", {}).get("name", meta.get("name", "Book")), meta.get("mode", "private"))
		entries.append([id, name])
	column.add_child(Ui.options(entries, App.prefs.book, func(id: String) -> void: App.open_book.call_deferred(id)))
	_buttons(column, [["New private book", func() -> void: App.open_book("")], ["Export", _export], ["Import", _import]])


func _book_name(name: String, mode: String) -> String:
	return "%s (%s)" % [name, {"private": "private", "master": "family, master", "joined": "family"}[mode]]


func _file_dialog(mode: FileDialog.FileMode, action: Callable) -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.use_native_dialog = true
	dialog.filters = ["*.json;FI Goal data"]
	dialog.current_file = "fi_goal_%s.json" % Dates.text(Dates.today()) if mode == FileDialog.FILE_MODE_SAVE_FILE else ""
	dialog.file_selected.connect(action)
	add_child(dialog)
	dialog.popup_centered_ratio(0.8)


func _export() -> void:
	_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, func(path: String) -> void: App.report(App.export_file(path), "Exported"))


func _import() -> void:
	_file_dialog(FileDialog.FILE_MODE_OPEN_FILE, func(path: String) -> void: App.report(App.import_file(path), "Imported as a new book"))


# ---------------------------------------------------------------- history

const KIND_NAMES := {"settings": "assumptions", "allowance": "allowance", "purchase": "purchase", "bill": "planned expense", "trip": "trip", "goal": "goal", "expenses": "yearly expenses",
	"person": "person", "job": "job", "breaks": "breaks", "destination": "destination", "checkpoint": "balance", "deposit": "money added", "item": "planned purchase", "saved_plan": "saved plan", "member": "member"}


func _history(parent: Control) -> void:
	var column := _card(parent, "Latest changes", "family:history")
	var latest := App.book.operations.filter(func(operation: Dictionary) -> bool: return operation.has("f"))
	latest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t > b.t)
	for operation: Dictionary in latest.slice(0, 12):
		var who: String = App.book.fetch("member", operation.by).name if App.book.has("member", operation.by) else ""
		var action := "deleted" if operation.get("del", false) else ("changed" if operation.has("was") else "added")
		var record := App.book.fetch(operation.k, operation.r)
		var name: String = record.get("name", record.get("category", ""))
		var text := "%s %s %s" % [KIND_NAMES[operation.k].capitalize(), name, action]
		if operation.k == "purchase" and operation.f.has("cents"):
			text += ", " + Money.full(operation.f.cents)
		var when := Time.get_datetime_string_from_unix_time(int(operation.t / 1000.0) + Time.get_time_zone_from_system().bias * 60, true)
		column.add_child(Ui.entry(text, when.substr(5, 11), who, func() -> void: _restore(operation)))


func _restore(operation: Dictionary) -> void:
	var lines := PackedStringArray()
	for field: String in operation.get("was", {}):
		if operation.f.get(field) != operation.was[field] and not operation.was[field] is Dictionary:
			lines.append("%s: %s, was %s" % [field, operation.f.get(field), operation.was[field]])
	Form.open("Take this change back?", {}, [{"type": "note", "label": "\n".join(lines) if not lines.is_empty() else "The record returns to how it was before."}],
		func(_fields: Dictionary) -> String: return App.book.commit([Book.reversed_change(operation)]))


# ---------------------------------------------------------------- look

func _look(parent: Control) -> void:
	var column := _card(parent, "This device", "family:device")
	column.add_child(Ui.label("Theme", 13, Palette.faint))
	column.add_child(Ui.options([["system", "Like the system"], ["dark", "Dark"], ["light", "Light"]], App.prefs.theme, func(value: String) -> void:
		App.prefs.theme = value
		App.save_prefs()
		get_tree().reload_current_scene.call_deferred()))
	column.add_child(Ui.label("Simulated futures (more is smoother but slower)", 13, Palette.faint))
	column.add_child(Ui.options([[0, "Automatic"], [1000, "1,000"], [2000, "2,000"], [5000, "5,000"], [10000, "10,000"]], int(App.prefs.paths), func(value: int) -> void:
		App.prefs.paths = value
		App.save_prefs()))
	if not App.phone:
		column.add_child(Ui.check("Explain things when the mouse rests on them", App.prefs.tips, func(on: bool) -> void:
			App.prefs.tips = on
			App.save_prefs()
			get_tree().reload_current_scene.call_deferred()))
