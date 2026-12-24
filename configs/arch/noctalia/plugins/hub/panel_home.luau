--!nonstrict
-- Balerion OS: Central de Controle, no lugar do menu nativo do Noctalia.
-- Inicio em tiles; tocar num tile abre o detalhe (Audio, Rede, Bluetooth, Notificacoes, Midia, Energia).
-- Estetica: vidro sobre azul-marinho, um acento so (azul-gelo), rosa e verde apenas para estado.
-- Leituras sem `noctalia msg` (derruba o shell de dentro de plugins); `msg` so em acoes de clique.

local HISTORY = 48
-- Altura comum dos dois cards de baixo do Inicio, para as bases alinharem
local BOTTOM_H = 132
local PROFILES = { "performance", "balanced", "power-saver" }
local PROFILE_LABEL = { ["performance"] = "Desempenho", ["balanced"] = "Equilibrado", ["power-saver"] = "Economia" }

local ACCENT = "#ff4d57"
local ON_ACCENT = "#0b0d16"
local ROSE = "#f29bb0"
local SAGE = "#b5d3a8"

-- Camadas de vidro: base, elevado e a borda de luz
local TILE = "#ffffff10"
local TILE_RAISED = "#ffffff1c"
local EDGE = "#ffffff24"
local TRACK = "#ffffff14"

local VIEWS = { "home", "audio", "network", "bluetooth", "notifications", "media", "power", "calendar", "display" }

local DAYS = { "Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado" }
local MONTHS = {
  "janeiro", "fevereiro", "março", "abril", "maio", "junho",
  "julho", "agosto", "setembro", "outubro", "novembro", "dezembro",
}

local view = "home"
local isOpen = false
local ticks = 0
local holdUntil = 0
local cpuHistory = {}
local render

local s = {
  -- inicio
  wifi = false, ssid = "", bluetooth = false, dnd = false, caffeine = false, nightlight = false,
  -- volume e brilho ficam nil ate a primeira leitura, para nao piscar 0% ao abrir
  profile = "balanced", volume = nil, muted = false, brightness = nil,
  time = "--:--", date = "", uptime = "", host = "", user = "", fullname = "",
  -- audio
  out = { name = "", volume = 0, muted = false }, inp = { name = "", volume = 0, muted = false }, apps = {}, sinks = {}, sources = {},
  -- rede
  netCurrent = nil, networks = {}, netMsg = "", ip = "",
  -- bluetooth
  btDevices = {}, btScanUntil = 0,
  -- notificacoes
  notifs = {}, notifTab = "all",
  -- midia
  media = nil, artPath = nil, artUrl = "",
  -- energia
  batteryPct = nil, batteryStatus = "",
  -- tela: monitores DDC/CI (nil ate o primeiro ddcutil detect) e janelas do Hyprland
  monitors = nil, windows = {}, winOrig = {},
  -- calendario: setView e onOpen poem na data de hoje
  calYear = nil, calMonth = nil, calSel = nil, calEvents = {}, calStatus = "",
}

local function sh(cmd, cb)
  noctalia.runAsync(cmd, function(r)
    if not cb then return end
    local ok, err = pcall(cb, r.stdout or "", r.exitCode)
    if not ok then noctalia.notifyError("Hub", tostring(err)) end
  end)
end

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function clamp01(v) return math.clamp(v or 0, 0, 1) end

local function pctNumber(volumeTable)
  if type(volumeTable) ~= "table" then return 0 end
  for _, ch in pairs(volumeTable) do
    local p = type(ch) == "table" and ch.value_percent
    if p then return tonumber(p:match("(%d+)")) or 0 end
  end
  return 0
end

-- ---------- Leituras ----------

local refreshMedia
local refreshCalendar

local function refreshNotifState()
  local dir = noctalia.getenv("HOME") or ""
  local raw = noctalia.readFile(dir .. "/.local/state/nava-notify/state.json")
  local st = raw and noctalia.json.decode(raw)
  if type(st) == "table" and type(st.dnd) == "boolean" then
    s.dnd = st.dnd
  end
end

local function refreshHome()
  refreshNotifState()
  sh("nmcli radio wifi", function(out) s.wifi = trim(out) == "enabled" end)
  sh("LC_ALL=C nmcli -t -f active,ssid dev wifi list --rescan no", function(out) s.ssid = out:match("yes:([^\n]*)") or "" end)
  sh("bluetoothctl show", function(out) s.bluetooth = out:find("Powered: yes", 1, true) ~= nil end)
  sh("powerprofilesctl get", function(out)
    local v = trim(out)
    if v ~= "" then s.profile = v end
  end)
  sh("wpctl get-volume @DEFAULT_AUDIO_SINK@", function(out)
    local v = tonumber(out:match("Volume:%s*([%d%.]+)"))
    if v then s.volume = math.floor(v * 100 + 0.5) end
    s.muted = out:find("MUTED", 1, true) ~= nil
  end)
  -- Formato: dispositivo,classe,atual,NN%,max
  -- So backlight: sem classe, no desktop ele pega o LED do teclado (input4::compose, 0%)
  sh("brightnessctl -m -c backlight", function(out)
    local p = tonumber(out:match("^[^,]*,[^,]*,[^,]*,(%d+)%%"))
    if p then s.brightness = p end
  end)
  refreshMedia()
end

local function refreshClock()
  local t = os.date("*t")
  s.time = string.format("%02d:%02d", t.hour, t.min)
  s.date = string.format("%s, %d de %s", DAYS[t.wday], t.day, MONTHS[t.month])
  local raw = noctalia.readFile("/proc/uptime")
  local secs = raw and tonumber(raw:match("^(%d+)"))
  if secs then
    local h, m = math.floor(secs / 3600), math.floor((secs % 3600) / 60)
    s.uptime = h > 0 and `{h}h {m}min` or `{m}min`
  end
end

local function refreshAudio()
  local script = "pactl get-default-sink; pactl get-default-source; echo '###'; pactl -f json list sinks; echo '###'; "
    .. "pactl -f json list sources; echo '###'; pactl -f json list sink-inputs"
  sh(script, function(out)
    local head, sinks, sources, inputs = out:match("^(.-)###\n(.-)###\n(.-)###\n(.*)$")
    if not head then return end
    local defSink, defSource = head:match("^([^\n]*)\n([^\n]*)")
    local function pick(json, default)
      local list = noctalia.json.decode(json)
      if type(list) ~= "table" then return nil end
      for _, d in ipairs(list) do
        if d.name == default then return d end
      end
      return list[1]
    end
    local sinkList, all = {}, noctalia.json.decode(sinks)
    if type(all) == "table" then
      for _, d in ipairs(all) do
        if d.name and not d.name:find("^%-") then table.insert(sinkList, { name = d.name, label = d.description or d.name, bt = (d.name or ""):find("^bluez") ~= nil, default = d.name == defSink }) end
      end
    end
    s.sinks = sinkList
    local sk = pick(sinks, defSink)
    if sk then s.out = { name = sk.description or sk.name or "", volume = pctNumber(sk.volume), muted = sk.mute == true } end
    local sourceList, allSrc = {}, noctalia.json.decode(sources)
    if type(allSrc) == "table" then
      for _, d in ipairs(allSrc) do
        -- ignora os "monitor" (captura do que toca nas saidas), que nao sao microfones
        if d.name and not d.name:find("^%-") and not d.name:find("%.monitor$") then
          table.insert(sourceList, { name = d.name, label = d.description or d.name, bt = (d.name or ""):find("^bluez") ~= nil, default = d.name == defSource })
        end
      end
    end
    s.sources = sourceList
    local sc = pick(sources, defSource)
    if sc then s.inp = { name = sc.description or sc.name or "", volume = pctNumber(sc.volume), muted = sc.mute == true } end
    local list = noctalia.json.decode(inputs)
    local apps = {}
    if type(list) == "table" then
      for _, a in ipairs(list) do
        local props = a.properties or {}
        table.insert(apps, {
          index = a.index,
          name = props["application.name"] or props["media.name"] or "App",
          volume = pctNumber(a.volume),
          muted = a.mute == true,
        })
      end
    end
    s.apps = apps
  end)
