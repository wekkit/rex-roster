-- What the roster shows and where it floats. No Rex calls, so tests can run it (rex-roster/test.lua).

local M = {}

M.OPEN, M.FOLDED = 28, 3 -- columns

-- Rex fades every pane but the one you are in, and the list never keeps the focus. So these colours are much
-- stronger than they should look (test.lua checks them).
M.COLOUR = {
  text = { light = "#000000", dark = "#ffffff" },
  bold = { light = "#000000", dark = "#ffffff" },
  dim = { light = "#2b3048", dark = "#c9cee6" },
  red = { light = "#c40000", dark = "#ff7676" },
  blue = { light = "#0038b0", dark = "#5cc8ff" },
  yellow = { light = "#623a00", dark = "#ffd23f" },
  green = { light = "#00501c", dark = "#4dff8c" },
}
M.BAR = { light = "#c3c9f0", dark = "#4a4f7d" } -- behind the pane you are in

local STATE = {
  blocked = { mark = "●", style = "blue", text = "needs you" },
  error = { mark = "●", style = "red", text = "failed" },
  working = { mark = "●", style = "yellow", text = "working" },
  done = { mark = "●", style = "green", text = "ready" },
  idle = { mark = "○", style = "green", text = "idle" },
}
-- Panes without an agent, and an agent in a state this file does not know.
local MARK = { program = { mark = "▸", style = "dim" }, shell = { mark = "·", style = "dim" }, agent = { mark = "·", style = "dim" } }

-- How many rows a list of panes takes: one each, and open also one for the name of each session.
function M.lines(list, folded)
  local lines, session = #list, nil
  if folded then return lines end
  for _, pane in ipairs(list) do
    if pane.session_id ~= session then lines, session = lines + 1, pane.session_id end
  end
  return lines
end

-- How many rows, or columns, a pane's border, padding and header take, from what the last guess led to: the
-- roster wanted `want` cells and Rex gave it `got`.
function M.corrected(frame, want, got)
  return math.max(0, frame + want - got)
end

-- How many cells a tab has along one side, from a pane that got `got` cells for `share` of it.
function M.tab_cells(got, frame, share)
  return (got + frame) / share
end

-- How many rows the roster gets: its lines and the fold button, but with its border at most half of the tab.
-- A longer list ends in "+3".
function M.fitting_height(lines, folded, tab_rows, border_rows)
  local most = math.floor(tab_rows / 2 - border_rows)
  return math.min(math.max(1, lines) + 1, math.max(folded and 3 or 4, most))
end

-- The panes that fit in `room` rows, and how many do not. Shells go first, then other programs, then agents,
-- each from the bottom. The count of the hidden ones takes a row too.
local function fit(list, room, folded)
  if M.lines(list, folded) <= room then return list, 0 end
  local shown = { unpack(list) }
  for _, kind in ipairs{ "shell", "program", "agent" } do
    for index = #shown, 1, -1 do
      if shown[index].kind == kind then
        table.remove(shown, index)
        if M.lines(shown, folded) < room then return shown, #list - #shown end
      end
    end
  end
  return shown, #list
end

-- A row is { y, parts = { { text, style } }, target, current }. Clicking a row goes to its target.
-- `here` is the ID of the pane the reader is in. The number is the one that Rex's cmd+1 to cmd+9 use for a
-- tab, on the first of its panes, so tabs after the ninth have none. Folded, a number and a mark are all there is.
function M.rows(list, here, width, height, folded)
  local rows, session, tab = {}, nil, nil
  local shown, hidden = fit(list, height - 1, folded)
  for _, pane in ipairs(shown) do
    if not folded and pane.session_id ~= session then
      session = pane.session_id
      rows[#rows + 1] = { y = #rows + 1, parts = { { "  " .. pane.session, "bold" } } }
    end
    local state = STATE[pane.state] or pane.icon or MARK[pane.kind]
    local current = pane.block_id == here
    local style = (current or pane.kind == "agent") and "text" or "dim"
    local parts = { { pane.tab ~= tab and pane.tab <= 9 and pane.tab .. " " or "  ", current and "text" or "dim" }, { state.mark, state.style } }
    if not folded then parts[3] = { " " .. pane.name .. (state.text and " · " .. state.text or ""), style } end
    rows[#rows + 1] = { y = #rows + 1, target = pane, current = current, parts = parts }
    tab = pane.tab
  end
  if hidden > 0 and height > 1 then rows[#rows + 1] = { y = #rows + 1, parts = { { "+" .. hidden, "dim" } } } end
  rows[#rows + 1] = { y = height, target = { fold = true }, parts = { { (" "):rep(math.max(0, width - 2)) .. (folded and "»" or "«"), "dim" } } }
  return rows
end

-- A place is measured from the nearest sides of the tab, so that the roster folds towards the corner it is
-- in: { right = true, bottom = false, x = 0, y = 0.1 }. Bounds are { x, y, width, height }, shares of the tab.
function M.place(bounds)
  local right = bounds[1] + bounds[3] / 2 > 0.5
  local bottom = bounds[2] + bounds[4] / 2 > 0.5
  return {
    right = right, x = math.max(0, right and 1 - bounds[1] - bounds[3] or bounds[1]),
    bottom = bottom, y = math.max(0, bottom and 1 - bounds[2] - bounds[4] or bounds[2]),
  }
end

function M.bounds(place, width, height)
  local w, h = math.min(1, width), math.min(1, height)
  local x, y = math.min(place.x, 1 - w), math.min(place.y, 1 - h)
  return { place.right and 1 - w - x or x, place.bottom and 1 - h - y or y, w, h }
end

local function add_panes(node, skip, into)
  if node.split then
    add_panes(node.split.before, skip, into)
    add_panes(node.split.after, skip, into)
  elseif node.block_id and node.block_id ~= skip then
    into[#into + 1] = node.block_id
  end
end

-- The pane after (by = 1) or before (by = -1) the focused one, in Rex's own order but without `skip`: the
-- tiled panes, then each floating layer. Nil if there is no other pane.
function M.neighbor(window, skip, by)
  local ids, at = {}, nil
  for _, layer in ipairs(window.layers) do add_panes(layer.layout, skip, ids) end
  for index, id in ipairs(ids) do
    if id == window.focused_block_id then at = index end
  end
  if not at then return ids[by == 1 and 1 or #ids] end
  if #ids > 1 then return ids[(at - 1 + by) % #ids + 1] end
end

return M
