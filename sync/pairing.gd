class_name Pairing
extends Node
## Joining without typing: this device finds a master that is inviting, both show the same number,
## and a person confirms on both that the numbers match.
##
## Nothing secret is sent while pairing, so it does not matter who listens. A device in between would
## have to swap the certificate or the key. That changes the number, and it cannot steer the result:
## the master is bound to its random part (by the "promise") before it sees the one from this device,
## and reveals it only afterwards. This is the scheme Bluetooth uses for number comparison.
## The calculations are in PairMath.

signal changed

const SECONDS_BETWEEN := 2.0

## "looking", "talking", "number" or "failed".
var state := "looking"
var family := ""
var number := ""
var problem := ""

var _finder: PacketPeerUDP
var _peer: WebSocketMultiplayerPeer
var _until_next := 0.0
var _started := false
var _address := ""
var _secret := ""
var _own_part := ""
var _offer := {}


func _ready() -> void:
	_restart()


func _exit_tree() -> void:
	_disconnect()
	if _finder != null:
		_finder.close()


func _disconnect() -> void:
	if _peer != null:
		_peer.close()
		_peer = null


func _set_state(value: String) -> void:
	state = value
	changed.emit()


func _restart(why := "") -> void:
	_disconnect()
	problem = why
	number = ""
	_offer = {}
	_started = false
	_until_next = SECONDS_BETWEEN if why != "" else 0.0
	_secret = PairMath.random_hex(32)
	_own_part = PairMath.random_hex(16)
	_set_state("looking")


func _process(delta: float) -> void:
	_until_next -= delta
	if _peer != null:
		_talk()
		return
	if state != "looking":
		return
	if _finder == null:
		_finder = PacketPeerUDP.new()
		_finder.set_broadcast_enabled(true)
		_finder.bind(0)
	while _finder.get_available_packet_count() > 0:
		var parts := _finder.get_packet().get_string_from_utf8().split("!")
		if parts.size() == 4 and parts[0] == "fi-goal-pair" and _until_next <= SECONDS_BETWEEN:
			family = Marshalls.base64_to_utf8(parts[3]).left(60)
			_connect_to(_finder.get_packet_ip(), int(parts[2]))
			return
	if _until_next <= 0.0:
		_until_next = SECONDS_BETWEEN
		for target: String in Sync.search_targets():
			_finder.set_dest_address(target, App.sync.find_port)
			_finder.put_packet("fi-goal-pair?".to_utf8_buffer())


## The certificate is not known yet, so this connection proves nothing by itself; the number does.
func _connect_to(address: String, port: int) -> void:
	_address = address
	_peer = WebSocketMultiplayerPeer.new()
	_started = false
	_until_next = 8.0
	if _peer.create_client("wss://%s:%d" % [address, port], TLSOptions.client_unsafe()) != OK:
		_restart("The connection could not be made.")


func _send(message: Dictionary) -> void:
	_peer.set_target_peer(1)
	_peer.put_packet(JSON.stringify(message).to_utf8_buffer())


func _talk() -> void:
	_peer.poll()
	match _peer.get_connection_status():
		MultiplayerPeer.CONNECTION_CONNECTED:
			if not _started:
				_started = true
				_send({"t": "pair", "key": _secret.sha256_text(), "device": OS.get_model_name() if OS.has_feature("mobile") else OS.get_name()})
				_set_state("talking")
			while _peer != null and _peer.get_available_packet_count() > 0:
				var parser := JSON.new()
				if parser.parse(_peer.get_packet().get_string_from_utf8()) == OK and parser.data is Dictionary:
					_hear(parser.data)
		MultiplayerPeer.CONNECTION_DISCONNECTED:
			if state != "number":
				_restart("The other device closed the connection.")
	if _peer != null and state != "number" and _until_next <= 0.0:
		_restart("The other device did not answer.")


func _hear(message: Dictionary) -> void:
	match message.get("t", ""):
		"offer":
			if state == "talking" and message.get("cert", null) is String and message.get("book", null) is String and PairMath.is_hex(message.get("promise", null), 64) and _offer.is_empty():
				_offer = message
				_send({"t": "part", "part": _own_part})
		"reveal":
			if _offer.is_empty() or state != "talking" or not PairMath.is_hex(message.get("part", null), 32):
				return
			if PairMath.promise(_offer.cert, _secret.sha256_text(), message.part) != _offer.promise:
				_restart("The other device changed its answer. Someone may be interfering.")
				return
			problem = ""
			number = PairMath.number_for(_offer.cert, _secret.sha256_text(), _own_part, message.part)
			_set_state("number")
		"no":
			_restart(str(message.get("why", "The other device refused.")))


## Called when the person says that both numbers are the same.
func accept() -> void:
	_disconnect()
	App.sync.join_paired(_offer.cert, _offer.book, _secret, _address)


func refuse() -> void:
	if _peer != null:
		_send({"t": "differs"})
		_peer.poll()
	_restart("Start again. If the numbers differ again, someone else on this Wi-Fi may be interfering.")