end

local function splitEscaped(line)
  line = line:gsub("\\:", "\1")
  local out = {}
  for field in (line .. ":"):gmatch("([^:]*):") do
    table.insert(out, (field:gsub("\1", ":")))
  end
  return out
end

local function refreshNetwork()
  sh("nmcli radio wifi", function(out) s.wifi = trim(out) == "enabled" end)
  sh("LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY,FREQ dev wifi list; echo '###'; "
    .. "ip -4 -o addr show scope global | awk '{print $4}' | head -1 | cut -d/ -f1", function(out)
    local list, ip = out:match("^(.-)###\n(.*)$")
    if not list then return end
    s.ip = trim(ip):match("^(%S+)") or ""
    local best, current = {}, nil
    for line in list:gmatch("[^\n]+") do
      local f = splitEscaped(line)
      local ssid = f[2]
      if ssid and ssid ~= "" then
        local entry = { ssid = ssid, signal = tonumber(f[3]) or 0, secure = (f[4] or "") ~= "" and f[4] ~= "--", freq = f[5] or "", active = f[1] == "*" }
        if entry.active then current = entry end
        local prev = best[ssid]
        if not prev or entry.active or (not prev.active and entry.signal > prev.signal) then best[ssid] = entry end
      end
    end
    local arr = {}
    for _, e in pairs(best) do table.insert(arr, e) end
    table.sort(arr, function(a, b)
      if a.active ~= b.active then return a.active end
      return a.signal > b.signal
    end)
    s.networks, s.netCurrent = arr, current
  end)
end

local function refreshBluetooth()
  local script = "bluetoothctl show | grep -q 'Powered: yes' && echo POWER=1 || echo POWER=0; "
    .. "p=$(bluetoothctl devices Paired); bluetoothctl devices | while read -r _ mac name; do "
    .. "paired=0; c=0; case \"$p\" in *\"$mac\"*) paired=1; bluetoothctl info \"$mac\" | grep -q 'Connected: yes' && c=1;; esac; "
    .. "echo \"DEV|$mac|$paired|$c|$name\"; done"
  sh(script, function(out)
    s.bluetooth = out:find("POWER=1", 1, true) ~= nil
    local devices = {}
    for mac, p, c, name in out:gmatch("DEV|([^|]+)|(%d)|(%d)|([^\n]*)") do
      -- o nome vem do aparelho e pode forjar linhas: so passa endereco valido
      if not mac:match("^%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$") then continue end
      -- sem nome o BlueZ repete o MAC com tracos: nao serve para escolher
      if p == "1" or name ~= mac:gsub(":", "-") then
        table.insert(devices, { mac = mac, paired = p == "1", connected = c == "1", name = name })
      end
    end
    s.btDevices = devices
  end)
end

local function refreshNotifications()
  refreshNotifState()
  local dir = noctalia.getenv("HOME") or ""
  local raw = noctalia.readFile(dir .. "/.local/state/nava-notify/history.json")
  local data = raw and noctalia.json.decode(raw)
  local list = {}
  if type(data) == "table" and type(data.entries) == "table" then
    for _, n in ipairs(data.entries) do
      if type(n) == "table" and (n.summary or n.body) then
        table.insert(list, {
          id = n.id or 0,
          app = n.app or "Sistema",
          summary = n.summary or "",
          body = n.body or "",
          urgency = n.urgency or 1,
          glyph = n.glyph or "bell",
          image = n.image or "",
          at = tonumber(n.at) or 0,
        })
      end
      if #list >= 60 then break end
    end
  end
  s.notifs = list
end

local refreshMediaOf

local function playerLabel(name)
  local base = name:match("^([^.]+)") or name
  return base:sub(1, 1):upper() .. base:sub(2)
end

