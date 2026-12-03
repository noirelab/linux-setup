--!nonstrict
-- Headless service: Antigravity CLI (agy) quota. agy keeps its Google OAuth
-- token in the keyring (service=gemini, username=antigravity) and refreshes
-- it only while it runs, so this service refreshes an in-memory copy on 401
-- with agy's own installed-app OAuth client. The keyring is never written.
--
-- retrieveUserQuotaSummary gives the shared 5h/weekly windows of the
-- "Claude and GPT models" group; retrieveUserQuota gives per-model buckets,
-- used here for the 5h reset time and the separate Gemini bucket.

local STATE_KEY = "agy"
local HOST = "https://daily-cloudcode-pa.googleapis.com/v1internal:"
local PROJECT_FILE = "~/.gemini/antigravity-cli/cache/default_project_id.txt"
local BACKOFF_START_SEC = 60
local BACKOFF_MAX_SEC = 900

local backoffSec = 0
local token -- { access = string, expiresAt = epoch }, refreshed in memory only

local function schedule()
  local base = math.max(30, tonumber(noctalia.getConfig("agy_poll_seconds")) or 120)
  noctalia.setUpdateInterval((backoffSec > 0 and backoffSec or base) * 1000)
end

-- Transient failures keep the last known-good numbers.
local function keep(msg)
  local current = noctalia.state.get(STATE_KEY) or {}
  local copy = table.clone(current)
  copy.error = msg
  copy.rateLimited = true
  copy.updatedAtSec = os.time()
  noctalia.state.set(STATE_KEY, copy)
end

local function fail(msg)
  backoffSec = 0
  noctalia.state.set(STATE_KEY, { error = msg, updatedAtSec = os.time() })
  schedule()
end

local function formEncode(value)
  return (value:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", string.byte(c)) end))
end

local function readKeyring(cb)
  noctalia.runAsync({ "secret-tool", "lookup", "service", "gemini", "username", "antigravity" }, function(r)
    local data = r.exitCode == 0 and noctalia.json.decode(r.stdout or "")
    local t = data and data.token
    if not t or not t.refresh_token then
      cb(nil, "sem login, rode agy uma vez")
      return
    end
    cb(t)
  end)
end

-- agy's installed-app OAuth client (the one embedded in agy) stays out of the
-- public dotfiles repo: ~/.config/noctalia/agy-oauth.json holds
-- {"client_id": "...", "client_secret": "..."} (chmod 600).
local function oauthClient()
  local path = noctalia.getConfig("agy_oauth_path")
  if not path or path == "" then
    path = "~/.config/noctalia/agy-oauth.json"
  end
  local contents = noctalia.readFile(path)
  local data = contents and noctalia.json.decode(contents)
  if not data or not data.client_id or not data.client_secret then
    return nil
  end
  return data.client_id, data.client_secret
end

local function refresh(refreshToken, cb)
  local clientId, clientSecret = oauthClient()
  if not clientId then
    cb(nil, "agy-oauth.json ausente")
    return
  end
  noctalia.http({
    url = "https://oauth2.googleapis.com/token",
    method = "POST",
    headers = { "Content-Type: application/x-www-form-urlencoded" },
    body = `client_id={formEncode(clientId)}&client_secret={formEncode(clientSecret)}&grant_type=refresh_token&refresh_token={formEncode(refreshToken)}`,
  }, function(res)
    local body = res.ok and res.status == 200 and noctalia.json.decode(res.body)
    if not body or not body.access_token then
      cb(nil, res.ok and "login expirado, abra o agy" or "erro de rede")
      return
    end
    token = { access = body.access_token, expiresAt = os.time() + (tonumber(body.expires_in) or 3600) - 60 }
    cb(token.access)
  end)
end

local function call(method, access, project, cb)
  noctalia.http({
    url = HOST .. method,
    method = "POST",
    -- Without the agy User-Agent the API answers 403 "no valid license".
    headers = { "Authorization: Bearer " .. access, "Content-Type: application/json", "Accept: application/json", "User-Agent: antigravity" },
    body = noctalia.json.encode(project and { project = project } or {}),
  }, cb)
end

local function percentUsed(remaining)
  return remaining and math.clamp((1 - remaining) * 100, 0, 100) or nil
end

local function publish(summary, quota)
  local five, week
  for _, group in ipairs(summary.groups or {}) do
    for _, b in ipairs(group.buckets or {}) do
      if b.window == "5h" then five = b.remainingFraction or 0 end
      if b.window == "weekly" then week = b.remainingFraction or 0 end
    end
  end
  local fiveReset, gemini, geminiReset
  for _, b in ipairs(quota and quota.buckets or {}) do
    local id = b.modelId or ""
    if not fiveReset and (id:find("^claude") or id:find("^gpt")) then fiveReset = b.resetTime end
    if id:find("^gemini") and (not gemini or (b.remainingFraction or 0) < gemini) then
      gemini = b.remainingFraction or 0
      geminiReset = b.resetTime
    end
  end
  backoffSec = 0
  noctalia.state.set(STATE_KEY, {
    fiveHourPercent = percentUsed(five),
    fiveHourResetsAt = fiveReset,
    sevenDayPercent = percentUsed(week),
    geminiPercent = percentUsed(gemini),
    geminiResetsAt = geminiReset,
    updatedAtSec = os.time(),
  })
  schedule()
end

local function query(access, project, retried)
  call("retrieveUserQuotaSummary", access, project, function(res)
    if not res.ok then keep("erro de rede") return end
    if res.status == 401 and not retried then
      token = nil
      readKeyring(function(t, err)
        if not t then fail(err) return end
        refresh(t.refresh_token, function(fresh, rerr)
          if not fresh then fail(rerr) return end
          query(fresh, project, true)
        end)
      end)
      return
    end
    if res.status == 429 then
      backoffSec = backoffSec == 0 and BACKOFF_START_SEC or math.min(backoffSec * 2, BACKOFF_MAX_SEC)
      keep(`limite de taxa, nova tentativa em {backoffSec}s`)
      schedule()
      return
    end
    if res.status ~= 200 then fail(`HTTP {res.status}`) return end
    local summary = noctalia.json.decode(res.body)
    if not summary then keep("resposta inválida") return end
    -- Per-model buckets only add reset times and Gemini; a failure there still publishes the summary.
    call("retrieveUserQuota", access, project, function(qres)
      publish(summary, qres.ok and qres.status == 200 and noctalia.json.decode(qres.body) or nil)
    end)
  end)
end

local function poll()
  local raw = noctalia.readFile(PROJECT_FILE)
  local project = raw and raw:match("^%s*(%S+)") or nil
  if token and token.expiresAt > os.time() then
    query(token.access, project)
    return
  end
  readKeyring(function(t, err)
    if not t then fail(err) return end
    query(t.access_token, project)
  end)
end

function update()
  schedule()
  poll()
end

function onConfigChanged()
  backoffSec = 0
  schedule()
  poll()
end
