local VERSION = "NeoOS 1.0"
local ROOT_DIR = "/neoos"
local APP_DIR = "/neoos/apps"
local LIB_DIR = "/neoos/lib"
local REPO_DIR = "/neoos/repo"
local DESKTOP_DIR = "/desktop"
local ICON_LAYOUT_FILE = "/neoos/icon_layout.db"

if not term.isColor() then
  term.setBackgroundColor(colors.black)
  term.setTextColor(colors.white)
  term.clear()
  term.setCursorPos(1, 1)
  print("NeoOS requires an Advanced Computer.")
  return
end

local screen = term.current()
local sw, sh = term.getSize()

local theme = {
  desktopA = colors.blue,
  desktopB = colors.blue,
  panel = colors.gray,
  panelText = colors.white,
  start = colors.blue,
  startText = colors.white,
  win = colors.lightGray,
  title = colors.blue,
  titleInactive = colors.gray,
  titleText = colors.white,
  contentText = colors.black,
  border = colors.gray,
  menu = colors.white,
  menuText = colors.black,
  menuSel = colors.lightBlue,
  danger = colors.red,
  warning = colors.orange,
  ok = colors.lime,
}

local running = true
local nextWinId = 1
local focusedId = nil
local windows = {}
local apps = {}
local desktopIcons = {}
local startOpen = false
local dragState = nil
local iconDrag = nil
local lastClick = { key = "", t = 0 }
local monitor = nil
local iconLayout = {}
local toastMessage = ""
local toastUntil = 0
local iconKey
local libCache = {}
local neoNet = nil
local neoCompute = nil

local function clamp(v, minV, maxV)
  if v < minV then return minV end
  if v > maxV then return maxV end
  return v
end

local function truncate(s, len)
  if #s <= len then return s end
  if len <= 3 then return string.sub(s, 1, len) end
  return string.sub(s, 1, len - 3) .. "..."
end

local function ensureDir(path)
  if fs.exists(path) then
    return fs.isDir(path)
  end
  fs.makeDir(path)
  return true
end

local function setToast(msg)
  toastMessage = msg or ""
  toastUntil = os.clock() + 2.2
end

local function loadIconLayout()
  iconLayout = {}
  if not fs.exists(ICON_LAYOUT_FILE) or fs.isDir(ICON_LAYOUT_FILE) then return end
  local h = fs.open(ICON_LAYOUT_FILE, "r")
  if not h then return end
  local raw = h.readAll()
  h.close()
  local data = textutils.unserialize(raw)
  if type(data) == "table" then
    iconLayout = data
  end
end

local function saveIconLayout()
  ensureDir(ROOT_DIR)
  local h = fs.open(ICON_LAYOUT_FILE, "w")
  if not h then return end
  h.write(textutils.serialize(iconLayout))
  h.close()
end

local function rememberIconPosition(ic)
  if not ic then return end
  local key = iconKey and iconKey(ic)
  if not key then return end
  iconLayout[key] = { x = ic.x, y = ic.y }
end

local function fillOn(target, x, y, w, h, bg, ch)
  ch = ch or " "
  target.setBackgroundColor(bg)
  for row = y, y + h - 1 do
    target.setCursorPos(x, row)
    target.write(string.rep(ch, w))
  end
end

local function textOn(target, x, y, s, fg, bg)
  if bg then target.setBackgroundColor(bg) end
  if fg then target.setTextColor(fg) end
  target.setCursorPos(x, y)
  target.write(s)
end

local function hitRect(x, y, rx, ry, rw, rh)
  return x >= rx and x < (rx + rw) and y >= ry and y < (ry + rh)
end

local function getFocusedWindow()
  for i = 1, #windows do
    if windows[i].id == focusedId then
      return windows[i]
    end
  end
  return nil
end

local function bringFront(id)
  for i = 1, #windows do
    if windows[i].id == id then
      local w = table.remove(windows, i)
      table.insert(windows, w)
      focusedId = id
      return
    end
  end
end

