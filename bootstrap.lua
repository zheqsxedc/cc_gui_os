local args = { ... }
local base = args[1]
local UPDATE_CFG = "/neoos/update.db"

if not http then
  print("HTTP API unavailable. Enable http in CC config.")
  return
end

if not base or base == "" then
  print("Usage:")
  print("wget run <bootstrap_url> <repo_raw_base_url>")
  print("Example:")
  print("wget run https://example.com/bootstrap.lua https://example.com")
  return
end

if string.sub(base, -1) == "/" then
  base = string.sub(base, 1, -2)
end

local function ensureDir(path)
  if path == "" or path == "/" then return end
  if fs.exists(path) then return end
  fs.makeDir(path)
end

local function fetch(url)
  local h = http.get(url)
  if not h then return nil, "http.get failed: " .. url end
  local body = h.readAll()
  h.close()
  return body
end

local manifestRaw, mErr = fetch(base .. "/manifest.lua")
if not manifestRaw then
  print("Failed to fetch manifest: " .. tostring(mErr))
  return
end

local loader, lErr = load(manifestRaw, "manifest", "t", {})
if not loader then
  print("Manifest parse failed: " .. tostring(lErr))
  return
end

local ok, manifest = pcall(loader)
if not ok or type(manifest) ~= "table" or type(manifest.files) ~= "table" then
  print("Manifest format invalid")
  return
end

print("Installing " .. tostring(manifest.name or "NeoOS") .. " " .. tostring(manifest.version or ""))

for i = 1, #manifest.files do
  local rel = manifest.files[i]
  local url = base .. "/" .. rel
  local data, err = fetch(url)
  if not data then
    print("Failed: " .. rel)
    print(tostring(err))
    return
  end

  local dst = "/" .. rel
  local dir = fs.getDir(dst)
  ensureDir(dir)
  local h = fs.open(dst, "w")
  if not h then
    print("Write failed: " .. dst)
    return
  end
  h.write(data)
  h.close()
  print("OK  " .. rel)
end

do
  ensureDir(fs.getDir(UPDATE_CFG))
  local h = fs.open(UPDATE_CFG, "w")
  if h then
    h.write(textutils.serialize({
      base = base,
      auto = true,
      lastVersion = tostring(manifest.version or "0.0.0"),
      updatedAt = os.epoch and os.epoch("utc") or os.time(),
    }))
    h.close()
    print("OK  /neoos/update.db")
  end
end

print("Install complete. Run: reboot")
