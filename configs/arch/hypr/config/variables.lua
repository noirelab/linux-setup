-- Hyprland default apps

TERMINAL     = "kitty"
FILE_MANAGER = "nemo"
BROWSER      = "firefox"
EDITOR       = "gnome-text-editor --new-window"
CALCULATOR   = "gnome-calculator"

-- O que muda entre desktop e notebook: configs/machines/<maquina>/config/hypr/config/machine.lua
MACHINE = require("config.machine")
PRIMARY_MONITOR   = MACHINE.primary
SECONDARY_MONITOR = MACHINE.secondary

-- Monitores dos atalhos SUPER + 1/2/3
MONITOR1 = PRIMARY_MONITOR
MONITOR2 = SECONDARY_MONITOR
MONITOR3 = ""

-- Workspaces
NUM_WPM = 3 -- Number of workspaces per monitor (Max 10)
