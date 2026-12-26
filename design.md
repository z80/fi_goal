# FI Goal: design

Status: revision 15, 2026-12-25. The user guide is in [docs/manual](docs/manual/README.md). **Section 16 describes the latest changes and overrides earlier sections where they differ.**
Engine: Godot 4.8 stable, standard build (GDScript, no .NET).
Reference model: `../fi_goal.py`. Reference burndown: `../burndown_chart.py`.

## 1. What the app does

1. **Burndown**: log purchases against an allowance and watch the money left fall. Bills and trips are tracked separately.
2. **Forecast**: a Monte Carlo simulation of savings against a goal that rises with inflation, with layoffs, breaks and new jobs.
3. **Purchase planner**: show what a big purchase really costs, by comparing the future with and without it.
4. **Family mode**: several apps share one budget, one goal and one set of saving destinations. One of the apps is the master. The others sync with it when people press **Sync**.

Not in scope: bank connections, investment advice, detailed tax calculation, multiple currencies.

## 2. Decisions

"You" = you asked for it. "Proposed" = my choice, open to change.

| # | Decision | Source | Reason |
|---|---|---|---|
| D1 | GDScript only | Proposed | The installed Godot has no .NET, and GDScript proved fast enough (section 12) |
| D2 | One app with three modes: private, master and joined. No separate server | You | Nothing has to run all the time |
| D3 | Every change is a small recorded operation, in local mode too | Proposed | Family mode then needs no rewrite, and there is a history to undo from |
| D4 | The master has the final say; the other apps work offline between syncs | Proposed | Simple to reason about, and shopping happens away from home |
| D5 | Encrypted WebSocket carrying JSON messages, not Godot RPC | Proposed | RPC needs matching scripts on both ends; family devices will not all update on the same day |
| D6 | Plain JSON files, no database | Proposed | Godot has no built-in SQLite; the data is small |
| D7 | Money stored as whole cents, simulated as floating-point dollars | Proposed | No rounding drift in the budget |
| D8 | Destinations in the same market move together | Proposed | The Python script moves brokerage and 401k independently, which understates risk |
| D9 | All scenarios reuse the same random market history | Proposed | The gap between two curves is then caused only by the purchase, not by luck |
| D10 | Geometric mean stays the headline curve; median is optional | You (Python history) | You removed mean and median from the script on purpose |
| D11 | Hiding a destination changes what is shown, never what is simulated | Proposed | Ticking a box should not change how you spend |
| D12 | Compatibility renderer and low-processor mode | Proposed | This is a 2D app; it should sit idle quietly. The project is currently Forward Plus. It also suits phones |
| D13 | The goal is an amount, or a passive income divided by a withdrawal rate | You | Two ways to state the same target |
| D14 | A work timeline instead of a single layoff date | You | Covers no layoff, a layoff, and a break followed by a new job |
| D15 | Allowance, bills and trips are three separate things | You | A car registration should not wreck the week's burndown |
| D16 | Windows and Android apps; the Windows PC is the first master | Proposed | A phone can take over later, once tested in that role |
| D17 | Three roles: owner, editor, member | You | Some people edit the goal and accounts, others only log purchases |
| D18 | Seeing savings is a separate switch per person, off for new members | You | Everyone sees the burndown; only chosen people see balances |
| D19 | Each person can have their own incomes and accounts | You | One person can lose a job while another keeps working |
| D20 | No binary plugins | You | The same project then exports to Windows, Android and Linux with Godot's standard templates |
| D21 | Each allowance period starts fresh: nothing left over and no overspend is carried forward | You | It is there for discipline, not precise accounting |
| D22 | Sync only on the home Wi-Fi | You | No VPN or open ports to look after |
| D23 | Sync is a switch: while it is on and the app is open, the app looks for the others | You | Nothing runs in the background and no device has to stay awake |
| D24 | The latest edit wins | You | No conflict questions to answer |
| D25 | Two sets of curves: the original plan, and a forecast from real balances | You | Shows both how far off plan you are and where you are really heading |
| D26 | Past savings pace is used fully, past market returns only slightly | Proposed | A year or two of returns is mostly luck (section 5) |
| D27 | One chart widget for every plot, with zoom, drag and hover on mouse and touch | You | Learn it once, use it everywhere |
| D28 | One scene per screen that rearranges itself, not separate desktop and phone scenes | Proposed | Every change is made once |
| D29 | The purchase planner shows the loss on its own chart | Proposed | Beside millions in savings the gap is almost invisible (section 3) |
| D30 | Each set of curves has its own optional range, including the plan's range from the start date | You | Shows whether today's balance is still inside what the plan expected |
| D31 | The value axis switches between log and linear; log is the default | You | On a log axis steady growth and inflation are straight lines |
| D32 | One choice of counted destinations applies to every savings chart; all are counted by default | You | The same question, "how am I doing without the 401k?", everywhere |
| D33 | Portable: all files stay in the app's own folder | You | The app can be moved or backed up by copying one folder |

## 3. Screens and UI

The pictures come from the app itself, with sample purchases.

### Screens

| Screen | Contents |
|---|---|
| **Allowance** (home) | Burndown chart, amount left, quick-add purchase |
| **Forecast** | Original plan, real balances and forecast from today, goal line, destination checkboxes, draggable job start and end, headline results |
| **Purchase** | Loss counter, loss chart, with/without curves, receipt |
| **Plan** | Goal, work timeline, bills and trips, destinations and allocations, balance checkpoints |
| **Family** | Sync state, members, invites, change history |

The **Sync** button and the time of the last sync stay at the top of every screen.

People without savings access see Allowance, bills and trips, their own income, and a simplified purchase planner (section 10). Tabs they cannot use are absent, not greyed out.

### Allowance

![Allowance on desktop](docs/ui/app_allowance.png)

