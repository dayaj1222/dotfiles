--!nonstrict
-- Headless service: the only place that talks to TaskWarrior.
--   state "snapshot" -> what the panel and bar icon show
--   state "command"  <- { op = …, … } from the panel
-- Commands run one at a time, each followed by a fresh export.

local model = require("./lib/model.luau")
local commands = require("./lib/commands.luau")

local TICK_MS = 20000
local REFRESH_TICKS = 6 -- pick up changes made with the `task` CLI
local AWAY_SECONDS = 120

local dataDir = noctalia.pluginDataDir()
local storePath = if dataDir then dataDir .. "/state.json" else nil
-- Testing hook: a taskrc here is used instead of the real one.
local testRc = if dataDir then dataDir .. "/test-taskrc" else nil

local store = { since = 0, seen = {}, promoted = {}, warned = {}, fired = "" }
local snapshot = nil
local queue = {}
local busy = false
local refreshQueued = false
local refreshing = false
local ticks = 0
local away = false
local closing = {}
local lastError = nil

-- ── Settings and persisted state ─────────────────────────────────────────

local function config()
  local times = {
    morning = model.parseTime(noctalia.getConfig("morning")),
    evening = model.parseTime(noctalia.getConfig("evening")),
    night = model.parseTime(noctalia.getConfig("night")),
  }
  return {
    dayStart = tonumber(noctalia.getConfig("day_start")) or 4,
    eveningMinute = model.parseTime(noctalia.getConfig("plan_from")) or 1260,
    times = times,
  }
end

local function saveStore()
  if not storePath then return end
  local tmp = storePath .. ".tmp"
  local ok, err = noctalia.writeFile(tmp, noctalia.json.encode(store))
  if ok then ok, err = noctalia.renameFile(tmp, storePath) end
  if not ok then noctalia.log(`board: could not save state: {err}`) end
end

local function loadStore()
  local raw = if storePath and noctalia.fileExists(storePath) then noctalia.readFile(storePath) else nil
  local ok, data = pcall(function() return raw and noctalia.json.decode(raw) end)
  if ok and type(data) == "table" then
    store.since = tonumber(data.since) or 0
    store.seen = if type(data.seen) == "table" then data.seen else {}
    store.promoted = if type(data.promoted) == "table" then data.promoted else {}
    store.warned = if type(data.warned) == "table" then data.warned else {}
    store.fired = tostring(data.fired or "")
  end
end

-- Remember which days this machine was on, so days away are not "missed".
local function markSeen(today)
  local changed = false
  if store.since == 0 then
    store.since = today
    changed = true
  end
  if not store.seen[tostring(today)] then
    store.seen[tostring(today)] = true
    for key in pairs(store.seen) do
      if (tonumber(key) or 0) < today - 60 then store.seen[key] = nil end
    end
    changed = true
  end
  return changed
end

local function samePromotions(a, b)
  for key, value in pairs(a) do if b[key] ~= value then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

-- ── TaskWarrior ──────────────────────────────────────────────────────────

local function run(argv, callback)
  if testRc and noctalia.fileExists(testRc) then
    argv = table.clone(argv)
    table.insert(argv, 2, "rc:" .. testRc)
  end
  local accepted = noctalia.runAsync(argv, callback, 15000)
  if not accepted then
    callback({ exitCode = -1, stdout = "", stderr = "could not start `task`" })
  end
end

local function publishError(message)
  if message ~= lastError then
    lastError = message
    if message then noctalia.log(`board: {message}`) end
  end
  noctalia.state.set("error", message or "")
end

local refresh

local function closeStale(stale)
  local byOutcome = {}
  for _, item in ipairs(stale) do
    -- Try each one once per session, so a failing close cannot loop.
    if not closing[item.uuid] then
      closing[item.uuid] = true
      byOutcome[item.outcome] = byOutcome[item.outcome] or {}
      table.insert(byOutcome[item.outcome], item.uuid)
    end
  end
  for outcome, uuids in pairs(byOutcome) do
    table.insert(queue, function() return { commands.delete(uuids, outcome) } end)
  end
end

local pump

