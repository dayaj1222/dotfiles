--!nonstrict
-- Pure: builds TaskWarrior argument lists. Always argv arrays, never a shell
-- string, and user text always follows "--" so it is taken literally.

local model = require("./model.luau")

local M = {}

-- The custom fields are also in taskrc, but passing them here means a missing
-- config can never turn "goal_done:3" into part of a task's name.
local BASE = {
  "task", "rc.hooks=0", "rc.confirmation=no", "rc.recurrence.confirmation=no", "rc.bulk=0",
  "rc.uda.goal_target.type=numeric", "rc.uda.goal_done.type=numeric",
  "rc.uda.goal_slips.type=numeric", "rc.uda.goal_outcome.type=string",
}

local function cmd(verbose, ...)
  local argv = table.clone(BASE)
  table.insert(argv, "rc.verbose=" .. verbose)
  for _, part in ipairs({ ... }) do table.insert(argv, part) end
  return argv
end

function M.export()
  return cmd("nothing", "rc.json.array=on",
    "(", "status:pending", "or", "status:waiting", "or", "status:recurring", "or", "modified.after:now-45d", ")",
    "export")
end

local function dayFor(scope, today)
  if scope == "tomorrow" then return today + 1 end
  if scope == "week" then return model.weekTarget(today) end
  if scope == "month" then return model.monthTarget(today) end
  return today
end

local function scheduledArg(day)
  return if day then (model.dueArg(day):gsub("^due:", "scheduled:")) else "scheduled:"
end

function M.add(goal, today)
  local argv = cmd("new-uuid", "add")
  if goal.due then
    -- A deadline is only a deadline; the day to work on it is chosen later.
    table.insert(argv, "due:" .. goal.due)
    goal = table.clone(goal)
    goal.scope = "deadline"
  elseif goal.scope == "week" or goal.scope == "month" or goal.scope == "habit" then
    table.insert(argv, model.dueArg(dayFor(goal.scope, today)))
  else
    table.insert(argv, scheduledArg(dayFor(goal.scope, today)))
  end
  if goal.scope == "week" then table.insert(argv, "+week") end
  if goal.scope == "month" then table.insert(argv, "+month") end
  if goal.scope == "habit" then
    table.insert(argv, "+habit")
    table.insert(argv, "recur:" .. (goal.recur or "daily"))
  end
  if goal.entry and goal.entry ~= "" then table.insert(argv, "entry:" .. goal.entry) end
  if goal.target then table.insert(argv, `goal_target:{goal.target}`) end
  if goal.priority then table.insert(argv, "priority:H") end
  table.insert(argv, "--")
  table.insert(argv, goal.text)
  return argv
end

function M.done(uuid, count)
  local argv = cmd("nothing", uuid, "done")
  if count then table.insert(argv, `goal_done:{count}`) end
  return argv
end

function M.reopen(uuid, count)
  local argv = cmd("nothing", uuid, "modify", "status:pending", "end:")
  if count then table.insert(argv, `goal_done:{count}`) end
  return argv
end

function M.count(uuid, count)
  return cmd("nothing", uuid, "modify", `goal_done:{count}`)
end

-- Turn a plain goal into a weekly one.
function M.makeWeekly(uuid, today, slips)
  return cmd("nothing", uuid, "modify", model.dueArg(dayFor("week", today)), "scheduled:", "+week", `goal_slips:{slips}`)
end

-- Plan something for a day (nil = no day yet). Never touches the deadline.
-- slips: running total, so pushing something back every night still adds up.
function M.schedule(uuid, day, slips)
  return cmd("nothing", uuid, "modify",
    scheduledArg(day), `goal_slips:{slips}`)
end

function M.star(uuid, on)
  return cmd("nothing", uuid, "modify", if on then "priority:H" else "priority:")
end

-- freshDay: also forget earlier slips and plan it for that day.
function M.rename(uuid, text, freshDay)
  if freshDay then
    return cmd("nothing", uuid, "modify", "goal_slips:", scheduledArg(freshDay), "--", text)
  end
  return cmd("nothing", uuid, "modify", "--", text)
end

function M.delete(uuids, outcome)
  local argv = cmd("nothing")
  for _, uuid in ipairs(uuids) do table.insert(argv, uuid) end
  table.insert(argv, "delete")
  if outcome then table.insert(argv, "goal_outcome:" .. outcome) end
  return argv
end

local function quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

-- A notification that stays until it is closed (timeout 0). Prints its id, then
-- the action when one is clicked. This one is a shell string because
-- noctalia.runStream takes nothing else, so every value is quoted.
function M.notify(message, label, replaceId)
  local parts = { "exec notify-send -a Board -t 0 -p",
    "-A default=Open", "-A " .. quote("open=" .. label) }
  if replaceId then table.insert(parts, "-r " .. replaceId) end
  table.insert(parts, "-- " .. quote(message.title) .. " " .. quote(message.body))
  return table.concat(parts, " ")
end

return M
