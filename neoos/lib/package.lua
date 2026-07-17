local PKG_DB = "/neoos/packages.db"
local APP_DIR = "/neoos/apps"
local DEFAULT_REPO_INDEX = "/neoos/repo/index.lua"

local function ensureDir(path)
  if fs.exists(path) then return fs.isDir(path) end
  fs.makeDir(path)
  return true
end

local function loadTableFile(path, fallback)
  if not fs.exists(path) or fs.isDir(path) then return fallback end
  local h = fs.open(path, "r")
  if not h then return fallback end
  local raw = h.readAll()
  h.close()
  local t = textutils.unserialize(raw)
  if type(t) ~= "table" then return fallback end
  return t
end

local function saveTableFile(path, t)
  local h = fs.open(path, "w")
  if not h then return false, "open failed" end
  h.write(textutils.serialize(t))
  h.close()
  return true
end

local function copyTree(src, dst)
  if not fs.exists(src) then return false, "source missing: " .. src end
  if fs.isDir(src) then
    ensureDir(dst)
    local list = fs.list(src)
    for i = 1, #list do
      local n = list[i]
      local ok, err = copyTree(fs.combine(src, n), fs.combine(dst, n))
      if not ok then return false, err end
    end
    return true
  end

  local dir = fs.getDir(dst)
  if dir ~= "" then ensureDir(dir) end
  if fs.exists(dst) then fs.delete(dst) end
  fs.copy(src, dst)
  return true
end

local function loadIndex(indexPath)
  indexPath = indexPath or DEFAULT_REPO_INDEX
  if not fs.exists(indexPath) then return nil, "repo index missing" end

  local chunk, err = loadfile(indexPath)
  if not chunk then return nil, "index load failed: " .. tostring(err) end
  local ok, index = pcall(chunk)
  if not ok then return nil, "index runtime failed: " .. tostring(index) end
  if type(index) ~= "table" then return nil, "index format invalid" end
  return index
end

local function listAvailable(indexPath)
  local index, err = loadIndex(indexPath)
  if not index then return nil, err end
  local out = {}
  for _, pkg in ipairs(index.packages or {}) do
    table.insert(out, pkg)
  end
  table.sort(out, function(a, b)
    return tostring(a.name or a.id) < tostring(b.name or b.id)
  end)
  return out
end

local function listInstalled()
  local db = loadTableFile(PKG_DB, { installed = {} })
  return db.installed
end

local function install(pkgId, indexPath)
  local avail, err = listAvailable(indexPath)
  if not avail then return false, err end

  local selected
  for i = 1, #avail do
    if avail[i].id == pkgId then
      selected = avail[i]
      break
    end
  end
  if not selected then return false, "package not found: " .. tostring(pkgId) end

  local source = selected.source or ("/neoos/repo/apps/" .. selected.id .. ".lua")
  local target = selected.target or (selected.id .. ".lua")
  local dst = fs.combine(APP_DIR, target)

  ensureDir(APP_DIR)
  local ok, cErr = copyTree(source, dst)
  if not ok then return false, cErr end

  local db = loadTableFile(PKG_DB, { installed = {} })
  db.installed[selected.id] = {
    id = selected.id,
    name = selected.name or selected.id,
    version = selected.version or "0.0.0",
    target = target,
    installedAt = os.epoch and os.epoch("utc") or os.time(),
  }
  saveTableFile(PKG_DB, db)
  return true
end

local function uninstall(pkgId)
  local db = loadTableFile(PKG_DB, { installed = {} })
  local meta = db.installed[pkgId]
  if not meta then return false, "not installed" end

  local target = fs.combine(APP_DIR, meta.target or (pkgId .. ".lua"))
  if fs.exists(target) then fs.delete(target) end
  db.installed[pkgId] = nil
  saveTableFile(PKG_DB, db)
  return true
end

return {
  loadIndex = loadIndex,
  listAvailable = listAvailable,
  listInstalled = listInstalled,
  install = install,
  uninstall = uninstall,
}
