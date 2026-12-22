; nava.ahk - binds do Hyprland (configs/arch/hypr/config/binds.lua) que o GlazeWM não faz.
; AutoHotkey v2. Instalado em %USERPROFILE%\.config\ahk\nava.ahk e iniciado pela pasta
; Inicializar (atalho criado pelo setup.ps1, seção desktop).
#Requires AutoHotkey v2.0
#SingleInstance Force
SetWinDelay -1
CoordMode "Mouse", "Screen"

GlazeWs := EnvGet("USERPROFILE") "\.glzr\glazewm\scripts\glaze-ws.ps1"

Glaze(cmd) {
    ; glazewm.exe (CLI) fica no PATH depois do winget install glzr-io.glazewm
    try Run "glazewm.exe command " cmd, , "Hide"
}

GlazeHelper(args) {
    global GlazeWs
    try Run 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' GlazeWs '" ' args, , "Hide"
}

; ---------------------------------------------------------------- shell (Noctalia -> nativo/PowerToys)
; Super+Space: launcher -> PowerToys Run (atalho padrão Alt+Space)
#Space::Send "!{Space}"
; Super+P: color picker (hyprpicker) -> PowerToys Color Picker (Win+Shift+C)
#p::Send "#+c"
; Super+Z: configurações
#z::Run "ms-settings:"
; Super+X fica nativo (menu de energia/sistema), Super+V (clipboard), Super+. (emoji),
; Super+L (bloquear), Super+Tab (alternador) e Super+A (configurações rápidas) também.
; Super+Shift+W: painel de papel de parede
#+w::Run "ms-settings:personalization-background"
; Super+Shift+S: recorte de tela (o S está em DisabledHotkeys, então o atalho nativo não dispara)
#+s::Run "ms-screenclip:?source=hotkey"
; Super+Alt+C: painel de sessão (desligar/reiniciar/sair)
#!c::ComObject("Shell.Application").ShutdownWindows()
; Super+Shift+D: mostrar área de trabalho (show-desktop.sh)
#+d::ComObject("Shell.Application").ToggleDesktop()

; Super+Shift+P: alterna energia entre Alto desempenho e Equilibrado (powerprofilesctl)
#+p::TogglePowerPlan()
TogglePowerPlan() {
    high := "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"
    balanced := "381b4222-f694-41f0-9685-ff5bb260df2e"
    exec := ComObject("WScript.Shell").Exec(A_ComSpec " /c powercfg /getactivescheme")
    out := exec.StdOut.ReadAll()
    if InStr(out, high) {
        RunWait "powercfg /setactive " balanced, , "Hide"
        TrayTip "Equilibrado", "Energia"
    } else {
        RunWait "powercfg /setactive " high, , "Hide"
        TrayTip "Alto desempenho", "Energia"
    }
}

; Super+Esc: hyprctl kill -> clique numa janela para forçar o fechamento (Esc cancela)
#Escape::KillClicked()
KillClicked() {
    ToolTip "Clique na janela para forçar o fechamento (Esc cancela)"
    Loop {
        if GetKeyState("Escape", "P") {
            ToolTip
            return
        }
        if GetKeyState("LButton", "P")
            break
        Sleep 20
    }
    ToolTip
    MouseGetPos , , &hwnd
    try {
        pid := WinGetPID("ahk_id " hwnd)
        name := WinGetProcessName("ahk_id " hwnd)
        if (name = "explorer.exe")
            return
        ProcessClose pid
    }
}

; ---------------------------------------------------------------- teclado (configs/arch/xkb/symbols/bransi)
; ABNT2 num teclado físico ANSI, que não tem a tecla do / ? ao lado do Shift direito.
; A tecla à direita do ponto (scancode 035, ; e : no ABNT2) digita / e ?; com AltGr, ; e :
SC035::SendText "/"
+SC035::SendText "?"
^SC035::Send "^{vkC1}"
<^>!SC035::SendText ";"
<^>!+SC035::SendText ":"
; Shift direito deixa de ser Shift (replace key <RTSH>): sozinho digita :, com o Shift esquerdo digita ;
RShift::SendText ":"
<+RShift::SendText ";"
; Ponto do numpad digita . em vez da , do ABNT2 (kpdl(dot)); com o NumLock desligado segue sendo Del
NumpadDot::SendText "."

; ---------------------------------------------------------------- mouse (Super+LMB/RMB, Super+Scroll)
; Super+botão esquerdo: arrastar janela
#LButton:: {
    MouseGetPos &mx0, &my0, &hwnd
    if WinGetMinMax("ahk_id " hwnd) != 0
        return
    WinGetPos &wx, &wy, , , "ahk_id " hwnd
    while GetKeyState("LButton", "P") {
        MouseGetPos &mx, &my
        WinMove wx + mx - mx0, wy + my - my0, , , "ahk_id " hwnd
        Sleep 10
    }
}
; Super+botão direito: redimensionar janela
#RButton:: {
    MouseGetPos &mx0, &my0, &hwnd
    if WinGetMinMax("ahk_id " hwnd) != 0
        return
    WinGetPos , , &ww, &wh, "ahk_id " hwnd
    while GetKeyState("RButton", "P") {
        MouseGetPos &mx, &my
        WinMove , , Max(200, ww + mx - mx0), Max(120, wh + my - my0), "ahk_id " hwnd
        Sleep 10
    }
}
; Super+Scroll: próxima/anterior workspace aberta neste monitor (m+1 / m-1)
#WheelDown::Glaze("focus --next-active-workspace-on-monitor")
#WheelUp::Glaze("focus --prev-active-workspace-on-monitor")
; Super+Ctrl+Scroll: mesmo sentido invertido, como no binds.lua
#^WheelUp::Glaze("focus --next-active-workspace-on-monitor")
#^WheelDown::Glaze("focus --prev-active-workspace-on-monitor")
; Super+Shift+Scroll: janela para o monitor seguinte/anterior
#+WheelUp::GlazeHelper("move-mon-step next")
#+WheelDown::GlazeHelper("move-mon-step prev")
; Super+Ctrl+Shift+Scroll: janela para a workspace vizinha (r+1 / r-1)
#^+WheelUp::GlazeHelper("move-step next")
#^+WheelDown::GlazeHelper("move-step prev")
