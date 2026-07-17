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

return {
  id = "notes",
  name = "Notes",
  icon = "N",
  minW = 36,
  minH = 10,
  defaultW = 56,
  defaultH = 18,

  init = function()
    local file = "/neo_notes.txt"
    return {
      file = file,
      lines = loadLines(file),
      cx = 1,
      cy = 1,
      scroll = 0,
      status = "F5 Save",
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.black)

    local textH = ctx.h - 1
    if st.cy - st.scroll > textH then st.scroll = st.cy - textH end
    if st.cy - st.scroll < 1 then st.scroll = st.cy - 1 end
    st.scroll = math.max(0, st.scroll)

    for i = 1, textH do
      local idx = st.scroll + i
      local line = st.lines[idx] or ""
      ctx.fill(1, i, ctx.w, 1, colors.black)
      ctx.text(1, i, ctx.truncate(line, ctx.w), colors.white, colors.black)
    end

    ctx.text(1, ctx.h, ctx.truncate(st.status, ctx.w), colors.lightGray, colors.gray)

    if ctx.focused then
      local px = st.cx
      local py = (st.cy - st.scroll)
      if px >= 1 and px <= ctx.w and py >= 1 and py <= textH then
        ctx.term.setCursorPos(ctx.x + px - 1, ctx.y + py - 1)
        ctx.term.setCursorBlink(true)
      end
    end
  end,

  event = function(ctx, ev)
    local st = ctx.state

    local function cur()
      return st.lines[st.cy]
    end

    local function save()
      local h = fs.open(st.file, "w")
      if not h then
        st.status = "Save failed"
        return
      end
      for i = 1, #st.lines do
        h.writeLine(st.lines[i])
      end
      h.close()
      st.status = "Saved " .. st.file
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
          local c = st.lines[st.cy]
          st.cx = #prev + 1
          st.lines[st.cy - 1] = prev .. c
          table.remove(st.lines, st.cy)
          st.cy = st.cy - 1
        end
        st.status = "Editing"
      elseif ev.p1 == keys.enter then
        local line = cur()
        local left = string.sub(line, 1, st.cx - 1)
        local right = string.sub(line, st.cx)
        st.lines[st.cy] = left
        table.insert(st.lines, st.cy + 1, right)
        st.cy = st.cy + 1
        st.cx = 1
        st.status = "Editing"
      elseif ev.p1 == keys.f5 then
        save()
      end
    end
  end,
}
