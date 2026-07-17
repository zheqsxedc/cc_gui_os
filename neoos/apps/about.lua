return {
  id = "about",
  name = "About",
  icon = "i",
  minW = 30,
  minH = 10,
  defaultW = 40,
  defaultH = 12,

  init = function()
    return {}
  end,

  draw = function(ctx)
    ctx.clear(colors.white)
    ctx.text(2, 2, "NeoOS 1.0", colors.black, colors.white)
    ctx.text(2, 4, "Target: Minecraft 1.21.1 + NeoForge", colors.black, colors.white)
    ctx.text(2, 5, "Runtime: ComputerCraft / CC:Tweaked API", colors.black, colors.white)
    ctx.text(2, 7, "Features:", colors.black, colors.white)
    ctx.text(4, 8, "- Window management", colors.black, colors.white)
    ctx.text(4, 9, "- App framework", colors.black, colors.white)
    ctx.text(4, 10, "- External monitor panel", colors.black, colors.white)
  end,

  event = function() end,
}
