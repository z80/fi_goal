class_name Money
## Money is stored as whole cents. The simulation uses dollars as floating-point numbers.

const INVALID := -9007199254740991


## Understands "1234", "$1,234.50" and "-20". Returns INVALID for anything else.
static func parse(text: String) -> int:
	var clean := text.strip_edges().replace("$", "").replace(",", "").replace(" ", "")
	if clean.is_empty() or not clean.is_valid_float() or "e" in clean.to_lower():
		return INVALID
	var value := clean.to_float() * 100.0
	return INVALID if absf(value) > 1e14 else roundi(value)


## Exact amount, with cents only when there are any.
static func full(cents: int) -> String:
	var digits := str(absi(cents) / 100)
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.right(3) + grouped
		digits = digits.left(-3)
	var tail := ".%02d" % (absi(cents) % 100) if cents % 100 != 0 else ""
	return ("-" if cents < 0 else "") + "$" + digits + grouped + tail


static func full_dollars(dollars: float) -> String:
	return full(roundi(dollars) * 100)


## Short form for charts and headlines.
static func short(dollars: float) -> String:
	var sign_text := "-" if dollars < -0.5 else ""
	var value := absf(dollars)
	if value >= 999500.0:
		return "%s$%.2fM" % [sign_text, value / 1e6]
	if value >= 9999.5:
		return "%s$%dk" % [sign_text, roundi(value / 1e3)]
	return sign_text + full(roundi(value) * 100)


## Axis labels: no more decimals than needed.
static func tick(dollars: float) -> String:
	if absf(dollars) < 999500.0:
		return short(dollars)
	return "%s$%sM" % ["-" if dollars < 0.0 else "", String.num(absf(dollars) / 1e6, 2).trim_suffix(".0")]


## Text for an input field.
static func plain(cents: int) -> String:
	return full(cents).replace("$", "").replace(",", "")
