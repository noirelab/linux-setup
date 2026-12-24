-- Hyprland default apps

TERMINAL     = "kitty"
FILE_MANAGER = "nemo"
BROWSER      = "firefox"
EDITOR       = "gnome-text-editor --new-window"
CALCULATOR   = "gnome-calculator"

-- Monitors
MONITOR1 = "HDMI-A-1"
MONITOR2 = "DP-1"
MONITOR3 = ""

-- O que muda entre desktop e notebook: configs/machines/<maquina>/config/hypr/config/machine.lua
MACHINE = require("config.machine")
PRIMARY_MONITOR   = MACHINE.primary
SECONDARY_MONITOR = MACHINE.secondary

-- Workspaces
NUM_WPM = 3 -- Number of workspaces per monitor (Max 10)
