-- So deste computador (notebook). O resto da config e igual nas duas maquinas.
return {
    primary   = "eDP-1",    -- tela embutida, workspaces 1 a 3
    secondary = "HDMI-A-1", -- workspaces 4 a 6
    vaapi     = "iHD", -- VA-API na Intel, a mesma GPU que desenha a tela (nvidia causava stutter no Chrome)
    icc = {},
    xrandr_primary = false,
}
