# rex-roster

A small floating list of every pane in [Rex](https://www.superlogical.com/rex), grouped by session. It shows what each coding agent is doing, and which ones need you.

This is a personal project. Superlogical, which makes Rex, does not make or support it.

```
  my-app
1 ● lead · working
2 ● tests · needs you
3 ▸ npm run dev
  · my-app
  website
4 ○ lead · idle
                         «
```

Each tab has its own copy of the list, in the same place. Folded, the list is a strip of tab numbers and marks. It takes up to half of the tab's height. A longer list ends in a count such as `+3`: shells are hidden first, then other programs, then agents.

| Mark | Meaning |
|---|---|
| `●` yellow | The agent is working. |
| `●` blue | The agent needs you. |
| `●` green | The agent has finished. |
| `○` green | The agent is idle. |
| `●` red | The agent failed. |
| `▸` | Another program is running. |
| `·` | A shell is at its prompt. The name is its folder. |

The number is the one that `cmd+1` to `cmd+9` use for the tab. Only the first pane of a tab shows it.

**Typed commands are visible.** For a program that you start in a shell, the list shows the whole command as you typed it, in every tab. A password in a command is then on screen too, for example while you share it.

## Install

rex-roster needs Rex Server 1.1, which was a preview on 26 December 2026, so an update of Rex can break it. On an older server it does nothing.

1. Clone the repository and link it into Rex's configuration. Keep the name `rex-roster`, because the files load each other by it.

   ```sh
   git clone https://github.com/wekkit/rex-roster ~/dev/rex-roster
   ln -s ~/dev/rex-roster ~/.config/rex/rex-roster
   ```

2. Add this to `~/.config/rex/init.lua`. `setup` takes a function that binds a letter to an action, so you choose the prefix.

   ```lua
   require("rex-roster").setup(function(letter, action) rex.bind("ctrl+a>" .. letter, action) end)
   ```

3. Run `rex config reload`, then press `ctrl+a`, `a`.

## Use

| Action | Keys | Effect |
|---|---|---|
| `rex_roster_fold` | your prefix, then `a` | Shows the list, then folds and unfolds it. |
| `rex_roster_toggle` | none | Shows or hides the list in every tab. |
| `rex_roster_next_pane`, `rex_roster_previous_pane` | `cmd+]`, `cmd+[` | Move between panes and skip the list. They replace Rex's own keys. |

Click a line to go to that pane, or drag the list to move it in every tab. To jump to another tab, turn on Remote Control in Rex's Settings > General.

## Agents

An agent appears once it reports its status to Rex. `agents.lua` has the list of agents it knows: pi, Claude Code, Codex, OpenCode, Crush, Gemini, Cursor and Amp.

### Replies that need you

An agent shows as "needs you" when it reports the state `blocked`, such as for a permission or a question box. A reply that only ends with a question is reported as finished.

To mark such a reply too, let the agent print a second status record in its terminal when it stops. This uses Rex's [Program Status Protocol](https://www.superlogical.com/rex/docs/build/program-status.md):

```sh
printf '\033]7501;state=idle:id=run-intent.needs-you\033\\'
```

Remove it once you have answered:

```sh
printf '\033]7501;state=clear:id=run-intent.needs-you\033\\'
```

Print them to the agent's own terminal, for example from a pi extension.

## Development

| File | What it does |
|---|---|
| `init.lua` | Has the actions and the keys. |
| `block.lua` | Keeps the list up to date and draws it. |
| `panes.lua` | Opens, places and sizes the floating panes. |
| `agents.lua` | Reads what runs in each pane. |
| `view.lua` | Decides what the list shows. It makes no Rex calls. |
| `test.lua` | Tests `view.lua` and parts of `agents.lua`. |

Run the tests with `rex do test.lua`. After an edit, run `rex config reload`, because Rex does not notice changes behind the link.

The settings are in `~/.local/state/rex-roster`.

## License

[MIT](LICENSE)
