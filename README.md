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

```bash
git clone https://github.com/<your-username>/keybind-menu.git
cd keybind-menu
./install.sh
```

`install.sh` offers to install missing packages with pacman, copies the files to `~/.local/bin` and `~/.local/share/keybind-menu`, and adds `SUPER + ALT + K` to `~/.config/caelestia/hypr-user.lua`. Pass `--no-bind` to skip the keybind.

### Manual install

```bash
sudo pacman -S --needed lua wofi wtype
install -Dm755 keybind-menu ~/.local/bin/keybind-menu
install -Dm644 share/list.lua ~/.local/share/keybind-menu/list.lua
```

Add the keybind to your Hyprland Lua config (for Caelestia, `~/.config/caelestia/hypr-user.lua`, which updates don't overwrite):

```lua
hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/keybind-menu"))
```

Then reload with `hyprctl reload`.

### fish shell

If `keybind-menu` isn't found in a terminal, add `~/.local/bin` to fish's path once (it is saved across reboots):

```fish
fish_add_path ~/.local/bin
```

Hyprland binds don't depend on this because the bind uses the full path.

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

- **Labels for special-workspace toggles:** edit the `names = { ... }` table in `share/list.lua` (installed copy: `~/.local/share/keybind-menu/list.lua`).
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
- **`keybinds.lua failed: ...`:** open an issue with the error; the stub probably needs another function.
- **Check the bind is registered:** `hyprctl binds | grep -A8 "key: K"` and `hyprctl configerrors`.
- **Clipboard/emoji items don't work:** Caelestia launches `fuzzel` for those. If `fuzzel` fails to start (for example a `libresvg` version mismatch after a partial Arch update), that's a package problem and is unrelated to keybind-menu.

## Uninstall

```bash
./uninstall.sh
```

This removes the installed files and the keybind line from `hypr-user.lua`.

## License

MIT, see [LICENSE](LICENSE).
