--!nonstrict
-- Widget de barra: mostra ícone e porcentagem de bateria do mouse e do teclado.

local STATE_KEY = "batteries"
local REFRESH_KEY = "refresh_seq"

local ERROR_LABELS = {
  not_found = "receptor não encontrado",
  permission_denied = "sem permissão em /dev/hidraw (verifique regras udev)",
  service_unavailable = "serviço teclado-cor inativo",
  stale_reading = "leitura desatualizada do teclado-cor",
  open_failed = "falha ao abrir /dev/hidraw",
  no_response = "sem resposta (em repouso?)",
  invalid_report = "relatório HID inválido",
  ioctl_failed = "falha na leitura HID",
  read_failed = "falha ao executar leitor",
  invalid_json = "resposta inválida do leitor",
}

local function itemColor(bat, lowPercent)
  if not bat then
    return "on_surface_variant"
  end
  if bat.percent <= lowPercent and not bat.charging then
    return "error"
  end
  return "on_surface"
end

local function itemRow(glyph, bat, lowPercent)
  local color = itemColor(bat, lowPercent)
  local text = bat and `{bat.percent}%` or "--"
  local valueNode = ui.label({ text = text, fontSize = 14, fontWeight = "medium", color = color })
  if bat and bat.charging then
    valueNode = ui.row({ align = "center", gap = 2 }, {
      valueNode,
      ui.glyph({ name = "bolt", size = 13, color = color }),
    })
  end
  return ui.row({ align = "center", gap = 5 }, {
    ui.glyph({ name = glyph, size = 16, color = color }),
    valueNode,
  })
end

local function describe(name, bat, err)
  if bat then
    local suffix = bat.charging and " (carregando)" or ""
    return `{name}: {bat.percent}%{suffix}`
  end
  local reason = err and ERROR_LABELS[err] or "carregando..."
  return `{name}: -- ({reason})`
end

local function render()
  local state = noctalia.state.get(STATE_KEY) or {}
  local lowPercent = tonumber(noctalia.getConfig("low_percent")) or 20

  barWidget.render(ui.row({ align = "center", gap = 10 }, {
    itemRow("mouse", state.mouse, lowPercent),
    itemRow("keyboard", state.keyboard, lowPercent),
  }))

  local tooltip = describe("MX Master 4", state.mouse, state.mouseError)
    .. "\n"
    .. describe("Aula F99 Pro", state.keyboard, state.keyboardError)
    .. "\nClique para atualizar"
  barWidget.setTooltip(tooltip)
end

noctalia.state.watch(STATE_KEY, render)

function update()
  noctalia.setUpdateInterval(60000)
  render()
end

function onClick()
  local seq = tonumber(noctalia.state.get(REFRESH_KEY)) or 0
  noctalia.state.set(REFRESH_KEY, seq + 1)
end

function onConfigChanged()
  render()
end
