local function println(msg)
  term.setTextColor(colors.white)
  print(msg)
end

local function ensureDir(path)
  if fs.exists(path) then
    if fs.isDir(path) then return true end
    return false, "Path exists as file: " .. path
  end
  fs.makeDir(path)
  return true
end

local function copyTree(src, dst)
  if not fs.exists(src) then
    return false, "Missing source: " .. src
  end

  if fs.isDir(src) then
    local ok, err = ensureDir(dst)
    if not ok then return false, err end
    local list = fs.list(src)
    for i = 1, #list do
      local name = list[i]
      local okc, errc = copyTree(fs.combine(src, name), fs.combine(dst, name))
      if not okc then return false, errc end
    end
  else
    if fs.exists(dst) then
      fs.delete(dst)
    end
    fs.copy(src, dst)
  end
  return true
end

local running = shell.getRunningProgram() or "install.lua"
local base = fs.getDir(running)
if base == "" then base = "/" end

local srcStartup = fs.combine(base, "startup.lua")
local srcNeoos = fs.combine(base, "neoos")

term.setBackgroundColor(colors.black)
term.clear()
term.setCursorPos(1, 1)
println("NeoOS One-Key Installer")
println("Base: " .. base)

if not fs.exists(srcStartup) then
  term.setTextColor(colors.red)
  print("startup.lua not found near installer")
  return
end

if not fs.exists(srcNeoos) then
  term.setTextColor(colors.red)
  print("neoos folder not found near installer")
  return
end

local backupDir = "/neoos_backup"
if fs.exists("/neoos") then
  if fs.exists(backupDir) then fs.delete(backupDir) end
  fs.copy("/neoos", backupDir)
  println("Backup created: " .. backupDir)
end

if fs.exists("/startup.lua") then
  fs.delete("/startup.lua")
end

if fs.exists("/neoos") then
  fs.delete("/neoos")
end

local ok1, err1 = copyTree(srcStartup, "/startup.lua")
if not ok1 then
  term.setTextColor(colors.red)
  print("Install failed: " .. tostring(err1))
  return
end

local ok2, err2 = copyTree(srcNeoos, "/neoos")
if not ok2 then
  term.setTextColor(colors.red)
  print("Install failed: " .. tostring(err2))
  return
end

term.setTextColor(colors.lime)
print("Install success.")
term.setTextColor(colors.white)
print("Run: reboot")
