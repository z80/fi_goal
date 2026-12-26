class_name Help
## The texts that appear when the mouse rests on something. All of them are here, so they are easy to change.
## Phones have no mouse; there they are not shown.

const TEXTS := {
	# Shell
	"tab:Allowance": "This week's money: what is left, what was bought, and whether you are on pace.",
	"tab:Spending": "Large payments outside the allowance, such as insurance, taxes and trips, and what the whole year really costs.",
	"tab:Forecast": "How your savings may develop over the years, and when you could reach your goal.",
	"tab:Purchase": "What something big really costs you in the long run. Only for looking; nothing here counts as spending.",
	"tab:Plan": "What everything is based on: balances, goal, jobs, accounts and planned expenses.",
	"tab:Family": "Sharing with others, people and their rights, books, the latest changes, and settings of this device.",
	"sync": "Exchanges changes with your family while the button is down. The master must have it pressed too, on the same Wi-Fi.",
	"status": "When this device last exchanged changes. Later purchases of the others are missing until the next sync.",
	"undo": "Takes back your last change. Press again to go back further. Older changes are on the Family tab.",

	# Allowance
	"allowance:amount": "What is left of the allowance. Green: you are on pace. Orange: faster than the pace. Red: overspent.",
	"allowance:hint": "The pace means spending evenly until the last day.",
	"allowance:setup": "Changes the amount, the length of a period and the day it starts.",
	"allowance:quick": "Logs a purchase for now. Leave the second field empty if you like. Press an entry in the list to correct it.",
	"allowance:period": "Every period starts with the full amount. Nothing is carried over.",

	# Spending
	"spending:year": "All money logged in this year: everyday purchases and large payments together. Forgotten entries are missing, so the real sum may be higher.",
	"spending:plan": "What you planned to spend up to today: the allowance and the planned expenses that were due.",
	"spending:projected": "The whole year as planned: the allowance and every planned expense in it.",
	"spending:forecast": "The yearly expenses used in the forecast. If the projection is far away from it, one of them needs a correction on the Plan tab.",
	"spending:everyday": "Purchases from the Allowance tab. The plan counts from the period of your first purchase, so earlier months do not look like savings.",
	"spending:log": "Logs a large payment outside the allowance. It can belong to a planned expense, or not.",
	"spending:due": "What you planned for this year. \"Pay\" opens the payment with the planned amount filled in. A trip can have several payments.",
	"spending:payments": "Large payments of this year. Press one to correct or delete it.",
	"spending:aside": "If you put this much away every week, the regular planned expenses are covered when they come.",
	"spending:chart": "White: the money really spent so far. Blue: the plan. Steps are large payments.",

	# Forecast
	"forecast:goal": "When the middle line of the forecast reaches your goal. Below it: when the original plan would have reached it.",
	"forecast:gap": "Your real balance compared with the original plan today. Saving is what you put in more or less than planned; market is the rest.",
	"forecast:out": "In how many of the simulated futures the money is gone before a locked account, such as a 401k, opens.",
	"forecast:count": "Which accounts are added up. This changes only what you see, not the plan. The goal stays the same.",
	"forecast:plan": "The plan you saved, unchanged by later edits.",
	"forecast:plan_range": "90 of 100 simulated futures of the original plan lie inside. Shows whether your real balance is still normal.",
	"forecast:real": "The balances you reported, plus the money you added since.",
	"forecast:today": "The middle of all simulated futures, starting from your latest balance.",
	"forecast:today_range": "90 of 100 simulated futures lie inside. The wider it is, the less certain the result.",
	"forecast:goal_line": "The amount you need. It rises every year with inflation.",
	"forecast:alone": "Shows how savings would grow if living expenses were never taken out after the job ends, as if somebody else paid them. Saving still stops with the job. Your plan is not changed.",
	"forecast:alone_fixed": "Your plan already says that expenses are covered during breaks (Plan, Work, During breaks).",
	"forecast:log": "Draws every doubling equally high, so steady growth is a straight line. Without it you see plain dollars.",
	"forecast:median": "The value that half of all futures exceed. The geometric mean is more cautious: it falls sharply when the money runs out in some futures.",
	"forecast:pace": "As planned: your planned deposits and returns. My real pace: the deposits you really made. The past repeats: exactly your deposits and returns so far. That is not a prediction.",
	"forecast:ranges": "Shows only this part of the time.",
	"chart:handle": "Drag this line to another date.",
	"chart:years": "Turn the wheel here to zoom only in time.",
	"chart:values": "Turn the wheel here to zoom only the amounts.",

	# Purchase
	"purchase:loss": "How much less you will typically have on the loss date if you buy it. The loss counts all your accounts.",
	"purchase:chart": "What the purchase has cost you by each date: price, interest and the growth you gave up. Drag \"Loss date\".",
	"purchase:savings": "Your savings with and without the purchase. The gap looks small beside a lifetime of savings; the chart above shows it in full.",
	"purchase:save": "Saves it as an idea, so you can look at it again. Ideas change nothing else.",
	"purchase:down": "Untick it to see what the monthly payments alone would cost you.",
	"purchase:monthly": "Untick it to see what the down payment alone would cost you.",
	"purchase:whatif": "Try another price or down payment. The dashed line in the chart shows the result. Nothing is saved.",
	"purchase:receipt": "Everything the purchase has cost you by the loss date.",

	# Plan
	"plan:balances": "What is really in your accounts. Log money when you add it, and report a balance when you look it up.",
	"plan:goal": "The amount you want to have. It is only a target to compare with; nothing is taken out for it.",
	"plan:work": "When money comes in. Time without a job is a break, and then living expenses come from savings.",
	"plan:destinations": "The places where you save, with their expected return. They are spent from top to bottom.",
	"plan:allocation": "Splits what you save per paycheck between the accounts.",
	"plan:expenses": "What you live on per year. It is taken from savings only when no job pays it, and it rises with inflation.",
	"plan:itemized": "The allowance for a whole year plus the planned expenses that come back. Only information, unless you choose it for the forecast.",
	"plan:planned": "Everything you expect to pay outside the allowance: insurance, taxes, trips. Real payments are logged on the Spending tab.",
	"plan:original": "A frozen copy to compare yourself with. Later changes affect only the forecast.",
	"plan:assumptions": "Inflation and the number of years shown.",

	# Family
	"family:sharing": "One computer is the master. The others sync with it on your home Wi-Fi.",
	"family:people": "Members log purchases. Editors also change the budget. Owners can do everything. Seeing savings is a separate right.",
	"family:books": "A book is one complete set of data. A private and a family book never mix.",
	"family:history": "Press an entry to take it back. This also brings back things that were deleted.",
	"family:device": "Settings that apply only to this device.",
}

