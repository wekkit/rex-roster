-- Run: rex do test.lua
local folder, name = debug.getinfo(1, "S").source:match("^(.*)/([^/]+)/[^/]+$")
package.path = folder .. "/?.lua;" .. folder .. "/?/init.lua;" .. package.path
local view, agents_file = require(name .. ".view"), require(name .. ".agents")

local failed = 0
local function check(name, got, want)
  if got ~= want then
    failed = failed + 1
    print("FAIL " .. name .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
  end
end
local function text(rows, height)
  local lines = {}
  for y = 1, height do lines[y] = "" end
  for _, row in ipairs(rows) do
    if not lines[row.y] then check("fits in " .. height, row.y, "1.." .. height) return "" end
    check("one row per line", lines[row.y], "")
    for _, part in ipairs(row.parts) do lines[row.y] = lines[row.y] .. part[1] end
  end
  return table.concat(lines, "\n")
end

-- Two sessions. Tab 1 has a lead, tab 2 an agent beside a shell, tab 3 a server, tab 4 an agent in the other session.
local function pane_in(id, session, tab, kind, name, state) return { block_id = id, session_id = session, session = session, tab = tab, kind = kind, name = name, state = state } end
local list = {
  pane_in("a", "trials", 1, "agent", "lead", "working"), pane_in("b", "trials", 2, "agent", "trial e2e", "blocked"), pane_in("s", "trials", 2, "shell", "my-app"),
  pane_in("n", "trials", 3, "program", "npm run dev"), pane_in("c", "video", 4, "agent", "lead", "idle"),
}
local OPEN = {
  "  trials", "1 ● lead · working", "2 ● trial e2e · needs you", "  · my-app", "3 ▸ npm run dev", "  video", "4 ○ lead · idle", "          «",
}
check("counts headings and panes", view.lines(list, false) .. " " .. view.lines(list, true), "7 5")
check("open", text(view.rows(list, "b", 12, 8, false), 8), table.concat(OPEN, "\n"))
check("folded", text(view.rows(list, "b", 3, 6, true), 6), "1 ●\n2 ●\n  ·\n3 ▸\n4 ○\n »")
-- A pane with an icon of its own.
local icons = { logs = { mark = "≡", colour = "yellow" } }
local logs = pane_in("r", "s", 2, "program", "logs")
logs.icon = agents_file.icon({ kind = "program", label = "logs" }, icons)
check("its own icon, open and folded", text(view.rows({ logs }, nil, 12, 3, false), 3) .. text(view.rows({ logs }, nil, 3, 2, true), 2), "  s\n2 ≡ logs\n          «2 ≡\n »")
check("in its own colour", view.rows({ logs }, nil, 3, 2, true)[1].parts[2][2], "yellow")
check("a shell in a folder of that name keeps its dot", agents_file.icon({ kind = "shell", name = "logs" }, icons), nil)
check("an agent keeps its state", agents_file.icon({ kind = "agent", label = "logs" }, icons), nil)
check("no icons", agents_file.icon({ kind = "program", label = "logs" }, nil), nil)

check("tab 10 has no shortcut", text(view.rows({ pane_in("a", "s", 10, "agent", "lead", "idle") }, nil, 3, 2, true), 2), "  ○\n »")

local current, targets = {}, {}
for _, row in ipairs(view.rows(list, "b", 12, 8, false)) do
  if row.current then current[#current + 1] = row.y end
  targets[row.y] = row.target
end
check("marks the pane you are in", table.concat(current, ","), "3")
check("a line goes to its pane", targets[2].block_id .. targets[4].block_id .. targets[7].block_id, "asc")
check("a heading goes nowhere", targets[1] or targets[6], nil)
check("the last line folds", targets[8].fold, true)

-- Too little space: shells go first, then programs, then agents, each from the bottom.
check("hides the shell", text(view.rows(list, nil, 3, 5, true), 5), "1 ●\n2 ●\n4 ○\n+2\n »")
check("then the server and the last agent", text(view.rows(list, nil, 3, 4, true), 4), "1 ●\n2 ●\n+3\n »")
check("a heading goes with its last pane", text(view.rows(list, nil, 12, 5, false), 5), "  trials\n1 ● lead · working\n2 ● trial e2e · needs you\n+3\n          «")
local behind = { pane_in("s", "s", 1, "shell", "src"), pane_in("a", "s", 1, "agent", "lead", "idle"), pane_in("b", "s", 2, "agent", "lead", "idle") }
behind[4] = pane_in("t", "s", 3, "shell", "src")
check("the number moves to the first pane that shows", text(view.rows(behind, nil, 3, 4, true), 4), "1 ○\n2 ○\n+2\n »")

-- 40 panes in 10 sessions, 4 in each tab: every height adds up, and no agent hides while a shell shows.
local many, KINDS = {}, { "shell", "agent", "program", "agent" }
for index = 0, 39 do
  many[#many + 1] = pane_in("p" .. index, "s" .. math.floor(index / 4), math.floor(index / 4) + 1, KINDS[index % 4 + 1], ("long 名前 "):rep(9), "idle")
end
for _, folded in ipairs{ false, true } do
  for height = 1, 60 do
    local rows = view.rows(many, nil, 12, height, folded)
    text(rows, height)
    local shown, hidden, kinds = 0, 0, {}
    for _, row in ipairs(rows) do
      if row.target and row.target.kind then shown, kinds[row.target.kind] = shown + 1, (kinds[row.target.kind] or 0) + 1 end
      hidden = hidden + (tonumber(row.parts[1][1]:match("^%+(%d+)$")) or 0)
    end
    if height > 1 then check("adds up at " .. height, shown + hidden, 40) end
    if kinds.shell or kinds.program then check("agents stay at " .. height, kinds.agent, 20) end
    if kinds.shell then check("programs stay at " .. height, kinds.program, 10) end
  end
end

-- The frame shrinks when you hide pane headers, and grows when you show them again.
check("a blank row and column too many", ("%.1f"):format(view.corrected(3.6, 8, 10)), "1.6")
check("a row cut off", ("%.1f"):format(view.corrected(1.6, 8, 6)), "3.6")
check("the right size", ("%.1f"):format(view.corrected(1.6, 8, 8)), "1.6")
-- A tab of 271 by 77 cells, taken for 200 by 50: 8 rows and a border of 1 got 0.18 of it, which is 13.86 rows.
check("the size of a tab without a terminal", view.tab_cells(12.86, 1, 0.18), 77)
check("never less than no frame", ("%.1f"):format(view.corrected(0.5, 8, 10)), "0.0")

-- Rows a panel gets in a tab of 72 rows, where half is 36 and its border takes 3.6 of those.
check("the whole list fits", view.fitting_height(14, false, 72, 3.6), 15)
check("up to half of the tab, and no higher", view.fitting_height(60, false, 72, 3.6), 32)
check("folded too", view.fitting_height(60, true, 72, 3.6), 32)
check("a tiny tab still shows a pane", view.fitting_height(5, false, 10, 3.6) .. view.fitting_height(5, true, 8, 3.6), "43")

-- Dragged somewhere while open, then folded and unfolded.
local function show(bounds) return ("%.2f %.2f %.2f %.2f"):format(unpack(bounds)) end
for name, case in pairs{
  ["top left"] = { { 0, 0, 0.2, 0.3 }, "0.00 0.00 0.02 0.10" },
  ["right edge"] = { { 0.8, 0.1, 0.2, 0.3 }, "0.98 0.10 0.02 0.10" },
  ["bottom right"] = { { 0.75, 0.65, 0.2, 0.3 }, "0.93 0.85 0.02 0.10" },
} do
  local place = view.place(case[1])
  check(name .. " folds in its corner", show(view.bounds(place, 0.02, 0.1)), case[2])
  check(name .. " comes back", show(view.bounds(place, 0.2, 0.3)), show(case[1]))
end
check("never leaves the tab", show(view.bounds({ x = 0.95, y = 0.95 }, 0.2, 0.3)), "0.80 0.70 0.20 0.30")

-- Panes a and b above each other, c beside them, then the roster and another floating pane.
local function pane(id) return { block_id = id } end
local window = { focused_block_id = "a", layers = {
  { kind = "tiled", blocks = { pane("a"), pane("b"), pane("c") }, layout = { split = { before = { split = { before = pane("a"), after = pane("b") } }, after = pane("c") } } },
  { kind = "floating", blocks = { pane("r") }, layout = pane("r") },
  { kind = "floating", blocks = { pane("f") }, layout = pane("f") },
} }
local function step(from, by)
  window.focused_block_id = from
  return view.neighbor(window, "r", by)
end
check("next pane", step("a", 1) .. step("b", 1) .. step("c", 1) .. step("f", 1), "bcfa")
check("previous pane", step("a", -1) .. step("f", -1) .. step("c", -1) .. step("b", -1), "fcba")
check("from the roster itself", step("r", 1) .. step("r", -1), "af")
check("a lone pane has no neighbor", view.neighbor({ focused_block_id = "a", layers = { { layout = pane("a") }, { layout = pane("r") } } }, "r", 1), nil)

local topic = agents_file.topic
check("pi's topic", topic("Tab names - my-app"), "Tab names")
check("pi's topic with its prefix", topic("π - Tab names - my-app"), "Tab names")
check("a session without a name", topic("my-app"), nil)

local state = agents_file.state
local WAITS = { app = "pi", id = "run-intent.needs-you", state = "idle" }
check("a finished reply", state{ { app = "pi", state = "done" } }, "done")
check("a reply that ends with a question", state{ { app = "pi", state = "done" }, WAITS }, "blocked")
check("the same after a restart", state{ { app = "pi", state = "idle" }, WAITS }, "blocked")
check("already working again", state{ { app = "pi", state = "working" }, WAITS }, "working")
check("another program", state{ { app = "brew", state = "done" } }, nil)

-- What Rex says about real panes (rex block call -b BLOCK process, and title).
local ZSH, LOGIN = { name = "zsh", argv0 = "-zsh", cwd = "/Users/k/dev/my-app" }, { name = "login" }
local function describe(process, title) return table.concat({ agents_file.describe(process, title) }, " ") end
check("a shell at its prompt", describe({ foreground = ZSH, ancestors = { LOGIN } }, { title = "k@mbp:~/dev/my-app", owner = { name = "zsh" } }), "shell my-app")
check("a command, as typed", describe({ foreground = { name = "node", argv0 = "npm" }, ancestors = { ZSH, LOGIN } }, { title = "npm run dev", owner = { name = "zsh" } }), "program npm run dev")
local function typed(title) return describe({ foreground = { name = "node", argv0 = "npm run dev", cwd = "/home/ada/code/shop" }, ancestors = { { name = "bash" }, LOGIN } }, { title = title, owner = { name = "bash" } }) end
for _, title in ipairs{ "ada@box: ~/code/shop", "ada@box:~/code/shop", "[ada@box shop]", "shop", "~/code/shop", "/home/ada/code/shop", "~" } do
  check("bash leaves its prompt in the title: " .. title, typed(title), "program npm run dev")
end
for _, title in ipairs{ "npm run dev", "npm run dev ~/code/shop", "ssh ada@box", "vim src/shop", "./shop.sh", "~/bin/serve --port 80" } do
  check("a command in the title: " .. title, typed(title), "program " .. title)
end
check("a script that a shell runs", describe({ foreground = { name = "bash", argv0 = "/bin/bash" }, ancestors = { ZSH, LOGIN } }, { title = "./dev.sh", owner = { name = "zsh" } }), "program ./dev.sh")
check("a program with its own title", describe({ foreground = { name = "vim", argv0 = "/usr/bin/vim" }, ancestors = { ZSH, LOGIN } }, { title = "a.lua + (~) - VIM", owner = { name = "vim" } }), "program vim")
check("a pane without a shell", describe({ foreground = { name = "Python", argv0 = "/opt/x/MacOS/Python" } }, { title = "" }), "program Python")
check("npm's own command line", describe({ foreground = { name = "node", argv0 = "npm run dev" } }, { title = "" }), "program npm run dev")
check("a pane kept open after its command", describe({ last_exit = { exit_code = 1 } }, { title = "" }), "shell exited")

-- Rex shows the panes you are not in at 57% opacity, and the list is one of them. Its colours must still stand out from
-- the background, and the text also from the bar: a contrast of 3 to 1, as WCAG asks of large text and icons.
local function light_of(rgb)
  local sum = 0
  for index, weight in ipairs{ 0.2126, 0.7152, 0.0722 } do
    local c = rgb[index] / 255
    sum = sum + weight * (c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4)
  end
  return sum
end
local function rgb(hex) return { tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) } end
local function faded(colour, behind)
  local mixed = {}
  for index = 1, 3 do mixed[index] = colour[index] * 0.57 + behind[index] * 0.43 end
  return mixed
end
local function contrast(a, b)
  local high, low = math.max(light_of(a), light_of(b)), math.min(light_of(a), light_of(b))
  return (high + 0.05) / (low + 0.05)
end
for scheme, background in pairs{ light = "#ffffff", dark = "#14161c" } do
  local behind = rgb(background)
  for name, colour in pairs(view.COLOUR) do
    local got = contrast(faded(rgb(colour[scheme]), behind), behind)
    check(("%s is readable on a %s theme (%.1f)"):format(name, scheme, got), got >= 3, true)
  end
  local got = contrast(faded(rgb(view.COLOUR.text[scheme]), behind), faded(rgb(view.BAR[scheme]), behind))
  check(("text is readable on the bar of a %s theme (%.1f)"):format(scheme, got), got >= 3, true)
end

-- The first save in a home folder without .local/state.
local home, getenv, loaded = os.tmpname() .. "-home", os.getenv, package.loaded[name .. ".panes"]
os.getenv = function(key) if key == "HOME" then return home end return getenv(key) end
package.loaded[name .. ".panes"] = nil
local fresh = require(name .. ".panes")
local saved, problem = pcall(fresh.save, { on = true })
check("saves its settings in a new home folder", saved and fresh.settings().on or problem, true)
os.getenv, package.loaded[name .. ".panes"] = getenv, loaded

-- What setup gives to Rex, from whatever folder the plugin is in.
local function set_up(options)
  local real, plugin, actions, keys = rex, nil, 0, {}
  rex = {
    plugin = function(entry) plugin = entry end,
    action = function() actions = actions + 1 end,
    bind = function(key, action) keys[#keys + 1] = key .. "=" .. action end,
  }
  local done, problem = pcall(require(name).setup, options)
  rex = real
  if not done then return problem end
  return ("%s %s %d %s"):format(plugin.module, plugin.settings.module, actions, table.concat(keys, " "))
end
check("no options, no keys", set_up(), name .. ".block " .. name .. " 4 ")
check("a colour that is not there", tostring(set_up{ icons = { logs = { mark = "≡", colour = "pink" } } }):match("icons%.logs.*"), "icons.logs needs a mark and a colour: blue, dim, green, red, text or yellow")
check("the keys you ask for", set_up{ key = { "ctrl+a>a", "ctrl+a>ctrl+a" }, next_pane = "cmd+]", previous_pane = "cmd+[" },
  name .. ".block " .. name .. " 4 ctrl+a>a=rex_roster_fold ctrl+a>ctrl+a=rex_roster_fold cmd+]=rex_roster_next_pane cmd+[=rex_roster_previous_pane")

-- Rex leaves the windows out when a session has none.
local view_of = rex.session.view
rex.session.view = function() return { label = "empty" } end
local read, found = pcall(agents_file.in_session, "session:1")
rex.session.view = view_of
check("a session without windows", read and #found or found, 0)

print(failed == 0 and "ok: rex-roster view" or failed .. " failed")
if failed > 0 then error("rex-roster tests failed", 0) end
