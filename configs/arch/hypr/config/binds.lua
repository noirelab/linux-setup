local mainMod = "SUPER"
local noctCall = "noctalia msg "
local notch = os.getenv("HOME") .. "/notch/target/release/notch "
local launchPrefix = "uwsm app -- " -- if you are not using UWSM, make this empty (e.g. "")

-- No notebook as teclas de hardware não dependem do noctalia (~/notch/plano-noctalia.md, etapa 1).
-- Os passos são os mesmos dele: 5% no volume e no brilho. O aviso na tela vem do notch.
local cmd = {
    volumeUp   = noctCall .. "volume-up",
    volumeDown = noctCall .. "volume-down",
    volumeMute = noctCall .. "volume-mute",
    micMute    = noctCall .. "mic-mute",
    mediaToggle = noctCall .. "media toggle",
    mediaNext  = noctCall .. "media next",
    mediaPrev  = noctCall .. "media previous",
    brightUp   = noctCall .. "brightness-up",
    brightDown = noctCall .. "brightness-down",
    power      = noctCall .. "power-set ",
}
if MACHINE.notch then
    cmd = {
        volumeUp   = "wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+",
        volumeDown = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",
        volumeMute = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",
        micMute    = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle",
        mediaToggle = os.getenv("HOME") .. "/.local/bin/media-toggle",
        mediaNext  = "playerctl -i firefox next",
        mediaPrev  = "playerctl -i firefox previous",
        brightUp   = "brightnessctl -q -c backlight set 5%+",
        brightDown = "brightnessctl -q -c backlight -n6000 set 5%-", -- piso de 5% (máximo 120000): em zero a tela apaga
        power      = "powerprofilesctl set ",
    }
end

---------------------------
---- WINDOW MANAGEMENT ----
---------------------------

