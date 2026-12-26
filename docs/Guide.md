# Using Mint

## Your balance

Your balance is the amount you entered on first launch, plus everything paid or received since.

When Mint and your bank disagree, click **Adjust…** next to your balance on the Overview (or choose **File → Adjust Balance…**, ⇧⌘B, or **Adjust…** in Settings) and enter what your bank shows for any day up to today. The balance then counts from that amount and day:

- Entries paid on or before that day are treated as part of the amount.
- Entries paid later, and scheduled ones, still change the balance.
- Earlier entries still count in Statistics.
- Choosing an earlier day replaces balances set on or after it. Mint warns you first, and ⌘Z undoes it.

Adjustments show in Transactions as **Manual adjustment**, and don't count as income or spending.

## Free to spend

The Overview leads with what you can spend now without your balance dropping below your low-balance limit before money next comes in. It allows for every bill until then, and for everyday spending. Money that's late doesn't count until you mark it received.

**Everyday spending** is what you don't add ahead of time, like groceries and gas. Mint works out a usual week from your last 8, leaving out the highest and the lowest so one big purchase doesn't skew it, and takes it off the forecast day by day. It starts once you've added purchases for three weeks, and you can turn it off in Settings.

## Entries

| Kind       | Effect on balance |
|------------|-------------------|
| Spend      | Takes money out   |
| Income     | Adds money        |
| Investment | Takes money out, into your investments |
| Subsidy    | Adds money, tracked apart from income |

Each entry has a status, shown at the right of its row:

| Mark | Status | Meaning |
|------|--------|---------|
| Red label | **Unpaid** | No money has moved yet. Give it a due date to see it in Coming up, marked **Due soon** the week before and **Overdue** after. |
| Amber clock | **Scheduled** | Counts as paid on its date. Marked **Late** if that's after the due date. |
| Green check | **Paid** | The money has moved. |

Income and subsidies say *received* instead of *paid*; investments say *invested*.

New spending starts as paid today, so a purchase you've already made counts right away. For a bill you still have to pay, add its due date and it becomes unpaid. The other kinds start unpaid.

Start typing a name you've used before and Mint suggests it. Pick it with ↓ and Return, and its usual category fills in too.

Click an entry to edit it, click its status mark to change the status and dates, or right-click for **Mark as Paid Today**, **Duplicate** and **Delete**. ⌘Z undoes your latest changes, deletions included, and ⇧⌘Z redoes them.

Dates stay the same when you travel: a bill due on the 1st is due on the 1st in every time zone.

**Repeating entries** (rent, paychecks, subscriptions) can repeat weekly, every 2 weeks, monthly, every 3 months or yearly, up to a year ahead. Editing or deleting one asks whether to change just that one or the ones after it too. Repeats already paid or due are left alone.

## Screens

- **Overview:** what's free to spend, your balance (with **Adjust…** to match your bank), where it'll be in four weeks, and a chart from a month ago to three months out, dotted where it's projected and red below your low-balance limit. The ring marks its lowest point ahead. Hover over the chart to see the balance on any day, compared with today's. Below: **Overdue** entries, **Coming up** in the next four weeks with your balance after each, and **This month**.
- **Transactions:** everything in one list: overdue, coming up, undated, then past months. Filter by kind at the top; adjustments show under **All**.
- **Statistics:** totals by kind, net, and spending by category for any month or year, or all time, plus money in and out for the last 12 months. **‹** and **›** go to earlier and later months or years, and clicking a month in the chart shows it.
- **Repeats:** rent, paychecks, subscriptions and everything else that repeats, once each with when it's next, and what your fixed costs come to in a month. Click one to change or delete it from the next one on. Earlier ones stay as they are.

Search (⌘F) finds entries by name, category or notes. Press Return to move into the results.

## Keyboard

Everything works from the keyboard. **Help → Keyboard Shortcuts** (⌘?) lists every shortcut. The main ones:

| Keys | Action |
|------|--------|
| ⌘N | New entry (a new repeat, in Repeats) |
| ⌘1–⌘4, ⇧⌘] / ⇧⌘[ | Switch screens |
| ↑ ↓, ⌘↑ ⌘↓ | Move between entries, or jump to the first and last |
| Return | Edit the selected entry |
| Space | Change its status |
| ⇧⌘C | Mark it paid |
| ⌘D, Delete | Duplicate, delete |
| ← → | Switch the Transactions filter, or between Month, Year and All Time in Statistics |
| ⌘[ ⌘] | Go to the previous or next month or year in Statistics |
| ⌘1–⌘4 (in the editor) | Pick the kind |

## Reminders

Mint sends a notification before anything unpaid is due (a day ahead unless you change it), and the day after if it's still unpaid. Click one to open the entry, or use its **Mark Paid** button. It also warns you once before your balance is expected to drop below your limit ($0 by default). Notifications arrive even when Mint isn't open; macOS asks for permission the first time.

## Backups

Mint keeps its own copy of everything for each of the last 14 days you used it. To keep one somewhere safer, like another disk or iCloud Drive, choose **File → Back Up…** (⇧⌘S).

To go back to a copy, choose **File → Restore from Backup…** (⇧⌘O). It opens on Mint's own copies; go to another folder for one you saved. Restoring replaces everything in Mint, settings included, and keeps a copy of what was there before.

**File → Export CSV…** (⇧⌘E) saves every entry and balance for Numbers or Excel. Money out is negative. Mint can't restore from it.

If Mint ever can't open its data, it says so and offers its latest copy. It keeps the files it couldn't open.

## Settings

Settings (⌘,) shows your balance with **Adjust…**, and under **History** your starting balance and every adjustment, so you can delete a mistake. It also turns everyday spending in the forecast and each kind of reminder on or off, sets the low-balance limit and when reminders arrive: how many days ahead, and at what time. **Reset…** erases everything, including Mint's own copies, and can't be undone. Backups you saved yourself stay.
