--!nonstrict
-- Unit tests for lib/model and lib/commands. Run through run.sh.

local model = require("../lib/model.luau")
local commands = require("../lib/commands.luau")

-- ── Harness ──────────────────────────────────────────────────────────────

local passed, failed = 0, 0

local function show(v, depth)
  depth = depth or 0
  if type(v) == "string" then return string.format("%q", v) end
  if type(v) ~= "table" then return tostring(v) end
  if depth > 3 then return "{…}" end
  local keys = {}
  for k in pairs(v) do table.insert(keys, k) end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local parts = {}
  for _, k in ipairs(keys) do table.insert(parts, `{k}={show(v[k], depth + 1)}`) end
  return "{" .. table.concat(parts, ", ") .. "}"
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do
    if not same(v, b[k]) then return false end
  end
  for k in pairs(b) do
    if a[k] == nil then return false end
  end
  return true
end

local current = "?"

local function eq(actual, expected, what)
  if same(actual, expected) then
    passed += 1
  else
    failed += 1
    print(`FAIL [{current}] {what}\n  expected: {show(expected)}\n  actual:   {show(actual)}`)
  end
end

local function test(name, fn)
  current = name
  local ok, err = pcall(fn)
  if not ok then
    failed += 1
    print(`FAIL [{name}] raised: {err}`)
  end
end

-- ── Helpers ──────────────────────────────────────────────────────────────

-- Epoch of a local wall-clock time. os.time(table) reads the table as UTC, so
-- correct by the zone offset (twice, in case the first guess crosses DST).
local function at(y, m, d, h, mi, s)
  local wall = os.time({ year = y, month = m, day = d, hour = h or 12, min = mi or 0, sec = s or 0 })
  local epoch = wall
  for _ = 1, 2 do
    local offset = os.time(os.date("*t", epoch)) - epoch
    epoch = wall - offset
  end
  return epoch
end

local function stamp(epoch)
  return os.date("!%Y%m%dT%H%M%SZ", epoch)
end

local D = model.dayFromCivil
local TODAY = D(2026, 12, 23) -- a Wednesday
local NOW = at(2026, 12, 23, 12, 0)

-- Stamp at a local time on the day `offset` days from TODAY.
local function on(offset, h, mi, s)
  local y, m, d = model.civilFromDay(TODAY + offset)
  return stamp(at(y, m, d, h or 23, mi or 59, s or (if h then 0 else 59)))
end

local CFG = { dayStart = 4, eveningMinute = 1140, times = { morning = 540, evening = 1140, night = 1320 } }

local function newStore(since, seen, promoted)
  return { since = since or TODAY - 30, seen = seen or {}, promoted = promoted or {} }
end

local function task(uuid, fields)
  local t = { uuid = uuid, description = uuid, status = "pending", entry = "20261201T000000Z" }
  for k, v in pairs(fields or {}) do t[k] = v end
  return t
end

local function habit(uuid, parent, offset, fields)
  local t = task(uuid, { parent = parent, tags = { "habit" }, due = on(offset), recur = "daily" })
  for k, v in pairs(fields or {}) do t[k] = v end
  return t
end

local function ids(rows)
  local out = {}
  for _, row in ipairs(rows) do table.insert(out, row.uuid) end
  return out
end

local function find(rows, uuid)
  for _, row in ipairs(rows) do
    if row.uuid == uuid then return row end
  end
  return nil
end

local function build(tasks, store, now)
  return model.build(tasks, now or NOW, CFG, store or newStore())
end

-- ── Dates ────────────────────────────────────────────────────────────────

test("civil round trip 1970..2100", function()
  local lengths = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
  local day, bad = 0, nil
  for y = 1970, 2100 do
    local leap = y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
    for m = 1, 12 do
      for d = 1, lengths[m] + (if m == 2 and leap then 1 else 0) do
        local ry, rm, rd = model.civilFromDay(day)
        if not bad and (D(y, m, d) ~= day or ry ~= y or rm ~= m or rd ~= d) then
          bad = `{y}-{m}-{d} day {day}`
        end
        day += 1
      end
    end
  end
  eq(bad, nil, "first mismatching date")
  eq(D(1970, 1, 1), 0, "epoch")
  eq(D(2000, 3, 1) - D(2000, 2, 28), 2, "2000 is leap")
  eq(D(2100, 3, 1) - D(2100, 2, 28), 1, "2100 is not leap")
  eq({ model.civilFromDay(D(2024, 2, 29)) }, { 2024, 2, 29 }, "leap day")
end)

