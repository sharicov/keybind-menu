#!/usr/bin/env python3
"""keybind-menu: small text-input window in the style of the menu.

usage: input.py TITLE [HINT [PREFILL]]
exit code: 0 = Enter (the text is printed on stdout, it may be empty)
           1 = cancelled with Esc
           3 = this window could not be used (the caller falls back to wofi)

Editing keys: arrows, Home/End, Shift+arrows (select), Ctrl+arrows (by word), Ctrl+Shift+arrows,
Ctrl+Backspace/Delete, Ctrl+C/X/V, plus emacs-style Ctrl+A (line start), Ctrl+E (line end),
Ctrl+B/F (char left/right), Alt+B/F (word left/right), Ctrl+K (delete to end), Ctrl+U (delete to
start), Ctrl+W (delete word), Ctrl+D (delete char), Alt+D (delete next word).
Your ~/.config/wofi/style.css is loaded on top of a dark default.
"""
import os
import sys

try:
    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gdk, GLib, Gtk
except Exception as exc:
    sys.stderr.write("input.py: GTK not available: %s\n" % exc)
    sys.exit(3)

TITLE = sys.argv[1] if len(sys.argv) > 1 else "Type here"
HINT = sys.argv[2] if len(sys.argv) > 2 else ""
PREFILL = sys.argv[3] if len(sys.argv) > 3 else ""

DEFAULT_CSS = b"""
window#window {
    background-color: #131318;
    border: 2px solid #3d3b57;
    border-radius: 12px;
}
#title {
    color: #b8b2ff;
    font-size: 17px;
    font-weight: bold;
    padding: 14px 16px 2px 16px;
}
entry#input {
    background-color: #1c1c24;
    color: #e6e3ef;
    caret-color: #e6e3ef;
    border: 2px solid #3d3b57;
    border-radius: 10px;
    padding: 12px 14px;
    margin: 8px 12px 4px 12px;
    font-size: 17px;
}
#hint {
    color: #8f8c9e;
    font-size: 13px;
    padding: 4px 16px 14px 16px;
}
"""

result = {"code": 1, "text": ""}


def finish(code, text=""):
    result["code"] = code
    result["text"] = text
    Gtk.main_quit()
    return True


def word_left(text, pos):
    i = pos
    while i > 0 and text[i - 1].isspace():
        i -= 1
    while i > 0 and not text[i - 1].isspace():
        i -= 1
    return i


def word_right(text, pos):
    i, n = pos, len(text)
    while i < n and text[i].isspace():
        i += 1
    while i < n and not text[i].isspace():
        i += 1
    return i


def on_key_press(_widget, event):
    name = Gdk.keyval_name(event.keyval) or ""
    ctrl = bool(event.state & Gdk.ModifierType.CONTROL_MASK)
    alt = bool(event.state & Gdk.ModifierType.MOD1_MASK)
    shift = bool(event.state & Gdk.ModifierType.SHIFT_MASK)

    if name == "Escape":
        return finish(1)

    text = entry.get_text()
    pos = entry.get_position()
    key = name.lower()

    # emacs-style editing (plain Ctrl or Alt, no Shift); everything else is GTK's normal Entry behaviour
    if ctrl and not alt and not shift:
        if key == "a":
            entry.select_region(0, 0); entry.set_position(0); return True
        if key == "e":
            entry.select_region(0, 0); entry.set_position(-1); return True
        if key == "b":
            entry.select_region(0, 0); entry.set_position(max(pos - 1, 0)); return True
        if key == "f":
            entry.select_region(0, 0); entry.set_position(min(pos + 1, len(text))); return True
        if key == "k":
            entry.delete_text(pos, -1); return True
        if key == "u":
            entry.delete_text(0, pos); return True
        if key == "w":
            entry.delete_text(word_left(text, pos), pos); return True
        if key == "d":
            entry.delete_text(pos, min(pos + 1, len(text))); return True
    if alt and not ctrl and not shift:
        if key == "b":
            entry.select_region(0, 0); entry.set_position(word_left(text, pos)); return True
        if key == "f":
            entry.select_region(0, 0); entry.set_position(word_right(text, pos)); return True
        if key == "d":
            entry.delete_text(pos, word_right(text, pos)); return True
        if name == "BackSpace":
            entry.delete_text(word_left(text, pos), pos); return True
    return False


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
    GLib.set_prgname("keybind-menu-input")
    GLib.set_application_name("keybind-menu")
    win = Gtk.Window()
    win.set_name("window")
    win.set_title("keybind-menu")
    win.set_decorated(False)
    win.set_resizable(False)          # fixed size: Hyprland floats and centres such windows
    win.set_default_size(700, -1)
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
    title = Gtk.Label(label=TITLE, xalign=0)
    title.set_name("title")
    title.set_line_wrap(True)
    title.set_max_width_chars(70)
    entry = Gtk.Entry()
    entry.set_name("input")
    entry.set_text(PREFILL)
    entry.set_activates_default(False)
    outer.pack_start(title, False, False, 0)
    outer.pack_start(entry, False, False, 0)
    if HINT:
        hint = Gtk.Label(label=HINT, xalign=0)
        hint.set_name("hint")
        hint.set_line_wrap(True)
        hint.set_max_width_chars(80)
        outer.pack_start(hint, False, False, 0)
    win.add(outer)

    win.connect("key-press-event", on_key_press)
    entry.connect("activate", lambda *_: finish(0, entry.get_text()))
    win.connect("destroy", lambda *_: finish(result["code"], result["text"]))
    win.show_all()
    win.present()
    entry.grab_focus()
    entry.select_region(0, 0)   # no selection ...
    entry.set_position(-1)      # ... and the cursor at the end of any prefilled text
    Gtk.main()
except Exception as exc:
    sys.stderr.write("input.py: %s\n" % exc)
    sys.exit(3)

if result["code"] == 0:
    sys.stdout.write(result["text"])
sys.exit(result["code"])
