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
vim.o.laststatus = 3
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
  "https://github.com/nvim-lualine/lualine.nvim",
  "https://github.com/coder/claudecode.nvim",
  "https://github.com/HiPhish/rainbow-delimiters.nvim",
  "https://github.com/nvim-treesitter/nvim-treesitter",
}, { confirm = false })

-- Tema: Kanagawa Dragon (o preto), deixando a transparência do kitty
local transparente = true
local opcoes_tema = {
  theme = "dragon",
  transparent = true,
  colors = {
    -- Paleta do dragon com mais brilho e saturação que a original
    palette = {
      dragonWhite = "#eceee9",
      dragonGray = "#cfcfc4",
      dragonGray2 = "#bfbcb2",
      dragonGray3 = "#9aa5a4",
      dragonAsh = "#8f9a8f",
      dragonRed = "#f07f76",
      dragonOrange = "#e8a87c",
      dragonOrange2 = "#f0a088",
      dragonYellow = "#ecd08a",
      dragonGreen = "#9fd69f",
      dragonGreen2 = "#b0d086",
      dragonAqua = "#8fd3c8",
      dragonTeal = "#a3b8e8",
      dragonBlue2 = "#8cc4e8",
      dragonViolet = "#a9b4f0",
      dragonPink = "#d3a8db",
    },
    theme = { all = { ui = { bg_gutter = "none" } } },
  },
}
local function aplicar_tema()
  opcoes_tema.transparent = transparente
  opcoes_tema.overrides = function()
    local cores = {
      Whitespace = { fg = "#3a3a3a" },
      Comment = { fg = "#b4b4aa", italic = true },
      LineNr = { fg = "#8a8a82" },
      WinSeparator = { fg = "#b4b4aa" },
      NvimTreeWinSeparator = { fg = "#b4b4aa" },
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

-- Árvore de arquivos à esquerda
require("nvim-tree").setup({
  view = { width = 24 },
  update_focused_file = { enable = true },
})

-- Abas no topo (cada arquivo aberto vira uma)
require("bufferline").setup({
  options = {
    offsets = { { filetype = "NvimTree", text = "Arquivos", text_align = "center" } },
    show_close_icon = false,
    separator_style = "slant",
    always_show_bufferline = true,
  },
  highlights = {
    buffer_selected = { bg = "#282727", bold = true, italic = false },
    close_button_selected = { bg = "#282727" },
    modified_selected = { bg = "#282727" },
    separator_selected = { fg = "#0d0c0c", bg = "#282727" },
    background = { bg = "#181616" },
    close_button = { bg = "#181616" },
    modified = { bg = "#181616" },
    separator = { fg = "#0d0c0c", bg = "#181616" },
    fill = { bg = "#0d0c0c" },
  },
})

-- Barra inferior
local barra = require("lualine.themes.kanagawa")
for _, modo in pairs(barra) do
  if modo.c then
    modo.c.bg = "NONE"
  end
end
require("lualine").setup({
  options = { theme = barra, globalstatus = true, component_separators = "", section_separators = "" },
  sections = {
    lualine_a = { { "mode", fmt = function(m) return m:sub(1, 1) end } },
    lualine_b = {},
    lualine_c = {
      { function() return vim.fn.fnamemodify(vim.fn.getcwd(), ":~") end, color = { fg = "#8ba4b0", gui = "bold" } },
      { "filetype", icon_only = true, padding = { left = 1, right = 0 } },
      { "filename", path = 0 },
      { "branch", color = { fg = "#b6927b", gui = "bold" } },
    },
    lualine_x = {
      "diagnostics",
      { function() return #vim.lsp.get_clients({ bufnr = 0 }) > 0 and "[LSP]" or "" end },
      { "filetype", icons_enabled = false, fmt = string.upper },
    },
    lualine_y = {},
    lualine_z = { "%l/%L:%c", "progress" },
  },
})

-- Nome do arquivo no topo de cada divisão
vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, {
  callback = function()
    if vim.api.nvim_win_get_config(0).relative == "" then
      vim.wo.winbar = vim.bo.buftype == "" and " %t %m" or ""
    end
  end,
})

-- Claude Code em um painel à direita (terminal embutido, sem dependências)
require("claudecode").setup({
  terminal = { provider = "native", split_side = "right", split_width_percentage = 0.35 },
})

-- Atalhos
local map = vim.keymap.set
map("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Árvore" })
map("n", "<S-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Aba anterior" })
map("n", "<S-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Próxima aba" })
map("n", "<leader>x", "<cmd>bdelete<cr>", { desc = "Fechar aba" })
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

-- Ao abrir o nvim, mostrar a árvore e manter o cursor no código
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    if vim.o.columns >= 80 then
      require("nvim-tree.api").tree.toggle({ focus = false })
    end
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

-- Chamada pelo hook claude-segue.py: mostra no painel de código o arquivo editado,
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
