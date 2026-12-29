-- Leader = barra de espaço (precisa vir antes dos plugins)
vim.g.mapleader = " "
-- nvim-tree substitui o explorador padrão
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

-- Aparência
vim.o.termguicolors = true
vim.o.number = true
vim.o.relativenumber = true
vim.o.cursorline = true
vim.o.signcolumn = "yes"
vim.o.laststatus = 0 -- a barra fica no topo, junto das abas
vim.o.ruler = false
vim.o.showmode = false
vim.o.splitright = true
vim.o.splitbelow = true

-- Indentação de 4 espaços (padrão em Java) com guias verticais
vim.o.expandtab = true
vim.o.shiftwidth = 4
vim.o.tabstop = 4
vim.o.list = true
vim.opt.listchars = { leadmultispace = "│   ", tab = "  ", trail = "·" }

-- Plugins (gerenciador embutido; atualizar com :lua vim.pack.update())
vim.pack.add({
  "https://github.com/rebelot/kanagawa.nvim",
  "https://github.com/nvim-tree/nvim-web-devicons",
  "https://github.com/nvim-tree/nvim-tree.lua",
  "https://github.com/akinsho/bufferline.nvim",
  "https://github.com/coder/claudecode.nvim",
  "https://github.com/HiPhish/rainbow-delimiters.nvim",
  "https://github.com/nvim-treesitter/nvim-treesitter",
}, { confirm = false })

-- Tema: base Kanagawa Dragon com as cores do kitty (arquivo gerado pelo noctalia).
-- Sem o arquivo, ficam as cores originais do Kanagawa.
local kitty = {}
local arquivo_kitty = vim.fn.expand("~/.config/kitty/themes/noctalia.conf")
if vim.fn.filereadable(arquivo_kitty) == 1 then
  for _, linha in ipairs(vim.fn.readfile(arquivo_kitty)) do
    local nome, cor = linha:match("^(%S+)%s+(#%x+)")
    if nome then kitty[nome] = cor end
  end
end
-- O terminal embutido usa as mesmas 16 cores do kitty (o Claude Code depende delas)
for n = 0, 15 do
  vim.g["terminal_color_" .. n] = kitty["color" .. n]
end

local transparente = true
local opcoes_tema = {
  theme = "dragon",
  transparent = true,
  terminalColors = false,
  colors = {
    palette = {
      dragonBlack0 = "#0a0a0b",
      dragonBlack1 = "#0e0e10",
      dragonBlack2 = "#141416",
      dragonBlack3 = "#101012",
      dragonBlack4 = "#1e1e21",
      dragonBlack5 = "#2a2a2e",
      dragonBlack6 = "#52525a",
      waveBlue1 = "#2a2a2e",
      waveBlue2 = "#3f3f46",
      sumiInk6 = "#52525a",
      oldWhite = kitty.color7,
      fujiWhite = kitty.foreground,
      dragonWhite = kitty.foreground,
      dragonGray = kitty.color7,
      dragonGray2 = "#a1a1aa",
      dragonGray3 = "#a1a1aa",
      dragonAsh = "#8b8b94",
      dragonRed = kitty.color1,
      dragonOrange = kitty.color3,
      dragonOrange2 = kitty.color3,
      dragonYellow = kitty.color11,
      dragonGreen = kitty.color2,
      dragonGreen2 = kitty.color2,
      dragonAqua = kitty.color11,
      dragonTeal = kitty.color14,
      dragonBlue2 = kitty.color6,
      dragonViolet = kitty.color5,
      dragonPink = kitty.color3,
    },
    theme = { all = { ui = { bg_gutter = "none" } } },
  },
}
local function aplicar_tema()
  opcoes_tema.transparent = transparente
  opcoes_tema.overrides = function()
    local cores = {
      Whitespace = { fg = "#2a2a2e" },
      Comment = { fg = "#8b8b94", italic = true },
      LineNr = { fg = "#6b6b74" },
      CursorLineNr = { fg = kitty.color4, bold = true },
      WinSeparator = { fg = "#2a2a2e" },
      NvimTreeWinSeparator = { fg = "#2a2a2e" },
      Directory = { fg = kitty.foreground },
      NvimTreeFolderName = { fg = kitty.foreground },
      NvimTreeOpenedFolderName = { fg = kitty.foreground, bold = true },
      NvimTreeFolderIcon = { fg = "#a1a1aa" },
      NvimTreeRootFolder = { fg = kitty.color4, bold = true },
    }
    if transparente then
      cores.NvimTreeNormal = { bg = "none" }
      cores.NvimTreeNormalNC = { bg = "none" }
    end
    return cores
  end
  require("kanagawa").setup(opcoes_tema)
  vim.cmd.colorscheme("kanagawa-dragon")
