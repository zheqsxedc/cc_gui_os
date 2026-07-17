local function createBus()
  local map = {}
  local nextId = 1

  local function on(eventName, handler)
    if type(eventName) ~= "string" or type(handler) ~= "function" then return nil end
    local id = nextId
    nextId = nextId + 1
    if not map[eventName] then map[eventName] = {} end
    table.insert(map[eventName], { id = id, fn = handler })
    return id
  end

  local function off(eventName, id)
    local list = map[eventName]
    if not list then return false end
    for i = 1, #list do
      if list[i].id == id then
        table.remove(list, i)
        return true
      end
    end
    return false
  end

  local function emit(eventName, payload)
    local list = map[eventName]
    if not list then return 0 end
    local called = 0
    for i = 1, #list do
      local ok = pcall(list[i].fn, payload)
      if ok then called = called + 1 end
    end
    return called
  end

  return {
    on = on,
    off = off,
    emit = emit,
  }
end

return {
  create = createBus,
}
