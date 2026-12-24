-- So deste computador (desktop). O resto da config e igual nas duas maquinas.
return {
    primary   = "HDMI-A-1", -- workspaces 1 a 3, jogos e apps X11
    secondary = "DP-1",     -- workspaces 4 a 6, em pe
    vaapi     = "nvidia",
    -- O monitor HDMI le a faixa completa como limitada (pretos esmagados) e o menu
    -- Black Level dele e travado; o VCGT do ICC espreme a saida para 16-235.
    -- Refazer: scripts/hdmi-range-icc.py hdmi-range.icc PRETO BRANCO GAMMA
    icc = { ["HDMI-A-1"] = os.getenv("HOME") .. "/.config/hypr/hdmi-range.icc" },
    xrandr_primary = true, -- jogos e apps X11 abrem na saida primaria do XWayland
}
