--!nonstrict
-- Usage overview: one card per provider with a bar per limit window.
-- Tapping a card pins that provider to the bar widget.

local PIN_KEY = "pinned_provider"

-- Same glass palette as the hub plugin, so both panels read as one shell.
local ACCENT = "#9fb6f0"
local AMBER = "#f0c98f"
local ROSE = "#f29bb0"
local TILE = "#ffffff10"
local TILE_PINNED = "#9fb6f014"
local EDGE = "#ffffff24"
local TRACK = "#ffffff14"

local PROVIDERS = {
  { key = "claude", title = "Claude", state = "usage", logo = "claude-logo.svg" },
  { key = "claude2", title = "Claude (cc2)", state = "usage2", logo = "claude-logo.svg" },
  { key = "codex", title = "Codex", state = "codex", glyph = "brand-openai" },
  { key = "agy", title = "Antigravity", state = "agy", glyph = "brand-google" },
}

local render
local lastMinute
local panelOpen = false
local DAYS_IN_MONTH = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function isLeap(year)
  return year % 4 == 0 and year % 100 ~= 0 or year % 400 == 0
end

local function resetRemaining(value)
  local epoch = type(value) == "number" and value or nil
  if type(value) == "string" then
    local year, month, day, hour, minute, second = value:match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)")
    if year then
      year, month, day = tonumber(year), tonumber(month), tonumber(day)
      hour, minute, second = tonumber(hour), tonumber(minute), tonumber(second)
      if month >= 1 and month <= 12 and day >= 1 and day <= 31 and hour <= 23 and minute <= 59 and second <= 60 then
        local days = 0
        if year >= 1970 then
          for y = 1970, year - 1 do days += isLeap(y) and 366 or 365 end
        else
          for y = year, 1969 do days -= isLeap(y) and 366 or 365 end
        end
        for m = 1, month - 1 do
          days += DAYS_IN_MONTH[m]
          if m == 2 and isLeap(year) then days += 1 end
        end
        days += day - 1
        local sign, offsetHour, offsetMinute = value:match("([+-])(%d%d):(%d%d)$")
        local offset = sign and (tonumber(offsetHour) * 60 + tonumber(offsetMinute)) * 60 or 0
        if sign == "-" then offset = -offset end
        epoch = days * 86400 + hour * 3600 + minute * 60 + second - offset
      end
    end
  end
  if not epoch then return nil end
  local diff = epoch - os.time()
  if diff <= 0 then return "agora" end
  local days = math.floor(diff / 86400)
  local hours = math.floor((diff % 86400) / 3600)
  local minutes = math.floor((diff % 3600) / 60)
  if days > 0 then return `{days}d {hours}h` end
  if hours > 0 then return `{hours}h {minutes}min` end
  return `{math.max(1, minutes)}min`
end

local function isProvider(key)
  for _, p in ipairs(PROVIDERS) do
    if p.key == key then return true end
  end
  return false
end

local function dataFile(name)
  local dir = noctalia.pluginDataDir()
  return dir and (dir .. "/" .. name)
end

-- Saved order first, then any provider the file does not know yet.
local function ordered()
  local path = dataFile("card-order.json")
  local raw = path and noctalia.readFile(path)
  local saved = raw and noctalia.json.decode(raw) or {}
  local list, seen = {}, {}
  for _, key in ipairs(type(saved) == "table" and saved or {}) do
    for _, p in ipairs(PROVIDERS) do
      if p.key == key and not seen[key] then
        table.insert(list, p)
        seen[key] = true
      end
    end
  end
  for _, p in ipairs(PROVIDERS) do
    if not seen[p.key] then table.insert(list, p) end
  end
  return list
end

local function pinned()
  local current = noctalia.state.get(PIN_KEY)
  if isProvider(current) then return current end
  local dir = noctalia.pluginDataDir()
  local raw = dir and noctalia.readFile(dir .. "/pinned-provider.json")
  local data = raw and noctalia.json.decode(raw)
  return data and isProvider(data.provider) and data.provider or "claude"
end

-- Every provider reduces to a list of { label, percent used, reset }.
local function windows(p, data)
  if p.key == "codex" then
    return {
      { "Sessão 5h", data.primaryPercent, data.primaryResetsAt },
      { "Semana", data.secondaryPercent, data.secondaryResetsAt },
    }
  end
  if p.key == "agy" then
    -- agy's own quota is the Gemini bucket; Claude/GPT inside agy only shows once used.
    local list = { { "Gemini, 5h", data.geminiPercent, data.geminiResetsAt } }
    if (data.fiveHourPercent or 0) > 0 or (data.sevenDayPercent or 0) > 0 then
      table.insert(list, { "Claude/GPT no agy, 5h", data.fiveHourPercent, data.fiveHourResetsAt })
      table.insert(list, { "Claude/GPT no agy, semana", data.sevenDayPercent, nil })
    end
    return list
  end
  return {
    { "Sessão 5h", data.fiveHourPercent, data.fiveHourResetsAt },
    { "Semana", data.sevenDayPercent, data.sevenDayResetsAt },
  }
end

local function levelColor(percent)
  local warn = tonumber(noctalia.getConfig("warn_percent")) or 90
  if not percent then return "on_surface_variant" end
  if percent >= warn then return ROSE end
  if percent >= warn - 20 then return AMBER end
  return ACCENT
end

