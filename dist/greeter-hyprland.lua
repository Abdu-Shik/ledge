-- Hyprland config for the ledge greeter (greetd runs: Hyprland -c this file, as user `greeter`).
-- Why Hyprland and not cage: cage has no libinput config, so tap-to-click on the touchpad is off
-- and the greeter's buttons ignore taps.
-- Rescue: Ctrl+Alt+F3 for a text console.
hl.config({
    input = {
        kb_layout = "us",
        touchpad = { tap_to_click = true, natural_scroll = true, disable_while_typing = true },
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
    },
    animations = { enabled = false },
    decoration = { blur = { enabled = false }, shadow = { enabled = false } },
    general = { border_size = 0, gaps_in = 0, gaps_out = 0 },
})

-- The greeter window fills the screen.
hl.window_rule({ match = { title = "ledge greeter" }, float = false, fullscreen = true })

-- When the greeter exits (after Greetd.launch, or on a crash), end this compositor so greetd
-- can start the chosen session (or restart the greeter).
hl.on("hyprland.start", function()
    hl.exec_cmd([[sh -c 'qs -p /usr/share/ledge-greeter/shell.qml; hyprctl eval "hl.dispatch(hl.dsp.exit())"']])
end)
