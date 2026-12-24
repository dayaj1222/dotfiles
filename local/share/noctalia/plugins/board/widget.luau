--!nonstrict
-- Bar icon: today's progress in the tooltip, click opens the panel.

local function render()
  local err = noctalia.state.get("error")
  local snap = noctalia.state.get("snapshot")
  if err and err ~= "" then
    barWidget.setGlyph("alert-triangle")
    barWidget.setTooltip(err)
  elseif not snap then
    barWidget.setGlyph("checklist")
    barWidget.setTooltip("Goals")
  else
    barWidget.setGlyph("checklist")
    local text = if snap.total == 0 then "No goals today"
      elseif snap.open == 0 then "All done today"
      else `Today: {snap.done} of {snap.total} done`
    barWidget.setTooltip(text)
  end
end

noctalia.state.watch("snapshot", render)
noctalia.state.watch("error", render)

function onClick()
  noctalia.togglePanel("daya/board:tasks")
end

render()
