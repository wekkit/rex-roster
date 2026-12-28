-- The roster's block, and what keeps every roster up to date. Rex runs this file as one plugin, so all
-- rosters share one list of panes.

local NAME = rex.settings.module -- from init.lua
local panes = require(NAME .. ".panes")
local view = require(NAME .. ".view")
local running = require(NAME .. ".agents")

local REFRESH_SECONDS = 0.1 -- events come in bursts
local FIRST_SECONDS = 0.02 -- a new roster stays blank until it knows which tab it is in
local PROGRAM_SECONDS = 1 -- a command that ends sooner never shows
local SETTLE_SECONDS = 0.5 -- the app has finished moving and sizing panes
local NOTICE_SECONDS = 8

local STYLE, BAR_STYLE = {}, {}
for name, colour in pairs(view.COLOUR) do
  STYLE[name] = rex.tui.style{ fg = colour, bold = name == "bold" or nil }
  BAR_STYLE[name] = rex.tui.style{ fg = colour, bg = view.BAR, bold = name == "bold" or nil }
end

local blocks = {} -- open rosters by block ID
local list = {} -- every pane but the rosters, in the order of the sessions and their tabs
local bounds = {} -- where each roster was last put, by block ID
local opened, times = {}, nil -- tabs that got a roster since the rosters were last shown, by window ID
local last_pane = {} -- the pane you last used in each tab, by window ID
local pending, pending_program

-- Every tab gets one roster while they are shown, a new tab or session too. A tab whose roster you closed
-- yourself does not get another.
local function fill(session_id, window, tab, settings)
  if tab.others == 0 then return end
  if not tab.roster and not opened[window.window_id] then panes.open(session_id, window, settings) end
  opened[window.window_id] = true
  -- The action that shows the rosters and this code can both open one.
  for _, block_id in ipairs(tab.extra) do rex.call("block.close", { session_id = session_id, block_id = block_id }) end
end

