class_name Sync
extends Node
## Family sync. It does nothing until the Sync button is down, and stops when it is released.
##
## The master listens and gives every change its number. Joined apps look for it on the local network,
## send what they changed and receive what they miss. The connection is encrypted, and a joined app
## accepts only the certificate from its invite.

signal state_changed
## The state of an invitation without typing has changed.
signal pairing_changed

const PORT := 48911
const FIND_PORT := 48912
const COMMON_NAME := "fi-goal"
const VERSION := 3
const PAGE_BYTES := 150000
const BUFFER := 4 * 1024 * 1024
const INVITE_HOURS := 24
const PAIRED_MINUTES := 15

var on := false
var status := ""
var problem := ""
## Names of everybody connected now.
var present: Array = []
var port := PORT
var find_port := FIND_PORT
## Tests listen on this computer only.
var bind_address := "*"

## The member being invited without typing, and the device that answered:
## "guest", "key", "device", "part", "number" and "state" (talking, number, accepted, joined).
var inviting := ""
var pairing := {}

var _refused_keys := {}
var _peer: WebSocketMultiplayerPeer
var _finder: PacketPeerUDP
var _guests := {}
var _peer_ids := {}
var _paused := false
var _since := 0.0
var _until_next := 0.0
var _greeted := false
## Set once the master has accepted this device; nothing is sent before.
var _welcomed := false
var _try_known := true
var _received := 0


func _ready() -> void:
	App.book_changed.connect(func(_kinds: Array) -> void: _push())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_paused = true
		_disconnect()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_paused = false
		if on:
			_begin()


func _exit_tree() -> void:
	_disconnect()


func set_on(value: bool) -> void:
	on = value
	problem = ""
	present = []
	_disconnect()
	if on:
		_begin()
	else:
		_say("")


func _begin() -> void:
	_since = 0.0
	_until_next = 0.0
	_received = 0
	if App.book.meta.mode == "master":
		_listen()
	else:
		_say("Looking for the family master")


func _disconnect() -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	if _finder != null:
		_finder.close()
		_finder = null
	_guests.clear()
	_peer_ids.clear()
	_greeted = false
	_welcomed = false


func _say(text: String) -> void:
	if status != text:
		status = text
		state_changed.emit()


func _stop_with(message: String) -> void:
	on = false
	_disconnect()
	problem = message
	_say("")
	App.notice.emit(message, true)
	state_changed.emit()


# ---------------------------------------------------------------- setting up a family

func _secret(length := 32) -> String:
	return Crypto.new().generate_random_bytes(length).hex_encode()


func _file(name: String) -> String:
	return App.book.storage.folder + "/" + name


func _make_identity() -> void:
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var certificate := crypto.generate_self_signed_certificate(key, "CN=%s,O=Family,C=US" % COMMON_NAME, "20200101000000", "20600101000000")
	key.save(_file("master.key"))
	certificate.save(_file("master.crt"))


## Turns the open private book into a family book with this app as the master.
func share(owner_name: String, book_name: String) -> void:
	var book := App.book
	var owner_id := Book.new_id()
	_make_identity()
	book.meta.merge({"mode": "master", "term": 1, "seq": 0}, true)
	book.number_all()
	book.meta.member_id = owner_id
	var changes := [{"k": "member", "r": owner_id, "f": {"name": owner_name, "role": "owner", "savings": true, "color": Palette.MEMBER_COLORS[0]}},
		{"k": "settings", "r": "settings", "f": {"name": book_name}}]
	if book.has("person", "me"):
		changes.append({"k": "person", "r": "me", "f": {"name": owner_name, "member": owner_id}})
	# The owner does not exist yet, so this first step is made with full rights.
	book.meta.mode = "private"
	var error := book.commit(changes)
	book.meta.mode = "master"
	book.number_all()
	book.forget_undo()
	App.report(error, "This app is now the family master")
	App.book_changed.emit(Schema.KINDS.keys())


## Creates or renews the invite of a member and returns its text.
func invite(member_id: String) -> String:
	var code := _secret(Invite.SECRET_BYTES)
	var invites := Storage.read_json(_file("invites.json"))
	for old: String in invites.keys():
		if invites[old].member == member_id or invites[old].until < Time.get_unix_time_from_system():
			invites.erase(old)
	invites[code.sha256_text()] = {"member": member_id, "until": Time.get_unix_time_from_system() + INVITE_HOURS * 3600}
	Storage.write_safely(_file("invites.json"), JSON.stringify(invites))
	var own := addresses()
	return Invite.write(Invite.pin_of(FileAccess.get_file_as_string(_file("master.crt"))), code, App.book.meta.book_id, own[0] if not own.is_empty() else "")


