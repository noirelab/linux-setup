-- Navegador dentro do nvim: um Chromium sem janela, controlado por pipe (protocolo DevTools,
-- sem porta aberta), manda os quadros da página e o kitty os mostra.
-- :Navegar 3000 abre http://localhost:3000; os atalhos estão em docs/neovim.md do linux-setup.
vim.g.loaded_nvim_net_plugin = true -- o do nvim baixaria a página como texto

local tela = require("tela")
local uv = vim.uv
local paginas = {} -- buf -> { url, titulo, zoom, sessao, alvo, ids, vez, chave, larg, alt, fator }
local chrome -- { entrada, escala, espera, sessoes }
local criadas = 0

local function avisar(texto) vim.notify(texto, vim.log.levels.WARN) end

local function escrever(buf, texto)
  if not vim.api.nvim_buf_is_loaded(buf) then return end
  local antes = vim.bo[buf].modifiable
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(texto, "\n"))
  vim.bo[buf].modifiable = antes
  vim.bo[buf].modified = false
end

local function cabecalho(buf)
  local p = paginas[buf]
  if not p then return end
  local partes = { p.url }
  if p.titulo ~= "" and p.titulo ~= p.url then table.insert(partes, p.titulo) end
  if p.zoom ~= 1 then table.insert(partes, ("%d%%"):format(p.zoom * 100 + 0.5)) end
  if p.carregando then table.insert(partes, "carregando…") end
  escrever(buf, " " .. table.concat(partes, " · "):gsub("%c", " "))
end

-- Conversa com o Chromium --------------------------------------------------

local proximo = 0
local function mandar(metodo, parametros, sessao, resposta)
  if not chrome then return end
  proximo = proximo + 1
  chrome.espera[proximo] = resposta
  chrome.entrada:write(vim.json.encode({
    id = proximo, method = metodo, params = parametros or vim.empty_dict(), sessionId = sessao,
  }) .. "\0")
end

local function pedir(buf, metodo, parametros, resposta)
  local p = paginas[buf]
  if p and p.sessao then mandar(metodo, parametros, p.sessao, resposta) end
end

local function kitty(controle, dados)
  vim.api.nvim_ui_send("\27_G" .. controle .. ",q=2;" .. (dados or "") .. "\27\\")
end

local function apagar(p)
  for _, id in ipairs(p.ids) do kitty("a=d,d=I,i=" .. id) end
end

-- Põe o quadro novo por cima e só então apaga o antigo, para não piscar
local function mostrar(p, png)
  local arquivo = vim.fn.tempname() .. "-tty-graphics-protocol" -- o kitty lê e apaga (t=t)
  local fd = uv.fs_open(arquivo, "w", 384) -- 0600
  if not fd then return end
  uv.fs_write(fd, png)
  uv.fs_close(fd)
  p.vez = 3 - p.vez
  local l = p.lugar
  vim.api.nvim_ui_send(("\0277\27[%d;%dH"):format(l.row, l.col))
  kitty(("a=T,t=t,f=100,C=1,i=%d,c=%d,r=%d"):format(p.ids[p.vez], l.width, l.height), vim.base64.encode(arquivo))
  vim.api.nvim_ui_send("\0278")
  kitty("a=d,d=I,i=" .. p.ids[3 - p.vez])
end

local function ir(buf, url) pedir(buf, "Page.navigate", { url = url }) end

-- O título que vem no targetInfoChanged costuma estar atrasado; pergunta à página
local function ler_titulo(buf)
  local p = paginas[buf]
  cabecalho(buf)
  pedir(buf, "Runtime.evaluate", { expression = "document.title", returnByValue = true }, function(r)
    if paginas[buf] ~= p or not r.result then return end
    p.titulo = tostring(r.result.value or "")
    cabecalho(buf)
  end)
end

local eventos = {}

eventos["Page.screencastFrame"] = function(buf, d)
  local p = paginas[buf]
  if p.chave then mostrar(p, vim.base64.decode(d.data)) end
  -- Só depois de mostrar: é o que segura o ritmo do Chromium
  pedir(buf, "Page.screencastFrameAck", { sessionId = d.sessionId })
end
eventos["Page.frameStartedLoading"] = function(buf, d)
  if d.frameId == paginas[buf].alvo then paginas[buf].carregando = true cabecalho(buf) end
end
eventos["Page.frameStoppedLoading"] = function(buf, d)
  local p = paginas[buf]
  if d.frameId ~= p.alvo then return end
  p.carregando = false
  ler_titulo(buf)
