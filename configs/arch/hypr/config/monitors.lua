-- Monitor wiki https://wiki.hypr.land/Configuring/Basics/Monitors/
-- Example: output can be found with hyprctl monitors. Edit variables.lua for the monitor outputs instead of here directly
-- hl.monitor({
--     output    = "MONITOR1",
--     mode      = "1920x1080@60",
--     position  = "0x0",
--     scale     = "1",
-- })

-- nwg-displays writes its config to ~/.config/hypr/monitors.lua
-- (Hyprland's configProvider is lua here, so that file is NOT read
-- by the compositor on its own). Load it explicitly so changes made
-- in nwg-displays take effect on `hyprctl reload`.
local nwg_monitors = os.getenv("HOME") .. "/.config/hypr/monitors.lua"
local f = io.open(nwg_monitors, "r")
if f then
    f:close()
    -- O ICC entra aqui porque o nwg-displays reescreve o monitors.lua
    local monitor = hl.monitor
    hl.monitor = function(spec)
        spec.icc = spec.icc or MACHINE.icc[spec.output]
        monitor(spec)
    end
    dofile(nwg_monitors)
    hl.monitor = monitor
else
    hl.monitor({
        output    = MONITOR1,
        mode      = "preferred",
        position  = "0x0",
        scale     = "1",
        transform = 1, -- 1 = 90° (portrait, flipped)
    })

    hl.monitor({
        output    = MONITOR2,
        mode      = "preferred",
        position  = "1080x0",
        scale     = "1",
    })

    -- notebook: sem regra o Hyprland escolhe 1.5 sozinho, grande demais
    hl.monitor({
        output = "eDP-1",
        mode   = "preferred",
        position = "auto",
        scale  = 1.333333, -- 1440x810; 1.35 não divide 1920x1080 e o Hyprland arredonda para isto
    })
end
