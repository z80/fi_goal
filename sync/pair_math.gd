class_name PairMath
## The calculations behind joining without typing; see Pairing.


static func random_hex(length: int) -> String:
	return Crypto.new().generate_random_bytes(length).hex_encode()


static func is_hex(value: Variant, length: int) -> bool:
	return value is String and value.length() == length and value.is_valid_hex_number()


## What the master is bound to before it learns the other device's random part.
static func promise(certificate: String, key: String, master_part: String) -> String:
	return "\n".join([certificate.strip_edges(), key, master_part]).sha256_text()


## The number both people see, for example "482 913".
static func number_for(certificate: String, key: String, own_part: String, master_part: String) -> String:
	var digest := "\n".join([certificate.strip_edges(), key, own_part, master_part]).sha256_text()
	var digits := "%06d" % (digest.left(12).hex_to_int() % 1000000)
	return digits.left(3) + " " + digits.right(3)