end
-- ponytail: link de nova aba abre aqui mesmo; login por popup que conversa com a página não funciona
eventos["Page.windowOpen"] = function(buf, d)
  if d.userGesture and d.url:match("^https?://") then ir(buf, d.url) end
  vim.defer_fn(function()
    mandar("Target.getTargets", nil, nil, function(r)
      local nossos = {}
      for _, p in pairs(paginas) do
        if not p.alvo then return end -- outra aba ainda está nascendo
        nossos[p.alvo] = true
      end
      for _, t in ipairs(r.targetInfos or {}) do
        if t.type == "page" and not nossos[t.targetId] then mandar("Target.closeTarget", { targetId = t.targetId }) end
      end
    end)
  end, 300)
end
-- alert, confirm e prompt travam a página até alguém responder
eventos["Page.javascriptDialogOpening"] = function(buf, d)
  -- Página em segundo plano não pode capturar o que você digita em outro lugar
  if (d.type == "confirm" or d.type == "prompt") and vim.api.nvim_get_current_buf() ~= buf then
    return pedir(buf, "Page.handleJavaScriptDialog", { accept = false })
  end
  local aceito, texto = true, nil
  if d.type == "alert" then
    avisar("A página diz: " .. d.message)
  elseif d.type == "confirm" then
    -- A pergunta vai no cabeçalho: a imagem cobriria a mensagem do confirm()
    escrever(buf, " A página pergunta: " .. d.message:gsub("%c", " "))
    vim.cmd.redraw()
    aceito = vim.fn.confirm("", "&Ok\n&Cancelar", 2) == 1
    cabecalho(buf)
  elseif d.type == "prompt" then
    texto = vim.fn.input({ prompt = d.message .. " ", default = d.defaultPrompt or "", cancelreturn = vim.NIL })
    aceito = texto ~= vim.NIL
  end
  pedir(buf, "Page.handleJavaScriptDialog", { accept = aceito, promptText = aceito and texto or nil })
end

local function receber(m)
  if not chrome then return end
  if m.id then
    local resposta = chrome.espera[m.id]
    chrome.espera[m.id] = nil
    if resposta then resposta(m.result or {}, m.error) end
  elseif m.method == "Target.targetInfoChanged" then
    local t = m.params.targetInfo
    for buf, p in pairs(paginas) do
      if p.alvo == t.targetId and t.url ~= "about:blank" then
        p.url = t.url
        ler_titulo(buf)
      end
    end
  else
    local buf = chrome.sessoes[m.sessionId]
    if paginas[buf] and eventos[m.method] then eventos[m.method](buf, m.params) end
  end
end

-- Perfil próprio, que guarda logins; com outro nvim já usando, um temporário
local function perfil()
  local pasta = vim.fn.stdpath("state") .. "/navegador"
  local trava = uv.fs_readlink(pasta .. "/SingletonLock")
  local pid = trava and trava:match("%-(%d+)$")
  if pid and uv.fs_stat("/proc/" .. pid) then pasta = vim.fn.tempname() end
  vim.fn.mkdir(pasta, "p", "0700")
  return pasta
end

local function escala_do_monitor()
  if vim.fn.executable("hyprctl") == 0 then return 1 end
  local ok, monitores = pcall(vim.json.decode, vim.system({ "hyprctl", "-j", "monitors" }):wait(1000).stdout)
  for _, m in ipairs(ok and monitores or {}) do
    if m.focused then return m.scale end
  end
  return 1
end

