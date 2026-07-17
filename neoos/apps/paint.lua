return {
  id = "paint",
  name = "Paint",
  icon = "Pt",
  minW = 30,
  minH = 10,
  defaultW = 44,
  defaultH = 16,

  init = function()
    return {
      color = colors.black,
      pixels = {},
      hint = "Click to draw, C clear, 1-8 switch color",
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.white)
    local canvasTop = 3
    local canvasH = ctx.h - 4

    for y = 1, canvasH do
      for x = 1, ctx.w - 2 do
        local k = x .. ":" .. y
        local c = st.pixels[k] or colors.white
        ctx.fill(x + 1, y + canvasTop - 1, 1, 1, c)
      end
    end

    ctx.fill(1, 1, ctx.w, 1, colors.lightGray)
    ctx.text(2, 1, st.hint, colors.black, colors.lightGray)
    ctx.text(2, 2, "color=" .. tostring(st.color), colors.black, colors.white)
  end,

  event = function(ctx, ev)
    local st = ctx.state
    if ev.type == "mouse_click" then
      local x = ev.x - 1
      local y = ev.y - 2
      if x >= 1 and y >= 1 and x <= (ctx.w - 2) and y <= (ctx.h - 4) then
        st.pixels[x .. ":" .. y] = st.color
      end
    elseif ev.type == "key" then
      if ev.p1 == keys.c then
        st.pixels = {}
      elseif ev.p1 == keys.one then st.color = colors.white
      elseif ev.p1 == keys.two then st.color = colors.orange
      elseif ev.p1 == keys.three then st.color = colors.magenta
      elseif ev.p1 == keys.four then st.color = colors.lightBlue
      elseif ev.p1 == keys.five then st.color = colors.yellow
      elseif ev.p1 == keys.six then st.color = colors.lime
      elseif ev.p1 == keys.seven then st.color = colors.red
      elseif ev.p1 == keys.eight then st.color = colors.black
      end
    end
  end,
}
