local function splitWords(s)
  local out = {}
  for part in string.gmatch(s, "%S+") do
    table.insert(out, part)
  end
  return out
end

return {
  id = "terminal",
  name = "Command Line",
  icon = ">_",
  minW = 44,
  minH = 12,
  defaultW = 64,
  defaultH = 18,

  init = function()
    return {
      cwd = "/",
      input = "",
      lines = {
        "NeoOS Command Line",
        "Type 'help' for available commands",
      },
      scroll = 0,
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.black)

    local viewH = ctx.h - 2
    local start = math.max(1, #st.lines - viewH + 1)
    local row = 1
    for i = start, #st.lines do
      ctx.fill(1, row, ctx.w, 1, colors.black)
      ctx.text(1, row, ctx.truncate(st.lines[i], ctx.w), colors.white, colors.black)
      row = row + 1
    end

    ctx.fill(1, ctx.h - 1, ctx.w, 1, colors.gray)
    ctx.text(1, ctx.h - 1, ctx.truncate(st.cwd, ctx.w), colors.black, colors.gray)

    local prompt = "> " .. st.input
    ctx.fill(1, ctx.h, ctx.w, 1, colors.black)
    ctx.text(1, ctx.h, ctx.truncate(prompt, ctx.w), colors.lime, colors.black)

    if ctx.focused then
      local px = math.min(ctx.w, #prompt + 1)
      ctx.term.setCursorPos(ctx.x + px - 1, ctx.y + ctx.h - 1)
      ctx.term.setCursorBlink(true)
    end
  end,

  event = function(ctx, ev)
    local st = ctx.state

    local function println(line)
      table.insert(st.lines, line)
      if #st.lines > 500 then
        table.remove(st.lines, 1)
      end
    end

    local function resolve(path)
      if path == nil or path == "" then return st.cwd end
      if string.sub(path, 1, 1) == "/" then return path end
      if st.cwd == "/" then return "/" .. path end
      return fs.combine(st.cwd, path)
    end

    local function exec(cmdline)
      println("> " .. cmdline)
      local argv = splitWords(cmdline)
      local cmd = argv[1]
      if not cmd then return end

      if cmd == "help" then
        println("help, clear, pwd, ls [path], cd <path>, apps")
        println("open <appId>, edit <path>, peripherals, rsget <side>, rsset <side> <0|1>, echo <text>")
      elseif cmd == "clear" then
        st.lines = {}
      elseif cmd == "pwd" then
        println(st.cwd)
      elseif cmd == "ls" then
        local p = resolve(argv[2])
        if fs.exists(p) and fs.isDir(p) then
          local items = fs.list(p)
          table.sort(items)
          if #items == 0 then
            println("(empty)")
          else
            for i = 1, #items do
              local full = (p == "/") and ("/" .. items[i]) or fs.combine(p, items[i])
              local mark = fs.isDir(full) and "[D]" or "[F]"
              println(mark .. " " .. items[i])
            end
          end
        else
          println("path not found: " .. p)
        end
      elseif cmd == "cd" then
        local p = resolve(argv[2])
        if fs.exists(p) and fs.isDir(p) then
          st.cwd = p
        else
          println("path not found: " .. p)
        end
      elseif cmd == "apps" then
        println("Use start menu or desktop icons for launch")
        println("Tip: open <appId> via system event")
      elseif cmd == "open" then
        if not argv[2] then
          println("usage: open <appId>")
        else
          os.queueEvent("neoos_open_app", argv[2])
          println("request sent: " .. argv[2])
        end
      elseif cmd == "edit" then
        if not argv[2] then
          println("usage: edit <path>")
        else
          os.queueEvent("neoos_open_file", argv[2])
          println("open in Code Studio: " .. argv[2])
        end
      elseif cmd == "peripherals" then
        local names = peripheral.getNames()
        table.sort(names)
        if #names == 0 then
          println("no peripherals")
        else
          for i = 1, #names do
            println(names[i] .. " : " .. tostring(peripheral.getType(names[i])))
          end
        end
      elseif cmd == "rsget" then
        if not argv[2] then
          println("usage: rsget <side>")
        else
          println(argv[2] .. " = " .. tostring(redstone.getInput(argv[2])))
        end
      elseif cmd == "rsset" then
        if not argv[2] or not argv[3] then
          println("usage: rsset <side> <0|1>")
        else
          local state = (argv[3] == "1" or argv[3] == "true")
          redstone.setOutput(argv[2], state)
          println("set " .. argv[2] .. " = " .. tostring(state))
        end
      elseif cmd == "echo" then
        local msg = string.sub(cmdline, 6)
        println(msg)
      else
        println("unknown command: " .. cmd)
      end
    end

    if ev.type == "char" then
      st.input = st.input .. ev.p1
    elseif ev.type == "paste" then
      st.input = st.input .. ev.p1
    elseif ev.type == "key" then
      if ev.p1 == keys.backspace then
        st.input = string.sub(st.input, 1, math.max(0, #st.input - 1))
      elseif ev.p1 == keys.enter then
        local cmd = st.input
        st.input = ""
        exec(cmd)
      end
    end
  end,
}