end
aplicar_tema()

-- Onde a árvore abre arquivos: na última janela de código, senão em outra; só com
-- o Claude na tela, divide ao lado dele em vez de tomar a janela
local function janela_de_codigo()
  local janelas = vim.api.nvim_tabpage_list_wins(0)
  table.insert(janelas, 1, vim.fn.win_getid(vim.fn.winnr("#")))
  for _, janela in ipairs(janelas) do
    if janela ~= 0 and vim.api.nvim_win_get_config(janela).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(janela)].buftype == "" then
      return janela
    end
  end
  local vazio = vim.api.nvim_create_buf(false, true)
  vim.bo[vazio].bufhidden = "wipe"
  return vim.api.nvim_open_win(vazio, false, { split = vim.bo.buftype == "terminal" and "left" or "right" })
end

-- Vai para uma aba: foca a janela que já mostra o arquivo ou abre na de código.
-- O Claude nunca ocupa a janela de código; escondido, volta para o painel dele.
local function ir_para_aba(buf)
  local janela = vim.fn.bufwinid(buf)
  if janela == -1 and vim.bo[buf].filetype == "claudecode" then
    vim.cmd("ClaudeCodeFocus")
    return
  end
  if janela == -1 then
    local atual = vim.api.nvim_get_current_win()
    local no_codigo = vim.bo.buftype == "" and vim.api.nvim_win_get_config(atual).relative == ""
    janela = no_codigo and atual or janela_de_codigo()
    vim.api.nvim_win_set_buf(janela, buf)
  end
  vim.api.nvim_set_current_win(janela)
  if vim.bo[buf].buftype == "terminal" then vim.cmd("startinsert") end
end

-- Usadas pelo plugin/navegador.lua
_G.IrParaAba = ir_para_aba
_G.JanelaDeCodigo = janela_de_codigo

local function abas()
  return vim.tbl_map(function(aba) return aba.id end, require("bufferline").get_elements().elements)
end

local function andar_abas(passo)
  local lista = abas()
  if #lista == 0 then return end
  local atual = vim.fn.index(lista, vim.api.nvim_get_current_buf()) -- -1 fora das abas (árvore)
  if atual == -1 and passo < 0 then atual = 0 end
  ir_para_aba(lista[(atual + passo) % #lista + 1])
end

-- Fecha a aba perguntando se há algo não salvo; a do Claude não fecha
local function fechar_aba(buf)
  if vim.bo[buf].buftype ~= "terminal" then
    vim.cmd("confirm bdelete " .. buf)
  end
end

-- Branch da pasta atual, para a barra do topo
local branch = ""
vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged", "FocusGained", "BufEnter" }, {
  callback = function()
    local pasta = vim.fn.getcwd()
    if vim.fn.isdirectory(pasta) == 0 then -- pasta apagada com o nvim aberto (ex.: worktree)
      branch = ""
      return
    end
    vim.system({ "git", "branch", "--show-current" }, { text = true, cwd = pasta }, vim.schedule_wrap(function(r)
      branch = r.code == 0 and vim.trim(r.stdout) or ""
      vim.cmd.redrawtabline()
    end))
  end,
})
vim.api.nvim_create_autocmd("ModeChanged", { callback = function() vim.cmd.redrawtabline() end })

