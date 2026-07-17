return {
  id = "netmgr",
  name = "Network Manager",
  icon = "N",
  minW = 44,
  minH = 12,
  defaultW = 60,
  defaultH = 18,

  init = function(api)
    local net = api.neo.net
    if net then net.scan() end
    return {
      selected = 1,
      input = "hello",
      target = "*",
      reliable = true,
      log = { "R scan, Enter send, T choose peer, Y reliable on/off" },
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    local net = ctx.api.neo.net
    ctx.clear(colors.white)
    ctx.text(2, 1, "Network Manager", colors.blue, colors.white)

    if not net then
      ctx.text(2, 3, "No modem/network", colors.red, colors.white)
      return
    end

    local info = net.getInfo()
    local line2 = "IP: " .. tostring(info.ip) .. " ID:" .. tostring(info.id) .. " DHCP:" .. tostring(info.dhcpServerId)
    ctx.text(2, 2, ctx.truncate(line2, ctx.w - 2), colors.black, colors.white)

    local peers = net.listPeers()
    local leftW = math.max(24, math.floor(ctx.w * 0.55))
    for i = 1, math.min(#peers, ctx.h - 8) do
      local p = peers[i]
      local bg = (i == st.selected) and colors.lightBlue or colors.white
      local line = string.format("%s  %s", tostring(p.ip), tostring(p.label or ""))
      ctx.fill(2, i + 2, leftW, 1, bg)
      ctx.text(3, i + 2, ctx.truncate(line, leftW - 2), colors.black, bg)
    end

    local sel = peers[st.selected]
    local pList = sel and (net.getPeerPeripherals(sel.ip) or {}) or {}
    local rightX = leftW + 4
    ctx.text(rightX, 3, "Peripherals", colors.blue, colors.white)
    for i = 1, math.min(#pList, ctx.h - 8) do
      local p = pList[i]
      local extra = p.size or p.mountPath or ""
      local text = tostring(p.name) .. " " .. tostring(p.ptype) .. (extra ~= "" and (" " .. tostring(extra)) or "")
      ctx.text(rightX, i + 3, ctx.truncate(text, math.max(1, ctx.w - rightX - 1)), colors.black, colors.white)
    end

    local bottom = ctx.h - 2
    ctx.fill(2, bottom, ctx.w - 2, 1, colors.lightGray)
    local mode = st.reliable and "reliable" or "normal"
    ctx.text(3, bottom, "target=" .. st.target .. " mode=" .. mode .. " msg=" .. st.input, colors.black, colors.lightGray)
    ctx.text(2, ctx.h - 1, ctx.truncate(st.log[#st.log] or "", ctx.w - 2), colors.gray, colors.white)
  end,

  event = function(ctx, ev)
    local st = ctx.state
    local net = ctx.api.neo.net
    if not net then return end

    local function log(s)
      st.log[#st.log + 1] = tostring(s)
      if #st.log > 60 then table.remove(st.log, 1) end
    end

    while true do
      local msg = net.recv("netping")
      if not msg then break end
      log("recv from " .. tostring(msg.from) .. ": " .. tostring(msg.data))
    end

    local peers = net.listPeers()

    if ev.type == "key" then
      if ev.p1 == keys.r then
        net.scan()
        log("scan sent")
      elseif ev.p1 == keys.up then
        st.selected = math.max(1, st.selected - 1)
      elseif ev.p1 == keys.down then
        st.selected = math.min(math.max(#peers, 1), st.selected + 1)
      elseif ev.p1 == keys.g then
        net.joinGroup("global")
        log("joined group global")
      elseif ev.p1 == keys.tab then
        local p = peers[st.selected]
        st.target = p and p.ip or "*"
      elseif ev.p1 == keys.y then
        st.reliable = not st.reliable
        log("reliable=" .. tostring(st.reliable))
      elseif ev.p1 == keys.backspace then
        st.input = string.sub(st.input, 1, math.max(0, #st.input - 1))
      elseif ev.p1 == keys.enter then
        local ok, err = net.send(st.target, "netping", st.input, { reliable = st.reliable and st.target ~= "*" })
        log(ok and ("sent -> " .. st.target) or ("send failed: " .. tostring(err)))
      end
    elseif ev.type == "char" then
      st.input = st.input .. ev.p1
    end
  end,
}
