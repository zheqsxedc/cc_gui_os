return {
  id = "my_app",
  name = "My App",
  icon = "A",
  hidden = true,
  minW = 24,
  minH = 8,
  defaultW = 34,
  defaultH = 12,

  init = function(api)
    local core = api.neo.require("core")
    return {
      message = "Hello NeoOS",
      apiReady = (api ~= nil),
      hasCore = (core ~= nil),
    }
  end,

  draw = function(ctx)
    ctx.clear(colors.white)
    ctx.text(2, 2, "Custom app template", colors.black, colors.white)
    ctx.text(2, 4, ctx.state.message, colors.black, colors.white)
  end,

  event = function(ctx, ev)
    if ev.type == "mouse_click" then
      ctx.state.message = "Clicked at " .. ev.x .. "," .. ev.y
    elseif ev.type == "key" and ev.p1 == keys.delete then
      ctx.state.message = "Reset"
    elseif ev.type == "key" and ev.p1 == keys.f5 then
      if ctx.api and ctx.api.neo then
        ctx.api.neo.reloadApps()
        ctx.state.message = "Reload apps requested"
      end
    end
  end,
}
