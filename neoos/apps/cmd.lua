return {
  id = "cmd",
  name = "CMD",
  icon = "C",
  minW = 44,
  minH = 12,
  defaultW = 64,
  defaultH = 18,

  init = function(api)
    local shellx = api.neo.require("shellx")
    return {
      shellx = shellx,
      cwd = "/",
      input = "",
      lines = {
        "NeoOS CMD",
        "Type help",
      },
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.black)
    local viewH = ctx.h - 1
    local start = math.max(1, #st.lines - viewH + 1)
    local row = 1
    for i = start, #st.lines do
      ctx.text(1, row, ctx.truncate(st.lines[i], ctx.w), colors.white, colors.black)
      row = row + 1
    end

    local prompt = st.cwd .. "> " .. st.input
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
    if ev.type == "char" or ev.type == "paste" then
      st.input = st.input .. ev.p1
    elseif ev.type == "key" then
      if ev.p1 == keys.backspace then
        st.input = string.sub(st.input, 1, math.max(0, #st.input - 1))
      elseif ev.p1 == keys.enter then
        local cmdline = st.input
        st.input = ""
        st.lines[#st.lines + 1] = st.cwd .. "> " .. cmdline
        local out = st.shellx and st.shellx.exec(st, ctx.api, cmdline) or { "shell unavailable" }
        for i = 1, #out do st.lines[#st.lines + 1] = out[i] end
      end
    end
  end,
}
