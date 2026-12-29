-- Comum ao leitor de PDF e imagens (plugin/pdf.lua) e ao navegador (plugin/navegador.lua)
local M = {}

-- Tamanho da célula em pixels, perguntado ao terminal onde a interface do nvim roda
local ffi = require("ffi")
pcall(ffi.cdef, [[
  struct pdf_winsize { unsigned short linhas, colunas, largura, altura; };
  int ioctl(int fd, unsigned long pedido, ...);
]])
function M.celula()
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

-- Janela da aba atual que mostra o buffer
-- ponytail: uma imagem por buffer; o mesmo arquivo em duas divisões aparece só na primeira
function M.janela(buf)
  for _, j in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(j) == buf then return j end
  end
end

-- Tira números, guias e afins das janelas do buffer
function M.limpar(buf)
  for _, janela in ipairs(vim.fn.win_findbuf(buf)) do
    for opcao, valor in pairs({ number = false, relativenumber = false, cursorline = false, signcolumn = "no", list = false, wrap = false, fillchars = "eob: " }) do
      vim.api.nvim_set_option_value(opcao, valor, { scope = "local", win = janela })
    end
  end
end

-- "3000", "localhost:3000", "exemplo.com" ou um arquivo viram um endereço completo
function M.endereco(texto)
  texto = vim.trim(texto)
  if texto:match("^:?%d+$") then return "http://localhost:" .. texto:match("%d+") end
  if texto:match("^%a[%w+.-]*://") then return texto end
  if vim.fn.filereadable(texto) == 1 then return vim.uri_from_fname(vim.fn.fnamemodify(texto, ":p")) end
  local host = texto:match("^[^/]+") or ""
  local rede = host:match(":%d+$") or host == "localhost" or host:match("^%d+%.%d+%.%d+%.%d+$")
  return (rede and "http://" or "https://") .. texto
end

return M