test("weekday and weekEnd", function()
  eq(model.weekday(D(1970, 1, 1)), 4, "1970-01-01 is Thursday")
  eq(model.weekday(D(2026, 12, 21)), 1, "Monday")
  eq(model.weekday(D(2026, 12, 27)), 7, "Sunday")
  for d = 21, 27 do
    eq(model.weekEnd(D(2026, 12, d)), D(2026, 12, 27), `weekEnd of 2026-12-{d}`)
  end
  eq(model.weekEnd(D(2026, 12, 28)), D(2027, 1, 3), "across new year")
end)

test("logicalDay with dayStart 4", function()
  local function day(h, mi) return (model.logicalDay(at(2026, 12, 23, h, mi), 4)) end
  eq(day(0, 30), TODAY - 1, "00:30")
  eq(day(3, 59), TODAY - 1, "03:59")
  eq(day(4, 0), TODAY, "04:00")
  eq(day(23, 59), TODAY, "23:59")
  eq(select(2, model.logicalDay(at(2026, 12, 23, 0, 30), 4)), 30, "minute since midnight")
  eq((model.logicalDay(at(2026, 7, 1, 3, 59), 4)), D(2026, 6, 30), "summer 03:59")
end)

test("parseStamp and parseTime", function()
  eq(model.parseStamp("19700102T000001Z"), 86401, "stamp")
  eq(model.parseStamp("nope"), nil, "bad stamp")
  eq(model.parseStamp(nil), nil, "nil stamp")
  eq(model.parseTime("9:30"), 570, "9:30")
  eq(model.parseTime("21:00"), 1260, "21:00")
  eq(model.parseTime("24:00"), nil, "24:00")
  eq(model.parseTime(""), nil, "empty")
end)

-- ── Quick add ────────────────────────────────────────────────────────────

test("parseAdd prefixes", function()
  for prefix, scope in pairs({ w = "week", t = "tomorrow", d = "habit" }) do
    eq(model.parseAdd(prefix .. " read", "today"), { scope = scope, text = "read", priority = false }, prefix)
  end
  eq(model.parseAdd("read", "today"), { scope = "today", text = "read", priority = false }, "given scope")
  eq(model.parseAdd("read", "week"), { scope = "week", text = "read", priority = false }, "given scope week")
  eq(model.parseAdd("walk the dog", "today").text, "walk the dog", "word starting with w")
end)

test("parseAdd suffixes", function()
  local want = { scope = "today", text = "solve", target = 20, priority = true }
  eq(model.parseAdd("solve /20 !", "today"), want, "/20 !")
  eq(model.parseAdd("solve ! /20", "today"), want, "! /20")
  eq(model.parseAdd("solve /20", "today"), { scope = "today", text = "solve", target = 20, priority = false }, "/20")
  eq(model.parseAdd("solve !", "today"), { scope = "today", text = "solve", priority = true }, "!")
  eq(model.parseAdd("solve /0", "today"), { scope = "today", text = "solve /0", priority = false }, "/0")
  eq(model.parseAdd("  w   solve   /3  ", "today"),
    { scope = "week", text = "solve", target = 3, priority = false }, "extra spaces")
end)

test("parseAdd empty and ordinary text", function()
  eq(model.parseAdd("", "today"), nil, "empty")
  eq(model.parseAdd("   \t ", "today"), nil, "whitespace")
  eq(model.parseAdd(nil, "today"), nil, "nil")
  eq(model.parseAdd("watch a/b talk", "today"),
    { scope = "today", text = "watch a/b talk", priority = false }, "a/b")
  eq(model.parseAdd("ship it!", "today").text, "ship it!", "attached !")
end)

-- ── build: one-off tasks ─────────────────────────────────────────────────

test("a bare date means the whole day", function()
  local noon = at(2026, 12, 23, 12)
  eq(model.deadlineOf(at(2026, 12, 25, 0)), at(2026, 12, 25, 23, 59, 59), "midnight -> end of day")
  eq(model.deadlineOf(at(2026, 12, 25, 17)), at(2026, 12, 25, 17), "a time is kept")
  eq(model.deadlineOf(at(2026, 11, 1, 0)), at(2026, 11, 1, 23, 59, 59), "day the US clocks change")
  eq(model.deadlineOf(at(2026, 3, 8, 0)), at(2026, 3, 8, 23, 59, 59), "other clock change")
  local function text(...) return { model.dueText(model.deadlineOf(at(...)), noon) } end
  eq(text(2026, 12, 25, 0), { "Fri · 2 days left", "Fri", false }, "friday")
  eq(text(2026, 12, 29, 17), { "Tue 17:00 · 6 days left", "Tue 17:00", false }, "timed")
  eq(text(2027, 1, 6, 9, 5), { "Wed 6 Jan 9:05 · 14 days left", "Wed 6 Jan 9:05", false }, "far")
  eq(text(2026, 12, 23, 17), { "today 17:00 · in 5h", "today 17:00", true }, "today")
  eq(text(2026, 12, 23, 12, 40), { "today 12:40 · in 40 min", "today 12:40", true }, "minutes")
  eq(text(2026, 12, 23, 0), { "today", "today", true }, "whole today")
  eq(text(2026, 12, 24, 0), { "tomorrow", "tomorrow", false }, "whole tomorrow")
  eq(text(2026, 12, 22, 17), { "overdue · Tue 22 Dec 17:00", "overdue", true }, "late")
end)

