--!nonstrict
-- The goals panel. Shows the service's snapshot; every change is a command.

local model = require("./lib/model.luau")

local SCOPES = { "today", "tomorrow", "week", "month" }
local SCOPE_LABELS = { today = "Today", tomorrow = "Tomorrow", week = "Week", month = "Month" }

local scope = "today"
local draft = ""
local inputRev = 0
local expanded = nil -- slot (section-uuid) of the row showing its actions
local editing = nil -- { slot, fresh } while renaming
local showLater = false
local showHelp = false
local folded = {} -- topics folded away, by section-topic
local lastPaste = nil -- first line of the list just added, so it is offered once
local seq = 0
local isOpen = false
local today = nil

local render

local function send(cmd)
  seq += 1
  cmd.seq = `{noctalia.nowMs()}-{seq}` -- makes every command a new value
  noctalia.state.set("command", cmd)
end

local function act(cmd)
  expanded, editing = nil, nil
  send(cmd)
  render()
end

-- ── Rows ─────────────────────────────────────────────────────────────────

local function smallButton(key, text, onClick, variant)
  return ui.button({
    key = key, text = text, fontSize = 12, controlSize = "sm",
    variant = variant or "outline", onClick = onClick,
  })
end

local function actionBar(row, section, slot)
  local id = row.uuid
  local buttons = {}
  local function add(name, text, onClick, variant)
    table.insert(buttons, smallButton(`{name}-{slot}`, text, onClick, variant))
  end
  if not row.habit then
    if section ~= "today" and section ~= "yesterday" and section ~= "month" then
      add("today", "Today", function() act({ op = "move", uuid = id, section = section, scope = "today" }) end)
    end
    if section ~= "tomorrow" and section ~= "month" then
      add("tomorrow", "Tomorrow", function() act({ op = "move", uuid = id, section = section, scope = "tomorrow" }) end)
    end
    local listed = row.weekly or row.deadline ~= nil
    if section ~= "month" and (not listed or row.planned) then
      add("week", if listed then "Not yet" else "Week", function() act({ op = "move", uuid = id, section = section, scope = "week" }) end)
    end
    add("star", if row.priority then "Unstar" else "Star", function() act({ op = "star", uuid = id, section = section }) end)
  else
    add("skip", "Skip this day", function() act({ op = "skip", uuid = id, section = section }) end)
  end
  add("rename", "Rename", function()
    expanded, editing = nil, { slot = slot, fresh = false }
    render()
  end)
  add("drop", if row.habit then "Drop habit" else "Delete", function() act({ op = "drop", uuid = id, section = section }) end, "destructive")
  return ui.row({ key = "actions-" .. slot, gap = 6, align = "center", justify = "end" }, buttons)
end

local function suggestion(row, section, slot)
  local id = row.uuid
  local buttons = {
    smallButton("smaller-" .. slot, "Make it smaller", function()
      editing = { slot = slot, fresh = true }
      render()
    end),
  }
  if row.habit and row.recur == "daily" then
    table.insert(buttons, smallButton("less-" .. slot, "Every other day", function()
      act({ op = "change", uuid = id, section = section, recur = "2d" })
    end))
  end
  table.insert(buttons, smallButton("letgo-" .. slot, "Drop it", function() act({ op = "drop", uuid = id, section = section }) end))
  return ui.column({
    key = "suggest-" .. slot, gap = 6, padding = 10, radius = 10, fill = "surface_variant/0.5",
  }, {
    ui.label({ text = "This one keeps slipping. Make it easier?", fontSize = 12, color = "on_surface_variant" }),
    ui.row({ gap = 6 }, buttons),
  })
end

-- The small tag beside a goal: red when urgent, accent for today or slipping.
local function noteTag(note, row)
  local tone = if row.done then nil
    elseif row.urgent then "error"
    elseif row.promoted or note == "today" then "primary"
    else nil
  return ui.row({
    paddingH = 8, paddingV = 2, radius = 8, align = "center",
    fill = if tone then tone .. "/0.18" else "on_surface/0.1",
  }, {
    ui.label({ text = note, fontSize = 12, fontWeight = "medium", maxLines = 1, color = tone or "on_surface" }),
  })