refresh = function()
  if refreshing or busy then
    refreshQueued = true
    return
  end
  refreshing = true
  run(commands.export(), function(result)
    refreshing = false
    local ok, tasks = pcall(noctalia.json.decode, result.stdout or "")
    if result.exitCode ~= 0 or result.stdoutTruncated or not ok or type(tasks) ~= "table" then
      publishError("Could not read TaskWarrior: " .. noctalia.string.trim(result.stderr or "bad output"))
    else
      publishError(nil)
      local now = os.time()
      local cfg = config()
      local dirty = markSeen((model.logicalDay(now, cfg.dayStart)))
      local snap, stale, promoted = model.build(tasks, now, cfg, store)
      if not samePromotions(store.promoted, promoted) then
        store.promoted = promoted
        dirty = true
      end
      if dirty then saveStore() end
      snapshot = snap
      noctalia.state.set("snapshot", snap)
      closeStale(stale)
    end
    if refreshQueued then
      refreshQueued = false
      if #queue == 0 then refresh() end
    end
    pump()
  end)
end

-- Runs a job's commands in order and stops at the first failure.
local function runJob(argvs, index)
  local argv = argvs[index]
  if not argv then
    busy = false
    refresh()
    return
  end
  run(argv, function(result)
    if result.exitCode ~= 0 then
      noctalia.log(`board: task failed: {result.stderr}`)
      noctalia.notifyError("Goal not saved", noctalia.string.trim(result.stderr or ""))
      busy = false
      refresh()
      return
    end
    runJob(argvs, index + 1)
  end)
end

pump = function()
  if busy or refreshing or #queue == 0 then return end
  busy = true
  runJob(table.remove(queue, 1)(), 1)
end

-- ── Commands from the panel ──────────────────────────────────────────────

-- A planned weekly goal is in two sections, so the panel says which was used.
local function find(uuid, wanted)
  if not snapshot then return nil end
  for _, row in ipairs(if wanted then snapshot[wanted] or {} else {}) do
    if row.uuid == uuid then return row, wanted end
  end
  for _, section in ipairs({ "yesterday", "today", "deadlines", "tomorrow", "week", "month", "later" }) do
    for _, row in ipairs(snapshot[section]) do
      if row.uuid == uuid then return row, section end
    end
  end
  return nil
end

-- Open copies of a habit; the template alone does not take them with it.
local function habitCopies(parent)
  local uuids = { parent }
  for _, section in ipairs({ "yesterday", "today" }) do
    for _, row in ipairs(snapshot[section]) do
      if row.parent == parent and not row.done then table.insert(uuids, row.uuid) end
    end
  end
  return uuids
end

local function plan(cmd, today)
  if cmd.op == "add" then
    local goal = model.parseAdd(cmd.text, cmd.scope, today)
    return goal and { commands.add(goal, today) }
  elseif cmd.op == "addList" then
    local argvs = {}
    for _, line in ipairs(model.parseList(cmd.text)) do
      local goal = model.parseAdd(line, cmd.scope, today)
      if goal then table.insert(argvs, commands.add(goal, today)) end
    end
    return argvs
  end

  local row, section = find(cmd.uuid, cmd.section)
  if not row then return nil end

  if cmd.op == "toggle" then
    if row.done then
      return { commands.reopen(row.uuid, if row.target and row.count >= row.target then row.target - 1 else nil) }
    end
    return { commands.done(row.uuid, row.target) }
  elseif cmd.op == "count" then
    local count = math.max(0, row.count + cmd.delta)
    if row.target and count >= row.target then return { commands.done(row.uuid, count) } end
    if row.done then return { commands.reopen(row.uuid, count) } end
    return { commands.count(row.uuid, count) }
  elseif cmd.op == "move" then
    if row.monthly then return nil end
    local listed = section == "week" or section == "deadlines"
    local slips = if listed then row.savedSlips else row.slips
    -- Pushing today's goal onwards counts as one slip; planning ahead does not.
    if listed and cmd.scope == "tomorrow" and row.planned and row.planned <= today then
      slips += today - row.planned + 1
    elseif section == "today" and cmd.scope ~= "today" then
      slips += 1
    end
    if cmd.scope == "week" and not row.weekly and not row.deadline then
      return { commands.makeWeekly(row.uuid, today, slips) }
    end
    local day = if cmd.scope == "week" then nil elseif cmd.scope == "tomorrow" then today + 1 else today
    return { commands.schedule(row.uuid, day, slips) }
  elseif cmd.op == "star" then
    return { commands.star(row.uuid, not row.priority) }
  elseif cmd.op == "skip" then
    return { commands.delete({ row.uuid }, "skipped") }
  elseif cmd.op == "drop" then
    if row.habit then return { commands.delete(habitCopies(row.parent)) } end
    return { commands.delete({ row.uuid }) }
  elseif cmd.op == "change" then
    -- Rename and/or do a habit less often. A changed habit starts with a clean
    -- slate, so it is stored as a new one and the old history stays intact.
    local text = noctalia.string.trim(cmd.text or row.text)
    if text == "" then return nil end
    if row.habit then
      return {
        commands.add({ scope = "habit", text = text, recur = cmd.recur or row.recur, priority = row.priority,
          entry = row.entry }, today),
        commands.delete(habitCopies(row.parent)),
      }
    end
    return { commands.rename(row.uuid, text, if cmd.fresh then today else nil) }
  end
  return nil
