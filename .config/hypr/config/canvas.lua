-- Infinite Canvas (optional): zoom and pan for floating windows.
--
-- Loaded from hyprland.lua. It does nothing unless the module is installed, turned on
-- (SUPER+C > Astrax > Infinite Canvas, or `astrax-canvas enable`) and built against the installed
-- Hyprland headers. It returns { active = true } when it took over, so hyprland.lua can skip the
-- previous infinite-desktop daemon and binds instead of running both.
--
-- The plugins and scripts are Infinite Canvas for Hyprland by sarodscommits (MIT,
-- https://codeberg.org/sarodscommits/hyprland-infinite-canvas), downloaded at a pinned commit by
-- `astrax-canvas install`. This file is a trimmed version of that project's hypr/canvas.lua
-- (Copyright (c) 2026 sarodscommits, MIT) with Astrax's rules:
--   * nothing loads unless the .so files were built against the installed Hyprland (a plugin built
--     against other headers must not be loaded; rebuild with `astrax-canvas build`);
--   * the settings file is read with loadfile, so saving it never makes Hyprland reload and swap
--     plugins in a running session (the plugin settings apply at the next login; the daemon's
--     pan and magnet settings are re-read live);
--   * zoom is CTRL+SUPER (SUPER+wheel switches workspaces here) and the binds that already existed
--     (SUPER+D, arrows, SUPER+ALT+arrows) keep doing what they did.

local HOME  = os.getenv("HOME") or ""
local ROOT  = (os.getenv("XDG_DATA_HOME") or (HOME .. "/.local/share")) .. "/astrax/canvas"
local FLAG  = (os.getenv("XDG_CONFIG_HOME") or (HOME .. "/.config")) .. "/astrax/canvas.enabled"
local CONF  = os.getenv("INFINITE_CANVAS_CONFIG") or (HOME .. "/.config/hypr/infinite-canvas.lua")
local SCRIPTS = ROOT .. "/scripts"
local off = { active = false }

local function read(path)
    local h = io.open(path, "r")
    if not h then return nil end
    local t = h:read("a")
    h:close()
    return t
end

if not read(FLAG) then return off end

-- built against this Hyprland?
local function built_for_this_hyprland()
    local saved = (read(ROOT .. "/built.hash") or ""):match("%x+")
    if not saved or not read(ROOT .. "/lib/canvaszoom.so") then return false end
    local ph = io.popen("astrax-canvas hash 2>/dev/null || \"$HOME/scripts/astrax-canvas.sh\" hash 2>/dev/null")
    local now = ph and (ph:read("a") or ""):match("%x+")
    if ph then ph:close() end
    return now ~= nil and now == saved
end
if not built_for_this_hyprland() then return off end

-- settings: not require(), so saving the file doesn't trigger a reload
local cfg = {}
do
    local f = loadfile(CONF)
    if f then
        local ok, t = pcall(f)
        if ok and type(t) == "table" then cfg = t end
    end
end

local function sec(name) return type(cfg[name]) == "table" and cfg[name] or {} end
local function pick(v, def)  -- value from the settings when it has the default's type, else the default
    if v == nil or type(v) ~= type(def) then return def end
    return v
end
local function q(p) return "'" .. p:gsub("'", "'\\''") .. "'" end

-- "SUPER ALT" / "SUPER + ALT" -> parts; combo() for binds, plain() for plugin mods
local function parts(m)
    local t = {}
    for w in m:gmatch("[^%s+]+") do t[#t + 1] = w:upper() end
    return t
end
local function combo(m) return table.concat(parts(m), " + ") end
local function plain(m) return table.concat(parts(m), " ") end

local gen, gest, keys = sec("general"), sec("gestures"), sec("keys")
local function mods(id, def)
    local v = gest[id]
    if v == false then return nil end
    if type(v) == "string" and v ~= "" then return v end
    return def
end
local drag_mods, resize_mods = mods("drag", "SUPER"), mods("resize", "SUPER")
local touch_mods, zoom_mods = mods("touch", "SUPER ALT"), mods("zoom", "CTRL SUPER")

local function load_plugin(name, settings)
    local so = ROOT .. "/lib/" .. name .. ".so"
    if not read(so) then return end
    if not pcall(hl.plugin.load, so) then return end
    pcall(hl.config, { plugin = { [name] = settings } })
end

-- Plugins
local cz = sec("canvaszoom")
load_plugin("canvaszoom", {
    step           = pick(cz.step, 1.12),
    min            = pick(cz.min, 0.2),
    max            = pick(cz.max, 10.0),
    speed          = pick(cz.speed, 16.0),
    tiled_speed    = pick(cz.tiled_speed, 9.0),
    pan_stiffness  = pick(cz.pan_stiffness, 140.0),
    pan_damping    = pick(cz.pan_damping, 16.0),
    eat_wheel      = pick(cz.eat_wheel, true) and zoom_mods ~= nil,
    wheel_mods     = plain(zoom_mods or "CTRL SUPER"),
    pan_smooth     = pick(cz.pan_smooth, true),
    toggle_handoff = pick(cz.toggle_handoff, true),
    blur_fix       = pick(cz.blur_fix, true),
})

local db = sec("doubleborder")
if pick(db.enabled, false) then
    load_plugin("doubleborder", {
        enabled        = true,
        border_size    = pick(db.border_size, 6),
        gap            = pick(db.gap, 0),
        part_of_window = true,
        active_only    = pick(db.active_only, false),
        col = {
            active_border   = pick(db.active_color, "rgba(ffffff88)"),
            inactive_border = pick(db.inactive_color, "rgba(ffffff44)"),
            gap             = pick(db.gap_color, "rgba(00000000)"),
        },
    })
end

local ld = sec("livedrag")
if pick(ld.enabled, false) then
    load_plugin("livedrag", {
        enabled      = true,
        master_mode  = pick(ld.master_mode, "shift"),
        dwindle_mode = pick(ld.dwindle_mode, "shift"),
        resize       = pick(ld.resize, true),
    })
end

local dt = sec("drawterm")
if pick(dt.enabled, false) and drag_mods then
    load_plugin("drawterm", {
        enabled  = true,
        mods     = plain(drag_mods),
        button   = 272,
        command  = pick(dt.command, "kitty"),
        color    = pick(dt.color, "rgb(000000)"),
        opacity  = pick(dt.opacity, 0.4),
        rounding = pick(dt.rounding, -1),
        blur     = pick(dt.blur, false),
        min_size = pick(dt.min_size, 40),
        inset    = pick(dt.inset, -1),
        floating = pick(dt.floating, true),
    })
end

local tc = sec("touchcanvas")
if pick(tc.enabled, true) and touch_mods then
    load_plugin("touchcanvas", {
        enabled      = true,
        mods         = plain(touch_mods),
        pan          = pick(tc.pan, true),
        scroll_pan   = pick(tc.scroll_pan, true),
        pinch        = pick(tc.pinch, true),
        pan_speed    = pick(tc.pan_speed, 1.0),
        pinch_speed  = pick(tc.pinch_speed, 1.0),
        hud          = pick(tc.hud, true),
        hud_position = pick(tc.hud_position, "bottom-right"),
        hud_margin   = pick(tc.hud_margin, 20),
        hud_scale    = pick(tc.hud_scale, 1.0),
        hud_hold     = pick(tc.hud_hold, 900),
        color        = pick(tc.color, "rgb(000000)"),
        opacity      = pick(tc.opacity, 0.55),
        rounding     = pick(tc.rounding, -1),
        blur         = pick(tc.blur, false),
        fg           = pick(tc.fg, "rgb(ffffff)"),
        invert       = pick(sec("canvas").invert_pan, false),
    })
end

-- Rules (off unless asked for in the settings)
if pick(gen.all_floating, false) then
    hl.window_rule({ name = "infinite-canvas-float", match = { class = ".*" }, float = true })
end
if pick(gen.hide_default_wallpaper, false) then
    hl.config({ misc = { force_default_wallpaper = 0, disable_hyprland_logo = true } })
end

-- Binds. The mouse drag/resize binds already exist in Astrax (general.mouse_binds is off).
if pick(gen.mouse_binds, false) then
    if drag_mods then pcall(hl.bind, combo(drag_mods) .. " + mouse:272", hl.dsp.window.drag(), { mouse = true }) end
    if resize_mods then pcall(hl.bind, combo(resize_mods) .. " + mouse:273", hl.dsp.window.resize(), { mouse = true }) end
end

local function key(id, def, cmd, opts)
    local c = keys[id]
    if c == false then return end
    if type(c) ~= "string" or c == "" then c = def end
    pcall(hl.bind, c, hl.dsp.exec_cmd(cmd), opts)
end
local function py(script, arg) return "python3 " .. q(SCRIPTS .. "/" .. script) .. (arg and (" " .. arg) or "") end
local rep = { repeating = true }

key("zoom_in", "CTRL + SUPER + equal", q(SCRIPTS .. "/zoom_key.sh") .. " in", rep)
key("zoom_out", "CTRL + SUPER + minus", q(SCRIPTS .. "/zoom_key.sh") .. " out", rep)
key("zoom_reset", "CTRL + SUPER + 0", q(SCRIPTS .. "/zoom_key.sh") .. " reset")
key("tile_toggle", "SUPER + D", py("floating_tile_toggle.py"))
for _, d in ipairs({ "left", "right", "up", "down" }) do
    key("nav_" .. d, "SUPER + " .. d, py("navigate_windows.py", d))
    key("move_" .. d, "SUPER + SHIFT + " .. d, py("move_window_tiled.py", d), rep)
    key("resize_" .. d, "SUPER + CTRL + " .. d, py("resize_window.py", d), rep)
    -- the previous infinite-desktop also had SUPER+ALT+arrows for the same move
    key("move_alt_" .. d, "SUPER + ALT + " .. d, py("move_window_tiled.py", d))
end

-- SUPER+ALT + left button is the pan gesture: keep that click away from the window under the cursor
-- (SUPER alone still drags windows). Binds are created once at load, nothing here runs per click.
local pan_mods = mods("pan", "SUPER ALT")
if pan_mods then
    hl.bind(combo(pan_mods) .. " + mouse:272", hl.dsp.exec_cmd(":"), { mouse = true })
end

-- Daemon: mouse pan with inertia, wheel zoom, edge push and window magnets (one instance per session)
hl.on("hyprland.start", function()
    hl.exec_cmd(py("infinite_desktop_core.py") .. ' > "$XDG_RUNTIME_DIR/infinite-canvas.log" 2>&1')
end)

return { active = true }
