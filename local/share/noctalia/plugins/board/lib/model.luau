--!nonstrict
-- Pure logic: no noctalia.*, no I/O. Turns TaskWarrior's export into what the
-- panel shows, and decides which reminder is due.
--
-- Days are plain integers (days since 1970-01-01, local calendar). A "logical"
-- day starts at cfg.dayStart (4am by default), so planning "tomorrow" at half
-- past midnight still means the day after you sleep.

local M = {}

M.MISS_WINDOW = 7 -- days of habit history looked at
M.MISS_LIMIT = 3 -- misses (or slips) before something is pushed to the top
M.MAX_PROMOTED = 3
M.SUGGEST_AFTER = 7 -- days at the top before offering to shrink or drop it

-- ── Dates ────────────────────────────────────────────────────────────────

function M.dayFromCivil(y, m, d)
  if m <= 2 then y -= 1 end
  local era = y // 400
  local yoe = y - era * 400
  local doy = (153 * (m + (if m > 2 then -3 else 9)) + 2) // 5 + d - 1
  local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
  return era * 146097 + doe - 719468
end

function M.civilFromDay(day)
  local z = day + 719468
  local era = z // 146097
  local doe = z - era * 146097
  local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
  local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
  local mp = (5 * doy + 2) // 153
  local m = if mp < 10 then mp + 3 else mp - 9
  return yoe + era * 400 + (if m <= 2 then 1 else 0), m, doy - (153 * mp + 2) // 5 + 1
end

-- "20261224T182959Z" -> epoch seconds. TaskWarrior always exports UTC.
function M.parseStamp(s)
  if type(s) ~= "string" then return nil end
  local y, mo, d, h, mi, se = s:match("^(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)Z$")
  if not y then return nil end
  return M.dayFromCivil(tonumber(y), tonumber(mo), tonumber(d)) * 86400
    + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(se)
end

-- Local calendar day of an instant.
function M.localDay(epoch)
  local t = os.date("*t", epoch)
  return M.dayFromCivil(t.year, t.month, t.day)
end

-- Logical day and minutes since local midnight.
function M.logicalDay(epoch, dayStart)
  local t = os.date("*t", epoch)
  local day = M.dayFromCivil(t.year, t.month, t.day)
  if t.hour < dayStart then day -= 1 end
  return day, t.hour * 60 + t.min
end

function M.weekday(day) -- 1 = Monday … 7 = Sunday
  return (day + 3) % 7 + 1
end

function M.weekEnd(day) -- the Sunday of this week
  return day + 7 - M.weekday(day)
end

-- The week new weekly goals are for. On Sunday that is the coming week, so
-- planning on Sunday does not create goals that end the same night.
function M.weekTarget(day)
  return M.weekEnd(if M.weekday(day) == 7 then day + 1 else day)
end

