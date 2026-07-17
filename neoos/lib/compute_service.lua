local function safeEval(expr)
  if type(expr) ~= "string" or expr == "" then
    return false, "empty expression"
  end
  if not expr:match("^[%d%+%-%*/%%%(%)%. ]+$") then
    return false, "only arithmetic expression allowed"
  end

  local fn, err = load("return " .. expr, "compute", "t", {})
  if not fn then return false, tostring(err) end
  local ok, result = pcall(fn)
  if not ok then return false, tostring(result) end
  return true, result
end

local function create(net)
  local state = {
    pending = {},
    finished = {},
    seq = 0,
    solved = 0,
  }

  local api = {}

  function api.submit(expr, targetIP)
    if not net then return nil, "network unavailable" end
    state.seq = state.seq + 1
    local id = tostring(os.getComputerID()) .. ":" .. tostring(state.seq)
    state.pending[id] = true

    local ok, err = net.send(targetIP or "*", "compute", {
      kind = "req",
      id = id,
      expr = expr,
      from = net.getIP(),
    })
    if not ok then
      state.pending[id] = nil
      return nil, err or "send failed"
    end
    return id
  end

  function api.poll(id)
    if state.finished[id] then
      local item = state.finished[id]
      state.finished[id] = nil
      state.pending[id] = nil
      return item
    end
    return nil
  end

  function api.getStats()
    local p = 0
    for _ in pairs(state.pending) do p = p + 1 end
    return { pending = p, solved = state.solved }
  end

  function api.handleEvent()
    if not net then return end
    while true do
      local msg = net.recv("compute")
      if not msg then break end

      local data = msg.data or {}
      if data.kind == "req" then
        local ok, result = safeEval(data.expr)
        state.solved = state.solved + 1
        net.send(msg.from, "compute", {
          kind = "res",
          id = data.id,
          ok = ok,
          result = ok and tostring(result) or nil,
          error = ok and nil or tostring(result),
          worker = net.getIP(),
        })
      elseif data.kind == "res" and data.id then
        state.finished[data.id] = data
      end
    end
  end

  return api
end

return {
  create = create,
}