-- Window manipulation
hl.bind(mainMod .. " + Escape",      hl.dsp.exec_cmd("hyprctl kill"))
hl.bind(mainMod .. " + Q",           hl.dsp.window.close())
hl.bind(mainMod .. " + ALT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + D",           hl.dsp.window.fullscreen({ mode = 1 }))
hl.bind(mainMod .. " + F",           hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + J",           hl.dsp.layout("togglesplit"))

-- Change focus
hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + Up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + Down",  hl.dsp.focus({ direction = "down" }))
hl.bind("ALT + Tab",           hl.dsp.window.cycle_next())
hl.bind(mainMod .. " + Tab",   hl.dsp.exec_cmd(noctCall .. "window-switcher"))

-- Move active window around workspaces & monitors
hl.bind(mainMod .. " + SHIFT + Up",                   hl.dsp.window.move({ direction = "u" }))
hl.bind(mainMod .. " + SHIFT + Right",                hl.dsp.window.move({ direction = "r" }))
hl.bind(mainMod .. " + SHIFT + Left",                 hl.dsp.window.move({ direction = "l" }))
hl.bind(mainMod .. " + SHIFT + Down",                 hl.dsp.window.move({ direction = "d" }))
hl.bind(mainMod .. " + SHIFT + 1",                    hl.dsp.window.move({ monitor = MONITOR1 }))
hl.bind(mainMod .. " + SHIFT + 2",                    hl.dsp.window.move({ monitor = MONITOR2 }))
hl.bind(mainMod .. " + SHIFT + 3",                    hl.dsp.window.move({ monitor = MONITOR3 }))
hl.bind(mainMod .. " + SHIFT + mouse_up",             hl.dsp.window.move({ monitor   = "+1" }))
hl.bind(mainMod .. " + SHIFT + mouse_down",           hl.dsp.window.move({ monitor   = "-1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + Right",      hl.dsp.window.move({ workspace = "r+1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + Left",       hl.dsp.window.move({ workspace = "r-1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + mouse_up",   hl.dsp.window.move({ workspace = "r+1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + mouse_down", hl.dsp.window.move({ workspace = "r-1" }))
for i = 1, NUM_WPM do
    local key = i % 10
    hl.bind(mainMod .. " + SHIFT + CONTROL + " .. key, hl.dsp.window.move({ workspace = "m~" .. i }))
end

-- Move & Resize with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag())
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize())

------------------
---- LAUNCHER ----
------------------

hl.bind(mainMod .. " + Return",     hl.dsp.exec_cmd(launchPrefix .. TERMINAL))
hl.bind(mainMod .. " + E",          hl.dsp.exec_cmd(launchPrefix .. FILE_MANAGER))
hl.bind(mainMod .. " + T",          hl.dsp.exec_cmd(launchPrefix .. EDITOR))
hl.bind(mainMod .. " + C",          hl.dsp.exec_cmd(launchPrefix .. CALCULATOR))
hl.bind(mainMod .. " + W",          hl.dsp.exec_cmd(launchPrefix .. BROWSER))
hl.bind(mainMod .. " + G",          hl.dsp.exec_cmd("xdg-open https://gemini.google.com"))
hl.bind(mainMod .. " + slash",      hl.dsp.exec_cmd(launchPrefix .. "discord"))
hl.bind(mainMod .. " + S",          hl.dsp.exec_cmd(launchPrefix .. "spotify"))
hl.bind("CONTROL + SHIFT + Escape", hl.dsp.exec_cmd(launchPrefix .. TERMINAL .. " -e btop"))
if not MACHINE.notch then
    hl.bind(mainMod .. " + Z",      hl.dsp.exec_cmd(noctCall .. "settings-toggle"))
end
-- No notebook abrem no notch; sem ele (desktop ou serviço parado), no painel do noctalia
hl.bind(mainMod .. " + X",          hl.dsp.exec_cmd("sh -c '" .. notch .. "tela inicio 2>/dev/null || " .. noctCall .. "panel-toggle control-center'"))
hl.bind(mainMod .. " + ALT + C",    hl.dsp.exec_cmd("sh -c '" .. notch .. "tela energia 2>/dev/null || " .. noctCall .. "panel-toggle session'"))
-- No notebook abre no notch; sem ele (desktop ou serviço parado), no walker
hl.bind(mainMod .. " + Space",      hl.dsp.exec_cmd("sh -c '" .. os.getenv("HOME") .. "/notch/target/release/notch lancador 2>/dev/null || walker'"))
hl.bind(mainMod .. " + period",     hl.dsp.exec_cmd(noctCall .. "panel-toggle launcher /emo"))
hl.bind(mainMod .. " + L",          hl.dsp.exec_cmd(noctCall .. "session lock"))

---------------------------
---- HARDWARE CONTROLS ----
---------------------------

-- Audio
local knobDevices = {
    "compx-2.4g-wireless-receiver-consumer-control", -- receptor 2.4G
    "by-tech-gaming-keyboard-consumer-control",      -- cabo
}
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(cmd.volumeUp),   { locked = true, repeating = true, device = { inclusive = false, list = knobDevices } })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(cmd.volumeDown), { locked = true, repeating = true, device = { inclusive = false, list = knobDevices } })
-- No AULA F99 Pro, o giro do knob e Fn+F11/F12 enviam a mesma tecla pelo mesmo dispositivo; só a duração
-- difere (medido: giro até 20 ms, dedo a partir de 50 ms). Soltou antes do corte: scroll. Segurou: volume.
local knobCutoffMs, holdDelayMs, holdRepeatMs = 35, 400, 60
local maxSteps = 30 -- cobre a faixa toda e impede repetição sem fim se o soltar se perder
local function bindKnob(key, volumeCmd, wheelStep)
    local press = 0 -- muda a cada apertar/soltar e invalida os timers anteriores
    local isTap = false
    -- transparent: sem isso o Hyprland ignora o soltar quando outra tecla é apertada junto
    local opts  = { inclusive = true, list = knobDevices }
    hl.bind(key, function()
        press = press + 1
        isTap = true
        local current = press
        local steps = 0
        local function volume(nextMs)
            if press ~= current or steps >= maxSteps then return end
            steps = steps + 1
            isTap = false
            hl.exec_cmd(volumeCmd)
            hl.timer(function() volume(holdRepeatMs) end, { timeout = nextMs, type = "oneshot" })
        end
        hl.timer(function() volume(holdDelayMs) end, { timeout = knobCutoffMs, type = "oneshot" })
    end, { locked = true, transparent = true, device = opts })
    hl.bind(key, function()
        press = press + 1
        if isTap then hl.exec_cmd("ydotool mousemove --wheel -- 0 " .. wheelStep) end
        isTap = false
    end, { locked = true, release = true, transparent = true, device = opts })
end
bindKnob("XF86AudioRaiseVolume", cmd.volumeUp, 1)    -- horário sobe
bindKnob("XF86AudioLowerVolume", cmd.volumeDown, -1) -- anti-horário desce
-- O clique do knob do AULA F99 envia XF86AudioMute: nele vira play/pause, nos demais teclados segue mudo
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(cmd.volumeMute), { locked = true, device = { inclusive = false, list = knobDevices } })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(cmd.mediaToggle), { locked = true, device = { inclusive = true, list = knobDevices } })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(cmd.micMute),    { locked = true })

-- Media
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd(cmd.mediaToggle),   { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(cmd.mediaToggle),   { locked = true })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd(cmd.mediaNext),     { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd(cmd.mediaPrev), { locked = true })

-- Brightness
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(cmd.brightUp),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(cmd.brightDown), { locked = true, repeating = true })

-- Energia: alterna entre normal (balanced) e economia (power-saver)
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("sh -c 'if powerprofilesctl get | grep -q power-saver; then " .. cmd.power .. "balanced; else " .. cmd.power .. "power-saver; fi'"))