refreshMedia = function()
  noctalia.runAsync({ "playerctl", "-a", "metadata", "--format", "{{playerInstance}}|{{xesam:url}}" }, function(lr)
    local list = {}
    for line in (lr.stdout or ""):gmatch("[^\n]+") do
      local name, url = line:match("^(.-)|(.*)$")
      -- WhatsApp Web registra como player e atrapalha: fica fora da lista
      if name and not url:find("web.whatsapp.com", 1, true) then list[#list + 1] = name end
    end
    s.players = list
    local found = false
    for _, n in ipairs(list) do if n == s.player then found = true end end
    if not found then s.player = list[1] end
    if not s.player then
      s.media = nil
      return
    end
    refreshMediaOf(s.player)
  end)
end

refreshMediaOf = function(player)
  -- Separador \31 (unit separator): "|" aparece em titulos e deslocava os campos
  local fmt = "{{status}}\31{{title}}\31{{artist}}\31{{album}}\31{{mpris:artUrl}}\31{{position}}\31{{mpris:length}}"
  noctalia.runAsync({ "playerctl", "-p", player, "metadata", "--format", fmt }, function(r)
    if r.exitCode ~= 0 then
      s.media = nil
      return
    end
    local status, title, artist, album, art, pos, len = trim(r.stdout or ""):match("^(.-)\31(.-)\31(.-)\31(.-)\31(.-)\31(.-)\31(.*)$")
    if not status then
      s.media = nil
      return
    end
    s.media = {
      status = status, title = title, artist = artist, album = album,
      position = (tonumber(pos) or 0) / 1000000, length = (tonumber(len) or 0) / 1000000,
    }
    if art == "" then
      s.artUrl, s.artPath = "", nil
    elseif art ~= s.artUrl then
      s.artUrl, s.artPath = art, nil
      local dir = noctalia.pluginDataDir()
      if art:sub(1, 8) == "file:///" then
        s.artPath = art:sub(8):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
      -- A URL vem de qualquer player MPRIS: so http(s), sem redirect para outro protocolo
      elseif dir and art:match("^https?://") then
        noctalia.mkdirAll(dir)
        local hash = 0
        for i = 1, #art do hash = (hash * 31 + art:byte(i)) % 1000000007 end
        local path = `{dir}/art_{hash}.jpg`
        noctalia.runAsync({ "curl", "-sL", "--proto", "=http,https", "--proto-redir", "=http,https",
          "--max-time", "8", "--max-filesize", "5000000", "-o", path, "--", art }, function(res)
          -- Se a faixa mudou durante o download, esta capa ja nao vale
          if res.exitCode == 0 and s.artUrl == art then s.artPath = path end
        end)
      end
    end
  end)
end

local function refreshPower()
  local cap = noctalia.readFile("/sys/class/power_supply/BAT1/capacity")
  local st = noctalia.readFile("/sys/class/power_supply/BAT1/status")
  s.batteryPct = cap and tonumber(trim(cap)) or nil
  s.batteryStatus = st and trim(st) or ""
  sh("powerprofilesctl get", function(out)
    local v = trim(out)
    if v ~= "" then s.profile = v end
  end)
end

-- Brilho dos monitores externos por DDC/CI. O detect custa ~1 s, entao roda uma vez por sessao do shell;
-- cada leitura custa ~0,3 s por monitor e ocupa o barramento, por isso nao entra no ciclo de 2 s do Inicio
local function readMonitors()
  local list = s.monitors
  if not list or #list == 0 then return end
  local buses = {}
  for _, m in ipairs(list) do buses[#buses + 1] = m.bus end
  sh(`for b in {table.concat(buses, " ")}; do echo "$b $(ddcutil getvcp 10 --bus $b --brief 2>/dev/null)"; done`, function(out)
    for bus, cur, max in out:gmatch("(%d+) VCP 10 C (%d+) (%d+)") do
      for _, m in ipairs(list) do
        -- nao sobrescreve um valor que o slider ainda esta gravando
        if m.bus == bus and not m.busy then m.value = math.floor(tonumber(cur) * 100 / math.max(tonumber(max), 1) + 0.5) end
      end
    end
  end)
end

-- Detecta ao abrir o painel (ticks 0): o DP-1 na NVIDIA some e volta do DDC sem aviso
local function refreshMonitors()
  if s.monitors and ticks > 0 then return readMonitors() end
  sh("command -v ddcutil >/dev/null && ddcutil detect --brief 2>/dev/null", function(out)
    local old, list = {}, {}
    for _, m in ipairs(s.monitors or {}) do old[m.bus] = m end
    for bus, conn in out:gmatch("/dev/i2c%-(%d+)%s+DRM connector:%s+card%d+%-(%S+)") do
      list[#list + 1] = old[bus] or { name = conn, bus = bus, value = nil, busy = false }
    end
    s.monitors = list
    readMonitors()
  end)
end

-- ddcutil leva ~0,1 s por escrita e o slider dispara dezenas de valores: uma escrita por vez,
-- e ao terminar grava o ultimo valor pedido se ele mudou no meio
local function setMonitor(m, v)
  m.value = v
  if m.busy then return end
  m.busy = true
  noctalia.runAsync({ "ddcutil", "setvcp", "10", tostring(v), "--bus", m.bus, "--noverify" }, function()
    m.busy = false
    if m.value ~= v then setMonitor(m, m.value) end
  end)
end

-- Janelas fora dos workspaces especiais, com a opacidade atual de cada uma
local function refreshWindows()
  local script = "hyprctl -j clients; echo '###'; "
    .. "for a in $(hyprctl -j clients | grep -o '\"address\": \"0x[0-9a-f]*\"' | cut -d'\"' -f4); do "
    .. "echo \"$a $(hyprctl getprop address:$a opacity)\"; done"
  sh(script, function(out)
    local json, props = out:match("^(.-)###\n(.*)$")
    local list = json and noctalia.json.decode(json)
    if type(list) ~= "table" then return end
    local opacity = {}
    for addr, v in props:gmatch("(0x%x+) ([%d%.]+)") do opacity[addr] = tonumber(v) end
    local wins = {}
    for _, c in ipairs(list) do
      local ws = type(c.workspace) == "table" and c.workspace.name or ""
      if c.mapped ~= false and type(c.address) == "string" and not ws:find("^special") then
        wins[#wins + 1] = {
          addr = c.address, class = c.class or "", title = c.title or "", ws = ws, monitor = c.monitor or 0,
          value = math.floor((opacity[c.address] or 1) * 100 + 0.5),
        }
      end
    end
    table.sort(wins, function(a, b)
      if a.monitor ~= b.monitor then return a.monitor < b.monitor end
      if a.ws ~= b.ws then return a.ws < b.ws end
      return a.addr < b.addr
    end)
    s.windows = wins
  end)
end

-- Hyprland nao tem brilho por janela; a opacidade e o mais perto disso (sobre o fundo escuro e com blur,
-- a janela escurece). Ativa e inativa juntas, senao o valor some quando a janela perde o foco
local function setWindowLevel(w, v)
  -- o endereco vai dentro de codigo Lua: so hex, nada mais passa
  if not w.addr:match("^0x%x+$") then return end
  if s.winOrig[w.addr] == nil then s.winOrig[w.addr] = w.value end
  w.value = v
  local code = ""
  for _, prop in ipairs({ "opacity", "opacity_inactive" }) do
    code ..= string.format("hl.dispatch(hl.dsp.window.set_prop({ window = 'address:%s', prop = '%s', value = '%.2f' })) ",
      w.addr, prop, v / 100)
  end
  noctalia.runAsync({ "hyprctl", "eval", code })
end

local function refreshDisplay()
  refreshMonitors()
  refreshWindows()
end

local function refreshView()
  if view == "home" then refreshHome(); refreshClock()
    if ticks == 0 then refreshMonitors() end
  elseif view == "display" then refreshDisplay()
  elseif view == "audio" then refreshAudio()
  elseif view == "network" then refreshNetwork()
  elseif view == "bluetooth" then refreshBluetooth()
  elseif view == "notifications" then refreshNotifications()
  elseif view == "media" then refreshMedia()
  elseif view == "power" then refreshPower()
  elseif view == "calendar" then refreshCalendar() end
end

local REFRESH_EVERY = { home = 2, audio = 2, network = 6, bluetooth = 5, notifications = 5, media = 1, power = 5, calendar = 60, display = 4 }

-- Uma amostra por tick (nao por render, que tambem roda em cliques).
-- Historico vazio comeca como linha reta no valor atual, em vez de grafico vazio
local function sampleCpu()
  local stats = noctalia.systemStats() or {}
  local v = clamp01((stats.cpu and stats.cpu.usagePercent or 0) / 100)
  if #cpuHistory == 0 then
    for _ = 1, HISTORY - 1 do table.insert(cpuHistory, v) end
  end
  table.insert(cpuHistory, v)
  while #cpuHistory > HISTORY do table.remove(cpuHistory, 1) end
end

-- ---------- Componentes ----------

local function surface(make, props, children)
  props.fill = props.fill or TILE
  props.border = props.border or EDGE
  props.borderWidth = props.borderWidth or 1
  props.radius = props.radius or 20
  return make(props, children)
end

local function muted(text, size)
  return ui.label({ text = text, fontSize = size or 11, color = "on_surface_variant", maxLines = 1 })
end

local function heading(text)
  return ui.label({ text = text, fontSize = 13, fontWeight = "bold", maxLines = 1, flexGrow = 1 })
end

-- Circulo de icone: acento quando ligado, vidro quando desligado
local function orb(glyph, on, handler, size)
  size = size or 34
  return ui.row({
    width = size, height = size, radius = size / 2, align = "center", justify = "center",
    fill = on and ACCENT or TILE_RAISED, onClick = handler,
  }, {
    ui.glyph({ name = glyph, size = math.floor(size * 0.47), color = on and ON_ACCENT or "on_surface" }),
  })
end

-- Tile da Central: o circulo liga e desliga, o texto abre o detalhe
local function tile(glyph, name, detail, on, onToggle, target)
  return surface(ui.row, { align = "center", gap = 10, padding = 10, flexGrow = 1, radius = 18 }, {
    orb(glyph, on, onToggle),
    ui.row({ flexGrow = 1, align = "center", onClick = function() if target then setView(target) end end }, {
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = name, fontSize = 13, fontWeight = "bold", maxLines = 1 }),
        muted(detail),
      }),
      target and ui.glyph({ name = "chevron-right", size = 14, color = "on_surface_variant" }) or ui.row({}, {}),
    }),
  })
end

local function header(text, right)
  return ui.row({ align = "center", gap = 6 }, {
    ui.button({ glyph = "chevron-left", variant = "ghost", tooltip = "Voltar", onClick = function() setView("home") end }),
    ui.label({ text = text, fontSize = 20, fontWeight = "bold", flexGrow = 1 }),
    right or ui.spacer({ width = 0 }),
  })
end

local function section(text, child)
  return ui.column({ gap = 6 }, { ui.row({ paddingH = 4 }, { muted(text, 12) }), child })
end

