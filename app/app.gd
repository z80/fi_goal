extends Node
## Autoload "App": the open book, this device's preferences and the background worker.

signal book_changed(kinds: Array)
signal notice(message: String, is_error: bool)

var book: Book
var worker: Worker
var sync: Sync
## Where everything is stored; see _default_root.
var root := ""
var prefs := {}
## Set by the shell; forms open inside it.
var dialogs: Control
var phone := false

const DEFAULT_PREFS := {
	"theme": "system", "log": true, "excluded": [], "pace": "planned", "alone": false, "tips": true, "median": false,
	"layers": {"plan": true, "plan_range": false, "real": true, "today": true, "today_range": true, "goal": true},
	"book": "", "books": [], "paths": 0}


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	var at := arguments.find("--data-dir")
	root = arguments[at + 1] if at >= 0 and at + 1 < arguments.size() else _default_root()
	root = ProjectSettings.globalize_path(root).trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(root + "books")
	if Storage.write_safely(root + "write_test", "") != OK:
		_give_up("FI Goal keeps its data in its own folder, but cannot write to:\n%s\n\nMove the app to a folder you may write to." % root)
		return
	DirAccess.remove_absolute(root + "write_test")
	if OS.has_feature("template") and not OS.has_feature("mobile"):
		_remove_empty_user_folder()
	elif OS.has_feature("editor"):
		# Keeps Godot from treating the data as part of the project.
		Storage.write_safely(root + ".gdignore", "")
	prefs = Storage.read_json(root + "prefs.json")
	prefs.merge(DEFAULT_PREFS.duplicate(true))
	prefs.layers.merge(DEFAULT_PREFS.layers)
	worker = Worker.new()
	add_child(worker)
	open_book(prefs.book if prefs.book in prefs.books else "")
	sync = Sync.new()
	add_child(sync)
	at = arguments.find("--import-file")
	if at >= 0 and at + 1 < arguments.size():
		var error := import_file(arguments[at + 1])
		print("import: ", "done" if error == "" else error)


## The app is portable: its data is in the folder "data" next to the program.
## Started from the editor it uses "data" in the project folder. Phones allow only their private folder.
func _default_root() -> String:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return "user://"
	if OS.has_feature("editor"):
		return "res://data"
	return OS.get_executable_path().get_base_dir().path_join("data")


## Godot always creates a folder in AppData. The app does not use it, so it is removed again.
## Only empty folders can be removed this way.
func _remove_empty_user_folder() -> void:
	var folder := OS.get_user_data_dir()
	DirAccess.remove_absolute(folder.path_join("shader_cache"))
	for level in 3:
		if not DirAccess.dir_exists_absolute(folder) or not DirAccess.get_files_at(folder).is_empty() or not DirAccess.get_directories_at(folder).is_empty():
			return
		DirAccess.remove_absolute(folder)
		folder = folder.get_base_dir()


func _give_up(message: String) -> void:
	printerr(message)
	if DisplayServer.get_name() != "headless":
		OS.alert(message, "FI Goal")
	OS.kill(OS.get_process_id())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and book != null:
		book.save_snapshot()


func _exit_tree() -> void:
	if book != null:
		book.close()
	if OS.has_feature("template") and not OS.has_feature("mobile"):
		_remove_empty_user_folder()


func save_prefs() -> void:
	Storage.write_safely(root + "prefs.json", JSON.stringify(prefs, "\t"))


## Opens a book by id; an empty id creates a new private one with starting values.
func open_book(id: String, empty := false) -> void:
	if sync != null and sync.on:
		sync.set_on(false)
	if book != null:
		book.changed.disconnect(_on_changed)
		book.close()
	var fresh := id.is_empty()
	if fresh:
		id = Book.new_id()
	book = Book.open(root + "books/" + id)
	book.changed.connect(_on_changed)
	if fresh:
		prefs.books.append(id)
		if not empty:
			_seed()
	prefs.book = id
	save_prefs()
	_convert_trips()
	book_changed.emit(Schema.KINDS.keys())


## Removes an empty copy of a family book that could not be joined, and returns to the book before.
func discard_book(id: String, previous: String) -> void:
	if id != prefs.book or not previous in prefs.books or not book.operations.is_empty():
		return
	var folder := book.storage.folder
	open_book(previous)
	prefs.books.erase(id)
	save_prefs()
	for place: String in [folder + "/backups", folder]:
		for file in DirAccess.get_files_at(place):
			DirAccess.remove_absolute(place + "/" + file)
		DirAccess.remove_absolute(place)


