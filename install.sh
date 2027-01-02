#!/usr/bin/env bash
# keybind-menu v2 installer. Run it from the downloaded or extracted folder:
#   bash install.sh [--no-bind] [--no-caelestia] [--no-path] [--shell NAME]
# Works whether list.lua sits next to this script or inside a share/ folder.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin="$HOME/.local/bin"
share="${XDG_DATA_HOME:-$HOME/.local/share}/keybind-menu"
cfg_home="${XDG_CONFIG_HOME:-$HOME/.config}"
store_dir="$cfg_home/keybind-menu"
custom_lua="$store_dir/custom.lua"
user_cfg="$cfg_home/caelestia/hypr-user.lua"
main_cfg="$cfg_home/hypr/hyprland.lua"
default_key='SUPER + ALT + K'

want_bind=1
want_caelestia=1
want_path=1
shell_name=$(basename "${SHELL:-sh}")

die() { echo "Error: $*" >&2; exit 1; }

usage() {
    cat <<'USAGE'
Usage: bash install.sh [options]
  --no-bind       do not add the default SUPER + ALT + K shortcut
  --no-caelestia  do not update the commands of Caelestia's own shortcuts
  --no-path       do not touch your shell's PATH
  --shell NAME    set up PATH for this shell (fish, zsh, bash, sh, ...)
                  default: your login shell ($SHELL)
  -h, --help      show this help
USAGE
}

while (($#)); do
    case $1 in
        --no-bind) want_bind=0 ;;
        --no-caelestia) want_caelestia=0 ;;
        --no-path) want_path=0 ;;
        --shell)   shift; shell_name=${1:?--shell needs a name} ;;
        -h|--help) usage; exit 0 ;;
        *) usage; die "unknown option: $1" ;;
    esac
    shift
done

# 0) locate the files (flat layout or share/ layout)
launcher="$here/keybind-menu"
if   [[ -f $here/list.lua ]];       then list_src="$here/list.lua"
elif [[ -f $here/share/list.lua ]]; then list_src="$here/share/list.lua"
else die "list.lua not found next to install.sh (or in share/). Re-download it, and check the browser didn't rename it (for example 'list (1).lua')."
fi
[[ -f $launcher ]] || die "keybind-menu launcher not found next to install.sh. Check the browser didn't rename it (for example 'keybind-menu (1)')."

# 1) dependencies
missing=()
for p in lua wofi wtype; do command -v "$p" >/dev/null 2>&1 || missing+=("$p"); done
if ((${#missing[@]})); then
    echo "Missing packages: ${missing[*]}"
    if command -v pacman >/dev/null 2>&1; then
        read -rp "Install them with pacman now? [Y/n] " ans || ans=n
        if [[ ${ans:-Y} =~ ^[Yy]$ ]]; then sudo pacman -S --needed "${missing[@]}"; fi
    else
        echo "Install them with your package manager, then re-run this script."
    fi
fi

# optional: wev is the fallback for pressing the new shortcut keys when python-gobject/gtk3 are missing
if ! command -v wev >/dev/null 2>&1 && command -v pacman >/dev/null 2>&1; then
    echo "Optional: 'wev' lets you press the new shortcut keys when adding or changing one."
    read -rp "Install wev with pacman now? [Y/n] " ans || ans=n
    if [[ ${ans:-Y} =~ ^[Yy]$ ]]; then sudo pacman -S --needed wev; fi
fi

# 2) files
install -Dm755 "$launcher" "$bin/keybind-menu"
install -Dm644 "$list_src" "$share/list.lua"
echo "Installed: $bin/keybind-menu"
echo "Installed: $share/list.lua"
for extra in capture.py input.py; do
    src=""
    if   [[ -f $here/$extra ]];       then src="$here/$extra"
    elif [[ -f $here/share/$extra ]]; then src="$here/share/$extra"; fi
    if [[ -n $src ]]; then
        install -Dm644 "$src" "$share/$extra"
        echo "Installed: $share/$extra"
    else
        echo "Note: $extra not found next to install.sh; the matching window will use a fallback (wev / wofi)."
    fi
done

# 3) PATH for your shell (only if ~/.local/bin isn't already on it)
add_rc_line() {
    local rc=$1
    mkdir -p "$(dirname "$rc")"
    touch "$rc"
    if grep -qE '\.local/bin|keybind-menu: PATH' "$rc"; then
        echo "PATH already mentioned in $rc, leaving it alone"
    else
        printf '\n# keybind-menu: PATH\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
        echo "Added ~/.local/bin to PATH in $rc (open a new terminal, or run: source $rc)"
    fi
}

if ((want_path)); then
    case ":$PATH:" in
        *":$bin:"*) echo "~/.local/bin is already on your PATH" ;;
        *)
            case $shell_name in
                fish)
                    if command -v fish >/dev/null 2>&1; then
                        fish -c 'fish_add_path $HOME/.local/bin'
                        echo "Added ~/.local/bin to fish's saved path (survives reboots)"
                    else
                        echo "fish not found; run later: fish_add_path ~/.local/bin"
                    fi ;;
                zsh)  add_rc_line "${ZDOTDIR:-$HOME}/.zshrc" ;;
                bash) add_rc_line "$HOME/.bashrc" ;;
                sh|dash|ash|ksh|mksh) add_rc_line "$HOME/.profile" ;;
                *) echo "Unknown shell '$shell_name': add $bin to your PATH manually (the keybind works without it)." ;;
            esac ;;
    esac