test("carry over, later, finished", function()
  local snap = build({
    task("late", { scheduled = on(-3), goal_slips = 2 }),
    task("yday", { scheduled = on(-1) }),
    task("next", { scheduled = on(1) }),
    task("undated"),
    task("far", { scheduled = on(2) }),
    task("doneToday", { status = "completed", scheduled = on(0), ["end"] = on(0, 10, 0) }),
    task("doneYday", { status = "completed", scheduled = on(-1), ["end"] = on(-1, 10, 0) }),
    task("doneLateNight", { status = "completed", scheduled = on(-1), ["end"] = on(0, 3, 0) }),
    task("gone", { status = "deleted", scheduled = on(0) }),
  })
  eq(ids(snap.today), { "late", "yday", "doneToday" }, "today")
  eq(find(snap.today, "late").slips, 5, "days late + goal_slips")
  eq(find(snap.today, "yday").slips, 1, "one day late")
  eq(find(snap.today, "doneToday").done, true, "done flag")
  eq(ids(snap.tomorrow), { "next" }, "tomorrow")
  eq(ids(snap.later), { "far", "undated" }, "later")
  eq(find(snap.later, "undated").day, nil, "undated has no day")
  eq(ids(snap.deadlines), {}, "no deadlines")
  eq({ snap.total, snap.done, snap.open }, { 3, 1, 2 }, "counts")
end)

test("deadlines", function()
  local snap = build({
    task("far", { due = on(20, 17, 0) }),
    task("fri", { due = on(2, 0, 0) }),
    task("planned", { due = on(5, 17, 0), scheduled = on(1) }),
    task("slipping", { due = on(6, 0, 0), scheduled = on(-1) }),
    task("dueTomorrow", { due = on(1, 0, 0) }),
    task("dueToday", { due = on(0, 17, 0) }),
    task("nightOwl", { due = on(1, 1, 0) }),
    task("missed", { due = on(-1, 0, 0) }),
    task("handedIn", { status = "completed", due = on(3, 0, 0), ["end"] = on(0, 9, 0) }),
    task("goal", { scheduled = on(0) }),
  })
  eq(ids(snap.deadlines), { "missed", "dueToday", "nightOwl", "dueTomorrow", "fri", "planned", "slipping", "far" }, "soonest first")
  eq(ids(snap.today), { "missed", "dueToday", "nightOwl", "slipping", "goal", "handedIn" }, "today: urgent first")
  eq(ids(snap.tomorrow), { "dueTomorrow", "planned" }, "tomorrow")
  eq(ids(snap.later), {}, "never hidden in later")
  eq(model.note(find(snap.today, "missed"), "today", TODAY), "overdue", "overdue note")
  eq(model.note(find(snap.today, "dueToday"), "today", TODAY), "due today 17:00", "today note")
  eq(model.note(find(snap.deadlines, "fri"), "deadlines", TODAY), "Fri · 2 days left", "deadline note")
end)

test("deadline alert and reminders", function()
  local snap = build({ task("a", { due = on(0, 17, 0) }), task("b", { due = on(2, 0, 0) }) })
  local d = at(2026, 12, 23, 17)
  eq(model.deadlineAlert(d - 10801, snap, {}), nil, "too early")
  local message, row = model.deadlineAlert(d - 10800, snap, {})
  eq({ message.title, message.body, row.uuid }, { "Due soon: a", "today 17:00 · in 3h", "a" }, "three hours before")
  eq(model.deadlineAlert(d - 60, snap, { a = d }), nil, "only once")
  eq(model.deadlineAlert(d - 60, snap, { a = d - 86400 }) ~= nil, true, "again after the deadline moved")
  eq(model.deadlineAlert(d + 1, snap, {}), nil, "not after it passed")
  eq(model.reminder("morning", snap).body, "• a\nDue Fri: b", "morning names what is coming")
  local only = build({ task("b", { due = on(2, 0, 0) }) })
  eq(model.reminder("morning", only), { title = "Coming up", body = "Due Fri: b", context = "today" }, "deadline only")
  eq(model.reminder("evening", only), nil, "evening stays quiet")
  local auto = build({ task("c", { due = on(1, 0, 0) }) })
  eq(model.reminder("night", auto) ~= nil, true, "a deadline alone is not a plan")
end)

