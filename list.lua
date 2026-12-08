-- list.lua: runs your real Hyprland keybinds.lua against a fake `hl` and prints one
-- line per shortcut:  display key <TAB> label <TAB> raw key <TAB> command (if any)
local home = os.getenv("HOME")
local base = (os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")) .. "/hypr/"
package.path = base .. "?.lua;" .. base .. "hyprland/?.lua;" .. package.path
local keybinds_file = os.getenv("KEYBINDS_FILE") or (base .. "hyprland/keybinds.lua")

local function norm(k) return (k:gsub("%s+", ""):lower()) end
local function any()
  return setmetatable({}, { __index = function() return any() end, __call = function() return any() end })
end
local function clean(s) return (tostring(s):gsub("[\t\r\n]", " ")) end
local function pretty(k)
  k = k:gsub("mouse:272", "left mouse button")
       :gsub("mouse:273", "right mouse button")
       :gsub("mouse:274", "middle mouse button")
  return k
end

local rows, rev = {}, {}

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

-- Fake Hyprland API: dispatchers return a label (or {label, cmd} for exec_cmd)
hl = any()
hl.bind = function(keys, action) rows[#rows + 1] = { keys, action } end
hl.dsp = {
  exec_cmd = function(c) c = tostring(c); return { label = "Run: " .. c, cmd = c } end,
  -- Lua-era hyprctl takes a Lua expression, so global shortcuts can be triggered directly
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

-- Fake Caelestia helper module (utils.functions)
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

local ok, err = pcall(dofile, keybinds_file)
if not ok then io.stderr:write("keybinds.lua failed: " .. tostring(err) .. "\n") end

-- Fallback labels for binds whose action is a custom Lua function:
-- derive them from the variable name (vars.kbNormalizeWindow -> "Normalize window")
local function walk(v, name)
  if type(v) == "string" then rev[norm(v)] = name
  elseif type(v) == "table" then for _, x in pairs(v) do walk(x, name) end end
end
local okv, vars = pcall(require, "variables")
if okv and type(vars) == "table" then
  for k, v in pairs(vars) do
    if type(k) == "string" and k:match("^kb") then walk(v, k) end
  end
end

for _, r in ipairs(rows) do
  local a, label, cmd = r[2], nil, ""
  if type(a) == "table" then label, cmd = a.label, a.cmd
  elseif type(a) == "string" then label = a
  else
    local n = rev[norm(r[1])]
    label = n and humanize(n) or "Custom action"
  end
  print(clean(pretty(r[1])) .. "\t" .. clean(label) .. "\t" .. clean(r[1]) .. "\t" .. clean(cmd))
end
