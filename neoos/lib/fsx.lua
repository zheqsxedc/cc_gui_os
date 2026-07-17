local fsx = {}

function fsx.ensureDir(path)
  if fs.exists(path) then
    return fs.isDir(path), "path exists as file"
  end
  fs.makeDir(path)
  return true
end

function fsx.readAll(path)
  if not fs.exists(path) or fs.isDir(path) then
    return nil, "file not found"
  end
  local h = fs.open(path, "r")
  if not h then return nil, "open failed" end
  local data = h.readAll()
  h.close()
  return data
end

function fsx.writeAll(path, text)
  local dir = fs.getDir(path)
  if dir and dir ~= "" then fsx.ensureDir(dir) end
  local h = fs.open(path, "w")
  if not h then return false, "open failed" end
  h.write(text or "")
  h.close()
  return true
end

function fsx.copyTree(src, dst)
  if not fs.exists(src) then return false, "source missing" end
  if fs.isDir(src) then
    fsx.ensureDir(dst)
    local items = fs.list(src)
    for i = 1, #items do
      local name = items[i]
      local ok, err = fsx.copyTree(fs.combine(src, name), fs.combine(dst, name))
      if not ok then return false, err end
    end
    return true
  end

  local dir = fs.getDir(dst)
  if dir and dir ~= "" then fsx.ensureDir(dir) end
  if fs.exists(dst) then fs.delete(dst) end
  fs.copy(src, dst)
  return true
end

return fsx
