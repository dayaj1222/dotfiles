# Board plugin: notes for agents

What it does and the user-facing rules: `README.md`. This file is what you need to change it safely.

## Safety

- **The user's real tasks are live.** The running plugin reads and writes `~/.local/share/task`.
  Test only through the hook below, never by adding or deleting real tasks.
- Files here are hot-reloaded on save, from this directory (`~/.local/share/noctalia/plugins` is a
  symlink to it). Edit a copy, test it, then copy the finished files over.
- `plugin.toml` changes need `noctalia msg config-reload`.
- Don't fake key presses (`wtype`), and open the panel sparingly: it takes keyboard focus, so whatever
  the user is typing lands in it.
- This repo is public. No task contents, keys or passwords in commits.

## How it fits together

    panel.luau  --state "command"-->  service.luau  --argv-->  task
    panel.luau, widget.luau  <--state "snapshot", "error"--  service.luau  <--JSON export--  task

- `service.luau`: the only code that runs `task`. Commands are queued, run one at a time, and each is
  followed by a fresh export. `plan()` turns a command into argument lists when it runs, not when it
  is queued, so quick repeated clicks see the latest state. Also sends the reminders.
- `lib/model.luau`: pure. `build()` turns the export into the snapshot; also dates, `parseAdd`,
  `parseList`, sorting, notes and which reminder is due. Rules and constants belong here.
- `lib/commands.luau`: pure. Builds argument lists. User text always follows `--`.
- `panel.luau`: display only. Rows are keyed by `section-uuid` because a planned weekly goal or
  deadline is shown in two sections; commands carry `section` for the same reason.
- State on disk: `~/.local/state/noctalia/plugins/data/daya/board/state.json`
  (`since`, `seen` days, `promoted`, `warned`, `fired`). The `daily-reset` file is from version 1, unused.

## Data in TaskWarrior

| Kind | Stored as |
|---|---|
| One-off goal | `scheduled` = planned day, no `due` |
| Deadline | `due`, plus `scheduled` once planned. `due` is never changed by moving it |
| Weekly / monthly goal | tag `week` / `month`, `due` = end of that week / month; weekly may have `scheduled` |
| Habit | tag `habit` + `recur`; one instance per day |

Custom fields: `goal_target`, `goal_done`, `goal_slips` (carry-overs from earlier moves),
`goal_outcome` on deleted habit days (`missed`, `away`, `skipped`). They are declared in
`~/.config/task/taskrc` (not in this repo) and also passed on every call, so the plugin works without it.

## Traps

- A bare `due:friday` is stored as 00:00 on Friday. `deadlineOf()` reads that as the end of Friday.
  `task` itself will call it overdue during Friday.
- Exports are in UTC. In Luau `os.time(table)` reads the table as UTC, while `os.date("*t")` is local.
  Use the day helpers in `model.luau`; days are integers and start at 04:00.
- `modify goal_x:1` without the field being declared becomes part of the task's name.
- Deleting a recurring template leaves its open copies: delete both (`habitCopies()`).
- Tasks added within one second share `entry`; the task `id` breaks the tie to keep their order.
- `rc.gc=0 rc.recurrence=0` makes a `task` call read-only. Without it even `export` creates habit copies.
- `noctalia.notify` cannot stay on screen, hence `notify-send -t 0` through `runStream`, which takes a
  shell string: quote everything (`commands.notify`).
- `require` paths need `.luau` here, but the standalone `luau` rejects that; `tests/run.sh` handles it.
- A label's `width` is ignored in a row. Wrap it in a `ui.column` with `width` and `minWidth`.

## Testing

`luau` and `luau-compile` are not installed: use Arch's `luau` package or a release from
https://github.com/luau-lang/luau/releases.

    noctalia plugins lint .                      # manifest and settings
    luau-compile --null panel.luau               # syntax, for each entry file
    LUAU=/path/to/luau tests/run.sh              # pure logic, in two time zones, about a second
    tests/live.py                                # installed copy, end to end, about 15 seconds

`live.py` uses the test hook: when `test-taskrc` exists in the data directory above, the service uses it
instead of the real config. If a run is killed, remove that file and touch `service.luau`, otherwise the
panel keeps showing test goals.

Log: `~/.cache/noctalia/noctalia.log`. Script errors also show as notifications.
To see the panel: `noctalia msg panel-open daya/board:tasks [today|tomorrow|week|month|help]`, `grim`,
then `panel-close`.

When behaviour changes, update `README.md` and the help page in `panel.luau` (`helpView`) as well.

## Decisions already made with the user

- Built on TaskWarrior and Noctalia; no web app, no separate program.
- No scores, streaks, stats page or drag-to-reorder for now. Missing a day is never punished.
- Unfinished goals carry over by themselves. Habits start fresh each day instead of piling up.
- At most three daily reminders, plus one per deadline. They stay until closed.
- New monthly goals count for next month in the last 5 days. On Sunday, new weekly goals are for the
  coming week.

Noctalia plugin docs: https://docs.noctalia.dev (Plugins > Development). The plugin needs API 63.

## When the user asks for goals or steps

Write each as `Topic - task` (`ML - Transformers: read the paper`); the panel groups by what is before the
first dash. Reply with one task per line and no headings or notes inside the list, so it can be copied into the
panel. A trailing ` /10` sets a number target. Chunks should fit in one sitting; 7 to 10 a week, broken
down from the monthly goals one week at a time.
