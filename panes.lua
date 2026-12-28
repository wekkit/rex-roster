-- Opens, closes and sizes the roster's floating panes. A Rex pane belongs to one tab, so every tab has its
-- own roster, and all of them show the same list in the same place. The actions (init.lua) and the block
-- (block.lua) run in separate Lua states and share this module and the settings file.

local view = require((...):match("^(.*)%.") .. ".view")

local TERMINAL = "com.superlogical.terminal"
local STATE = os.getenv("HOME") .. "/.local/state"
local SETTINGS = STATE .. "/rex-roster"

local M = { FLAVOR = "com.keithchia.rex-roster.list", CREATOR = "com.keithchia.rex-roster" }

-- { on, folded, place, lines, times, frame }. The place is the top left corner until you drag the roster. The lines are how
-- many the list took last, open and folded, so that a new roster opens at the right height. `times` goes up each time the rosters
-- are shown. `frame` is how many columns and rows the border, padding and header of a pane take. It depends on
-- your Rex settings and font, which Rex does not share, so the roster learns it (block.lua: learn_size).
function M.settings()
  local file = io.open(SETTINGS, "r")
  local text = file and file:read("*a")
  if file then file:close() end
  local done, saved = pcall(rex.json.decode, text or "")
  saved = done and type(saved) == "table" and saved or {}
  saved.place = saved.place or { x = 0, y = 0 }
  saved.lines, saved.times = saved.lines or { open = 5, folded = 5 }, saved.times or 0
  saved.frame = saved.frame or { columns = 3, rows = 3.6 }
  return saved
end

function M.save(settings)
  rex.fs.mkdir(STATE) -- a new Mac does not have it
  local file, problem = io.open(SETTINGS, "w")
  if not file then error(problem, 0) end
  file:write(rex.json.encode(settings) .. "\n")
  file:close()
end

-- A tab's roster with its floating layer, any extra rosters, how many other panes the tab has, and its tiled layer.
function M.inspect(window)
  local found = { others = 0, extra = {} }
  for _, layer in ipairs(window.layers) do
    if layer.kind == "tiled" then found.tiled = layer end
    for _, block in ipairs(layer.blocks) do
      if block.flavor == M.FLAVOR then
        if found.roster then
          found.extra[#found.extra + 1] = block.block_id
        else
          found.roster, found.layer = block.block_id, layer
        end
      else
        found.others = found.others + 1
        if layer.kind == "tiled" and block.creator_name == TERMINAL then found.terminal = found.terminal or block.block_id end
      end
    end
  end
  return found
end

local function find(node, block_id)
  if node.block_id == block_id then return node end
  if node.split then return find(node.split.before, block_id) or find(node.split.after, block_id) end
end

-- How big the roster should be: its columns and rows, and the shares of the tab that they and the border take.
-- Rex places a floating pane by shares, so this needs the tab's own size in cells, which comes last. It comes
-- from a terminal in the tab. Other panes do not tell their size, so without a terminal it is `tab`, which the
-- roster works out from its own pane (block.lua: learn_size), or at first a guess.
local function measure(session_id, found, settings, tab)
  local node = found.terminal and find(found.tiled.layout, found.terminal)
  -- rex.block.call and rex.session reach only the block's own session when a block runs this.
  local size = node and rex.call(TERMINAL .. ".size", { session_id = session_id, block_id = found.terminal, args = {} })
  local frame = settings.frame
  local tab_columns = size and (size.columns + frame.columns) / node.rect[3] or tab and tab.columns or 200
  local tab_rows = size and (size.rows + frame.rows) / node.rect[4] or tab and tab.rows or 50
  local columns = settings.folded and view.FOLDED or view.OPEN
  local rows = view.fitting_height(settings.folded and settings.lines.folded or settings.lines.open, settings.folded, tab_rows, frame.rows)
  return columns, rows, (columns + frame.columns) / tab_columns, (rows + frame.rows) / tab_rows, tab_columns, tab_rows, size ~= nil
end

-- Returns nil and a message if Rex refuses.
function M.open(session_id, window, settings)
  local found = M.inspect(window)
  if found.roster or found.others == 0 then return true end
  local columns, rows, width, height = measure(session_id, found, settings)
  local opened, problem = rex.call("session.new_layer", {
    session_id = session_id, window_id = window.window_id, focus = false,
    layout = rex.layout.block{ flavor = M.FLAVOR, label = "rex-roster" },
    bounds = view.bounds(settings.place, width, height),
  })
  if not opened then return nil, problem end
  -- The app decides the size of a pane that nobody owns, but only after about half a second. Until then the
  -- pane would be drawn at 80 by 24.
  rex.call("session.disown_block", { session_id = session_id, block_ids = opened.block_ids })
  rex.call(M.CREATOR .. ".resize", { session_id = session_id, block_id = opened.block_ids[1], args = { columns = columns, rows = rows } })
  return true
end

-- Puts a tab's roster in its place at its size. Returns its bounds, the columns and rows it should get, and
-- whether a terminal gave the size of the tab.
function M.arrange(session_id, found, settings, tab)
  local now = found.layer.bounds
  local columns, rows, width, height, tab_columns, tab_rows, measured = measure(session_id, found, settings, tab)
  local want = view.bounds(settings.place, width, height)
  local function off(index, cells) return math.abs(now[index] - want[index]) * cells > 0.02 end
  if off(1, tab_columns) or off(2, tab_rows) or off(3, tab_columns) or off(4, tab_rows) then
    local done = rex.call("session.resize_layer", { session_id = session_id, layer_id = found.layer.layer_id, bounds = want })
    if done then return want, columns, rows, measured end
  end
  return now, columns, rows, measured
end

-- Every tab of every session, as { session_id, window }.
function M.tabs()
  local list, problem = rex.call("session.list", {})
  if not list then error(problem, 0) end
  local tabs = {}
  for _, session in ipairs(list.sessions) do
    rex.call("session.attach", { session_id = session.session_id })
    local shown = rex.call("session.view", { session_id = session.session_id })
    for _, window in ipairs(shown and shown.windows or {}) do tabs[#tabs + 1] = { session_id = session.session_id, window = window } end
  end
  return tabs
end

return M