-- One line of label, reset and percent over a thin bar keeps four cards on screen.
local function meter(label, percent, reset)
  local color = levelColor(percent)
  local left = resetRemaining(reset)
  return ui.column({ gap = 4 }, {
    ui.row({ align = "center", gap = 6 }, {
      ui.label({ text = label, fontSize = 12, color = "on_surface", maxLines = 1 }),
      ui.label({ text = left and (left == "agora" and "reseta agora" or `reseta em {left}`) or "", fontSize = 11, color = "on_surface_variant", flexGrow = 1, maxLines = 1 }),
      ui.label({ text = percent and `{math.floor(percent + 0.5)}%` or "--", fontSize = 12, fontWeight = "bold", color = color }),
    }),
    ui.progress({ progress = math.clamp((percent or 0) / 100, 0, 1), fill = percent and color or TRACK, track = TRACK, radius = 2, height = 4 }),
  })
end

local function card(p, active, first, last)
  local data = noctalia.state.get(p.state) or {}
  local pluginDir = noctalia.pluginDir()
  local children = {
    ui.row({ align = "center", gap = 10 }, {
      p.logo and pluginDir and ui.image({ path = pluginDir .. "/" .. p.logo, width = 20, height = 20, fit = "contain" })
        or ui.glyph({ name = p.glyph, size = 20, color = active and ACCENT or "on_surface" }),
      ui.label({ text = p.title, fontSize = 14, fontWeight = "bold", color = "on_surface" }),
      ui.spacer({ flexGrow = 1 }),
      data.planType and ui.label({ text = data.planType, fontSize = 11, color = "on_surface_variant" }) or ui.spacer({ width = 0 }),
      first and ui.spacer({ width = 0 }) or ui.button({ glyph = "chevron-up", variant = "ghost", controlSize = "sm", tooltip = "Subir", onClick = function() onMove(p.key, -1) end }),
      last and ui.spacer({ width = 0 }) or ui.button({ glyph = "chevron-down", variant = "ghost", controlSize = "sm", tooltip = "Descer", onClick = function() onMove(p.key, 1) end }),
      ui.button({ glyph = active and "pinned" or "pin", variant = active and "primary" or "ghost", controlSize = "sm", tooltip = active and "Fixado na barra" or "Fixar na barra", onClick = function() onPin(p.key) end }),
    }),
  }
  for _, w in ipairs(windows(p, data)) do
    table.insert(children, meter(w[1], w[2], w[3]))
  end
  if data.error then
    table.insert(children, ui.label({ text = data.error, fontSize = 11, color = data.rateLimited and "on_surface_variant" or ROSE, maxLines = 2 }))
  end
  return ui.column({
    gap = 8,
    paddingH = 14,
    paddingV = 10,
    radius = 18,
    fill = active and TILE_PINNED or TILE,
    border = active and ACCENT or EDGE,
    borderWidth = 1,
  }, children)
end

for _, p in ipairs(PROVIDERS) do
  noctalia.state.watch(p.state, function() if panelOpen then render() end end)
end

render = function()
  local current = pinned()
  local list = ordered()
  local cards, sig = {}, current
  for i, p in ipairs(list) do
    table.insert(cards, card(p, p.key == current, i == 1, i == #list))
    sig ..= p.key
  end
  panel.render(ui.column({ gap = 12, align = "stretch", flexGrow = 1 }, {
    ui.row({ align = "center", gap = 8 }, {
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = "Uso", fontSize = 18, fontWeight = "bold" }),
        ui.label({ text = "Fixe um card na barra e reordene com as setas", fontSize = 11, color = "on_surface_variant" }),
      }),
      ui.button({ glyph = "close", variant = "ghost", tooltip = "Fechar", onClick = "onClosePanel" }),
    }),
    -- key changes with the content so the scroll is rebuilt and re-measured
    ui.scroll({ gap = 10, flexGrow = 1, key = sig }, cards),
  }))
end

function onMove(key, delta)
  local list = ordered()
  local keys = {}
  for i, p in ipairs(list) do keys[i] = p.key end
  local i = table.find(keys, key)
  local j = i and i + delta
  if not i or j < 1 or j > #keys then return end
  keys[i], keys[j] = keys[j], keys[i]
  local path = dataFile("card-order.json")
  if not path then return end
  noctalia.mkdirAll(noctalia.pluginDataDir())
  local ok, err = noctalia.writeFile(path, noctalia.json.encode(keys))
  if not ok then
    noctalia.notifyError("Usage", err or "Não foi possível salvar a ordem")
    return
  end
  render()
end

function onPin(key)
  if not isProvider(key) then return end
  local dir = noctalia.pluginDataDir()
  if not dir then
    noctalia.notifyError("Usage", "Não foi possível abrir os dados do plugin")
    return
  end
  noctalia.mkdirAll(dir)
  local ok, err = noctalia.writeFile(dir .. "/pinned-provider.json", noctalia.json.encode({ provider = key }))
  if not ok then
    noctalia.notifyError("Usage", err or "Não foi possível salvar a escolha")
    return
  end
  noctalia.state.set(PIN_KEY, key)
  render()
end

function onClosePanel()
  panel.close()
end

function onOpen()
  panelOpen = true
  noctalia.state.set(PIN_KEY, pinned())
  lastMinute = math.floor(os.time() / 60)
  panel.setWantsSecondTicks(true)
  render()
end

function onClose()
  panelOpen = false
end

function update()
  if not panelOpen then return end
  local minute = math.floor(os.time() / 60)
  if minute ~= lastMinute then
    lastMinute = minute
    render()
  end
end