-- Lista agrupada no estilo iOS: um vidro so, linhas separadas por fio
local function group(rows)
  local children = {}
  for i, r in ipairs(rows) do
    if i > 1 then children[#children + 1] = ui.separator({ thickness = 1, color = "#ffffff14", spacing = 0 }) end
    children[#children + 1] = r
  end
  return surface(ui.column, { gap = 0, paddingH = 12, paddingV = 2, radius = 18 }, children)
end

local function listRow(glyph, text, sub, active, right, handler)
  return ui.row({ align = "center", gap = 10, paddingV = 9, onClick = handler }, {
    ui.glyph({ name = glyph, size = 16, color = active and ACCENT or "on_surface_variant" }),
    ui.column({ gap = 1, flexGrow = 1 }, {
      ui.label({ text = text, fontSize = 13, fontWeight = active and "bold" or "medium", maxLines = 1, color = active and ACCENT or "on_surface" }),
      sub and muted(sub) or ui.spacer({ height = 0 }),
    }),
    right or ui.spacer({ width = 0 }),
  })
end

local function segmented(options, current, onPick)
  local segs = {}
  for _, o in ipairs(options) do
    local on = o[1] == current
    segs[#segs + 1] = ui.row({
      flexGrow = 1, align = "center", justify = "center", paddingV = 7, radius = 11,
      fill = on and ACCENT or "#00000000", onClick = function() onPick(o[1]) end,
    }, {
      ui.label({ text = o[2], fontSize = 12, fontWeight = on and "bold" or "medium", color = on and ON_ACCENT or "on_surface" }),
    })
  end
  return surface(ui.row, { gap = 2, padding = 3, radius = 14 }, segs)
end

local function empty(text)
  return surface(ui.row, { align = "center", justify = "center", padding = 24, radius = 18 }, { muted(text, 12) })
end

-- O scroll ocupa o que sobra do painel (altura fixa nao e respeitada e vaza pela borda).
-- A chave muda com o conteudo (`sig`) para o scroll ser recriado e remedido
local function listBox(items, sig)
  return ui.scroll({ gap = 10, flexGrow = 1, key = `{view}-{sig or #items}` }, items)
end

local function sliderRow(glyph, value, isMuted, onValue, onMute)
  return ui.row({ align = "center", gap = 8 }, {
    ui.button({ glyph = isMuted and (glyph .. "-off") or glyph, variant = "ghost", onClick = onMute }),
    ui.slider({
      min = 0, max = 100, step = 1, value = value, flexGrow = 1,
      onChange = function(v)
        holdUntil = os.clock() + 1.2
        onValue(math.floor(v + 0.5))
      end,
    }),
    ui.label({ text = `{value}%`, fontSize = 12, fontWeight = "bold", width = 34, textAlign = "right" }),
  })
end

local function setVolume(v)
  s.volume = v
  noctalia.runAsync(`wpctl set-volume @DEFAULT_AUDIO_SINK@ {v}%`)
end

-- Notebook: backlight. Desktop: todos os monitores DDC juntos (cada um na tela Tela)
local function setBrightness(v)
  if s.brightness then
    s.brightness = math.max(v, 1)
    noctalia.runAsync({ "brightnessctl", "-q", "-c", "backlight", "set", `{s.brightness}%` })
    return
  end
  for _, m in ipairs(s.monitors or {}) do setMonitor(m, v) end
end

local function homeBrightness()
  if s.brightness then return s.brightness end
  local m = s.monitors and s.monitors[1]
  return m and m.value
end

local function togglePlay()
  local m = s.media
  if not m or not s.player then return end
  m.status = m.status == "Playing" and "Paused" or "Playing"
  noctalia.runAsync({ "playerctl", "-p", s.player, "play-pause" })
  render()
end

local function artwork(size, radius)
  if s.artPath then return ui.image({ path = s.artPath, width = size, height = size, radius = radius, fit = "cover" }) end
  return ui.row({ width = size, height = size, radius = radius, fill = TILE_RAISED, align = "center", justify = "center" }, {
    ui.glyph({ name = "music", size = math.floor(size * 0.4), color = "on_surface_variant" }),
  })
end

local function transport(size)
  local playing = s.media and s.media.status == "Playing"
  return ui.row({ gap = 4, align = "center", justify = "center" }, {
    ui.button({ glyph = "player-skip-back", variant = "ghost", controlSize = size, onClick = function() noctalia.runAsync({ "playerctl", "-p", s.player, "previous" }) end }),
    ui.button({ glyph = playing and "player-pause" or "player-play", variant = "primary", controlSize = size, onClick = togglePlay }),
    ui.button({ glyph = "player-skip-forward", variant = "ghost", controlSize = size, onClick = function() noctalia.runAsync({ "playerctl", "-p", s.player, "next" }) end }),
  })
end

-- ---------- Inicio ----------

local function mediaTile()
  local open = function() setView("media") end
  local m = s.media
  if not m then
    return surface(ui.row, { width = 230, align = "center", gap = 10, padding = 12, radius = 18, onClick = open }, {
      orb("music", false, open),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = "Nada tocando", fontSize = 13, fontWeight = "bold" }),
        muted("Abrir mídia"),
      }),
    })
  end
  return surface(ui.column, { width = 230, gap = 8, padding = 12, radius = 18 }, {
    ui.row({ gap = 10, align = "center", onClick = open }, {
      artwork(52, 12),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = m.title, fontSize = 13, fontWeight = "bold", maxLines = 1 }),
        muted(m.artist ~= "" and m.artist or playerLabel(s.player or "")),
      }),
    }),
    transport("sm"),
  })
end

local function mini(label, value, fraction)
  return ui.column({ gap = 4, flexGrow = 1 }, {
    ui.row({ align = "center", gap = 4 }, {
      ui.label({ text = label, fontSize = 11, color = "on_surface_variant", flexGrow = 1 }),
      ui.label({ text = value, fontSize = 11, fontWeight = "bold" }),
    }),
    ui.progress({ progress = clamp01(fraction), fill = fraction > 0.85 and ROSE or ACCENT, track = TRACK, radius = 2, height = 4 }),
  })
end

local function homeView()
  local stats = noctalia.systemStats() or {}
  local usage = stats.cpu and stats.cpu.usagePercent or 0
  local cpu, ram, gpu = stats.cpu or {}, stats.ram or {}, stats.gpu or {}
  local vramFraction = gpu.vramTotalBytes and gpu.vramTotalBytes > 0 and (gpu.vramUsedBytes or 0) / gpu.vramTotalBytes or 0
  local function gib(b) return b and string.format("%.1f", b / 1073741824) or "--" end
  local function deg(v) return v and string.format("%.0f°", v) or "--" end
  local name = s.fullname ~= "" and (s.fullname:match("^(%S+)") or s.fullname) or s.user

  local sliders = {}
  if s.volume then sliders[#sliders + 1] = sliderRow("volume", s.volume, s.muted, setVolume, "onMute") end
  -- o sol abre a tela Tela (brilho por monitor e por janela)
  local bright = homeBrightness()
  if bright then sliders[#sliders + 1] = sliderRow("sun", bright, false, setBrightness, function() setView("display") end) end

  return ui.column({ gap = 12 }, {
    ui.row({ align = "center", gap = 14 }, {
      ui.label({ text = s.time, fontSize = 34, fontWeight = "bold" }),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = s.date, fontSize = 13, fontWeight = "medium", maxLines = 1 }),
        muted(`{name}  ·  {s.host}  ·  ligado há {s.uptime}`),
      }),
      ui.row({ gap = 6, align = "center" }, {
        orb("sun", false, function() setView("display") end, 30),
        orb("calendar", false, function() setView("calendar") end, 30),
        orb("bell", false, function() setView("notifications") end, 30),
        orb("power", false, function() setView("power") end, 30),
        orb("settings", false, "onSettings", 30),
      }),
    }),
    ui.row({ gap = 10, align = "start" }, {
      ui.column({ gap = 10, flexGrow = 1 }, {
        ui.row({ gap = 10 }, {
          tile("wifi", "Wi-Fi", s.wifi and (s.ssid ~= "" and s.ssid or "Ligado") or "Desligado", s.wifi, "onWifi", "network"),
          tile("bluetooth", "Bluetooth", s.bluetooth and "Ligado" or "Desligado", s.bluetooth, "onBluetooth", "bluetooth"),
        }),
        ui.row({ gap = 10 }, {
          tile("bell-off", "Silêncio", s.dnd and "Ativado" or "Desativado", s.dnd, "onDnd", "notifications"),
          tile("gauge", "Energia", PROFILE_LABEL[s.profile] or s.profile, s.profile == "performance", "onProfile", "power"),
        }),
        ui.row({ gap = 10 }, {
          tile("moon", "Luz noturna", s.nightlight and "Ligada" or "Desligada", s.nightlight, "onNight"),
          tile("coffee", "Cafeína", s.caffeine and "Ligada" or "Desligada", s.caffeine, "onCaffeine"),
        }),
      }),
      mediaTile(),
    }),
    ui.row({ gap = 10, align = "start" }, {
      surface(ui.column, { gap = 8, padding = 12, flexGrow = 1, height = BOTTOM_H, radius = 18 }, {
        ui.row({ align = "center" }, {
          heading("Sistema"),
          muted(string.format("CPU %.0f%%  ·  %s", usage, deg(cpu.tempC))),
        }),
        ui.graph({ values = cpuHistory, color = ACCENT, fillOpacity = 0.18, lineWidth = 2, height = 48 }),
        ui.row({ gap = 12 }, {
          mini("RAM", `{gib(ram.usedMb and ram.usedMb * 1048576)} GiB`, (ram.usagePercent or 0) / 100),
          mini("GPU", gpu.usagePercent and string.format("%.0f%%", gpu.usagePercent) or "--", (gpu.usagePercent or 0) / 100),
          mini("VRAM", `{gib(gpu.vramUsedBytes)} GiB`, vramFraction),
        }),
      }),
      surface(ui.column, { width = 230, height = BOTTOM_H, gap = 6, padding = 10, justify = "center", radius = 18 }, {
        ui.row({ align = "center", paddingH = 4 }, {
          heading("Som e tela"),
          ui.button({ glyph = "chevron-right", variant = "ghost", controlSize = "sm", tooltip = "Áudio", onClick = function() setView("audio") end }),
        }),
        table.unpack(sliders),
      }),
    }),
  })
