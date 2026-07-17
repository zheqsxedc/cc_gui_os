local function loadLines(path)
  if not fs.exists(path) or fs.isDir(path) then
    return { "" }
  end
  local out = {}
  local h = fs.open(path, "r")
  if not h then return { "" } end
  while true do
    local line = h.readLine()
    if line == nil then break end
    table.insert(out, line)
  end
  h.close()
  if #out == 0 then out = { "" } end
  return out
end

local function saveLines(path, lines)
  local dir = fs.getDir(path)
  if dir ~= "" and not fs.exists(dir) then fs.makeDir(dir) end
  local h = fs.open(path, "w")
  if not h then return false end
  for i = 1, #lines do
    h.writeLine(lines[i])
  end
  h.close()
  return true
end

local function appTemplate(id, name)
  local safeId = string.gsub(id, "[^%w_]", "_")
  local safeName = name ~= "" and name or safeId
  local lines = {
    "return {",
    "  id = \"" .. safeId .. "\",",
    "  name = \"" .. safeName .. "\",",
    "  icon = \"A\",",
    "  minW = 30,",
    "  minH = 10,",
    "  defaultW = 44,",
    "  defaultH = 14,",
    "",
    "  init = function(api)",
    "    return {",
    "      side = \"back\",",
    "      status = \"Ready\",",
    "      peripheralCount = #peripheral.getNames(),",
    "    }",
    "  end,",
    "",
    "  draw = function(ctx)",
    "    local st = ctx.state",
    "    ctx.clear(colors.white)",
    "    ctx.text(2, 2, \"" .. safeName .. "\", colors.black, colors.white)",
    "    ctx.text(2, 4, \"Redstone side: \" .. st.side, colors.black, colors.white)",
    "    ctx.text(2, 5, \"Input: \" .. tostring(redstone.getInput(st.side)), colors.black, colors.white)",
    "    ctx.text(2, 6, \"Peripherals: \" .. tostring(#peripheral.getNames()), colors.black, colors.white)",
    "    ctx.text(2, 8, \"Space toggle output, Left/Right change side\", colors.gray, colors.white)",
    "    ctx.text(2, 9, st.status, colors.gray, colors.white)",
    "  end,",
    "",
    "  event = function(ctx, ev)",
    "    local st = ctx.state",
    "    local sides = { \"top\", \"bottom\", \"left\", \"right\", \"front\", \"back\" }",
    "    if ev.type == \"key\" then",
    "      local idx = 1",
    "      for i = 1, #sides do if sides[i] == st.side then idx = i break end end",
    "      if ev.p1 == keys.left then",
    "        idx = idx - 1; if idx < 1 then idx = #sides end; st.side = sides[idx]",
    "      elseif ev.p1 == keys.right then",
    "        idx = idx + 1; if idx > #sides then idx = 1 end; st.side = sides[idx]",
    "      elseif ev.p1 == keys.space then",
    "        local out = not redstone.getOutput(st.side)",
    "        redstone.setOutput(st.side, out)",
    "        st.status = \"Output \" .. st.side .. \" = \" .. tostring(out)",
    "      end",
    "    elseif ev.type == \"peripheral\" or ev.type == \"peripheral_detach\" then",
    "      st.status = \"Peripheral changed\"",
    "    end",
    "  end,",
    "}",
  }
  return table.concat(lines, "\n")
end

