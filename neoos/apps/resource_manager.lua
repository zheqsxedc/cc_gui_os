return {
  id = "resmgr",
  name = "Resource Manager",
  icon = "R",
  minW = 44,
  minH = 12,
  defaultW = 58,
  defaultH = 18,

  init = function(api)
    return {
      expr = "(2+3)*8",
      target = "*",
      pendingId = nil,
      result = "",
      hint = "Enter distribute compute, Tab choose peer",
      stats = api.neo.stats and api.neo.stats() or {},
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    local stats = ctx.api.neo.stats and ctx.api.neo.stats() or {}
    local peers = (ctx.api.neo.net and ctx.api.neo.net.listPeers()) or {}
    local cStats = (ctx.api.neo.compute and ctx.api.neo.compute.getStats and ctx.api.neo.compute.getStats()) or { pending = 0, solved = 0 }

    ctx.clear(colors.white)
    ctx.text(2, 1, "Resource Manager", colors.blue, colors.white)
    ctx.text(2, 2, string.format("mem: %dKB uptime: %ds", stats.memKB or 0, stats.uptime or 0), colors.black, colors.white)
    ctx.text(2, 3, string.format("peers: %d  pending: %d  solved: %d", #peers, cStats.pending or 0, cStats.solved or 0), colors.black, colors.white)
    ctx.text(2, 5, "expr: " .. st.expr, colors.black, colors.white)
    ctx.text(2, 6, "target: " .. st.target, colors.black, colors.white)
    ctx.text(2, 7, "result: " .. tostring(st.result or ""), colors.lime, colors.white)
    ctx.text(2, ctx.h - 1, ctx.truncate(st.hint, ctx.w - 2), colors.gray, colors.white)
  end,

  event = function(ctx, ev)
    local st = ctx.state
    local compute = ctx.api.neo.compute
    local net = ctx.api.neo.net

    if compute and st.pendingId then
      local done = compute.poll(st.pendingId)
      if done then
        st.result = done.ok and ("[" .. tostring(done.worker) .. "] " .. tostring(done.result))
          or ("error: " .. tostring(done.error))
        st.pendingId = nil
      end
    end

    if ev.type == "key" then
      if ev.p1 == keys.backspace then
        st.expr = string.sub(st.expr, 1, math.max(0, #st.expr - 1))
      elseif ev.p1 == keys.tab and net then
        local peers = net.listPeers()
        if #peers > 0 then st.target = peers[1].ip end
      elseif ev.p1 == keys.enter and compute then
        local id, err = compute.submit(st.expr, st.target)
        if id then
          st.pendingId = id
          st.result = "running..."
        else
          st.result = "submit failed: " .. tostring(err)
        end
      end
    elseif ev.type == "char" then
      st.expr = st.expr .. ev.p1
    end
  end,
}