-- Árvore de arquivos à esquerda
require("nvim-tree").setup({
  view = { width = 24 },
  update_focused_file = { enable = true },
  actions = { open_file = { window_picker = { picker = janela_de_codigo } } },
  on_attach = function(buf)
    require("nvim-tree.api").map.on_attach.default(buf)
    -- Por padrão a árvore usa Ctrl+e para outra coisa; aqui ele a fecha
    vim.keymap.del("n", "<C-e>", { buffer = buf })
  end,
})

-- Barra única no topo: modo, abas (arquivos e Claude), branch e pasta
require("bufferline").setup({
  options = {
    offsets = { { filetype = "NvimTree", text = "Arquivos", text_align = "center" } },
    show_close_icon = false,
    separator_style = "thin",
    left_mouse_command = ir_para_aba,
    close_command = fechar_aba,
    right_mouse_command = false,
    -- Buffer vazio sem nome não vira aba
    custom_filter = function(buf)
      return vim.api.nvim_buf_get_name(buf) ~= ""
    end,
    custom_areas = {
      left = function()
        local modo = vim.api.nvim_get_mode().mode:sub(1, 1):upper()
        return { { text = " " .. modo .. " ", fg = "#0a0a0b", bg = kitty.color4 or "#8ba4b0", bold = true } }
      end,
      right = function()
        -- Em janela estreita, o espaço é das abas
        if vim.o.columns < 90 and #abas() > 1 then return {} end
        return {
          { text = branch ~= "" and " " .. branch:gsub("%%", "%%%%") .. " " or "", fg = kitty.color3 },
          { text = " " .. vim.fn.fnamemodify(vim.fn.getcwd(), ":~"):gsub("%%", "%%%%") .. " ", fg = "#a1a1aa" },
        }
      end,
    },
  },
  highlights = {
    fill = { bg = "NONE" },
    background = { bg = "NONE" },
    close_button = { bg = "NONE" },
    modified = { bg = "NONE" },
    separator = { fg = "#2a2a2e", bg = "NONE" },
    buffer_selected = { bg = "#1e1e21", bold = true, italic = false },
    close_button_selected = { bg = "#1e1e21" },
    modified_selected = { bg = "#1e1e21" },
    indicator_selected = { fg = kitty.color4, bg = "#1e1e21" },
  },
})

-- Nome do arquivo no topo de cada divisão
vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "TermOpen" }, {
  callback = function()
    if vim.api.nvim_win_get_config(0).relative == "" then
      vim.wo.winbar = vim.bo.buftype == "" and vim.fn.expand("%") ~= "" and " %t %m" or ""
    end
  end,
})

-- Claude Code em um painel à direita (terminal embutido, sem dependências)
require("claudecode").setup({
  terminal = { provider = "native", split_side = "right", split_width_percentage = 0.35, show_native_term_exit_tip = false },
})

vim.api.nvim_create_autocmd("FileType", {
  pattern = "claudecode",
  callback = function(args)
    -- Claude encerrado e sozinho na tela: sai do nvim (com algo não salvo, o :quit recusa)
    vim.api.nvim_create_autocmd("TermClose", {
      buffer = args.buf,
      callback = vim.schedule_wrap(function()
        if vim.v.exiting == vim.NIL and vim.fn.winnr("$") == 1 and vim.api.nvim_get_current_buf() == args.buf then
          pcall(vim.cmd.quit)
        end
      end),
    })
  end,
})

-- Atalhos
local map = vim.keymap.set
map("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Árvore" })
map({ "n", "t" }, "<C-e>", function()
  vim.cmd("NvimTreeToggle")
  -- Fechou a árvore e caiu no Claude: já volta digitando
  if vim.bo.buftype == "terminal" then vim.cmd("startinsert") end
end, { desc = "Árvore" })
map("n", "<S-h>", function() andar_abas(-1) end, { desc = "Aba anterior" })
map("n", "<S-l>", function() andar_abas(1) end, { desc = "Próxima aba" })
-- Com Alt funciona também de dentro do Claude
map({ "n", "t" }, "<A-h>", function() andar_abas(-1) end, { desc = "Aba anterior" })
map({ "n", "t" }, "<A-l>", function() andar_abas(1) end, { desc = "Próxima aba" })
for n = 1, 9 do
  map({ "n", "t" }, "<A-" .. n .. ">", function()
    local buf = abas()[n]
    if buf then ir_para_aba(buf) end
  end, { desc = "Ir para a aba " .. n })