func _on_changed(kinds: Array) -> void:
	book_changed.emit(kinds)


## Older versions kept trips apart from bills. They become planned expenses, and their payments follow.
## A joined app leaves this to the master.
func _convert_trips() -> void:
	if book.meta.mode == "joined" or book.list("trip").is_empty():
		return
	var changes := []
	for trip in book.list("trip"):
		changes.append({"k": "bill", "r": trip.id, "f": {"name": trip.name, "cents": trip.cents, "unit": "years" if trip.yearly else "once", "every": 1,
			"next": trip.from, "area": "travel", "pause": trip.pause}})
		changes.append({"k": "trip", "r": trip.id, "f": {}, "del": true})
		for purchase in book.list("purchase"):
			if purchase.charge == "trip:" + trip.id:
				changes.append({"k": "purchase", "r": purchase.id, "f": {"charge": "bill:" + trip.id, "due": trip.from, "area": "travel"}})
	if report(book.commit(changes)):
		book.forget_undo()


## Starting values: three empty accounts, a weekly allowance from Saturday and the default goal.
func _seed() -> void:
	var today := Dates.today()
	var saturday := Dates.text(today - posmod(Dates.weekday(today) - 5, 7))
	var changes := [
		{"k": "settings", "r": "settings", "f": {"plan_start": Dates.text(today)}},
		{"k": "goal", "r": "goal", "f": {"mode": "amount", "cents": 230000000, "prices_of": "2025-12-01"}},
		{"k": "expenses", "r": "expenses", "f": {"cents": 7000000, "prices_of": "2025-12-01"}},
		{"k": "breaks", "r": "breaks", "f": {"mode": "savings"}},
		{"k": "allowance", "r": Book.new_id(), "f": {"cents": 100000, "period": "week", "start_day": 5, "from": saturday}},
		{"k": "person", "r": "me", "f": {"name": "Me"}},
		{"k": "job", "r": "job", "f": {"name": "Current job", "person": "me", "end": "2027-12-01"}},
		{"k": "destination", "r": "hysa", "f": {"name": "HYSA", "color": "4cc38a", "market": "cash", "mean": 0.033, "volatility": 0.005, "order": 1}},
		{"k": "destination", "r": "brokerage", "f": {"name": "Brokerage", "color": "5b8def", "order": 2, "share": 1.0}},
		{"k": "destination", "r": "401k", "f": {"name": "401k", "color": "c4a7ff", "person": "me", "open": "date", "open_date": "2040-06-01", "order": 3}},
	]
	book.commit(changes)


## Changes one record and tells the user when that was not possible.
func change(kind: String, id: String, fields: Dictionary) -> bool:
	return report(book.put(kind, id, fields))


func report(error: String, success := "") -> bool:
	if error != "":
		notice.emit(error, true)
	elif success != "":
		notice.emit(success, false)
	return error == ""


func import_file(path: String) -> String:
	var content := Storage.read_json(path)
	if content.is_empty():
		return "The file could not be read."
	if content.get("format", "") != "fi_goal":
		return "This is not an FI Goal file."
	open_book("", true)
	var error := book.import_records(content)
	book_changed.emit(Schema.KINDS.keys())
	return error


func export_file(path: String) -> String:
	var error := Storage.write_safely(path, JSON.stringify(book.export_records(), "\t"))
	return "" if error == OK else error_string(error)


## Destination ids that count in the totals; at least one always does.
func chosen() -> Array:
	var ids := book.list("destination", "order").map(func(record: Dictionary) -> String: return record.id)
	var left := ids.filter(func(id: String) -> bool: return not id in prefs.excluded)
	return left if not left.is_empty() else ids


func set_chosen(id: String, on: bool) -> bool:
	var excluded: Array = prefs.excluded.filter(func(other: String) -> bool: return other != id and book.has("destination", other))
	if not on:
		excluded.append(id)
		if excluded.size() >= book.list("destination").size():
			return false
	prefs.excluded = excluded
	save_prefs()
	return true


func path_count() -> int:
	return int(prefs.paths) if prefs.paths > 0 else (2000 if OS.has_feature("mobile") else 10000)


func is_dark() -> bool:
	if prefs.theme == "system":
		return DisplayServer.is_dark_mode() if DisplayServer.is_dark_mode_supported() else true
	return prefs.theme == "dark"
