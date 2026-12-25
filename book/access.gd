class_name Access
## Who may change and who may see each kind of record. The same rules run in the app and on the master.

const EVERYONE_SEES := ["settings", "allowance", "purchase", "bill", "trip", "person", "member"]


static func has_savings(member: Dictionary) -> bool:
	return member.get("role", "") == "owner" or member.get("savings", false)


static func can_see(member: Dictionary, own_people: Array, kind: String, record: Dictionary) -> bool:
	if kind in EVERYONE_SEES or has_savings(member):
		return true
	return kind == "job" and record.get("person", "") in own_people


static func can_write(member: Dictionary, own_people: Array, kind: String, record: Dictionary, fields: Dictionary) -> bool:
	var role: String = member.get("role", "")
	if role == "owner":
		return true
	if kind == "member":
		return false
	if kind == "purchase":
		if role == "editor":
			return true
		var own: bool = record.get("member", member.id) == member.id
		return own and fields.get("member", member.id) == member.id
	if kind == "job" and role in ["editor", "member"]:
		if record.get("person", fields.get("person", "")) in own_people and fields.get("person", own_people[0]) in own_people:
			return true
	if role != "editor":
		return false
	if kind in ["allowance", "bill", "trip"]:
		return true
	return has_savings(member)
