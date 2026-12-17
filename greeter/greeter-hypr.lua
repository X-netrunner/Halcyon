-- The login screen's own tiny Hyprland: only so the touchpad has tap-to-click (cage, used before, cannot turn it on).
-- Installed root-owned next to the greeter and started by greeter-compositor. No keybinds, no plugins, nothing of your desktop.
local env = os.getenv
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
hl.config({
    input = {
        kb_layout  = env("XKB_DEFAULT_LAYOUT") or "us",
        kb_variant = env("XKB_DEFAULT_VARIANT") or "",
        kb_options = env("XKB_DEFAULT_OPTIONS") or "",
        numlock_by_default = true,
        touchpad = { tap_to_click = true, natural_scroll = true },
    },
    general = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = { rounding = 0, blur = { enabled = false }, shadow = { enabled = false } },
    animations = { enabled = false },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0 },
})
hl.window_rule({ match = { class = ".*" }, fullscreen = true })
hl.on("hyprland.start", function()
    hl.exec_cmd("quickshell -p /usr/local/share/halcyon-greeter; hyprctl dispatch 'hl.dsp.exit()'")
end)
