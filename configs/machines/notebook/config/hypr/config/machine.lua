-- So deste computador (notebook). O resto da config e igual nas duas maquinas.
return {
    primary   = "eDP-1",    -- tela embutida, workspaces 1 a 3
    secondary = "HDMI-A-1", -- workspaces 4 a 6
    vaapi     = "iHD", -- VA-API na Intel, a mesma GPU que desenha a tela (nvidia causava stutter no Chrome)
    gaps_out = 6, -- tela pequena; sem isto vale o padrao do decorations.lua
    notch = true, -- ~/notch no lugar da barra do noctalia
    icc = {},
    xrandr_primary = false,
}
