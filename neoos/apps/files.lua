local function normalize(path)
  if path == "" then return "/" end
  return path
end

local function readItems(path)
  local items = fs.list(path)
  table.sort(items)
  if path ~= "/" then
    table.insert(items, 1, "..")
  end
  return items
end

return {
  id = "files",
  name = "Files",
  icon = "F",
  minW = 32,
  minH = 10,
  defaultW = 50,
  defaultH = 16,

  init = function()
    local path = "/"
    return {
      path = path,
      items = readItems(path),
      selected = 1,
      scroll = 0,
      status = "Enter open  Backspace up",
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.white)
    ctx.text(1, 1, ctx.truncate("Path: " .. st.path, ctx.w), colors.black, colors.white)

    local listTop = 2
    local listH = ctx.h - 2
    local maxShow = math.max(1, listH)
    st.scroll = math.max(0, math.min(st.scroll, math.max(0, #st.items - maxShow)))

    for i = 1, maxShow do
      local idx = st.scroll + i
      local y = listTop + i - 1
      local name = st.items[idx]
      ctx.fill(1, y, ctx.w, 1, colors.white)
      if name then
        local full = (st.path == "/") and ("/" .. name) or fs.combine(st.path, name)
        local mark = fs.isDir(full) and "[D] " or "[F] "
        local line = ctx.truncate(mark .. name, ctx.w)
        if idx == st.selected then
          ctx.fill(1, y, ctx.w, 1, colors.lightBlue)
          ctx.text(1, y, line, colors.white, colors.lightBlue)
        else
          ctx.text(1, y, line, colors.black, colors.white)
        end
      end
    end

    ctx.text(1, ctx.h, ctx.truncate(st.status, ctx.w), colors.gray, colors.white)
  end,

  event = function(ctx, ev)
    local st = ctx.state

    local function refresh()
      st.items = readItems(st.path)
      st.selected = math.max(1, math.min(st.selected, math.max(1, #st.items)))
      st.scroll = 0
    end

    if ev.type == "mouse_scroll" then
      st.scroll = st.scroll + ev.dir
    elseif ev.type == "key" then
      if ev.p1 == keys.up then
        st.selected = math.max(1, st.selected - 1)
        if st.selected <= st.scroll then st.scroll = st.selected - 1 end
      elseif ev.p1 == keys.down then
        st.selected = math.min(math.max(1, #st.items), st.selected + 1)
        local vis = st.scroll + (ctx.h - 2)
        if st.selected > vis then st.scroll = st.selected - (ctx.h - 2) end
      elseif ev.p1 == keys.enter then
        local name = st.items[st.selected]
        if not name then return end

        if name == ".." then
          st.path = normalize(fs.getDir(st.path))
          refresh()
        else
          local full = (st.path == "/") and ("/" .. name) or fs.combine(st.path, name)
          if fs.isDir(full) then
            st.path = full
            refresh()
          else
            st.status = "File: " .. name
          end
        end
      elseif ev.p1 == keys.backspace then
        if st.path ~= "/" then
          st.path = normalize(fs.getDir(st.path))
          refresh()
        end
      end
    end
  end,
}