end

local function goalRow(row, section, title)
  local id = row.uuid
  local slot = section .. "-" .. id
  if editing and editing.slot == slot then
    local fresh = editing.fresh
    return ui.input({
      key = `edit-{slot}-{fresh}`, value = row.text, focus = true, selectAll = true,
      onSubmit = function(value) act({ op = "change", uuid = id, section = section, text = value, fresh = fresh }) end,
    })
  end

  local muted = row.done
  local children = {
    ui.button({
      key = "check-" .. slot,
      glyph = if row.done then "square-check" else "square",
      variant = "ghost", controlSize = "sm",
      onClick = function() act({ op = "toggle", uuid = id, section = section }) end,
    }),
  }
  if row.priority and not row.done then
    table.insert(children, ui.glyph({ name = "star", size = 13, color = "primary" }))
  end
  table.insert(children, ui.label({
    text = title or row.text, flexGrow = 1, maxLines = 2,
    color = if muted then "on_surface_variant" else "on_surface",
    fontWeight = if row.promoted and not row.done then "bold" else "normal",
  }))
  local note = model.note(row, section, today)
  -- Under Completed, tell yesterday's habit from today's.
  if row.done and section == "yesterday" then note = "yesterday" end
  if note then
    table.insert(children, noteTag(note, row))
  end
  if row.target then
    table.insert(children, ui.label({
      text = `{row.count}/{row.target}`, fontSize = 13, fontWeight = "medium", maxLines = 1,
      color = if row.done then "primary" else "on_surface",
    }))
    if row.count > 0 then
      table.insert(children, ui.button({
        key = "minus-" .. slot, glyph = "minus", variant = "ghost", controlSize = "sm",
        onClick = function() send({ op = "count", uuid = id, section = section, delta = -1 }) end,
      }))
    end
    if not row.done then
      table.insert(children, ui.button({
        key = "plus-" .. slot, glyph = "plus", variant = "ghost", controlSize = "sm",
        onClick = function() send({ op = "count", uuid = id, section = section, delta = 1 }) end,
      }))
    end
  end
  local nextDay = (today or 0) + 1
  if (section == "week" or section == "deadlines") and not row.done and row.planned ~= nextDay
    and not (row.dueDay and row.dueDay <= nextDay) then
    table.insert(children, ui.button({
      key = "plan-" .. slot, glyph = "arrow-right", variant = "ghost", controlSize = "sm",
      tooltip = "Do tomorrow",
      onClick = function() act({ op = "move", uuid = id, section = section, scope = "tomorrow" }) end,
    }))
  end
  if not row.done then
    table.insert(children, ui.button({
      key = "more-" .. slot, glyph = "dots", variant = "ghost", controlSize = "sm",
      selected = expanded == slot,
      onClick = function()
        expanded = if expanded == slot then nil else slot
        render()
      end,
    }))
  end

  local parts = { ui.row({ key = "line-" .. slot, gap = 6, align = "center" }, children) }
  if row.target and not row.done then
    table.insert(parts, ui.progress({ progress = math.min(1, row.count / row.target), height = 4 }))
  end
  if row.suggest then table.insert(parts, suggestion(row, section, slot)) end
  if expanded == slot then table.insert(parts, actionBar(row, section, slot)) end
  return ui.column({ key = "goal-" .. slot, gap = 4 }, parts)
end

-- ── Sections ─────────────────────────────────────────────────────────────

local function heading(text, detail)
  return ui.row({ align = "center" }, {
    ui.label({ text = text, fontSize = 12, fontWeight = "bold", color = "primary", flexGrow = 1 }),
    ui.label({ text = detail or "", fontSize = 12, color = "on_surface_variant" }),
  })
end

