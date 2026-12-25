extends Node
## One device in the sync test. Reads commands from files and answers in files.
## Started by a test script with: res://tests/sync_agent.tscn -- --data-dir <folder>

var number := 0
var notices := []
var pairing: Pairing


func _ready() -> void:
	App.sync.bind_address = "127.0.0.1"
	App.sync.port = 48931
	App.sync.find_port = 48932
	App.notice.connect(func(message: String, _is_error: bool) -> void: notices.append(message))


func _process(_delta: float) -> void:
	var path := App.root + "command_%d.json" % number
	if not FileAccess.file_exists(path):
		return
	var command := Storage.read_json(path)
	if command.is_empty():
		return
	var answer: Variant = run(command)
	Storage.write_safely(App.root + "answer_%d.json" % number, JSON.stringify({"answer": answer}))
	number += 1
	if command.do == "quit":
		get_tree().quit()


func run(command: Dictionary) -> Variant:
	var book := App.book
	match command.do:
		"share":
			App.sync.share(command.owner, "Family")
			return book.meta.member_id
		"invite":
			return App.sync.invite(command.member)
		"other_certificate":
			# The same invite, but naming a certificate that this master does not have.
			var parts := Invite.read(command.invite)
			return Invite.write("ab".repeat(16), parts.secret, book.meta.book_id, parts.address)
		"new_book":
			App.open_book("")
		"pair_invite":
			App.sync.start_inviting(command.member)
		"pair_answer":
			App.sync.answer_pairing(command.same)
		"pair_close":
			App.sync.stop_inviting()
		"pair_look":
			if pairing != null:
				pairing.queue_free()
			pairing = Pairing.new()
			add_child(pairing)
		"pair_accept":
			pairing.accept()
			pairing.queue_free()
			pairing = null
		"pair_refuse":
			pairing.refuse()
		"pair_state":
			return {"master": App.sync.pairing.get("number", ""), "master_state": App.sync.pairing.get("state", ""), "own": pairing.number if pairing != null else "",
				"problem": pairing.problem if pairing != null else "", "books": App.prefs.books.size()}
		"join":
			return App.sync.join(command.invite)
		"on":
			App.sync.set_on(true)
		"off":
			App.sync.set_on(false)
		"put":
			return book.put(command.kind, command.id, command.fields)
		"remove":
			return book.remove(command.kind, command.id)
		"force":
			# A cheating app that skips its own checks.
			book._store([{"id": Book.new_id(), "k": command.kind, "r": command.id, "f": command.fields, "t": book.now_ms(), "by": book.meta.member_id, "s": 0, "g": ""}] as Array[Dictionary])
			App.sync._push()
		"clock":
			book.meta.clock_offset = command.ms
		"take_over":
			App.sync.take_over()
		"state":
			return {"records": book.export_records().records, "status": App.sync.status, "on": App.sync.on, "present": App.sync.present, "unsynced": book.unsynced().size(),
				"mode": book.meta.mode, "last_seq": book.meta.last_seq, "sees": book.sees_savings(), "notices": notices, "folder": book.storage.folder, "problem": App.sync.problem}
	return ""
