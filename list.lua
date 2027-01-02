-- list.lua (keybind-menu v2)
--
--   lua list.lua                  print every shortcut, one per line (TSV):
--                                 display key, label, raw key, command, flags, state
--                                 state: base (from keybinds.lua) | custom (added) | changed (edited/moved)
--   lua list.lua check KEY        is KEY free?  exit 0 = free, 1 = in use, 2 = invalid
--   lua list.lua set KEY CMD      change the app/command of an existing shortcut
--   lua list.lua move OLD NEW     change the key of an existing command shortcut
--   lua list.lua add KEY CMD      add a new shortcut
--   lua list.lua reset KEY        undo your change to KEY (or remove a shortcut you added)
--   lua list.lua reset-all        drop every custom change (keeps the keybind-menu launcher bind)
--   lua list.lua caelestia        update Caelestia's own shortcuts, asking before each change (--yes: don't ask)
--   lua list.lua init|gen         (re)write custom.lua from custom.tsv
--
-- Your edits live in ~/.config/keybind-menu/custom.tsv. Every change regenerates
-- ~/.config/keybind-menu/custom.lua, which Hyprland loads after your normal config
-- (it unbinds the old key and binds the new one). keybinds.lua itself is never touched.

local home = os.getenv("HOME")
local cfg_home = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")
local base = cfg_home .. "/hypr/"
package.path = base .. "?.lua;" .. base .. "hyprland/?.lua;" .. package.path
local keybinds_file = os.getenv("KEYBINDS_FILE") or (base .. "hyprland/keybinds.lua")
local store_dir = cfg_home .. "/keybind-menu/"
local STORE = os.getenv("KEYBIND_MENU_STORE") or (store_dir .. "custom.tsv")
local GEN = os.getenv("KEYBIND_MENU_LUA") or (store_dir .. "custom.lua")
local FORCE = os.getenv("KBM_FORCE") == "1"

-- EDIT HERE: how the Caelestia shell is stopped and restarted (checked against shell v2.6.0).
-- SHELL_START is also used to start it. These call qs directly, so they don't depend on which options your caelestia-cli version has.
local SHELL_KILL = "qs -c caelestia kill"
local SHELL_RESTART = "qs -c caelestia kill; qs -c caelestia -n -d"
local SHELL_START = "qs -c caelestia -n -d"
-- EDIT HERE: names shown in the menu for those two shortcuts
local NAME_RESTART, NAME_KILL = "caelestia restart", "caelestia stop"
-- EDIT HERE: screenshots with the new caelestia-cli (the C++ rewrite, December 2026).
-- -e = annotate afterwards, -c = copy to the clipboard, -s PATH = save
local SHOT_SCREEN = "caelestia screenshot -c"
local SHOT_REGION = "caelestia screenshot region -e"
local SHOT_REGION_CLIP = "caelestia screenshot region -c"

