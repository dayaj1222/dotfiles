# Handoff: Hard-block focus sessions in alarm-pomodoro

## Context

User wants Noctalia's `daya/alarm-pomodoro` plugin to enforce a distraction-free study session:
- during a pomodoro FOCUS phase, blocklisted apps must not be openable at all
- any instance that opens is hard-closed immediately (no escape)
- driven primarily by pomodoro start/stop; fixed daily study blocks are a "try later" item

## Environment (verified)

| Item | Value |
|---|---|
| Shell | Noctalia v5.4.1, plugin API 26 |
| Compositor | Hyprland 0.57.1, Lua config at `~/.config/hypr/hyprland/*.lua` |
| Plugin dir | `~/.local/share/noctalia/plugins/alarm-pomodoro/` (symlinked `~/.config/noctalia` -> `~/.dotfiles/config/noctalia`) |
| Data dir | `noctalia.pluginDataDir()` -> state at `<data>/state.json` (store.luau) |
| Only distractor | zen browser (games exist but user said not distracting) |
| Shell pid | `noctalia` (pgrep) running |
| Hyprland socket | `/run/user/1000/hypr/<signature>/.socket.sock` |

## Plugin API surface (verified from `noctalia` binary strings + sound.luau)

- `noctalia.runAsync(argv, function(res))` — res has exitCode/stdout/stderr (used by lib/sound.luau:51)
- `noctalia.state.set(key, value)` / `noctalia.state.get(key)` — cross-entry shared state (`ap.snapshot`, `ap.command`, `ap.history`, `ap.missed`)
- `noctalia.state.watch("ap.command", handleCommand)` — command bus
- `noctalia.nowMs()`, `noctalia.notify(title, body)`, `noctalia.notifyError`, `noctalia.log`
- `noctalia.togglePanel(id)`, `noctalia.setUpdateInterval(ms)`
- `noctalia.readFile/writeFile/renameFile/copyToClipboard`, `noctalia.pluginDataDir()`, `noctalia.pluginDir()`
- `noctalia.tr`, `noctalia.getSetting`, `noctalia.getConfig`

Hyprland Lua (via `hyprctl repl` / `hyprctl eval`, `hl.` global):
- `hl.window_rule({name, match={class=...}, ...})` — works at runtime, verified
- `hl.on(event, cb)`, `hl.get_windows()`, `hl.get_active_window()`, `hl.dispatch(...)`, `hl.dsp.exec_cmd(...)`
- `hyprctl -j clients` gives JSON with class/initialClass/title/floating/mapped/workspace/address

Key blocker insight: no clean `hl.close_window()` found in `hl` table. Pragmatic hard-close = `noctalia.runAsync({"killall", "zen-browser"}, cb)` or `pkill -f zen` on phase start + poll loop. `hl.window_rule` can suppress focus/float as a secondary measure.

## Existing plugin structure (all verified by reading)

```
plugin.toml          manifest: [[service]] scheduler, [[widget]] clock, [[panel]] quick/main, [[launcher_provider]]
src/service.luau     headless scheduler; owns state, persistence, tick loop; command router
lib/pomodoro.luau    pure phase machine (idle/focus/short/long)
lib/store.luau       persistence, defaults, migrate, prune
lib/sound.luau       proves runAsync exists; plays notify sound or external player
lib/util.luau        helpers (parseHM, newId, deepCopy, fmt...)
lib/clock.luau       dateKey, time12, format helpers
src/panel_quick.luau small attached panel; sends commands via ap.command
src/panel_main.luau  big settings panel
```

service.luau command actions: `timer.start`, `timer.pause`, `timer.resume`, `timer.skip`, `timer.stop`, `timer.extend`, `timer.startFocus`, `alarm.*`, `settings.update`, `panel.quick/main`, `all.stop`, `data.export/import`.

Snapshot published to `ap.snapshot` includes timer phase/remaining/running, next alarm, ringing, missed count, settings pomodoro+alerts, alarms list.

