--!nonstrict
-- Bar widget: current Claude Code 5-hour session usage (the same "session"
-- limit shown by `claude`'s /status).

local function isLeap(y)
  return (y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0)
end

local DAYS_IN_MONTH = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

-- Parses an RFC3339 UTC timestamp ("2026-07-29T03:49:59.64Z" or "+00:00")
-- into Unix epoch seconds, without relying on an os.date/os.time library.
local function isoUtcToEpoch(iso)
  if not iso then
    return nil
  end
  local y, mo, d, h, mi, s = iso:match("(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then
    return nil
  end
  y, mo, d, h, mi, s = tonumber(y), tonumber(mo), tonumber(d), tonumber(h), tonumber(mi), tonumber(s)

  local days = 0
  if y >= 1970 then
    for yy = 1970, y - 1 do
      days += isLeap(yy) and 366 or 365
    end
  else
    for yy = y, 1969 do
      days -= isLeap(yy) and 366 or 365
    end
  end
  for m = 1, mo - 1 do
    days += DAYS_IN_MONTH[m]
    if m == 2 and isLeap(y) then
      days += 1
    end
  end
  days += d - 1

  return days * 86400 + h * 3600 + mi * 60 + s
end

local function formatRemaining(epochSeconds)
  if not epochSeconds then
    return "?"
  end
  local diff = epochSeconds - os.time()
  if diff <= 0 then
    return "agora"
  end
  local days = math.floor(diff / 86400)
  local hours = math.floor((diff % 86400) / 3600)
  local mins = math.floor((diff % 3600) / 60)
  if days > 0 then
    return `{days}d {hours}h`
  elseif hours > 0 then
    return `{hours}h {mins}min`
  else
    return `{mins}min`
  end
end

local function render()
  local u = noctalia.state.get("usage")
  local showLabel = noctalia.getConfig("show_label")
  local warnPercent = tonumber(noctalia.getConfig("warn_percent")) or 90

  barWidget.setGlyph("hourglass")

  if not u or (not u.fiveHourPercent and u.error) then
    barWidget.setText("--")
    barWidget.setColor("on_surface")
    barWidget.setGlyphColor("on_surface")
    barWidget.setTooltip(`Claude · sessão (5h): {(u and u.error) or "carregando..."}`)
    return
  end

  local pct = u.fiveHourPercent
  local pctText = pct and `{math.floor(pct + 0.5)}%` or "--"

  if showLabel then
    barWidget.setText(`5h {pctText}`)
  else
    barWidget.setText(pctText)
  end

  local isWarn = pct and pct >= warnPercent
  barWidget.setColor(isWarn and "error" or "on_surface")
  barWidget.setGlyphColor(isWarn and "error" or "on_surface")

  local resetEpoch = isoUtcToEpoch(u.fiveHourResetsAt)
  local tooltip = `Sessão atual (5h): {pctText}, reseta em {formatRemaining(resetEpoch)}`
  if u.rateLimited then
    tooltip = tooltip .. ` · {u.error}`
  end
  barWidget.setTooltip(tooltip)
end

noctalia.state.watch("usage", render)

function update()
  noctalia.setUpdateInterval(15000)
  render()
end

function onClick()
  local u = noctalia.state.get("usage")
  if u and u.error then
    noctalia.notifyError("Claude Usage", u.error)
  else
    render()
  end
end
