local palette = {
  { kind = "set", label = "Set Output", side = "back", value = true },
  { kind = "pulse", label = "Pulse", side = "back", tick = 0.2 },
  { kind = "wait", label = "Wait", sec = 1.0 },
  { kind = "read", label = "Read Input", side = "back", var = "A" },
  { kind = "periph", label = "Peripheral Call", side = "right", method = "isPresent", arg = "" },
}

local function cloneStep(s)
  local t = {}
  for k, v in pairs(s) do t[k] = v end
  return t
end

local function stepLabel(s)
  if s.kind == "set" then
    return "SET " .. s.side .. "=" .. tostring(s.value)
  elseif s.kind == "pulse" then
    return "PULSE " .. s.side .. " " .. tostring(s.tick) .. "s"
  elseif s.kind == "wait" then
    return "WAIT " .. tostring(s.sec) .. "s"
  elseif s.kind == "read" then
    return "READ " .. s.side .. " -> " .. s.var
  elseif s.kind == "periph" then
    return "CALL " .. s.side .. "." .. s.method .. "(" .. s.arg .. ")"
  end
  return "STEP"
end

local function parseArgs(raw)
  local out = {}
  if raw == nil or raw == "" then return out end
  for part in string.gmatch(raw, "[^,]+") do
    local p = string.gsub(part, "^%s+", "")
    p = string.gsub(p, "%s+$", "")
    if p == "true" then
      table.insert(out, true)
    elseif p == "false" then
      table.insert(out, false)
    else
      local n = tonumber(p)
      if n ~= nil then
        table.insert(out, n)
      else
        table.insert(out, p)
      end
    end
  end
  return out
end