end

local function handle(cmd)
  if type(cmd) ~= "table" then return end
  if cmd.op == "refresh" then
    refresh()
    return
  end
  local today = model.logicalDay(os.time(), config().dayStart)
  -- Resolved when it runs, so quick repeated clicks each see the last result.
  table.insert(queue, function() return plan(cmd, today) or {} end)
  pump()
end

noctalia.state.watch("command", handle)

-- From scripts or keybinds:
--   noctalia msg plugin daya/board:service all add "t Call the bank"
--   noctalia msg plugin daya/board:service all add-week "one goal per line"   (or add-month)
--   noctalia msg plugin daya/board:service all cmd '{"op":"toggle","uuid":"…"}'
function onIpc(event, payload)
  if event == "add" then
    handle({ op = "add", text = payload, scope = "today" })
  elseif event == "add-week" then
    handle({ op = "addList", text = payload, scope = "week" })
  elseif event == "add-month" then
    handle({ op = "addList", text = payload, scope = "month" })
  elseif event == "refresh" then
    handle({ op = "refresh" })
  elseif event == "cmd" then
    local ok, cmd = pcall(noctalia.json.decode, payload or "")
    if ok then handle(cmd) end
  end
end

-- ── Reminders ────────────────────────────────────────────────────────────

-- Shows a reminder once `markSent` has recorded it. Held back, not lost,
-- while Do Not Disturb is on.
-- It stays on screen until closed; a newer one of the same kind replaces it.
local shown = {} -- kind -> { id }

local function showSticky(message, label, kind)
  local previous = shown[kind]
  local mine = { id = nil }
  shown[kind] = mine
  local started = noctalia.runStream(commands.notify(message, label, previous and previous.id), function(line)
    line = noctalia.string.trim(line)
    if not mine.id and tonumber(line) then
      mine.id = tonumber(line)
    elseif (line == "open" or line == "default") and shown[kind] == mine then
      noctalia.state.set("open_scope", message.context)
      noctalia.togglePanel("daya/board:tasks")
    end
  end)
  if not started then noctalia.notify(message.title, message.body) end
end

local function deliver(message, label, kind, isSent, markSent)
  noctalia.runAsync({ "noctalia", "msg", "notification-dnd-status" }, function(result)
    if noctalia.string.trim(result.stdout or "") == "on" or isSent() then return end
    markSent()
    saveStore()
    showSticky(message, label, kind)
  end)
end

local function remind()
  if not snapshot or away or not noctalia.getConfig("reminders") then return end
  local cfg = config()
  local now = os.time()

  local alert, due = model.deadlineAlert(now, snapshot, store.warned)
  if alert then
    deliver(alert, "Open", due.uuid, function() return store.warned[due.uuid] == due.deadline end, function()
      local kept = { [due.uuid] = due.deadline }
      for _, row in ipairs(snapshot.deadlines) do kept[row.uuid] = kept[row.uuid] or store.warned[row.uuid] end
      store.warned = kept
    end)
    return
  end

  local slot, key = model.currentSlot(now, cfg)
  if not slot or key == store.fired then return end
  if snapshot.day ~= (model.logicalDay(now, cfg.dayStart)) then
    refresh()
    return
  end
  local message = model.reminder(slot, snapshot)
  if not message then
    -- Nothing to say now; stays quiet for this slot.
    store.fired = key
    saveStore()
    return
  end
  deliver(message, if message.context ~= "today" then "Plan" else "Open", "daily",
    function() return store.fired == key end, function() store.fired = key end)
end

-- Reminders wait until you are back at the keyboard.
noctalia.idle.watch(AWAY_SECONDS, function(idle)
  away = idle
  if not idle then remind() end
end, { ignoreInhibitors = true })

function onResume()
  refresh()
end

function onConfigChanged()
  refresh()
end

function update()
  ticks += 1
  if ticks % REFRESH_TICKS == 0 then refresh() end
  remind()
end

loadStore()
noctalia.setUpdateInterval(TICK_MS)
refresh()
