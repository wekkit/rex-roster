-- rex-roster: every pane, and what its agent does, in a small floating list, in every tab, that folds to a strip.
--   view.lua   what it shows and where    panes.lua  opening and sizing its panes
--   block.lua  the live list              agents.lua what runs in each pane
--   test.lua   the tests

local NAME = ... -- how your config loads this folder, such as "plugins.rex-roster"
local panes = require(NAME .. ".panes")
local view = require(NAME .. ".view")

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

local COLOURS = { blue = true, dim = true, green = true, red = true, text = true, yellow = true }
local function check_icons(icons)
  for label, icon in pairs(icons or {}) do
    if type(icon) ~= "table" or type(icon.mark) ~= "string" or not COLOURS[icon.colour] then
      error("rex-roster: icons." .. label .. " needs a mark and a colour: blue, dim, green, red, text or yellow", 0)
    end
  end
  return icons
end

local function bind(keys, action)
  for _, key in ipairs(type(keys) == "table" and keys or { keys }) do rex.bind(key, action) end
end

-- Options. The first three are each a key or a list of keys, and none is bound by default:
--   key            shows the list, then folds and unfolds it
--   next_pane      goes to the next pane, but never to the list
--   previous_pane  goes to the previous pane, but never to the list
--   icons          marks for programs, by the label of their pane: { logs = { mark = "≡", colour = "yellow" } }
function M.setup(options)
  options = options or {}
  if not rex.plugin then return end -- Lua blocks need Rex Server 1.1
  rex.plugin{ name = "rex-roster", module = NAME .. ".block", settings = { module = NAME, icons = check_icons(options.icons) } }
  rex.action{
    name = "rex_roster_fold", title = "Rex Roster: Fold or Unfold", keywords = "roster sidebar agents herdr strip collapse",
    run = M.fold,
  }
  rex.action{
    name = "rex_roster_toggle", title = "Rex Roster: Show or Hide in Every Tab", keywords = "roster sidebar agents herdr on off",
    run = M.toggle,
  }
  -- Rex's own next and previous pane also stop at the list.
  rex.action{ name = "rex_roster_next_pane", title = "Rex Roster: Focus Next Pane", run = function(ctx) M.focus(ctx, 1) end }
  rex.action{ name = "rex_roster_previous_pane", title = "Rex Roster: Focus Previous Pane", run = function(ctx) M.focus(ctx, -1) end }
  bind(options.key, "rex_roster_fold")
  bind(options.next_pane, "rex_roster_next_pane")
  bind(options.previous_pane, "rex_roster_previous_pane")
end

return M
