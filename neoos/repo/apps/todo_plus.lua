return {
  id = "todo_plus",
  name = "Todo Plus",
  icon = "T",
  minW = 28,
  minH = 10,
  defaultW = 36,
  defaultH = 14,

  init = function(api)
    local fsx = api.neo.require("fsx")
    local dataFile = "/neoos/data/todo_plus.db"

    local items = {}
    if fsx then
      local raw = fsx.readAll(dataFile)
      local saved = raw and textutils.unserialize(raw) or nil
      if type(saved) == "table" then items = saved end
    end

    return {
      fsx = fsx,
      dataFile = dataFile,
      items = items,
      input = "",
      selected = 1,
      hint = "Type and Enter to add, Del to remove",
    }
  end,

  draw = function(ctx)
    local s = ctx.state
    ctx.clear(colors.white)
    ctx.text(2, 1, "Todo Plus", colors.blue, colors.white)
    ctx.text(2, 2, s.hint, colors.black, colors.white)

    local maxRows = ctx.h - 5
    for i = 1, math.min(#s.items, maxRows) do
      local bg = (i == s.selected) and colors.lightBlue or colors.white
      ctx.fill(2, i + 2, ctx.w - 2, 1, bg)
      ctx.text(3, i + 2, "- " .. s.items[i], colors.black, bg)
    end

    ctx.fill(2, ctx.h - 1, ctx.w - 2, 1, colors.lightGray)
    ctx.text(3, ctx.h - 1, s.input, colors.black, colors.lightGray)
  end,

  event = function(ctx, ev)
    local s = ctx.state

    local function save()
      if not s.fsx then return end
      s.fsx.writeAll(s.dataFile, textutils.serialize(s.items))
    end

    if ev.type == "char" then
      s.input = s.input .. ev.p1
      return
    elseif ev.type == "key" then
      if ev.p1 == keys.backspace then
        s.input = string.sub(s.input, 1, math.max(0, #s.input - 1))
      elseif ev.p1 == keys.enter then
        if s.input ~= "" then
          table.insert(s.items, s.input)
          s.input = ""
          s.selected = #s.items
          save()
        end
      elseif ev.p1 == keys.delete then
        if s.items[s.selected] then
          table.remove(s.items, s.selected)
          s.selected = math.max(1, math.min(s.selected, #s.items))
          save()
        end
      elseif ev.p1 == keys.up then
        s.selected = math.max(1, s.selected - 1)
      elseif ev.p1 == keys.down then
        s.selected = math.min(math.max(#s.items, 1), s.selected + 1)
      end
    end
  end,
}