local function closeWindow(id)
  for i = 1, #windows do
    if windows[i].id == id then
      local w = windows[i]
      if w.app and w.app.onClose then
        pcall(w.app.onClose, w.state)
      end
      table.remove(windows, i)
      break
    end
  end
  if #windows > 0 then
    focusedId = windows[#windows].id
  else
    focusedId = nil
  end
end

local function toggleMinimize(id)
  for i = 1, #windows do
    local w = windows[i]
    if w.id == id then
      w.minimized = not w.minimized
      if w.minimized and focusedId == id then
        focusedId = nil
      else
        focusedId = id
        bringFront(id)
      end
      return
    end
  end
end

local function toggleMaximize(id)
  for i = 1, #windows do
    local w = windows[i]
    if w.id == id then
      if not w.maximized then
        w.restore = { x = w.x, y = w.y, w = w.w, h = w.h }
        w.x = 1
        w.y = 1
        w.w = sw
        w.h = sh - 1
        w.maximized = true
      else
        if w.restore then
          w.x = w.restore.x
          w.y = w.restore.y
          w.w = w.restore.w
          w.h = w.restore.h
        end
        w.maximized = false
      end
      focusedId = id
      bringFront(id)
      return
    end
  end
end

local function topWindowAt(x, y)
  for i = #windows, 1, -1 do
    local w = windows[i]
    if not w.minimized and hitRect(x, y, w.x, w.y, w.w, w.h) then
      return w
    end
  end
  return nil
end

local function detectMonitor()
  local names = peripheral.getNames()
  for i = 1, #names do
    local n = names[i]
    if peripheral.getType(n) == "monitor" then
      local m = peripheral.wrap(n)
      if m then
        pcall(function() m.setTextScale(0.5) end)
        local mw, mh = m.getSize()
        monitor = { side = n, dev = m, w = mw, h = mh }
        return
      end
    end
  end
  monitor = nil
end

local function ensureSystemLayout()
  ensureDir(ROOT_DIR)
  ensureDir(APP_DIR)
  ensureDir(LIB_DIR)
  ensureDir(REPO_DIR)
  ensureDir(DESKTOP_DIR)
end

local function loadNeoLib(name)
  if type(name) ~= "string" or name == "" then
    return nil, "invalid library name"
  end
  if libCache[name] ~= nil then
    return libCache[name]
  end

  local path = fs.combine(LIB_DIR, name .. ".lua")
  if not fs.exists(path) or fs.isDir(path) then
    return nil, "library not found: " .. name
  end

  local chunk, err = loadfile(path)
  if not chunk then
    return nil, "library load failed: " .. tostring(err)
  end

  local ok, result = pcall(chunk)
  if not ok then
    return nil, "library runtime failed: " .. tostring(result)
  end

  if result == nil then result = true end
  libCache[name] = result
  return result
end

local function makeCtx(win, target)
  local cx = win.x + 1
  local cy = win.y + 1
  local cw = win.w - 2
  local ch = win.h - 2

  local ctx = {
    x = cx,
    y = cy,
    w = cw,
    h = ch,
    state = win.state,
    api = win.api,
    window = win,
    term = target,
    focused = (focusedId == win.id),
  }

  ctx.clear = function(bg)
    fillOn(target, cx, cy, cw, ch, bg or theme.win)
  end

  ctx.fill = function(x, y, w, h, bg, ch)
    local ax = cx + x - 1
    local ay = cy + y - 1
    fillOn(target, ax, ay, w, h, bg, ch)
  end

  ctx.text = function(x, y, s, fg, bg)
    local ax = cx + x - 1
    local ay = cy + y - 1
    textOn(target, ax, ay, s, fg, bg)
  end

  ctx.truncate = truncate
  ctx.colors = colors
  ctx.theme = theme

  return ctx
end

local function drawDesktop(target, w, h)
  fillOn(target, 1, 1, w, h - 1, theme.desktopA)
  textOn(target, 2, 2, VERSION, colors.white, theme.desktopA)
  textOn(target, 2, 3, "NeoForge 1.21.1 + ComputerCraft", colors.white, theme.desktopB)
end

local function drawDesktopIcons(target)
  for i = 1, #desktopIcons do
    local ic = desktopIcons[i]
    local bg = colors.lightGray
    fillOn(target, ic.x, ic.y, 3, 3, bg)
    textOn(target, ic.x + 1, ic.y + 1, truncate(ic.icon or "A", 1), colors.black, bg)
    textOn(target, ic.x - 1, ic.y + 3, truncate(ic.label, 8), colors.white, theme.desktopA)
  end
end

local function drawWindow(target, win)
  if win.minimized then return end

  fillOn(target, win.x, win.y, win.w, win.h, theme.win)
  fillOn(target, win.x, win.y, win.w, 1, (focusedId == win.id) and theme.title or theme.titleInactive)
  textOn(target, win.x + 1, win.y, " " .. truncate(win.title, math.max(1, win.w - 12)), theme.titleText, nil)

  local bx = win.x + win.w - 6
  textOn(target, bx, win.y, "_", theme.titleText, theme.warning)
  textOn(target, bx + 2, win.y, (win.maximized and "R" or "[]"), theme.titleText, theme.panel)
  textOn(target, bx + 5, win.y, "X", theme.titleText, theme.danger)

  target.setBackgroundColor(theme.border)
  target.setTextColor(theme.border)
  for row = win.y + 1, win.y + win.h - 1 do
    target.setCursorPos(win.x, row)
    target.write(" ")
    target.setCursorPos(win.x + win.w - 1, row)
    target.write(" ")
  end

  if win.app and win.app.draw then
    local ok, err = pcall(function()
      local ctx = makeCtx(win, target)
      win.app.draw(ctx)
    end)
    if not ok then
      textOn(target, win.x + 2, win.y + 2, "App crash: " .. truncate(tostring(err), win.w - 4), colors.red, theme.win)
    end
  end
end

local function drawTaskbar(target, w, h)
  fillOn(target, 1, h, w, 1, theme.panel)
  textOn(target, 1, h, " Start ", theme.startText, theme.start)

  local x = 9
  for i = 1, #windows do
    local item = windows[i]
    local label = " " .. truncate(item.title, 10) .. " "
    local bg = item.minimized and colors.lightGray or ((item.id == focusedId) and theme.menuSel or colors.gray)
    local fg = colors.black
    if x + #label < w - 9 then
      textOn(target, x, h, label, fg, bg)
      item.taskX = x
      item.taskW = #label
      x = x + #label + 1
    else
      item.taskX = nil
      item.taskW = nil
    end
  end

  local t = textutils.formatTime(os.time(), true)
  textOn(target, w - #t + 1, h, t, theme.panelText, theme.panel)

  if toastMessage ~= "" and os.clock() <= toastUntil then
    local room = math.max(0, w - 22 - #t)
    if room > 4 then
      textOn(target, 11, h, truncate(toastMessage, room), colors.black, colors.lightGray)
    end
  end
end

local function startItems()
  local out = {}
  for _, app in pairs(apps) do
    if not app.hidden then
      table.insert(out, { kind = "app", id = app.id, label = app.name })
    end
  end
  table.sort(out, function(a, b) return a.label < b.label end)
  table.insert(out, { kind = "sep", label = "-" })
  table.insert(out, { kind = "sys", id = "detect_monitor", label = "Refresh Monitor" })
  table.insert(out, { kind = "sys", id = "reboot", label = "Reboot" })
  table.insert(out, { kind = "sys", id = "shutdown", label = "Shutdown" })
  return out
end

local function drawStartMenu(target)
  if not startOpen then return end
  local items = startItems()
  local mw = 24
  local mh = #items + 2
  local mx = 1
  local my = sh - mh
  fillOn(target, mx, my, mw, mh, theme.menu)
  textOn(target, mx + 1, my, " NeoOS Menu", theme.menuText, theme.menu)
  for i = 1, #items do
    textOn(target, mx + 2, my + i, truncate(items[i].label, mw - 3), theme.menuText, theme.menu)
  end
end

local function drawMonitorView()
  if not monitor then return end
  local m = monitor.dev
  local mw, mh = monitor.w, monitor.h
  fillOn(m, 1, 1, mw, mh, colors.black)
  fillOn(m, 1, 1, mw, 1, theme.title)
  textOn(m, 2, 1, "NeoOS External Panel", colors.white, theme.title)

  textOn(m, 2, 3, "Apps", colors.white, colors.black)
  local y = 4
  local launchMap = {}
  local list = {}
  for _, app in pairs(apps) do
    if not app.hidden then
      table.insert(list, app)
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  for i = 1, #list do
    local a = list[i]
    if y <= mh - 4 then
      textOn(m, 2, y, "[" .. truncate(a.icon or "?", 2) .. "] " .. truncate(a.name, mw - 8), colors.white, colors.black)
      launchMap[y] = a.id
      y = y + 1
    end
  end

  textOn(m, math.floor(mw / 2), 3, "Running", colors.white, colors.black)
  local ry = 4
  local runMap = {}
  for i = #windows, 1, -1 do
    local w = windows[i]
    if ry <= mh - 4 then
      local status = w.minimized and "-" or "+"
      textOn(m, math.floor(mw / 2), ry, status .. " " .. truncate(w.title, mw - math.floor(mw / 2) - 1), colors.white, colors.black)
      runMap[ry] = w.id
      ry = ry + 1
    end
  end

  fillOn(m, 1, mh, mw, 1, theme.panel)
  textOn(m, 2, mh, "Touch left=open app right=focus", colors.white, theme.panel)

  monitor.launchMap = launchMap
  monitor.runMap = runMap
end

local function redraw()
  term.setCursorBlink(false)
  drawDesktop(screen, sw, sh)
  drawDesktopIcons(screen)
  for i = 1, #windows do
    drawWindow(screen, windows[i])
  end
  drawTaskbar(screen, sw, sh)
  drawStartMenu(screen)
  drawMonitorView()
end

local function registerApp(app)
  if app and app.id then
    apps[app.id] = app
  end
end

local function loadApps()
  apps = {}
  if not fs.exists(APP_DIR) then
    return false, "Missing app dir: " .. APP_DIR
  end

  local files = fs.list(APP_DIR)
  for i = 1, #files do
    local fn = files[i]
    if string.sub(fn, -4) == ".lua" then
      local path = fs.combine(APP_DIR, fn)
      local chunk, err = loadfile(path)
      if chunk then
        local ok, app = pcall(chunk)
        if ok and type(app) == "table" and app.id then
          registerApp(app)
        else
          print("Skip app " .. fn .. ": invalid format")
        end
      else
        print("Fail load " .. fn .. ": " .. tostring(err))
      end
    end
  end
  return true
end

local function createWindow(appId, launchData)
  local app = apps[appId]
  if not app then return nil end

  local ww = clamp(app.defaultW or 40, app.minW or 18, sw)
  local wh = clamp(app.defaultH or 12, app.minH or 6, sh - 1)
  local win = {
    id = nextWinId,
    appId = app.id,
    title = app.name,
    x = math.floor((sw - ww) / 2) + 1,
    y = math.floor((sh - 1 - wh) / 2) + 1,
    w = ww,
    h = wh,
    app = app,
    state = {},
    minimized = false,
    maximized = false,
  }
  nextWinId = nextWinId + 1

  local appApi = {
    fs = fs,
    colors = colors,
    keys = keys,
    textutils = textutils,
    os = os,
    shell = shell,
    neo = {
      version = VERSION,
      rootDir = ROOT_DIR,
      appDir = APP_DIR,
      libDir = LIB_DIR,
      repoDir = REPO_DIR,
      net = neoNet,
      compute = neoCompute,
      require = loadNeoLib,
      openApp = function(id, data)
        os.queueEvent("neoos_open_app", id, data)
      end,
      listApps = function()
        local out = {}
        for k, a in pairs(apps) do
          out[#out + 1] = { id = k, name = a.name }
        end
        table.sort(out, function(a, b) return a.name < b.name end)
        return out
      end,
      listProcesses = function()
        local out = {}
        for i = 1, #windows do
          local w = windows[i]
          out[#out + 1] = {
            id = w.id,
            appId = w.appId,
            title = w.title,
            focused = (focusedId == w.id),
            minimized = w.minimized,
            maximized = w.maximized,
          }
        end
        return out
      end,
      focusProcess = function(id)
        bringFront(id)
      end,
      killProcess = function(id)
        closeWindow(id)
      end,
      stats = function()
        return {
          memKB = math.floor(collectgarbage("count")),
          uptime = math.floor(os.clock()),
          computerId = os.getComputerID(),
          label = os.getComputerLabel() or "",
        }
      end,
      emit = function(eventName, ...)
        os.queueEvent(eventName, ...)
      end,
      reloadApps = function()
        os.queueEvent("neoos_reload_apps")
      end,
    }
  }

  win.api = appApi

  if app.init then
    local ok, out = pcall(app.init, appApi, launchData)
    if ok and type(out) == "table" then
      win.state = out
    end
  end

  table.insert(windows, win)
  focusedId = win.id
  return win
end

local function refreshDesktopIcons()
  desktopIcons = {}
  local list = {}
  for _, app in pairs(apps) do
    if not app.hidden then
      table.insert(list, app)
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)

  local desktopFiles = {}
  if fs.exists(DESKTOP_DIR) and fs.isDir(DESKTOP_DIR) then
    desktopFiles = fs.list(DESKTOP_DIR)
    table.sort(desktopFiles)
  end

  local x, y = 3, 6
  local function nextSlot()
    local sx, sy = x, y
    y = y + 6
    if y > sh - 6 then
      y = 6
      x = x + 11
    end
    return sx, sy
  end

  local function addIcon(ic)
    local px, py = nextSlot()
    ic.x = px
    ic.y = py

    local key = iconKey and iconKey(ic)
    local saved = key and iconLayout[key] or nil
    if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
      ic.x = clamp(math.floor(saved.x), 1, math.max(1, sw - 3))
      ic.y = clamp(math.floor(saved.y), 4, math.max(4, sh - 5))
    end

    table.insert(desktopIcons, ic)
  end

  for i = 1, #list do
    addIcon({
      kind = "app",
      appId = list[i].id,
      label = list[i].name,
      icon = list[i].icon or "A",
    })
  end

  for i = 1, #desktopFiles do
    addIcon({
      kind = "file",
      filePath = fs.combine(DESKTOP_DIR, desktopFiles[i]),
      label = desktopFiles[i],
      icon = "F",
    })
  end
end

local function activateStartItemByIndex(idx)
  local items = startItems()
  local item = items[idx]
  if not item then return end
  if item.kind == "app" then
    createWindow(item.id)
  elseif item.kind == "sys" then
    if item.id == "shutdown" then
      running = false
    elseif item.id == "reboot" then
      os.reboot()
    elseif item.id == "detect_monitor" then
      detectMonitor()
    end
  end
end

local function clickTaskbar(x, y)
  if y ~= sh then return false end
  if x >= 1 and x <= 7 then
    startOpen = not startOpen
    return true
  end
  for i = 1, #windows do
    local w = windows[i]
    if w.taskX and x >= w.taskX and x < (w.taskX + w.taskW) then
      if focusedId == w.id and not w.minimized then
        w.minimized = true
        focusedId = nil
      else
        w.minimized = false
        bringFront(w.id)
      end
      return true
    end
  end
  return false
end

iconKey = function(ic)
  if ic.kind == "app" then
    return "app:" .. tostring(ic.appId)
  elseif ic.kind == "file" then
    return "file:" .. tostring(ic.filePath)
  end
  return ic.label or "icon"
end

local function activateDesktopIcon(ic)
  if ic.kind == "app" then
    createWindow(ic.appId)
  elseif ic.kind == "file" then
    createWindow("code", { file = ic.filePath })
  end
end

local function findDesktopIconAt(x, y)
  for i = #desktopIcons, 1, -1 do
    local ic = desktopIcons[i]
    if hitRect(x, y, ic.x, ic.y, 3, 3) or hitRect(x, y, ic.x - 1, ic.y + 3, 8, 1) then
      return ic, i
    end
  end
  return nil, nil
end

local function sendEventToWindow(win, ev)
  if not win.app or not win.app.event then return end
  local ok, err = pcall(function()
    local ctx = makeCtx(win, screen)
    win.app.event(ctx, ev)
  end)
  if not ok then
    win.state.__error = tostring(err)
  end
end

local function handleMouseClick(button, x, y)
  if clickTaskbar(x, y) then return end

  if startOpen then
    local items = startItems()
    local mw = 24
    local mh = #items + 2
    local mx = 1
    local my = sh - mh
    if hitRect(x, y, mx, my, mw, mh) then
      local idx = y - my
      if idx >= 1 and idx <= #items then
        activateStartItemByIndex(idx)
      end
    end
    startOpen = false
    return
  end

  local win = topWindowAt(x, y)
  if win then
    bringFront(win.id)

    local bx = win.x + win.w - 6
    if y == win.y and x == bx then
      toggleMinimize(win.id)
      return
    elseif y == win.y and x >= bx + 2 and x <= bx + 3 then
      toggleMaximize(win.id)
      return
    elseif y == win.y and x == bx + 5 then
      closeWindow(win.id)
      return
    elseif y == win.y and button == 1 and not win.maximized then
      dragState = { id = win.id, dx = x - win.x, dy = y - win.y }
      return
    end

    local lx = x - (win.x + 1) + 1
    local ly = y - (win.y + 1) + 1
    if lx >= 1 and ly >= 1 and lx <= (win.w - 2) and ly <= (win.h - 2) then
      sendEventToWindow(win, {
        type = "mouse_click",
        button = button,
        x = lx,
        y = ly,
      })
    end
  else
    focusedId = nil
    local ic, idx = findDesktopIconAt(x, y)
    if ic and button == 1 then
      iconDrag = {
        idx = idx,
        dx = x - ic.x,
        dy = y - ic.y,
        moved = false,
      }
    end
  end
end

local function handleMonitorTouch(side, x, y)
  if not monitor or monitor.side ~= side then return end
  local mid = math.floor(monitor.w / 2)

  if monitor.launchMap and monitor.launchMap[y] and x < mid then
    createWindow(monitor.launchMap[y])
    return
  end

  if monitor.runMap and monitor.runMap[y] and x >= mid then
    local id = monitor.runMap[y]
    for i = 1, #windows do
      if windows[i].id == id then
        windows[i].minimized = false
        bringFront(id)
        break
      end
    end
  end
end

local function handleKeyboardEvent(ev, p1, p2, p3)
  local fw = getFocusedWindow()
  if not fw then return end
  sendEventToWindow(fw, {
    type = ev,
    p1 = p1,
    p2 = p2,
    p3 = p3,
  })
end

local function forwardRawEventToFocused(ev, p1, p2, p3)
  local fw = getFocusedWindow()
  if not fw then return end
  sendEventToWindow(fw, {
    type = ev,
    p1 = p1,
    p2 = p2,
    p3 = p3,
  })
end

ensureSystemLayout()
loadIconLayout()

do
  local updater = loadNeoLib("updater")
  if updater and updater.autoUpdate then
    local okUpdate, result = pcall(updater.autoUpdate)
    if okUpdate and type(result) == "table" and result.updated then
      term.setBackgroundColor(colors.black)
      term.setTextColor(colors.lime)
      term.clear()
      term.setCursorPos(1, 1)
      print("NeoOS auto-updated to " .. tostring(result.toVersion or "new version"))
      print("Rebooting...")
      sleep(0.8)
      os.reboot()
    elseif okUpdate and type(result) == "table" and result.error then
      setToast("Update check failed")
    end
  end
end

do
  local netLib = loadNeoLib("net")
  if netLib and type(netLib.create) == "function" then
    neoNet = netLib.create({
      id = os.getComputerID(),
      label = os.getComputerLabel(),
    })
    if neoNet and neoNet.open then
      local okNet, errNet = neoNet.open()
      if okNet and neoNet.getIP then
        setToast("Network online: " .. tostring(neoNet.getIP()))
      else
        setToast("Network offline: " .. tostring(errNet))
      end
    end
  else
    setToast("Network library not loaded")
  end
end

do
  local computeLib = loadNeoLib("compute_service")
  if computeLib and type(computeLib.create) == "function" then
    neoCompute = computeLib.create(neoNet)
  end
end

local ok, reason = loadApps()
if not ok then
  term.setBackgroundColor(colors.black)
  term.setTextColor(colors.red)
  term.clear()
  term.setCursorPos(1, 1)
  print("NeoOS boot failed")
  print(reason)
  print("Please create /neoos/apps and place app .lua files.")
  return
end

refreshDesktopIcons()
detectMonitor()
createWindow("about")

while running do
  redraw()
  local ev, p1, p2, p3 = os.pullEvent()

  if neoNet and neoNet.handleEvent then
    pcall(neoNet.handleEvent, neoNet, ev, p1, p2, p3)
  end
  if neoCompute and neoCompute.handleEvent then
    pcall(neoCompute.handleEvent, neoCompute, ev, p1, p2, p3)
  end

  if ev == "mouse_click" then
    handleMouseClick(p1, p2, p3)
  elseif ev == "mouse_drag" then
    if iconDrag then
      local ic = desktopIcons[iconDrag.idx]
      if ic then
        ic.x = clamp(p2 - iconDrag.dx, 1, math.max(1, sw - 3))
        ic.y = clamp(p3 - iconDrag.dy, 4, math.max(4, sh - 5))
        iconDrag.moved = true
      end
    elseif dragState then
      for i = 1, #windows do
        local w = windows[i]
        if w.id == dragState.id and not w.maximized then
          w.x = clamp(p2 - dragState.dx, 1, sw - w.w + 1)
          w.y = clamp(p3 - dragState.dy, 1, sh - w.h)
          break
        end
      end
    end
  elseif ev == "mouse_up" then
    if iconDrag then
      local ic = desktopIcons[iconDrag.idx]
      if ic and not iconDrag.moved then
        local now = os.clock()
        local key = iconKey(ic)
        if lastClick.key == key and (now - lastClick.t) < 0.45 then
          activateDesktopIcon(ic)
        end
        lastClick.key = key
        lastClick.t = now
      end
      iconDrag = nil
    end
    dragState = nil
  elseif ev == "mouse_scroll" then
    local fw = getFocusedWindow()
    if fw then
      sendEventToWindow(fw, { type = "mouse_scroll", dir = p1 })
    end
  elseif ev == "key" or ev == "char" or ev == "paste" then
    handleKeyboardEvent(ev, p1, p2, p3)
  elseif ev == "monitor_touch" then
    handleMonitorTouch(p1, p2, p3)
  elseif ev == "neoos_open_app" then
    if type(p1) == "string" and apps[p1] then
      createWindow(p1, p2)
    end
  elseif ev == "neoos_open_file" then
    if type(p1) == "string" then
      createWindow("code", { file = p1 })
    end
  elseif ev == "neoos_reload_apps" then
    loadApps()
    refreshDesktopIcons()
  elseif ev == "peripheral" or ev == "peripheral_detach" then
    detectMonitor()
    if neoNet and neoNet.open then pcall(neoNet.open, neoNet) end
    refreshDesktopIcons()
  elseif ev == "term_resize" then
    sw, sh = term.getSize()
    for i = 1, #windows do
      local w = windows[i]
      w.x = clamp(w.x, 1, math.max(1, sw - w.w + 1))
      w.y = clamp(w.y, 1, math.max(1, sh - w.h))
      w.w = clamp(w.w, (w.app and w.app.minW) or 18, sw)
      w.h = clamp(w.h, (w.app and w.app.minH) or 6, sh - 1)
    end
    refreshDesktopIcons()
  else
    forwardRawEventToFocused(ev, p1, p2, p3)
  end
end

term.setCursorBlink(false)
term.setBackgroundColor(colors.black)
term.setTextColor(colors.white)
term.clear()
term.setCursorPos(1, 1)
print("NeoOS closed.")
