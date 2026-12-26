class_name Schema
## Every kind of record in a book: its fields, their types, defaults and limits.
##
## Fields with the same "group" only make sense together, so the latest edit replaces them as one.

const KINDS := {
	"settings": {
		"name": {"type": "text", "default": "My savings"},
		"plan_start": {"type": "date", "default": ""},
		"years": {"type": "int", "default": 25, "min": 5, "max": 50},
		"seed": {"type": "int", "default": 1, "min": 1, "max": 1000000},
		"inflation": {"type": "num", "default": 0.035, "min": -0.05, "max": 0.3},
		"loss_return": {"type": "num", "default": 0.10, "min": -0.2, "max": 0.5},
	},
	"allowance": {
		"cents": {"type": "cents", "default": 100000, "min": 0, "group": "setup"},
		"period": {"type": "choice", "default": "week", "choices": ["week", "two_weeks", "month", "days"], "group": "setup"},
		"start_day": {"type": "int", "default": 5, "min": 0, "max": 31, "group": "setup"},
		"anchor": {"type": "date", "default": "", "group": "setup"},
		"days": {"type": "int", "default": 10, "min": 1, "max": 366, "group": "setup"},
		"from": {"type": "date", "default": "", "group": "setup"},
	},
	"purchase": {
		"cents": {"type": "cents", "default": 0, "min": -100000000000},
		"date": {"type": "date", "default": "", "group": "when"},
		"minute": {"type": "int", "default": 720, "min": 0, "max": 1439, "group": "when"},
		"category": {"type": "text", "default": ""},
		"note": {"type": "text", "default": ""},
		"member": {"type": "text", "default": ""},
		# "allowance", "outside" (a large payment), or "bill:<id>" for a planned expense.
		"charge": {"type": "text", "default": "allowance", "group": "charge"},
		# The due date of the planned expense that this payment belongs to.
		"due": {"type": "date", "default": "", "group": "charge"},
		"area": {"type": "choice", "default": "other", "choices": ["insurance", "tax", "home", "car", "medical", "travel", "other"]},
	},
	# A planned expense outside the allowance: a bill, a tax, a trip.
	"bill": {
		"name": {"type": "text", "default": ""},
		"cents": {"type": "cents", "default": 0, "min": 0},
		"every": {"type": "int", "default": 6, "min": 1, "max": 120, "group": "when"},
		"unit": {"type": "choice", "default": "months", "choices": ["once", "weeks", "months", "years"], "group": "when"},
		"next": {"type": "date", "default": "", "group": "when"},
		"until": {"type": "date", "default": ""},
		"area": {"type": "choice", "default": "other", "choices": ["insurance", "tax", "home", "car", "medical", "travel", "other"]},
		"pause": {"type": "bool", "default": false},
	},
	# Only in older books; App turns trips into planned expenses.
	"trip": {
		"name": {"type": "text", "default": ""},
		"cents": {"type": "cents", "default": 0, "min": 0},
		"from": {"type": "date", "default": "", "group": "when"},
		"to": {"type": "date", "default": "", "group": "when"},
		"yearly": {"type": "bool", "default": false},
		"pause": {"type": "bool", "default": false},
	},
	"goal": {
		"mode": {"type": "choice", "default": "amount", "choices": ["amount", "income"], "group": "goal"},
		"cents": {"type": "cents", "default": 230000000, "min": 0, "group": "goal"},
		"prices_of": {"type": "date", "default": "2025-12-01", "group": "goal"},
		"rate": {"type": "num", "default": 0.035, "min": 0.001, "max": 0.2},
		"target_date": {"type": "date", "default": ""},
	},
	"expenses": {
		"mode": {"type": "choice", "default": "total", "choices": ["total", "itemized"]},
		"cents": {"type": "cents", "default": 7000000, "min": 0, "group": "total"},
		"prices_of": {"type": "date", "default": "2025-12-01", "group": "total"},
	},
	"person": {
		"name": {"type": "text", "default": ""},
		"birth_month": {"type": "date", "default": ""},
		"member": {"type": "text", "default": ""},
	},
	"job": {
		"name": {"type": "text", "default": "Job"},
		"person": {"type": "text", "default": ""},
		"start": {"type": "date", "default": "", "group": "when"},
		"end": {"type": "date", "default": "", "group": "when"},
		"severance": {"type": "cents", "default": 0, "min": 0},
		"method": {"type": "choice", "default": "entered", "choices": ["entered", "salary"]},
		"contributions": {"type": "map", "default": {}},
		"covers_all": {"type": "bool", "default": true, "group": "covers"},
		"covers": {"type": "cents", "default": 0, "min": 0, "group": "covers"},
		"salary": {"type": "cents", "default": 0, "min": 0, "group": "salary"},
		"prices_of": {"type": "date", "default": "", "group": "salary"},
		"raise": {"type": "num", "default": 0.0, "min": -0.2, "max": 0.5},
		"tax": {"type": "num", "default": 0.25, "min": 0.0, "max": 0.9},
		"plan_share": {"type": "num", "default": 0.0, "min": 0.0, "max": 1.0, "group": "plan"},
		"plan_dest": {"type": "text", "default": "", "group": "plan"},
	},
	"breaks": {
		"mode": {"type": "choice", "default": "savings", "choices": ["savings", "covered"]},
		"income": {"type": "cents", "default": 0, "min": 0},
		"income_from": {"type": "date", "default": ""},
		"income_to": {"type": "date", "default": ""},
	},
	"destination": {
		"name": {"type": "text", "default": ""},
		"color": {"type": "text", "default": "5b8def"},
		"person": {"type": "text", "default": ""},
		"market": {"type": "choice", "default": "stocks", "choices": ["stocks", "cash"]},
		"mean": {"type": "num", "default": 0.10, "min": -0.5, "max": 0.5},
		"volatility": {"type": "num", "default": 0.15, "min": 0.0, "max": 1.0},
		"open": {"type": "choice", "default": "always", "choices": ["always", "date", "age"], "group": "open"},
		"open_date": {"type": "date", "default": "2040-06-01", "group": "open"},
		"open_age": {"type": "num", "default": 59.5, "min": 0.0, "max": 100.0, "group": "open"},
		"order": {"type": "int", "default": 1, "min": 0, "max": 100},
		"tax": {"type": "num", "default": 0.0, "min": 0.0, "max": 0.9},
		"share": {"type": "num", "default": 0.0, "min": 0.0, "max": 1.0},
		"planned_too": {"type": "bool", "default": false},
	},
	"checkpoint": {
		"date": {"type": "date", "default": ""},
		"balances": {"type": "map", "default": {}},
		"added": {"type": "map", "default": {}},
		"since": {"type": "map", "default": {}},
	},
	"deposit": {
		"dest": {"type": "text", "default": ""},
		"cents": {"type": "cents", "default": 0, "min": -100000000000},
		"date": {"type": "date", "default": "", "group": "when"},
		"after_report": {"type": "bool", "default": false, "group": "when"},
		"note": {"type": "text", "default": ""},
	},
	"item": {
		"name": {"type": "text", "default": ""},
		"cents": {"type": "cents", "default": 4500000, "min": 0},
		"date": {"type": "date", "default": ""},
		"down": {"type": "cents", "default": 900000, "min": 0, "group": "loan"},
		"apr": {"type": "num", "default": 0.065, "min": 0.0, "max": 1.0, "group": "loan"},
		"months": {"type": "int", "default": 60, "min": 0, "max": 480, "group": "loan"},
		"dest": {"type": "text", "default": ""},
		"running": {"type": "cents", "default": 0, "min": 0},
		"resale": {"type": "cents", "default": 0, "min": 0},
		"loss_date": {"type": "date", "default": ""},
		"status": {"type": "choice", "default": "idea", "choices": ["idea", "planned", "bought"]},
	},
	"saved_plan": {
		"name": {"type": "text", "default": "Original plan"},
		"date": {"type": "date", "default": ""},
		"data": {"type": "map", "default": {}},
	},
	"member": {
		"name": {"type": "text", "default": ""},
		"color": {"type": "text", "default": "5b8def"},
		"role": {"type": "choice", "default": "member", "choices": ["owner", "editor", "member"]},
		"savings": {"type": "bool", "default": false},
	},
}