- The number that matters is the largest thing on screen: what is left, and what that means per day.
- Logging a purchase is an amount and one press. Category, note and date can be added afterwards by tapping the entry.
- Hovering shows the money left, the ideal pace and that day's purchases.

![Allowance on a phone](docs/ui/app_phone_allowance.png)

### Forecast

![Forecast on desktop](docs/ui/app_forecast.png)

- Each checkbox has the color of its curve, so there is no separate legend.
- **Ranges are optional and separate.** The plan's range starts at the plan start date; the forecast's range starts at the latest checkpoint. At first only the forecast's range is on.
- **Count in the total** picks the saving destinations. Curves, ranges, goal date, distance from plan and the reading under the pointer all follow it. The last one cannot be unticked.
- **Log scale** switches the value axis. Time stays where it is and the value axis refits.
- Range buttons jump to **So far**, 5 years, 10 years or everything.
- The vertical **Job ends** line can be dragged. A 1,000-path preview follows the pointer; the full simulation runs on release.
- The point where the goal is reached is marked on the curve.

**So far**, with the plan's range switched on, answers "am I still inside what I expected?":

![Real balances inside the plan's range](docs/ui/app_forecast_so_far.png)

At a checkpoint the reading also says how the real balance ranks, for example "better than 36% of plan outcomes".

On a phone the destinations stay visible, and the curve, range and axis switches open with **Curves**:

![Forecast on a phone](docs/ui/app_phone_forecast.png)

### Purchase

![Purchase planner on desktop](docs/ui/app_purchase.png)

- The prototype showed that the gap between two savings curves is **barely visible**: $163,000 is a thin sliver beside millions. The loss therefore gets its own chart, on its own scale, as a growing red area.
- Drag **Loss date** and the counter and receipt change with it.
- The two charts share one time axis. Zooming or dragging one moves the other.
- The savings chart follows the counted destinations and the log switch. The loss, the counter and the receipt **always cover everything**, because hiding the account that pays must not make a purchase look cheaper.

![Purchase planner on a phone](docs/ui/app_phone_purchase.png)

### Desktop and phone layout

- Below 700 units wide, the side menu becomes tabs along the bottom, side panels move under the chart, and some details open on tap. The same nodes are rearranged. Resizing the desktop window switches layout live.
- Sizes follow screen density, not pixels. The project's current stretch mode (`canvas_items`) would shrink the whole desktop layout onto a phone, so it is switched off and `content_scale_factor` is set from the screen's density.
- Everything touchable is at least 48 units high.
- The chart area of a phone screen does not scroll, so dragging a chart never fights with scrolling the page.
- Chart edges stay clear of the screen edge, where Android uses swipes for "back".

### Look

- Dark and light themes, following the system setting by default. One Godot `Theme` resource holds all colors, fonts and spacing.
- Colors keep one meaning everywhere:

| Color | Meaning |
|---|---|
| Blue | Original plan |
| Orange | Forecast from today; below pace in the burndown |
| White, or black in the light theme | Real balances |
| Green | Goal; on pace; "don't buy" |
| Red | Overspent; money lost |

- Color is never the only signal: the goal and plan lines are dashed, real balances have dots, and states are also written in words.

## 4. Burndown, bills and trips

### Allowance burndown

Default: **$1,000 per week, starting Saturday**, so the week closes on Friday when you pay bills and cards.

| Setting | Choices |
|---|---|
| Period | Weekly, every two weeks, monthly, or a custom number of days |
| Start | Day of the week; day of the month; or a start date for two-week and custom periods |
| Amount | Dollars per period |

Every period starts at the full amount. There is no rollover setting.

- A monthly start day of 29 to 31 falls back to the last day in shorter months.
- Switching from weekly to monthly suggests the matching amount: $1,000 a week is about $4,348 a month.
- A new setup starts on a date you choose. The period it interrupts is cut short and its amount reduced by the days removed. Past periods never change.

Chart:

- The straight line is the ideal pace from the full amount to zero. The stepped line is the actual money left.
- Below the ideal pace the line turns amber. Below zero it turns red and keeps going down.
- Weekly charts label the days along the top, as your printed chart does. Longer periods label dates.
- Quick-add needs only an amount. Category, note, date and buyer are optional or prefilled.
- Tapping a step shows that purchase, with edit, delete and undo.
- In family mode each person has a color. Purchases from others appear after a sync.
- The last day shows a closing summary: spent, left over, and who bought what.

### Bills

Car registration, insurance and similar. Fields: name, amount, how often (every N weeks, months or years), next due date, optional end date.

- Bills do not touch the allowance.
- An upcoming list shows what is due, and how much to **set aside per week** to be ready for all of it.

### Trips

A trip has a name, dates and a budget, and can repeat yearly. Each trip gets its **own burndown chart** over its dates.

Every purchase is charged to the allowance, a bill or a trip. During a trip the app offers the trip first.

### Links to the forecast

- **Yearly expenses** = allowance + bills + trips. $1,000 a week is about $52,200 a year.
- The confirmed estimate is **$70,000** a year in total, which leaves about **$17,800** for bills and trips. The forecast uses that total and shows how much of it is itemized so far. You choose when to switch to the itemized sum.
- Any bill or trip can be marked **pause when not working**, to test a leaner break.
- **No double counting.** Logged purchases never reduce savings balances, because the checkpoints already reflect them.
- **Overspend cost.** A period that ends over budget shows what that overspend would have grown to by the loss date you choose.

## 5. Plan inputs

### Goal

State the goal in one of two ways. The app always shows the other one beside it.

| Mode | You enter | The app works out |
|---|---|---|
| **Amount** (default) | $2,300,000 | The yearly income it supports |
| **Passive income** | Yearly income, for example $70,000 | The amount needed |

Shared settings:

| Field | Default |
|---|---|
| In prices of | December 2025 for the amount; today for passive income. Any past or future date works |
| Safe withdrawal rate $w$ | 3.5% |
| Inflation $i$ | 3.5% |
| Target date | None. If set, it adds a marker and the chance of making it by then |

With passive income $I$, the amount is

$$G_0 = \frac{I}{w}$$

and the goal line on date $t$, with prices of date $B$ and years as the unit, is

$$G(t) = G_0 (1 + i)^{\,t - B}$$

This works in both directions, so income stated in 2035 dollars is reduced to today's prices correctly.

At 3.5%, $2,300,000 supports **$80,500** a year, while $70,000 a year needs **$2,000,000**. Both are in the same prices.

### Work timeline

Each person has a row of jobs on a shared time axis. Any time without a job is a break for that person. Ends can be dragged on the chart. A person does not need the app to have a row. The starting setup is one person with one income.

| Preset | Timeline |
|---|---|
| **Layoff** (default) | Current job ends 2027-12-01, nothing after |
| **No layoff** | Current job never ends |
| **Break, then new job** | Current job ends, a break of a set length, then a job with a salary, start and end |

More jobs and breaks can be added, for any number of people.

Each job is described in one of two ways:

1. **Contributions I enter.** Used for the current job, with the script's numbers. A second field says how much of the household expenses this job pays, $X$. The default is all of them.
2. **From salary.** Used for a new job. Fields: yearly salary $Y$ and the date of its prices, yearly raise, share paid into that person's 401k $k$, and one combined rate for taxes and deductions $\tau$ (placeholder 25%).

All incomes are pooled. With yearly household expenses $E$ and other income $O$, the money left to allocate per year is

$$A = \sum_{\text{salary jobs}} Y(1-k)(1-\tau) \;+\; O \;-\; \max\!\Big(0,\; E - \sum_{\text{entered jobs}} X\Big)$$

If $A$ is positive it is split by the household allocation. If it is negative the shortfall is taken from savings. So when one person is laid off, the other's pay reduces the withdrawals instead of being treated as covering everything.

When a second person is added, the app asks whether the existing contributions already include theirs, so nothing is counted twice.

When someone is on a break:

- Expenses not paid by other incomes come from savings (default). **Expenses covered** switches this off, as in the script's `coast` mode.
- Optional severance, and optional monthly income with dates.
- A month that is partly worked is prorated.

### Saving destinations

Any number of them. Starting set: HYSA, brokerage, 401k.

| Field | Example |
|---|---|
| Name, color | 401k |
| Belongs to | Joint, or one person. Each person has their own 401k |
| Market | Stocks or Cash (same market = moves together) |
| Average return, volatility | 10%, 15% |
| Contributions | Per job: per paycheck, monthly, and yearly bonus with its month |
| Available from | Always, a date you type, or a person's birth month plus an age (59.5 for a 401k). Default for the 401k: June 2040 |
| Draw order | Which one is spent first |
| Withdrawal tax | Flat percentage, default 0% to match the script |

**Allocation** has two linked views of the same numbers: dollars per destination, or a total with percentage sliders. Moving one slider keeps the total and rescales the others. A destination can be locked, so the 401k contribution stays put while the rest is moved.

### Balances and deposits

Each saving destination has two separate actions on the Plan tab:

| Action | You enter |
|---|---|
| **Add money** | Amount and date. A box marks money taken out |
| **Report balance** | What the account shows now, and the date |

- They do not have to happen together, and accounts can be reported on different days.
- The balance shown is the last report plus the money added after it. The forecast starts from there.
- On the same day the order counts: money logged after a report comes on top; a later report includes everything logged before it.
- The latest entries are listed below and can be corrected or deleted.

This separates **what you saved** from **what the market did**:

- A destination without logged deposits is assumed to receive the planned ones. They are written down with each report, so changing a job later does not rewrite the past.
- Once deposits are logged for a destination, only logged money counts from that span on.
- For accounts filled from the paycheck, such as a 401k, a box says that the planned deposits also arrive by themselves. Logged money is then extra. It is on by default for accounts that are locked.

### Plan against reality

The Forecast screen has three layers. Each can be switched on or off, and all follow the destination checkboxes.

| Layer | Starts | Drawn as |
|---|---|---|
| **Original plan** | Plan start, December 2025 | Blue band and dashed line |
| **Real balances** | Your checkpoints | White line with dots (black in the light theme) |
| **Forecast from today** | Latest checkpoint | Orange band and solid line, continuing from the last dot |

- The original plan is **frozen** when saved, with its own goal, timeline and assumptions. Later edits change only the forecast. "Make this the new plan" replaces it, and older plans are kept.
- On first import, the frozen plan uses the balances and contributions of December 2025.
- Each layer's band can be switched on separately. When both are on, each keeps an outline in its own color so they can be told apart.
- The forecast begins exactly at the date of the latest checkpoint, so it continues from the last dot.
- The goal is the same amount whatever is counted. Leaving out the 401k therefore asks whether the rest alone would reach it.

The forecast from today can use one of three assumptions:

| Assumption | Deposits | Returns |
|---|---|---|
| **As planned** (default) | Planned | Planned |
| **My real pace** | What you really added, averaged over up to the last 12 months | Planned, nudged slightly by what you really earned |
| **If the past repeats** | What you really added | Exactly what you really earned. One dotted line, no band, labeled "not a prediction" |

Real deposits apply only while the job they come from is active, so a layoff still stops them. The yearly bonus is kept separate so that it is not counted as monthly pay.

**Why returns are only nudged.** After $T$ years, the average observed return has an uncertainty of about $\sigma/\sqrt{T}$. With 15% volatility that is about 15 percentage points after one year, larger than the 10% being estimated. The nudge uses the weight

$$w = \frac{T s^2}{T s^2 + \sigma^2}$$

where $s$ is how unsure we are of the planned return (default 2 points). That gives about 2% weight after one year and 15% after ten. The weight is shown on screen.

Headline numbers beside the chart:

- Ahead of or behind plan, in dollars and as a position within the plan's range
- That gap split into **saving** and **market**
- Goal date in the original plan and in the forecast from today
- A small history of how the forecast goal date moved at each checkpoint

The purchase planner always compares against the forecast from today.

**What your four checkpoints show.** Prototype figures, assuming deposits went in as the script plans:

| | HYSA | Brokerage | 401k |
|---|---|---|---|
| Change, Dec 2025 to Dec 2026 | +$10,196 | +$150,500 | +$62,388 |
| Planned deposits | $1,000 | $133,500 | $44,800 |
| Left over | $9,196 | $17,000 | $17,588 |
| Same as a yearly return of | 19%, not possible for savings interest | 2.8% | 3.8% |
| Return since August 20 | not meaningful | -6.3% | -6.2% |

- Interest explains only about $1,500 of the HYSA figure, so roughly $7,700 looks like deposits that were not recorded. This is why the "money added" field exists.
- Total $1,163,084 against a plan of about $1,222,000: **$59,000 behind**, at about the 36th percentile of the plan, which is well inside its normal range.

| No layoff, goal $2.3M in December 2025 prices | Goal reached |
|---|---|
| Original plan | August 2031 |
| Forecast from today, as planned | September 2031 |
| If the past repeats | May 2035 |

With the default layoff in December 2027 and no new job, neither the original plan nor the forecast from today (as planned) reaches the goal.

## 6. Simulation

Monthly steps, 10,000 paths, 25 years by default. For destination $a$ in market $g$:

$$S_a(m) = S_a(m-1)\,\exp\!\left[\frac{\mu_a - \tfrac12\sigma_a^2}{12} + \sigma_a\sqrt{\tfrac{1}{12}}\;z_g(m)\right] + C_a(m) - W_a(m)$$

$C$ is contributions and $W$ is withdrawals.

Order within a month:

1. Growth
2. Contributions from each active job
3. Expenses not covered by pay or other income, with bills and trips in the month they fall due
4. Planned purchase payments

Rules:

- Withdrawals follow draw order and skip destinations that are not available yet.
- An expense that cannot be paid is recorded as **unmet**. A path "runs out" the first month this happens.
- **Bridge check:** the share of paths with no unmet expense before the first locked destination opens. This replaces the hardcoded age 45. The opening date is a marker on the chart and can be dragged to try other dates.
- Contributions stay flat in dollars, as in the script. A yearly raise is a setting, default 0%.

Results per month, for the ticked destinations only:

- Geometric mean, optional median, and the 5th and 95th percentiles, labeled as such (the script calls them 10th and 90th)
- Date the headline curve reaches the goal
- Chance of being at or above the goal on any date, and on the target date if one is set
- Chance of money running out before the 401k opens

The geometric mean treats an empty path as $1, as the script does. Once many paths run out it falls sharply, so the app shows the run-out percentage beside it.

### Destination checkboxes

Balances are kept per destination and per path, so ticking a box only re-adds and re-sorts them. Presets: **Without 401k**, **Everything**, and your own. The goal comparison follows the ticked set.

### Speed

- Random market history is generated once per plan from a stored seed, then reused for every change.
- The first 1,000 paths are generated first so the first chart appears early; the rest follow in the background.
- While dragging: 1,000 paths. On release: 10,000.
- Work runs in `WorkerThreadPool`. Only the newest request is shown; stale results are dropped.
- The same seed gives the same result whatever the number of processor cores.

## 7. Purchase planner

### Inputs

Name, price, purchase date, down payment, loan rate, number of months, which destination pays, and the **loss date**. Optional: monthly running costs and resale value on the loss date. Paying cash is a 100% down payment.

Monthly payment for a loan $P$ at monthly rate $r$ over $n$ months (or $P/n$ at zero interest):

$$M = \frac{P\,r}{1 - (1+r)^{-n}}$$

### Four futures

| Future | Down payment | Monthly payments |
|---|---|---|
| Don't buy | no | no |
| Down payment only | yes | no |
| Payments only | no | yes |
| Buy it | yes | yes |

Two switches choose which future is compared with "Don't buy". Two charts share a time axis:

1. **Money lost by each date**: the typical loss as a red area, with its range on hover.
2. **Total savings**: both curves with the gap filled red. The "buy" curve is drawn as "don't buy" minus the typical loss, so the gap equals the counter when every destination is counted.

### The loss

For each simulated path, on loss date $T$:

$$\text{Loss}(T) = S_{\text{don't buy}}(T) - S_{\text{buy}}(T)$$

It is split into three parts that add up:

1. Price of the item
2. Loan interest
3. Growth you gave up (the remainder)

The typical loss is the median, with the 5th to 95th percentile range beside it. Both future and today's dollars are shown. If the loan is not finished by $T$, only payments made by then count, and the remaining debt is shown separately.

### Making it hurt, honestly

- A large red counter that climbs as you drag the loss date forward.
- "Goal reached **3 months later**", with both dates. If the goal is not reached either way, it shows the change in the chance of running out of money instead.
- A receipt: sticker price at the top, true cost at the bottom.
- "That is 45 weeks of your weekly budget."
- **What if?** Two sliders: another price, and a down payment from nothing to the whole price. The new monthly payment, the difference in the loss and a dashed line on the loss chart follow. Paying more up front usually costs more by the loss date when savings are expected to earn more than the loan rate, although it saves interest.
- **Hold to commit** for three seconds. The easy button is **Sleep on it**, which saves it as an idea.
- No exaggeration: every number comes from the simulation, and the range stays visible.

### Worked example

A $45,000 car, $9,000 down, $36,000 at 6.5% over 60 months, bought at the latest checkpoint and paid from the brokerage. That is $704.38 a month and $51,263 in total, of which $6,263 is interest. Price and rate are illustrative. Losses count all destinations.

| | Layoff Dec 2027, no new job | One-year break, then 5 years saving as now |
|---|---|---|
| Typical loss after 10 years | $105,000 ($74,000 today) | $105,000 ($75,000 today) |
| 5th to 95th percentile | $40,000 to $203,000 | $54,000 to $203,000 |
| Typical loss after 20 years | $231,000 ($116,000 today) | $256,000 ($129,000 today) |
| Goal reached | Never, with or without the car | 3 months later |
| Runs out before the 401k opens | 20% becomes 25% | 0% either way |

### After the decision

An item is an **idea**, **planned** or **bought**.

- Ideas affect only the planner. Planned items can be included in the main forecast with a switch.
- For bought items, once a later checkpoint exists the down payment and past payments are already in the balances. Only the remaining payments are simulated.
- Bought items stay out of the weekly burndown unless you choose otherwise.

## 8. Structure

```text
main.tscn, main.gd        theme and screen scale, then the shell
app/      app.gd          autoload "App": open book, preferences, import and export
          worker.gd       one background thread; keeps only the newest request
core/     dates.gd, money.gd, budget.gd
          plan_input.gd   records -> monthly numbers for the simulator
          simulator.gd    random markets, monthly loop, percentiles
          reality.gd      checkpoints against the plan, real pace
          forecast.gd     what the Forecast and Purchase screens show
book/     schema.gd       every kind of record, its fields and limits
          book.gd         operations, latest edit wins, undo
          storage.gd      journal, snapshot, backups
          access.gd       who may see and change what
sync/     sync.gd, invite.gd
ui/       shell, chart/, allowance/, forecast/, purchase/, plan/, family/, parts/, theme/
tests/
```

- A **book** is one complete set of data. You can have a private book and join a family one.
- Screens never edit data directly. They submit an operation, and the book emits a signal when the data changes.
- Each screen is a scene with its fixed layout. Lists, switches and forms are filled in by its script.
- One form scene edits every kind of record, from a description of its fields.
- Colors and the theme are in `ui/theme/palette.gd`.

### Chart widget

`ChartView` is one custom `Control`. It knows nothing about money or savings: a screen gives it series to draw, and it reports hover, view changes and dragged handles as signals.

| Action | Mouse | Touch |
|---|---|---|
| Read values | Move the pointer | Press and hold, then slide |
| Keep the reading on screen | Click; click again to release | Tap; tap again to release |
| Zoom | Wheel, around the pointer | Two fingers, around their middle |
| Zoom time only | Wheel over the date axis, or Shift + wheel | Shown range buttons: 1, 5, 10 years, all |
| Zoom values only | Wheel over the value axis, or Ctrl + wheel | - |
| Move | Drag with the wheel pressed | One finger; two fingers also move while zooming |
| Drag a handle (job end, loss date) | Left button | One finger, within 24 units of the line |
| Back to the full chart | Double-click | Double-tap |

Behavior:

- The point under the pointer, or between the fingers, stays in place while zooming.
- The view cannot leave the data. The closest zoom is three months on the forecast and six hours on the burndown.
- The readout snaps to months, shows every visible curve in its own color, and moves aside near the edge. On touch it stays at the top, away from the finger.
- Date labels change with the zoom from years to quarters to months. Money labels use steps of 1, 2 and 5.
- Dragging a slider or handle keeps the current zoom. Changing the counted destinations, the visible curves or the scale keeps the time range and refits the values.
- On a log axis a zero balance is drawn at the axis floor and marked "ran out". The floor is 1/1000 of the highest value.
- The burndown is always linear, because it has to reach zero.

Construction:

- Curves and readout are two layers. Moving the pointer redraws only the readout.
- Nothing is drawn while nothing changes, which saves battery.
- Godot also turns touches into fake mouse events so that buttons work. The chart ignores those, otherwise each touch would count twice.
- Series are drawn only inside the plot area. Bands get a smooth outline, because their filled edges look jagged on their own.

## 9. Data and storage

| Record | Main fields |
|---|---|
| Purchase | id, cents, date, category, note, member, charged to, revision, deleted |
| Allowance | cents, period type, start day or date, valid from |
| Bill | name, cents, interval, next due, end date, pause when not working |
| Trip | name, dates, cents, repeats, pause when not working |
| Goal | mode, cents, price date, withdrawal rate, inflation, target date |
| Person | name, birth month (optional), linked member (optional) |
| Job | person, start, end, method, contributions and expenses paid, or salary fields |
| Break settings | mode, severance, other income |
| Destination | owner (joint or a person) and the fields from section 5 |
| Checkpoint | date, reported balance per destination, planned deposits written down with it |
| Deposit | destination, date, cents (negative when taken out), note |
| Saved plan | frozen copy of goal, jobs, destinations and starting balances, date saved |
| Planned item | fields from section 7, status |
| Member | name, color, role, savings access |

- Files: `snapshot.json` plus `journal.jsonl`, one operation per line. The snapshot is refreshed regularly.
- The snapshot is written to a temporary file and then renamed over the old one, so a crash leaves one complete version. A damaged last journal line is ignored.
- A daily backup is kept for 30 days. Export and import use one JSON file.
- Dates are `YYYY-MM-DD` without a time zone. A purchase belongs to the buyer's local day.
- Godot reads every JSON number as floating point, so cents are converted to whole numbers and checked on load.
- **Portable:** everything is in the folder `data` next to the program, and nothing is written to AppData. Godot's own log and shader cache are switched off. Started from the editor, the app uses `data` in the project folder, which git ignores. Phones allow only the app's private folder (`user://`). Your current numbers from `fi_goal.py` are imported once.

## 10. Family mode

```text
   Android phone ──┐
                   ├── encrypted, home Wi-Fi ──►  Windows PC (master)
   Android phone ──┘                              also a normal app
```

### Modes

| Mode | What it does |
|---|---|
| **Private** (default) | One device, one person, no network |
| **Master** | A normal app that also holds the family book and settles changes during a sync |
| **Joined** | Has its own copy of the family book and exchanges changes with the master during a sync |

- "Share this book" turns a private book into a family book and makes this app the master.
- "Join a family" connects to a master that is inviting. The first sync downloads the current state, limited to what that person may see.
- A device can keep a private book next to the family one. They never mix.
- There is exactly one master per family book, and it must belong to an owner because it holds everything.
- Between syncs every app works fully from its own copy, and all network connections are closed.

### The Sync switch

**Sync** is a button that stays down until pressed again.

1. Everyone opens the app on the home Wi-Fi and presses **Sync**, in any order. The master must be one of them.
2. While the button is down and the app is open, the master listens and the others keep looking for it. There is no time limit.
3. As each app connects, its name appears on every screen. It sends its waiting changes and receives what it is missing.
4. Apps stay connected while their buttons are down. The first phone therefore also receives what the last phone brings, and new purchases appear on the others right away.
5. Sync stops when the button is pressed again or the app is closed. On the master, the port then closes.

- If a phone locks or switches to another app, sync pauses. It continues by itself when the app is back on screen with the button still down.
- After the app is closed and reopened, the button is up.
- After ten minutes with nothing found, the app looks less often to save battery, but does not stop.

What people see beside the button:

| Situation | Message |
|---|---|
| Looking | "Looking for the family PC. Is Sync pressed there, and is this phone on the home Wi-Fi?" |
| Exchanging | "Receiving 7 purchases" |
| Up to date | "Up to date with Anna and Ben" |
| Someone missing | "Up to date with Anna. Ben last synced Tuesday" |
| Connection lost | "Looking again. Your changes are safe" |

An interruption does no harm: every change has a unique id, so sending it twice counts once.

Windows asks once for firewall permission. Allow private networks only. Some routers block devices from seeing each other, often on guest Wi-Fi. For that case the master shows its address, which can be typed in.

### Between syncs

- The burndown shows its age: "Synced Tuesday 18:40. Later purchases by others are missing." It turns amber after two days, because the amount left may look too high.
- The app suggests a sync on the last day of the period, which is Friday by default, before the closing summary.
- **Late purchases** land in the period of their own date, even if that week has already closed. The closed week is recalculated and marked as updated.

### How changes are settled

- A change made on a joined app takes effect there at once and is marked "not synced yet". The master gives it a number at the next sync and writes it to its journal.
- If the master rejects a change, it is undone on that app with an explanation.
- **Catching up:** an app says the last number it saw and receives everything after it.
- **Purchases never conflict** when they are new.
- **The latest edit wins.** When two people change the same thing, the one edited last applies, whichever phone syncs first. A deletion counts as an edit.
  - This works per field, so changing a purchase's note does not undo someone else's change to its amount.
  - Values that only make sense together count as one field: the goal's mode, amount and price date; the allocation percentages; a job's start and end.
  - Each app compares its clock with the master's while syncing and corrects its edit times, so a wrong phone clock does not win by accident. Exact ties are settled by the edit's id, so every device picks the same one.
  - The replaced value stays in the change history and can be restored.
- **Simulation** runs on each device with savings access, from the shared plan and seed.
- Large books are sent in pages, because Godot's default WebSocket buffer is 64 KB.

### Changing the master

- **Planned move:** sync once more, then press "Make this device the master" on another owner's computer. Everyone, including the old master, joins it with a new invite. Unsent changes are kept.
- **Lost or broken master:** any owner's device has a full copy as of its last sync and can become the new master. Everyone gets a new invite and keeps their unsent changes. An app that holds newer confirmed changes than the new master sends them back.
- Each change of master raises a **term number**. An old master that comes back sees the higher number at its next sync, steps down, and offers to join. This prevents two masters.

### Permissions

A **role** says what someone may change. **Savings access** says whether they may see money you have saved. They are set separately for each person.

| Role | Owner | Editor | Member |
|---|---|---|---|
| Log purchases, edit or delete own | yes | yes | yes |
| Edit own income | yes | yes | yes |
| Edit allowance, bills and trips | yes | yes | no |
| Correct other people's purchases | yes | yes | no |
| Edit goal, other incomes, destinations, checkpoints | yes | with savings access | no |
| Share planner items, mark them planned or bought | yes | with savings access | no |
| Invite and remove people, change roles and savings access | yes | no | no |

| Can see | With savings access | Without |
|---|---|---|
| Allowance burndown, all purchases, bills and trips | yes | yes |
| Own income | yes | yes |
| Other people's incomes, balances, goal, forecast | yes | no |
| Purchase planner | full | price, loan interest and lost growth only |

- Owners always have savings access. New editors and members start without it.
- **The master never sends hidden data** to a device without access. Hiding it only on screen would not protect it.
- The simplified planner uses the average return, not balances, so it reveals nothing about savings. It never mentions the goal date.
- Hidden changes still use up a number in the sequence. The device receives an empty placeholder, so catching up works, though it can tell that something changed.
- Changes to roles and savings access take effect at that person's next sync. Granting access then downloads the hidden data. Removing it makes the app delete its copy, but cannot undo what someone has already seen.
- People with savings access see everyone's income, because the forecast on their device needs it.

The master enforces all of these rules. There can be more than one owner.

Anyone using the master PC under the same Windows account can open the app and see everything. An optional PIN on the savings screens stops casual looking, but does not encrypt the files.

### Security

- An app creates its own certificate when it becomes master. Owners create invites inside the app.
- **Joining without typing** is the normal way. On the master: Family, a person, "Invite a device". On the other device: "Join a family". It finds the master, both show the same 6-digit number, and a person presses "Yes, they match" on both. Closing the dialog ends the invitation.
  - The number is calculated from the master's certificate, the new device's key and a random part from each side. The master is bound to its part before it sees the other one, so a device in between cannot steer the number. It would have to be lucky once in a million, in front of both people.
  - Both sides confirm, because a false master could otherwise simply claim that it was confirmed.
  - Nothing secret is sent while pairing. Afterwards the device trusts only that certificate.
- **With a code**, when the devices do not find each other: an invite of about 60 letters and digits, short enough to type: the fingerprint of the master's certificate, a secret, the start of the book's id and the master's address. It works once, for one device, within 24 hours. Send it privately.
- The certificate itself is fetched during the first sync and accepted only when it matches the fingerprint, so a false master cannot step in. (The first version put the whole certificate into the invite. At 2,000 characters it did not survive being pasted on a phone.)
- A person can use several devices. Each one needs its own invite.
- Each device then gets its own random token. The master stores only its hash, and the owner can remove a device.
- A joined app accepts only the certificate from the invite.
- The master validates every message: type, size, ranges and permission. It never accepts serialized Godot objects.
- Home Wi-Fi only, and the port is open only during a sync. **Do not open it to the internet.**
- Files on disk are not encrypted. They are as private as the Windows account or phone they are on.

### Android phones

- Installed from an APK file you build, not from an app store.
- Always sign with the **same key**, and back it up. With a different key, Android refuses updates and the app must be removed first, which deletes its local data.
- Google is introducing developer verification for apps installed outside the store. It is scheduled to expand worldwide in 2027. Installing over a USB cable with `adb` is exempt, and a free limited account covers up to 50 devices.
- The app only uses the network during a sync, while it is on screen, so Android's background limits do not matter. There are no push notifications.
- Building needs OpenJDK 17, the Android SDK and Godot's 4.8 export templates on the Windows PC.

## 11. Build order

| Step | Result | Done when |
|---|---|---|
| 1. Foundation | Project settings, book, storage, tests | Data survives a restart and a simulated crash mid-save |
| 2. Burndown | App shell, chart widget, and the allowance chart with all period types, on Windows | Weeks, months and a mid-period switch add up to the cent |
| 3. Device check | Step 2 and a simulator speed test on one phone; a bare encrypted connection from it to the PC | Quick-add and two-finger zoom are comfortable, the phone's path count is chosen, and the two find each other over Wi-Fi after pressing Sync, in either order |
| 4. Simulator | `core/` complete, no UI | Results match the Python script within sampling error, in both modes |
| 5. Forecast | Original plan, real balances, forecast from today with its three assumptions, checkboxes, both goal modes, work timeline | Dragging a job's end updates smoothly; toggling the 401k needs no new simulation |
| 6. Plan editing | Allocations, checkpoints, bills, trips, import | Your current numbers can be maintained without touching code |
| 7. Purchase planner | Four futures and the loss breakdown | Loss matches the formula below; breakdown adds up exactly |
| 8. Family mode | Master and joined modes, invites, roles, savings access, the Sync switch, changing the master | A master and two joined apps end up identical after interrupted syncs, duplicate messages, edits to the same field and a change of master |
| 9. Release | Windows and Android builds, with install notes | Works on every family device |

Storage comes first and uses operations from the start, so step 8 adds a connection rather than changing the app.

### Tests worth naming

- **Chart input:** simulated mouse and touch events for every row of the chart table.
- **Python match:** the script's own settings, not the new defaults: 3.0% withdrawal rate, independent markets, 3-year phaseout, start 2025-12-01. Goal dates and percentiles compared for all four combinations of mode and 401k.
- **Zero volatility:** the simulation equals a hand calculation.
- **Purchase loss:** with one destination that never runs out, a down payment $D$ and payments $M$ at months $k$, the average loss after $T$ years is

$$D\,e^{\mu T} + \sum_{k=1}^{n} M\,e^{\mu\,(T - k/12)} \qquad (n \le 12T)$$

- **Goal modes:** an amount turned into income and back gives the same cents, for past and future price dates.
- **Timeline:** no layoff equals one endless job; a zero-length break changes nothing.
- **Periods:** every date belongs to exactly one period, including February, leap years and a start day of 31.
- **Roles:** a member's attempt to edit the goal is refused by the master.
- **Savings access:** everything sent to a device without access is recorded and searched; no balance, goal, or other person's income may appear.
- **Two masters:** an old master brought back after a takeover stops serving, and its unsent purchases are kept.
- **Latest edit:** an older edit that syncs later does not replace a newer one, even with a phone clock set an hour wrong.
- **Frozen plan:** changing any assumption leaves the original plan's curves identical.
- **Saving and market:** the two parts of the gap add up to the whole gap, to the cent.
- **Real pace:** balances generated with known deposits and returns give those deposits and returns back.
- **Order of arrival:** in one sync, the first app to connect ends with the purchases brought by the last one.
- **Late purchase:** one dated last week but synced today changes last week only.
- **Incomes:** two people each paying half the expenses equal one person paying all of them; when one stops, exactly half is drawn from savings.
- **Free purchase:** a $0 item changes nothing, on every path.
- **Sync:** the same operation delivered twice is applied once.

## 12. What was tested already

Prototypes run headless on Godot 4.8 on this PC (i7-13700F, 24 threads), 2026-12-24.

| Test | Result |
|---|---|
| 10,000 paths, 25 years, 3 destinations | 72 to 96 ms |
| Statistics after ticking a checkbox | 27 to 37 ms |
| 1,000-path preview | about 25 ms |
| 1,000-path preview on one thread | 75 ms, without statistics |
| Generating the random history | 2.0 s, once per plan |
| Encrypted WebSocket with the right certificate | Connects and delivers a message |
| Same with a wrong certificate | Refused |
| Renaming a file over an existing one | Works on Windows |

The chart prototype was then driven with simulated mouse and touch events. All 20 checks passed: wheel zoom, fixed point under the pointer, wheel-button drag, snapping, date-axis zoom, both zoom limits, two-finger zoom and its fixed middle, one-finger drag, tap, press-and-slide, grabbing a handle, counting different destinations, both value axes, and the So far view. You also confirmed that zoom and drag feel right with a real mouse. Not covered by those checks: double-tap, value-axis zoom, linked charts, and real fingers on a real phone.

Year the geometric mean reaches the Python script's goal, Godot against Python:

| Case | Godot | Python |
|---|---|---|
| Living off savings, all destinations | 18.7 | 18.8 |
| Living off savings, without 401k | never | never |
| Expenses covered, all destinations | 8.9 | 8.8 |
| Expenses covered, without 401k | 18.3 | 18.2 |
| Living off savings, all, shared market | 23.2 | 23.3 |
| Expenses covered, all, shared market | 9.7 | 9.8 |

Not tested: phones, finding the master on the network, connections over a real network, exported builds.

### What the new defaults show

A Python prototype of this design, not the app: 20,000 paths, starting from the December 2026 checkpoint, shared stock market, $70,000 a year in December 2025 prices, goal $2,300,000 in December 2025 prices. The 401k opens in mid-2040, from the script's age of 45. No taxes or severance. One income. If the 401k opened in January or December 2040 instead, the default case would be 17% or 23% instead of 20%.

| Work timeline | Goal reached, everything | Goal reached, without 401k | Runs out before the 401k opens |
|---|---|---|---|
| Layoff Dec 2027, no new job (default) | never | never | 20% |
| Layoff Dec 2028, no new job | never | never | 6% |
| One-year break, then 5 years saving as now | after 5.8 years | never | under 0.1% |
| One-year break, then 5 years saving half | after 9.0 years | never | 0.1% |
| No layoff | after 4.8 years | after 8.7 years | under 0.1% |

"Never" means the geometric mean does not reach the goal within 25 years. Years count from December 2026.

## 13. Risks

| Risk | Response |
|---|---|
| Phones may be much slower | Measured in step 3, before the forecast is built; lower the path count per device |
| Android rules for apps outside the store are tightening in 2027 | USB install, or the free limited account |
| Export templates for 4.8 are not installed (only 4.6.3 was found) | Install from the Godot editor before step 3 |
| The master PC fails | Any owner's device can restore the book; daily backups should also go to a second place |
| Flat returns and simple taxes look more certain than they are | Show ranges and label assumptions on the chart |
| People forget to sync, so apps show too much money left | Age shown on the burndown; reminder on the last day of the period |
| The router stops devices from finding each other | Type the master's address; tested on your Wi-Fi in step 3 |

## 14. Open questions

All questions so far are answered. One assumption to confirm before step 8:

| # | Question | Default until answered |
|---|---|---|
| Q1 | Can people with savings access see each other's salaries? | Yes, the forecast needs them |

## 15. State of the build

| Step | State |
|---|---|
| 1. Foundation | Done |
| 2. Burndown, bills and trips | Done |
| 3. Device check | The app runs on a phone; speed and sync over Wi-Fi still to be confirmed |
| 4. Simulator | Done |
| 5. Forecast | Done |
| 6. Plan editing | Done |
| 7. Purchase planner | Done |
| 8. Family mode | Done and tested with three copies on one PC; not yet between real devices |
| 9. Release | Windows and Android builds work |

Automated checks: 75 for calculation and storage, 52 that operate the real window, 37 for sync.

The app's figures come from its own random history, so they differ slightly from the prototype figures in sections 5, 7 and 12. For example it shows $61,000 behind plan instead of $59,000.

Designed but not built yet:

- PIN on the savings screens
- History of how the goal date moved at each checkpoint
- Charging a purchase to a running trip automatically (it can be chosen on the Allowance tab)

## 16. Revision 15: spending, and a purchase planner only for looking

| # | Decision | Source | Reason |
|---|---|---|---|
| D34 | The purchase planner only shows consequences; ideas can be saved, but nothing can be committed | You | It is there to make you think twice, not for accounting |
| D35 | Bills and trips are one list of planned expenses on the Plan tab | You | Both are irregular spending that can be planned |
| D36 | Real large payments are logged on their own Spending tab, apart from the allowance | You | They would ruin the week, but belong to the yearly spending |
| D37 | Only logged money counts as real; nothing is estimated for forgotten entries | You | The allowance is shared by several people |
| D38 | "Leave savings alone" is one checkbox on the forecast, not a second set of curves | You | Two sets at once are too much |
| D39 | Help texts appear on computers when the mouse rests on something | You | They can be switched off per device |

**Records.** A planned expense keeps the kind `bill`, now with the unit `once` and a category (`area`). A purchase has `charge`: `allowance`, `outside`, or `bill:<id>` with the due date it belongs to (`due`). A planned expense is paid when payments with its due date exist, so the plan itself never has to be moved. Trips of older books are converted when the book is opened; the master does it for a family.

**Year view** (`Budget.year_view`). Planned: the allowance plus every due date in the year. Real: logged everyday purchases plus logged payments. The current year is compared up to today. Everyday money is planned only from the period of the first logged purchase.

**Leave savings alone.** Works like the break setting "covered some other way", but only on copies of the plan, for this device, and for the forecast, the original plan and the purchase planner alike.

**Help texts** are all in `ui/parts/help.gd`.

**Sync.** Protocol version 4. Older apps are asked to update, because they do not know the new fields.

Checks: 88 for calculation and storage, 70 that operate the real window, 37 for sync.