## Starts or stops inviting a device without typing. The master must listen for that.
func start_inviting(member_id: String) -> void:
	inviting = member_id
	pairing = {}
	if not on:
		set_on(true)
	pairing_changed.emit()


func stop_inviting() -> void:
	inviting = ""
	pairing = {}


## The person at the master compared the numbers.
func answer_pairing(same: bool) -> void:
	if pairing.get("state", "") != "number":
		return
	if not same:
		_refused_keys[pairing.key] = true
		_drop_pairing("The numbers did not match.")
		return
	var invites := Storage.read_json(_file("invites.json"))
	invites[pairing.key] = {"member": inviting, "until": Time.get_unix_time_from_system() + PAIRED_MINUTES * 60}
	Storage.write_safely(_file("invites.json"), JSON.stringify(invites))
	pairing.state = "accepted"
	pairing_changed.emit()


func _drop_pairing(why: String) -> void:
	var guest: int = pairing.get("guest", 0)
	pairing = {}
	if _peer != null and guest in _peer_ids:
		_refuse(guest, why)
	pairing_changed.emit()


## Joins after both people confirmed the number.
func join_paired(certificate: String, book_id: String, secret: String, address: String) -> void:
	_open_joined(book_id, {"book_id": book_id, "pin": Invite.pin_of(certificate), "cert": certificate, "code": secret, "address": address})
	set_on(true)


## Opens the family book of an invite. An existing copy of the same book keeps its unsent changes.
func join(text: String) -> String:
	var content := Invite.read(text)
	if content.has("error"):
		return content.error
	for id: String in App.prefs.books:
		if Invite.pin_of(FileAccess.get_file_as_string(App.root + "books/" + id + "/master.crt")) == content.pin:
			return "This invite was made on this device. Use it on another one."
	# The full id of the book arrives together with the certificate.
	_open_joined(content.book, {"book_id": "", "pin": content.pin, "cert": "", "code": content.secret, "address": content.address})
	return ""


## Opens the local copy of a family book, or an empty one, and prepares it for the first sync.
func _open_joined(book_id: String, values: Dictionary) -> void:
	var known := ""
	for id: String in App.prefs.books:
		if str(Storage.read_json(App.root + "books/" + id + "/meta.json").get("book_id", "")).begins_with(book_id):
			known = id
	var before: String = App.prefs.book
	set_on(false)
	App.open_book(known, true)
	if known == "":
		App.book.meta.merge({"member_id": "", "came_from": before}, true)
	else:
		values.erase("book_id")
	App.book.meta.merge({"mode": "joined", "token": ""}, true)
	App.book.meta.merge(values, true)
	App.book.save_meta()
	App.book_changed.emit(Schema.KINDS.keys())


## Private network addresses of this device, for typing in when the search does not work.
static func addresses() -> Array:
	var result := []
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or (address.begins_with("172.") and int(address.get_slice(".", 1)) in range(16, 32)):
			result.append(address)
	return result


## Makes this owner's device the master, when the old one is lost.
func take_over() -> void:
	set_on(false)
	_make_identity()
	App.book.meta.merge({"mode": "master", "term": int(App.book.meta.term) + 1}, true)
	App.book.number_all()
	App.book_changed.emit(Schema.KINDS.keys())
	App.notice.emit("This app is now the master. Send everybody a new invite.", false)


# ---------------------------------------------------------------- running

func _process(delta: float) -> void:
	if not on or _paused:
		return
	if App.book.meta.mode == "master":
		_serve()
	else:
		_since += delta
		_look(delta)


func _send(target: int, message: Dictionary) -> void:
	_peer.set_target_peer(target)
	_peer.put_packet(JSON.stringify(message).to_utf8_buffer())


