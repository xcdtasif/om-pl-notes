# Notes

A bar widget for the Omarchy shell for writing notes. Click the icon to open the
panel and type; notes save themselves.

Each note is a Markdown file in `~/Documents/notes`, titled by its first line and named
after the moment it was first saved: `yyyy-MM-dd HHmmss-zzz.md`, for example
`2026-12-23 100157-894.md`. Any `.md` file put in the folder is listed too.

Markdown is previewed as you write: the line you're on, and any lines you
select, show their source, and the rest show headings, lists, tasks, quotes,
links, code, **bold**, _italic_ and ~~strikethrough~~. Code blocks are
shaded. Click a task's box to tick it.

Typing `(`, `[`, `{`, `"` or `` ` `` adds the closing one. With text selected, those
and `<`, `'`, `*`, `_`, `~` and `=` go around it instead.

Pressing Enter after ` ``` ` adds the closing one.

| Key                             | Action                                                 |
| ------------------------------- | ------------------------------------------------------ |
| `Ctrl+N`                        | New note                                               |
| `Ctrl+Alt+Up` `Ctrl+Alt+Down`   | Previous / next note                                   |
| `Ctrl+D`                        | Move the note to the trash                             |
| `Esc`                           | Close                                                  |
| `Alt+Up` `Alt+Down`             | Move line up / down                                    |
| `Shift+Alt+Up` `Shift+Alt+Down` | Copy line up / down                                    |
| `Ctrl+Shift+K`                  | Delete line                                            |
| `Ctrl+Enter` `Ctrl+Shift+Enter` | Insert line below / above                              |
| `Ctrl+L`                        | Select line                                            |
| `Ctrl+]` `Ctrl+[`               | Indent / outdent (or `Tab` `Shift+Tab` on a selection) |
| `Tab`                           | Insert two spaces                                      |
| `Alt+Return` `Ctrl+click`       | Open the link                                          |
| `Ctrl+C` `Ctrl+X`               | With nothing selected, copy / cut the line             |

To open and close it from a hotkey, add this to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + N", "Notes", { panel = "xcdtasif.notes" })
```
