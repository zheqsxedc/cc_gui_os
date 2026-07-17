local sides = { "top", "bottom", "left", "right", "front", "back" }

local function scanDevices()
  local out = {}
  local names = peripheral.getNames()
  table.sort(names)
  for i = 1, #names do
    local n = names[i]
    local t = peripheral.getType(n) or "unknown"
    out[#out + 1] = { name = n, ptype = t }
  end
  return out
end

local function scanMonitors()
  local out = {}
  local names = peripheral.getNames()
  table.sort(names)
  for i = 1, #names do
    local n = names[i]
    if peripheral.getType(n) == "monitor" then
      local item = { name = n }
      local ok, w, h = pcall(peripheral.call, n, "getSize")
      if ok then item.size = tostring(w) .. "x" .. tostring(h) end
      out[#out + 1] = item
    end
  end
  return out
end

local function scanDrives()
  local out = {}
  local names = peripheral.getNames()
  table.sort(names)
  for i = 1, #names do
    local n = names[i]
    if peripheral.getType(n) == "drive" then
      local item = { name = n }
      local ok1, present = pcall(peripheral.call, n, "isDiskPresent")
      if ok1 then item.present = present end
      local ok2, hasData = pcall(peripheral.call, n, "hasData")
      if ok2 then item.hasData = hasData end
      local ok3, mountPath = pcall(peripheral.call, n, "getMountPath")
      if ok3 then item.mountPath = mountPath end
      local ok4, diskLabel = pcall(peripheral.call, n, "getDiskLabel")
      if ok4 then item.diskLabel = diskLabel end
      out[#out + 1] = item
    end
  end
  return out
end

return {
  id = "devmgr",
  name = "Device Manager",
  icon = "D",
  minW = 52,
  minH = 14,
  defaultW = 68,
  defaultH = 20,

  init = function()
    return {
      tab = 1,
      devices = scanDevices(),
      monitors = scanMonitors(),
      drives = scanDrives(),
      selected = 1,
      rsSide = "back",
      rsOut = false,
      pulseTimer = nil,
      status = "F5 refresh, tab click switch pages",
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.white)

    local tabs = {
      { id = 1, label = "Peripherals", x = 1, w = 13 },
      { id = 2, label = "Monitors", x = 15, w = 10 },
      { id = 3, label = "Drives", x = 26, w = 8 },
      { id = 4, label = "Redstone", x = 35, w = 10 },
    }
    for i = 1, #tabs do
      local t = tabs[i]
      local bg = (st.tab == t.id) and colors.lightBlue or colors.lightGray
      ctx.fill(t.x, 1, t.w, 1, bg)
      ctx.text(t.x + 1, 1, t.label, colors.black, bg)
    end

    if st.tab == 1 then
      local listH = ctx.h - 4
      for i = 1, listH do
        local d = st.devices[i]
        local y = i + 2
        local bg = (i == st.selected) and colors.lightBlue or colors.white
        ctx.fill(1, y, ctx.w, 1, bg)
        if d then
          local line = d.name .. " : " .. d.ptype
          ctx.text(2, y, ctx.truncate(line, ctx.w - 2), colors.black, bg)
        end
      end
    elseif st.tab == 2 then
      ctx.text(2, 3, "Connected monitors:", colors.black, colors.white)
      for i = 1, math.min(#st.monitors, ctx.h - 6) do
        local m = st.monitors[i]
        local line = string.format("%s size=%s", m.name, tostring(m.size or "?"))
        ctx.text(3, i + 3, ctx.truncate(line, ctx.w - 3), colors.black, colors.white)
      end
      if #st.monitors == 0 then
        ctx.text(3, 5, "No monitor found", colors.gray, colors.white)
      end
    elseif st.tab == 3 then
      ctx.text(2, 3, "Connected drives:", colors.black, colors.white)
      for i = 1, math.min(#st.drives, ctx.h - 6) do
        local d = st.drives[i]
        local line = string.format("%s present=%s data=%s mount=%s", d.name, tostring(d.present), tostring(d.hasData), tostring(d.mountPath or "-"))
        ctx.text(3, i + 3, ctx.truncate(line, ctx.w - 3), colors.black, colors.white)
      end
      if #st.drives == 0 then
        ctx.text(3, 5, "No drive found", colors.gray, colors.white)
      end
    else
      ctx.text(2, 3, "Current side: " .. st.rsSide, colors.black, colors.white)
      ctx.text(2, 4, "Input state: " .. tostring(redstone.getInput(st.rsSide)), colors.black, colors.white)
      ctx.text(2, 5, "Output state: " .. tostring(st.rsOut), colors.black, colors.white)
      ctx.text(2, 7, "Left/Right change side, Space toggle output, R pulse", colors.black, colors.white)
    end

    ctx.text(1, ctx.h, ctx.truncate(st.status, ctx.w), colors.lightGray, colors.gray)
  end,

  event = function(ctx, ev)
    local st = ctx.state

    local function refreshAll()
      st.devices = scanDevices()
      st.monitors = scanMonitors()
      st.drives = scanDrives()
      st.selected = math.max(1, math.min(st.selected, math.max(1, #st.devices)))
    end

    if ev.type == "mouse_click" then
      if ev.y == 1 then
        if ev.x >= 1 and ev.x <= 13 then st.tab = 1
        elseif ev.x >= 15 and ev.x <= 24 then st.tab = 2
        elseif ev.x >= 26 and ev.x <= 33 then st.tab = 3
        elseif ev.x >= 35 and ev.x <= 44 then st.tab = 4
        end
      end
    elseif ev.type == "key" then
      if ev.p1 == keys.f5 then
        refreshAll()
        st.status = "Devices refreshed"
      elseif st.tab == 1 then
        if ev.p1 == keys.up then
          st.selected = math.max(1, st.selected - 1)
        elseif ev.p1 == keys.down then
          st.selected = math.min(math.max(1, #st.devices), st.selected + 1)
        end
      elseif st.tab == 4 then
        local idx = 1
        for i = 1, #sides do
          if sides[i] == st.rsSide then idx = i break end
        end

        if ev.p1 == keys.left then
          idx = idx - 1
          if idx < 1 then idx = #sides end
          st.rsSide = sides[idx]
        elseif ev.p1 == keys.right then
          idx = idx + 1
          if idx > #sides then idx = 1 end
          st.rsSide = sides[idx]
        elseif ev.p1 == keys.space then
          st.rsOut = not st.rsOut
          redstone.setOutput(st.rsSide, st.rsOut)
          st.status = "Output " .. st.rsSide .. " = " .. tostring(st.rsOut)
        elseif ev.p1 == keys.r then
          redstone.setOutput(st.rsSide, true)
          st.pulseTimer = os.startTimer(0.2)
          st.status = "Pulse sent on " .. st.rsSide
        end
      end
    elseif ev.type == "peripheral" or ev.type == "peripheral_detach" then
      refreshAll()
      st.status = "Peripheral change detected"
    elseif ev.type == "timer" and st.pulseTimer and ev.p1 == st.pulseTimer then
      st.pulseTimer = nil
      redstone.setOutput(st.rsSide, false)
      st.rsOut = false
    end
  end,
}
