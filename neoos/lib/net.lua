local NET_SYS_PROTOCOL = "neoos.net.sys.v2"
local NET_APP_PROTOCOL = "neoos.net.app.v2"
local DEFAULT_GROUP = "global"

local LEASE_FILE = "/neoos/dhcp_leases.db"
local OUTBOX_FILE = "/neoos/net_outbox.db"
local POOL_PREFIX = "10.77"

local ACK_TIMEOUT_MS = 1200
local MAX_RETRY = 6

local function now()
  if os.epoch then return os.epoch("utc") end
  return math.floor(os.clock() * 1000)
end

local function saveTable(path, t)
  local h = fs.open(path, "w")
  if not h then return false end
  h.write(textutils.serialize(t))
  h.close()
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

local function countTable(t)
  local c = 0
  for _ in pairs(t or {}) do c = c + 1 end
  return c
end

local function sortedPeers(peers)
  local out = {}
  for _, p in pairs(peers) do
    out[#out + 1] = p
  end
  table.sort(out, function(a, b)
    if tostring(a.ip or "") == tostring(b.ip or "") then
      return tostring(a.label or "") < tostring(b.label or "")
    end
    return tostring(a.ip or "") < tostring(b.ip or "")
  end)
  return out
end

local function scanPeripherals()
  local out = {}
  local names = peripheral.getNames()
  table.sort(names)

  for i = 1, #names do
    local n = names[i]
    local t = peripheral.getType(n) or "unknown"
    local item = { name = n, ptype = t }

    if t == "monitor" then
      local ok, w, h = pcall(peripheral.call, n, "getSize")
      if ok then
        item.size = tostring(w) .. "x" .. tostring(h)
      end
    elseif t == "modem" then
      local ok, wireless = pcall(peripheral.call, n, "isWireless")
      if ok then item.wireless = wireless end
    elseif t == "drive" then
      local okPresent, present = pcall(peripheral.call, n, "isDiskPresent")
      if okPresent then item.diskPresent = present end
      local okData, hasData = pcall(peripheral.call, n, "hasData")
      if okData then item.hasData = hasData end
      local okMount, mountPath = pcall(peripheral.call, n, "getMountPath")
      if okMount then item.mountPath = mountPath end
      local okLabel, label = pcall(peripheral.call, n, "getDiskLabel")
      if okLabel then item.diskLabel = label end
    end

    out[#out + 1] = item
  end

  return out
end

local function mkPacketBase(state)
  return {
    id = state.id,
    ip = state.ip,
    label = state.label,
    ts = now(),
    peripherals = state.peripherals,
  }
end

local function leaseIP(leases, requesterId)
  local tNow = now()

  local existing = leases[requesterId]
  if existing and existing.expiresAt and existing.expiresAt > tNow then
    return existing.ip
  end

  local used = {}
  for rid, lease in pairs(leases) do
    if type(lease) == "table" and lease.expiresAt and lease.expiresAt > tNow then
      used[lease.ip] = rid
    end
  end

  for b = 0, 3 do
    for c = 10, 250 do
      local ip = string.format("%s.%d.%d", POOL_PREFIX, b, c)
      if not used[ip] then return ip end
    end
  end

  return nil
end

local function create(opts)
  opts = opts or {}
  local state = {
    id = opts.id or os.getComputerID(),
    label = opts.label or os.getComputerLabel() or ("pc-" .. tostring(os.getComputerID())),

    ip = nil,
    leaseUntil = 0,
    dhcpServerId = nil,
    dhcpReady = false,
    forceServer = opts.dhcpServer == true,
    leases = loadTable(LEASE_FILE, {}),

    openedSides = {},
    peers = {},
    idToIP = {},
    peerIdMap = {},
    peripherals = scanPeripherals(),

    inbox = {},
    groups = { [DEFAULT_GROUP] = true },

    seq = 0,
    pending = loadTable(OUTBOX_FILE, {}),
    seenRid = {},

    nextDiscoverAt = 0,
    nextLeaseRenewAt = 0,
    nextHelloAt = 0,
  }

  local api = {}

  local function saveOutbox()
    saveTable(OUTBOX_FILE, state.pending)
  end

  local function saveLeases()
    if state.dhcpServerId == state.id then
      saveTable(LEASE_FILE, state.leases)
    end
  end

  local function refreshPeer(senderId, pkt)
    if type(pkt) ~= "table" then return end
    local peerIp = pkt.ip
    if peerIp == nil or peerIp == "" then return end
    if peerIp == state.ip then return end

    local peer = {
      id = senderId or pkt.id,
      ip = peerIp,
      label = pkt.label,
      peripherals = pkt.peripherals or {},
      lastSeen = now(),
    }

    state.peers[peerIp] = peer
    state.idToIP[peerIp] = peer.id
    if peer.id then state.peerIdMap[peer.id] = peerIp end
  end

  local function electDhcpServer()
    if state.forceServer then
      state.dhcpServerId = state.id
      return
    end

    local minId = state.id
    for pid in pairs(state.peerIdMap) do
      if tonumber(pid) and tonumber(pid) < tonumber(minId) then
        minId = tonumber(pid)
      end
    end
    state.dhcpServerId = minId
  end

  local function broadcastHello()
    local pkt = mkPacketBase(state)
    pkt.t = "hello"
    rednet.broadcast(pkt, NET_SYS_PROTOCOL)
  end

  local function sendDirect(targetId, payload, protocol)
    if not targetId then return false end
    return rednet.send(targetId, payload, protocol) == true
  end

  local function dhcpDiscover()
    rednet.broadcast({
      t = "dhcp_discover",
      id = state.id,
      label = state.label,
      requested = state.ip,
      ts = now(),
    }, NET_SYS_PROTOCOL)
    state.nextDiscoverAt = now() + 2200
  end

  local function ensureNetworkOpen()
    local names = peripheral.getNames()
    state.openedSides = {}
    for i = 1, #names do
      local side = names[i]
      if peripheral.getType(side) == "modem" then
        if not rednet.isOpen(side) then rednet.open(side) end
        state.openedSides[#state.openedSides + 1] = side
      end
    end
    return #state.openedSides > 0
  end

  local function queueReliable(packet)
    state.pending[#state.pending + 1] = {
      rid = packet.rid,
      to = packet.to,
      toId = nil,
      packet = packet,
      retry = 0,
      nextAt = now(),
      createdAt = now(),
      cached = true,
    }
    saveOutbox()
  end

  local function resolveToId(toIP)
    local id = state.idToIP[toIP]
    if id then return id end
    rednet.broadcast({ t = "whois", ip = toIP, ask = state.ip, id = state.id }, NET_SYS_PROTOCOL)
    return nil
  end

  local function sendAck(targetId, rid)
    if not targetId then return end
    sendDirect(targetId, {
      t = "ack",
      rid = rid,
      from = state.ip,
      ts = now(),
    }, NET_APP_PROTOCOL)
  end

  local function processPending()
    local tNow = now()
    local changed = false

    for i = #state.pending, 1, -1 do
      local p = state.pending[i]
      if tNow >= (p.nextAt or 0) then
        local targetId = p.toId
        if (not targetId) and p.to then
          targetId = resolveToId(p.to)
          p.toId = targetId
        end

        if targetId then
          local ok = sendDirect(targetId, p.packet, NET_APP_PROTOCOL)
          p.retry = (p.retry or 0) + 1
          p.nextAt = tNow + ACK_TIMEOUT_MS * math.min(p.retry, 4)
          changed = true
          if not ok then
            p.toId = nil
          end
        else
          p.retry = (p.retry or 0) + 1
          p.nextAt = tNow + 1500
          changed = true
        end

        if (p.retry or 0) > MAX_RETRY then
          p.retry = MAX_RETRY
          p.nextAt = tNow + 15000
          changed = true
        end
      end
    end

    if changed then saveOutbox() end
  end

  function api.open()
    local ok = ensureNetworkOpen()
    if not ok then return false, "no modem found" end

    state.peripherals = scanPeripherals()
    electDhcpServer()
    if state.dhcpServerId == state.id then
      state.dhcpReady = true
      if not state.ip then state.ip = string.format("%s.255.1", POOL_PREFIX) end
      state.leaseUntil = now() + 86400000
      saveLeases()
    else
      state.dhcpReady = false
      state.ip = nil
      state.leaseUntil = 0
    end

    rednet.host(NET_SYS_PROTOCOL, "neoos:sys:" .. tostring(state.id))
    rednet.host(NET_APP_PROTOCOL, "neoos:app:" .. tostring(state.id))

    broadcastHello()
    if state.dhcpServerId ~= state.id then
      dhcpDiscover()
    end
    return true
  end

  function api.isReady()
    return state.ip ~= nil and state.ip ~= ""
  end

  function api.getIP()
    return state.ip or "0.0.0.0"
  end

  function api.getInfo()
    return {
      id = state.id,
      ip = api.getIP(),
      label = state.label,
      openedSides = state.openedSides,
      peerCount = countTable(state.peers),
      dhcpServerId = state.dhcpServerId,
      dhcpReady = state.dhcpReady,
      leaseUntil = state.leaseUntil,
    }
  end

  function api.listPeers()
    return sortedPeers(state.peers)
  end

  function api.getPeerPeripherals(ip)
    local p = state.peers[ip]
    if not p then return nil end
    return p.peripherals
  end

  function api.getLocalPeripherals()
    state.peripherals = scanPeripherals()
    return state.peripherals
  end

  function api.scan()
    broadcastHello()
    rednet.broadcast({ t = "discover", id = state.id, ip = state.ip, label = state.label, ts = now() }, NET_SYS_PROTOCOL)
    if not api.isReady() then dhcpDiscover() end
    return true
  end

  function api.joinGroup(group)
    if type(group) ~= "string" or group == "" then return false end
    state.groups[group] = true
    rednet.broadcast({ t = "join", group = group, ip = state.ip, id = state.id, label = state.label, ts = now() }, NET_SYS_PROTOCOL)
    return true
  end

  function api.leaveGroup(group)
    if group == DEFAULT_GROUP then return false, "cannot leave default group" end
    state.groups[group] = nil
    rednet.broadcast({ t = "leave", group = group, ip = state.ip, id = state.id, label = state.label, ts = now() }, NET_SYS_PROTOCOL)
    return true
  end

  function api.send(toIP, app, payload, opts)
    opts = opts or {}
    if type(app) ~= "string" or app == "" then return false, "invalid app channel" end

    local packet = {
      t = "app",
      from = state.ip,
      fromLabel = state.label,
      to = toIP,
      app = app,
      data = payload,
      ts = now(),
      rel = opts.reliable == true,
    }

    if toIP == "*" then
      rednet.broadcast(packet, NET_APP_PROTOCOL)
      return true
    end

    local targetId = resolveToId(toIP)
    if packet.rel then
      state.seq = state.seq + 1
      packet.rid = tostring(state.id) .. ":" .. tostring(state.seq)
      queueReliable(packet)
      if targetId then
        state.pending[#state.pending].toId = targetId
        state.pending[#state.pending].nextAt = now()
        processPending()
      end
      return true
    end

    if not targetId then
      return false, "unknown target ip"
    end
    return sendDirect(targetId, packet, NET_APP_PROTOCOL)
  end

  function api.sendGroup(group, app, payload)
    if type(group) ~= "string" or group == "" then return false, "invalid group" end
    if type(app) ~= "string" or app == "" then return false, "invalid app channel" end
    rednet.broadcast({
      t = "group",
      group = group,
      app = app,
      from = state.ip,
      fromLabel = state.label,
      data = payload,
      ts = now(),
    }, NET_APP_PROTOCOL)
    return true
  end

  function api.recv(app)
    for i = 1, #state.inbox do
      local item = state.inbox[i]
      if app == nil or item.app == app then
        table.remove(state.inbox, i)
        return item
      end
    end
    return nil
  end

  local function handleSysMessage(senderId, payload)
    local t = payload.t
    if t == "hello" or t == "discover" or t == "hello_ack" then
      refreshPeer(senderId, payload)
      electDhcpServer()
      if t ~= "hello_ack" then
        local ack = mkPacketBase(state)
        ack.t = "hello_ack"
        sendDirect(senderId, ack, NET_SYS_PROTOCOL)
      end
      return
    end

    if t == "whois" and payload.ip == state.ip then
      sendDirect(senderId, mkPacketBase(state), NET_SYS_PROTOCOL)
      return
    end

    if t == "dhcp_discover" and state.dhcpServerId == state.id then
      local offered = leaseIP(state.leases, tostring(payload.id))
      if offered then
        sendDirect(senderId, {
          t = "dhcp_offer",
          serverId = state.id,
          offer = offered,
          leaseMs = 120000,
          ts = now(),
        }, NET_SYS_PROTOCOL)
      end
      return
    end

    if t == "dhcp_offer" and state.dhcpServerId ~= state.id then
      if payload.serverId and (not state.dhcpServerId or payload.serverId == state.dhcpServerId) then
        state.dhcpServerId = payload.serverId
      end
      sendDirect(senderId, {
        t = "dhcp_request",
        id = state.id,
        ask = payload.offer,
        label = state.label,
        ts = now(),
      }, NET_SYS_PROTOCOL)
      return
    end

    if t == "dhcp_request" and state.dhcpServerId == state.id then
      local rid = tostring(payload.id)
      local assigned = payload.ask or leaseIP(state.leases, rid)
      if assigned then
        state.leases[rid] = {
          id = payload.id,
          label = payload.label,
          ip = assigned,
          expiresAt = now() + 120000,
        }
        saveLeases()
        sendDirect(senderId, {
          t = "dhcp_ack",
          ip = assigned,
          leaseMs = 120000,
          serverId = state.id,
          ts = now(),
        }, NET_SYS_PROTOCOL)
      end
      return
    end

    if t == "dhcp_ack" and state.dhcpServerId ~= state.id then
      state.ip = payload.ip
      state.leaseUntil = now() + (payload.leaseMs or 120000)
      state.nextLeaseRenewAt = now() + math.floor((payload.leaseMs or 120000) * 0.6)
      state.dhcpReady = true
      broadcastHello()
      return
    end

    if t == "join" or t == "leave" then
      refreshPeer(senderId, payload)
    end
  end

  local function handleAppMessage(senderId, payload)
    if payload.t == "ack" and payload.rid then
      for i = #state.pending, 1, -1 do
        if state.pending[i].rid == payload.rid then
          table.remove(state.pending, i)
          saveOutbox()
          break
        end
      end
      return
    end

    if payload.t == "app" then
      if payload.to == state.ip or payload.to == "*" then
        if payload.rel and payload.rid then
          sendAck(senderId, payload.rid)
          if state.seenRid[payload.rid] then
            return
          end
          state.seenRid[payload.rid] = now()
        end
        state.inbox[#state.inbox + 1] = payload
      end
      return
    end

    if payload.t == "group" and state.groups[payload.group] then
      state.inbox[#state.inbox + 1] = payload
    end
  end

  local function tick()
    local tNow = now()

    if not api.isReady() and state.dhcpServerId ~= state.id and tNow >= state.nextDiscoverAt then
      dhcpDiscover()
    end

    if state.dhcpServerId ~= state.id and api.isReady() and tNow >= state.nextLeaseRenewAt then
      rednet.broadcast({ t = "dhcp_discover", id = state.id, label = state.label, requested = state.ip, ts = tNow }, NET_SYS_PROTOCOL)
      state.nextLeaseRenewAt = tNow + 70000
    end

    if tNow >= state.nextHelloAt then
      broadcastHello()
      state.nextHelloAt = tNow + 12000
    end

    for rid, ts in pairs(state.seenRid) do
      if (tNow - ts) > 60000 then
        state.seenRid[rid] = nil
      end
    end

    processPending()
  end

  function api.handleEvent(ev, p1, p2, p3)
    if ev == "peripheral" or ev == "peripheral_detach" then
      ensureNetworkOpen()
      state.peripherals = scanPeripherals()
      broadcastHello()
      tick()
      return
    end

    if ev ~= "rednet_message" then
      tick()
      return
    end

    local senderId, payload, protocol = p1, p2, p3
    if type(payload) ~= "table" then
      tick()
      return
    end

    if protocol == NET_SYS_PROTOCOL then
      handleSysMessage(senderId, payload)
    elseif protocol == NET_APP_PROTOCOL then
      handleAppMessage(senderId, payload)
    end

    tick()
  end

  return api
end

return {
  create = create,
}
