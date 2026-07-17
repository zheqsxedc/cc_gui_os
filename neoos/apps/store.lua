return {
  id = "store",
  name = "App Store",
  icon = "S",
  minW = 38,
  minH = 12,
  defaultW = 46,
  defaultH = 16,

  init = function(api)
    local pkg, err = api.neo.require("package")
    local ui = api.neo.require("ui")
    if not pkg then
      return { err = err or "package lib missing", selected = 1, items = {}, installed = {} }
    end

    local items, lErr = pkg.listAvailable()
    return {
      pkg = pkg,
      ui = ui,
      err = lErr,
      selected = 1,
      items = items or {},
      installed = pkg.listInstalled() or {},
      hint = "Enter install/update, Del uninstall, R reload",
    }
  end,

  draw = function(ctx)
    local s = ctx.state
    local ui = s.ui

    ctx.clear(colors.white)
    ctx.text(2, 1, "NeoOS App Store", colors.blue, colors.white)
    if s.err then
      ctx.text(2, 2, "Error: " .. tostring(s.err), colors.red, colors.white)
      return
    end

    ctx.text(2, 2, s.hint, colors.black, colors.white)

    for i = 1, math.min(#s.items, ctx.h - 4) do
      local row = i + 2
      local idx = i
      local item = s.items[idx]
      local installed = s.installed[item.id] ~= nil
      local active = (idx == s.selected)

      local bg = active and colors.lightBlue or colors.white
      ctx.fill(2, row, ctx.w - 2, 1, bg)

      local left = string.format("%s (%s)", item.name or item.id, item.version or "?")
      local right = installed and "Installed" or "Available"
      ctx.text(3, row, left, colors.black, bg)
      ctx.text(ctx.w - #right - 1, row, right, installed and colors.lime or colors.gray, bg)
    end

    if #s.items == 0 then
      ctx.text(2, 4, "No package in repository", colors.gray, colors.white)
    else
      local sel = s.items[s.selected]
      if sel then
        ctx.text(2, ctx.h - 1, (sel.description or "No description"), colors.black, colors.white)
      end
    end

    if ui then
      ui.button(ctx, 2, ctx.h - 2, 10, 1, "Install", false)
      ui.button(ctx, 14, ctx.h - 2, 12, 1, "Uninstall", false)
      ui.button(ctx, 28, ctx.h - 2, 10, 1, "Reload", false)
    end
  end,

  event = function(ctx, ev)
    local s = ctx.state
    if s.err or not s.pkg then return end

    local function refresh(msg)
      local items, err = s.pkg.listAvailable()
      s.items = items or {}
      s.installed = s.pkg.listInstalled() or {}
      s.err = err
      s.selected = math.max(1, math.min(s.selected, math.max(#s.items, 1)))
      if msg then s.hint = msg end
    end

    local function installSelected()
      local item = s.items[s.selected]
      if not item then return end
      local ok, err = s.pkg.install(item.id)
      if ok then
        s.hint = "Installed: " .. item.id
        if ctx.api and ctx.api.neo then ctx.api.neo.reloadApps() end
      else
        s.hint = "Install failed: " .. tostring(err)
      end
      refresh()
    end

    local function uninstallSelected()
      local item = s.items[s.selected]
      if not item then return end
      local ok, err = s.pkg.uninstall(item.id)
      if ok then
        s.hint = "Removed: " .. item.id
        if ctx.api and ctx.api.neo then ctx.api.neo.reloadApps() end
      else
        s.hint = "Remove failed: " .. tostring(err)
      end
      refresh()
    end

    if ev.type == "key" then
      if ev.p1 == keys.up then
        s.selected = math.max(1, s.selected - 1)
      elseif ev.p1 == keys.down then
        s.selected = math.min(math.max(#s.items, 1), s.selected + 1)
      elseif ev.p1 == keys.enter then
        installSelected()
      elseif ev.p1 == keys.delete then
        uninstallSelected()
      elseif ev.p1 == keys.r then
        refresh("Repository reloaded")
      end
      return
    end

    if ev.type == "mouse_click" then
      if ev.y >= 3 and ev.y <= (ctx.h - 2) then
        local idx = ev.y - 2
        if idx >= 1 and idx <= #s.items then s.selected = idx end
      elseif ev.y == ctx.h - 2 then
        if ev.x >= 2 and ev.x <= 11 then
          installSelected()
        elseif ev.x >= 14 and ev.x <= 25 then
          uninstallSelected()
        elseif ev.x >= 28 and ev.x <= 37 then
          refresh("Repository reloaded")
        end
      end
    end
  end,
}
