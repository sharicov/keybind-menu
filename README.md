# keybind-menu

A searchable, human-readable keybind menu for **Hyprland with a Lua config** (built for [Caelestia](https://github.com/caelestia-dots)), in the spirit of the PowerToys shortcut guide.

`hyprctl binds` only shows things like `HL.Dispatcher(exec_cmd) 192` or `function: 0x5605e0db4700` for Lua binds, which tells you nothing. keybind-menu runs your real `keybinds.lua` against a stub of the Hyprland API and records what each shortcut does, so you get lines like:

```
SUPER + T                  Run: foot
CTRL + SHIFT + Escape      Toggle system monitor (btop)
SUPER + 3                  Go to workspace 3
SUPER + left mouse button  Drag window
```

Type to filter, then press Enter or click an item to run it.

## Features

- Human-readable labels generated from your actual config, so they never go stale
- Fuzzy search through [wofi](https://hg.sr.ht/~scoopta/wofi)
- Click/Enter runs the command (command binds run exactly what the shortcut runs; other binds replay the key combo with `wtype`)
- `keybind-menu --list` prints the table in the terminal
- No daemon and no cache: the list is rebuilt every time you open it

## Requirements

- Arch Linux (or anything with the packages below)
- Hyprland with a **Lua config** (`hl.bind`, `hl.dsp.*`), tested with Caelestia's layout
- `lua`, `wofi`, `wtype`
- `column` (util-linux) and `setsid` come with Arch; `notify-send` (libnotify) is optional

## Install

Download the repo (clone it, or **Code > Download ZIP** and unzip it), open a terminal in that folder, and run:

```bash
bash install.sh
```

Use `bash install.sh` rather than `./install.sh`: GitHub zips and web uploads drop the executable bit, and `bash` doesn't need it.

The installer works from wherever you put the files (the downloaded folder or the extracted zip) and:

1. Checks for `lua`, `wofi` and `wtype`, and offers to install missing ones with pacman.
2. Copies the launcher to `~/.local/bin/keybind-menu` and `list.lua` to `~/.local/share/keybind-menu/`.
3. Adds `~/.local/bin` to your PATH for your login shell, unless it is already there:

   | Shell | What it does |
   | --- | --- |
   | fish | `fish_add_path ~/.local/bin` (saved across reboots) |
   | zsh | appends an `export PATH=...` line to `~/.zshrc` (or `$ZDOTDIR/.zshrc`) |
   | bash | appends an `export PATH=...` line to `~/.bashrc` |
   | sh, dash, ksh | appends an `export PATH=...` line to `~/.profile` |
   | anything else | tells you to add it yourself; the keybind works without it |

4. Adds `SUPER + ALT + K` to `~/.config/caelestia/hypr-user.lua` and reloads Hyprland.

Options:

```text
--no-bind       skip the keybind
--no-path       don't touch your shell's PATH
--shell NAME    set up PATH for NAME (fish, zsh, bash, sh) instead of your login shell
```

`list.lua` may sit next to `install.sh` or inside a `share/` folder; both layouts work. Re-running the installer is safe: it won't duplicate the PATH line or the keybind.

### Manual install

```bash
sudo pacman -S --needed lua wofi wtype
install -Dm755 keybind-menu ~/.local/bin/keybind-menu
install -Dm644 list.lua ~/.local/share/keybind-menu/list.lua
```

Add the keybind to your Hyprland Lua config (for Caelestia, `~/.config/caelestia/hypr-user.lua`, which updates don't overwrite):

```lua
hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/keybind-menu"))
```

Then run `hyprctl reload`. In fish, add the path once with `fish_add_path ~/.local/bin`.

## Usage

| Action | Result |
| --- | --- |
| `SUPER + ALT + K` | Open the menu |
| Type | Filter the list |
| Enter / click | Run the selected shortcut |
| `Esc` | Close without running anything |
| `keybind-menu --list` | Print the table in the terminal |

How clicking works:

- **Command binds** (terminal, browser, file explorer, screenshots, etc.) run their command directly. This is reliable.
- **Other binds** (workspace switching, window actions) close the menu and send the key combo through `wtype`. This is best effort.
- **Mouse binds** can't be triggered from the menu; you get a notification instead.

## Customize

- **Labels for special-workspace toggles:** edit the `names = { ... }` table in `list.lua` (installed copy: `~/.local/share/keybind-menu/list.lua`).
- **Mouse button names:** `pretty()` in `list.lua` renames `mouse:272/273/274`.
- **Different keybinds file:** set `KEYBINDS_FILE=/path/to/keybinds.lua` (default: `~/.config/hypr/hyprland/keybinds.lua`).
- **Menu appearance:** wofi reads `~/.config/wofi/config` and `~/.config/wofi/style.css`.

## How it works

1. `list.lua` defines a fake `hl` table whose `hl.dsp.*` functions return labels instead of dispatchers, and a stub for Caelestia's `utils.functions` helper module.
2. It loads your real `variables.lua` and `keybinds.lua` with that stub, so every `hl.bind` call is recorded with its key and label.
3. For binds whose action is a custom Lua function, the label comes from the variable name (`vars.kbNormalizeWindow` becomes "Normalize window").
4. `keybind-menu` pipes the result through `column` into `wofi --dmenu` and handles the selection.

## Limitations

- It targets Caelestia's config layout (`hyprland/keybinds.lua`, `variables.lua`, `create_bind`, `utils.functions`). Other Lua configs may need small changes to the stubs in `list.lua`.
- Only binds created by the loaded `keybinds.lua` are listed. Binds defined in other files are not.
- If your `variables.lua` calls Hyprland functions the stub doesn't cover, loading may fail. The error is printed as `keybinds.lua failed: ...`.
- Replaying key combos with `wtype` can't trigger mouse binds and may not work for every bind.

## Troubleshooting

- **Nothing happens on the shortcut:** run `keybind-menu` in a terminal. If it says the file isn't executable, run `chmod +x ~/.local/bin/keybind-menu`.
- **`list.lua not found` from the installer:** the browser may have renamed a download (for example `list (1).lua`). Rename it back and rerun.
- **`keybind-menu: command not found`:** open a new terminal so the PATH change applies (or `source` the file the installer named).
- **`keybinds.lua failed: ...`:** open an issue with the error; the stub probably needs another function.
- **Check the bind is registered:** `hyprctl binds | grep -A8 "key: K"` and `hyprctl configerrors`.
- **Clipboard/emoji items don't work:** Caelestia launches `fuzzel` for those. If `fuzzel` fails to start (for example a `libresvg` version mismatch after a partial Arch update), that's a package problem and is unrelated to keybind-menu.

## Uninstall

```bash
bash uninstall.sh
```

This removes the installed files, the keybind line from `hypr-user.lua`, and the PATH line the installer added to `.bashrc`, `.zshrc` or `.profile`. On fish, `~/.local/bin` stays on the saved path, which is harmless.

## License

MIT, see [LICENSE](LICENSE).