-- One level below a section heading: muted, indented, and its goals further in.
local function topicGroup(slot, name, count, goals)
  local shut = folded[slot]
  local parts = {
    ui.row({
      key = "topic-" .. slot, gap = 6, align = "center", paddingH = 8, paddingV = 3,
      onClick = function()
        folded[slot] = not folded[slot] or nil
        render()
      end,
    }, {
      ui.glyph({ name = if shut then "chevron-right" else "chevron-down", size = 14, color = "on_surface_variant" }),
      ui.label({ text = name, fontSize = 13, fontWeight = "semibold", maxLines = 1, color = "on_surface_variant", flexGrow = 1 }),
      ui.label({ text = `{count.done}/{count.total}`, fontSize = 12, color = "on_surface_variant" }),
    }),
  }
  if not shut then
    table.insert(parts, ui.row({ key = "goals-" .. slot }, {
      ui.column({ width = 18, minWidth = 18 }, {}),
      ui.column({ gap = 4, flexGrow = 1 }, goals),
    }))
  end
  return ui.column({ key = "group-" .. slot, gap = 2 }, parts)
end

-- Week and month: open goals under their topic ("ML - Read" is "Read" under ML).
-- The model already put the rows in topic order.
local function topicRows(children, rows, key)
  local groups, order, any = {}, {}, false
  for _, row in ipairs(rows) do
    local topic = row.topicKey or ""
    local group = groups[topic]
    if not group then
      group = { name = row.topic or "Other", count = { done = 0, total = 0 }, goals = {} }
      groups[topic] = group
      table.insert(order, topic)
    end
    group.count.total += 1
    if row.done then
      group.count.done += 1
    else
      if row.topicKey then any = true end
      table.insert(group.goals, goalRow(row, key, row.title))
    end
  end
  for _, topic in ipairs(order) do
    local group = groups[topic]
    if #group.goals == 0 then continue end
    if any then
      table.insert(children, topicGroup(`{key}-{topic}`, group.name, group.count, group.goals))
    else -- nothing has a topic: a plain list
      for _, node in ipairs(group.goals) do table.insert(children, node) end
    end
  end
end

-- Shows the open rows. Ticked ones go to `completed` with the section they came
-- from, because commands need it.
local function section(out, completed, key, title, detail, rows, empty)
  local children = { heading(title, detail) }
  for _, row in ipairs(rows) do
    if row.done then
      table.insert(completed, { row = row, key = key })
    elseif key ~= "week" and key ~= "month" then
      table.insert(children, goalRow(row, key))
    end
  end
  if key == "week" or key == "month" then topicRows(children, rows, key) end
  if #children == 1 then
    if not empty then return end
    table.insert(children, ui.label({
      text = if #rows > 0 then "All done." else empty, fontSize = 13, color = "on_surface_variant",
    }))
  end
  table.insert(out, ui.column({ key = "section-" .. key, gap = 4 }, children))
end

