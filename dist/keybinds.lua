-- ledge keybinds for Hyprland (Lua config). Mirrors the Caelestia binds in
-- ~/.config/hypr/hyprland/keybinds.lua, reusing your `variables` key names, but sends them to
-- ledge through global shortcuts ("ledge:<name>") instead of Caelestia.
--
-- Use it:
--   1. Copy or symlink this file to ~/.config/hypr/hyprland/ledge-keybinds.lua
--   2. In keybinds.lua, comment out the Caelestia binds listed below (the same key cannot be bound
--      twice) and add:  require("hyprland.ledge-keybinds")
--   3. Stop Caelestia first (qs -c caelestia kill) and start ledge (qs -p /path/to/shell.qml).
--
-- Caelestia binds this replaces: kbLauncher, kbSession, kbShowSidebar, kbClearNotifs, kbShowPanels,
-- kbLock, kbScreenshotFreeze/Region, brightness, media. dist/switch-shell.sh does all of this.

local vars = require("variables")

local locked           = { locked = true }
local locked_repeating = { locked = true, repeating = true }

local function flatten(keys, out)
    out = out or {}
    if type(keys) == "table" then
        for _, k in pairs(keys) do flatten(k, out) end
    elseif type(keys) == "string" and keys:match("%S") then
        out[#out + 1] = keys
    end
    return out
end

local function bind(keys, name, flags)
    for _, key in ipairs(flatten(keys)) do
        hl.bind(key, hl.dsp.global("ledge:" .. name), flags)
    end
end

-- Launcher: tapping SUPER alone opens it (on release, like your Caelestia bind).
-- A "release" bind that calls global() reaches the shell as no event at all on Hyprland 0.57, so
-- this one goes through IPC instead (same as the Caelestia bind did).
local qml = os.getenv("LEDGE_QML") or (os.getenv("HOME") .. "/Projects/ledge/shell.qml")
for _, key in ipairs(flatten(vars.kbLauncher)) do
    hl.bind(key, hl.dsp.exec_cmd("qs -p " .. qml .. " ipc call popups toggle launcher"), { release = true, ignore_mods = true })
end

-- Panels
bind(vars.kbSession, "status")             -- quick settings + power menu
bind(vars.kbShowSidebar, "notifications")  -- notification drawer
bind(vars.kbShowPanels, "dock")
bind(vars.kbClearNotifs, "clearNotifs", locked)
bind(vars.kbLock, "lock")

-- Screenshots: ledge has no freeze mode, so the two Caelestia "global" screenshot keys grab a
-- region / the active window. Alt+Tab keeps cycling windows; to use the switcher instead:
--   bind(vars.kbWindowCycleNext, "overviewNext")  -- and remove your window.cycle_next bind
bind(vars.kbScreenshotFreeze, "screenshot")
bind(vars.kbScreenshotRegion, "screenshotWindow")
bind(vars.kbScreenshot, "screenshotScreen")      -- Print: whole screen

-- Recording and the colour picker are ledge's own too (no Caelestia CLI needed).
bind(vars.kbRecord, "record")                    -- start/stop, whole screen
bind(vars.kbRecordSound, "recordSound")          -- same, with system sound
bind(vars.kbRecordRegion, "recordRegion")        -- same, a region
bind(vars.kbColorPicker, "colorPicker")

-- Brightness
bind("XF86MonBrightnessUp", "brightnessUp", locked_repeating)
bind("XF86MonBrightnessDown", "brightnessDown", locked_repeating)

-- Media
bind({ vars.kbMediaToggle, "XF86AudioPlay", "XF86AudioPause" }, "mediaToggle", locked)
bind({ vars.kbMediaNext, "XF86AudioNext" }, "mediaNext", locked)
bind({ vars.kbMediaPrev, "XF86AudioPrev" }, "mediaPrev", locked)
bind({ vars.kbMediaStop, "XF86AudioStop" }, "mediaStop", locked)

-- Volume and mic mute need no ledge bind: keep your wpctl binds, the OSD follows PipeWire.

-- Not bound by default (add keys if you want them):
--   bind("SUPER + SHIFT + N", "dnd")          toggle do not disturb
--   bind("SUPER + I", "settings")             settings window (last section shown)
--   bind("SUPER + P", "displays")             display settings
--   bind("SUPER + T", "workspaces")           workspaces popup
--   bind("SUPER + C", "island")               clock island
--   bind("SUPER + Escape", "closeAll")        close any open popup

-- Layer rules. The settings window is one full-screen layer (dim scrim plus centred panel) and
-- animates itself; Hyprland's layersIn "slide" would drag the scrim down with it like a curtain.
hl.layer_rule({ match = { namespace = "ledge-settings" }, no_anim = true })
