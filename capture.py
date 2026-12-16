#!/usr/bin/env python3
"""keybind-menu: small window that asks for a key combination and prints it, e.g. super+shift+f1.

usage: capture.py [what-it-is-for]
exit code: 0 = a combination was pressed (printed on stdout)
           1 = cancelled with Esc
           2 = Tab pressed or timed out (the caller shows a list instead)
           3 = this window could not be used (caller falls back to wev)

The look follows your wofi theme: ~/.config/wofi/style.css is loaded on top of a dark default.
Widget names match wofi's (window, outer-box, input, ...), so your theme applies to them.
"""
import os
import sys

try:
    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gdk, GLib, Gtk
except Exception as exc:  # no GTK / python-gobject
    sys.stderr.write("capture.py: GTK not available: %s\n" % exc)
    sys.exit(3)

TITLE = "Press your desired key combination"
PURPOSE = sys.argv[1] if len(sys.argv) > 1 else ""
TIMEOUT = int(os.environ.get("KBM_CAPTURE_TIMEOUT", "30"))

MODIFIERS = (
    ("super", Gdk.ModifierType.SUPER_MASK | Gdk.ModifierType.MOD4_MASK),
    ("ctrl", Gdk.ModifierType.CONTROL_MASK),
    ("alt", Gdk.ModifierType.MOD1_MASK),
    ("shift", Gdk.ModifierType.SHIFT_MASK),
)
MODIFIER_KEYS = {
    "Super_L": "super", "Super_R": "super", "Meta_L": "super", "Meta_R": "super", "Hyper_L": "super",
    "Hyper_R": "super", "Control_L": "ctrl", "Control_R": "ctrl", "Alt_L": "alt", "Alt_R": "alt",
    "Shift_L": "shift", "Shift_R": "shift",
}
IGNORED_KEYS = {"Caps_Lock", "Num_Lock", "Shift_Lock", "ISO_Level3_Shift", "ISO_Level5_Shift",
                "Scroll_Lock_Mod"}

DEFAULT_CSS = b"""
window#window {
    background-color: #131318;
    border: 2px solid #3d3b57;
    border-radius: 12px;
}
#input {
    background-color: #1c1c24;
    color: #e6e3ef;
    border: 2px solid #3d3b57;
    border-radius: 10px;
    padding: 14px 16px;
    margin: 12px 12px 4px 12px;
    font-size: 17px;
}
#keys {
    color: #b8b2ff;
    font-size: 26px;
    font-weight: bold;
    padding: 14px 16px 6px 16px;
}
#hint {
    color: #8f8c9e;
    font-size: 13px;
    padding: 0 16px 14px 16px;
}
"""

held = set()
result = {"code": 2, "text": ""}


def finish(code, text=""):
    result["code"] = code
    result["text"] = text
    Gtk.main_quit()
    return False


def combo_text():
    parts = [m for m, _ in MODIFIERS if m in held]
    return " + ".join(parts) + (" + ..." if parts else "...")


def on_key_press(_widget, event):
    name = Gdk.keyval_name(event.keyval) or ""
    if name in MODIFIER_KEYS:
        held.add(MODIFIER_KEYS[name])
        keys.set_text(combo_text())
        return True
    if name in IGNORED_KEYS:
        return True

    mods = [m for m, mask in MODIFIERS if event.state & mask]
    for m in held:                      # a modifier we saw pressed but the state lacks
        if m not in mods:
            mods.append(m)
    mods = [m for m, _ in MODIFIERS if m in mods]

    # the key itself, ignoring Shift/AltGr (so Shift+1 is "1", not "exclam")
    key = name
    try:
        keymap = Gdk.Keymap.get_for_display(Gdk.Display.get_default())
        ok, keyval, _grp, _lvl, _cons = keymap.translate_keyboard_state(event.hardware_keycode, 0, event.group)
        if ok and keyval:
            key = Gdk.keyval_name(keyval) or name
    except Exception:
        pass
    key = key.lower() if len(key) == 1 else key

    if key == "Escape" and not mods:
        return finish(1)
    if key == "Tab" and not mods:
        return finish(2)
    return finish(0, "+".join(mods + [key.lower()]))


def on_key_release(_widget, event):
    name = Gdk.keyval_name(event.keyval) or ""
    if name in MODIFIER_KEYS:
        held.discard(MODIFIER_KEYS[name])
        keys.set_text(combo_text() if held else "...")
    return True


def load_css():
    screen = Gdk.Screen.get_default()
    base = Gtk.CssProvider()
    base.load_from_data(DEFAULT_CSS)
    Gtk.StyleContext.add_provider_for_screen(screen, base, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    theme = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
                         "wofi", "style.css")
    if os.path.isfile(theme):
        user = Gtk.CssProvider()
        try:
            user.load_from_path(theme)
            Gtk.StyleContext.add_provider_for_screen(screen, user, Gtk.STYLE_PROVIDER_PRIORITY_USER)
        except GLib.Error:
            pass


try:
    GLib.set_prgname("keybind-menu-capture")
    GLib.set_application_name("keybind-menu")
    win = Gtk.Window()
    win.set_name("window")
    win.set_title("keybind-menu")
    win.set_decorated(False)
    win.set_resizable(False)          # fixed size: Hyprland floats and centres such windows
    win.set_default_size(640, 170)
    win.set_position(Gtk.WindowPosition.CENTER)
    win.set_keep_above(True)
    screen = win.get_screen()
    visual = screen.get_rgba_visual()
    if visual is not None and screen.is_composited():
        win.set_visual(visual)
        win.set_app_paintable(True)
    load_css()

    outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    outer.set_name("outer-box")
    prompt = Gtk.Label(label=TITLE, xalign=0)
    prompt.set_name("input")
    keys = Gtk.Label(label="...", xalign=0)
    keys.set_name("keys")
    hint_text = "Esc cancels  |  Tab picks from a list instead"
    if PURPOSE:
        hint_text = "for: %s   |   %s" % (PURPOSE, hint_text)
    hint = Gtk.Label(label=hint_text, xalign=0)
    hint.set_name("hint")
    for w in (prompt, keys, hint):
        outer.pack_start(w, False, False, 0)
    win.add(outer)

    win.connect("key-press-event", on_key_press)
    win.connect("key-release-event", on_key_release)
    win.connect("destroy", lambda *_: finish(result["code"], result["text"]))
    GLib.timeout_add_seconds(TIMEOUT, lambda: finish(2))
    win.show_all()
    win.present()
    Gtk.main()
except Exception as exc:
    sys.stderr.write("capture.py: %s\n" % exc)
    sys.exit(3)

if result["code"] == 0:
    sys.stdout.write(result["text"])
sys.exit(result["code"])
