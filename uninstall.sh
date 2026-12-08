#!/usr/bin/env bash
# Removes keybind-menu, its loader line, and the PATH line install.sh added (bash/zsh/sh).
# Your saved shortcut changes (~/.config/keybind-menu) are kept unless you pass --purge.
set -euo pipefail
purge=0
[[ ${1:-} == --purge ]] && purge=1

rm -f "$HOME/.local/bin/keybind-menu"
rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/keybind-menu"

cfg_home="${XDG_CONFIG_HOME:-$HOME/.config}"
user_cfg="$cfg_home/caelestia/hypr-user.lua"
if [[ -f $user_cfg ]]; then sed -i '/keybind-menu/d' "$user_cfg"; fi

for rc in "${ZDOTDIR:-$HOME}/.zshrc" "$HOME/.bashrc" "$HOME/.profile"; do
    if [[ -f $rc ]] && grep -qF 'keybind-menu: PATH' "$rc"; then
        sed -i '/# keybind-menu: PATH/,+1d' "$rc"
        echo "Removed PATH line from $rc"
    fi
done

if ((purge)); then
    rm -rf "$cfg_home/keybind-menu"
    echo "Removed saved shortcut changes."
elif [[ -d $cfg_home/keybind-menu ]]; then
    echo "Kept $cfg_home/keybind-menu (your saved changes). Delete it, or run with --purge, to remove them."
fi

if command -v hyprctl >/dev/null 2>&1; then hyprctl reload >/dev/null 2>&1 || true; fi
echo "keybind-menu removed. Shortcuts you changed through it go back to their defaults."
echo "(If you use fish, ~/.local/bin stays on fish's path; that's harmless.)"