func _read_packet() -> Dictionary:
	var parser := JSON.new()
	if parser.parse(_peer.get_packet().get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return {}
	return parser.data


func _new_peer() -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = BUFFER
	peer.outbound_buffer_size = BUFFER
	peer.max_queued_packets = 4096
	return peer


## Splits a long list of changes into messages that fit the network buffer.
static func pages(changes: Array) -> Array:
	var result := [[]]
	var used := 0
	for change: Dictionary in changes:
		var length := JSON.stringify(change).length()
		if used + length > PAGE_BYTES and not result[-1].is_empty():
			result.append([])
			used = 0
		result[-1].append(change)
		used += length
	return result


# ---------------------------------------------------------------- master

func _listen() -> void:
	var key := CryptoKey.new()
	var certificate := X509Certificate.new()
	if key.load(_file("master.key")) != OK or certificate.load(_file("master.crt")) != OK:
		_stop_with("The master's certificate is missing. Make this app the master again.")
		return
	_peer = _new_peer()
	if _peer.create_server(port, bind_address, TLSOptions.server(key, certificate)) != OK:
		_stop_with("Another program is using the sync port.")
		return
	_peer.peer_connected.connect(func(guest: int) -> void: _peer_ids[guest] = true)
	_peer.peer_disconnected.connect(_on_guest_left)
	_finder = PacketPeerUDP.new()
	if _finder.bind(find_port, bind_address) != OK:
		problem = "Others cannot find this device by themselves. Type its address on their devices."
	_say("Waiting for others")


func _own_pin() -> String:
	return Invite.pin_of(FileAccess.get_file_as_string(_file("master.crt")))


func _serve() -> void:
	if _peer == null:
		return
	while _finder != null and _finder.get_available_packet_count() > 0:
		var question := _finder.get_packet().get_string_from_utf8()
		if question == "fi-goal?" + App.book.meta.book_id:
			_finder.set_dest_address(_finder.get_packet_ip(), _finder.get_packet_port())
			_finder.put_packet(("fi-goal!%s!%d" % [App.book.meta.book_id, port]).to_utf8_buffer())
		elif question == "fi-goal-join?" + _own_pin():
			_finder.set_dest_address(_finder.get_packet_ip(), _finder.get_packet_port())
			_finder.put_packet(("fi-goal-join!%s!%d!%s" % [App.book.meta.book_id, port, FileAccess.get_file_as_string(_file("master.crt"))]).to_utf8_buffer())
		elif question == "fi-goal-pair?" and inviting != "":
			_finder.set_dest_address(_finder.get_packet_ip(), _finder.get_packet_port())
			_finder.put_packet(("fi-goal-pair!%s!%d!%s" % [App.book.meta.book_id, port, Marshalls.utf8_to_base64(App.book.fetch("settings").name)]).to_utf8_buffer())
	_peer.poll()
	while _peer != null and _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var message := _read_packet()
		match message.get("t", ""):
			"hello":
				_greet(from, message)
			"ops":
				if _guests.has(from) and message.get("ops", null) is Array:
					_take(from, message.ops)
			"pair", "part", "differs":
				_pair(from, message)
			_:
				_peer.disconnect_peer(from)


## The master's side of joining without typing; see Pairing.
func _pair(guest: int, message: Dictionary) -> void:
	if inviting == "":
		_refuse(guest, "The master is not inviting anyone now.")
		return
	match message.t:
		"pair":
			if not pairing.is_empty():
				_refuse(guest, "Another device is joining right now.")
				return
			if not PairMath.is_hex(message.get("key", null), 64):
				return
			var certificate := FileAccess.get_file_as_string(_file("master.crt"))
			pairing = {"guest": guest, "key": message.key, "device": str(message.get("device", "")).left(60), "part": PairMath.random_hex(16), "number": "", "state": "talking"}
			_send(guest, {"t": "offer", "cert": certificate, "book": App.book.meta.book_id, "promise": PairMath.promise(certificate, pairing.key, pairing.part)})
		"part":
			if pairing.get("guest", 0) != guest or pairing.state != "talking" or not PairMath.is_hex(message.get("part", null), 32):
				return
			pairing.number = PairMath.number_for(FileAccess.get_file_as_string(_file("master.crt")), pairing.key, message.part, pairing.part)
			pairing.state = "number"
			_send(guest, {"t": "reveal", "part": pairing.part})
			pairing_changed.emit()
		"differs":
			if pairing.get("guest", 0) == guest:
				_refused_keys[pairing.key] = true
				pairing = {}
				pairing_changed.emit()


func _refuse(guest: int, why: String) -> void:
	_send(guest, {"t": "no", "why": why})
	_peer.poll()


func _greet(guest: int, message: Dictionary) -> void:
	var book := App.book
	if message.get("v", 0) != VERSION:
		_refuse(guest, "Update the app on both devices.")
		return
	if message.get("book", "") != book.meta.book_id:
		_refuse(guest, "This master has a different family book.")
		return
	if int(message.get("term", 0)) > int(book.meta.term):
		_send(guest, {"t": "no", "why": "This is the old master.", "old": true})
		_step_down.call_deferred()
		return
	var devices := Storage.read_json(_file("devices.json"))
	var token: String = str(message.get("token", ""))
	var welcome := {"t": "welcome", "time": int(Time.get_unix_time_from_system() * 1000.0), "term": book.meta.term}
	if token == "":
		var invites := Storage.read_json(_file("invites.json"))
		var code := str(message.get("code", "")).sha256_text()
		if pairing.get("key", "") == code and pairing.state == "number":
			_send(guest, {"t": "no", "why": "Waiting for the confirmation on the master", "wait": true})
			return
		if _refused_keys.has(code):
			_refuse(guest, "The numbers did not match on the master. Start again.")
			return
		if not invites.has(code) or invites[code].until < Time.get_unix_time_from_system():
			_refuse(guest, "The invite was already used or is older than a day. Ask for a new one.")
			return
		token = _secret()
		devices[token.sha256_text()] = {"member": invites[code].member, "sees": ""}
		invites.erase(code)
		Storage.write_safely(_file("invites.json"), JSON.stringify(invites))
		welcome["token"] = token
		if pairing.get("key", "") == code:
			pairing.state = "joined"
			pairing_changed.emit.call_deferred()
	var key := token.sha256_text()
	if not devices.has(key) or not book.has("member", devices[key].member):
		_refuse(guest, "This device was removed from the family.")
		return
	var member: String = devices[key].member
	var sees := _sees(member)
	var from := int(message.get("seq", 0))
	if devices[key].sees != sees:
		if devices[key].sees != "":
			welcome["reset"] = true
		from = 0
	devices[key].merge({"sees": sees, "device": str(message.get("device", "")).left(60), "last": Time.get_unix_time_from_system()}, true)
	Storage.write_safely(_file("devices.json"), JSON.stringify(devices))
	welcome["member"] = member
	welcome["have"] = _highest_before_term()
	_guests[guest] = {"member": member, "key": key, "sent": from, "device": devices[key].device}
	_send(guest, welcome)
	_push_to(guest)
	_announce()


## What a member may see, as text. When it changes, the device downloads its copy again.
func _sees(member_id: String) -> String:
	var people := App.book.people_of(member_id)
	people.sort()
	return "%s|%s" % [Access.has_savings(App.book.fetch("member", member_id)), ",".join(people)]


## The last number from earlier masters. A joined app with newer ones sends them back.
func _highest_before_term() -> int:
	var result := 0
	for operation in App.book.operations:
		if operation.s < int(App.book.meta.term) * Book.TERM_RANGE:
			result = maxi(result, operation.s)
	return result


func _visible_to(member_id: String, operation: Dictionary) -> bool:
	var record := App.book.fetch(operation.k, operation.r)
	return Access.can_see(App.book.fetch("member", member_id), App.book.people_of(member_id), operation.k, record)


func _push() -> void:
	if not on or _peer == null:
		return
	if App.book.meta.mode == "master":
		for guest: int in _guests.keys():
			if not App.book.has("member", _guests[guest].member):
				_refuse(guest, "This device was removed from the family.")
				_guests.erase(guest)
				continue
			if _sees(_guests[guest].member) != Storage.read_json(_file("devices.json")).get(_guests[guest].key, {}).get("sees", ""):
				# Rights changed: the device reconnects and downloads the right copy.
				_peer.disconnect_peer(guest)
				continue
			_push_to(guest)
	elif _welcomed:
		_send_waiting()


func _push_to(guest: int) -> void:
	var state: Dictionary = _guests[guest]
	var waiting := App.book.operations.filter(func(operation: Dictionary) -> bool: return operation.s > state.sent)
	if waiting.is_empty():
		return
	waiting.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.s < b.s)
	state.sent = waiting[-1].s
	var shown := waiting.filter(func(operation: Dictionary) -> bool: return _visible_to(state.member, operation))
	var parts := pages(shown)
	for index in parts.size():
		_send(guest, {"t": "ops", "ops": parts[index], "upto": state.sent if index == parts.size() - 1 else 0})


