# Notes

A bar widget for the Omarchy shell for writing notes, with a live Markdown
preview:

<img src="preview.png" width="620" alt="The notes panel, with a list of notes and one open">

Click the icon to open the panel and type; notes save themselves.

## Notes folder

Each note is a Markdown file in `~/Documents/notes`, titled by its first line and
named after the moment it was first saved: `yyyy-MM-dd HHmmss-zzz.md`, for
example `2026-12-23 100157-894.md`. Any `.md` file put in the folder is listed
too.

## Writing

Markdown is previewed as you write: the line you're on, and any lines you
select, show their source, and the rest show headings, lists, tasks, quotes,
links, code, **bold**, _italic_ and ~~strikethrough~~. Code blocks are
shaded. Click a task's box to tick it.

To copy a code block, click its language, or the icon there if it has none.
`Ctrl+Click` copies inline code.

Images, tables, wiki links and links to files are shown as they're written.

Typing `(`, `[`, `{`, `"` or `` ` `` adds the closing one. With text selected, those
and `<`, `'`, `*`, `_`, `~` and `=` go around it instead.

Pressing Enter after ` ``` ` adds the closing one.

Enter in a list, a task list or a quote starts the next item. On an empty item,
Enter or Backspace moves it out a level, or ends the list. `Shift+Enter` starts a
plain line instead.

Lists can be numbered `1.`, `a.` or `i.`, also with capitals or `)`, and nested
ones can be of another kind. To change the kind of a list, type `a.` and a space
in an empty item. The numbers, letters and numerals follow when you add, delete,
move or indent an item. Letters and Roman numerals aren't part of Markdown, so
other apps show them as plain text.

## Keybindings

| Key                             | Action                                                 |
| ------------------------------- | ------------------------------------------------------ |
| `Ctrl+N`                        | New note                                               |
| `Ctrl+Alt+Up` `Ctrl+Alt+Down`   | Previous / next note                                   |
| `Ctrl+D`                        | Move the note to the trash                             |
| `Esc`                           | Clear the selection, or close                          |
| `Alt+Up` `Alt+Down`             | Move line up / down                                    |
| `Shift+Alt+Up` `Shift+Alt+Down` | Copy line up / down                                    |
| `Ctrl+Shift+K`                  | Delete line                                            |
| `Ctrl+Enter` `Ctrl+Shift+Enter` | Insert line below / above                              |
| `Ctrl+L`                        | Select line                                            |
| `Ctrl+]` `Ctrl+[`               | Indent / outdent (or `Tab` `Shift+Tab` on a selection) |
| `Tab`                           | Insert two spaces, or indent a list item               |
| `Alt+Enter` `Ctrl+Click`        | Open the link                                          |
| `Ctrl+Click`                    | Copy inline code                                       |
| `Ctrl+C` `Ctrl+X`               | With nothing selected, copy / cut the line             |

## Requirements

Everything the plugin runs comes with Omarchy: `gio` moves notes to the trash,
`xdg-open` opens links, and `bash` with the usual command-line tools lists the
notes. The plugin makes no network connections.

## Install

```bash
omarchy plugin add https://github.com/xcdtasif/om-pl-notes.git --enable --yes
omarchy restart shell
```

`add` clones the plugin into `~/.config/omarchy/plugins/xcdtasif.notes/` and
puts it on the right side of the bar. The restart makes sure the bar runs the
plugin's code: when the plugin was installed before since the shell last
started, the bar can otherwise keep the old code.

Leave out `--yes` and the installer asks where to put the widget.

To open and close the panel with `Super+N`, add a keybinding:

```bash
f=~/.config/hypr/bindings.lua
grep -q '"xcdtasif.notes"' "$f" ||
  sed -i --follow-symlinks '$a o.bind("SUPER + N", "Notes", { panel = "xcdtasif.notes" })' "$f"
```

Omarchy doesn't use `Super+N` itself. For another one, change `SUPER + N` in the
command. Running it again does no harm: it adds nothing when the file already
has a keybinding for the panel.

## Update

```bash
omarchy plugin update xcdtasif.notes
omarchy restart shell
```

The update shows the changes and asks before applying them. If they fill the
screen, press `q` to get to the question. The bar keeps running the old code
until the shell restarts. Your notes and the widget's place on the bar are kept.

## Uninstall

```bash
omarchy plugin remove xcdtasif.notes --yes
```

This takes the widget off the bar and deletes the plugin folder. Your notes stay
in `~/Documents/notes`.

If you added the keybinding, remove it too:

```bash
sed -i --follow-symlinks '/"xcdtasif.notes"/d' ~/.config/hypr/bindings.lua
```

## Formatting

Markdown, JSON and JavaScript files are formatted with Prettier. Its settings
are in `.prettierrc.yaml`, which turns off semicolons. Prettier does not format
the QML files.

```bash
npx --yes prettier@3.10.3 --write .
```

Use `--check` instead of `--write` to list unformatted files without changing
them.

## License

[MIT](LICENSE)
