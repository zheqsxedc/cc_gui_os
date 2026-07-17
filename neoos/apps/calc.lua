local function safeEval(expr)
  local env = {
    math = math,
    tonumber = tonumber,
    tostring = tostring,
    abs = math.abs,
    sqrt = math.sqrt,
    sin = math.sin,
    cos = math.cos,
    tan = math.tan,
    log = math.log,
    exp = math.exp,
    pi = math.pi,
  }

  local chunk, err = load("return " .. expr, "calc", "t", env)
  if not chunk then return nil, err end

  local ok, out = pcall(chunk)
  if not ok then return nil, out end
  return out, nil
end

return {
  id = "calc",
  name = "Calculator",
  icon = "C",
  minW = 28,
  minH = 8,
  defaultW = 38,
  defaultH = 12,

  init = function()
    return {
      expr = "",
      result = "",
      tip = "Type formula then Enter",
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.white)

    ctx.text(2, 2, "Expression:", colors.black, colors.white)
    ctx.fill(2, 3, ctx.w - 3, 1, colors.lightGray)
    ctx.text(2, 3, ctx.truncate(st.expr, ctx.w - 3), colors.black, colors.lightGray)

    ctx.text(2, 5, "Result:", colors.black, colors.white)
    ctx.fill(2, 6, ctx.w - 3, 1, colors.black)
    ctx.text(2, 6, ctx.truncate(st.result, ctx.w - 3), colors.white, colors.black)

    ctx.text(2, ctx.h, ctx.truncate(st.tip, ctx.w - 2), colors.gray, colors.white)
  end,

  event = function(ctx, ev)
    local st = ctx.state
    if ev.type == "char" then
      st.expr = st.expr .. ev.p1
    elseif ev.type == "key" then
      if ev.p1 == keys.backspace then
        st.expr = string.sub(st.expr, 1, math.max(0, #st.expr - 1))
      elseif ev.p1 == keys.enter then
        if st.expr == "" then return end
        local out, err = safeEval(st.expr)
        if err then
          st.result = "Error"
          st.tip = tostring(err)
        else
          st.result = tostring(out)
          st.tip = "OK"
        end
      elseif ev.p1 == keys.delete then
        st.expr = ""
        st.result = ""
        st.tip = "Cleared"
      end
    end
  end,
}