## Checks every change again on the master: the sending app cannot be trusted to follow the rules.
func _take(guest: int, changes: Array) -> void:
	var book := App.book
	var member: Dictionary = book.fetch("member", _guests[guest].member)
	var people := book.people_of(member.id)
	var accepted := []
	var known := []
	var refused := []
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	for change: Variant in changes:
		if not change is Dictionary or not change.get("id", null) is String:
			continue
		if book.knows(change.id):
			known.append(change.id)
			continue
		if not book._normalize(change):
			refused.append({"id": change.id, "why": book.last_error})
			continue
		var earlier: bool = change.s > 0 and Access.has_savings(member) and member.role != "member"
		var record: Dictionary = book.fetch(change.k, change.r) if book.has(change.k, change.r) else {}
		if not earlier and not Access.can_write(member, people, change.k, record, change.f):
			refused.append({"id": change.id, "why": "%s may not change this." % member.name})
			continue
		if book.leaves_no_owner(change.k, change.r, change.f, change.get("del", false)):
			refused.append({"id": change.id, "why": "A family book needs at least one owner."})
			continue
		if not earlier:
			change.by = member.id
		change.t = mini(change.t, now)
		change.s = book.next_seq()
		accepted.append(change)
	if not known.is_empty():
		_send(guest, {"t": "ops", "ops": book.operations.filter(func(operation: Dictionary) -> bool: return operation.id in known), "upto": 0})
	if not refused.is_empty():
		_send(guest, {"t": "refused", "ops": refused})
	if not accepted.is_empty():
		var error := book.receive(accepted)
		if error != "":
			_stop_with(error)
			return
		book.save_meta()
		_push()
	_announce()


