# keybind-menu v2

A searchable, human-readable keybind menu for **Hyprland with a Lua config** (built for [Caelestia](https://github.com/caelestia-dots)), in the spirit of the PowerToys shortcut guide. **v2 can now change your shortcuts too.**

`hyprctl binds` only shows things like `HL.Dispatcher(exec_cmd) 192` or `function: 0x5605e0db4700` for Lua binds. keybind-menu runs your real `keybinds.lua` against a stub of the Hyprland API and records what each shortcut does:

```
SUPER + T                  Run: foot
CTRL + SHIFT + Escape      Toggle system monitor (btop)
SUPER + 3                  Go to workspace 3
SUPER + left mouse button  Drag window
```

## What's new in v2

Pick any entry in the menu and you get: **Run**, **Change app**, **Change shortcut**, and **Reset to default** (or **Remove shortcut** for ones you added). The first line of the list is **Add a new shortcut...**

| You want | Menu | Command line |
| --- | --- | --- |
| `SUPER + E` to open cosmic-files instead of thunar | entry > Change app | `keybind-menu --set "SUPER + E" cosmic-files` |
| keybind-menu on `SUPER + SHIFT + F1` instead of `SUPER + ALT + K` | entry > Change shortcut | `keybind-menu --move "SUPER + ALT + K" "SUPER + SHIFT + F1"` |
| a brand new shortcut | Add a new shortcut... | `keybind-menu --add "SUPER + SHIFT + F2" cosmic-files` |
| undo a change | entry > Reset to default | `keybind-menu --reset "SUPER + E"` |
| undo everything | | `keybind-menu --reset-all` |
| just check a key | | `keybind-menu --check "SUPER + SHIFT + F1"` |

**Keys are checked before anything is saved.** A new key combination is compared (ignoring case and modifier order, so `shift+super+f1` equals `SUPER + SHIFT + F1`) against:

1. everything in your `keybinds.lua`,
2. shortcuts you already changed or added with keybind-menu,
3. what the running Hyprland really has bound (`hyprctl binds -j`), which also catches binds from other files.

If the combination is taken you are told what uses it. In the menu you are asked again; on the command line you get exit code 1. Other safety checks: bare letters with no modifier are refused (they would stop you typing), and a command that isn't in your `PATH` is refused unless you add `--force`.

**Entering a key combination.** Add and Change shortcut open a small window in the same dark style as the menu (it loads your `~/.config/wofi/style.css` too): **"Press your desired key combination"**. Press the keys (for example `super+a`); the modifiers you hold are shown live, and the window closes by itself. `Esc` cancels and `Tab` switches to a list picker where typing `su` offers *super*, `ct` or `control` offers *ctrl*, `sh` offers *shift*, then you choose the key.

The combination is checked as soon as you press it: if it is taken, you are told what uses it and press another one. While the window is open your other shortcuts are paused (Hyprland is switched to an empty submap), so combinations that are already bound reach the window instead of running. Hyprland is switched back when you finish, cancel or time out (30 s), and a separate timer switches it back after 40 s even if keybind-menu is killed. If you ever get stuck, run `hyprctl dispatch 'hl.dsp.submap("reset")'`.

The window needs `capture.py` plus `python-gobject` and `gtk3` (present on most desktops). Without them keybind-menu falls back to a plain checkered [`wev`](https://git.sr.ht/~sircmpwn/wev) window (click it once, then press the keys; what it received is logged in `~/.cache/keybind-menu/wev.log`). Set `KEYBIND_MENU_CAPTURE=0` to skip pressing keys and use the list directly, or `KEYBIND_MENU_CAPTURE_UI=wev` to force the wev window. Try it on its own with `keybind-menu --capture-test`.

Shortcuts are shown and typed without spaces and in lower case (`super+shift+f1`, `ctrl+alt+t`), so you can also search the menu for `super+e`. In the Hyprland config the tool still writes the familiar `SUPER + SHIFT + F1` form.

### Optional app shortcuts

`install.sh` offers these one by one. It checks what is installed first and asks before installing anything or replacing a key that is already in use:

| Shortcut | What it does | Needs |
| --- | --- | --- |
| `SUPER + A` | [trex](https://github.com/amebalabs/trex-linux): copy text from the screen (English, Hebrew, Russian) | `trex-ocr` (PyPI, in `~/.venv`), `grim slurp wl-clipboard zbar tesseract tesseract-data-eng tesseract-data-heb tesseract-data-rus` |
| `SUPER + E` | Open cosmic-files (replaces Caelestia's file explorer shortcut) | `cosmic-files` |
| `SUPER + I` | Open [FlightDeck](https://github.com/AstraSuite/FlightDeck) | `astra-flightdeck` (AUR, with paru or yay) |
| `SUPER + SHIFT + B` | Move the window to the blueman workspace | `blueman` |

Skip them all with `bash install.sh --no-apps`. To change the list, edit the `app_shortcut` lines at the end of `install.sh`.

### After a Caelestia update

Caelestia's commands change between versions, sometimes before its own `keybinds.lua` catches up. `install.sh` offers to fix the affected shortcuts; after a later Caelestia update, run:

```bash
keybind-menu --update-caelestia
```

**It asks before every replacement or removal**, showing the command now and after. Press `y` to accept; anything else leaves the shortcut as it is. `--update-caelestia --yes` accepts everything.

It also offers to remove fixes you no longer need, when Caelestia's own shortcut on that key now does the same. Shortcuts you added yourself are never offered for removal.

It offers to set the shell shortcuts (stop, restart) to call `qs` directly:

| Shortcut (default) | Command |
| --- | --- |
| `CTRL + SUPER + SHIFT + R` (stop) | `qs -c caelestia kill` |
| `CTRL + SUPER + ALT + R` (restart) | `qs -c caelestia kill; qs -c caelestia -n -d` |

In the menu they are listed as **caelestia restart** and **caelestia stop**, so you can search for those names.

If you have the rewritten `caelestia-cli` (December 2026, for example `caelestia-cli-git`), it also updates:

| Shortcut (default) | Old | New |
| --- | --- | --- |
| `Print` | `caelestia screenshot` | `caelestia screenshot -c` |
| `SUPER + SHIFT + S`, `SUPER + SHIFT + ALT + S` | global `screenshotFreeze` / `screenshot` | `caelestia screenshot region -e` |
| `CTRL + ALT + R` | `caelestia record` | `caelestia record toggle` |
| `SUPER + ALT + R` | `caelestia record -s` | `caelestia record toggle -s` |
| `SUPER + SHIFT + ALT + R` | `caelestia record -r` | `caelestia record toggle region` |
| `SUPER + V`, `SUPER + ALT + V` | `caelestia clipboard`, `clipboard -d` | `clipboard pick`, `clipboard delete` |
| `SUPER + Period` | `caelestia emoji -p` | `caelestia emoji pick` |
| `SUPER + ALT + L` (restore lock) | uses `caelestia shell -d` | starts the shell with `qs`, then locks |

The screenshot shortcuts are left alone while your running shell still provides the old ones. Older copies saved in `custom.tsv` are updated too, and commands it doesn't recognise are not touched.

- Caelestia's dotfiles from 28 December 2026 onwards already use the new commands; there only the stop/restart shortcuts need changing.
- Skip it during install: `bash install.sh --no-caelestia`
- Go back to Caelestia's own command, for example after switching back to an older CLI: `keybind-menu --reset "SUPER + SHIFT + S"`
- `--reset-all` also drops these fixes; run `--update-caelestia` again afterwards
- Change the commands: edit the `SHELL_...` and `SHOT_...` lines at the top of `list.lua`

### How changes are stored

Your keybinds.lua is **never edited**. Changes are saved to `~/.config/keybind-menu/custom.tsv`, and a generated `~/.config/keybind-menu/custom.lua` unbinds the old key and binds the new one. The installer adds one loader line to `~/.config/caelestia/hypr-user.lua` (which Caelestia loads after its own config and doesn't overwrite on updates). Every change runs `hyprctl reload`, then reports config errors that mention keybind-menu.

### What can and can't be changed

- **Change app**: works on every shortcut except mouse binds. On a built-in action (workspace switching, close window...) it replaces the action with your command. Use Reset to get it back.
- **Change shortcut**: works for **command binds** (those labelled `Run: ...`, `caelestia restart` and `caelestia stop`, including Caelestia's global shortcuts) and for ones you added. Built-in actions and Lua-function binds can't be moved because their action can't be copied to a new key; keybind-menu tells you so.
- **Mouse binds** can't be edited or created.
- Bind flags such as `locked`/`repeating` are kept when you move or edit a shortcut.

**Typing fields.** Text fields (parameters, search letters) open a small window in the same style with a real text box: arrows, Shift+arrows, Ctrl+arrows (by word), Home/End, Ctrl+Backspace all work, plus emacs keys: `Ctrl+A` start of line, `Ctrl+E` end, `Ctrl+B`/`Ctrl+F` left/right, `Alt+B`/`Alt+F` by word, `Ctrl+K` delete to end, `Ctrl+U` delete to start, `Ctrl+W` delete word. **Change parameters** fills in the current parameters so you edit them in place. Needs `input.py` and python-gobject/gtk3; otherwise a wofi prompt is used (set `KEYBIND_MENU_INPUT_UI=wofi` to force it).

**Navigation.** After adding, changing or resetting a shortcut you are back in the main list. `Esc` in a sub-step goes back one level; `Esc` in the main list closes the menu. Running a shortcut closes the menu.

## Features

- Human-readable labels generated from your actual config, so they never go stale
- Fuzzy search through [wofi](https://hg.sr.ht/~scoopta/wofi)
- Run, change, move, add and reset shortcuts from the menu or the command line
- Conflict checking against the config and the live Hyprland state
- No daemon and no cache: the list is rebuilt every time you open it

## Requirements

- Arch Linux (or anything with the packages below)
- Hyprland with a **Lua config** (`hl.bind`, `hl.unbind`, `hl.dsp.*`), tested with Caelestia's layout
- `lua`, `wofi`, `wtype` (optional: `wev` for pressing the shortcut keys)
- `column` (util-linux) and `setsid` come with Arch; `notify-send` (libnotify) and `hyprctl` (part of Hyprland) are used when present

## Install

Download the repo (clone it, or **Code > Download ZIP** and unzip it), open a terminal in that folder and run:

```bash
bash install.sh
```

Use `bash install.sh` rather than `./install.sh`: GitHub zips and web uploads drop the executable bit.

The installer:

1. Checks for `lua`, `wofi` and `wtype`, and offers to install missing ones with pacman.
2. Copies the launcher to `~/.local/bin/keybind-menu` and `list.lua` to `~/.local/share/keybind-menu/`.
3. Adds `~/.local/bin` to your PATH for your login shell, unless it is already there (fish, zsh, bash, sh/dash/ksh; otherwise it tells you).
4. Adds the loader line to `~/.config/caelestia/hypr-user.lua`. **Upgrading from v1:** the old `hl.bind(... keybind-menu)` line is removed and replaced by a managed shortcut, so you can now move it from the menu.
5. Updates the commands of Caelestia's own shortcuts (see above).
6. Adds `SUPER + ALT + K` (through the same conflict check) and reloads Hyprland.

Options: `--no-bind` (skip the default shortcut), `--no-caelestia` (leave Caelestia's own shortcuts alone), `--no-apps` (don't offer the app shortcuts), `--no-path`, `--shell NAME`. Re-running is safe.

## Usage

| Action | Result |
| --- | --- |
| open the menu (default `SUPER + ALT + K`) | list of shortcuts, with **Add a new shortcut...** on top; the search line shows a hint |
| type | filter the list |
| double-click (or Enter on) an entry | action menu: Run, Change app, Change shortcut, Reset |
| `Esc` | close without doing anything |
| `keybind-menu --list` | print the table in the terminal |

**Run** on a command bind runs exactly that command. Other binds close the menu and replay the key combo with `wtype` (best effort). Mouse binds can't be triggered.

**Choosing an app:** Change app and Add show a list of your installed apps (from `.desktop` files). Type any part of the name or command to filter, double-click to pick. "Type a command manually (with arguments)..." is the first line for anything else (terminal apps such as btop are not listed): autocomplete the program name from your PATH, `~/.cargo/bin`, `~/.local/bin` and your login shell's PATH, then type the arguments (`--qr --open-urls`). If the program is not in Hyprland's own PATH, its full path is stored for you, because Hyprland starts programs with its own environment. If you have more than 250 apps, you are first asked for 3+ letters from the app name (anywhere in it) to keep the list small and fast; change the limit with `KEYBIND_MENU_APP_LIST_MAX`.

Typed input (new key, manual command) uses a wofi prompt with an empty list: type and press Enter, `Esc` cancels. If your wofi doesn't return typed text, use the command-line forms above, which do the same thing.

## Customize

- **Labels for special-workspace toggles:** edit the `names = { ... }` table in `list.lua`.
- **Different keybinds file:** `KEYBINDS_FILE=/path/to/keybinds.lua`.
- **List binds from extra files too:** `KEYBIND_MENU_EXTRA=/path/a.lua:/path/b.lua` (they are executed against the stub API, so only point it at config files).
- **Menu appearance:** `~/.config/wofi/config` and `~/.config/wofi/style.css`.

## How it works

1. `list.lua` defines a fake `hl` whose `hl.dsp.*` functions return labels instead of dispatchers, plus a stub of Caelestia's `utils.functions`.
2. It loads your real `variables.lua`, your overrides from `~/.config/caelestia/hypr-vars.lua`, and `keybinds.lua`, recording every `hl.bind` (key, label, command, flags).
3. It then applies your saved changes from `custom.tsv` (an unbind or a bind each), giving the effective list.
4. Edits rewrite `custom.tsv` and regenerate `custom.lua`; `keybind-menu` reloads Hyprland.

## Limitations

- It targets Caelestia's layout (`hyprland/keybinds.lua`, `variables.lua`, `utils.functions`). Other Lua configs may need small changes to the stubs.
- Only binds from the loaded `keybinds.lua` (and `KEYBIND_MENU_EXTRA`) are listed. Other binds are still found by the conflict check, via `hyprctl`.
- Your changes work because Hyprland loads `custom.lua` **after** `keybinds.lua`. That holds for Caelestia's `hypr-user.lua`; keep the loader line at the end of that file.
- `hl.unbind` must match the original key text exactly; keybind-menu always uses the text from your config, so don't hand-edit `custom.tsv` keys.

## Troubleshooting

- **A change doesn't take effect:** `hyprctl configerrors`, and `hyprctl binds | grep -B2 -A6 "key: F1"`. Check the loader line is still the last thing in `hypr-user.lua`.
- **`keybind-menu: command not found`:** open a new terminal so the PATH change applies.
- **`list.lua not found` from the installer:** the browser may have renamed a download (for example `list (1).lua`). Rename it back and rerun.
- **`keybinds.lua failed: ...`:** open an issue with the error; the stub probably needs another function.
- **Clipboard/emoji items don't work:** Caelestia launches `fuzzel` for those; if it fails to start (for example a `libresvg` mismatch after a partial Arch update) that's a package problem unrelated to keybind-menu.

## Uninstall

```bash
bash uninstall.sh          # keeps your saved changes in ~/.config/keybind-menu
bash uninstall.sh --purge  # removes those too
```

This removes the installed files, the loader line and the PATH line the installer added. Shortcuts you changed return to their defaults because the loader is gone.

## License

MIT, see [LICENSE](LICENSE).