test("parse deadlines", function()
  local function p(text)
    local g = model.parseAdd(text, "today", TODAY)
    return { g.text, g.due }
  end
  eq(p("OS assignment @fri 17:00"), { "OS assignment", "2026-12-25T17:00:00" }, "day and time")
  eq(p("Essay @Friday"), { "Essay", "2026-12-25T23:59:59" }, "end of friday")
  eq(p("Essay @wed"), { "Essay", "2026-12-30T23:59:59" }, "same weekday means next week")
  eq(p("Essay @tomorrow"), { "Essay", "2026-12-24T23:59:59" }, "tomorrow")
  eq(p("Essay @2/1"), { "Essay", "2027-01-02T23:59:59" }, "day/month rolls into next year")
  eq(p("Essay @30dec 9:05"), { "Essay", "2026-12-30T09:05:00" }, "30dec")
  eq(p("Essay @2027-02-01"), { "Essay", "2027-02-01T23:59:59" }, "iso")
  for _, text in ipairs({ "Meet @cafe", "Mail bob@fri.com", "Essay @31/2", "Essay @fri 25:00", "Pay @ shop" }) do
    eq(p(text), { text }, "left alone: " .. text)
  end
  local g = model.parseAdd("Lab @fri /3 !", "week", TODAY)
  eq({ g.text, g.due, g.target, g.priority }, { "Lab", "2026-12-25T23:59:59", 3, true }, "with target and star")
end)

-- ── build: habits ────────────────────────────────────────────────────────

test("habit days", function()
  local snap, stale = build({
    habit("h0", "p0", 0),
    habit("h1", "p1", -1),
    habit("h1done", "p2", -1, { status = "completed", ["end"] = on(-1, 20, 0) }),
    habit("seen", "p3", -2),
    habit("unseen", "p4", -3),
    habit("old", "p5", -40),
  }, newStore(TODAY - 30, { [tostring(TODAY - 2)] = true }))
  eq(ids(snap.today), { "h0" }, "today")
  eq(ids(snap.yesterday), { "h1" }, "yesterday")
  table.sort(stale, function(a, b) return a.uuid < b.uuid end)
  eq(stale, {
    { uuid = "old", outcome = "missed" }, -- before store.since
    { uuid = "seen", outcome = "missed" },
    { uuid = "unseen", outcome = "away" },
  }, "stale")
end)

-- ── build: promotion ─────────────────────────────────────────────────────

local function missed(list, parent, n, outcome)
  for i = 1, n do
    table.insert(list, habit(`{parent}-{outcome}-{i}`, parent, -i,
      { status = "deleted", goal_outcome = outcome }))
  end
end

test("promotion counts only misses", function()
  local tasks = {
    task("prio", { scheduled = on(0), priority = "H" }),
    habit("a", "pa", 0), habit("b", "pb", 0), habit("c", "pc", 0), habit("d", "pd", 0),
  }
  missed(tasks, "pa", 3, "missed")
  missed(tasks, "pb", 4, "away")
  missed(tasks, "pc", 2, "missed")
  for i = 3, 6 do -- plain deletions on top of two misses
    table.insert(tasks, habit(`pc-plain-{i}`, "pc", -i, { status = "deleted" }))
  end
  for i = 8, 11 do -- outside the window
    table.insert(tasks, habit(`pd-old-{i}`, "pd", -i, { status = "deleted", goal_outcome = "missed" }))
  end
  local snap = build(tasks)
  eq(snap.today[1].uuid, "a", "promoted sorts first, above priority")
  eq(snap.today[1].promoted, true, "promoted")
  eq({ snap.today[1].missed, snap.today[1].of }, { 3, 3 }, "missed of")
  for _, id in ipairs({ "b", "c", "d" }) do
    eq(find(snap.today, id).promoted, nil, `{id} not promoted`)
  end
end)

test("at most three promoted", function()
  local tasks = {}
  for i, name in ipairs({ "a", "b", "c", "d" }) do
    table.insert(tasks, habit(name, "p" .. name, 0))
    missed(tasks, "p" .. name, 2 + i, "missed") -- a=3 … d=6
  end
  local snap, _, promoted = build(tasks)
  eq(ids(snap.today), { "d", "c", "b", "a" }, "order")
  eq(find(snap.today, "a").promoted, nil, "fourth not promoted")
  eq(promoted, { pb = TODAY, pc = TODAY, pd = TODAY }, "promoted store")
end)

