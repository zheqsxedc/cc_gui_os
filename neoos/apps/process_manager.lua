return {
  id = "procman",
  name = "Process Manager",
  icon = "M",
  minW = 40,
  minH = 12,
  defaultW = 54,
  defaultH = 16,

  init = function()
    return { selected = 1, hint = "Enter focus, Del kill, F5 refresh" }
  end,

  draw = function(ctx)
    local st = ctx.state
    local list = (ctx.api.neo.listProcesses and ctx.api.neo.listProcesses()) or {}
    ctx.clear(colors.white)
    ctx.text(2, 1, "Process Manager", colors.blue, colors.white)
    ctx.text(2, 2, st.hint, colors.black, colors.white)

    for i = 1, math.min(#list, ctx.h - 4) do
      local p = list[i]
      local bg = (i == st.selected) and colors.lightBlue or colors.white
      local mark = p.focused and "*" or " "
      local line = string.format("%s %d %-10s %s", mark, p.id, p.appId, p.title)
      ctx.fill(2, i + 2, ctx.w - 2, 1, bg)
      ctx.text(3, i + 2, ctx.truncate(line, ctx.w - 4), colors.black, bg)
    end
  end,

  event = function(ctx, ev)
    local st = ctx.state
    local list = (ctx.api.neo.listProcesses and ctx.api.neo.listProcesses()) or {}

    if ev.type == "key" then
      if ev.p1 == keys.up then
        st.selected = math.max(1, st.selected - 1)
      elseif ev.p1 == keys.down then
        st.selected = math.min(math.max(#list, 1), st.selected + 1)
      elseif ev.p1 == keys.enter then
        local p = list[st.selected]
        if p and ctx.api.neo.focusProcess then ctx.api.neo.focusProcess(p.id) end
      elseif ev.p1 == keys.delete then
        local p = list[st.selected]
        if p and p.appId ~= "procman" and ctx.api.neo.killProcess then
          ctx.api.neo.killProcess(p.id)
          st.selected = math.max(1, st.selected - 1)
        end
      end
    elseif ev.type == "mouse_click" then
      if ev.y >= 3 and ev.y <= (ctx.h - 1) then
        local idx = ev.y - 2
        if idx <= #list then st.selected = idx end
      end
    end
  end,
}
