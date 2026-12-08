#!/usr/bin/env bash
# Removes keybind-menu, its keybind, and the PATH line install.sh added (bash/zsh/sh).
set -euo pipefail
rm -f "$HOME/.local/bin/keybind-menu"
rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/keybind-menu"

user_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia/hypr-user.lua"
if [[ -f $user_cfg ]]; then sed -i '/keybind-menu/d' "$user_cfg"; fi

for rc in "${ZDOTDIR:-$HOME}/.zshrc" "$HOME/.bashrc" "$HOME/.profile"; do
    if [[ -f $rc ]] && grep -qF 'keybind-menu: PATH' "$rc"; then
        sed -i '/# keybind-menu: PATH/,+1d' "$rc"
        echo "Removed PATH line from $rc"
    fi
done

if command -v hyprctl >/dev/null 2>&1; then hyprctl reload >/dev/null 2>&1 || true; fi
echo "keybind-menu removed. (If you use fish, ~/.local/bin stays on fish's path; that's harmless.)"