test("suggest after seven days at the top", function()
  for _, case in ipairs({ { nil, false }, { 6, false }, { 7, true }, { 20, true } }) do
    local tasks = { habit("a", "pa", 0) }
    missed(tasks, "pa", 3, "missed")
    local since = if case[1] then TODAY - case[1] else nil
    local snap, _, promoted = build(tasks, newStore(nil, nil, { pa = since }))
    eq(find(snap.today, "a").suggest, case[2], `promoted {case[1]} days ago`)
    eq(promoted.pa, since or TODAY, "since is kept")
  end
end)

-- ── build: weekly goals ──────────────────────────────────────────────────

test("weekly goals", function()
  local function week(uuid, offset, fields)
    local t = task(uuid, { tags = { "week" }, due = on(offset) })
    for k, v in pairs(fields or {}) do t[k] = v end
    return t
  end
  -- TODAY is Wednesday: Monday is -2, Sunday +4.
  local snap = build({
    week("this", 4),
    week("lastSun", -3),
    week("twoWeeks", -10),
    week("doneThis", 4, { status = "completed", ["end"] = on(-2, 10, 0) }),
    week("doneLast", -3, { status = "completed", ["end"] = on(-3, 10, 0) }),
    week("next", 11),
  })
  eq(find(snap.week, "this") and find(snap.week, "this").slips, 0, "this week")
  eq(find(snap.week, "lastSun") and find(snap.week, "lastSun").slips, 1, "last week slips")
  eq(find(snap.week, "twoWeeks") and find(snap.week, "twoWeeks").slips, 2, "two weeks slips")
  eq(find(snap.week, "doneThis") ~= nil, true, "done this week stays")
  eq(find(snap.week, "doneLast"), nil, "done last week hidden")
  eq(ids(snap.later), { "next" }, "future week in later")
  eq(#snap.today, 0, "not in today")
end)

-- ── build: tomorrow's habits ─────────────────────────────────────────────

test("habitsTomorrow", function()
  local template = task("tpl", { status = "recurring", tags = { "habit" }, recur = "daily", due = on(-5) })
  local instance = habit("inst", "tpl", 1)
  eq(build({ template }).habitsTomorrow, 1, "template only")
  eq(build({ template, instance }).habitsTomorrow, 1, "template before instance")
  eq(build({ instance, template }).habitsTomorrow, 1, "instance before template")
  local weekly = task("wk", { status = "recurring", tags = { "habit" }, recur = "weekly" })
  eq(build({ weekly }).habitsTomorrow, 0, "weekly template not counted")
  eq(build({ weekly, habit("wi", "wk", 1, { recur = "weekly" }) }).habitsTomorrow, 1, "weekly instance due tomorrow")
end)

-- ── Reminders ────────────────────────────────────────────────────────────

test("currentSlot", function()
  local function slot(d, h, mi, cfg)
    return { model.currentSlot(at(2026, 12, d, h, mi), cfg or CFG) }
  end
  eq(slot(23, 8, 59), {}, "08:59")
  eq(slot(23, 9, 0), { "morning", `{TODAY}:morning` }, "09:00")
  eq(slot(23, 21, 59), { "evening", `{TODAY}:evening` }, "21:59")
  eq(slot(23, 23, 0), { "night", `{TODAY}:night` }, "23:00")
  eq(slot(24, 0, 30), { "night", `{TODAY}:night` }, "00:30")
  eq(slot(24, 4, 10), {}, "04:10")
  local function without(name)
    local times = table.clone(CFG.times)
    times[name] = nil
    return { dayStart = 4, eveningMinute = 1140, times = times }
  end
  eq(slot(23, 9, 30, without("morning")), {}, "morning disabled")
  eq(slot(23, 20, 0, without("evening"))[1], "morning", "evening disabled")
  eq(slot(23, 23, 0, without("night"))[1], "evening", "night disabled")
end)

test("reminder", function()
  local empty = build({})
  eq(model.reminder("evening", empty), nil, "evening, nothing open")
  eq(model.reminder("morning", empty), nil, "morning, nothing open")
  eq(model.reminder("night", empty).context, "tomorrow", "night, nothing planned")
  local planned = build({ task("t", { scheduled = on(1) }) })
  eq(model.reminder("night", planned), nil, "night, tomorrow planned")
  local open = build({ task("a", { scheduled = on(0) }) })
  eq(model.reminder("evening", open), { title = "1 still open today", body = "• a", context = "today" }, "evening")
end)

-- ── Commands ─────────────────────────────────────────────────────────────

local function has(argv, value) return table.find(argv, value) ~= nil end

local function dense(argv, what)
  local n = 0
  for _ in pairs(argv) do n += 1 end
  eq(n, #argv, what .. ": no holes")
  for i = 1, n do
    if argv[i] == nil then eq(i, nil, what .. ": nil element") end
  end
end

local function textLast(argv, text, what)
  eq({ argv[#argv - 1], argv[#argv] }, { "--", text }, what .. ": text after --")
  eq(table.find(argv, "--"), #argv - 1, what .. ": single --")
  dense(argv, what)
end

test("add", function()
  local text = "rm -rf / ; due:today +x -- $(boom)"
  for _, scope in ipairs({ "today", "tomorrow", "week", "habit" }) do
    textLast(commands.add({ scope = scope, text = text, target = 5, priority = true }, TODAY), text, scope)
  end
  local week = commands.add({ scope = "week", text = "x" }, TODAY)
  eq(has(week, "+week"), true, "+week")
  eq(has(week, "due:2026-12-27T23:59:59"), true, "Sunday due")
  local h = commands.add({ scope = "habit", text = "x" }, TODAY)
  eq(has(h, "+habit"), true, "+habit")
  eq(has(h, "recur:daily"), true, "recur")
  eq(has(h, "due:2026-12-23T23:59:59"), true, "habit due today")
  local tm = commands.add({ scope = "tomorrow", text = "x", target = 20, priority = true }, TODAY)
  eq(has(tm, "scheduled:2026-12-24T23:59:59"), true, "tomorrow is planned, not due")
  eq(has(tm, "goal_target:20"), true, "target")
  eq(has(tm, "priority:H"), true, "priority")
end)

test("rename, delete and the rest", function()
  textLast(commands.rename("u", "due:x"), "due:x", "rename")
  textLast(commands.rename("u", "y", TODAY), "y", "rename fresh")
  local del = commands.delete({ "u1", "u2" }, "missed")
  eq({ del[#del - 3], del[#del - 2], del[#del - 1], del[#del] },
    { "u1", "u2", "delete", "goal_outcome:missed" }, "delete with outcome")
  dense(del, "delete outcome")
  local plain = commands.delete({ "u1" })
  eq(plain[#plain], "delete", "delete without outcome")
  for name, argv in pairs({
    export = commands.export(),
    done = commands.done("u"),
    doneCount = commands.done("u", 3),
    reopen = commands.reopen("u"),
    count = commands.count("u", 0),
    makeWeekly = commands.makeWeekly("u", TODAY, 2),
    star = commands.star("u", false),
    plain = plain,
  }) do
    dense(argv, name)
    eq(argv[1], "task", name .. ": program")
  end
end)

test("weekly goals planned onto days", function()
  local now = at(2026, 12, 24, 22)
  local D = model.dayFromCivil(2026, 12, 24)
  local function stamp(day, h)
    local y, m, d = model.civilFromDay(day)
    return os.date("!%Y%m%dT%H%M%SZ", at(y, m, d, h or 23, 59, 59))
  end
  local cfg = { dayStart = 4, eveningMinute = 1260, times = {} }
  local function build(extra)
    local t = { uuid = "w", description = "Step", status = "pending", tags = { "week" }, due = stamp(D + 3), entry = "" }
    for k, v in pairs(extra) do t[k] = v end
    return (model.build({ t }, now, cfg, { since = D, seen = {}, promoted = {} }))
  end
  local s = build({})
  eq({ #s.week, #s.today, #s.tomorrow }, { 1, 0, 0 }, "unplanned: week only")
  s = build({ scheduled = stamp(D + 1) })
  eq({ #s.week, #s.today, #s.tomorrow }, { 1, 0, 1 }, "planned tomorrow: both lists")
  eq(model.note(s.week[1], "week", D), "tomorrow", "week note")
  s = build({ scheduled = stamp(D) })
  eq({ #s.week, #s.today, #s.tomorrow }, { 1, 1, 0 }, "planned today")
  eq(s.today[1].slips, 0, "no slip on the day itself")
  s = build({ scheduled = stamp(D - 2), goal_slips = 1 })
  eq({ #s.week, #s.today }, { 1, 1 }, "unfinished carries over to today")
  eq({ s.today[1].slips, s.today[1].promoted }, { 3, true }, "carried days add up and promote")
  s = build({ scheduled = stamp(D - 1), status = "completed", ["end"] = stamp(D, 12) })
  eq({ s.week[1].done, s.today[1].done, s.done }, { true, true, 1 }, "done shows in both")
  s = build({ scheduled = stamp(D - 1), status = "completed", ["end"] = stamp(D - 1, 12) })
  eq({ #s.week, #s.today }, { 1, 0 }, "done yesterday: week only")
end)

test("parseList", function()
  eq(model.parseList("- [ ] Read ch 1\n* Do 20 problems /20\r\n\n 3. Write notes \n• Review\n2 mocks"),
    { "Read ch 1", "Do 20 problems /20", "Write notes", "Review", "2 mocks" }, "markers stripped")
  eq(model.parseList(nil), {}, "nil")
end)

test("schedule command", function()
  local argv = commands.schedule("u", model.dayFromCivil(2026, 12, 25), 2)
  eq({ argv[#argv - 1], argv[#argv] }, { "scheduled:2026-12-25T23:59:59", "goal_slips:2" }, "set")
  argv = commands.schedule("u", nil, 0)
  eq(argv[#argv - 1], "scheduled:", "cleared")
end)

test("month and week targets", function()
  eq({ model.monthRange(D(2026, 12, 24)) }, { D(2026, 12, 1), D(2026, 12, 31) }, "december")
  eq({ model.monthRange(D(2026, 12, 24), 1) }, { D(2027, 1, 1), D(2027, 1, 31) }, "over new year")
  eq({ model.monthRange(D(2028, 1, 31), 1) }, { D(2028, 2, 1), D(2028, 2, 29) }, "leap february")
  eq(model.monthTarget(D(2026, 12, 26)), D(2026, 12, 31), "6 days left: this month")
  eq(model.monthTarget(D(2026, 12, 27)), D(2027, 1, 31), "5 days left: next month")
  eq(model.weekTarget(D(2026, 12, 26)), D(2026, 12, 27), "saturday: this week")
  eq(model.weekTarget(D(2026, 12, 27)), D(2027, 1, 3), "sunday: next week, across the year")
  eq(model.parseAdd("m Solve DP /40", "today", TODAY), { scope = "month", text = "Solve DP", target = 40, priority = false }, "m prefix")
  local argv = commands.add({ scope = "month", text = "x" }, D(2027, 1, 5))
  eq({ has(argv, "+month"), has(argv, "due:2027-01-31T23:59:59") }, { true, true }, "add monthly")
  textLast(argv, "x", "month")
end)

test("monthly goals", function()
  local now = at(2027, 1, 11, 12) -- 21 days left
  local function goal(uuid, day, fields)
    local y, m, d = model.civilFromDay(day)
    local t = task(uuid, { tags = { "month" }, due = stamp(at(y, m, d, 23, 59, 59)) })
    for k, v in pairs(fields or {}) do t[k] = v end
    return t
  end
  local jan, dec, feb = D(2027, 1, 31), D(2026, 12, 31), D(2027, 2, 28)
  local snap = build({
    goal("old", dec), goal("plain", jan), goal("next", feb),
    goal("paced", jan, { goal_target = 40, goal_done = 13 }),
    goal("done", jan, { status = "completed", ["end"] = stamp(at(2027, 1, 3, 12)) }),
    goal("doneDec", dec, { status = "completed", ["end"] = stamp(at(2026, 12, 30, 12)) }),
  }, nil, now)
  eq(ids(snap.month), { "old", "paced", "plain", "next", "done" }, "listed")
  eq({ #snap.today, #snap.tomorrow, #snap.deadlines, #snap.later }, { 0, 0, 0, 0 }, "only in the month list")
  eq(snap.monthDaysLeft, 21, "days left")
  local function note(id) return model.note(find(snap.month, id), "month", snap.day) end
  eq({ note("old"), note("next"), note("paced") }, { "from December", "for February", "9 a week to finish" }, "notes")
  eq({ note("plain"), note("done") }, {}, "no note")
end)

test("sunday planning", function()
  local sunday = at(2026, 12, 27, 19)
  local function weekly(uuid, y, m, d) return task(uuid, { tags = { "week" }, due = stamp(at(y, m, d, 23, 59, 59)) }) end
  local month = task("Finish DP", { tags = { "month" }, due = stamp(at(2026, 12, 31, 23, 59, 59)) })
  local snap = build({ weekly("a", 2026, 12, 27), month }, nil, sunday)
  eq(model.reminder("evening", snap), { title = "Plan next week", context = "week",
    body = "This month:\n• Finish DP\n1 left over from this week.\nJanuary is close: pick 2 to 4 goals for it." }, "message")
  snap = build({ weekly("a", 2026, 12, 27), weekly("b", 2027, 1, 3) }, nil, sunday)
  eq(ids(snap.week), { "a", "b" }, "next week is visible on sunday")
  eq(model.note(find(snap.week, "b"), "week", snap.day), "next week", "note")
  eq(model.reminder("evening", snap), nil, "quiet once planned")
  snap = build({ weekly("b", 2027, 1, 3) }, nil, at(2026, 12, 28, 12))
  eq({ #snap.week, find(snap.week, "b").nextWeek }, { 1, false }, "ordinary on monday")
  snap = build({}, nil, at(2027, 4, 25, 19)) -- last Sunday, 6 days left
  eq(model.reminder("evening", snap).body, "May is close: pick 2 to 4 goals for it, and add them from Mon 26 Apr.", "early last sunday")
end)

test("order of adding is kept", function()
  local function goal(uuid, id, fields)
    local t = task(uuid, { id = id, tags = { "week" }, due = on(4), entry = "20261223T100000Z" })
    for k, v in pairs(fields or {}) do t[k] = v end
    return t
  end
  -- uuids are deliberately in the opposite order
  local list = { goal("d", 10), goal("c", 11), goal("b", 12), goal("a", 13) }
  eq(ids(build(list).week), { "d", "c", "b", "a" }, "pasted within one second")
  list[4].entry = "20261222T100000Z"
  eq(ids(build(list).week), { "a", "d", "c", "b" }, "earlier entry first")
  list[1] = goal("d", 0, { status = "completed", ["end"] = on(0, 9, 0) })
  eq(ids(build(list).week), { "a", "c", "b", "d" }, "ticked goes last")
  for _, t in ipairs(list) do t.scheduled = on(1) end
  eq(ids(build(list).tomorrow), { "a", "c", "b" }, "same order when moved to a day")
  local function template(uuid, id, entry)
    return task(uuid, { id = id, status = "recurring", tags = { "habit" }, recur = "daily", entry = entry })
  end
  local snap = build({ habit("x", "second", 0, { id = 3 }), habit("y", "first", 0, { id = 9 }),
    template("first", 1, "20261201T000000Z"), template("second", 2, "20261202T000000Z") })
  eq(ids(snap.today), { "y", "x" }, "habits follow the habit, not today's copy")
end)

test("topics", function()
  local function split(text) return { model.splitTopic(text) } end
  eq(split("ML - Transformers: Q, K - and V"), { "ML", "Transformers: Q, K - and V" }, "first dash")
  eq(split("ML – Read – more - x"), { "ML", "Read – more - x" }, "long dash")
  eq(split("Soft Eng- Module 1"), { "Soft Eng", "Module 1" }, "space on one side")
  eq(split("Send follow-up"), { nil, "Send follow-up" }, "hyphenated word")
  eq(split("Rust - Do 6.1–6.5"), { "Rust", "Do 6.1–6.5" }, "range")
  eq(split("Follow-up - call"), { "Follow-up", "call" }, "hyphen inside a topic")
  eq(split("- x"), { nil, "- x" }, "nothing before the dash")

  local function goal(uuid, id, text, fields)
    local t = task(uuid, { id = id, description = text, tags = { "week" }, due = on(4), entry = "20261223T100000Z" })
    for k, v in pairs(fields or {}) do t[k] = v end
    return t
  end
  local list = { goal("a", 1, "ML - one"), goal("b", 2, "Plain"), goal("c", 3, "DSA - one"),
    goal("d", 4, "ml - two"), goal("e", 5, "DSA - two", { priority = "H" }) }
  eq(ids(build(list).week), { "a", "d", "e", "c", "b" }, "week by topic, star first in its own")
  for _, t in ipairs(list) do t.scheduled = on(0) end
  eq(ids(build(list).today), { "e", "a", "d", "b", "c" }, "today: star on top, topics together")
  list[1].status, list[1]["end"], list[1].entry = "completed", on(0, 9, 0), "20261222T100000Z"
  eq(ids(build(list).week), { "d", "e", "c", "b", "a" }, "ticking does not move a topic")
end)

test("notification command is quoted", function()
  local cmd = commands.notify({ title = "Due soon: it's $(x)", body = "• a\n`b`" }, "Plan", 12)
  eq(cmd, "exec notify-send -a Board -t 0 -p -A default=Open -A 'open=Plan' -r 12 -- "
    .. "'Due soon: it'\\''s $(x)' '• a\n`b`'", "quoting")
  eq(commands.notify({ title = "a", body = "b" }, "Open"):find("-r ", 1, true), nil, "no replace id")
end)

print(`{passed} passed, {failed} failed`)
if failed > 0 then error(`{failed} test(s) failed`) end