local function ligar()
  if chrome then return true end
  local programa
  for _, nome in ipairs({ "chromium", "google-chrome-stable", "google-chrome", "brave" }) do
    if vim.fn.executable(nome) == 1 then programa = nome break end
  end
  if not programa then return false end
  local entrada, saida = uv.new_pipe(), uv.new_pipe()
  local nulo = uv.fs_open("/dev/null", "r+", 0)
  local este = { entrada = entrada, escala = escala_do_monitor(), espera = {}, sessoes = {} }
  local processo
  processo = uv.spawn(programa, {
    args = {
      "--headless=new", "--remote-debugging-pipe", "--user-data-dir=" .. perfil(), "--no-first-run",
      "--no-default-browser-check", "--hide-scrollbars", "--force-device-scale-factor=" .. este.escala, "about:blank",
    },
    stdio = { nulo, nulo, nulo, entrada, saida }, -- o protocolo usa os descritores 3 e 4
  }, vim.schedule_wrap(function()
    processo:close()
    entrada:close()
    saida:close()
    if chrome == este then chrome = nil end
    if vim.v.exiting ~= vim.NIL then return end
    for buf, p in pairs(paginas) do
      apagar(p)
      p.sessao, p.alvo, p.chave, p.abrindo = nil, nil, nil, nil
      escrever(buf, " " .. p.url .. " · o Chromium fechou; r abre de novo")
    end
  end))
  uv.fs_close(nulo)
  if not processo then
    entrada:close()
    saida:close()
    return false
  end
  chrome = este
  local partes = {} -- mensagens terminam em \0 e chegam em pedaços
  saida:read_start(function(_, dados)
    while dados do
      local fim = dados:find("\0", 1, true)
      if not fim then
        table.insert(partes, dados)
        return
      end
      table.insert(partes, dados:sub(1, fim - 1))
      local ok, m = pcall(vim.json.decode, table.concat(partes), { luanil = { object = true } })
      partes, dados = {}, dados:sub(fim + 1)
      if ok then vim.schedule(function() receber(m) end) end
    end
  end)
  mandar("Target.setDiscoverTargets", { discover = true })
  mandar("Browser.setDownloadBehavior", { behavior = "deny" }) -- senão a página grava em ~/Downloads sozinha
  return true
end

-- Janela -> página ----------------------------------------------------------

-- Acerta a página ao tamanho da janela; escondida, para de transmitir
local function ajustar(buf)
  local p = paginas[buf]
  if not p or not p.sessao then return end
  local janela = tela.janela(buf)
  local lc, ac = tela.celula()
  local info = janela and vim.fn.getwininfo(janela)[1]
  if not info or not lc or info.width < 2 or info.height < 3 then
    if p.chave then
      p.chave = nil
      pedir(buf, "Page.stopScreencast")
      apagar(p)
    end
    if janela and not lc then escrever(buf, "Este terminal não informa o tamanho em pixels; abra no kitty.") end
    return
  end
  local lugar = { row = info.winrow + info.winbar + 1, col = info.wincol, width = info.width, height = info.height - 1 }
  local chave = vim.inspect({ lugar, lc, ac, p.zoom })
  if chave == p.chave then return end
  p.chave, p.lugar, p.lc, p.ac = chave, lugar, lc, ac
  -- ponytail: o zoom muda a largura da página, não a densidade; acima de 100% a letra amacia um pouco
  p.fator = chrome.escala * p.zoom
  p.larg, p.alt = math.floor(lugar.width * lc / p.fator), math.floor(lugar.height * ac / p.fator)
  pedir(buf, "Page.stopScreencast")
  pedir(buf, "Emulation.setDeviceMetricsOverride", { width = p.larg, height = p.alt, deviceScaleFactor = 0, mobile = false })
  pedir(buf, "Page.startScreencast", { format = "png" })
end

local function abrir(buf)
  local p = paginas[buf]
  if p.abrindo then return end -- r repetido criaria duas páginas para o mesmo buffer
  if not ligar() then return escrever(buf, "Não consegui abrir o Chromium. Ele está instalado?") end
  p.carregando, p.abrindo = true, true
  cabecalho(buf)
  mandar("Target.createTarget", { url = "about:blank" }, nil, function(r)
    if paginas[buf] ~= p then return r.targetId and mandar("Target.closeTarget", { targetId = r.targetId }) end
    p.alvo = r.targetId
    mandar("Target.attachToTarget", { targetId = r.targetId, flatten = true }, nil, function(s)
      p.abrindo = false
      if paginas[buf] ~= p or not s.sessionId then return end
      p.sessao = s.sessionId
      chrome.sessoes[p.sessao] = buf
      pedir(buf, "Page.enable")
      pedir(buf, "Emulation.setFocusEmulationEnabled", { enabled = true })
      ajustar(buf)
      ir(buf, p.url)
    end)
  end)
end

-- Teclado e mouse -------------------------------------------------------------

local function rolar(buf, dx, dy, x, y)
  local p = paginas[buf]
  if not p.larg then return end
  pedir(buf, "Input.dispatchMouseEvent", {
    type = "mouseWheel", x = x or p.larg / 2, y = y or p.alt / 2, deltaX = dx, deltaY = dy,
  })
end

local function tecla(buf, dados)
  pedir(buf, "Input.dispatchKeyEvent", vim.tbl_extend("force", { type = dados.text and "keyDown" or "rawKeyDown" }, dados))
  pedir(buf, "Input.dispatchKeyEvent", { type = "keyUp", key = dados.key, code = dados.code, windowsVirtualKeyCode = dados.windowsVirtualKeyCode })