func _on_guest_left(guest: int) -> void:
	_peer_ids.erase(guest)
	if pairing.get("guest", 0) == guest and pairing.state == "talking":
		pairing = {}
		pairing_changed.emit()
	if not _guests.has(guest):
		return
	_guests.erase(guest)
	_announce()


func _announce() -> void:
	present = [App.book.me().name]
	var labels := {}
	for guest: int in _guests:
		# A person with several devices is listed once per device.
		var name: String = App.book.fetch("member", _guests[guest].member).name
		if name in present:
			name = "%s (%s)" % [name, _guests[guest].device]
		labels[guest] = name
		present.append(name)
	for guest: int in _guests:
		_send(guest, {"t": "here", "names": present, "others": present.filter(func(name: String) -> bool: return name != labels[guest])})
	var others := present.slice(1)
	App.prefs["synced"] = int(Time.get_unix_time_from_system()) if not others.is_empty() else App.prefs.get("synced", 0)
	_say("Up to date with " + " and ".join(others) if not others.is_empty() else "Waiting for others")


func _step_down() -> void:
	App.book.meta.mode = "joined"
	App.book.meta["token"] = ""
	App.book.meta["code"] = ""
	App.book.save_meta()
	_stop_with("Another device is the master now. Ask for an invite to join it.")
	App.book_changed.emit(["member"])


## When each member's devices were last seen.
func last_seen() -> Dictionary:
	var result := {}
	for device: Dictionary in Storage.read_json(_file("devices.json")).values():
		result[device.member] = maxf(result.get(device.member, 0.0), device.get("last", 0.0))
	return result


# ---------------------------------------------------------------- joined app

func _look(delta: float) -> void:
	_until_next -= delta
	if _finder != null:
		while _finder != null and _finder.get_available_packet_count() > 0:
			var parts := _finder.get_packet().get_string_from_utf8().split("!")
			if parts.size() == 4 and parts[0] == "fi-goal-join" and App.book.meta.get("cert", "") == "" and Invite.pin_of(parts[3]) == App.book.meta.get("pin", ""):
				# Only the certificate that matches the invite is accepted, whoever sent it.
				App.book.meta.merge({"cert": parts[3], "book_id": parts[1]}, true)
				App.book.save_meta()
				_connect_to(_finder.get_packet_ip(), int(parts[2]))
				continue
			if parts.size() == 3 and parts[0] == "fi-goal" and parts[1] == App.book.meta.book_id and _peer == null:
				_connect_to(_finder.get_packet_ip(), int(parts[2]))
	if _peer != null:
		_peer.poll()
		match _peer.get_connection_status():
			MultiplayerPeer.CONNECTION_CONNECTED:
				if not _greeted:
					_greeted = true
					_send(1, {"t": "hello", "v": VERSION, "book": App.book.meta.book_id, "term": App.book.meta.term, "token": App.book.meta.get("token", ""),
						"code": App.book.meta.get("code", ""), "seq": App.book.meta.last_seq, "device": OS.get_model_name() if OS.has_feature("mobile") else OS.get_name()})
				while _peer != null and _peer.get_available_packet_count() > 0:
					_hear(_read_packet())
			MultiplayerPeer.CONNECTION_DISCONNECTED:
				_peer = null
				_greeted = false
				_welcomed = false
				present = []
				_until_next = 1.0
				_say("Looking again. Your changes are safe")
		if _peer != null and (_greeted or _until_next > 0.0):
			return
		if _peer != null:
			_peer.close()
			_peer = null
	if _until_next > 0.0:
		return
	# Look every 3 seconds, and every 10 after ten minutes to save battery.
	_until_next = 3.0 if _since < 600.0 else 10.0
	if _finder == null:
		_finder = PacketPeerUDP.new()
		_finder.set_broadcast_enabled(true)
		_finder.bind(0)
	var joining: bool = App.book.meta.get("cert", "") == ""
	var question: PackedByteArray = ("fi-goal-join?" + App.book.meta.get("pin", "") if joining else "fi-goal?" + App.book.meta.book_id).to_utf8_buffer()
	var targets := search_targets()
	if App.book.meta.get("address", "") != "":
		targets.append(App.book.meta.address)
	for target: String in targets:
		_finder.set_dest_address(target, find_port)
		_finder.put_packet(question)
	_try_known = not _try_known
	if _try_known and not joining and App.book.meta.get("address", "") != "":
		_connect_to(App.book.meta.address, port)


