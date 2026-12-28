-- Reads what runs in every pane, and what each agent is doing. Your own actions can use M.in_session too.

local panes = require((...):match("^(.*)%.") .. ".panes")

local TERMINAL = "com.superlogical.terminal"

local SHELLS = { zsh = true, bash = true, fish = true, sh = true }

local M = {}

-- Other programs, such as Homebrew, report a status too.
local AGENTS = {}
for _, app in ipairs{ "pi", "claude-code", "claude", "codex", "opencode", "crush", "gemini", "cursor-agent", "amp" } do AGENTS[app] = true end

-- An agent can add this record while its last reply waits for you (README.md, "Replies that need you").
local WAITING_ID = "run-intent.needs-you"

-- What a pane's agent does. Its own record counts, unless one of its helpers needs you.
function M.state(records)
  local state, waiting
  for _, record in ipairs(records or {}) do
    if AGENTS[record.effective_app or record.app] and record.state ~= "clear" then
      if not record.id then state = record.state end
      if record.id == WAITING_ID then waiting = true end
      if record.state == "blocked" then return "blocked" end
    end
  end
  if waiting and (state == "done" or state == "idle") then return "blocked" end
  return state
end

-- The topic in pi's title, "π - topic - folder", also without the "π". Nil without one.
function M.topic(title)
  return ((title or ""):gsub("^π %- ", "")):match("^(.+) %- ")
end

local function read_topic(at, app)
  local title = rex.block.call(TERMINAL, "title", at)
  return app == "pi" and M.topic(title and title.title) or app
end

-- What to call an agent among others in its own tab: the pane's label, or else its topic.
function M.name(agent)
  return agent.label or read_topic({ session_id = agent.session_id, block_id = agent.block_id }, agent.app)
end

-- Many shells keep their prompt in the title while a command runs: "ada@box: ~/shop", or only the folder.
local function is_prompt(title, folder)
  if title:match("^%[?[^%s@]+@[^%s@]+[:%s]") or title == folder or title == "~" then return true end
  return title:match("^[~/]") and title:match("[^/]+$") == folder
end

-- What a terminal without an agent runs, "program" or "shell" for a shell at its prompt, and what to call it:
-- the command or the folder. Some shells set the title to the command as you typed it, such as zsh with Oh My Zsh.
function M.describe(process, title)
  local front, under_shell = process.foreground, false
  if not front then return "shell", process.last_exit and "exited" or "shell" end
  for _, parent in ipairs(process.ancestors or {}) do under_shell = under_shell or SHELLS[parent.name] end
  local folder = (front.cwd or ""):match("[^/]+$") or "/"
  if SHELLS[front.name] and not under_shell then return "shell", folder end
  local typed = under_shell and title.owner and SHELLS[title.owner.name] and title.title or ""
  if typed ~= "" and not is_prompt(typed, folder) then return "program", typed end
  local command = front.argv0 or front.name
  return "program", command:match("^%S*/(.+)$") or command
end

-- The icon that the options give to a program's pane, by the label of the pane. An agent keeps its dot, which says more.
function M.icon(pane, icons)
  local icon = pane.kind == "program" and pane.label and icons and icons[pane.label]
  return icon and { mark = icon.mark, style = icon.colour } or nil
end

local function read_pane(session, window, block, tab)
  local at = { session_id = session.session_id, block_id = block.block_id }
  local label = block.label ~= "shell" and block.label or nil
  local pane = {
    session_id = session.session_id, window_id = window.window_id, block_id = block.block_id,
    session = session.label or "session", kind = "program", name = label or block.flavor:match("[^.]+$"), label = label, tab = tab,
  }
  if block.creator_name ~= TERMINAL then return pane end
  local status = rex.block.call(TERMINAL, "program_status", at)
  pane.state = M.state(status and status.records)
  if pane.state then
    local tab_label = window.label and not window.label:match("^Window %x+$") and window.label or nil
    pane.kind, pane.app = "agent", status.records[1].effective_app or status.records[1].app
    pane.name = label or tab_label or read_topic(at, pane.app)
  else
    local kind, name = M.describe(rex.block.call(TERMINAL, "process", at) or {}, rex.block.call(TERMINAL, "title", at) or {})
    pane.kind, pane.name = kind, label or name
  end
  return pane
end

-- Adds the panes in one tab to `found`, without the roster. `tab` is the tab's number.
function M.add(found, session, window, tab, icons)
  for _, layer in ipairs(window.layers) do
    for _, block in ipairs(layer.blocks) do
      if block.flavor ~= panes.FLAVOR then
        local pane = read_pane(session, window, block, tab)
        pane.icon = M.icon(pane, icons)
        found[#found + 1] = pane
      end
    end
  end
end

-- The agents in one session, for an action.
function M.in_session(session_id)
  local shown, problem = rex.session.view{ session_id = session_id }
  if not shown then error(problem, 0) end
  local found, agents = {}, {}
  for index, window in ipairs(shown.windows or {}) do M.add(found, { session_id = session_id }, window, index) end
  for _, pane in ipairs(found) do
    if pane.kind == "agent" then agents[#agents + 1] = pane end
  end
  return agents
end

return M