end

local function digitar(buf)
  vim.bo[buf].modifiable = true
  vim.cmd("startinsert")
end

local function historico(buf, passo)
  pedir(buf, "Page.getNavigationHistory", nil, function(r)
    local item = r.entries and r.entries[r.currentIndex + 1 + passo]
    if item and item.url ~= "about:blank" then pedir(buf, "Page.navigateToHistoryEntry", { entryId = item.id }) end
  end)
end

local function copiar_selecao(buf)
  pedir(buf, "Runtime.evaluate", { expression = "getSelection().toString()", returnByValue = true }, function(r)
    local texto = r.result and r.result.value
    if texto and texto ~= "" then
      vim.fn.setreg("+", texto)
      vim.notify("Seleção copiada")
    end
  end)
end

local editavel = [[(() => { let e = document.activeElement;
  while (e && e.shadowRoot && e.shadowRoot.activeElement) e = e.shadowRoot.activeElement;
  return !!e && (e.isContentEditable || e.tagName === "TEXTAREA" || e.tagName === "SELECT" ||
    (e.tagName === "INPUT" && !/^(button|submit|reset|checkbox|radio|file|image|range|color)$/.test(e.type))) })()]]

local function mapear(buf)
  local p = paginas[buf]
  local function map(modos, teclas, f, opcoes)
    for _, t in ipairs(teclas) do
      vim.keymap.set(modos, t, f, vim.tbl_extend("force", { buffer = buf, nowait = true }, opcoes or {}))
    end
  end

  -- Mouse: fora da página (outra janela, abas), a tecla segue o caminho normal
  local function mouse(teclas, f)
    for _, t in ipairs(teclas) do
      map({ "n", "i" }, { t }, function()
        local m = vim.fn.getmousepos()
        local linha = m.screenrow - (p.lugar and p.lugar.row or 0)
        if not p.sessao or not p.chave or m.winid ~= vim.api.nvim_get_current_win() or linha < 0 or linha >= p.lugar.height then return t end
        f((m.screencol - p.lugar.col + 0.5) * p.lc / p.fator, (linha + 0.5) * p.ac / p.fator)
        return "<Ignore>"
      end, { expr = true, replace_keycodes = true })
    end
  end
  local function botao(tipo, vezes)
    return function(x, y)
      pedir(buf, "Input.dispatchMouseEvent", {
        type = tipo, x = x, y = y, button = "left", buttons = tipo == "mouseReleased" and 0 or 1, clickCount = vezes,
      })
    end
  end
  local function soltar(vezes)
    return function(x, y)
      botao("mouseReleased", vezes)(x, y)
      -- Clicou num campo: já entra digitando; clicou fora: volta ao Normal
      pedir(buf, "Runtime.evaluate", { expression = editavel, returnByValue = true }, function(r)
        if vim.api.nvim_get_current_buf() ~= buf then return end
        if r.result and r.result.value then digitar(buf) else vim.cmd("stopinsert") end
      end)
    end
  end
  mouse({ "<LeftMouse>" }, function(x, y)
    pedir(buf, "Input.dispatchMouseEvent", { type = "mouseMoved", x = x, y = y })
    botao("mousePressed", 1)(x, y)
  end)
  mouse({ "<2-LeftMouse>" }, botao("mousePressed", 2))
  mouse({ "<3-LeftMouse>" }, botao("mousePressed", 3))
  mouse({ "<LeftDrag>", "<2-LeftDrag>", "<3-LeftDrag>" }, botao("mouseMoved", 0))
  mouse({ "<LeftRelease>" }, soltar(1))
  mouse({ "<2-LeftRelease>" }, soltar(2))
  mouse({ "<3-LeftRelease>" }, soltar(3))
  mouse({ "<ScrollWheelDown>" }, function(x, y) rolar(buf, 0, 100, x, y) end)
  mouse({ "<ScrollWheelUp>" }, function(x, y) rolar(buf, 0, -100, x, y) end)
  mouse({ "<ScrollWheelRight>" }, function(x, y) rolar(buf, 100, 0, x, y) end)
  mouse({ "<ScrollWheelLeft>" }, function(x, y) rolar(buf, -100, 0, x, y) end)

  -- Modo Normal
  local function passo(dx, dy) return function() rolar(buf, dx * vim.v.count1, dy * vim.v.count1) end end
  local function meia(sentido) return function() rolar(buf, 0, sentido * (p.alt or 0) / 2) end end
  map("n", { "j", "<Down>" }, passo(0, 100))
  map("n", { "k", "<Up>" }, passo(0, -100))
  map("n", { "h", "<Left>" }, passo(-100, 0))
  map("n", { "l", "<Right>" }, passo(100, 0))
  map("n", { "<C-d>", "<PageDown>" }, meia(1))
  map("n", { "<C-u>", "<PageUp>" }, meia(-1))
  map("n", { "gg" }, function() rolar(buf, 0, -1e6) end)
  map("n", { "G" }, function() rolar(buf, 0, 1e6) end)
  map("n", { "<BS>", "<C-o>" }, function() historico(buf, -1) end)
  map("n", { "<C-i>" }, function() historico(buf, 1) end)
  map("n", { "r" }, function()
    if p.sessao then pedir(buf, "Page.reload") else abrir(buf) end
  end)
  map("n", { "o" }, function()
    vim.ui.input({ prompt = "Endereço: ", default = p.url }, function(texto)
      if texto and texto ~= "" then ir(buf, tela.endereco(texto)) end
    end)
  end)
  map("n", { "gx" }, function()
    if p.url:match("^https?://") or p.url:match("^file://") then vim.ui.open(p.url) end
  end)
  map("n", { "y" }, function() copiar_selecao(buf) end)
  local function zoom(fator)
    return function()
      p.zoom = fator and math.max(0.25, math.min(p.zoom * fator, 4)) or 1
      cabecalho(buf)
      ajustar(buf)
    end
  end
  map("n", { "+" }, zoom(1.25))
  map("n", { "-" }, zoom(0.8))
  map("n", { "=" }, zoom())
  map("n", { "i", "a" }, function() digitar(buf) end)

  -- Digitando: tudo vai para a página, e Esc volta ao Normal
  local especiais = {
    ["<CR>"] = { "Enter", 13, "\r" }, ["<Tab>"] = { "Tab", 9 }, ["<BS>"] = { "Backspace", 8 }, ["<Del>"] = { "Delete", 46 },
    ["<Left>"] = { "ArrowLeft", 37 }, ["<Up>"] = { "ArrowUp", 38 }, ["<Right>"] = { "ArrowRight", 39 }, ["<Down>"] = { "ArrowDown", 40 },
    ["<Home>"] = { "Home", 36 }, ["<End>"] = { "End", 35 }, ["<PageUp>"] = { "PageUp", 33 }, ["<PageDown>"] = { "PageDown", 34 },
  }
  for t, e in pairs(especiais) do
    local dados = { key = e[1], code = e[1], windowsVirtualKeyCode = e[2], text = e[3] }
    map("i", { t }, function() tecla(buf, dados) end)
    map("i", { t:gsub("<", "<S-", 1) .. "" }, function() tecla(buf, vim.tbl_extend("force", dados, { modifiers = 8 })) end)
  end
  map("i", { "<C-o>" }, function() historico(buf, -1) end)
  -- Os atalhos de aba e árvore do init.lua valem também durante a digitação
  local globais = { "<A-h>", "<A-l>", "<C-e>" }
  for n = 1, 9 do table.insert(globais, "<A-" .. n .. ">") end
  for _, t in ipairs(globais) do map("i", { t }, "<Esc>" .. t, { remap = true }) end
  map("i", { "<C-a>" }, function() tecla(buf, { key = "a", code = "KeyA", modifiers = 2, commands = { "selectAll" } }) end)
  map("i", { "<C-BS>", "<C-w>" }, function() tecla(buf, { key = "Backspace", code = "Backspace", modifiers = 2, commands = { "deleteWordBackward" } }) end)
  map("i", { "<C-c>" }, function() copiar_selecao(buf) end)
  map("i", { "<C-v>" }, function() pedir(buf, "Input.insertText", { text = vim.fn.getreg("+") }) end)