fi

# 4) hook your custom shortcuts into Hyprland (Caelestia's user config is loaded last
#    and survives updates). v1 put a plain hl.bind line here; v2 replaces it.
mkdir -p "$(dirname "$user_cfg")"
touch "$user_cfg"
v1_removed=0
if grep -qE 'hl\.bind\(.*keybind-menu|^-- keybind-menu$' "$user_cfg"; then
    sed -i -e '/hl\.bind(.*keybind-menu/d' -e '/^-- keybind-menu$/d' "$user_cfg"
    v1_removed=1
    echo "Removed the old v1 keybind line from $user_cfg (it is managed by v2 now)"
fi
if grep -qF "$custom_lua" "$user_cfg"; then
    echo "Loader already present in $user_cfg"
else
    printf '\ndo local f = io.open("%s") if f then f:close() dofile("%s") end end -- keybind-menu\n' \
        "$custom_lua" "$custom_lua" >> "$user_cfg"
    echo "Added the keybind-menu loader to $user_cfg"
fi
# A previous install may have put its bind line in the main config. Offer to remove
# just that line (a backup is kept) so the shortcut isn't registered twice.
if [[ -f $main_cfg ]] && grep -qE 'hl\.bind\(.*keybind-menu' "$main_cfg"; then
    echo "Found a previous keybind-menu shortcut in $main_cfg:"
    grep -nE 'hl\.bind\(.*keybind-menu' "$main_cfg" | sed 's/^/    /'
    ans=n
    if [[ -t 0 ]]; then read -rp "Remove only that line (backup: ${main_cfg}.bak)? [Y/n] " ans || ans=n; ans=${ans:-Y}; fi
    if [[ $ans =~ ^[Yy]$ ]]; then
        cp "$main_cfg" "${main_cfg}.bak"
        sed -i '/hl\.bind(.*keybind-menu/d' "$main_cfg"
        echo "Removed it. Original saved as ${main_cfg}.bak"
    else
        echo "Left it alone; the default shortcut can't be added while it is bound there."
    fi
elif [[ -f $main_cfg ]] && grep -qF "keybind-menu" "$main_cfg"; then
    echo "Note: $main_cfg mentions keybind-menu in a way I can't safely edit; check it if the shortcut is reported as in use."
fi

lua "$share/list.lua" init   # creates custom.tsv / custom.lua
# Caelestia's restart, screenshot, record... commands changed; also fixes old copies saved in custom.tsv.
# Asks before each replacement or removal.
if ((want_caelestia)); then
    lua "$share/list.lua" caelestia || echo "Could not update them; retry with: keybind-menu --update-caelestia"
fi
reload() { if command -v hyprctl >/dev/null 2>&1; then hyprctl reload >/dev/null 2>&1 || true; sleep 0.5; fi; }
reload

# 5) default shortcut, added through the tool so the "already in use?" check applies
if ((want_bind)); then
    if grep -qF "$bin/keybind-menu" "$store_dir/custom.tsv" 2>/dev/null; then
        echo "Launcher shortcut already set (see: keybind-menu --list)"
    elif out=$(lua "$share/list.lua" add "$default_key" "$bin/keybind-menu" 2>&1); then
        echo "$out"
        reload
    else
        echo "Could not add $default_key: $out"
        echo "Pick another with: keybind-menu --add \"SUPER + SHIFT + F1\" \"$bin/keybind-menu\""
    fi
fi

echo "Done. Press $default_key, or run: keybind-menu"