return {
  id = "code",
  name = "Code Studio",
  icon = "C",
  minW = 56,
  minH = 14,
  defaultW = 78,
  defaultH = 20,

  init = function(_, launchData)
    local file = "/neoos/apps/new_app.lua"
    if launchData and type(launchData.file) == "string" then
      file = launchData.file
    end
    return {
      file = file,
      lines = loadLines(file),
      cx = 1,
      cy = 1,
      scroll = 0,
      status = "F2 new app  F3 open  F5 save  F6 reload apps",
      mode = "edit",
      input = "",
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.black)

    ctx.fill(1, 1, ctx.w, 1, colors.gray)
    ctx.text(1, 1, ctx.truncate("File: " .. st.file, ctx.w), colors.black, colors.gray)

    local textTop = 2
    local textH = ctx.h - 2

    if st.cy - st.scroll > textH then st.scroll = st.cy - textH end
    if st.cy - st.scroll < 1 then st.scroll = st.cy - 1 end
    st.scroll = math.max(0, st.scroll)

    for i = 1, textH do
      local idx = st.scroll + i
      local y = textTop + i - 1
      local line = st.lines[idx] or ""
      local num = string.format("%3d ", idx)
      ctx.fill(1, y, ctx.w, 1, colors.black)
      ctx.text(1, y, num, colors.lightGray, colors.black)
      ctx.text(5, y, ctx.truncate(line, ctx.w - 4), colors.white, colors.black)
    end

    local bar = st.status
    if st.mode == "input" then
      bar = "Input> " .. st.input
    end
    ctx.fill(1, ctx.h, ctx.w, 1, colors.gray)
    ctx.text(1, ctx.h, ctx.truncate(bar, ctx.w), colors.white, colors.gray)

    if ctx.focused and st.mode == "edit" then
      local px = 5 + st.cx - 1
      local py = textTop + (st.cy - st.scroll) - 1
      if px >= 5 and px <= ctx.w and py >= textTop and py < textTop + textH then
        ctx.term.setCursorPos(ctx.x + px - 1, ctx.y + py - 1)
        ctx.term.setCursorBlink(true)
      end
    elseif ctx.focused and st.mode == "input" then
      local p = "Input> " .. st.input
      local px = math.min(ctx.w, #p + 1)
      ctx.term.setCursorPos(ctx.x + px - 1, ctx.y + ctx.h - 1)
      ctx.term.setCursorBlink(true)
    end
  end,

  event = function(ctx, ev)
    local st = ctx.state

    local function cur()
      return st.lines[st.cy]
    end

    local function doSave()
      if saveLines(st.file, st.lines) then
        st.status = "Saved: " .. st.file
      else
        st.status = "Save failed"
      end
    end

    local function openFile(path)
      st.file = path
      st.lines = loadLines(path)
      st.cx = 1
      st.cy = 1
      st.scroll = 0
      st.status = "Opened: " .. path
    end

    local function startInput(tag)
      st.mode = "input"
      st.inputTag = tag
      st.input = ""
    end

    local function finishInput()
      local val = st.input
      local tag = st.inputTag
      st.mode = "edit"
      st.input = ""
      st.inputTag = nil

      if tag == "open" then
        if val ~= "" then
          openFile(val)
        end
      elseif tag == "newapp" then
        local id, name = string.match(val, "(%S+)%s*(.*)")
        if id and id ~= "" then
          local path = "/neoos/apps/" .. id .. ".lua"
          saveLines(path, { appTemplate(id, name) })
          openFile(path)
          st.status = "App created: " .. id
          os.queueEvent("neoos_reload_apps")
        else
          st.status = "Usage: <id> <name>"
        end
      end
    end

    if st.mode == "input" then
      if ev.type == "char" then
        st.input = st.input .. ev.p1
      elseif ev.type == "paste" then
        st.input = st.input .. ev.p1
      elseif ev.type == "key" then
        if ev.p1 == keys.backspace then
          st.input = string.sub(st.input, 1, math.max(0, #st.input - 1))
        elseif ev.p1 == keys.enter then
          finishInput()
        elseif ev.p1 == keys.escape then
          st.mode = "edit"
          st.input = ""
          st.status = "Cancelled"
        end
      end
      return
    end

    if ev.type == "char" then
      local line = cur()
      st.lines[st.cy] = string.sub(line, 1, st.cx - 1) .. ev.p1 .. string.sub(line, st.cx)
      st.cx = st.cx + 1
      st.status = "Editing"
    elseif ev.type == "paste" then
      local line = cur()
      st.lines[st.cy] = string.sub(line, 1, st.cx - 1) .. ev.p1 .. string.sub(line, st.cx)
      st.cx = st.cx + #ev.p1
      st.status = "Pasted"
    elseif ev.type == "key" then
      if ev.p1 == keys.left then
        st.cx = math.max(1, st.cx - 1)
      elseif ev.p1 == keys.right then
        st.cx = math.min(#cur() + 1, st.cx + 1)
      elseif ev.p1 == keys.up then
        st.cy = math.max(1, st.cy - 1)
        st.cx = math.min(st.cx, #cur() + 1)
      elseif ev.p1 == keys.down then
        st.cy = math.min(#st.lines, st.cy + 1)
        st.cx = math.min(st.cx, #cur() + 1)
      elseif ev.p1 == keys.backspace then
        if st.cx > 1 then
          local line = cur()
          st.lines[st.cy] = string.sub(line, 1, st.cx - 2) .. string.sub(line, st.cx)
          st.cx = st.cx - 1
        elseif st.cy > 1 then
          local prev = st.lines[st.cy - 1]
          local now = st.lines[st.cy]
          st.cx = #prev + 1
          st.lines[st.cy - 1] = prev .. now
          table.remove(st.lines, st.cy)
          st.cy = st.cy - 1
        end
      elseif ev.p1 == keys.enter then
        local line = cur()
        local left = string.sub(line, 1, st.cx - 1)
        local right = string.sub(line, st.cx)
        st.lines[st.cy] = left
        table.insert(st.lines, st.cy + 1, right)
        st.cy = st.cy + 1
        st.cx = 1
      elseif ev.p1 == keys.f2 then
        st.status = "Create app: input <id> <name>"
        startInput("newapp")
      elseif ev.p1 == keys.f3 then
        st.status = "Open file: input /path/to/file.lua"
        startInput("open")
      elseif ev.p1 == keys.f5 then
        doSave()
      elseif ev.p1 == keys.f6 then
        doSave()
        os.queueEvent("neoos_reload_apps")
      end
    end
  end,
}
