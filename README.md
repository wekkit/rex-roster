# rex-roster

See every pane in [Rex](https://www.superlogical.com/rex) in one small floating list: which coding agents are working, which one needs you, and what else is running.

![A narrow strip floats at the top left of a full screen of agent output. The dot of tab 2 turns blue, and tab 2 opens with a question from the agent. Tab 3 opens, with a dev server beside a shell. The strip unfolds into the list, which is dragged to the right and back.](docs/demo.gif)

- **One list for all sessions.** It has the agents, dev servers and shells of every session, and it floats in every tab.
- **A dot for each agent.** Blue means that the agent needs you.
- **Click to go there.** A line takes you to its pane, also in another session.
- **Small when you want it.** One key folds the list into a strip of numbers and dots.

## Install

You need Rex Server 1.1. On 26 December 2026 that was a preview: choose the Preview channel in Settings > Server > Server Version. rex-roster has been tried in Rex for Mac 1.0.2, and not yet in the other Rex apps.

Once it is on, the list opens at the top left of every tab, and it stays on after a restart.

### By hand

1. Clone the plugin beside your Rex config:

   ```sh
   git clone https://github.com/wekkit/rex-roster ~/.config/rex/plugins/rex-roster
   ```

2. Load it in `~/.config/rex/init.lua`, with a key of your choice. Create the file if you do not have it.

   ```lua
   require("plugins.rex-roster").setup{ key = "shift+cmd+a" }
   ```

3. Reload Rex, and press your key:

   ```sh
   rex config reload
   ```

### With rexpkg

rex-roster is in the [community marketplace](https://rexpluginmarketplace.com/plugins/rex-roster). With [rexpkg](https://github.com/bedirhangull/rexpkg) set up, run:

```sh
rexpkg install rex-roster
```

No key is bound at first. Open the command palette and choose "Rex Roster: Show or Hide in Every Tab". To add a key, change the plugin's entry in `~/.config/rex/rexpkg/options.lua` and run `rex config reload`:

```lua
["rex-roster"] = { key = "shift+cmd+a" },
```

## What the list shows

![The open list at the top left, over the output of an agent](docs/open.png)

Panes are grouped by session, with one line each. The number is the tab's number, so `cmd+3` goes to the tab with a `3`. Only the first pane of a tab has it, and only the first nine tabs. The bar marks the pane you are in.

An agent has the name of its pane if you gave it one, or else the name of its tab.

| Line | Meaning |
| --- | --- |
| <img src="docs/state/working.png" width="153" alt="yellow dot, working"> | The agent is working. |
| <img src="docs/state/needs-you.png" width="153" alt="blue dot, needs you"> | The agent waits for you, for example for a permission. |
| <img src="docs/state/ready.png" width="153" alt="green dot, ready"> | The agent has finished. |
| <img src="docs/state/idle.png" width="153" alt="green ring, idle"> | The agent has nothing to do. |
| <img src="docs/state/failed.png" width="153" alt="red dot, failed"> | The agent stopped with an error. |
| <img src="docs/state/program.png" width="153" alt="small triangle, npm run dev"> | Another program is running, with its command. |
| <img src="docs/state/shell.png" width="153" alt="small dot, storefront"> | A shell is at its prompt, with its folder. |

### When an agent needs you

The dot turns blue in every tab, so you see it wherever you are. Click the line to go to the agent.

![Tab 2 is open. Its agent asks if it may run a command, and the dot of tab 2 in the strip is blue.](docs/needs-you.png)

### Dev servers and shells

Panes without an agent are dim, so that the agents stand out. A command shows once it has run for about a second.

![Tab 3 has npm run dev on the left and a shell on the right. The list has a line for each: npm run dev, and storefront for the folder of the shell.](docs/programs.png)

### Folded

Your key, or a click on `«`, folds the list. The strip has the same panes in the same order.

![The list folded into a strip of tab numbers and dots at the top left, over the output of an agent](docs/folded.png)

The list takes at most half of the tab's height. If it is longer, it ends in a count such as `+3`. Shells are left out first, then other programs, then agents.

### Move it

Drag the list by its title. If Rex hides the titles of your panes, move the pointer to the top of the list and the title appears. Drop the list where you like, and it moves there in every tab.

![The list on the right side, over the shell](docs/moved.png)

## Options

`setup` binds only the keys that you give it. Each of these options takes one key or a list of keys.

| Option | Default | What the key does |
| --- | --- | --- |
| `key` | none | Shows the list, then folds and unfolds it. |
| `next_pane` | none | Goes to the next pane, and skips the list. |
| `previous_pane` | none | Goes to the previous pane, and skips the list. |

A key can also be a sequence: `ctrl+a>a` is Ctrl+A, then A. Rex then keeps Ctrl+A for itself, so it no longer goes to the start of the line in your shell.

Rex's own `cmd+]` and `cmd+[` also stop at the list, because it is a pane too. To skip it, give those keys to rex-roster:

```lua
require("plugins.rex-roster").setup{
  key = "shift+cmd+a",
  next_pane = "cmd+]",
  previous_pane = "cmd+[",
}
```

### Icons of your own

A program normally has a small triangle. `icons` gives the programs that you look for another mark, by the label of their pane:

```lua
require("plugins.rex-roster").setup{
  icons = { logs = { mark = "≡", colour = "yellow" } },
}
```

The mark has room for one column. The colour is `blue`, `dim`, `green`, `red`, `text` or `yellow`. Agents and shells keep their dots. To give a pane a label, start it with `rex split --label logs -- <command>`.

## Actions

All of them are in the command palette. Type "Rex Roster" to find them.

<img src="docs/palette.png" width="322" alt="The command palette with four actions: Fold or Unfold, Focus Next Pane, Focus Previous Pane, and Show or Hide in Every Tab">

You can also run them in a terminal, or bind them yourself with `rex.bind`:

```sh
rex do rex_roster_toggle          # show or hide the list in every tab
rex do rex_roster_fold            # fold or unfold it
rex do rex_roster_next_pane       # go to the next pane
rex do rex_roster_previous_pane   # go to the previous pane
```

To check your setup:

```sh
rex config check                  # does the config load?
rex keymap | grep rex_roster      # which keys are bound?
rex server status                 # is the plugin running?
```

## How it works

rex-roster is a block plugin, written in Lua. Rex tells it when a tab, a pane, a program or an agent's status changes, and it draws the list again.

It does not guess what an agent does from the text on its screen. Agents report that themselves, with Rex's [Program Status Protocol](https://www.superlogical.com/rex/docs/build/program-status.md). The list knows Claude Code, Codex, pi, OpenCode, Crush, Gemini, Cursor and Amp. An agent that does not report its status shows as a program.

A Rex pane belongs to one tab, so every tab has a list of its own. All of them show the same panes in the same place.

### Replies that end with a question

An agent reports a permission or a question box as `blocked`, and the list shows "needs you". If a reply only ends with a question in its text, most agents report that they have finished.

An extension or hook of your agent can mark such a reply. When the reply ends, print this to the agent's terminal:

```sh
printf '\033]7501;state=idle:id=run-intent.needs-you\033\\'
```

When you have answered, print this:

```sh
printf '\033]7501;state=clear:id=run-intent.needs-you\033\\'
```

## Good to know

- **The first click only selects the list.** Rex for Mac 1.0.2 uses it to focus the pane, so click again to go somewhere.
- **A click on another tab needs Remote Control.** Turn it on in Rex's Settings > General.
- **The title can be hard to reach at the top left.** If Rex hides its toolbar, the buttons of the window can open over the list. Move the pointer away and try again.
- **Commands are visible.** If your shell puts the command in the terminal's title, as Oh My Zsh does, the list shows all of it, in every tab. That includes a password you typed in a command. Otherwise it shows only the program's name.
- **Everything stays on your machine.** rex-roster uses no network and runs no other programs. It reads the titles, processes and statuses of your panes from Rex, and saves its place and size in `~/.local/state/rex-roster`.
- **A Rex update can break it.** The API for blocks is still experimental. On a server older than 1.1, the plugin does nothing.

## Update or remove

To update:

```sh
git -C ~/.config/rex/plugins/rex-roster pull && rex config reload
```

To remove it, hide the list and delete the plugin's line from `init.lua`. Then delete its files:

```sh
rm -rf ~/.config/rex/plugins/rex-roster ~/.local/state/rex-roster && rex config reload
```

## Development

| File | What it does |
| --- | --- |
| `init.lua` | Has `setup`, the actions and the keys. |
| `block.lua` | Keeps the list up to date and draws it. |
| `panes.lua` | Opens, places and sizes the floating panes. |
| `agents.lua` | Reads what runs in each pane. |
| `view.lua` | Decides what the list shows. It makes no calls to Rex. |
| `test.lua` | Has the tests. Run them with `rex do test.lua`. |

If your copy is a link to another folder, run `rex config reload` after an edit, because Rex does not see the change by itself.

rex-roster is a personal project. Superlogical, which makes Rex, does not make or support it.

## License

[MIT](LICENSE)
