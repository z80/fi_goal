# Forecast

This page is for people who may see savings. Set up your [savings](savings.md) first.

The app plays through 10,000 possible futures (2,000 on a phone), with good and bad years on the markets in random order. The chart summarizes them.

![The forecast](images/forecast.png)

**This is not a prediction.** The result depends on what you entered: returns, expenses, how long you work. Use it to compare choices.

## The lines

| Line | Meaning |
|---|---|
| White with dots (black in the light theme) | Your real balances |
| Orange | The forecast from your latest balance |
| Orange area | Its range: 90 of 100 futures end up inside |
| Blue, dashed | The original plan |
| Green, dashed | The goal, rising with inflation |
| Dashed, upright | Dates you can drag, such as the end of a job |

The ring marks where the forecast reaches the goal.

## The three boxes at the top

- **Goal reached:** the date when the middle line crosses the goal. Below it is the date of the original plan. If the goal has a target date, you see the chance of reaching it by then.
- **Ahead of plan** or **Behind plan:** the difference to the original plan today. "Saving" is what you put in more or less than planned. "Market" is the rest.
- **Runs out before locked accounts open:** how often the money is gone before, for example, the 401k opens. Shown on computers only. With **Leave savings alone** nothing is taken out, so nothing runs out.

## Try things out

**Change a date.** Drag the line **Current job ends** to the left or right. The forecast follows. When you let go, the new date is saved. Press **Undo** to go back.

**Leave accounts out.** Untick an account under **Count in the total**. This answers questions such as "How am I doing without the 401k?" It changes only what is counted, not the plan. The goal stays the same.

**Leave savings alone.** After your job ends, the forecast takes your living expenses out of your savings. Tick **Leave savings alone** to see how they would grow if nothing were taken out, as if someone else paid your expenses. Untick it to go back. Your plan is not changed.

![Savings left alone](images/forecast_alone.png)

Saving still stops when the job ends. The original plan and the Purchase tab follow the switch, so that everything stays comparable.

**Compare with the original plan.** Tick **its range** below **Original plan**, then press **So far**.

![Real balances inside the range of the plan](images/forecast_so_far.png)

At each of your balances you can read how you are doing, for example "better than 38% of plan outcomes". Everything inside the blue area is normal.

**Change the assumption** under **Forecast assumes**:

| Choice | Meaning |
|---|---|
| As planned | The deposits and returns you entered |
| My real pace | The deposits you really made. Your real returns count only a little, because one or two years are mostly luck |
| The past repeats | Your real deposits and returns, repeated exactly. Not a prediction |

On a phone, the accounts are below the chart, and the other choices open with **Curves**.

![The forecast on a phone](images/phone_forecast.png)

## Moving around in the chart

| | Mouse | Phone |
|---|---|---|
| Read values | Move over the chart | Press and hold, then slide |
| Keep the values on screen | Click | Tap |
| Zoom | Wheel | Two fingers |
| Move | Drag with the wheel pressed | One finger |
| Show everything | Double-click | Double-tap |

With the wheel over the years at the bottom you zoom only in time. Over the amounts on the left you zoom only the amounts.

**Log scale** draws every doubling equally high. Steady growth is then a straight line. Untick it to see plain dollars.

## Why does it say "Not by 2051"?

The middle line does not reach the goal within the years shown. That does not mean it is impossible. Move the mouse to the right end of the chart to read the chance of being at the goal.

What usually helps:

- **Working longer.** Even one or two years can change the result a lot. Try it by dragging the end of the job.
- **Spending less.** It helps twice: less is taken out, and you need a smaller goal.
- **Saving more now.**

The middle line is the geometric mean. It drops sharply when the money runs out in some futures, so it is on the cautious side. Tick **Median instead of geometric mean** to see the value that half of all futures exceed.

## What is not included

- Taxes are only the flat rate you enter per account.
- Contributions stay the same in dollars over the years.
- Pensions and social security are not known to the app. Add them under **Plan > Work > During breaks** as other yearly income, with the date they start.
