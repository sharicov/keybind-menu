#!/usr/bin/env bash
# Removes keybind-menu and its keybind.
set -euo pipefail
rm -f "$HOME/.local/bin/keybind-menu"
rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/keybind-menu"
user_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia/hypr-user.lua"
if [[ -f $user_cfg ]]; then sed -i '/keybind-menu/d' "$user_cfg"; fi
if command -v hyprctl >/dev/null 2>&1; then hyprctl reload >/dev/null 2>&1 || true; fi
echo "keybind-menu removed."
