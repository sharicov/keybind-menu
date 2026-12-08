#!/usr/bin/env bash
# Installs keybind-menu for the current user. Use --no-bind to skip adding the keybind.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin="$HOME/.local/bin"
share="${XDG_DATA_HOME:-$HOME/.local/share}/keybind-menu"
user_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia/hypr-user.lua"
bind_line='hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/keybind-menu"))'
want_bind=1
[[ ${1:-} == --no-bind ]] && want_bind=0

# 1) dependencies
missing=()
for p in lua wofi wtype; do command -v "$p" >/dev/null 2>&1 || missing+=("$p"); done
if ((${#missing[@]})); then
    echo "Missing packages: ${missing[*]}"
    if command -v pacman >/dev/null 2>&1; then
        read -rp "Install them with pacman now? [Y/n] " ans
        if [[ ${ans:-Y} =~ ^[Yy]$ ]]; then sudo pacman -S --needed "${missing[@]}"; fi
    else
        echo "Install them with your package manager, then re-run this script."
    fi
fi

# 2) files
install -Dm755 "$here/keybind-menu" "$bin/keybind-menu"
install -Dm644 "$here/share/list.lua" "$share/list.lua"
echo "Installed: $bin/keybind-menu and $share/list.lua"

# 3) keybind (Super+Alt+K) in Caelestia's user config
if ((want_bind)); then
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

case ":$PATH:" in
    *":$bin:"*) ;;
    *) echo "Note: $bin is not in your PATH. For fish: fish_add_path ~/.local/bin" ;;
esac
echo "Done. Press SUPER + ALT + K, or run: keybind-menu"