end

-- ---------- Detalhes ----------

local function audioView()
  local sinkRows = {}
  for _, k in ipairs(s.sinks) do
    sinkRows[#sinkRows + 1] = listRow(k.bt and "bluetooth" or "volume", k.label, nil, k.default, nil, function()
      -- troca o padrao e leva junto os apps que ja estao tocando
      holdUntil = os.clock() + 1.2
      local cmd = { "sh", "-c", 'pactl set-default-sink "$1"; for i in $(pactl list short sink-inputs | cut -f1); do pactl move-sink-input "$i" "$1"; done', "sh", k.name }
      for _, o in ipairs(s.sinks) do o.default = o == k end
      noctalia.runAsync(cmd, function() refreshAudio() end)
    end)
  end
  local sourceRows = {}
  for _, k in ipairs(s.sources) do
    sourceRows[#sourceRows + 1] = listRow(k.bt and "bluetooth" or "microphone", k.label, nil, k.default, nil, function()
      holdUntil = os.clock() + 1.2
      local cmd = { "sh", "-c", 'pactl set-default-source "$1"; for i in $(pactl list short source-outputs | cut -f1); do pactl move-source-output "$i" "$1"; done', "sh", k.name }
      for _, o in ipairs(s.sources) do o.default = o == k end
      noctalia.runAsync(cmd, function() refreshAudio() end)
    end)
  end
  local items = {
    section("Dispositivo de saída", #sinkRows > 0 and group(sinkRows) or empty("Nenhuma saída encontrada")),
    section("Dispositivo de entrada", #sourceRows > 0 and group(sourceRows) or empty("Nenhuma entrada encontrada")),
    section("Saída",surface(ui.column, { gap = 4, padding = 10, radius = 18 }, {
      ui.row({ paddingH = 4 }, { ui.label({ text = s.out.name ~= "" and s.out.name or "Sem dispositivo", fontSize = 13, fontWeight = "bold", maxLines = 1 }) }),
      sliderRow("volume", s.out.volume, s.out.muted, function(v)
        s.out.volume = v
        noctalia.runAsync(`wpctl set-volume @DEFAULT_AUDIO_SINK@ {v}%`)
      end, function()
        s.out.muted = not s.out.muted
        noctalia.runAsync("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
      end),
    })),
    section("Entrada", surface(ui.column, { gap = 4, padding = 10, radius = 18 }, {
      ui.row({ paddingH = 4 }, { ui.label({ text = s.inp.name ~= "" and s.inp.name or "Sem dispositivo", fontSize = 13, fontWeight = "bold", maxLines = 1 }) }),
      sliderRow("microphone", s.inp.volume, s.inp.muted, function(v)
        s.inp.volume = v
        noctalia.runAsync(`wpctl set-volume @DEFAULT_AUDIO_SOURCE@ {v}%`)
      end, function()
        s.inp.muted = not s.inp.muted
        noctalia.runAsync("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")
      end),
    })),
  }
  local appRows = {}
  for _, app in ipairs(s.apps) do
    table.insert(appRows, ui.row({ align = "center", gap = 10, paddingV = 6 }, {
      ui.label({ text = app.name, fontSize = 12, fontWeight = "medium", maxLines = 1, width = 110 }),
      ui.slider({
        min = 0, max = 100, step = 1, value = app.volume, flexGrow = 1,
        onChange = function(v)
          holdUntil = os.clock() + 1.2
          app.volume = math.floor(v + 0.5)
          noctalia.runAsync({ "pactl", "set-sink-input-volume", tostring(app.index), `{app.volume}%` })
        end,
      }),
      ui.label({ text = `{app.volume}%`, fontSize = 12, fontWeight = "bold", width = 34, textAlign = "right" }),
    }))
  end
  table.insert(items, section("Apps", #appRows > 0 and group(appRows) or empty("Nenhum app tocando agora")))
  return ui.column({ gap = 10, flexGrow = 1 }, { header("Áudio"), listBox(items, `{#s.apps}-{#s.sinks}-{#s.sources}`) })
end

local function networkView()
  local cur = s.netCurrent
  local items = {}
  if cur then
    table.insert(items, surface(ui.row, { align = "center", gap = 12, padding = 12, radius = 18, fill = ACCENT .. "1f", border = ACCENT .. "55" }, {
      orb("wifi", true, nil, 38),
      ui.column({ gap = 2, flexGrow = 1 }, {
        ui.label({ text = cur.ssid, fontSize = 14, fontWeight = "bold", maxLines = 1 }),
        muted(`{s.ip}  ·  sinal {cur.signal}%  ·  {cur.freq}`),
      }),
      ui.button({ text = "Desconectar", variant = "ghost", controlSize = "sm", onClick = "onNetDisconnect" }),
    }))
  end
  if s.netMsg ~= "" then table.insert(items, ui.label({ text = s.netMsg, fontSize = 11, color = ROSE })) end
  local rows = {}
  for _, n in ipairs(s.networks) do
    if not n.active then
      rows[#rows + 1] = listRow("wifi", n.ssid, nil, false, ui.row({ gap = 8, align = "center" }, {
        n.secure and ui.glyph({ name = "lock", size = 13, color = "on_surface_variant" }) or ui.spacer({ width = 0 }),
        muted(`{n.signal}%`),
      }), function()
        s.netMsg = `Conectando a {n.ssid}…`
        noctalia.runAsync({ "nmcli", "dev", "wifi", "connect", n.ssid }, function(r)
          s.netMsg = r.exitCode == 0 and "" or (n.secure and "Rede nova com senha: conecte pelas configurações." or "Falha ao conectar.")
          refreshNetwork()
        end)
      end)
    end
  end
  table.insert(items, section("Outras redes", #rows > 0 and group(rows) or empty(s.wifi and "Procurando redes…" or "Wi-Fi desligado")))
  local sig = `{#s.networks}-{cur and cur.ssid or ""}-{s.netMsg}-{s.wifi}`
  return ui.column({ gap = 10, flexGrow = 1 }, { header("Wi-Fi", ui.toggle({ checked = s.wifi, onChange = "onWifiToggle" })), listBox(items, sig) })
end

local function bluetoothView()
  local rows, found = {}, {}
  for _, d in ipairs(s.btDevices) do
    if not d.paired then
      found[#found + 1] = listRow("bluetooth", d.name, "Disponível", false, ui.button({
        text = "Parear", variant = "ghost", controlSize = "sm",
        onClick = function()
          noctalia.runAsync({ "sh", "-c", 'bluetoothctl pair "$1" && bluetoothctl trust "$1" && bluetoothctl connect "$1"', "sh", d.mac }, function() refreshBluetooth() end)
        end,
      }))
      continue
    end
    rows[#rows + 1] = listRow("bluetooth", d.name, d.connected and "Conectado" or "Pareado", d.connected, ui.row({ gap = 2, align = "center" }, {
      ui.button({
        text = d.connected and "Desconectar" or "Conectar", variant = "ghost", controlSize = "sm",
        onClick = function()
          noctalia.runAsync({ "bluetoothctl", d.connected and "disconnect" or "connect", d.mac }, function() refreshBluetooth() end)
        end,
      }),
      ui.button({ glyph = "trash", variant = "ghost", controlSize = "sm", tooltip = "Esquecer", onClick = function()
        noctalia.runAsync({ "bluetoothctl", "remove", d.mac }, function() refreshBluetooth() end)
      end }),
    }))
  end
  local scanning = os.time() < s.btScanUntil
  local mine = section("Meus dispositivos", #rows > 0 and group(rows) or empty("Nenhum dispositivo pareado"))
  local others = section("Disponíveis", #found > 0 and group(found) or empty(scanning and "Procurando…" or "Toque em Procurar"))
  local scan = ui.button({ text = scanning and "Procurando…" or "Procurar", variant = "ghost", controlSize = "sm", onClick = "onBtScan" })
  return ui.column({ gap = 10, flexGrow = 1 }, { header("Bluetooth", ui.toggle({ checked = s.bluetooth, onChange = "onBtToggle" })), scan, listBox({ mine, others }, `{#rows}-{#found}-{scanning}`) })
end

local function ago(at)
  local diff = os.time() - at
  if diff < 60 then return "agora" end
  if diff < 3600 then return `há {math.floor(diff / 60)} min` end
  if diff < 86400 then return `há {math.floor(diff / 3600)} h` end
  return `há {math.floor(diff / 86400)} d`
end

local function removeNotif(id)
  local nextList = {}
  for _, n in ipairs(s.notifs) do
    if n.id ~= id then table.insert(nextList, n) end
  end
  s.notifs = nextList
  noctalia.runAsync({ "nava-notifyctl", "remove", tostring(id) })
  render()
end

local function notifIcon(n, isCrit)
  if n.image ~= "" then
    return ui.image({ path = n.image, width = 36, height = 36, radius = 10, fit = "cover" })
  end
  return ui.row({
    width = 36, height = 36, radius = 10, align = "center", justify = "center",
    fill = isCrit and ACCENT or "#ffffff14",
  }, {
    ui.glyph({ name = n.glyph ~= "" and n.glyph or "bell", size = 17, color = isCrit and ON_ACCENT or "on_surface" }),
  })
end

local function glassSegmented(options, current, onPick)
  local segs = {}
  for _, o in ipairs(options) do
    local on = o[1] == current
    segs[#segs + 1] = ui.row({
      flexGrow = 1, align = "center", justify = "center", paddingV = 6, radius = 10,
      fill = on and "#ffffff22" or "#00000000",
      border = on and "#ffffff24" or "#00000000",
      borderWidth = on and 1 or 0,
      onClick = function() onPick(o[1]) end,
    }, {
      ui.label({ text = o[2], fontSize = 12, fontWeight = on and "bold" or "medium", color = on and "on_surface" or "on_surface_variant" }),
    })
  end
  return surface(ui.row, { gap = 3, padding = 3, radius = 13, fill = "#ffffff0a", border = "#ffffff14" }, segs)
end

local function headerPill(glyph, text, active, handler)
  local children = {}
  if glyph then
    children[#children + 1] = ui.glyph({ name = glyph, size = 13, color = active and ON_ACCENT or "on_surface_variant" })
  end
  if text then
    children[#children + 1] = ui.label({
      text = text,
      fontSize = 11,
      fontWeight = active and "bold" or "medium",
      color = active and ON_ACCENT or "on_surface",
    })
  end
  return ui.row({
    gap = 5, paddingH = 11, paddingV = 6, radius = 99, align = "center", justify = "center",
    fill = active and ACCENT or TILE_RAISED,
    border = active and ACCENT or "#ffffff18",
    borderWidth = 1,
    onClick = handler,
  }, children)
end

local function notificationsView()
  local now = os.date("*t")
  local midnight = os.time({ year = now.year, month = now.month, day = now.day, hour = 0, min = 0, sec = 0 })
  local function inTab(at)
    if s.notifTab == "today" then return at >= midnight end
    if s.notifTab == "yesterday" then return at < midnight and at >= midnight - 86400 end
    if s.notifTab == "older" then return at < midnight - 86400 end
    return true
  end
  local items = {}
  local filteredCount = 0
  for _, n in ipairs(s.notifs) do
    if inTab(n.at) then
      filteredCount += 1
      local isCrit = (n.urgency or 1) == 2
      local cardProps = {
        gap = 12, align = "center", paddingH = 12, paddingV = 10, radius = 16,
        fill = "#ffffff0e",
        border = isCrit and (ACCENT .. "44") or "#ffffff18",
      }
      local titleText = n.summary ~= "" and n.summary or n.app
      local metaText = (n.app ~= "" and n.app ~= titleText) and `{n.app} · {ago(n.at)}` or ago(n.at)
      local content = {
        ui.row({ align = "center", gap = 8 }, {
          ui.label({ text = titleText, fontSize = 13, fontWeight = "bold", maxLines = 1, flexGrow = 1 }),
          muted(metaText, 10),
        }),
      }
      if n.body ~= "" then
        content[#content + 1] = ui.label({ text = n.body, fontSize = 12, color = "on_surface_variant", maxLines = 2 })
      end
      table.insert(items, surface(ui.row, cardProps, {
        notifIcon(n, isCrit),
        ui.column({ gap = 2, flexGrow = 1 }, content),
        ui.button({
          glyph = "x",
          variant = "ghost",
          controlSize = "sm",
          tooltip = "Dispensar",
          onClick = function() removeNotif(n.id) end,
        }),
      }))
    end
  end
  if #items == 0 then
    local emptyTitle = s.dnd and "Modo silencioso ativo" or "Tudo em dia"
    local emptySub = s.dnd and "Novas notificações ficam guardadas aqui" or "Sem notificações neste período"
    items = {
      surface(ui.column, { align = "center", justify = "center", padding = 28, gap = 8, radius = 18, fill = "#ffffff0a", border = "#ffffff14" }, {
        ui.row({
          width = 40, height = 40, radius = 20, align = "center", justify = "center",
          fill = s.dnd and ACCENT or TILE_RAISED,
        }, {
          ui.glyph({ name = s.dnd and "bell-off" or "check", size = 18, color = s.dnd and ON_ACCENT or "on_surface_variant" }),
        }),
        ui.label({ text = emptyTitle, fontSize = 13, fontWeight = "bold" }),
        muted(emptySub, 11),
      }),
    }
  end
  local rightChildren = {
    headerPill("bell-off", s.dnd and "Silêncio" or nil, s.dnd, "onDnd"),
  }
  if #s.notifs > 0 then
    rightChildren[#rightChildren + 1] = headerPill(nil, "Limpar", false, "onClearNotifs")
  end
  local right = ui.row({ gap = 6, align = "center" }, rightChildren)
  local tabs = { { "all", "Todas" }, { "today", "Hoje" }, { "yesterday", "Ontem" }, { "older", "Antigas" } }
  return ui.column({ gap = 8, flexGrow = 1 }, {
    header("Notificações", right),
    glassSegmented(tabs, s.notifTab, function(id) s.notifTab = id; render() end),
    ui.scroll({ gap = 7, flexGrow = 1, key = `notif-{s.notifTab}-{filteredCount}-{s.dnd}` }, items),
  })
end

local function playerChips()
  local row = {}
  for _, n in ipairs(s.players or {}) do
    local on = n == s.player
    row[#row + 1] = ui.row({
      paddingH = 12, paddingV = 6, radius = 13, fill = on and ACCENT or TILE_RAISED,
      onClick = function()
        s.player = n
        s.media = nil
        s.artUrl = nil
        s.artPath = nil
        refreshMediaOf(n)
      end,
    }, { ui.label({ text = playerLabel(n), fontSize = 12, fontWeight = on and "bold" or "medium", color = on and ON_ACCENT or "on_surface" }) })
  end
  return ui.row({ gap = 6 }, row)
end

local function mediaView()
  local m = s.media
  if not m then
    return ui.column({ gap = 10 }, { header("Mídia"), playerChips(), empty("Nada tocando agora") })
  end
  local function fmt(sec) return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60)) end
  return ui.column({ gap = 10 }, {
    header("Mídia"),
    playerChips(),
    surface(ui.row, { gap = 18, align = "center", padding = 16, radius = 24 }, {
      artwork(170, 18),
      ui.column({ gap = 6, flexGrow = 1 }, {
        ui.label({ text = m.title, fontSize = 18, fontWeight = "bold", maxLines = 2 }),
        ui.label({ text = m.artist, fontSize = 13, color = "on_surface_variant", maxLines = 1 }),
        muted(m.album),
        ui.spacer({ height = 6 }),
        ui.progress({ progress = m.length > 0 and clamp01(m.position / m.length) or 0, fill = ACCENT, track = TRACK, radius = 3, height = 5 }),
        ui.row({ align = "center" }, {
          ui.label({ text = fmt(m.position), fontSize = 10, color = "on_surface_variant", flexGrow = 1 }),
          muted(fmt(m.length), 10),
        }),
        transport(nil),
      }),
    }),
  })
end

local function powerView()
  local pct = s.batteryPct
  local low = pct and pct <= 20
  local statusText = (s.batteryStatus == "Charging" and "Carregando") or (s.batteryStatus == "Full" and "Carga completa")
    or (s.batteryStatus == "Discharging" and "Na bateria") or s.batteryStatus
  local sessionActions = {
    { "lock", "Bloquear", "lock" },
    { "logout", "Sair", "logout" },
    { "lock_and_suspend", "Suspender", "moon" },
    { "reboot", "Reiniciar", "refresh" },
    { "shutdown", "Desligar", "power" },
  }
  local sessionRow = {}
  for _, a in ipairs(sessionActions) do
    sessionRow[#sessionRow + 1] = ui.column({ gap = 6, align = "center", flexGrow = 1 }, {
      orb(a[3], false, function()
        panel.close()
        noctalia.runAsync("noctalia msg session " .. a[1])
      end, 46),
      muted(a[2]),
    })
  end
  local profiles = {}
  for _, p in ipairs(PROFILES) do profiles[#profiles + 1] = { p, PROFILE_LABEL[p] } end
  return ui.column({ gap = 12 }, {
    header("Energia"),
    surface(ui.row, { align = "center", gap = 14, padding = 14, radius = 18 }, {
      ui.label({ text = pct and `{pct}%` or "--", fontSize = 30, fontWeight = "bold", color = low and ROSE or "on_surface" }),
      ui.column({ gap = 6, flexGrow = 1 }, {
        ui.label({ text = statusText ~= "" and statusText or "Bateria", fontSize = 13, fontWeight = "medium" }),
        ui.progress({ progress = (pct or 0) / 100, fill = low and ROSE or (s.batteryStatus == "Charging" and SAGE or ACCENT), track = TRACK, radius = 3, height = 6 }),
      }),
    }),
    section("Modo de energia", segmented(profiles, s.profile, function(p)
      s.profile = p
      noctalia.runAsync("powerprofilesctl set " .. p)
      render()
    end)),
    section("Sessão", ui.row({ gap = 6, paddingV = 4 }, sessionRow)),
  })
end

local WEEKDAYS = { "D", "S", "T", "Q", "Q", "S", "S" }
-- Largura fixa por dia: com flexGrow as colunas variam com o texto e a grade entorta
local CELL = 40
local GCAL = (noctalia.getenv("HOME") or "") .. "/.config/noctalia/plugins/hub/gcal.py"

local function daysIn(year, month)
  if month == 2 then return (year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)) and 29 or 28 end
  return ({ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 })[month]