## Kinds that exist once per book, with the kind as their id.
const SINGLE := ["settings", "goal", "expenses", "breaks"]


static func defaults(kind: String) -> Dictionary:
	var result := {}
	for field: String in KINDS[kind]:
		var value: Variant = KINDS[kind][field]["default"]
		result[field] = value.duplicate(true) if value is Dictionary else value
	return result


static func group_of(kind: String, field: String) -> String:
	return KINDS[kind].get(field, {}).get("group", field)


## Converts JSON numbers back to whole numbers where needed. Returns an error text, or "" when valid.
static func clean(kind: String, fields: Dictionary) -> String:
	if not KINDS.has(kind):
		return "Unknown kind of record: %s" % kind
	for field: Variant in fields:
		if not field is String or not KINDS[kind].has(field):
			return "Unknown field: %s" % str(field)
		var rule: Dictionary = KINDS[kind][field]
		var value: Variant = fields[field]
		match rule.type:
			"text":
				if not value is String or value.length() > 400:
					return "%s must be a short text" % field
			"date":
				if not value is String or (value != "" and Dates.parse(value) == Dates.NONE):
					return "%s must be a date such as 2026-12-31" % field
			"choice":
				if not value in rule.choices:
					return "%s has an unknown choice" % field
			"bool":
				if not value is bool:
					return "%s must be yes or no" % field
			"cents", "int", "num":
				if not (value is int or value is float) or is_nan(value) or is_inf(value):
					return "%s must be a number" % field
				if absf(value) > 1e14 or value < rule.get("min", -INF) or value > rule.get("max", INF):
					return "%s is outside the allowed range" % field
				if rule.type != "num":
					if absf(value - roundf(value)) > 0.000001:
						return "%s must be a whole number" % field
					fields[field] = roundi(value)
				else:
					fields[field] = float(value)
			"map":
				if not value is Dictionary or JSON.stringify(value).length() > 200000:
					return "%s has the wrong form" % field
	return ""
