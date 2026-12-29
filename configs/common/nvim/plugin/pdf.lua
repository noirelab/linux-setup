-- PDF dentro do nvim: o pdftoppm (poppler) desenha a página e o vim.ui.img mostra no kitty.
-- j/k rolam, J/K (ou PageDown/PageUp) trocam de página, 12G vai para a página 12, +/-/= zoom.
local pdfs = {} -- buf -> { caminho, paginas, pagina, zoom, x, y, img, chave }
local ultimos = {} -- caminho -> estado ao fechar, para voltar na mesma página

-- Tamanho da célula em pixels, perguntado ao terminal onde a interface do nvim roda
local ffi = require("ffi")
pcall(ffi.cdef, [[
  struct pdf_winsize { unsigned short linhas, colunas, largura, altura; };
  int ioctl(int fd, unsigned long pedido, ...);
]])
local function celula()
  for _, ui in ipairs(vim.api.nvim_list_uis()) do
    local cliente = vim.api.nvim_get_chan_info(ui.chan).client or {}
    local pid = (cliente.attributes or {}).pid or vim.uv.os_getppid()
    local fd = vim.uv.fs_open("/proc/" .. pid .. "/fd/1", "r", 0)
    if fd then
      local t = ffi.new("struct pdf_winsize")
      local ok = ffi.C.ioctl(fd, 0x5413, t) == 0 -- TIOCGWINSZ
      vim.uv.fs_close(fd)
      if ok and t.largura > 0 and t.colunas > 0 then
        return t.largura / t.colunas, t.altura / t.linhas
      end
    end
  end
end

local function escrever(buf, texto)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(texto, "\n"))
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
end

local function apagar(pdf)
  if pdf.img then vim.ui.img.del(pdf.img) end
  pdf.img, pdf.chave = nil, nil
end

local function desenhar(buf)
  local pdf = pdfs[buf]
  if not pdf then return end
  -- ponytail: uma imagem por PDF; o mesmo arquivo em duas divisões aparece só na primeira
  local janela
  for _, j in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(j) == buf then janela = j break end
  end
  if not janela then return apagar(pdf) end
  local lc, ac = celula()
  if not lc then return escrever(buf, "Este terminal não informa o tamanho em pixels; abra no kitty.") end

  local info = vim.fn.getwininfo(janela)[1]
  local colunas, linhas = info.width, info.height - 1 -- 1ª linha: página e zoom
  if colunas < 2 or linhas < 2 then return apagar(pdf) end
  local vl, va = math.floor(colunas * lc), math.floor(linhas * ac)
  local tam = pdf.tamanhos[pdf.pagina]
  local escala = math.min(vl / tam[1], va / tam[2]) * pdf.zoom
  local pl, pa = math.floor(tam[1] * escala), math.floor(tam[2] * escala)
  local w, h = math.min(vl, pl), math.min(va, pa)
  pdf.passo, pdf.max_y = math.floor(va / 5), pa - h
  pdf.x = math.max(0, math.min(pdf.x, pl - w))
  pdf.y = math.max(0, math.min(pdf.y, pa - h))

  local opcoes = {
    row = info.winrow + info.winbar + 1,
    col = info.wincol + math.floor((colunas - w / lc) / 2),
    width = math.max(1, math.floor(w / lc)),
    height = math.max(1, math.floor(h / ac)),
  }
  local chave = vim.inspect({ opcoes, pdf.pagina, pl, pa, pdf.x, pdf.y })
  if chave == pdf.chave then return end
  pdf.chave = chave
  vim.system({
    "pdftoppm", "-png", "-singlefile", "-cropbox", "-f", pdf.pagina, "-l", pdf.pagina,
    "-scale-to-x", pl, "-scale-to-y", pa, "-x", pdf.x, "-y", pdf.y, "-W", w, "-H", h, pdf.caminho,
  }, {}, vim.schedule_wrap(function(r)
    -- Chegou atrasada: já pediram outra página, ou o buffer fechou
    if pdfs[buf] ~= pdf or pdf.chave ~= chave then return end
    if r.code ~= 0 or r.stdout == "" then
      apagar(pdf)
      return escrever(buf, "Falha ao desenhar a página:\n" .. r.stderr)
    end
    escrever(buf, (" página %d de %d · %d%%"):format(pdf.pagina, pdf.paginas, pdf.zoom * 100))
    local antiga = pdf.img
    pdf.img = vim.ui.img.set(r.stdout, opcoes)
    if antiga then vim.ui.img.del(antiga) end
  end))
end

local function ir(buf, pagina, y)
  local pdf = pdfs[buf]
  pagina = math.max(1, math.min(pagina, pdf.paginas))
  pdf.pagina, pdf.y = pagina, y or 0
  desenhar(buf)
end

local function rolar(buf, sentido)
  local pdf = pdfs[buf]
  if not pdf.passo then return end
  local y = pdf.y + sentido * pdf.passo * vim.v.count1
  if sentido > 0 and pdf.y >= pdf.max_y then
    return pdf.pagina < pdf.paginas and ir(buf, pdf.pagina + 1)
  end
  if sentido < 0 and pdf.y <= 0 then
    return pdf.pagina > 1 and ir(buf, pdf.pagina - 1, math.huge)
  end
  pdf.y = y
  desenhar(buf)
