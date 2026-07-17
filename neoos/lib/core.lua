local core = {}

function core.clamp(v, minV, maxV)
  if v < minV then return minV end
  if v > maxV then return maxV end
  return v
end

function core.truncate(s, len)
  s = tostring(s or "")
  if #s <= len then return s end
  if len <= 3 then return string.sub(s, 1, len) end
  return string.sub(s, 1, len - 3) .. "..."
end

function core.splitLines(s)
  local out = {}
  s = tostring(s or "")
  for line in string.gmatch(s, "([^\n]*)\n?") do
    if line == "" and #out > 0 and out[#out] == "" then break end
    table.insert(out, line)
  end
  if #out == 0 then out = {""} end
  return out
end

function core.shallowCopy(t)
  local out = {}
  for k, v in pairs(t or {}) do
    out[k] = v
  end
  return out
end

function core.safeCall(fn, ...)
  local ok, a, b, c, d = pcall(fn, ...)
  if not ok then return false, tostring(a) end
  return true, a, b, c, d
end

return core