end

-- Eventos do Google Calendar via gcal.py (endereco iCal secreto em ~/.config/noctalia/gcal.urls).
-- /usr/bin/python3: as bibliotecas vem do pacman, e o PATH pode ter o python do miniconda antes
refreshCalendar = function()
  local y, m = s.calYear, s.calMonth
  sh(`test -f "$HOME/.config/noctalia/gcal.urls" || \{ echo NOURLS; exit 0; }; /usr/bin/python3 "{GCAL}" {y} {m} 2>/dev/null`, function(out, code)
    if y ~= s.calYear or m ~= s.calMonth then return end
    if trim(out) == "NOURLS" then
      s.calEvents, s.calStatus = {}, "Google Calendar não conectado"
      return
    end
    if code ~= 0 then
      s.calStatus = "Erro ao ler a agenda"
      return
    end
    local byDay, warning = {}, ""
    for line in out:gmatch("[^\n]+") do
      local e = noctalia.json.decode(line)
      if type(e) == "table" and e.warning then warning = e.warning end
      if type(e) == "table" and e.date then
        local d = tonumber(e.date:sub(9, 10))
        byDay[d] = byDay[d] or {}
        table.insert(byDay[d], e)
      end
    end
    s.calEvents, s.calStatus = byDay, warning
  end)