local function completedSection(out, completed)
  if #completed == 0 then return end
  local children = { heading("COMPLETED", tostring(#completed)) }
  for _, item in ipairs(completed) do table.insert(children, goalRow(item.row, item.key)) end
  table.insert(out, ui.column({ key = "section-completed", gap = 4 }, children))
end

local function plural(n, word)
  return `{n} {word}{if n == 1 then "" else "s"}`
end

local function openCount(rows)
  local n = 0
  for _, row in ipairs(rows) do
    if not row.done then n += 1 end
  end
  return n
end

-- Open goals per tab, so what is on the other tabs is not forgotten.
local function tabLabel(name, snap)
  local n = 0
  if snap then
    n = openCount(snap[name])
    if name == "week" then n += openCount(snap.deadlines) end
  end
  return if n > 0 then `{SCOPE_LABELS[name]} ({n})` else SCOPE_LABELS[name]
end

local function setScope(name)
  scope = name
  expanded, editing = nil, nil
  render()
end

-- Only what belongs to the open tab. Deadlines due today or tomorrow are also
-- in those days' lists (see model.build), so none is hidden when it matters.
local function sections(snap)
  local out, completed = {}, {}
  if scope == "today" then
    section(out, completed, "yesterday", "YESTERDAY", "did you get to these?", snap.yesterday)
    section(out, completed, "today", "TODAY", if snap.total > 0 then `{snap.done}/{snap.total}` else snap.label,
      snap.today, "Nothing planned. Add one thing that matters.")
  elseif scope == "tomorrow" then
    local habits = if snap.habitsTomorrow > 0 then `+ {plural(snap.habitsTomorrow, "habit")}` else ""
    section(out, completed, "tomorrow", "TOMORROW", habits, snap.tomorrow, "Nothing yet. What matters tomorrow?")
  elseif scope == "month" then
    section(out, completed, "month", "THIS MONTH", plural(snap.monthDaysLeft, "day") .. " left", snap.month,
      "No monthly goals yet. Pick 2 to 4 outcomes.")
  else
    section(out, completed, "week", "THIS WEEK", if snap.daysLeft == 1 then "last day" else `{snap.daysLeft} days left`,
      snap.week, "No weekly goals yet.")
    section(out, completed, "deadlines", "DEADLINES", "", snap.deadlines)
    if #snap.later > 0 then
      if showLater then
        section(out, completed, "later", "LATER", "", snap.later)
      end
      table.insert(out, ui.button({
        key = "later-toggle", variant = "ghost", controlSize = "sm", fontSize = 12, contentAlign = "start",
        text = if showLater then "Hide later" else `Later ({#snap.later})`,
        onClick = function()
          showLater = not showLater
          render()
        end,
      }))
    end
  end
  completedSection(out, completed)
  return out
end

-- ── Help ─────────────────────────────────────────────────────────────────

local function toggleHelp()
  showHelp = not showHelp
  inputRev += 1 -- focus the add box again when coming back
  render()
end

local function helpGroup(title, rows)
  local children = { heading(title) }
  for _, row in ipairs(rows) do
    table.insert(children, ui.row({ gap = 12, align = "start" }, {
      ui.column({ width = 145, minWidth = 145 }, {
        ui.label({ text = row[1], fontSize = 13, color = "on_surface" }),
      }),
      ui.label({ text = row[2], flexGrow = 1, fontSize = 13, maxLines = 3, color = "on_surface_variant" }),
    }))
  end
  return ui.column({ gap = 6 }, children)
end

local function helpView()
  local function time(key)
    local value = noctalia.string.trim(noctalia.getConfig(key) or "")
    return if value == "" then "off" else value
  end
  return ui.column({ flexGrow = 1, gap = 14 }, {
    ui.row({ align = "center" }, {
      ui.label({ text = "Help", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
      ui.button({ key = "help-back", text = "Back", variant = "outline", controlSize = "sm", onClick = toggleHelp }),
    }),
    ui.scroll({ key = "help", flexGrow = 1, gap = 16 }, {
      helpGroup("KEYS", {
        { "Super+G", "Open or close this panel" },
        { "Enter", "Add the goal" },
        { "Ctrl+Tab", "Switch Today / Tomorrow / Week / Month" },
        { "F1, or ? and Enter", "Show this help" },
        { "Escape", "Close" },
      }),
      helpGroup("ADDING", {
        { "t Pack bag", "For tomorrow" },
        { "w Revise 5 problems", "For this week" },
        { "m Solve DP /40", "For the month. In its last 5 days: next month" },
        { "d Read 10 pages", "Habit, every day" },
        { "DSA problems /20", "Counter up to 20" },
        { "Call the bank !", "Starred" },
        { "ML - Read paper", "Topic before the first dash. Groups Week and Month" },
        { "Essay @fri", "Deadline, end of Friday" },
        { "Essay @30dec 17:00", "Deadline with a time. Also @30/12, @tomorrow" },
        { "A copied list", "Choose Week or Month to add every line at once" },
      }),
      helpGroup("BUTTONS", {
        { "→", "Do it tomorrow. It stays in its own list too" },
        { "Topic name", "Fold or unfold its goals" },
        { "+  −", "Count up or down" },
        { "⋯", "Move, star, rename, skip or delete" },
      }),
      helpGroup("GOOD TO KNOW", {
        { "Tabs", "Each shows its own goals; the number is how many are open" },
        { "Completed", "Ticked goals, at the bottom of their tab. Untick to undo" },
        { "Deadlines, Later", "On the Week tab. Due today or tomorrow: on that day too" },
        { "Sunday", "Weekly goals you add are for the coming week" },
        { "Not finished?", "It carries over to the next day by itself" },
        { "Missed a habit?", "Tick it on the Today tab the day after" },
        { "Bold, at the top", "Missed or carried over 3 or more times" },
        { "Reminders", `{time("morning")}, {time("evening")}, {time("night")}, and 3 hours before a deadline` },
      }),
    }),
  })
end

local function addBox(snap)
  local options = {}
  for _, name in ipairs(SCOPES) do table.insert(options, { label = tabLabel(name, snap), value = name }) end
  -- A copied list of steps can be added in one go.
  local paste = nil
  if scope == "week" or scope == "month" then
    local target = scope
    local where = if scope == "month" and today then ` to {model.monthName(model.monthTarget(today))}` else ""
    local lines = model.parseList(noctalia.clipboardText())
    if #lines >= 2 and #lines <= 20 and lines[1] ~= lastPaste then
      paste = ui.button({
        key = "paste", glyph = "clipboard", text = `Add {#lines} copied lines{where}, from "{lines[1]:sub(1, 30)}"`,
        variant = "outline", controlSize = "sm", fontSize = 12,
        onClick = function()
          lastPaste = lines[1]
          act({ op = "addList", text = table.concat(lines, "\n"), scope = target })
        end,
      })
    end
  end
  local input = ui.input({
      key = "add-" .. inputRev, value = draft, focus = true, flexGrow = 1,
      placeholder = if scope == "month"
          then `Goal for {if today then model.monthName(model.monthTarget(today)) else "the month"}, e.g. Solve DP problems /40`
        elseif scope == "week" then "Add a weekly goal, e.g. DSA problems /20"
        else `Add a goal for {scope}, or a deadline: Essay @fri 17:00`,
      onChange = function(value) draft = value end,
      onSubmit = function(value)
        if noctalia.string.trim(value) == "?" then
          draft = ""
          toggleHelp()
          return
        end
        if not model.parseAdd(value, scope) then return end
        send({ op = "add", text = value, scope = scope })
        draft = ""
        inputRev += 1 -- a fresh, focused input, ready for the next one
        render()
      end,
    })
  return ui.column({ gap = 8 }, {
    ui.row({ gap = 6, align = "center" }, {
      input,
      ui.button({ key = "help-open", glyph = "help", variant = "ghost", tooltip = "Help (F1)", onClick = toggleHelp }),
    }),
    ui.segmented({
      options = options,
      selectedIndex = table.find(SCOPES, scope) - 1,
      onChange = function(index)
        setScope(SCOPES[(tonumber(index) or 0) + 1] or "today")
      end,
    }),
    paste,
  })
end

render = function()
  if not isOpen then return end
  if showHelp then
    panel.render(helpView())
    return
  end
  local snap = noctalia.state.get("snapshot")
  local err = noctalia.state.get("error")
  today = snap and snap.day
  local body = {}
  if err and err ~= "" then
    table.insert(body, ui.label({ text = err, color = "error", maxLines = 4 }))
  end
  if snap then
    for _, node in ipairs(sections(snap)) do table.insert(body, node) end
  elseif #body == 0 then
    table.insert(body, ui.label({ text = "Loading…", color = "on_surface_variant" }))
  end
  panel.render(ui.column({ flexGrow = 1, gap = 14 }, {
    addBox(snap),
    ui.scroll({ key = "list-" .. scope, flexGrow = 1, gap = 14 }, body),
  }))
end

function onOpen(context)
  isOpen = true
  expanded, editing, showLater = nil, nil, false
  showHelp = context == "help"
  local snap = noctalia.state.get("snapshot")
  local wanted = noctalia.state.get("open_scope")
  noctalia.state.set("open_scope", "")
  if table.find(SCOPES, context or "") then wanted = context end
  scope = if table.find(SCOPES, wanted or "") then wanted
    elseif snap and snap.evening then "tomorrow"
    else "today"
  inputRev += 1
  render()
  send({ op = "refresh" })
end

function onClose()
  isOpen = false
end

function onKey(chord, pressed)
  if chord == "F1" and pressed then
    toggleHelp()
  elseif chord == "ctrl+Tab" and pressed and not showHelp then
    setScope(SCOPES[table.find(SCOPES, scope) % #SCOPES + 1])
  end
end

noctalia.state.watch("snapshot", function() render() end)
noctalia.state.watch("error", function() render() end)