end

-- Ctrl+Shift+V do kitty também cola na página
local colar = vim.paste
vim.paste = function(linhas, fase)
  local buf = vim.api.nvim_get_current_buf()
  -- Na linha de comando (o, :Navegar) a colagem é do nvim
  if not paginas[buf] or not vim.fn.mode():match("^[ni]") then return colar(linhas, fase) end
  pedir(buf, "Input.insertText", { text = table.concat(linhas, "\n") })
  return true
end

-- Ligação com o nvim ------------------------------------------------------------

local grupo = vim.api.nvim_create_augroup("navegador", {})
vim.api.nvim_create_autocmd("BufReadCmd", {
  group = grupo,
  pattern = { "http://*", "https://*", "file://*" },
  callback = function(args)
    local buf = args.buf
    criadas = criadas + 1
    local id = 0x40000000 + criadas * 2
    paginas[buf] = { url = args.match, titulo = "", zoom = 1, ids = { id, id + 1 }, vez = 1 }
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false
    vim.api.nvim_clear_autocmds({ group = grupo, buffer = buf })
    vim.api.nvim_create_autocmd({ "BufWriteCmd", "FileWriteCmd" }, {
      group = grupo, buffer = buf, callback = function() avisar("Página não se salva por aqui") end,
    })
    vim.api.nvim_create_autocmd("InsertCharPre", {
      group = grupo, buffer = buf,
      callback = function()
        tecla(buf, { key = vim.v.char, text = vim.v.char })
        vim.v.char = ""
      end,
    })
    vim.api.nvim_create_autocmd("InsertLeave", {
      group = grupo, buffer = buf, callback = function() vim.bo[buf].modifiable = false end,
    })
    mapear(buf)
    abrir(buf)
  end,
})