-- Reads one session into `found`, a list of panes, and `open`, a list of rosters. Rex numbers the tabs of
-- all sessions in one row. `tabs` is how many come before this session; returns how many come before the next.
local function read_session(session, found, open, tabs, settings)
  local shown = rex.call("session.view", { session_id = session.session_id })
  for _, window in ipairs(shown and shown.windows or {}) do
    local tab = panes.inspect(window)
    if window.focused_block_id ~= tab.roster then last_pane[window.window_id] = window.focused_block_id end
    if tab.roster and tab.others == 0 then
      -- A tab whose last real pane closed has nothing left to show.
      rex.call("session.close_window", { session_id = session.session_id, window_id = window.window_id })
    elseif tab.roster and blocks[tab.roster] then
      blocks[tab.roster].cache.here = { session_id = session.session_id, window_id = window.window_id, block_id = last_pane[window.window_id] }
      open[#open + 1] = { session_id = session.session_id, tab = tab }
    end
    if settings.on then fill(session.session_id, window, tab, settings) end
    tabs = tabs + 1
    running.add(found, session, window, tabs, rex.settings.icons)
  end
  return tabs
end

-- Finds the roster you dragged, if any, and puts all the others in the same place.
local function arrange(open)
  local settings = panes.settings()
  local lines = { open = view.lines(list, false), folded = view.lines(list, true) }
  local changed = settings.lines.open ~= lines.open or settings.lines.folded ~= lines.folded
  settings.lines = lines
  for _, roster in ipairs(open) do
    local now, before = roster.tab.layer.bounds, bounds[roster.tab.roster]
    if before and (math.abs(now[1] - before[1]) > 0.001 or math.abs(now[2] - before[2]) > 0.001) then
      settings.place, changed = view.place(now), true
    end
  end
  if changed then panes.save(settings) end
  for _, roster in ipairs(open) do
    local cache, columns, rows = blocks[roster.tab.roster].cache, nil, nil
    bounds[roster.tab.roster], columns, rows, cache.measured = panes.arrange(roster.session_id, roster.tab, settings, cache.tab)
    cache.want = { columns = columns, rows = rows }
  end
end

local function refresh()
  pending = nil
  local settings = panes.settings()
  if times ~= settings.times then opened, times = {}, settings.times end
  if not settings.on and not next(blocks) then return end
  local sessions = rex.call("session.list", {})
  if not sessions then return end
  local found, open, tabs = {}, {}, 0
  for _, session in ipairs(sessions.sessions) do tabs = read_session(session, found, open, tabs, settings) end
  list = found
  arrange(open)
  for _, block in pairs(blocks) do block:redraw() end
end

local function refresh_soon()
  if not pending then pending = rex.after(REFRESH_SECONDS, refresh) end
end

local function refresh_program()
  if pending_program then return end
  pending_program = rex.after(PROGRAM_SECONDS, function() pending_program = nil refresh_soon() end)
end

-- Runs once a roster has a new size. The app sizes only panes that are on screen, so a new size is a fresh one,
-- while an old size may belong to a tab you have not looked at since something changed.
--
-- In a tab without a terminal, a wrong size means that the size of the tab was wrong. The border is the same in
-- every tab, so nothing is learned about it there.
local function learn_size(self)
  local want, got = self.cache.want, self.cache.size
  if not blocks[self.id] or not want or not got then return end
  if want.columns == got.columns and want.rows == got.rows then return end
  local settings = panes.settings()
  local frame, share = settings.frame, bounds[self.id]
  if not self.cache.measured then
    self.cache.tab = { columns = view.tab_cells(got.columns, frame.columns, share[3]), rows = view.tab_cells(got.rows, frame.rows, share[4]) }
    return refresh_soon()
  end
  settings.frame = { columns = view.corrected(frame.columns, want.columns, got.columns), rows = view.corrected(frame.rows, want.rows, got.rows) }
  panes.save(settings)
  refresh_soon()
end

-- Several sizes can follow each other, so only the last one counts.
local function note_size(self, columns, rows)
  local before = self.cache.size
  if before and before.columns == columns and before.rows == rows then return end
  local size = { columns = columns, rows = rows }
  self.cache.size = size
  if not before then return end
  self:after(SETTLE_SECONDS, function() if self.cache.size == size then learn_size(self) end end)
end

local function notice(self, text)
  self.cache.notice = text
  self:after(NOTICE_SECONDS, function() self.cache.notice = nil self:redraw() end)
  self:redraw()
end

-- Typing belongs in the pane you came from, never in the roster.
local function focus_back(self)
  local here = self.cache.here
  if here and here.block_id then rex.call("session.focus_block", { session_id = here.session_id, block_id = here.block_id }) end
end

local function app_client()
  local list = rex.call("client.list", {})
  for _, client in ipairs(list and list.clients or {}) do
    if client.info and client.info.kind == "app" and client.connection_state == "connected" then return client.client_id end
  end
end

local function go(self, pane)
  local here = self.cache.here
  local focused, problem = rex.call("session.focus_block", { session_id = pane.session_id, block_id = pane.block_id })
  if not focused then
    refresh_soon()
    focus_back(self)
    return notice(self, "Rex could not go there: " .. tostring(problem))
  end
  if here and pane.window_id == here.window_id then return end
  focus_back(self)
  -- Going back can make this tab the active one again, so the pane's tab is chosen last.
  if here and pane.session_id == here.session_id then
    rex.call("session.focus_block", { session_id = pane.session_id, block_id = pane.block_id })
  end
  local done, refusal = rex.call("client.perform", {
    client_id = app_client(), action = "session.select", timeout_ms = 3000,
    args = { session_id = pane.session_id, window_id = pane.window_id },
  })
  if not done then
    local refused = tostring(refusal):lower():find("remote control", 1, true)
    notice(self, refused and "Turn on Remote Control in Settings > General" or "Rex did not switch")
  end
end

local function set_folded(folded)
  local settings = panes.settings()
  settings.folded = folded
  panes.save(settings)
  rex.after(0, refresh)
end

local function draw(self, frame)
  local cache = self.cache
  local width, height = frame.width, frame.height
  cache.targets = {}
  -- Until the app shows a pane for the first time, 80 by 24 is a size that means nothing.
  if not cache.here or width == 80 and height == 24 then return end
  note_size(self, width, height)
  local folded = width < 12
  for _, row in ipairs(view.rows(list, cache.here.block_id, width, height, folded)) do
    if row.y >= 1 and row.y <= height then
      cache.targets[row.y] = row.target
      local styles, x = row.current and BAR_STYLE or STYLE, 1
      if row.current then frame:print(1, row.y, BAR_STYLE.text((" "):rep(width))) end
      for _, part in ipairs(row.parts) do
        local text = rex.text.truncate((part[1]:gsub("%c", " ")), math.max(0, width - x + 1))
        if text ~= "" then frame:print(x, row.y, styles[part[2] or "text"](text)) end
        x = x + rex.text.width(text)
      end
    end
  end
  if cache.notice and not folded then
    for index, line in ipairs(rex.text.wrap(cache.notice, width)) do
      if index <= height then frame:print(1, index, STYLE.red(rex.text.pad(line, width))) end
    end
  end
end

rex.block_type{
  name = panes.FLAVOR,
  title = "Rex Roster",
  create = function(self)
    blocks[self.id] = self
    rex.after(FIRST_SECONDS, refresh)
  end,
  close = function(self) blocks[self.id], bounds[self.id] = nil, nil end,
  draw = draw,
  on = {
    -- The app can keep the press for itself when it only moves the focus, so the release is what counts.
    mouse = function(self, event)
      if event.kind ~= "release" or event.button ~= "left" then return end
      local target = self.cache.targets and self.cache.targets[event.y]
      self:after(0, function()
        if target and not target.fold then return go(self, target) end
        focus_back(self)
        if target then set_folded(not panes.settings().folded) end
      end)
    end,
  },
  methods = {
    set_folded = { args = { folded = "boolean" }, run = function(_, args) set_folded(args.folded) return {} end },
    jump = {
      args = { block_id = "string" },
      run = function(self, args)
        for _, pane in ipairs(list) do
          if pane.block_id == args.block_id then
            go(self, pane)
            return { notice = self.cache.notice }
          end
        end
        error("Rex Roster does not list that pane", 0)
      end,
    },
  },
}

for _, name in ipairs{
  "session_view_changed", "session_created", "session_moved", "window_created", "session_destroyed", "session_label_changed", "window_label_changed",
  "active_window_changed", "block_closed", "terminal.program_status_changed", "terminal.program_status_removed", "terminal.size_changed",
} do
  rex.on(name, refresh_soon)
end

for _, name in ipairs{ "terminal.process_changed", "terminal.pwd_changed" } do rex.on(name, refresh_program) end

-- After a restart of Rex, or of this plugin.
refresh_soon()
