local shellx = {}

local function splitWords(s)
  local out = {}
  for part in string.gmatch(s or "", "%S+") do
    out[#out + 1] = part
  end
  return out
end

local function resolve(cwd, path)
  if not path or path == "" then return cwd end
  if string.sub(path, 1, 1) == "/" then return path end
  if cwd == "/" then return "/" .. path end
  return fs.combine(cwd, path)
end

function shellx.exec(state, api, cmdline)
  local argv = splitWords(cmdline)
  local cmd = argv[1]
  local out = {}
  local function println(s) out[#out + 1] = tostring(s) end
  if not cmd then return out end

  if cmd == "help" then
    println("help clear pwd ls cd apps open edit")
    println("ip dhcp peers ps kill send sendr pinfo")
    println("update check|apply|auto on|auto off|set <url>")
    println("stats echo")
  elseif cmd == "clear" then
    state.lines = {}
  elseif cmd == "pwd" then
    println(state.cwd)
  elseif cmd == "ls" then
    local p = resolve(state.cwd, argv[2])
    if fs.exists(p) and fs.isDir(p) then
      local items = fs.list(p)
      table.sort(items)
      if #items == 0 then
        println("(empty)")
      else
        for i = 1, #items do
          local full = (p == "/") and ("/" .. items[i]) or fs.combine(p, items[i])
          println((fs.isDir(full) and "[D] " or "[F] ") .. items[i])
        end
      end
    else
      println("path not found: " .. p)
    end
  elseif cmd == "cd" then
    local p = resolve(state.cwd, argv[2])
    if fs.exists(p) and fs.isDir(p) then
      state.cwd = p
    else
      println("path not found: " .. p)
    end
  elseif cmd == "apps" then
    local list = api.neo.listApps and api.neo.listApps() or {}
    for i = 1, #list do
      println(list[i].id .. " - " .. list[i].name)
    end
  elseif cmd == "open" then
    if argv[2] then
      api.neo.openApp(argv[2])
      println("open request: " .. argv[2])
    else
      println("usage: open <appId>")
    end
  elseif cmd == "edit" then
    if argv[2] then
      os.queueEvent("neoos_open_file", argv[2])
      println("open file: " .. argv[2])
    else
      println("usage: edit <path>")
    end
  elseif cmd == "ip" then
    if api.neo.net then
      println(api.neo.net.getIP())
    else
      println("network unavailable")
    end
  elseif cmd == "dhcp" then
    if api.neo.net then
      local info = api.neo.net.getInfo()
      println("ip=" .. tostring(info.ip) .. " server=" .. tostring(info.dhcpServerId) .. " ready=" .. tostring(info.dhcpReady))
    else
      println("network unavailable")
    end
  elseif cmd == "peers" then
    if api.neo.net then
      local peers = api.neo.net.listPeers()
      if #peers == 0 then println("(none)") end
      for i = 1, #peers do
        println(peers[i].ip .. " " .. tostring(peers[i].label or ""))
      end
    else
      println("network unavailable")
    end
  elseif cmd == "send" then
    if api.neo.net and argv[2] and argv[3] then
      local msg = string.sub(cmdline, #(cmd .. " " .. argv[2] .. " ") + 1)
      local ok, err = api.neo.net.send(argv[2], "msg", msg)
      println(ok and "sent" or ("failed: " .. tostring(err)))
    else
      println("usage: send <ip|*> <text>")
    end
  elseif cmd == "sendr" then
    if api.neo.net and argv[2] and argv[3] then
      local msg = string.sub(cmdline, #(cmd .. " " .. argv[2] .. " ") + 1)
      local ok, err = api.neo.net.send(argv[2], "msg", msg, { reliable = true })
      println(ok and "queued reliable" or ("failed: " .. tostring(err)))
    else
      println("usage: sendr <ip> <text>")
    end
  elseif cmd == "pinfo" then
    if api.neo.net then
      local p = api.neo.net.getLocalPeripherals()
      for i = 1, #p do
        local item = p[i]
        local extra = ""
        if item.size then extra = extra .. " size=" .. tostring(item.size) end
        if item.wireless ~= nil then extra = extra .. " wireless=" .. tostring(item.wireless) end
        if item.mountPath then extra = extra .. " mount=" .. tostring(item.mountPath) end
        println(item.name .. " : " .. item.ptype .. extra)
      end
    else
      println("network unavailable")
    end
  elseif cmd == "update" then
    local updater = api.neo.require and api.neo.require("updater")
    if not updater then
      println("updater unavailable")
    else
      local sub = argv[2]
      if sub == "check" then
        local info, err = updater.check()
        if not info then
          println("check failed: " .. tostring(err))
        else
          println("current=" .. tostring(info.current) .. " remote=" .. tostring(info.remote))
          println(info.hasUpdate and "update available" or "already latest")
        end
      elseif sub == "apply" then
        local ok, res = updater.apply()
        if ok then
          println("updated to " .. tostring(res) .. ", rebooting...")
          os.reboot()
        else
          println("update failed: " .. tostring(res))
        end
      elseif sub == "auto" then
        if argv[3] == "on" then
          local ok, err = updater.setAuto(true)
          println(ok and "auto update enabled" or ("failed: " .. tostring(err)))
        elseif argv[3] == "off" then
          local ok, err = updater.setAuto(false)
          println(ok and "auto update disabled" or ("failed: " .. tostring(err)))
        else
          println("usage: update auto <on|off>")
        end
      elseif sub == "set" then
        local url = argv[3]
        if not url then
          println("usage: update set <repo_raw_base_url>")
        else
          local ok, err = updater.setChannel(url, true)
          println(ok and ("channel set: " .. tostring(url)) or ("failed: " .. tostring(err)))
        end
      else
        println("usage: update check|apply|auto on|auto off|set <url>")
      end
    end
  elseif cmd == "ps" then
    local list = api.neo.listProcesses and api.neo.listProcesses() or {}
    for i = 1, #list do
      local p = list[i]
      println(string.format("%d %s %s", p.id, p.focused and "*" or " ", p.title))
    end
  elseif cmd == "kill" then
    local id = tonumber(argv[2])
    if id and api.neo.killProcess then
      api.neo.killProcess(id)
      println("killed " .. id)
    else
      println("usage: kill <pid>")
    end
  elseif cmd == "stats" then
    local st = api.neo.stats and api.neo.stats() or {}
    println("memKB=" .. tostring(st.memKB) .. " uptime=" .. tostring(st.uptime))
  elseif cmd == "echo" then
    println(string.sub(cmdline, 6))
  else
    println("unknown command: " .. cmd)
  end

  return out
end

return shellx
