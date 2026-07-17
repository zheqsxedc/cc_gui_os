return {
  id = "clock",
  name = "Clock",
  icon = "T",
  minW = 24,
  minH = 8,
  defaultW = 30,
  defaultH = 10,

  init = function()
    return {}
  end,

  draw = function(ctx)
    local now = textutils.formatTime(os.time(), true)
    local day = "Day " .. tostring(os.day())

    ctx.clear(colors.black)
    ctx.fill(2, 2, ctx.w - 2, ctx.h - 2, colors.black)
    ctx.text(math.max(1, math.floor((ctx.w - #now) / 2)), math.floor(ctx.h / 2), now, colors.lime, colors.black)
    ctx.text(math.max(1, math.floor((ctx.w - #day) / 2)), math.floor(ctx.h / 2) + 2, day, colors.lightGray, colors.black)
  end,

  event = function() end,
}
