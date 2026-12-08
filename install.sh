#!/usr/bin/env bash
# keybind-menu installer. Run it from the downloaded or extracted folder:
#   bash install.sh [--no-bind] [--no-path] [--shell NAME]
# Works whether list.lua sits next to this script or inside a share/ folder.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin="$HOME/.local/bin"
share="${XDG_DATA_HOME:-$HOME/.local/share}/keybind-menu"
user_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia/hypr-user.lua"
main_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
bind_line='hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/keybind-menu"))'

want_bind=1
want_path=1
shell_name=$(basename "${SHELL:-sh}")

die() { echo "Error: $*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage: bash install.sh [options]
  --no-bind       do not add the SUPER + ALT + K keybind
  --no-path       do not touch your shell's PATH
  --shell NAME    set up PATH for this shell (fish, zsh, bash, sh, ...)
                  default: your login shell ($SHELL)
  -h, --help      show this help
EOF
}

while (($#)); do
    case $1 in
        --no-bind) want_bind=0 ;;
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

# 2) files
install -Dm755 "$launcher" "$bin/keybind-menu"
install -Dm644 "$list_src" "$share/list.lua"
echo "Installed: $bin/keybind-menu"
echo "Installed: $share/list.lua"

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

# 4) keybind (SUPER + ALT + K) in Caelestia's user config
if ((want_bind)); then
    if [[ -f $main_cfg ]] && grep -qF "keybind-menu" "$main_cfg"; then
        echo "Warning: $main_cfg already contains a keybind-menu line; remove it to avoid registering the bind twice."
    fi
    mkdir -p "$(dirname "$user_cfg")"
    touch "$user_cfg"
    if grep -qF "keybind-menu" "$user_cfg"; then
        echo "Keybind already present in $user_cfg"
    else
        printf '\n-- keybind-menu\n%s\n' "$bind_line" >> "$user_cfg"
        echo "Added SUPER + ALT + K to $user_cfg"
    fi
    if command -v hyprctl >/dev/null 2>&1; then hyprctl reload >/dev/null 2>&1 || true; fi
fi

echo "Done. Press SUPER + ALT + K, or run: keybind-menu"
