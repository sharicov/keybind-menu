#!/usr/bin/env bash
# keybind-menu v2 installer. Run it from the downloaded or extracted folder:
#   bash install.sh [--no-bind] [--no-caelestia] [--no-apps] [--no-path] [--shell NAME]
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
want_apps=1
want_path=1
shell_name=$(basename "${SHELL:-sh}")

die() { echo "Error: $*" >&2; exit 1; }

usage() {
    cat <<'USAGE'
Usage: bash install.sh [options]
  --no-bind       do not add the default SUPER + ALT + K shortcut
  --no-caelestia  do not update the commands of Caelestia's own shortcuts
  --no-apps       do not offer the app shortcuts (trex, cosmic-files, flightdeck, blueman)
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
        --no-apps) want_apps=0 ;;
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

# 6) optional app shortcuts. Each one is a question, packages are only installed if missing,
#    and a key that already does something else is only replaced after a yes.
ask_yn() {   # ask_yn QUESTION DEFAULT(y|n); no answer (no terminal) counts as no
    local a hint='[y/N]'
    [[ $2 == y ]] && hint='[Y/n]'
    read -rp "$1 $hint " a || { echo; return 1; }
    [[ ${a:-$2} =~ ^[Yy]([Ee][Ss])?$ ]]
}
need_pkgs() {   # need_pkgs PACKAGE... : offer to install the missing ones from the Arch repositories
    local miss
    if ! command -v pacman >/dev/null 2>&1; then
        echo "  pacman not found; make sure these are installed: $*"; return 0
    fi
    miss=$(pacman -T "$@" || true)   # prints only the packages that are not installed
    if [[ -z $miss ]]; then echo "  Packages already installed: $*"; return 0; fi
    miss=${miss//$'\n'/ }
    ask_yn "  Missing packages: $miss. Install them with pacman?" y || return 1
    # shellcheck disable=SC2086
    sudo pacman -S --needed $miss
}
trex_bin() {
    if [[ -x $HOME/.venv/bin/trex ]]; then echo "$HOME/.venv/bin/trex"; else command -v trex 2>/dev/null; fi
}
need_trex() {
    need_pkgs grim slurp wl-clipboard zbar tesseract tesseract-data-eng tesseract-data-heb tesseract-data-rus || return 1
    if [[ -n $(trex_bin) ]]; then echo "  trex already installed: $(trex_bin)"; return 0; fi
    ask_yn "  trex is not installed. Install trex-ocr from PyPI into ~/.venv?" y || return 1
    [[ -x $HOME/.venv/bin/python ]] || python3 -m venv "$HOME/.venv" || return 1
    "$HOME/.venv/bin/python" -m pip install trex-ocr || return 1
    [[ -n $(trex_bin) ]]
}
need_cosmic() {
    if command -v cosmic-files >/dev/null 2>&1; then echo "  cosmic-files already installed"; return 0; fi
    need_pkgs cosmic-files
}
need_flightdeck() {
    local helper=""
    if command -v flightdeck >/dev/null 2>&1; then echo "  flightdeck already installed"; return 0; fi
    for h in paru yay; do if command -v "$h" >/dev/null 2>&1; then helper=$h; break; fi; done
    if [[ -z $helper ]]; then echo "  flightdeck is in the AUR (astra-flightdeck) and needs paru or yay, which I can't find."; return 1; fi
    ask_yn "  flightdeck is not installed. Install astra-flightdeck from the AUR with $helper?" y || return 1
    "$helper" -S --needed astra-flightdeck
}
need_blueman() {
    if command -v blueman-manager >/dev/null 2>&1; then echo "  blueman already installed"; return 0; fi
    need_pkgs blueman
}
lst() { KEYBIND_MENU_EXTRA="$user_cfg" lua "$share/list.lua" "$@"; }   # also sees shortcuts in hypr-user.lua
app_shortcut() {   # app_shortcut KEY LISTED_KEY MATCH DESCRIPTION NEED_FUNCTION
    local key=$1 short=$2 match=$3 desc=$4 need=$5 row now cmd out verb=add
    echo
    echo "$key: $desc"
    row=$(lst list 2>/dev/null | awk -F'\t' -v k="$short" '$1 == k' | tail -n 1)
    now=$(cut -f2 <<<"$row")
    if [[ $row == *"$match"* ]]; then
        echo "  Shortcut already set: $now"
        "$need" || echo "  Packages not complete; the shortcut may not work."
        return 0
    fi
    if [[ -n $row ]]; then
        echo "  REPLACES what this key does now: $now"
        ask_yn "  Replace it?" n || { echo "  Left as it is."; return 0; }
        verb=set
    else
        ask_yn "  Add this shortcut?" y || { echo "  Skipped."; return 0; }
    fi
    "$need" || { echo "  Shortcut not changed, because its app is not installed."; return 0; }
    case $match in
        trex)            cmd="$(trex_bin) -l eng+heb+rus" ;;
        special:blueman) cmd="hyprctl dispatch 'hl.dsp.window.move({ workspace = \"special:blueman\" })'" ;;
        *)               cmd=$match ;;
    esac
    if out=$(lst "$verb" "$key" "$cmd" 2>&1); then echo "  $out"; else echo "  Not changed: $out"; fi
}
if ((want_apps)); then
    app_shortcut "SUPER + A" super+a trex "trex, copy text from the screen (English, Hebrew, Russian)" need_trex
    app_shortcut "SUPER + E" super+e cosmic-files "open the cosmic-files file manager" need_cosmic
    app_shortcut "SUPER + I" super+i flightdeck "open FlightDeck, the Hyprland settings app" need_flightdeck
    app_shortcut "SUPER + SHIFT + B" super+shift+b special:blueman "move the window to the blueman workspace" need_blueman
    reload
    echo
fi

echo "Done. Press $default_key, or run: keybind-menu"
