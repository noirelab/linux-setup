--!nonstrict
-- Serviço em segundo plano: consulta periodicamente o leitor HID de bateria
-- (mouse MX Master 4 via Logi Bolt e teclado Aula F99 Pro via dongle 2.4G)
-- e publica o resultado em noctalia.state.

local STATE_KEY = "batteries"
local REFRESH_KEY = "refresh_seq"

-- Leituras seguidas sem resposta toleradas antes de mostrar "--".
-- Um mouse em repouso pode falhar uma varredura inteira.
local MAX_MISSES = 3

local HARD_ERRORS = {
  not_found = true,
  permission_denied = true,
  service_unavailable = true,
  stale_reading = true,
}

local polling = false
local slots = {
  mouse = { value = nil, misses = 0 },
  keyboard = { value = nil, misses = 0 },
}

local function pollSeconds()
  local sec = tonumber(noctalia.getConfig("poll_seconds"))
  if not sec or sec ~= sec or sec == math.huge or sec == -math.huge then
    sec = 60
  end
  return math.clamp(sec, 10, 600)
end

local function schedule()
  noctalia.setUpdateInterval(pollSeconds() * 1000)
end

local function merge(slot, value, err)
  if type(value) == "table" and type(value.percent) == "number" then
    slot.value = {
      percent = math.clamp(math.floor(value.percent + 0.5), 0, 100),
      charging = value.charging == true,
    }
    slot.misses = 0
  elseif err and HARD_ERRORS[err] then
    slot.value = nil
    slot.misses = MAX_MISSES + 1
  else
    slot.misses += 1
    if slot.misses > MAX_MISSES then
      slot.value = nil
    end
  end
end

local function publish(mouseErr, keyboardErr)
  noctalia.state.set(STATE_KEY, {
    mouse = slots.mouse.value,
    keyboard = slots.keyboard.value,
    mouseError = mouseErr,
    keyboardError = keyboardErr,
    updatedAtSec = os.time(),
  })
end

local function poll()
  if polling then
    return
  end
  local dir = noctalia.pluginDir()
  if not dir then
    return
  end

  polling = true
  noctalia.runAsync(
    { "/usr/bin/timeout", "15", "/usr/bin/python3", "-I", "-B", dir .. "/read_battery.py" },
    function(r)
      polling = false
      if r.exitCode ~= 0 then
        merge(slots.mouse, nil, nil)
        merge(slots.keyboard, nil, nil)
        publish("read_failed", "read_failed")
        return
      end

      local data = noctalia.json.decode(r.stdout or "")
      if type(data) ~= "table" then
        merge(slots.mouse, nil, nil)
        merge(slots.keyboard, nil, nil)
        publish("invalid_json", "invalid_json")
        return
      end

      merge(slots.mouse, data.mouse, data.mouseError)
      merge(slots.keyboard, data.keyboard, data.keyboardError)
      publish(data.mouseError, data.keyboardError)
    end
  )
end

noctalia.state.watch(REFRESH_KEY, function()
  poll()
end)

function update()
  schedule()
  poll()
end

function onConfigChanged()
  schedule()
  poll()
end