## Texts for fields in forms, by their label.
const FIELDS := {
	"Average return per year": "What you expect on average. An assumption, not a promise.",
	"Volatility per year": "How much the value swings. About 15% is common for stocks, close to 0% for savings accounts.",
	"Moves with": "Accounts that move with the same market rise and fall together.",
	"Can be spent": "A 401k usually opens at the age of 59.5.",
	"Spending order (1 = first)": "Which account is emptied first when you live off savings.",
	"Tax when taking money out": "A flat rate. Leave it at 0 to ignore taxes.",
	"Share of money left over from salaries": "Only for jobs that are worked out from a salary: how the rest is split between the accounts.",
	"Safe withdrawal rate": "The share of your savings you can spend per year and expect them to last. 3.5% is a cautious value.",
	"In prices of": "Which year's money you mean. The amount rises with inflation from this date on.",
	"Target date (optional)": "Shows the chance of reaching the goal by then.",
	"Loss date": "The day on which you want to know what the purchase has cost you.",
	"Other monthly costs, such as insurance and fuel": "Costs that you would not have without the purchase.",
	"Belongs to": "Links the payment to something you planned, so that plan and reality can be compared.",
	"How often": "Choose \"once\" for a single trip or repair.",
	"Not needed while nobody works": "Leaves the expense out during breaks, to test a leaner time.",
	"Use this from": "Earlier periods keep their own amount. A period that is cut short gets less.",
}

const LINE := 56


## Lines are broken here, because tooltips do not wrap by themselves.
static func break_lines(text: String) -> String:
	var lines := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		if line != "" and line.length() + word.length() + 1 > LINE:
			lines.append(line)
			line = word
		else:
			line = word if line == "" else line + " " + word
	lines.append(line)
	return "\n".join(lines)


## Set by the shell: off on phones and when the person does not want the texts.
static var enabled := false


## Gives a control its help text. Labels must notice the mouse for that.
static func on(node: Control, key: String) -> Control:
	return set_text(node, TEXTS[key])


static func set_text(node: Control, text: String) -> Control:
	node.tooltip_text = break_lines(text) if enabled else ""
	if node.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
	return node
