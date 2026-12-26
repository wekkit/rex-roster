-- rex-roster: every pane, and what its agent does, in a small floating list, in every tab, that folds to a strip.
--   view.lua   what it shows and where    panes.lua  opening and sizing its panes
--   block.lua  the live list              agents.lua what runs in each pane
--   test.lua   tests for view.lua

local panes = require("rex-roster.panes")
local view = require("rex-roster.view")

local M = {}

local function rosters(tabs)
  local found = {}
  for _, tab in ipairs(tabs) do
    local roster = panes.inspect(tab.window).roster
    if roster then found[#found + 1] = { session_id = tab.session_id, block_id = roster } end
  end
  return found
end

-- Opens one roster here. Once it runs, it opens the others (block.lua).
local function show(ctx, tabs)
  local settings = panes.settings()
  settings.on, settings.times = true, settings.times + 1
  panes.save(settings)
  for _, tab in ipairs(tabs) do
    if tab.session_id == (ctx.session_id or tab.session_id) then
      local done, problem = panes.open(tab.session_id, tab.window, settings)
      if not done then error(problem, 0) end
      return
    end
  end
end

function M.fold(ctx)
  local tabs = panes.tabs()
  local open = rosters(tabs)[1]
  if not open then return show(ctx, tabs) end
  open.folded = not panes.settings().folded
  local done, problem = rex.block.call(panes.CREATOR, "set_folded", open)
  if not done then error(problem, 0) end
end

function M.toggle(ctx)
  local tabs = panes.tabs()
  local open = rosters(tabs)
  if #open == 0 then return show(ctx, tabs) end
  local settings = panes.settings()
  settings.on = false
  panes.save(settings)
  for _, roster in ipairs(open) do rex.call("block.close", roster) end
end

function M.focus(ctx, by)
  local shown, problem = rex.session.view{ session_id = ctx.session_id }
  if not shown then error(problem, 0) end
  for _, window in ipairs(shown.windows) do
    if window.window_id == shown.active_window_id then
      local block_id = view.neighbor(window, panes.inspect(window).roster, by)
      if block_id then rex.session.focus_block{ session_id = ctx.session_id, block_id = block_id } end
    end
  end
end

function M.setup(bind)
  if not rex.plugin then return end -- Lua blocks need Rex Server 1.1
  rex.plugin{ name = "rex-roster", module = "rex-roster.block" }
  rex.action{
    name = "rex_roster_fold", title = "Rex Roster: Fold or Unfold", keywords = "roster sidebar agents herdr strip collapse",
    run = M.fold,
  }
  rex.action{
    name = "rex_roster_toggle", title = "Rex Roster: Show or Hide in Every Tab", keywords = "roster sidebar agents herdr on off",
    run = M.toggle,
  }
  bind("a", "rex_roster_fold")
  -- Rex's own cmd+] and cmd+[ also stop at the roster.
  rex.action{ name = "rex_roster_next_pane", title = "Rex Roster: Focus Next Pane", run = function(ctx) M.focus(ctx, 1) end }
  rex.action{ name = "rex_roster_previous_pane", title = "Rex Roster: Focus Previous Pane", run = function(ctx) M.focus(ctx, -1) end }
  rex.bind("cmd+]", "rex_roster_next_pane")
  rex.bind("cmd+[", "rex_roster_previous_pane")
end

return M
