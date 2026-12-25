class_name Book
extends RefCounted
## One complete set of data. Everything changes through small recorded operations.
##
## An operation is a Dictionary: id, k (kind), r (record id), f (fields), t (edit time in ms),
## by (member id), s (number given by the master, 0 until synced), g (shared by edits made together),
## was (replaced values, for undo and history) and del (true for a deletion).

signal changed(kinds: Array)

const SNAPSHOT_EVERY := 200
const TERM_RANGE := 1000000000

var storage: Storage
var meta := {}
var operations: Array[Dictionary] = []
var last_error := ""

var _records := {}
var _stamps := {}
var _by_id := {}
var _undo: Array[String] = []
var _lines := 0
var _snapshot_line := 0
var _last_time := 0


static func new_id() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()


static func open(folder: String) -> Book:
	var book := Book.new()
	book.storage = Storage.new(folder)
	book.meta = Storage.read_json(folder + "/meta.json")
	if book.meta.is_empty():
		book.meta = {"book_id": new_id(), "mode": "private", "member_id": "", "term": 0, "last_seq": 0, "clock_offset": 0}
		book.save_meta()
	book._load()
	book.storage.back_up_daily()
	return book


func save_meta() -> void:
	Storage.write_safely(storage.folder + "/meta.json", JSON.stringify(meta, "\t"))


func close() -> void:
	save_snapshot()
	storage.close()


func save_snapshot() -> void:
	var content := {"format": 1, "lines": _lines, "records": _records, "stamps": _stamps}
	if Storage.write_safely(storage.folder + "/snapshot.json", JSON.stringify(content)) == OK:
		_snapshot_line = _lines


func _load() -> void:
	var lines := storage.read_journal()
	_lines = lines.size()
	var snapshot := Storage.read_json(storage.folder + "/snapshot.json")
	var from := 0
	if snapshot.get("format", 0) == 1 and int(snapshot.lines) <= _lines:
		_records = snapshot.records
		_stamps = snapshot.stamps
		from = int(snapshot.lines)
		_snapshot_line = from
		for kind: String in _records:
			for id: String in _records[kind]:
				var plain: Dictionary = _records[kind][id].duplicate()
				plain.erase("_deleted")
				Schema.clean(kind, plain)
				_records[kind][id].merge(plain, true)
	for index in lines.size():
		var line := lines[index]
		if line.has("ack"):
			if _by_id.has(line.ack):
				_by_id[line.ack].s = int(line.s)
				if int(line.get("t", 0)) > 0:
					_by_id[line.ack].t = int(line.t)
			continue
		if line.has("drop"):
			_forget(line.drop)
			continue
		if not _normalize(line):
			continue
		_remember(line)
		if index >= from:
			_apply(line)


func _normalize(operation: Dictionary) -> bool:
	for key in ["id", "k", "r", "by", "g"]:
		if not operation.get(key, "") is String:
			return false
	if operation.get("hidden", false):
		operation.s = int(operation.get("s", 0))
		operation.t = int(operation.get("t", 0))
		return true
	if not operation.get("f", null) is Dictionary or not operation.get("t", null) is float and not operation.get("t", null) is int:
		return false
	if operation.id.is_empty() or operation.r.is_empty() or operation.r.length() > 64:
		return false
	operation.t = int(operation.t)
	operation.s = int(operation.get("s", 0))
	last_error = Schema.clean(operation.k, operation.f)
	return last_error == ""


func _remember(operation: Dictionary) -> void:
	operations.append(operation)
	_by_id[operation.id] = operation
	_last_time = maxi(_last_time, operation.t)


## The latest edit of each field group wins, in whatever order operations arrive.
func _apply(operation: Dictionary) -> void:
	if operation.get("hidden", false):
		return
	var kind: String = operation.k
	var record: Dictionary = _records.get_or_add(kind, {}).get_or_add(operation.r, {})
	var stamps: Dictionary = _stamps.get_or_add(kind, {}).get_or_add(operation.r, {})
	var fields: Dictionary = operation.f.duplicate(true)
	fields["_deleted"] = operation.get("del", false)
	var accepted := {}
	for field: String in fields:
		var group := Schema.group_of(kind, field)
		if not accepted.has(group):
			var stamp: Array = stamps.get(group, [-1, ""])
			var time := int(stamp[0])
			accepted[group] = operation.t > time or (operation.t == time and operation.id >= stamp[1])
			if accepted[group]:
				stamps[group] = [operation.t, operation.id]
		if accepted[group]:
			record[field] = fields[field]


# ---------------------------------------------------------------- reading

func has(kind: String, id: String) -> bool:
	var record: Dictionary = _records.get(kind, {}).get(id, {})
	return not record.is_empty() and not record.get("_deleted", false)


