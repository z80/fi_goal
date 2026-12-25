class_name Storage
## Files of one book. The journal holds one change per line and is the full history.
## The snapshot only makes opening faster and can always be rebuilt from the journal.

const KEEP_BACKUPS := 30

var folder: String
var _journal: FileAccess


func _init(path: String) -> void:
	folder = path
	DirAccess.make_dir_recursive_absolute(folder + "/backups")


## Writes to a temporary file first, so a crash leaves either the old or the new version.
static func write_safely(path: String, content: String) -> Error:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(path + ".tmp", path)


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		return {}
	return parser.data


## Returns every complete line. A half-written last line, left by a crash, is removed from the file.
func read_journal() -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var path := folder + "/journal.jsonl"
	if not FileAccess.file_exists(path):
		return lines
	var content := FileAccess.get_file_as_string(path)
	var damaged := not content.is_empty() and not content.ends_with("\n")
	var good := PackedStringArray()
	for line in content.split("\n", false):
		var parser := JSON.new()
		if parser.parse(line) == OK and parser.data is Dictionary:
			lines.append(parser.data)
			good.append(line)
		else:
			damaged = true
	if damaged:
		DirAccess.copy_absolute(path, path + ".damaged")
		write_safely(path, "\n".join(good) + ("\n" if good.size() > 0 else ""))
	return lines


func append(entries: Array) -> Error:
	if _journal == null:
		var path := folder + "/journal.jsonl"
		_journal = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if _journal == null:
			return FileAccess.get_open_error()
		_journal.seek_end()
	for entry: Dictionary in entries:
		_journal.store_string(JSON.stringify(entry) + "\n")
	_journal.flush()
	return _journal.get_error()


func close() -> void:
	if _journal != null:
		_journal.close()
		_journal = null


## Removes every trace of the data, including backups.
func erase_all() -> void:
	close()
	for file in ["journal.jsonl", "journal.jsonl.damaged", "snapshot.json"]:
		if FileAccess.file_exists(folder + "/" + file):
			DirAccess.remove_absolute(folder + "/" + file)
	for file in DirAccess.get_files_at(folder + "/backups"):
		DirAccess.remove_absolute(folder + "/backups/" + file)


## One copy of the journal per day, for the last 30 days that had one.
func back_up_daily() -> void:
	var path := folder + "/journal.jsonl"
	var copy := folder + "/backups/" + Time.get_date_string_from_system() + ".jsonl"
	if not FileAccess.file_exists(path) or FileAccess.file_exists(copy):
		return
	DirAccess.copy_absolute(path, copy)
	var names: Array = Array(DirAccess.get_files_at(folder + "/backups")).filter(
		func(name: String) -> bool: return name.ends_with(".jsonl"))
	names.sort()
	while names.size() > KEEP_BACKUPS:
		DirAccess.remove_absolute(folder + "/backups/" + names.pop_front())