end

local function shiftMonth(delta)
  local m = s.calMonth + delta
  s.calYear += math.floor((m - 1) / 12)
  s.calMonth = (m - 1) % 12 + 1
  s.calSel, s.calEvents = 1, {}
  refreshCalendar()
  render()
end

local function calendarView()
  local now = os.date("*t")
  local y, m = s.calYear, s.calMonth
  local first = os.date("*t", os.time({ year = y, month = m, day = 1, hour = 12 })).wday
  local total = daysIn(y, m)
  local events = s.calEvents or {}

  local function cell(d)
    local today = d and y == now.year and m == now.month and d == now.day
    local selected = d and d == s.calSel
    local wday = d and (first + d - 2) % 7 + 1
    local color = today and ON_ACCENT or ((wday == 1 or wday == 7) and "on_surface_variant" or "on_surface")
    return ui.column({ width = CELL, height = 34, align = "center", gap = 1, onClick = d and function() s.calSel = d; render() end or nil }, {
      ui.row({
        width = 28, height = 28, radius = 14, align = "center", justify = "center",
        fill = today and ACCENT or (selected and TILE_RAISED or "#00000000"),
      }, {
        ui.label({ text = d and tostring(d) or "", fontSize = 12, fontWeight = (today or selected) and "bold" or "medium", color = color }),
      }),
      ui.row({ width = 4, height = 4, radius = 2, fill = d and events[d] and ACCENT or "#00000000" }, {}),
    })
  end

  local head = {}
  for _, w in ipairs(WEEKDAYS) do head[#head + 1] = ui.row({ width = CELL, justify = "center" }, { muted(w, 11) }) end
  local weeks = { ui.row({ gap = 2 }, head) }
  local d = 2 - first
  while d <= total do
    local row = {}
    for _ = 1, 7 do
      row[#row + 1] = cell(d >= 1 and d <= total and d or nil)
      d += 1
    end
    weeks[#weeks + 1] = ui.row({ gap = 2 }, row)
  end

  local sel = s.calSel
  local selWday = (first + sel - 2) % 7 + 1
  local dayTitle = (y == now.year and m == now.month and sel == now.day) and "Hoje" or `{DAYS[selWday]}, {sel}`
  local rows = {}
  for _, e in ipairs(events[sel] or {}) do
    rows[#rows + 1] = listRow("calendar-event", e.title, e.time ~= "" and e.time or "Dia inteiro", false)
  end
  local agenda = #rows > 0 and group(rows) or empty(s.calStatus ~= "" and s.calStatus or "Nada marcado")

  local month = MONTHS[m]:sub(1, 1):upper() .. MONTHS[m]:sub(2)
  local right = ui.row({ gap = 2, align = "center" }, {
    (y ~= now.year or m ~= now.month) and ui.button({ text = "Hoje", variant = "ghost", controlSize = "sm", onClick = function()
      s.calYear, s.calMonth = now.year, now.month
      shiftMonth(0)
      s.calSel = now.day
      render()
    end }) or ui.spacer({ width = 0 }),
    ui.button({ glyph = "chevron-up", variant = "ghost", controlSize = "sm", tooltip = "Mês anterior", onClick = function() shiftMonth(-1) end }),
    ui.button({ glyph = "chevron-down", variant = "ghost", controlSize = "sm", tooltip = "Próximo mês", onClick = function() shiftMonth(1) end }),
  })
  -- Aviso so entra quando existe: um spacer aqui dividiria a altura com a lista
  local side = { ui.row({ paddingH = 4 }, { heading(dayTitle) }) }
  if #rows > 0 and s.calStatus ~= "" then side[#side + 1] = muted(s.calStatus, 11) end
  side[#side + 1] = listBox({ agenda }, `{y}-{m}-{sel}-{#rows}-{s.calStatus}`)
  return ui.column({ gap = 10, flexGrow = 1 }, {
    header(`{month} de {y}`, right),
    ui.row({ gap = 12, align = "start", flexGrow = 1 }, {
      -- A chave muda com o mes: 5 ou 6 semanas, sem reaproveitar linhas da grade anterior
      surface(ui.column, { gap = 2, padding = 10, radius = 18, key = `cal-{y}-{m}` }, weeks),
      ui.column({ gap = 6, flexGrow = 1 }, side),
    }),
  })
end

local function displayView()
  local items = {}
  local monitorRows = {}
  for _, m in ipairs(s.monitors or {}) do
    if m.value then
      monitorRows[#monitorRows + 1] = ui.column({ gap = 2, paddingV = 6 }, {
        ui.row({ paddingH = 4 }, { ui.label({ text = m.name, fontSize = 13, fontWeight = "bold", maxLines = 1 }) }),
        sliderRow("sun", m.value, false, function(v) setMonitor(m, v) end, nil),
      })
    end
  end
  if s.brightness then
    monitorRows[#monitorRows + 1] = sliderRow("sun", s.brightness, false, setBrightness, nil)
  end
  table.insert(items, section("Monitores", #monitorRows > 0 and group(monitorRows)
    or empty(s.monitors and #s.monitors == 0 and "Nenhum monitor com DDC/CI" or "Lendo monitores…")))

  local winRows = {}
  for _, w in ipairs(s.windows) do
    local orig = s.winOrig[w.addr]
    local changed = orig ~= nil and orig ~= w.value
    winRows[#winRows + 1] = ui.row({ align = "center", gap = 10, paddingV = 6 }, {
      ui.column({ gap = 1, width = 150 }, {
        ui.label({ text = playerLabel(w.class ~= "" and w.class or "janela"), fontSize = 12, fontWeight = "bold", maxLines = 1 }),
        muted(w.title, 10),
      }),
      ui.slider({
        min = 10, max = 100, step = 1, value = w.value, flexGrow = 1,
        onChange = function(v)
          holdUntil = os.clock() + 1.2
          setWindowLevel(w, math.floor(v + 0.5))
        end,
      }),
      ui.label({ text = `{w.value}%`, fontSize = 12, fontWeight = "bold", width = 34, textAlign = "right" }),
      changed and ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Restaurar", onClick = function()
        setWindowLevel(w, orig)
        s.winOrig[w.addr] = nil
        render()
      end }) or ui.spacer({ width = 28 }),
    })
  end
  table.insert(items, section("Janelas", #winRows > 0 and group(winRows) or empty("Nenhuma janela aberta")))
  local mon = 0
  for _, m in ipairs(s.monitors or {}) do if m.value then mon += 1 end end
  return ui.column({ gap = 10, flexGrow = 1 }, { header("Tela"), listBox(items, `{mon}-{#s.windows}`) })
end

local BUILDERS = {
  home = homeView, audio = audioView, network = networkView, bluetooth = bluetoothView,
  notifications = notificationsView, media = mediaView, power = powerView, calendar = calendarView,
  display = displayView,
}

-- A chave por tela recria a arvore na troca; sem ela o Noctalia reaproveita nos da tela
-- anterior e herda fill, borda e altura que a tela nova nao define (molduras fantasmas, conteudo vazando)
render = function()
  panel.render(ui.column({ padding = 16, flexGrow = 1, key = view }, { (BUILDERS[view] or homeView)() }))
end

local function calendarToday()
  local t = os.date("*t")
  s.calYear, s.calMonth, s.calSel, s.calEvents = t.year, t.month, t.day, {}
end

function setView(id)
  view = id
  if id == "calendar" then calendarToday() end
  ticks = 0
  refreshView()
  render()
end

-- ---------- Acoes ----------

function onWifi()
  s.wifi = not s.wifi
  noctalia.runAsync("nmcli radio wifi " .. (s.wifi and "on" or "off"))
  render()
end

function onWifiToggle(value)
  s.wifi = value == true or value == "true"
  noctalia.runAsync("nmcli radio wifi " .. (s.wifi and "on" or "off"))
end

function onNetDisconnect()
  noctalia.runAsync("nmcli dev disconnect $(nmcli -t -f DEVICE,TYPE dev | awk -F: '$2==\"wifi\"{print $1; exit}')", function() refreshNetwork() end)
end

function onBluetooth()
  s.bluetooth = not s.bluetooth
  noctalia.runAsync("bluetoothctl power " .. (s.bluetooth and "on" or "off"))
  render()
end

function onBtScan()
  if os.time() < s.btScanUntil then return end
  s.btScanUntil = os.time() + 20
  noctalia.runAsync("bluetoothctl --timeout 20 scan on >/dev/null 2>&1")
  render()
end

function onBtToggle(value)
  s.bluetooth = value == true or value == "true"
  noctalia.runAsync("bluetoothctl power " .. (s.bluetooth and "on" or "off"))
end

function onDnd()
  s.dnd = not s.dnd
  noctalia.runAsync({ "nava-notifyctl", "dnd", s.dnd and "on" or "off" })
  render()
end

function onCaffeine()
  s.caffeine = not s.caffeine
  noctalia.runAsync({ "noctalia", "msg", s.caffeine and "caffeine-enable" or "caffeine-disable" })
  render()
end

function onNight()
  s.nightlight = not s.nightlight
  -- ponytail: sem agendamento, so o toggle forcado funciona; estado e local (nao le o noctalia)
  noctalia.runAsync({ "noctalia", "msg", "nightlight-force-toggle" })
  render()
end

function onClearNotifs()
  s.notifs = {}
  noctalia.runAsync({ "nava-notifyctl", "clear-history" })
  render()
end

function onProfile()
  local nextProfile = PROFILES[1]
  for i, name in ipairs(PROFILES) do
    if name == s.profile then nextProfile = PROFILES[i % #PROFILES + 1] end
  end
  s.profile = nextProfile
  noctalia.runAsync("powerprofilesctl set " .. nextProfile)
  render()
end

function onMute()
  s.muted = not s.muted
  noctalia.runAsync("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
  render()
end

function onSettings()
  panel.close()
  noctalia.openSettings()
end

function onOpen(context)
  isOpen = true
  ticks = 0
  holdUntil = 0
  view = "home"
  for _, id in ipairs(VIEWS) do
    if id == context then view = context end
  end
  s.user = noctalia.getenv("USER") or ""
  local host = noctalia.readFile("/etc/hostname")
  s.host = host and trim(host) or ""
  if s.fullname == "" then
    sh("getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1", function(out) s.fullname = trim(out) end)
  end
  calendarToday()
  panel.setWantsSecondTicks(true)
  cpuHistory = {}
  sampleCpu()
  refreshView()
  render()
end

function onClose() isOpen = false end

function update()
  if not isOpen then return end
  ticks += 1
  sampleCpu()
  if os.clock() < holdUntil then return end
  if ticks % (REFRESH_EVERY[view] or 5) == 0 then refreshView() end
  render()
end

local _onOpen = onOpen
function onOpen(...)
  local ok, err = pcall(_onOpen, ...)
  if not ok then noctalia.notifyError("Hub", tostring(err)) end
end

local _update = update
function update(...)
  local ok, err = pcall(_update, ...)
  if not ok then noctalia.notifyError("Hub update", tostring(err)) end
end
