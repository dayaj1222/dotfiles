# Board

Daily and weekly goals in a small panel, stored in TaskWarrior.

- `SUPER+G` opens it. Type and press Enter to add; Escape closes.
- `F1`, the `?` button, or typing `?` and Enter shows all of this inside the panel.
- Prefixes: `t ` tomorrow, `w ` this week, `m ` this month, `d ` daily habit. Suffixes: `/20` target, `!` starred.
- Deadlines: `OS assignment @fri 17:00` (also `@30/12`, `@30dec`, `@tomorrow`), or
  `task add "OS assignment" due:friday`. Without a time it is due at the **end** of that day.
  They get their own section on the Week tab; the arrow plans a day to work on one without touching the deadline.
- Each tab shows only its own goals, with the number still open. Yesterday's open habits are on Today;
  deadlines and Later are on Week. A deadline due today or tomorrow is also on that day's tab.
- `Ctrl+Tab` switches Today / Tomorrow / Week / Month. From 21:00 it starts on Tomorrow.
- Weekly goals are targets. The arrow next to one puts it on tomorrow; it stays in the weekly list and
  carries over day by day until it is done.
- Copy a list of steps, open the panel, choose Week or Month: it offers to add every line at once.
- `ML - Read the paper`: whatever is before the first dash (with a space beside it) is the topic. Week and
  Month show goals under their topic; click a topic to fold it. Today and Tomorrow keep a topic together,
  after urgent, slipping and starred goals.
- Otherwise goals keep the order they were added in; starred ones move to the top. Ticked
  ones go to a Completed section at the bottom of their tab, where they can be unticked.
- Month > week > day: `m ` goals are 2 to 4 outcomes and never go on a day. Break them into weekly
  goals one week at a time. With a target they show the weekly pace needed. In the last 5 days of a
  month new ones are for the next month; on Sunday new weekly goals are for the coming week, and the
  evening reminder becomes "Plan next week".
- From a script: `noctalia msg plugin daya/board:service all add "t Call the bank"`
  or `... all add-week "one goal per line"` (or `add-month`)

Rules (constants at the top of `lib/model.luau`):
- The day changes at 4:00. Yesterday's open habits stay tickable for one more day, then count as missed.
- Days this machine was never on are not counted.
- Reminders stay on screen until closed; a new daily one replaces the last.
- One extra warning 3 hours before a deadline.
- `scheduled` = the day you plan to do it, `due` = a real deadline (or the end of a weekly goal's week).
- 3+ misses in 7 days (or 3+ carry-overs) pushes a goal to the top, three at most.
  After 7 days up there the panel offers to shrink or drop it.

Files: `service.luau` is the only part that runs `task` and sends reminders; `panel.luau` and
`widget.luau` show its snapshot. Changing the code: see `AGENTS.md`.