-------------------
---- UTILITIES ----
-------------------

-- Screen Capture
hl.bind(mainMod .. " + P",         hl.dsp.exec_cmd("hyprpicker -a"))
hl.bind("Print",                   hl.dsp.exec_cmd("/home/noirelab/.local/bin/screenshot.sh shoot"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("/home/noirelab/.local/bin/screenshot.sh shoot"))
hl.bind(mainMod .. " + Print",     hl.dsp.exec_cmd("/home/noirelab/.local/bin/screenshot.sh full"))

-- Theming and Wallpaper
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd(noctCall .. "panel-toggle wallpaper"))

-- Clipboard
-- No notebook abre no notch; sem ele (desktop ou serviço parado), no painel do noctalia
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("sh -c '" .. os.getenv("HOME") .. "/notch/target/release/notch copias 2>/dev/null || " .. noctCall .. "panel-toggle clipboard'"))

-- Notifications
-- No notebook abre no notch; sem ele (desktop ou serviço parado), no painel do noctalia
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("sh -c '" .. os.getenv("HOME") .. "/notch/target/release/notch tela notificacoes 2>/dev/null || " .. noctCall .. "panel-toggle noirelab/hub:home notifications'"))

-- Notch do notebook: abre e fecha (Esc também fecha)
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(os.getenv("HOME") .. "/notch/target/release/notch alternar"))

-------------------------------
---- WORKSPACES & MONITORS ----
-------------------------------

-- Focus on monitors
hl.bind(mainMod .. " + 1", hl.dsp.focus({ monitor = MONITOR1 }))
hl.bind(mainMod .. " + 2", hl.dsp.focus({ monitor = MONITOR2 }))
hl.bind(mainMod .. " + 3", hl.dsp.focus({ monitor = MONITOR3 }))

-- Focus on workspace number
-- Absolute
for i = 1, NUM_WPM do
    local key = i % 10
    hl.bind(mainMod .. " + TAB + " .. key, hl.dsp.focus({ workspace = i }))
end
-- Relative
for i = 1, NUM_WPM do
    local key = i % 10
    hl.bind(mainMod .. " + CONTROL + " .. key, hl.dsp.focus({ workspace = "m~" .. i }))
end

-- Move to adjacent workspaces and next empty on a given monitor
hl.bind(mainMod .. " + CONTROL + Right",       hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + CONTROL + Left",        hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mainMod .. " + CONTROL + Down",        hl.dsp.focus({ workspace = "emptym" }))
hl.bind(mainMod .. " + SHIFT + equal",         hl.dsp.focus({ workspace = "emptym" }))

-- Scroll through existing workspaces & monitors
hl.bind(mainMod .. " + mouse_down",           hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + mouse_up",             hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mainMod .. " + CONTROL + mouse_up",   hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + CONTROL + mouse_down", hl.dsp.focus({ workspace = "m-1" }))

-- Special workspace (scratchpad / minimize)
hl.bind(mainMod .. " + M",              hl.dsp.window.move({ workspace = "special:minimized", silent = true }))
hl.bind(mainMod .. " + N",              hl.dsp.workspace.toggle_special("minimized"))
hl.bind(mainMod .. " + SHIFT + N",      hl.dsp.window.move({ workspace = "e+0" }))
hl.bind(mainMod .. " + SHIFT + D",      hl.dsp.exec_cmd(os.getenv("HOME") .. "/.config/hypr/scripts/show-desktop.sh"))