## Decisions (from user Q&A)

1. **Block list**: zen browser only (default), extensible via settings.
2. **Strictness**: hard close, no escape. Window closed the instant it opens; launches refused.
3. **Driver**: pomodoro start/stop (primary). Fixed daily study blocks noted as "try later."
4. **Scope**: block only during FOCUS phase; disengage on break/idle/stop.

## Implementation plan

### Step 1 — Add blocked-apps setting to plugin.toml
Add a `blockedApps` setting (comma-separated text, default `"zen"`) read by the service via `settings.update`, and surface it in `panel_main.luau` (and maybe quick panel as a toggle/status).

### Step 2 — Create `lib/blocker.luau`
Module with:
- `Blocker.new(settings)` — holds denylist + active state
- `Blocker:engage()` — called when focus starts:
  - read denylist
  - `noctalia.runAsync({"killall", "<app>"}, cb)` for each denylist app with matching running window (detect via `hyprctl -j clients` parsed in Lua, or just killall blindly)
  - install runtime `hl.window_rule` per app to refuse focus/float as backstop
  - start a poll (reuse service tick or `noctalia.idle.watch`) that re-runs killall every tick while active
- `Blocker:disengage()` — called on focus stop/break/clear; remove rules, stop polling
- `Blocker:isActive()`

Because Luau entries share the service VM, the blocker can live as a `require` inside service.luau and run on the tick loop (already runs every 250ms when busy).

### Step 3 — Hook into service.luau
In `handleTimer` / tick:
- `timer.start` / `timer.startFocus` → `blocker:engage()`, mark dirty, publish snapshot field `focusBlocked = true`
- `timer.stop`, `timer.skip`, phase advance out of focus → `blocker:disengage()`, `focusBlocked = false`
- Add `focusBlocked` and `blockedApps` to `buildSnapshot()` so panels can show it.

### Step 4 — UI
- Quick panel: show a "FOCUS LOCKED" indicator + denylist chips when blocking is active; maybe a one-tap "emergency stop" that also ends the timer (user said no escape, but an emergency override that logs a broken session was a considered option — not selected).
- Main panel: setting editor for blockedApps.

### Step 5 (later) — Fixed daily study blocks
Separate from pomodoro: alarms/schedule that engage the blocker during 09:00-11:00 etc. even without a timer. Not part of this build unless user asks.

## Risks / caveats

- `plugin_api = 26` — some newer UI APIs (tooltips, etc.) are unavailable; plugin already avoids them.
- No `panel.isOpen()` — panels track lifetime via onOpen/onClose locally.
- No clean close-window API in `hl` — `killall`/`pkill` via runAsync is the pragmatic hard close. It kills ALL windows of that class, which is acceptable for a single-browser setup.
- `hl.window_rule` added at runtime — verify removal/overwrite behavior; if no remove, track rule names and reuse/overwrite.
- State persistence: blocker active state should NOT survive a shell restart as "engaged" — restore to disengaged on startup (pomodoro.restore already handles interrupted phases).
- Tests: pure logic in `lib/` can be tested outside shell (per util.luau header).

## How to resume

1. Read `~/.local/share/noctalia/plugins/alarm-pomodoro/src/service.luau` (command router + tick).
2. Add `blocker.luau`, require it in service.luau.
3. Wire engage/disengage to `timer.start`/`timer.stop`/phase transitions.
4. Add `blockedApps` setting to `plugin.toml` + `settings.update` handling.
5. Add UI indicator to `panel_quick.luau` + setting row to `panel_main.luau`.
6. `noctalia msg plugin daya/alarm-pomodoro:scheduler all ...` to test dispatch; check `noctalia.log` via shell log.

## Commands used to explore (for reference)

```
noctalia msg plugin daya/alarm-pomodoro:scheduler all status
hyprctl -j clients
hyprctl repl '<lua>'      # hl.window_rule, hl.on, hl.get_windows work
hyprctl eval '<lua>'
noctalia runAsync         # verified in lib/sound.luau
```
