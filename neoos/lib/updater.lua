local CONFIG_FILE = "/neoos/update.db"
local LOCAL_MANIFEST = "/manifest.lua"

local updater = {}

local function ensureDir(path)
  if path == "" or path == "/" then return true end
  if fs.exists(path) then return fs.isDir(path) end
  fs.makeDir(path)
  return true
end

local function loadTable(path, fallback)
  if not fs.exists(path) or fs.isDir(path) then return fallback end
  local h = fs.open(path, "r")
  if not h then return fallback end
  local raw = h.readAll()
  h.close()
  local out = textutils.unserialize(raw)
  if type(out) ~= "table" then return fallback end
  return out
end

local function saveTable(path, t)
  ensureDir(fs.getDir(path))
  local h = fs.open(path, "w")
  if not h then return false, "open failed" end
  h.write(textutils.serialize(t))
  h.close()
  return true
end

local function trimSlash(s)
  if not s then return s end
  while #s > 0 and string.sub(s, -1) == "/" do
    s = string.sub(s, 1, -2)
  end
  return s
end

local function fetch(url)
  if not http then return nil, "http unavailable" end
  local h = http.get(url)
  if not h then return nil, "http.get failed: " .. url end
  local body = h.readAll()
  h.close()
  return body
end

local function parseManifest(raw, name)
  local loader, err = load(raw, name or "manifest", "t", {})
  if not loader then return nil, tostring(err) end
  local ok, out = pcall(loader)
  if not ok then return nil, tostring(out) end
  if type(out) ~= "table" or type(out.files) ~= "table" then
    return nil, "manifest format invalid"
  end
  return out
end

local function splitVersion(v)
  local a, b, c = tostring(v or "0.0.0"):match("^(%d+)%.(%d+)%.(%d+)$")
  return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

local function isNewer(remote, current)
  local ra, rb, rc = splitVersion(remote)
  local ca, cb, cc = splitVersion(current)
  if ra ~= ca then return ra > ca end
  if rb ~= cb then return rb > cb end
  return rc > cc
end

local function localManifest()
  if not fs.exists(LOCAL_MANIFEST) then
    return { version = "0.0.0", files = {} }
  end
  local h = fs.open(LOCAL_MANIFEST, "r")
  if not h then return { version = "0.0.0", files = {} } end
  local raw = h.readAll()
  h.close()
  local mf = parseManifest(raw, "local_manifest")
  if not mf then return { version = "0.0.0", files = {} } end
  return mf
end

function updater.getConfig()
  return loadTable(CONFIG_FILE, {})
end

function updater.setChannel(base, auto)
  base = trimSlash(base)
  if type(base) ~= "string" or base == "" then
    return false, "invalid base url"
  end
  local cfg = updater.getConfig()
  cfg.base = base
  if auto ~= nil then cfg.auto = (auto == true) end
  if cfg.auto == nil then cfg.auto = true end
  cfg.updatedAt = os.epoch and os.epoch("utc") or os.time()
  return saveTable(CONFIG_FILE, cfg)
end

function updater.setAuto(enabled)
  local cfg = updater.getConfig()
  cfg.auto = enabled == true
  return saveTable(CONFIG_FILE, cfg)
end

function updater.check()
  local cfg = updater.getConfig()
  local base = trimSlash(cfg.base)
  if not base or base == "" then
    return nil, "update channel not set"
  end

  local raw, err = fetch(base .. "/manifest.lua")
  if not raw then return nil, err end
  local remoteMf, perr = parseManifest(raw, "remote_manifest")
  if not remoteMf then return nil, perr end

  local localMf = localManifest()
  return {
    base = base,
    auto = cfg.auto == true,
    current = tostring(localMf.version or "0.0.0"),
    remote = tostring(remoteMf.version or "0.0.0"),
    hasUpdate = isNewer(remoteMf.version, localMf.version),
    remoteManifest = remoteMf,
  }
end

function updater.apply(info)
  if not info then
    local i, err = updater.check()
    if not i then return false, err end
    info = i
  end

  local mf = info.remoteManifest
  if type(mf) ~= "table" or type(mf.files) ~= "table" then
    return false, "invalid remote manifest"
  end

  local base = trimSlash(info.base)
  if not base then return false, "missing update base" end

  for i = 1, #mf.files do
    local rel = mf.files[i]
    local data, err = fetch(base .. "/" .. rel)
    if not data then return false, "download failed: " .. tostring(rel) .. " - " .. tostring(err) end

    local dst = "/" .. rel
    ensureDir(fs.getDir(dst))
    local h = fs.open(dst, "w")
    if not h then return false, "write failed: " .. tostring(dst) end
    h.write(data)
    h.close()
  end

  local rawManifest, mErr = fetch(base .. "/manifest.lua")
  if rawManifest then
    local h = fs.open(LOCAL_MANIFEST, "w")
    if h then
      h.write(rawManifest)
      h.close()
    end
  elseif mErr then
    return false, "manifest sync failed: " .. tostring(mErr)
  end

  local cfg = updater.getConfig()
  cfg.base = base
  if cfg.auto == nil then cfg.auto = true end
  cfg.lastVersion = tostring(mf.version or "0.0.0")
  cfg.updatedAt = os.epoch and os.epoch("utc") or os.time()
  saveTable(CONFIG_FILE, cfg)

  return true, cfg.lastVersion
end

function updater.autoUpdate()
  local cfg = updater.getConfig()
  if cfg.auto == false then
    return { updated = false, reason = "auto update disabled" }
  end

  local info, err = updater.check()
  if not info then
    return { updated = false, error = err }
  end

  if not info.hasUpdate then
    return { updated = false, current = info.current, remote = info.remote }
  end

  local ok, res = updater.apply(info)
  if not ok then
    return { updated = false, error = res }
  end
  return { updated = true, toVersion = res }
end

return updater