vim.api.nvim_create_autocmd({ "UIEnter", "BufWinEnter", "BufWinLeave", "WinEnter", "WinClosed", "WinResized", "VimResized", "TabEnter", "VimResume" }, {
  group = grupo,
  callback = function(args)
    if not next(paginas) then return end
    vim.schedule(function()
      for buf, p in pairs(paginas) do
        -- O terminal limpa a tela nestes casos, então transmite de novo mesmo sem mudança
        if (args.event == "VimResized" or args.event == "VimResume") and p.chave then p.chave = "" end
        tela.limpar(buf)
        ajustar(buf)
      end
    end)
  end,
})
vim.api.nvim_create_autocmd("BufUnload", {
  group = grupo,
  callback = function(args)
    local p = paginas[args.buf]
    if not p then return end
    paginas[args.buf] = nil
    apagar(p)
    if p.alvo then mandar("Target.closeTarget", { targetId = p.alvo }) end
  end,
})
vim.api.nvim_create_autocmd("VimLeavePre", {
  group = grupo,
  callback = function()
    for _, p in pairs(paginas) do apagar(p) end
    mandar("Browser.close") -- fecha limpo, gravando os cookies
  end,
})

-- Tab completa com os servidores que você tem rodando
local function servidores()
  local lista = {}
  for linha in (vim.system({ "ss", "-Hltnp" }, { text = true }):wait(1000).stdout or ""):gmatch("[^\n]+") do
    local porta = linha:match(":(%d+)%s+%S+%s+users:") -- só processos seus
    if porta then lista["localhost:" .. porta] = true end
  end
  return vim.fn.sort(vim.tbl_keys(lista))
end

-- Chamada pelo claude-abre.py: mostra página, imagem, PDF ou arquivo ao lado, sem tirar o cursor do lugar
function _G.ClaudeAbre(alvo)
  local arquivo = vim.fn.filereadable(alvo) == 1 and not alvo:lower():match("%.html?$")
  local buf = vim.fn.bufadd(arquivo and alvo or (tela.endereco(alvo):gsub("^(https?://[^/]+)/$", "%1")))
  vim.bo[buf].buflisted = true
  if vim.fn.bufwinid(buf) == -1 then
    local janela = JanelaDeCodigo()
    -- Não troca o arquivo debaixo de você enquanto está digitando nele
    if janela == vim.api.nvim_get_current_win() and vim.fn.mode():match("^[iR]") then
      vim.api.nvim_open_win(buf, false, { split = "right" })
    else
      vim.api.nvim_win_set_buf(janela, buf)
    end
  end
  return 1
end

vim.api.nvim_create_user_command("Navegar", function(args)
  local alvo = args.args == "%" and vim.fn.expand("%:p") or args.args
  local url = tela.endereco(alvo):gsub("^(https?://[^/]+)/$", "%1") -- sem a barra, a aba mostra o host
  local buf = vim.fn.bufadd(url)
  vim.bo[buf].buflisted = true
  IrParaAba(buf)
end, {
  nargs = 1,
  complete = function(inicio)
    return vim.list_extend(
      vim.tbl_filter(function(s) return vim.startswith(s, inicio) end, servidores()),
      inicio ~= "" and vim.fn.getcompletion(inicio, "file") or {}
    )
  end,
})
vim.keymap.set("n", "<leader>b", ":Navegar ", { desc = "Navegador" })
