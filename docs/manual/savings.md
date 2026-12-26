# Savings

This page is for people who may see savings. Everything here is on the **Plan** tab.

![The Plan tab](images/plan.png)

## Set up in five steps

1. Check the [saving destinations](#saving-destinations) and rename them to match your accounts.
2. [Report the balance](#balances) of each one.
3. Enter what you save from your [job](#jobs-and-breaks).
4. Enter your [yearly expenses](#yearly-expenses).
5. Set the [goal](#goal).

Then open the [Forecast](forecast.md) tab. When you are happy with the plan, [save it](#original-plan) to compare yourself with it later.

## Balances

Each account has two separate buttons. They do not have to be used together.

### Add money

Use it when you put money into an account.

1. Press **Add money** next to the account.
2. Enter the amount and the date.
3. If you took money out instead, tick **I took this money out**.
4. Press **Save**.

![Adding money](images/add_money.png)

**The box "Planned paycheck deposits also arrive by themselves"** matters:

- **Leave it empty** if you log every deposit to this account yourself. From then on only logged money counts as saved.
- **Tick it** if deposits also arrive automatically, as in most 401k accounts. What you log then counts as extra.

If you never log deposits for an account, the app assumes that the planned ones were made.

### Report a balance

Use it whenever you look up an account.

1. Press **Report balance** next to the account.
2. Enter what the account shows now, and press **Save**.

![Reporting a balance](images/report_balance.png)

You do not have to report all accounts on the same day.

### Why both?

The balance alone does not say why it grew. With the deposits, the app can tell what you saved from what the market did.

The amount shown is the last reported balance plus the money added since. The latest entries are listed below the total. Press one to correct or delete it.

## Saving destinations

A destination is a place where you save: a savings account, a brokerage account, a 401k.

Press one to change it, or press **Add destination**.

| Field | Meaning |
|---|---|
| Moves with | Destinations with **Stocks** rise and fall together. **Cash and savings rates** hardly move |
| Average return per year | What you expect on average. This is an assumption, not a promise |
| Volatility per year | How much it swings. About 15% is common for stocks |
| Can be spent | Any time, from a date, or from an age. A 401k usually opens at 59.5 |
| Spending order | Which account is emptied first when you live off savings |
| Tax when taking money out | A flat rate. Leave it at 0 to ignore taxes |

To open an account at an age, choose its owner under **Belongs to**, and enter that person's birth month under **Work > People**.

**Allocation** splits what you save per paycheck between the accounts. Move a slider, and the others adjust so that the total stays the same. Tick **Lock** to keep one of them fixed.

![Allocation](images/allocation.png)

## Jobs and breaks

The forecast needs to know when money comes in. Time without a job is a break.

Press the job under **Work** to change it.

- **Ends:** the date of a layoff or retirement. Leave it empty if the job never ends.
- **I enter the contributions:** enter what goes into each account per paycheck, per month and as a yearly bonus. The app assumes that this job also pays your living expenses. If it pays only part of them, untick the box and enter how much.
- **Worked out from the salary:** enter the salary, taxes and share for retirement. The app subtracts the expenses and saves the rest. If the salary is not enough, the difference comes from savings.

**A break and then a new job:** let the first job end, press **Add job**, and give the new one a later start.

**Two incomes:** add the second person under **People**, then add their job. Make sure that your own contributions do not already include theirs.

**During breaks** sets what happens when nobody works: expenses come from savings, or are covered some other way.

## Yearly expenses

This is what you live on. While a job pays the expenses, nothing is taken from your savings. **When no job does, this amount is taken from them every month, and it rises with inflation.**

The card shows three numbers:

| Line | Example | Meaning |
|---|---|---|
| Used in the forecast | $63,000 | The total you entered |
| Allowance and planned expenses | $59,939 | What the app knows in detail: the weekly allowance for a whole year, and the planned expenses that come back |
| Not itemized yet | $3,061 | The difference |

The second line is only information. You can leave it like that.

Once you have entered all your planned expenses, you can press **Edit** and let the forecast use **Allowance and planned expenses** instead of one total. Do not switch earlier, or the forecast will look too good.

What you really spent is on the [Spending](spending.md) tab. After a full year, compare it with this amount and correct it.

## Goal

The goal is the amount you want to have. It is the green line on the forecast, and it rises with inflation.

Press **Edit goal** and choose what you know:

- **the amount I need**, for example $1,800,000
- **the yearly income I want**. The app works out the amount with the safe withdrawal rate:

$$\text{amount} = \frac{\text{yearly income}}{\text{withdrawal rate}}$$

**In prices of** says which year's money you mean. An amount in December 2025 prices is raised by inflation from then on.

![Editing the goal](images/goal.png)

### Goal and expenses are two different numbers

- **Yearly expenses** are taken out of your savings when no job pays them.
- **The goal** takes nothing out. It is only a target to compare with.

They should fit together. With expenses of $63,000 and a withdrawal rate of 3.5%, the matching goal is $1,800,000:

$$\frac{\$63{,}000}{0.035} = \$1{,}800{,}000$$

## Original plan

A saved plan is a frozen copy. Later changes affect only the forecast, so you can see how reality compares with what you once planned.

Press **Make today's plan the new one** to save the current state. Older plans are kept. The newest one is used.

## Assumptions

Inflation and the number of years shown are at the bottom of the Plan tab, under **Assumptions**.
