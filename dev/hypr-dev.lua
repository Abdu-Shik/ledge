-- Nested Hyprland config for developing the shell.
-- Started by dev/run-nested.sh, which sets LEDGE_DIR.
--
-- The host session grabs SUPER binds, so this config uses ALT as the modifier.

local dir   = os.getenv("LEDGE_DIR") or (os.getenv("HOME") .. "/Projects/myde")
local shell = "qs -p " .. dir .. "/shell.qml"

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

hl.config({
    general = {
        layout = "dwindle",
    },
    misc = {
        -- Lets a restarted shell take over a lock whose client died (crash recovery).
        allow_session_lock_restore = true,
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
    },
})

hl.on("hyprland.start", function()
    hl.exec_cmd("hyprpaper -c " .. os.getenv("HYPRPAPER_CONF"))
    hl.exec_cmd(shell)
    hl.exec_cmd("foot")
end)

hl.bind("ALT + Return", hl.dsp.exec_cmd("foot"))
hl.bind("ALT + Q", hl.dsp.window.close())
-- Full restart of the shell (QML hot-reloads on save; this is for when it doesn't)
hl.bind("ALT + R", hl.dsp.exec_cmd("pkill -f '" .. shell .. "'; sleep .2; " .. shell))

for i = 1, 5 do
    hl.bind("ALT + " .. i, hl.dsp.focus({ workspace = tostring(i) }))
end