local function fail(msg, code) io.stderr:write(msg .. "\n"); os.exit(code or 1) end
local function sh(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
local function dirname(p) return (p:gsub("/[^/]*$", "")) end
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function clean(s) return (tostring(s):gsub("[\t\r\n]", " ")) end
local function split_tab(line)
  local t = {}
  for field in (line .. "\t"):gmatch("(.-)\t") do t[#t + 1] = field end
  return t
end

---------------------------------------------------------------------------
-- Key parsing: "Super+shift + F1" -> canonical form used for comparisons
---------------------------------------------------------------------------
local MODS = { super = "super", mod4 = "super", win = "super", windows = "super", logo = "super", meta = "super",
               ctrl = "ctrl", control = "ctrl", alt = "alt", mod1 = "alt", shift = "shift" }
local ORDER = { "super", "ctrl", "alt", "shift" }
local PRETTY_MOD = { super = "SUPER", ctrl = "CTRL", alt = "ALT", shift = "SHIFT" }
local KEY_FIX = { enter = "Return", esc = "Escape" }               -- friendlier typing
local KEY_SAME = { prior = "page_up", next = "page_down" }         -- same key, two names

local function parse_key(k)
  if type(k) ~= "string" or not k:match("%S") then return nil, "No shortcut given." end
  local mods, key = {}, nil
  for piece in (k .. "+"):gmatch("([^+]*)%+") do
    local part = trim(piece)
    if part == "" then return nil, "'" .. k .. "' is not a valid shortcut (empty part). Example: SUPER + SHIFT + F1" end
    local m = MODS[part:lower()]
    if m then mods[m] = true
    else
      if key then return nil, "'" .. k .. "' has more than one non-modifier key." end
      key = part
    end
  end
  if not key then return nil, "'" .. k .. "' has no key, only modifiers." end
  if not key:match("^[%w_:]+$") then return nil, "'" .. key .. "' is not a valid key name." end
  key = KEY_FIX[key:lower()] or key
  if #key == 1 or key:match("^[fF]%d+$") then key = key:upper() end   -- cosmetic: K, F1
  return { mods = mods, key = key, mouse = key:lower():match("^mouse") ~= nil }
end

local function canon(p)
  local t = {}
  for _, m in ipairs(ORDER) do if p.mods[m] then t[#t + 1] = m end end
  local k = p.key:lower()
  t[#t + 1] = KEY_SAME[k] or k
  return table.concat(t, "+")
end

local function pretty_key(p)
  local t = {}
  for _, m in ipairs(ORDER) do if p.mods[m] then t[#t + 1] = PRETTY_MOD[m] end end
  t[#t + 1] = p.key
  return table.concat(t, " + ")
end

-- how shortcuts are shown and typed: super+shift+f1 (no spaces). What gets written to the
-- Hyprland config keeps the familiar "SUPER + SHIFT + F1" form (see pretty_key).
local function short_key(p)
  local t = {}
  for _, m in ipairs(ORDER) do if p.mods[m] then t[#t + 1] = m end end
  t[#t + 1] = p.key:lower()
  return table.concat(t, "+")
end

local MOUSE_NAMES = { ["mouse:272"] = "left mouse button", ["mouse:273"] = "right mouse button",
                      ["mouse:274"] = "middle mouse button" }
local function shown(raw)
  local p = parse_key(raw)
  if not p then return (tostring(raw):gsub("%s*%+%s*", "+"):lower()) end
  local k = p.key:lower()
  local t = {}
  for _, m in ipairs(ORDER) do if p.mods[m] then t[#t + 1] = m end end
  t[#t + 1] = MOUSE_NAMES[k] or k
  return table.concat(t, "+")
end

local function modifier_optional(p)
  if next(p.mods) then return true end
  local k = p.key:lower()
  return k:match("^f%d+$") or k:match("^xf86") or k == "print" or k == "pause" or k == "scroll_lock"
end

---------------------------------------------------------------------------
-- Loading your real keybinds.lua against a fake Hyprland API (as in v1)
---------------------------------------------------------------------------
local function display_key(k)
  k = k:gsub("mouse:272", "left mouse button")
       :gsub("mouse:273", "right mouse button")
       :gsub("mouse:274", "middle mouse button")
  return k
end

local function humanize(name)
  name = name:gsub("^kb", ""):gsub("(%l)(%u)", "%1 %2")
  return name:sub(1, 1):upper() .. name:sub(2):lower()
end

local function ws(w)
  local m = { ["-1"] = "Previous workspace", ["+1"] = "Next workspace",
              ["-10"] = "Previous workspace group", ["+10"] = "Next workspace group" }
  return m[w] or ("Workspace " .. tostring(w))
end
local function mv(w)
  local m = { ["-1"] = "Move window to previous workspace", ["+1"] = "Move window to next workspace",
              ["special:special"] = "Move window to special workspace",
              ["e+0"] = "Move window out of special workspace" }
  return m[w] or ("Move window to workspace " .. tostring(w))
end

local function any()
  return setmetatable({}, { __index = function() return any() end, __call = function() return any() end })
end

-- flat { flag = true/number } table -> Lua literal, so moved binds keep their flags
local function ser(t)
  if type(t) ~= "table" then return "" end
  local parts = {}
  for k, v in pairs(t) do
    if type(k) == "string" and k:match("^[%a_][%w_]*$") and (type(v) == "boolean" or type(v) == "number") then
      parts[#parts + 1] = k .. " = " .. tostring(v)
    end
  end
  table.sort(parts)
  if #parts == 0 then return "" end
  return "{ " .. table.concat(parts, ", ") .. " }"
end

local function load_base()
  local rows, rev = {}, {}
  KBM_FAKE = true   -- custom.lua checks this and does nothing while we are only listing

  hl = any()
  hl.bind = function(keys, action, opts) rows[#rows + 1] = { keys, action, opts = opts } end
  -- same semantics as Hyprland: exact key text, removes everything registered before
  hl.unbind = function(k)
    for i = #rows, 1, -1 do if rows[i][1] == k then table.remove(rows, i) end end
  end
  hl.dsp = {
    exec_cmd = function(c) c = tostring(c); return { label = "Run: " .. c, cmd = c } end,
    global   = function(n)
      n = tostring(n)
      return { label = "Caelestia: " .. (n:gsub("^caelestia:", "")),
               cmd = "hyprctl dispatch 'hl.dsp.global(\"" .. n .. "\")'" }
    end,
    focus    = function(a) if a.direction then return "Focus window " .. a.direction end return ws(a.workspace) end,
    window = {
      move = function(a)
        a = a or {}
        if a.direction then return "Move window " .. a.direction end
        if a.out_of_group then return "Move window out of group" end
        return mv(a.workspace)
      end,
      cycle_next = function(a) return (a and a.next == false) and "Focus previous window" or "Focus next window" end,
      drag = function() return "Drag window" end,
      resize = function() return "Resize window" end,
      center = function() return "Center window" end,
      pin = function() return "Pin window" end,
      float = function() return "Toggle floating" end,
      close = function() return "Close window" end,
      fullscreen = function(a) return (a and a.mode == "maximized") and "Maximize window (keep borders)" or "Fullscreen" end,
    },
    group = {
      next = function() return "Next window in group" end,
      prev = function() return "Previous window in group" end,
      toggle = function() return "Toggle window group" end,
      lock = function() return "Lock group" end,
    },
  }

  package.preload["utils.functions"] = function()
    -- EDIT HERE: friendly names for Caelestia's special workspaces
    local names = { specialws = "special workspace", sysmon = "system monitor (btop)",
                    music = "music workspace", communication = "communication workspace", todo = "todo workspace" }
    return {
      wsaction = function(kind, grp, i)
        local g = grp == "group" and " group" or ""
        if kind == "focus" then return "Go to workspace" .. g .. " " .. i end
        if kind == "move_silent" then return "Move window to workspace " .. i .. " (stay here)" end
        return "Move window to workspace" .. g .. " " .. i
      end,
      toggle = function(n) return "Toggle " .. (names[n] or n) end,
      resize_active_window = function(dx, dy)
        if dx ~= 0 then return dx < 0 and "Shrink window width" or "Grow window width" end
        return dy < 0 and "Shrink window height" or "Grow window height"
      end,
      resize_by_screen = function() return {} end,
      move_actions = function() return nil end,
    }
  end

  -- like Caelestia's hyprland.lua: your hypr-vars.lua overrides variables.lua before the keybinds load
  local user_dir = cfg_home .. "/caelestia/"
  package.path = package.path .. ";" .. user_dir .. "?.lua"
  local okv, vars = pcall(require, "variables")
  local vf = io.open(user_dir .. "hypr-vars.lua", "r")
  if vf then
    vf:close()
    local oko, over = pcall(dofile, user_dir .. "hypr-vars.lua")
    if not oko then io.stderr:write("hypr-vars.lua failed: " .. tostring(over) .. "\n")
    elseif okv and type(vars) == "table" and type(over) == "table" then
      for k, v in pairs(over) do vars[k] = v end
    end
  end

  local ok, err = pcall(dofile, keybinds_file)
  if not ok then io.stderr:write("keybinds.lua failed: " .. tostring(err) .. "\n") end

  -- optional extra files (colon separated), e.g. KEYBIND_MENU_EXTRA=~/.config/caelestia/hypr-user.lua
  for f in (os.getenv("KEYBIND_MENU_EXTRA") or ""):gmatch("[^:]+") do
    local okx, errx = pcall(dofile, f)
    if not okx then io.stderr:write(f .. " failed: " .. tostring(errx) .. "\n") end
  end

  local function walk(v, name)
    if type(v) == "string" then rev[v:gsub("%s+", ""):lower()] = name
    elseif type(v) == "table" then for _, x in pairs(v) do walk(x, name) end end
  end
  if okv and type(vars) == "table" then
    for k, v in pairs(vars) do
      if type(k) == "string" and k:match("^kb") then walk(v, k) end
    end
  end

  local entries = {}
  for _, r in ipairs(rows) do
    local a, label, cmd = r[2], nil, ""
    local var = rev[r[1]:gsub("%s+", ""):lower()]
    if type(a) == "table" then label, cmd = a.label, a.cmd
    elseif type(a) == "string" then label = a
    else
      label = var and humanize(var) or "Custom action"
    end
    entries[#entries + 1] = {
      raw = r[1], label = clean(label or "Custom action"), cmd = clean(cmd or ""),
      flags = ser(r.opts), from = "", state = "base", base = true, var = var,
      mouse = tostring(r[1]):lower():match("mouse:") ~= nil or (type(r.opts) == "table" and r.opts.mouse == true),
    }
  end
  return entries
end

---------------------------------------------------------------------------
-- Your saved changes (custom.tsv):  U<TAB>key   |   B<TAB>key<TAB>cmd<TAB>flags<TAB>from
---------------------------------------------------------------------------
local function load_ops()
  local ops = {}
  local f = io.open(STORE, "r")
  if not f then return ops end
  for line in f:lines() do
    if line:match("%S") and not line:match("^#") then
      local t = split_tab(line)
      if t[1] == "U" and t[2] then ops[#ops + 1] = { op = "U", key = t[2] }
      elseif t[1] == "B" and t[2] and t[3] then
        ops[#ops + 1] = { op = "B", key = t[2], cmd = t[3], flags = t[4] or "", from = t[5] or "" }
      end
    end
  end
  f:close()
  return ops
end

local function gen_lua(ops)
  local out = {
    "-- Generated by keybind-menu. Change shortcuts with keybind-menu, not by hand.",
    "if KBM_FAKE then return end",
    -- empty submap used while capturing a shortcut: nothing is bound in it, so no shortcut fires
    'hl.define_submap("kbm_capture", function() hl.bind("XF86Launch9", hl.dsp.submap("reset")) end)',
  }
  for _, o in ipairs(ops) do
    if o.op == "U" then
      out[#out + 1] = string.format("hl.unbind(%q)", o.key)
    else
      local flags = o.flags:match("^{[%w_%s=,]*}$") and (", " .. o.flags) or ""
      out[#out + 1] = string.format("hl.bind(%q, hl.dsp.exec_cmd(%q)%s)", o.key, o.cmd, flags)
    end
  end
  return table.concat(out, "\n") .. "\n"
end

local function write_file(path, text)
  os.execute("mkdir -p " .. sh(dirname(path)))
  local tmp = path .. ".tmp"
  local f, err = io.open(tmp, "w")
  if not f then fail("Can't write " .. path .. ": " .. tostring(err)) end
  f:write(text); f:close()
  os.rename(tmp, path)
end

local function save_ops(ops)
  local t = { "# keybind-menu custom shortcuts. Managed by keybind-menu; U = unbind, B = bind (key, command, flags, original key)" }
  for _, o in ipairs(ops) do
    if o.op == "U" then t[#t + 1] = "U\t" .. o.key
    else t[#t + 1] = table.concat({ "B", o.key, o.cmd, o.flags or "", o.from or "" }, "\t") end
  end
  write_file(STORE, table.concat(t, "\n") .. "\n")
  write_file(GEN, gen_lua(ops))
end

local function drop(ops, pred)
  local r = {}
  for _, o in ipairs(ops) do if not pred(o) then r[#r + 1] = o end end
  return r
end
local function norm_key(raw) return (raw:gsub("%s+", ""):lower()) end
local function norm_cmd(cmd)   -- "screenshot" alone means "screenshot screen"
  return (cmd:gsub("%s+", " "):gsub("caelestia screenshot screen", "caelestia screenshot"))
end
local function has_unbind(ops, key)
  for _, o in ipairs(ops) do if o.op == "U" and o.key == key then return true end end
  return false
end

-- effective list = keybinds.lua, then your saved changes applied on top
local current_shell_cmd   -- defined below

local function effective(ops)
  local entries = load_base()
  local unbound = {}
  for _, o in ipairs(ops) do
    if o.op == "U" then
      unbound[o.key] = true
      for i = #entries, 1, -1 do if entries[i].raw == o.key then table.remove(entries, i) end end
    else
      local changed = (o.from ~= "") or unbound[o.key]
      entries[#entries + 1] = {
        raw = o.key, cmd = o.cmd, flags = o.flags, from = o.from, base = false, mouse = false,
        label = "Run: " .. o.cmd .. "  [custom]", state = changed and "changed" or "custom",
      }
    end
  end
  -- show the shell restart/stop commands by name, whichever form they have
  for _, e in ipairs(entries) do
    local c = current_shell_cmd(e.cmd)
    local name = (c == SHELL_RESTART and NAME_RESTART) or (c == SHELL_KILL and NAME_KILL)
    if name then e.label = name .. (e.base and "" or "  [custom]") end
    local ws = e.cmd:match('^hyprctl dispatch \'hl%.dsp%.window%.move%({ workspace = "([^"]+)" }%)\'$')
    if ws then e.label = "Move window to workspace " .. ws .. "  [custom]" end
  end
  return entries
end

---------------------------------------------------------------------------
-- Conflict check: keybinds.lua + your changes + what Hyprland really has bound
---------------------------------------------------------------------------
local function live_binds()
  local res = {}
  local p = io.popen("hyprctl binds -j 2>/dev/null")
  if not p then return res end
  local s = p:read("a") or ""
  p:close()
  local function bit(n, v) return math.floor(n / v) % 2 == 1 end
  for obj in s:gmatch("%b{}") do
    local mm = tonumber(obj:match('"modmask"%s*:%s*(%d+)'))
    local key = obj:match('"key"%s*:%s*"([^"]*)"')
    local submap = obj:match('"submap"%s*:%s*"([^"]*)"') or ""
    if mm and key and key ~= "" and submap == "" then
      local mods = {}
      if bit(mm, 64) then mods.super = true end
      if bit(mm, 4) then mods.ctrl = true end
      if bit(mm, 8) then mods.alt = true end
      if bit(mm, 1) then mods.shift = true end
      local what = obj:match('"dispatcher"%s*:%s*"([^"]*)"') or "an existing bind"
      res[#res + 1] = { c = canon({ mods = mods, key = key }), what = what }
    end
  end
  return res
end

local function conflict(c, entries)
  for _, e in ipairs(entries) do
    local q = parse_key(e.raw)
    if q and canon(q) == c then
      return "'" .. shown(e.raw) .. "' is already used by: " .. e.label:gsub("  %[custom%]$", "")
    end
  end
  for _, l in ipairs(live_binds()) do
    if l.c == c then return "That combination is already bound in the running Hyprland (" .. l.what .. ")." end
  end
  return nil
end

local function find(entries, keystr)
  local p, err = parse_key(keystr)
  if not p then fail(err, 2) end
  local c = canon(p)
  for i = #entries, 1, -1 do
    local q = parse_key(entries[i].raw)
    if q and canon(q) == c then return entries[i] end
  end
  fail("No shortcut '" .. keystr .. "' found in the list.")
end

local resolve_note = ""

local function is_exec(f)
  local ok = os.execute("test -f " .. sh(f) .. " && test -x " .. sh(f))
  return ok == true or ok == 0
end

-- Hyprland starts programs with ITS environment, which can lack directories your shell adds
-- (~/.cargo/bin ...). Find where a program really lives so we can store the full path.
local function resolve_exe(tok)
  local ok = os.execute("command -v " .. sh(tok) .. " >/dev/null 2>&1")
  if ok == true or ok == 0 then return tok end
  for _, d in ipairs({ home .. "/.local/bin", home .. "/.cargo/bin", home .. "/go/bin", home .. "/bin",
                       "/usr/local/bin", "/opt/bin" }) do
    if is_exec(d .. "/" .. tok) then return d .. "/" .. tok end
  end
  local shell = os.getenv("SHELL") or "/bin/sh"
  local inner = shell:match("fish$") and "string join : $PATH" or "printf %s \"$PATH\""
  local p = io.popen("timeout 3 " .. sh(shell) .. " -lc " .. sh(inner) .. " </dev/null 2>/dev/null")
  if p then
    local out = p:read("l") or ""
    p:close()
    for d in out:gmatch("[^:]+") do
      if is_exec(d .. "/" .. tok) then return d .. "/" .. tok end
    end
  end
  return nil
end

local function check_cmd(cmd)
  cmd = trim(clean(cmd or ""))
  if cmd == "" then fail("No command given.", 2) end
  resolve_note = ""
  if cmd:match("[|;&<>$`(]") then return cmd end
  -- first word that is not an environment assignment (VAR=value)
  local pos, ts, te, tok = 1
  while true do
    local s0, e0 = cmd:find("%S+", pos)
    if not s0 then break end
    local w = cmd:sub(s0, e0)
    if w:match("^[%a_][%w_]*=") then pos = e0 + 1 else ts, te, tok = s0, e0, w; break end
  end
  if not tok or tok:match("^~") then return cmd end
  if tok:find("/", 1, true) then
    if not FORCE and not is_exec(tok) then fail("'" .. tok .. "' is not an executable file.", 3) end
    return cmd
  end
  local found = resolve_exe(tok)
  if not found then
    if FORCE then return cmd end
    fail("'" .. tok .. "' was not found in your PATH, ~/.cargo/bin, ~/.local/bin or your login shell's PATH. "
      .. "Check the spelling, or use --force to add it anyway.", 3)
  end
  if found ~= tok then
    resolve_note = "  (" .. tok .. " -> " .. found .. ")"
    local q = found:find("[^%w%._/%-]") and sh(found) or found
    cmd = cmd:sub(1, ts - 1) .. q .. cmd:sub(te + 1)
  end
  return cmd
end

local function valid_new_key(keystr, entries)
  local p, err = parse_key(keystr)
  if not p then fail(err, 2) end
  if p.mouse then fail("Mouse binds can't be created here.", 2) end
  if not modifier_optional(p) then
    fail("'" .. short_key(p) .. "' has no modifier; a bare key would stop you typing it anywhere. Add SUPER, CTRL, ALT or SHIFT.", 2)
  end
  local why = conflict(canon(p), entries)
  if why then fail(why, 1) end
  return p
end

---------------------------------------------------------------------------
-- Caelestia shell stop/restart commands: recognise every form used so far, e.g.
--   qs -c caelestia kill; sleep .1; caelestia shell -d   |   caelestia shell -r -d   |   caelestia shell restart -d
-- Returns the current command, or nil when cmd is anything else (or does something extra).
---------------------------------------------------------------------------
local function shell_part(part)
  local w = {}
  for x in part:gmatch("%S+") do w[#w + 1] = x end
  local prog = (w[1] or ""):match("[^/]*$")
  if prog == "sleep" then return "sleep" end
  local first
  if prog == "caelestia" and w[2] == "shell" then first = 3
  elseif (prog == "qs" or prog == "quickshell") and w[2] == "-c" and w[3] == "caelestia" then first = 4
  else return nil end
  local kind = "start"
  for i = first, #w do
    local a = w[i]
    if a == "-k" or a == "--kill" or a == "kill" or a == "stop" then kind = "kill"
    elseif a == "-r" or a == "--restart" or a == "restart" or a == "-rd" or a == "-dr" then kind = "restart"
    elseif not (a == "-d" or a == "--daemon" or a == "--daemonize" or a == "-n" or a == "--no-duplicate" or a == "start") then
      return nil
    end
  end
  return kind
end

current_shell_cmd = function(cmd)
  local seq = {}
  for part in cmd:gmatch("[^;&]+") do
    if part:match("%S") then
      local kind = shell_part(part)
      if not kind then return nil end
      if kind ~= "sleep" then seq[#seq + 1] = kind end
    end
  end
  local s = table.concat(seq, " ")
  if s == "kill" then return SHELL_KILL end
  if s == "restart" or s == "kill start" then return SHELL_RESTART end
  if s == "start" then return SHELL_START end
  return nil
end

-- The rewritten caelestia-cli uses subcommands (record toggle) instead of options (record -s).
-- It still calls itself 1.1.4, so look at its help text rather than its version.
local function output(cmd)
  local p = io.popen(cmd .. " 2>&1 </dev/null")
  if not p then return "" end
  local s = p:read("a") or ""
  p:close()
  return s
end
local function has_new_cli()
  return output("caelestia record --help"):find("toggle-pause", 1, true) ~= nil
end

-- Old command -> the new CLI's form, or nil when nothing needs to change
local function new_cli_cmd(cmd, shot_removed)
  local g = cmd:match("^hyprctl dispatch 'hl%.dsp%.global%(\"caelestia:(%w+)\"%)'$")
  if g then
    if not shot_removed then return nil end
    if g == "screenshot" or g == "screenshotFreeze" then return SHOT_REGION end
    if g == "screenshotClip" or g == "screenshotFreezeClip" then return SHOT_REGION_CLIP end
    return nil
  end
  local pre, rest = cmd:match("^(pkill fuzzel %|%| )(.*)$")
  if not pre then pre, rest = "", cmd end
  if rest:match("[|;&<>$`(]") then return nil end
  local prog, sub, tail = rest:match("^(%S+)%s+(%S+)%s*(.-)%s*$")
  if not prog or prog:match("[^/]*$") ~= "caelestia" then return nil end
  if sub == "shell" then   -- messages to the shell now go through "shell ipc"
    if tail == "-s" or tail == "--show" then return prog .. " shell ipc" end
    if tail == "-l" or tail == "--log" then return prog .. " shell log" end
    local first = tail:match("^[%a]%S*")
    local known = { start = true, restart = true, stop = true, log = true, ipc = true }
    if first and not known[first] then return prog .. " shell ipc " .. tail end
    return nil
  end
  -- only plain options are translated; anything with a value or a subcommand is left alone
  local long = { ["--region"] = "r", ["--freeze"] = "f", ["--sound"] = "s", ["--pause"] = "p",
                 ["--clipboard"] = "c", ["--delete"] = "d", ["--picker"] = "p" }
  local has = {}
  for w in tail:gmatch("%S+") do
    local letters = long[w] or w:match("^%-(%a+)$")
    if not letters then return nil end
    for c in letters:gmatch(".") do has[c] = true end
  end
  local function only(set) for c in pairs(has) do if not set:find(c, 1, true) then return false end end return true end
  local new
  if sub == "screenshot" then
    if tail == "" then return pre .. SHOT_SCREEN end
    if has.r and only("rf") then return pre .. SHOT_REGION end
  elseif sub == "record" and only("rspc") then
    if has.p then new = "toggle-pause"
    else new = "toggle" .. (has.r and " region" or "") .. (has.s and " -s" or "") .. (has.c and " -c" or "") end
  elseif sub == "clipboard" and only("d") then new = has.d and "delete" or "pick"
  elseif sub == "emoji" and has.p and only("p") then new = "pick" end
  return new and (pre .. prog .. " " .. sub .. " " .. new) or nil
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
local name = arg[1] or "list"

if name == "list" then
  local entries = effective(load_ops())
  for _, e in ipairs(entries) do
    print(clean(shown(e.raw)) .. "\t" .. e.label .. "\t" .. clean(e.raw) .. "\t" .. e.cmd .. "\t" .. e.flags .. "\t" .. e.state)
  end

elseif name == "check" then
  local p, err = parse_key(arg[2])
  if not p then fail(err, 2) end
  local why = conflict(canon(p), effective(load_ops()))
  if why then fail(why, 1) end
  print(short_key(p) .. " is free.")

elseif name == "add" then
  local ops = load_ops()
  local entries = effective(ops)
  local p = valid_new_key(arg[2], entries)
  local cmd = check_cmd(arg[3])
  ops[#ops + 1] = { op = "B", key = pretty_key(p), cmd = cmd, flags = "", from = "" }
  save_ops(ops)
  print("Added " .. short_key(p) .. " -> " .. cmd .. resolve_note)

elseif name == "set" then
  local ops = load_ops()
  local e = find(effective(ops), arg[2])
  if e.mouse then fail("Mouse binds can't be edited here.") end
  local cmd = check_cmd(arg[3])
  local had_u = has_unbind(ops, e.raw)
  ops = drop(ops, function(o) return o.op == "B" and o.key == e.raw end)
  if e.base and not had_u then ops[#ops + 1] = { op = "U", key = e.raw } end
  ops[#ops + 1] = { op = "B", key = e.raw, cmd = cmd, flags = e.flags, from = e.from }
  save_ops(ops)
  local note = (e.base and e.cmd == "") and (" (replaced built-in action: " .. e.label .. ")") or ""
  print(shown(e.raw) .. " now runs: " .. cmd .. resolve_note .. note)

elseif name == "move" then
  local ops = load_ops()
  local entries = effective(ops)
  local e = find(entries, arg[2])
  if e.mouse then fail("Mouse binds can't be moved here.") end
  if e.cmd == "" then
    fail("'" .. shown(e.raw) .. "' (" .. e.label .. ") is a built-in action, not a plain command, so its key can't be moved. "
      .. "You can still replace what it does with a command (--set).")
  end
  local p = valid_new_key(arg[3], entries)
  local had_u = has_unbind(ops, e.raw)
  local origin = e.from ~= "" and e.from or ((e.base or had_u) and e.raw or "")
  ops = drop(ops, function(o) return o.op == "B" and o.key == e.raw end)
  if e.base and not had_u then ops[#ops + 1] = { op = "U", key = e.raw } end
  ops[#ops + 1] = { op = "B", key = pretty_key(p), cmd = e.cmd, flags = e.flags, from = origin }
  save_ops(ops)
  print(e.cmd .. " moved: " .. shown(e.raw) .. " -> " .. short_key(p))

elseif name == "reset" then
  local ops = load_ops()
  local e = find(effective(ops), arg[2])
  if e.state == "base" then fail("'" .. shown(e.raw) .. "' has no custom changes to reset.") end
  ops = drop(ops, function(o)
    return (o.key == e.raw) or (e.from ~= "" and o.op == "U" and o.key == e.from)
  end)
  save_ops(ops)
  print(e.state == "custom" and ("Removed shortcut " .. shown(e.raw)) or ("Reset " .. shown(e.raw) .. " to its default"))

elseif name == "reset-all" then
  local ops = drop(load_ops(), function(o) return not (o.op == "B" and o.cmd:match("keybind%-menu$")) end)
  save_ops(ops)
  print("All custom changes removed (the keybind-menu launcher shortcut was kept).")

elseif name == "caelestia" then
  local ops, n = load_ops(), 0
  local new_cli = has_new_cli()
  local kf = io.open(keybinds_file, "r")   -- newer dotfiles (unstable branch) already use "shell start -d"
  local old_start = kf ~= nil and kf:read("a"):find("caelestia shell -d", 1, true) ~= nil
  if kf then kf:close() end
  -- newer shells dropped the screenshot global shortcuts; keep them if yours still registers them
  local shot_removed = new_cli and not output("hyprctl globalshortcuts"):find("caelestia:screenshot", 1, true)
  local skipped, asked = 0, 0
  -- nothing is changed without a yes; no answer (for example no terminal) counts as no
  local function confirm(what, from, to)
    asked = asked + 1
    io.write("\n" .. what .. "\n  now:   " .. from .. "\n  after: " .. to .. "\n")
    if arg[2] == "--yes" then return true end
    io.write("Change it? [y/N] ")
    io.flush()
    local a = (io.read("l") or ""):lower():gsub("%s+", "")
    if a == "y" or a == "yes" then return true end
    io.write("\nLeft as it is.\n")
    skipped = skipped + 1
    return false
  end
  local defaults = {}
  for _, e in ipairs(load_base()) do defaults[norm_key(e.raw)] = e end
  local restore_cmd = SHELL_START .. "; sleep 1; hyprctl dispatch 'hl.dsp.global(\"caelestia:lock\")'"

  for _, e in ipairs(effective(ops)) do
    -- a saved fix that Caelestia's own shortcut on the same key no longer needs
    local d = not e.base and e.from == "" and e.state == "changed" and defaults[norm_key(e.raw)]
    local same = d and d.flags == e.flags and d.cmd ~= "" and norm_cmd(d.cmd) == norm_cmd(e.cmd)
    if d and new_cli and not old_start and d.var == "kbRestoreLock" and e.cmd == restore_cmd then same = true end
    if same then
      if confirm("REMOVE saved change on " .. shown(e.raw) .. " (Caelestia's default now does the same)",
                 e.cmd, (d.cmd ~= "" and d.cmd or d.label) .. "  (default)") then
        ops = drop(ops, function(o) return o.key == e.raw end)
        n = n + 1
      end
    else
      local new = current_shell_cmd(e.cmd)
      if not new and new_cli then
        new = new_cli_cmd(e.cmd, shot_removed)
        if e.base and e.cmd == "" and e.var == "kbRestoreLock" and old_start then   -- a Lua function that runs "caelestia shell -d"
          new = restore_cmd
        end
      end
      if new and new ~= e.cmd and confirm("REPLACE command on " .. shown(e.raw), e.cmd ~= "" and e.cmd or e.label, new) then
        if e.base then
          ops[#ops + 1] = { op = "U", key = e.raw }
          ops[#ops + 1] = { op = "B", key = e.raw, cmd = new, flags = e.flags, from = "" }
        else   -- a shortcut you moved or added: it holds its own copy of the command
          for _, o in ipairs(ops) do if o.op == "B" and o.key == e.raw and o.cmd == e.cmd then o.cmd = new end end
        end
        n = n + 1
      end
    end
  end
  if n > 0 then save_ops(ops) end
  if asked == 0 then print("Caelestia shortcuts are already up to date.")
  else print("\n" .. n .. " changed, " .. skipped .. " left as they are.") end

elseif name == "init" or name == "gen" then
  save_ops(load_ops())

else
  fail("Unknown command: " .. name, 2)
end