end
map("n", "<leader>x", function() fechar_aba(vim.api.nvim_get_current_buf()) end, { desc = "Fechar aba" })
map("n", "<leader>v", "<cmd>vsplit<cr>", { desc = "Dividir a tela" })
map("n", "<leader>c", "<cmd>ClaudeCode<cr>", { desc = "Abrir ou fechar o Claude" })
map("v", "<leader>s", "<cmd>ClaudeCodeSend<cr>", { desc = "Enviar seleção ao Claude" })
map("n", "<leader>y", "<cmd>ClaudeCodeDiffAccept<cr>", { desc = "Aceitar alteração" })
map("n", "<leader>n", "<cmd>ClaudeCodeDiffDeny<cr>", { desc = "Recusar alteração" })
for _, tecla in ipairs({ "h", "j", "k", "l" }) do
  map("n", "<C-" .. tecla .. ">", "<C-w>" .. tecla, { desc = "Mudar de painel" })
end
-- Dentro do terminal do Claude, Ctrl+h volta para o código
map("t", "<C-h>", [[<C-\><C-n><C-w>h]], { desc = "Voltar ao código" })

map("n", "<leader>t", function()
  transparente = not transparente
  aplicar_tema()
end, { desc = "Fundo sólido ou transparente" })

-- Cores de sintaxe via Tree-sitter. O parser de Java precisa do tree-sitter-cli.
if vim.fn.executable("tree-sitter") == 1 then
  require("nvim-treesitter").install({ "java" })
end
vim.api.nvim_create_autocmd("FileType", {
  callback = function(args)
    pcall(vim.treesitter.start, args.buf)
  end,
})

-- Ctrl+Backspace apaga a palavra anterior ao digitar (igual ao Ctrl+w)
vim.keymap.set({ "i", "c" }, "<C-BS>", "<C-w>", { desc = "Apagar palavra" })

-- Ctrl+q sai do modo terminal (o padrão, Ctrl+\ Ctrl+n, é ruim neste teclado)
vim.keymap.set("t", "<C-q>", [[<C-\><C-n>]], { desc = "Voltar ao modo Normal" })

-- Recarregar sozinho o que mudar no disco (ex.: arquivos alterados pelo Claude)
vim.o.autoread = true
vim.uv.new_timer():start(1000, 1000, vim.schedule_wrap(function()
  if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
    vim.cmd("silent! checktime")
  end
end))

-- Usada pelo ClaudeMarca (e pelo hook claude-segue.py, desligado): mostra no painel de código o arquivo editado,
-- sem tirar o cursor de onde você está
function _G.ClaudeSegue(caminho, trecho)
  local atual = vim.api.nvim_get_current_win()
  local alvo
  for _, janela in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(janela)
    if vim.bo[buf].buftype == "" and vim.api.nvim_win_get_config(janela).relative == "" then
      alvo = janela
      break
    end
  end
  -- Não troca o arquivo debaixo de você enquanto está digitando nele
  if alvo == atual and vim.fn.mode():match("^[iR]") then
    return 0
  end
  local buf = vim.fn.bufadd(caminho)
  if not pcall(vim.fn.bufload, buf) then
    return 0
  end
  vim.bo[buf].buflisted = true
  vim.cmd("silent! checktime " .. buf)
  if alvo then
    vim.api.nvim_win_set_buf(alvo, buf)
  else
    alvo = vim.api.nvim_open_win(buf, false, { split = "left" })
  end
  if trecho ~= "" then
    for numero, linha in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
      if linha:find(trecho, 1, true) then
        vim.api.nvim_win_set_cursor(alvo, { numero, 0 })
        vim.api.nvim_win_call(alvo, function() vim.cmd("normal! zz") end)
        break
      end
    end
  end
  return 1