## A copy of one record with defaults filled in and its id added.
func fetch(kind: String, id := "") -> Dictionary:
	var key := kind if id.is_empty() else id
	var result := Schema.defaults(kind)
	if has(kind, key):
		result.merge(_records[kind][key].duplicate(true), true)
	result.erase("_deleted")
	result["id"] = key
	return result


func list(kind: String, sort_field := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in _records.get(kind, {}):
		if has(kind, id):
			result.append(fetch(kind, id))
	if sort_field != "":
		result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a[sort_field] < b[sort_field] if a[sort_field] != b[sort_field] else a.id < b.id)
	return result


func me() -> Dictionary:
	if meta.mode == "private":
		return {"id": meta.member_id, "role": "owner", "savings": true, "name": "", "color": "5b8def"}
	if not has("member", meta.member_id):
		# Before the first sync nothing is known about this member yet.
		return {"id": meta.member_id, "role": "member", "savings": false, "name": "", "color": "5b8def"}
	return fetch("member", meta.member_id)


func people_of(member_id: String) -> Array:
	return list("person").filter(func(person: Dictionary) -> bool:
		return person.member == member_id and member_id != "").map(func(person: Dictionary) -> String: return person.id)


func may_write(kind: String, id: String, fields := {}) -> bool:
	var record: Dictionary = fetch(kind, id) if has(kind, id) else {}
	return Access.can_write(me(), people_of(meta.member_id), kind, record, fields)


func sees_savings() -> bool:
	return Access.has_savings(me())


# ---------------------------------------------------------------- changing

func now_ms() -> int:
	var time := int(Time.get_unix_time_from_system() * 1000.0) + int(meta.get("clock_offset", 0))
	return maxi(time, _last_time + 1) if _last_time - time < 60000 else time


## Changes one record. Returns "" or an explanation of why it was refused.
func put(kind: String, id: String, fields: Dictionary) -> String:
	return commit([{"k": kind, "r": id, "f": fields}])


func remove(kind: String, id: String) -> String:
	return commit([{"k": kind, "r": id, "f": {}, "del": true}])


## Makes several changes as one step for undo.
func commit(changes: Array) -> String:
	var group := new_id()
	var prepared: Array[Dictionary] = []
	var time := now_ms()
	for change: Dictionary in changes:
		var fields: Dictionary = change.f.duplicate(true)
		last_error = Schema.clean(change.k, fields)
		if last_error == "" and not may_write(change.k, change.r, fields):
			last_error = "You do not have permission to change this."
		if last_error == "" and leaves_no_owner(change.k, change.r, fields, change.get("del", false)):
			last_error = "A family book needs at least one owner."
		if last_error != "":
			return last_error
		var operation := {"id": new_id(), "k": change.k, "r": change.r, "f": fields, "t": time, "by": meta.member_id, "s": 0, "g": group}
		if meta.mode == "master":
			operation.s = next_seq()
		if change.get("del", false):
			operation["del"] = true
		if has(change.k, change.r):
			var before := {}
			for field: String in fields:
				before[field] = fetch(change.k, change.r)[field]
			operation["was"] = before
		prepared.append(operation)
	last_error = _store(prepared)
	if last_error == "" and prepared.size() > 0:
		_undo.append(group)
	return last_error


func _store(prepared: Array[Dictionary]) -> String:
	if prepared.is_empty():
		return ""
	var error := storage.append(prepared)
	if error != OK:
		return "Could not save: %s" % error_string(error)
	var kinds := {}
	for operation in prepared:
		_remember(operation)
		_apply(operation)
		kinds[operation.k] = true
	_lines += prepared.size()
	if _lines - _snapshot_line >= SNAPSHOT_EVERY:
		save_snapshot()
	changed.emit(kinds.keys())
	return ""


## True when a change would leave the family book without anyone who may manage it.
func leaves_no_owner(kind: String, id: String, fields: Dictionary, deleted: bool) -> bool:
	if kind != "member" or meta.mode == "private" or not has(kind, id) or fetch(kind, id).role != "owner":
		return false
	if not deleted and fields.get("role", "owner") == "owner":
		return false
	return list("member").filter(func(member: Dictionary) -> bool: return member.role == "owner").size() <= 1


## Steps that cannot be taken back one by one, such as sharing the book, start a new list.
func forget_undo() -> void:
	_undo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func undo() -> String:
	if _undo.is_empty():
		return ""
	var group: String = _undo.pop_back()
	var changes := []
	for operation in operations:
		if operation.get("g", "") == group:
			changes.push_front(reversed_change(operation))
	var result := commit(changes)
	if result == "":
		_undo.pop_back()
	return result


static func reversed_change(operation: Dictionary) -> Dictionary:
	if operation.has("was"):
		return {"k": operation.k, "r": operation.r, "f": operation.was.duplicate(true)}
	return {"k": operation.k, "r": operation.r, "f": {}, "del": true}