end

local function zoom(buf, fator)
  local pdf = pdfs[buf]
  pdf.zoom = fator and math.max(1, math.min(pdf.zoom * fator, 6)) or 1
  desenhar(buf)
end

local grupo = vim.api.nvim_create_augroup("pdf", {})
vim.api.nvim_create_autocmd("BufReadCmd", {
  group = grupo,
  pattern = { "*.pdf", "*.PDF" },
  callback = function(args)
    local buf = args.buf
    local caminho = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":p")
    local antigo = ultimos[caminho] -- o :e descarrega o buffer antes de chegar aqui
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    -- O buffer não contém o PDF: salvar por cima destruiria o arquivo
    vim.api.nvim_clear_autocmds({ group = grupo, buffer = buf })
    vim.api.nvim_create_autocmd({ "BufWriteCmd", "FileWriteCmd" }, {
      group = grupo,
      buffer = buf,
      callback = function() vim.notify("PDF é só leitura aqui", vim.log.levels.WARN) end,
    })

    local r = vim.system({ "pdfinfo", "-f", "1", "-l", "-1", caminho }, { text = true }):wait()
    local tamanhos = {}
    for n, l, a in r.stdout:gmatch("Page%s+(%d+) size:%s+([%d.]+) x ([%d.]+)") do
      tamanhos[tonumber(n)] = { tonumber(l), tonumber(a) }
    end
    for n, giro in r.stdout:gmatch("Page%s+(%d+) rot:%s+(%d+)") do
      local t = tamanhos[tonumber(n)]
      if t and tonumber(giro) % 180 == 90 then t[1], t[2] = t[2], t[1] end
    end
    if #tamanhos == 0 then
      return escrever(buf, "Não consegui ler este PDF:\n" .. r.stderr)
    end
    -- Reabrir ou reler (:e) mantém a página
    pdfs[buf] = {
      caminho = caminho, tamanhos = tamanhos, paginas = #tamanhos,
      pagina = math.min(antigo and antigo.pagina or 1, #tamanhos),
      zoom = antigo and antigo.zoom or 1, x = 0, y = antigo and antigo.y or 0,
    }
    escrever(buf, " carregando…")

    local function map(teclas, f)
      for _, tecla in ipairs(teclas) do vim.keymap.set("n", tecla, function()
        -- Sem PDF carregado (releitura falhou) ou sem página desenhada, não há o que mover
        if pdfs[buf] and pdfs[buf].passo then f() end
      end, { buffer = buf, nowait = true }) end
    end
    local function virar(sentido)
      local pdf = pdfs[buf]
      local pagina = math.max(1, math.min(pdf.pagina + sentido * vim.v.count1, pdf.paginas))
      if pagina ~= pdf.pagina then ir(buf, pagina) end
    end
    map({ "j", "<Down>", "<ScrollWheelDown>" }, function() rolar(buf, 1) end)
    map({ "k", "<Up>", "<ScrollWheelUp>" }, function() rolar(buf, -1) end)
    map({ "J", "<PageDown>" }, function() virar(1) end)
    map({ "K", "<PageUp>" }, function() virar(-1) end)
    map({ "gg" }, function() ir(buf, vim.v.count1) end)
    map({ "G" }, function() ir(buf, vim.v.count > 0 and vim.v.count or pdfs[buf].paginas) end)
    map({ "+" }, function() zoom(buf, 1.25) end)
    map({ "-" }, function() zoom(buf, 0.8) end)
    map({ "=" }, function() zoom(buf) end)
    map({ "h", "<Left>" }, function() pdfs[buf].x = pdfs[buf].x - pdfs[buf].passo desenhar(buf) end)
    map({ "l", "<Right>" }, function() pdfs[buf].x = pdfs[buf].x + pdfs[buf].passo desenhar(buf) end)
    vim.schedule(function() desenhar(buf) end)
  end,
})

-- Acompanha a janela: mudou de aba, dividiu, redimensionou ou fechou
vim.api.nvim_create_autocmd({ "BufWinEnter", "BufWinLeave", "WinEnter", "WinClosed", "WinResized", "VimResized", "TabEnter", "VimResume" }, {
  group = grupo,
  callback = function(args)
    if not next(pdfs) then return end
    vim.schedule(function()
      for buf, pdf in pairs(pdfs) do
        -- O terminal limpa a tela nestes casos, então redesenha mesmo sem mudança
        if args.event == "VimResized" or args.event == "VimResume" then pdf.chave = nil end
        for _, janela in ipairs(vim.fn.win_findbuf(buf)) do
          for opcao, valor in pairs({ number = false, relativenumber = false, cursorline = false, signcolumn = "no", list = false, fillchars = "eob: " }) do
            vim.api.nvim_set_option_value(opcao, valor, { scope = "local", win = janela })
          end
        end
        desenhar(buf)
      end
    end)
  end,
})
vim.api.nvim_create_autocmd("BufUnload", {
  group = grupo,
  callback = function(args)
    if pdfs[args.buf] then
      apagar(pdfs[args.buf])
      ultimos[pdfs[args.buf].caminho] = pdfs[args.buf]
      pdfs[args.buf] = nil
    end
  end,
})