## Where to ask for a master: everybody on the local network, and this computer.
static func search_targets() -> Array:
	var targets := ["255.255.255.255", "127.0.0.1"]
	for address: String in addresses():
		targets.append(address.get_slice(".", 0) + "." + address.get_slice(".", 1) + "." + address.get_slice(".", 2) + ".255")
	return targets


func _connect_to(address: String, target_port: int) -> void:
	var certificate := X509Certificate.new()
	if certificate.load_from_string(App.book.meta.get("cert", "")) != OK:
		_stop_with("The invite is damaged. Ask for a new one.")
		return
	_peer = _new_peer()
	_greeted = false
	_welcomed = false
	_until_next = 6.0
	if _peer.create_client("wss://%s:%d" % [address, target_port], TLSOptions.client(certificate, COMMON_NAME)) != OK:
		_peer = null
		return
	App.book.meta["trying"] = address


func _hear(message: Dictionary) -> void:
	var book := App.book
	match message.get("t", ""):
		"no":
			if message.get("wait", false):
				_disconnect()
				_until_next = 1.0
				_try_known = false
				_say("Now press Yes on the master")
				return
			var why: String = message.get("why", "The master refused this device.")
			var abandoned: bool = book.meta.get("token", "") == "" and book.meta.get("came_from", "") != "" and book.operations.is_empty()
			_stop_with(why)
			if abandoned:
				App.discard_book.call_deferred(App.prefs.book, book.meta.came_from)
		"welcome":
			if message.get("token", "") != "":
				book.meta["token"] = message.token
				book.meta["code"] = ""
			var offset := int(message.time) - int(Time.get_unix_time_from_system() * 1000.0)
			book.shift_unsynced(offset - int(book.meta.clock_offset))
			var newer := []
			if int(message.term) > int(book.meta.term):
				# A new master may miss changes that the old one had already confirmed.
				newer = book.operations.filter(func(operation: Dictionary) -> bool: return operation.s > int(message.have))
			book.meta.merge({"clock_offset": offset, "term": int(message.term), "member_id": message.member, "address": book.meta.get("trying", "")}, true)
			book.sign_as(message.member)
			if message.get("reset", false):
				book.start_over()
			book.save_meta()
			for page: Array in pages(newer):
				if not page.is_empty():
					_send(1, {"t": "ops", "ops": page})
			_welcomed = true
			_send_waiting()
			_say("Up to date")
		"ops":
			var error := book.receive(message.get("ops", []))
			if error != "":
				_stop_with(error)
				return
			_received += message.ops.size()
			if int(message.get("upto", 0)) > 0:
				book.meta.last_seq = int(message.upto)
				book.save_meta()
		"refused":
			var ids := []
			for entry: Dictionary in message.ops:
				ids.append(entry.id)
				App.notice.emit("Not accepted: " + entry.why, true)
			book.drop(ids)
		"here":
			present = message.names
			var others: Array = message.others
			App.prefs["synced"] = int(Time.get_unix_time_from_system())
			App.save_prefs()
			_say("Up to date with " + " and ".join(others) if not others.is_empty() else "Up to date")


func _send_waiting() -> void:
	var waiting := App.book.unsynced()
	for page: Array in pages(waiting):
		if not page.is_empty():
			_send(1, {"t": "ops", "ops": page})