end

-- Selecionar com o mouse copia para a área de transferência ao soltar o botão
vim.o.mouse = "a"
for _, soltar in ipairs({ "<LeftRelease>", "<2-LeftRelease>", "<3-LeftRelease>" }) do
  vim.keymap.set("x", soltar, '"+y', { desc = "Copiar seleção do mouse" })
end

-- Grifos e balões de explicação do Claude (usado pelo claude-marca.py)
local marcas = vim.api.nvim_create_namespace("claude_marcas")

local function cores_marcas()
  vim.api.nvim_set_hl(0, "ClaudeGrifo", { bg = "#453a1c" })
  vim.api.nvim_set_hl(0, "ClaudeBalao", { fg = "#ecd08a" })
  vim.api.nvim_set_hl(0, "ClaudeTexto", { fg = "#ffffff" })
end
cores_marcas()
vim.api.nvim_create_autocmd("ColorScheme", { callback = cores_marcas })

local function quebrar(texto, largura)
  local linhas = {}
  for paragrafo in (texto .. "\n"):gmatch("(.-)\n") do
    local linha = ""
    for palavra in paragrafo:gmatch("%S+") do
      if linha ~= "" and vim.fn.strdisplaywidth(linha .. " " .. palavra) > largura then
        table.insert(linhas, linha)
        linha = palavra
      else
        linha = linha == "" and palavra or linha .. " " .. palavra
      end
    end
    table.insert(linhas, linha)
  end
  return linhas
end

function _G.ClaudeMarca(caminho, inicio, fim, comentario)
  ClaudeSegue(caminho, "")
  local buf = vim.fn.bufadd(caminho)
  vim.fn.bufload(buf)
  local total = vim.api.nvim_buf_line_count(buf)
  inicio = math.max(1, math.min(inicio, total))
  fim = math.max(inicio, math.min(fim, total))
  local janela = vim.fn.win_findbuf(buf)[1]
  local largura = janela and vim.api.nvim_win_get_width(janela) - 14 or 60
  largura = math.max(30, math.min(largura, 70))

  local corpo = quebrar(comentario, largura)
  local maior = 8
  for _, l in ipairs(corpo) do
    maior = math.max(maior, vim.fn.strdisplaywidth(l))
  end
  local balao = { { { "╭─ Claude " .. string.rep("─", maior - 7) .. "╮", "ClaudeBalao" } } }
  for _, l in ipairs(corpo) do
    local sobra = string.rep(" ", maior - vim.fn.strdisplaywidth(l))
    table.insert(balao, { { "│ ", "ClaudeBalao" }, { l .. sobra, "ClaudeTexto" }, { " │", "ClaudeBalao" } })
  end
  table.insert(balao, { { "╰┬" .. string.rep("─", maior + 1) .. "╯", "ClaudeBalao" } })

  vim.api.nvim_buf_set_extmark(buf, marcas, inicio - 1, 0, {
    virt_lines = balao,
    virt_lines_above = inicio > 1,
  })
  for n = inicio, fim do
    vim.api.nvim_buf_set_extmark(buf, marcas, n - 1, 0, { line_hl_group = "ClaudeGrifo" })
  end
  if janela and not (janela == vim.api.nvim_get_current_win() and vim.fn.mode():match("^[iR]")) then
    vim.api.nvim_win_set_cursor(janela, { inicio, 0 })
    vim.api.nvim_win_call(janela, function() vim.cmd("normal! zz") end)
  end
  return 1
end

function _G.ClaudeLimpa()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    vim.api.nvim_buf_clear_namespace(buf, marcas, 0, -1)
  end
  return 1
end
vim.keymap.set("n", "<leader>m", ClaudeLimpa, { desc = "Limpar marcações do Claude" })