-- First and last day of the month `offset` months from the one holding `day`.
function M.monthRange(day, offset)
  local y, m = M.civilFromDay(day)
  local index = y * 12 + (m - 1) + (offset or 0)
  return M.dayFromCivil(index // 12, index % 12 + 1, 1),
    M.dayFromCivil((index + 1) // 12, (index + 1) % 12 + 1, 1) - 1
end

M.NEXT_MONTH_FROM = 5 -- days left at which new monthly goals mean next month

function M.monthTarget(day)
  local _, last = M.monthRange(day)
  if last - day + 1 <= M.NEXT_MONTH_FROM then _, last = M.monthRange(day, 1) end
  return last
end

-- Local end-of-day stamp in the form TaskWarrior accepts.
function M.dueArg(day)
  local y, m, d = M.civilFromDay(day)
  return string.format("due:%04d-%02d-%02dT23:59:59", y, m, d)
end

local NAMES = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local LONG_MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August",
  "September", "October", "November", "December" }

function M.monthName(day)
  local _, m = M.civilFromDay(day)
  return LONG_MONTHS[m]
end

function M.dayLabel(day)
  local _, m, d = M.civilFromDay(day)
  return `{NAMES[M.weekday(day)]} {d} {MONTHS[m]}`
end

-- TaskWarrior reads "due:friday" as the first second of Friday. Here a bare
-- date means the whole day, so midnight becomes the end of that day.
function M.deadlineOf(due)
  local t = os.date("*t", due)
  if t.hour ~= 0 or t.min ~= 0 or t.sec ~= 0 then return due end
  -- Noon the same day, then walk to 23:59:59; safe when clocks change.
  local noon = os.date("*t", due + 43200)
  return due + 43200 + (23 - noon.hour) * 3600 + (59 - noon.min) * 60 + (59 - noon.sec)
end

-- -> "Wed 17:00 · 6 days left", "Wed 17:00", urgent (under a day, or late)
function M.dueText(deadline, now)
  local t = os.date("*t", deadline)
  local day = M.dayFromCivil(t.year, t.month, t.day)
  local days = day - M.localDay(now)
  local left = deadline - now
  local wholeDay = t.hour == 23 and t.min == 59
  local when = if days == 0 then "today"
    elseif days == 1 then "tomorrow"
    elseif days > 1 and days < 7 then NAMES[M.weekday(day)]
    else M.dayLabel(day)
  if not wholeDay then when ..= string.format(" %d:%02d", t.hour, t.min) end
  if left < 0 then return "overdue · " .. when, "overdue", true end
  local rest = nil
  if days > 1 then
    rest = `{days} days left`
  elseif not wholeDay and left < 3600 then
    rest = `in {left // 60} min`
  elseif not wholeDay and left < 86400 then
    rest = `in {left // 3600}h`
  end
  return if rest then `{when} · {rest}` else when, when, left < 86400
end

-- "9:30" / "21:00" -> minutes, or nil when it is not a time.
function M.parseTime(s)
  local h, m = tostring(s or ""):match("^%s*(%d%d?):(%d%d)%s*$")
  h, m = tonumber(h), tonumber(m)
  if not h or not m or h > 23 or m > 59 then return nil end
  return h * 60 + m
end

-- ── Quick-add syntax ─────────────────────────────────────────────────────

-- "fri", "tomorrow", "30/12", "30dec", "2026-12-30" -> day, or nil.
function M.parseDay(word, today)
  word = word:lower()
  if word == "today" then return today end
  if word == "tomorrow" or word == "tmr" then return today + 1 end
  for i, name in ipairs({ "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday" }) do
    if #word >= 3 and name:sub(1, #word) == word then
      return today + (i - M.weekday(today) - 1) % 7 + 1 -- the next one, never today
    end
  end
  local thisYear = M.civilFromDay(today)
  local y, m, d = word:match("^(%d%d%d%d)-(%d%d?)-(%d%d?)$")
  if not y then
    d, m = word:match("^(%d%d?)/(%d%d?)$")
    if not d then
      local name
      d, name = word:match("^(%d%d?)(%a%a%a)$")
      for i, month in ipairs(MONTHS) do
        if name == month:lower() then m = i end
      end
    end
  end
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not m or not d then return nil end
  local function valid(year)
    local day = M.dayFromCivil(year, m, d)
    local yy, mm, dd = M.civilFromDay(day)
    return if yy == year and mm == m and dd == d then day else nil
  end
  if y then return valid(y) end
  local day = valid(thisYear)
  if day and day >= today then return day end
  return valid(thisYear + 1)
end

local PREFIX = { w = "week", t = "tomorrow", d = "habit", m = "month" }

-- "OS assignment @fri 17:00" adds a deadline; without a time, the end of that day.
-- "w Solve DSA problems /20 !" -> { scope, text, target, priority } or nil.
function M.parseAdd(input, scope, today)
  local text = tostring(input or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  local prefix, rest = text:match("^([wtdm]) (.+)$")
  if prefix then
    scope, text = PREFIX[prefix], rest
  end
  local priority, target, due = false, nil, nil
  -- Suffixes in either order.
  for _ = 1, 3 do
    local head = text:match("^(.+) !$")
    if head then
      priority, text = true, head
    end
    local body, n = text:match("^(.+) /(%d+)$")
    if body and tonumber(n) > 0 then
      target, text = tonumber(n), body
    end
    if today and not due then
      local name, word, clock = text:match("^(.+) @(%S+) (%d%d?:%d%d)$")
      if not name then name, word = text:match("^(.+) @(%S+)$") end
      local day = if word then M.parseDay(word, today) else nil
      local minute = if clock then M.parseTime(clock) else nil
      if day and (minute or not clock) then
        local y, m, d = M.civilFromDay(day)
        due = string.format("%04d-%02d-%02dT%02d:%02d:%02d", y, m, d,
          if minute then minute // 60 else 23, if minute then minute % 60 else 59, if minute then 0 else 59)
        text = name
      end
    end
  end
  if text == "" then return nil end
  return { scope = scope, text = text, target = target, priority = priority, due = due }
end

-- A pasted list ("- [ ] step", "1. step", "* step") -> one goal per line.
function M.parseList(input)
  local lines = {}
  for line in tostring(input or ""):gmatch("[^\r\n]+") do
    local text = line:gsub("^%s+", ""):gsub("%s+$", "")
    text = text:gsub("^[-*+]%s+", ""):gsub("^•%s*", ""):gsub("^%d+[.)]%s+", ""):gsub("^%[[ xX]?%]%s*", "")
    if text ~= "" then table.insert(lines, text) end
  end
  return lines
end

-- "ML - Read the paper" -> "ML", "Read the paper". The first dash with a space
-- beside it counts, so "follow-up" and "6.1–6.5" are left alone.
function M.splitTopic(text)
  local bestStart, bestEnd = nil, nil
  for _, dash in ipairs({ "%-", "–", "—" }) do
    for _, pattern in ipairs({ "%s+" .. dash .. "%s*", dash .. "%s+" }) do
      local from, to = text:find(pattern, 2)
      if from and (not bestStart or from < bestStart) then bestStart, bestEnd = from, to end
    end
  end
  if not bestStart then return nil, text end
  local topic, title = text:sub(1, bestStart - 1), text:sub(bestEnd + 1)
  if topic:match("^%s*$") or title == "" then return nil, text end
  return topic, title
end

-- ── Snapshot ─────────────────────────────────────────────────────────────

local function hasTag(t, tag)
  return type(t.tags) == "table" and table.find(t.tags, tag) ~= nil
end

local function isOpen(t)
  return t.status == "pending" or t.status == "waiting"
end

-- What happened to each habit on each of the last MISS_WINDOW full days.
local function habitHistory(tasks, today)
  local history = {}
  for _, t in ipairs(tasks) do
    local due = M.parseStamp(t.due)
    if t.parent and hasTag(t, "habit") and due then
      local day = M.localDay(due)
      if day >= today - M.MISS_WINDOW and day < today then
        local h = history[t.parent] or { missed = 0, of = 0 }
        history[t.parent] = h
        if t.status == "completed" then
          h.of += 1
        elseif t.status == "deleted" and t.goal_outcome == "missed" then
          h.of += 1
          h.missed += 1
        end
      end
    end
  end
  return history
end

local function rank(row)
  if row.done then return 4 end
  if row.urgent then return -1 end
  if row.promoted then return 0 end
  if row.priority then return 1 end
  if row.slips > 0 then return 2 end
  return 3
end

local function sortRows(rows)
  table.sort(rows, function(a, b)
    local ra, rb = rank(a), rank(b)
    if ra ~= rb then return ra < rb end
    if ra == -1 and a.deadline ~= b.deadline then return a.deadline < b.deadline end
    if ra == 0 and a.weight ~= b.weight then return a.weight > b.weight end
    if a.day ~= b.day then return a.day < b.day end
    -- Otherwise the order they were added in. A pasted list is added within
    -- one second, so TaskWarrior's running number breaks the tie.
    if a.entry ~= b.entry then return a.entry < b.entry end
    if a.seq ~= b.seq then return a.seq < b.seq end
    return a.uuid < b.uuid
  end)
end

-- Brings goals of one topic together. Expects sorted rows.
-- Week and month: topics in the order they were first added (ticked goals count,
-- so ticking one does not move its topic), goals without a topic last.
-- Days: urgent, promoted and starred rows stay on top; the rest is only brought
-- together, each topic where its first row was.
local function groupTopics(rows, byTopic)
  local first, place = {}, {}
  for i, row in ipairs(rows) do
    place[row] = i
    local key = row.topicKey
    if byTopic then
      local best = key and first[key]
      if key and (not best or row.entry < best.entry or (row.entry == best.entry and row.seq < best.seq)) then
        first[key] = row
      end
    elseif key and rank(row) > 1 then
      -- Open and ticked rows are placed separately.
      local slot = `{row.done}-{key}`
      first[slot] = first[slot] or i
    end
  end
  local anchor = {}
  if byTopic then
    local order = {}
    for key, row in pairs(first) do table.insert(order, { key = key, row = row }) end
    table.sort(order, function(a, b)
      if a.row.entry ~= b.row.entry then return a.row.entry < b.row.entry end
      if a.row.seq ~= b.row.seq then return a.row.seq < b.row.seq end
      return a.key < b.key
    end)
    for i, item in ipairs(order) do anchor[item.key] = i end
  end
  local function at(row)
    if byTopic then return if row.topicKey then anchor[row.topicKey] else math.huge end
    if not row.topicKey or rank(row) <= 1 then return place[row] end
    return first[`{row.done}-{row.topicKey}`]
  end
  table.sort(rows, function(a, b)
    if a.done ~= b.done then return b.done end
    local pa, pb = at(a), at(b)
    if pa ~= pb then return pa < pb end
    return place[a] < place[b]
  end)
end

-- tasks: decoded `task export`. store: persisted { seen, promoted }.
-- Returns the snapshot and `stale`, habit days that are over and need closing.
function M.build(tasks, now, cfg, store)
  local today, minute = M.logicalDay(now, cfg.dayStart)
  local sunday = M.weekEnd(today)
  local monday = sunday - 6
  local history = habitHistory(tasks, today)
  local snap = {
    day = today,
    label = M.dayLabel(today),
    tomorrowLabel = M.dayLabel(today + 1),
    daysLeft = sunday - today + 1,
    evening = minute >= cfg.eveningMinute or minute < cfg.dayStart * 60,
    yesterday = {}, today = {}, deadlines = {}, tomorrow = {}, week = {}, month = {}, later = {},
    habitsTomorrow = 0,
  }
  local monthFirst, monthLast = M.monthRange(today)
  snap.monthDaysLeft = monthLast - today + 1
  local weekLimit = M.weekTarget(today)
  local stale = {}
  -- Collected first: an instance can be listed before its template.
  local dailyHabits, templates = {}, {}
  for _, t in ipairs(tasks) do
    if t.status == "recurring" then templates[t.uuid] = t end
    if t.status == "recurring" and hasTag(t, "habit") and t.recur == "daily" then dailyHabits[t.uuid] = true end
  end

  for _, t in ipairs(tasks) do
    local due = M.parseStamp(t.due)
    local day = if due then M.localDay(due) else nil
    local habit = hasTag(t, "habit") and t.parent ~= nil
    local done = t.status == "completed"
    local finished = M.parseStamp(t["end"])
    local endDay = if finished then M.logicalDay(finished, cfg.dayStart) else nil

    if not isOpen(t) and not done then continue end

    -- Each day's copy of a habit is new; the habit itself keeps its place.
    local origin = t.parent and templates[t.parent] or t
    local id = tonumber(origin.id) or 0
    local row = {
      uuid = t.uuid,
      text = t.description or "",
      done = done,
      habit = habit,
      parent = t.parent,
      recur = t.recur,
      priority = t.priority == "H",
      target = tonumber(t.goal_target),
      count = tonumber(t.goal_done) or 0,
      day = day or math.huge,
      entry = origin.entry or "",
      seq = if id > 0 then id else math.huge, -- finished tasks have no number
      slips = 0,
      savedSlips = tonumber(t.goal_slips) or 0,
      weight = 0,
    }
    row.topic, row.title = M.splitTopic(row.text)
    row.topicKey = if row.topic then row.topic:lower() else nil

    if habit and day then
      local h = history[t.parent]
      row.missed, row.of = if h then h.missed else 0, if h then h.of else 0
      row.weight = row.missed
      if day == today then
        table.insert(snap.today, row)
      elseif day == today - 1 then
        -- Habits often get ticked the next morning: keep yesterday's around.
        if not done or endDay == today then table.insert(snap.yesterday, row) end
      elseif day < today - 1 and not done then
        table.insert(stale, {
          uuid = t.uuid,
          -- A day this machine was never on says nothing about the habit.
          outcome = if day < store.since or store.seen[tostring(day)] then "missed" else "away",
        })
      elseif day == today + 1 and not done and not dailyHabits[t.parent] then
        snap.habitsTomorrow += 1
      end
    elseif hasTag(t, "month") then
      -- Monthly goals guide the weekly ones; they are never put on a day.
      row.monthly = true
      if done then
        if endDay and endDay >= monthFirst then table.insert(snap.month, row) end
      else
        if day and day > monthLast then
          row.monthNote = "for " .. M.monthName(day)
        elseif day and day < monthFirst then
          row.monthNote = "from " .. M.monthName(day)
        elseif row.target then
          local left = row.target - row.count
          local pace = math.ceil(left * 7 / snap.monthDaysLeft)
          row.monthNote = if pace >= left then `{left} to go` else `{pace} a week to finish`
        end
        table.insert(snap.month, row)
      end
    else
      -- "scheduled" is the day you plan to do something; "due" is a deadline
      -- (or, for weekly goals, the end of their week) and is never moved.
      local scheduled = M.parseStamp(t.scheduled)
      local planned = if scheduled then M.localDay(scheduled) else nil
      row.planned = planned
      row.weekly = hasTag(t, "week")
      local slips = row.savedSlips + (if planned then math.max(0, today - planned) else 0)

      local showOn = planned
      if due and not row.weekly then
        row.deadline = M.deadlineOf(due)
        row.dueDay = M.logicalDay(row.deadline, cfg.dayStart)
        row.dueText, row.dueWhen, row.urgent = M.dueText(row.deadline, now)
        -- Shows up by itself when it is due today or tomorrow.
        if row.dueDay <= today + 1 then showOn = math.min(planned or row.dueDay, row.dueDay) end
      end

      -- Weekly goals and deadlines stay in their own list as well.
      local listed = row.weekly or row.deadline ~= nil
      if done then
        if endDay == today and (planned or not row.weekly) then table.insert(snap.today, table.clone(row)) end
      elseif showOn and showOn <= today + 1 then
        local copy = table.clone(row)
        copy.day = showOn
        copy.slips = slips
        copy.weight = slips
        table.insert(if showOn > today then snap.tomorrow else snap.today, copy)
      elseif not listed then
        row.day = planned or math.huge
        table.insert(snap.later, row)
      end

      if row.weekly then
        if done then
          if endDay and endDay >= monday then table.insert(snap.week, row) end
        elseif day == nil or day <= weekLimit then
          row.nextWeek = day ~= nil and day > sunday
          if day and day < monday then row.slips = (monday - day + 6) // 7 end
          table.insert(snap.week, row)
        else
          table.insert(snap.later, row)
        end
      elseif row.deadline and not done then
        table.insert(snap.deadlines, row)
      end
    end
  end

  -- Daily habits always come back tomorrow. Counted from the templates because
  -- TaskWarrior may or may not have created tomorrow's copy yet.
  for _ in pairs(dailyHabits) do snap.habitsTomorrow += 1 end

  -- Push what keeps slipping to the top, a few at a time.
  local candidates = {}
  for _, row in ipairs(snap.today) do
    if row.weight >= M.MISS_LIMIT then table.insert(candidates, row) end
  end
  table.sort(candidates, function(a, b)
    if a.weight ~= b.weight then return a.weight > b.weight end
    return a.uuid < b.uuid
  end)
  local promoted = {}
  for i, row in ipairs(candidates) do
    if i > M.MAX_PROMOTED then break end
    local key = row.parent or row.uuid
    local since = store.promoted[key] or today
    promoted[key] = since
    row.promoted = true
    row.suggest = not row.done and today - since >= M.SUGGEST_AFTER
  end

  for _, key in ipairs({ "yesterday", "today", "deadlines", "tomorrow", "week", "month", "later" }) do
    sortRows(snap[key])
    if key ~= "deadlines" and key ~= "later" then groupTopics(snap[key], key == "week" or key == "month") end
    for _, row in ipairs(snap[key]) do
      if row.day == math.huge then row.day = nil end
      row.dayLabel = if row.day then M.dayLabel(row.day) else nil
      row.seq = nil
    end
  end

  table.sort(snap.deadlines, function(a, b)
    if a.deadline ~= b.deadline then return a.deadline < b.deadline end
    return a.uuid < b.uuid
  end)

  snap.total, snap.done = #snap.today, 0
  for _, row in ipairs(snap.today) do
    if row.done then snap.done += 1 end
  end
  snap.open = snap.total - snap.done
  return snap, stale, promoted
end

-- Short explanation shown next to a row, so it is always clear why it is there.
function M.note(row, section, today)
  if row.done then return nil end
  if row.habit then
    if row.promoted then return `missed {row.missed} of {row.of}` end
    return nil
  end
  if section == "week" then
    if row.planned and today then
      if row.planned == today + 1 then return "tomorrow" end
      if row.planned <= today then return "today" end
    end
    if row.nextWeek then return "next week" end
    if row.slips > 0 then return "from last week" end
    return nil
  end
  if section == "month" then return row.monthNote end
  if section == "deadlines" then return row.dueText end
  if row.deadline then return if row.dueWhen == "overdue" then "overdue" else "due " .. row.dueWhen end
  if section == "later" then return row.dayLabel end
  if row.slips > 0 then
    return if row.slips == 1 then "carried over" else `carried over {row.slips} times`
  end
  return nil
end

-- ── Reminders ────────────────────────────────────────────────────────────

-- The one reminder that is relevant right now, or nil. Earlier ones that were
-- slept through are never replayed: only the latest slot is considered.
function M.currentSlot(now, cfg)
  local day, minute = M.logicalDay(now, cfg.dayStart)
  -- Past midnight still belongs to the previous day.
  if minute < cfg.dayStart * 60 then minute += 1440 end
  local best, bestAt
  for index, slot in ipairs({ "morning", "evening", "night" }) do
    local at = cfg.times[slot]
    if at then
      if at < cfg.dayStart * 60 then at += 1440 end
      if at <= minute and (not bestAt or at >= bestAt) then best, bestAt = slot, at end
    end
  end
  if not best then return nil end
  return best, `{day}:{best}`
end

local function openTitles(rows, limit)
  local names = {}
  local rest = 0
  for _, row in ipairs(rows) do
    if not row.done then
      if #names < limit then table.insert(names, "• " .. row.text) else rest += 1 end
    end
  end
  if rest > 0 then table.insert(names, `and {rest} more`) end
  return table.concat(names, "\n")
end

-- Deadlines coming up in the next two days that are not in today's list yet.
local function comingUp(snap)
  local lines = {}
  for _, row in ipairs(snap.deadlines) do
    if row.dueDay > snap.day and row.dueDay <= snap.day + 2 then
      table.insert(lines, `Due {row.dueWhen}: {row.text}`)
    end
  end
  return lines
end

M.ALERT_BEFORE = 3 * 3600

-- The next deadline that needs its one last-hours warning, or nil.
function M.deadlineAlert(now, snap, warned)
  for _, row in ipairs(snap.deadlines) do
    if now < row.deadline and now >= row.deadline - M.ALERT_BEFORE and warned[row.uuid] ~= row.deadline then
      return { title = "Due soon: " .. row.text, body = (M.dueText(row.deadline, now)), context = "today" }, row
    end
  end
  return nil
end

-- Sunday evening: plan the coming week, unless that has been done already.
function M.weekPlan(snap)
  local leftover = 0
  for _, row in ipairs(snap.week) do
    if row.nextWeek then return nil end
    if not row.done then leftover += 1 end
  end
  local lines = {}
  local goals = openTitles(snap.month, 4)
  if goals ~= "" then table.insert(lines, "This month:\n" .. goals) end
  if leftover > 0 then table.insert(lines, `{leftover} left over from this week.`) end
  if snap.open > 0 then table.insert(lines, `{snap.open} still open today.`) end
  if snap.monthDaysLeft <= 7 then -- the last Sunday of the month
    local _, last = M.monthRange(snap.day, 1)
    local set = false
    for _, row in ipairs(snap.month) do
      if row.day and row.day >= last then set = true end
    end
    if not set then
      local wait = snap.monthDaysLeft - M.NEXT_MONTH_FROM
      table.insert(lines, `{M.monthName(last)} is close: pick 2 to 4 goals for it`
        .. (if wait > 0 then `, and add them from {M.dayLabel(snap.day + wait)}.` else "."))
    end
  end
  if #lines == 0 then lines[1] = "Pick 7 to 10 things you can each finish in one sitting." end
  return { title = "Plan next week", body = table.concat(lines, "\n"), context = "week" }
end

-- { title, body } for a slot, or nil when there is nothing worth saying.
function M.reminder(slot, snap)
  if slot == "night" then
    for _, row in ipairs(snap.tomorrow) do
      if row.planned then return nil end
    end
    local weekly = 0
    for _, row in ipairs(snap.week) do
      if not row.done then weekly += 1 end
    end
    local body = if weekly > 0
      then `{weekly} weekly goal{if weekly == 1 then "" else "s"} left. Pick what to do tomorrow.`
      else "What matters tomorrow?"
    if snap.open > 0 then body ..= ` {snap.open} still open today will carry over.` end
    for _, line in ipairs(comingUp(snap)) do body ..= "\n" .. line end
    return { title = "Plan tomorrow", body = body, context = "tomorrow" }
  end
  if slot == "evening" and M.weekday(snap.day) == 7 then
    local plan = M.weekPlan(snap)
    if plan then return plan end
  end
  local lines = if slot == "morning" then comingUp(snap) else {}
  if snap.open == 0 and #lines == 0 then return nil end
  local title = if slot == "evening" then `{snap.open} still open today`
    elseif snap.open > 0 then "Today's goals"
    else "Coming up"
  if snap.open > 0 then table.insert(lines, 1, openTitles(snap.today, 3)) end
  return { title = title, body = table.concat(lines, "\n"), context = "today" }
end

return M
