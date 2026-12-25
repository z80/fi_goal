class_name Invite
## A short code that lets one device join: which certificate to trust, a secret that works once,
## the start of the book's id and the master's address. Short enough to type by hand.
##
## The certificate itself is too long for that. The joining device asks the master for it and
## accepts it only when its fingerprint matches the code.

const PREFIX := "FG"
## No I, L, O or U, so that nothing is mistaken for 1, 0 or V.
const LETTERS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const PIN_BYTES := 16
const SECRET_BYTES := 10
const BOOK_BYTES := 3
const ADDRESS_BYTES := 4
const CHECK_BYTES := 2
const BYTES := PIN_BYTES + SECRET_BYTES + BOOK_BYTES + ADDRESS_BYTES + CHECK_BYTES
const LENGTH := BYTES * 8 / 5


## The fingerprint of a certificate, as hexadecimal text.
static func pin_of(certificate: String) -> String:
	return certificate.strip_edges().replace("\r", "").sha256_text().left(PIN_BYTES * 2)


## All parts are hexadecimal text except the address.
static func write(pin: String, secret: String, book: String, address: String) -> String:
	var bytes := (pin + secret + book.left(BOOK_BYTES * 2)).hex_decode()
	var numbers := address.split(".")
	for index in ADDRESS_BYTES:
		bytes.append(int(numbers[index]) if numbers.size() == 4 else 0)
	bytes.append_array(_check(bytes))
	var letters := ""
	var held := 0
	var bits := 0
	for byte in bytes:
		held = (held << 8) | byte
		bits += 8
		while bits >= 5:
			bits -= 5
			letters += LETTERS[(held >> bits) & 31]
		held &= (1 << bits) - 1
	var groups := PackedStringArray([PREFIX])
	for start in range(0, letters.length(), 4):
		groups.append(letters.substr(start, 4))
	return "-".join(groups)


static func _check(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().slice(0, CHECK_BYTES)


## Returns pin, secret, book and address, or "error" with an explanation.
static func read(text: String) -> Dictionary:
	if "FIGOAL1:" in text:
		return {"error": "This is an invite of the old long kind. Update the app on the master and make a new invite."}
	var letters := ""
	for letter in text.to_upper():
		letter = {"O": "0", "I": "1", "L": "1", "U": "V"}.get(letter, letter)
		if letter in LETTERS:
			letters += letter
	letters = letters.trim_prefix(PREFIX) if letters.length() > LENGTH else letters
	if letters.length() != LENGTH:
		return {"error": "The invite has %d letters and digits after FG, but should have %d. Copy all of it." % [letters.length(), LENGTH]}
	var bytes := PackedByteArray()
	var held := 0
	var bits := 0
	for letter in letters:
		held = (held << 5) | LETTERS.find(letter)
		bits += 5
		if bits >= 8:
			bits -= 8
			bytes.append((held >> bits) & 255)
			held &= (1 << bits) - 1
	if bytes.slice(BYTES - CHECK_BYTES) != _check(bytes.slice(0, BYTES - CHECK_BYTES)):
		return {"error": "A letter or digit in the invite is wrong. Compare it with the master's screen."}
	var at := PIN_BYTES + SECRET_BYTES
	var numbers := bytes.slice(at + BOOK_BYTES, at + BOOK_BYTES + ADDRESS_BYTES)
	var address := "%d.%d.%d.%d" % [numbers[0], numbers[1], numbers[2], numbers[3]]
	return {"pin": bytes.slice(0, PIN_BYTES).hex_encode(), "secret": bytes.slice(PIN_BYTES, at).hex_encode(),
		"book": bytes.slice(at, at + BOOK_BYTES).hex_encode(), "address": "" if address == "0.0.0.0" else address}
