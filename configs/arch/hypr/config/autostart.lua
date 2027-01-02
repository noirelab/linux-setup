-- Auto-start config
-- if you dont use UWSM add your auto start programs here, otherwise use XDG autostart https://wiki.archlinux.org/title/XDG_Autostart

hl.on("hyprland.start", function ()
    -- login automatico: bloqueia antes de abrir o resto
    hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/longe-bloquear")
    -- Sunshine para o acesso remoto (so onde estiver instalado); nao depende do graphical-session.target
    hl.exec_cmd("bash -c 'dbus-update-activation-environment --systemd --all && systemctl --user start app-dev.lizardbyte.app.Sunshine.service'")
    -- opendeck starts hidden to tray (--hide); same env import chain as chico
    hl.exec_cmd("bash -c 'dbus-update-activation-environment --systemd --all && systemctl --user start opendeck.service'")
    -- elephant feeds walker (SUPER+Space); graphical-session.target never activates here
    hl.exec_cmd("bash -c 'dbus-update-activation-environment --systemd --all && systemctl --user start elephant.service'")
    -- walker residente: sem ele cada SUPER+Space abre o GTK do zero
    hl.exec_cmd("walker --gapplication-service")
    -- easyeffects: RNNoise on the headset mic (preset voz-limpa), hidden service mode
    hl.exec_cmd("bash -c 'dbus-update-activation-environment --systemd --all && systemctl --user start easyeffects.service'")
    -- nava-notifyd: daemon proprio de notificacoes (GTK4 + layer-shell); com o notch, quem recebe e ele
    if not MACHINE.notch then
        hl.exec_cmd("bash -c 'dbus-update-activation-environment --systemd --all && systemctl --user start nava-notifyd.service'")
    end
    -- spotify opens on special:minimized (window rule), toggle with SUPER+N
    hl.exec_cmd("spotify")
    hl.exec_cmd("systemctl --user start awww-daemon.service")
    hl.exec_cmd("awww img " .. os.getenv("HOME") .. "/Pictures/wallpaper.jpg --outputs DP-1,HDMI-A-1")
    hl.exec_cmd("noctalia")
    -- notch do notebook: esconde a barra do noctalia quando ele responder
    -- restart e reset-failed: depois de um logout o servico pode ter sobrado em falha
    if MACHINE.notch then
        hl.exec_cmd("bash -c 'dbus-update-activation-environment --systemd --all && systemctl --user reset-failed notch.service; systemctl --user restart notch.service'")
    end
    -- MX Master 4 vibra quando uma janela arrastada encaixa no tiling ou muda de monitor
    hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/hypr-haptic")
    hl.exec_cmd("xhost +SI:localuser:root")
    hl.exec_cmd(os.getenv("HOME") .. "/.config/hypr/scripts/dock-special.sh")
    if MACHINE.xrandr_primary then
        hl.exec_cmd("xrandr --output " .. PRIMARY_MONITOR .. " --primary")
    end
    -- AT-SPI ligado: apps GTK/Qt/Firefox expõem botões e campos para o `cu` (computer use)
    hl.exec_cmd("busctl --user set-property org.a11y.Bus /org/a11y/bus org.a11y.Status IsEnabled b true")
end)