return {
  id = "vprog",
  name = "Visual Programmer",
  icon = "VP",
  hidden = true,
  minW = 58,
  minH = 14,
  defaultW = 74,
  defaultH = 20,

  init = function()
    return {
      palette = palette,
      psel = 1,
      steps = {},
      selected = 1,
      mode = "normal",
      input = "",
      status = "A add  X delete  E edit  R run  Space stop",
      vars = {},
      running = false,
      pc = 1,
      timerId = nil,
      pulseSide = nil,
      pulseTimer = nil,
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    ctx.clear(colors.white)

    local split = 22
    if split >= ctx.w - 16 then split = math.floor(ctx.w / 3) end

    ctx.fill(1, 1, split, 1, colors.lightGray)
    ctx.fill(split + 1, 1, ctx.w - split, 1, colors.lightGray)
    ctx.text(2, 1, "Palette", colors.black, colors.lightGray)
    ctx.text(split + 2, 1, "Flow", colors.black, colors.lightGray)

    local maxRows = ctx.h - 4
    for i = 1, maxRows do
      local y = i + 1
      ctx.fill(1, y, split, 1, colors.white)
      local item = st.palette[i]
      if item then
        local bg = (i == st.psel) and colors.lightBlue or colors.white
        local fg = (i == st.psel) and colors.white or colors.black
        ctx.fill(1, y, split, 1, bg)
        ctx.text(2, y, ctx.truncate(item.label, split - 2), fg, bg)
      end
    end

    for i = 1, maxRows do
      local y = i + 1
      ctx.fill(split + 1, y, ctx.w - split, 1, colors.white)
      local step = st.steps[i]
      if step then
        local bg = (i == st.selected) and colors.lightBlue or colors.white
        local fg = (i == st.selected) and colors.white or colors.black
        ctx.fill(split + 1, y, ctx.w - split, 1, bg)
        local mark = (st.running and st.pc == i) and "> " or "  "
        ctx.text(split + 2, y, ctx.truncate(mark .. stepLabel(step), ctx.w - split - 2), fg, bg)
      end
    end

    local info = "Vars: "
    local count = 0
    for k, v in pairs(st.vars) do
      info = info .. k .. "=" .. tostring(v) .. " "
      count = count + 1
      if count >= 3 then break end
    end
    ctx.text(1, ctx.h - 1, ctx.truncate(info, ctx.w), colors.gray, colors.white)

    if st.mode == "edit" then
      ctx.fill(1, ctx.h, ctx.w, 1, colors.black)
      ctx.text(1, ctx.h, ctx.truncate("Edit> " .. st.input, ctx.w), colors.lime, colors.black)
    else
      ctx.fill(1, ctx.h, ctx.w, 1, colors.gray)
      ctx.text(1, ctx.h, ctx.truncate(st.status, ctx.w), colors.white, colors.gray)
    end
  end,

  event = function(ctx, ev)
    local st = ctx.state

    local function startRun()
      if #st.steps == 0 then
        st.status = "No steps"
        return
      end
      st.running = true
      st.pc = 1
      st.timerId = os.startTimer(0)
      st.status = "Running"
    end

    local function stopRun()
      st.running = false
      st.timerId = nil
      if st.pulseSide then
        redstone.setOutput(st.pulseSide, false)
      end
      st.pulseSide = nil
      st.pulseTimer = nil
      st.status = "Stopped"
    end

    local function runStep(step)
      if step.kind == "set" then
        redstone.setOutput(step.side, step.value)
        st.status = "SET " .. step.side
        st.timerId = os.startTimer(0)
      elseif step.kind == "pulse" then
        redstone.setOutput(step.side, true)
        st.pulseSide = step.side
        st.pulseTimer = os.startTimer(step.tick)
      elseif step.kind == "wait" then
        st.timerId = os.startTimer(step.sec)
      elseif step.kind == "read" then
        st.vars[step.var] = redstone.getInput(step.side)
        st.status = step.var .. "=" .. tostring(st.vars[step.var])
        st.timerId = os.startTimer(0)
      elseif step.kind == "periph" then
        local args = parseArgs(step.arg)
        local ok, out = pcall(function()
          return peripheral.call(step.side, step.method, table.unpack(args))
        end)
        if ok then
          st.status = "CALL ok: " .. tostring(out)
        else
          st.status = "CALL fail"
        end
        st.timerId = os.startTimer(0)
      else
        st.timerId = os.startTimer(0)
      end
    end

    if ev.type == "timer" then
      if st.pulseTimer and ev.p1 == st.pulseTimer then
        if st.pulseSide then redstone.setOutput(st.pulseSide, false) end
        st.pulseSide = nil
        st.pulseTimer = nil
        st.timerId = os.startTimer(0)
        return
      end

      if st.running and st.timerId and ev.p1 == st.timerId then
        st.timerId = nil
        if st.pc > #st.steps then
          stopRun()
          st.status = "Run complete"
          return
        end
        local step = st.steps[st.pc]
        st.pc = st.pc + 1
        runStep(step)
      end
      return
    end

    if st.mode == "edit" then
      if ev.type == "char" then
        st.input = st.input .. ev.p1
      elseif ev.type == "paste" then
        st.input = st.input .. ev.p1
      elseif ev.type == "key" then
        if ev.p1 == keys.backspace then
          st.input = string.sub(st.input, 1, math.max(0, #st.input - 1))
        elseif ev.p1 == keys.enter then
          local step = st.steps[st.selected]
          if step then
            if step.kind == "set" then
              local side, raw = string.match(st.input, "(%a+)%s+(%S+)")
              if side then step.side = side end
              if raw then
                step.value = (raw == "1" or raw == "true" or raw == "on")
              end
            elseif step.kind == "pulse" then
              local side, t = string.match(st.input, "(%a+)%s+([%d%.]+)")
              if side then step.side = side end
              if t then step.tick = tonumber(t) or step.tick end
            elseif step.kind == "wait" then
              step.sec = tonumber(st.input) or step.sec
            elseif step.kind == "read" then
              local side, var = string.match(st.input, "(%a+)%s+(%w+)")
              if side then step.side = side end
              if var then step.var = var end
            elseif step.kind == "periph" then
              local side, method, arg = string.match(st.input, "(%a+)%s+(%w+)%s*(.*)")
              if side then step.side = side end
              if method then step.method = method end
              if arg ~= nil then step.arg = arg end
            end
          end
          st.mode = "normal"
          st.input = ""
          st.status = "Edited"
        elseif ev.p1 == keys.escape then
          st.mode = "normal"
          st.input = ""
          st.status = "Edit cancelled"
        end
      end
      return
    end

    if ev.type == "mouse_click" then
      local split = 22
      if split >= ctx.w - 16 then split = math.floor(ctx.w / 3) end
      if ev.y >= 2 and ev.y <= (ctx.h - 2) then
        local idx = ev.y - 1
        if ev.x <= split then
          st.psel = math.max(1, math.min(#st.palette, idx))
        elseif ev.x > split then
          st.selected = math.max(1, math.min(math.max(1, #st.steps), idx))
        end
      end
    elseif ev.type == "key" then
      if ev.p1 == keys.a then
        local base = st.palette[st.psel]
        if base then
          table.insert(st.steps, cloneStep(base))
          st.selected = #st.steps
          st.status = "Step added"
        end
      elseif ev.p1 == keys.x then
        if #st.steps > 0 then
          table.remove(st.steps, st.selected)
          st.selected = math.max(1, math.min(st.selected, math.max(1, #st.steps)))
          st.status = "Step deleted"
        end
      elseif ev.p1 == keys.up then
        st.selected = math.max(1, st.selected - 1)
      elseif ev.p1 == keys.down then
        st.selected = math.min(math.max(1, #st.steps), st.selected + 1)
      elseif ev.p1 == keys.left then
        st.psel = math.max(1, st.psel - 1)
      elseif ev.p1 == keys.right then
        st.psel = math.min(#st.palette, st.psel + 1)
      elseif ev.p1 == keys.e then
        local step = st.steps[st.selected]
        if step then
          st.mode = "edit"
          if step.kind == "set" then
            st.input = step.side .. " " .. tostring(step.value)
            st.status = "set: <side> <true|false>"
          elseif step.kind == "pulse" then
            st.input = step.side .. " " .. tostring(step.tick)
            st.status = "pulse: <side> <seconds>"
          elseif step.kind == "wait" then
            st.input = tostring(step.sec)
            st.status = "wait: <seconds>"
          elseif step.kind == "read" then
            st.input = step.side .. " " .. step.var
            st.status = "read: <side> <var>"
          elseif step.kind == "periph" then
            st.input = step.side .. " " .. step.method .. " " .. step.arg
            st.status = "periph: <side> <method> <arg1,arg2>"
          end
        end
      elseif ev.p1 == keys.r then
        startRun()
      elseif ev.p1 == keys.space then
        stopRun()
      end
    end
  end,
}