# ---------------------------------------------------------------- syncing

func unsynced() -> Array[Dictionary]:
	return operations.filter(func(operation: Dictionary) -> bool: return operation.s == 0 and not operation.get("hidden", false))


func knows(id: String) -> bool:
	return _by_id.has(id)


## The next number on the master. Every change of master starts a new range, so numbers never clash.
func next_seq() -> int:
	meta["seq"] = maxi(maxi(int(meta.get("seq", 0)), highest_seq()), int(meta.term) * TERM_RANGE) + 1
	return meta.seq


func _forget(id: String) -> void:
	if _by_id.has(id):
		operations.erase(_by_id[id])
		_by_id.erase(id)


## Recalculates every record from the operations.
func rebuild() -> void:
	_records = {}
	_stamps = {}
	for operation in operations:
		_apply(operation)
	save_snapshot()
	changed.emit(Schema.KINDS.keys())


## Removes changes the master refused.
func drop(ids: Array) -> void:
	var lines := []
	for id: String in ids:
		if _by_id.has(id):
			_forget(id)
			lines.append({"drop": id})
	if not lines.is_empty():
		storage.append(lines)
		_lines += lines.size()
		rebuild()


## Forgets everything received so far, for example when savings access was removed. Unsent changes stay.
func start_over() -> void:
	var waiting := unsynced()
	storage.erase_all()
	operations.clear()
	_by_id.clear()
	_undo.clear()
	_lines = 0
	_records = {}
	_stamps = {}
	meta.last_seq = 0
	save_meta()
	storage.append(waiting)
	_lines = waiting.size()
	for operation in waiting:
		_remember(operation)
	rebuild()


## Before the first sync a joined device does not know its member yet. Changes made until then are signed now.
func sign_as(member_id: String) -> void:
	var lines := []
	var signed: Array[Dictionary] = []
	for operation in unsynced():
		if operation.by != "":
			continue
		var copy := operation.duplicate(true)
		copy.id = new_id()
		copy.by = member_id
		if copy.k == "purchase" and copy.f.get("member", "x") == "":
			copy.f.member = member_id
		_forget(operation.id)
		lines.append({"drop": operation.id})
		signed.append(copy)
	if signed.is_empty():
		return
	storage.append(lines + signed)
	_lines += lines.size() + signed.size()
	for copy in signed:
		_remember(copy)
	rebuild()


## Corrects the edit times of unsent changes when the master's clock is known.
func shift_unsynced(difference: int) -> void:
	var lines := []
	for operation in unsynced():
		operation.t = operation.t + difference
		lines.append({"ack": operation.id, "s": 0, "t": operation.t})
	if difference != 0 and not lines.is_empty():
		storage.append(lines)
		_lines += lines.size()
		rebuild()


## Gives every existing change a number, when a private book becomes a family book.
func number_all() -> void:
	var lines := []
	for operation in operations:
		if operation.s == 0:
			operation.s = next_seq()
			lines.append({"ack": operation.id, "s": operation.s})
	storage.append(lines)
	_lines += lines.size()
	save_meta()


## Takes operations from another device. Known ones only get their number.
func receive(incoming: Array) -> String:
	var fresh: Array[Dictionary] = []
	var numbered: Array = []
	var moved := false
	for operation: Dictionary in incoming:
		if not _normalize(operation):
			return "A change could not be read: " + last_error
		if _by_id.has(operation.id):
			var known: Dictionary = _by_id[operation.id]
			if operation.s > known.s:
				known.s = operation.s
				numbered.append({"ack": operation.id, "s": operation.s, "t": operation.t})
				if known.t != operation.t:
					known.t = operation.t
					moved = true
		else:
			fresh.append(operation)
	if not numbered.is_empty():
		var error := storage.append(numbered)
		if error != OK:
			return "Could not save: %s" % error_string(error)
		_lines += numbered.size()
	var result := _store(fresh)
	if moved:
		rebuild()
	return result


func highest_seq() -> int:
	var result := 0
	for operation in operations:
		result = maxi(result, operation.s)
	return result


## Everything needed to recreate the current state, without the history.
func export_records() -> Dictionary:
	var result := {}
	for kind: String in _records:
		result[kind] = {}
		for id: String in _records[kind]:
			if has(kind, id):
				var record := fetch(kind, id)
				record.erase("id")
				result[kind][id] = record
	return {"format": "fi_goal", "version": 1, "records": result}


func import_records(content: Dictionary) -> String:
	if content.get("format", "") != "fi_goal" or not content.get("records", null) is Dictionary:
		return "This is not an FI Goal file."
	var changes := []
	for kind: String in content.records:
		for id: String in content.records[kind]:
			changes.append({"k": kind, "r": id, "f": content.records[kind][id]})
	return commit(changes)
