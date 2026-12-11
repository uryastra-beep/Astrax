-- Window look, global and per app (SUPER+C > Astrax > Windows).
-- ~/.config/astrax/windows.lua is written by scripts/astrax-windows.sh; when it does not exist (or has
-- nothing in it) this file does nothing and the look stays whatever decorations.lua / windowrules.lua say.
-- It is read with loadfile, so saving it never reloads Hyprland by itself: the tab applies a change with
-- `astrax-windows apply` (a config-only reload). Required after config.windowrules so the per-app rules win.
--   style "astrax"  the macOS look: title bar with the traffic lights (hyprbars) and a coloured border
--   style "classic" plain Hyprland windows: border, no title bar
local HOME = os.getenv("HOME") or ""
local file = (os.getenv("XDG_CONFIG_HOME") or (HOME .. "/.config")) .. "/astrax/windows.lua"
local chunk = loadfile(file)
if not chunk then return end
local ok, cfg = pcall(chunk)
if not ok or type(cfg) ~= "table" then return end
local g, apps = cfg.global or {}, cfg.apps or {}

-- border colour presets: { colours, angle }; "astrax" leaves the theme gradient alone
local BORDERS = {
    purple = { { "rgba(c9a7ffff)", "rgba(7c4dffff)" }, 45 },
    blue   = { { "rgba(8ec5ffff)", "rgba(3b82f6ff)" }, 45 },
    pink   = { { "rgba(ff9ad5ff)", "rgba(c44dffff)" }, 45 },
    orange = { { "rgba(ffc27aff)", "rgba(ff6b35ff)" }, 45 },
    white  = { { "rgba(f2f0f7ee)" }, 0 },
}

-- a bad field in one rule must never take the rest of the config down
local function rule(r) pcall(hl.window_rule, r) end
local function exact(class) return "^(" .. class:gsub("([%.%+%*%?%(%)%[%]%^%$|\\])", "\\%1") .. ")$" end

-- global values
local general, deco = {}, {}
if g.border_size then general.border_size = g.border_size end
if g.rounding then deco.rounding = g.rounding end
if g.active_opacity then deco.active_opacity = g.active_opacity end
if g.inactive_opacity then deco.inactive_opacity = g.inactive_opacity end
local b = BORDERS[g.border_color or ""]
if b then general.col = { active_border = { colors = b[1], angle = b[2] } } end
pcall(hl.config, { general = general, decoration = deco })
if g.bar_height then pcall(hl.config, { plugin = { hyprbars = { bar_height = g.bar_height } } }) end

-- global style: classic = no title bar anywhere
if g.style == "classic" then
    rule({ match = { class = ".*" }, ["hyprbars:no_bar"] = true })
end

-- per app
for _, a in ipairs(apps) do
    if type(a) == "table" and a.class then
        local r = { match = { class = exact(a.class) } }
        if a.style == "classic" then r["hyprbars:no_bar"] = true end
        if a.style == "astrax" then r["hyprbars:no_bar"] = false end
        if a.border_size then r.border_size = a.border_size end
        if a.rounding then r.rounding = a.rounding end
        if a.active_opacity and a.inactive_opacity then
            r.opacity = string.format("%.2f override %.2f override", a.active_opacity, a.inactive_opacity)
        end
        local ab = BORDERS[a.border_color or ""]
        if ab then r.border_color = table.concat(ab[1], " ") .. " " .. ab[2] .. "deg" end
        rule(r)
    end
end
