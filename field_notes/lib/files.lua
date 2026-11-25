-- Field Notes: files in the game's save folder.
--
-- Everything Field Notes reads or writes lives in a field_notes/ folder at
-- the root of the save folder, next to the saves themselves, so it's easy to
-- find from a phone's file app or a PC.  Reads and writes go through the
-- engine's CacheFs with its per-game prefix cleared (the same thing Test
-- Checklist did); listing a folder uses SaveData.listNative, or
-- SaveData.persistenceFs when the save folder is LÖVE's.  All of it needs
-- engine_internals.
-- ------------------

local M = {}

local okFs, CacheFs = pcall(require, "src.import.CacheFs")
local okSd, SaveData = pcall(require, "src.core.SaveData")
M.available = okFs and type(CacheFs) == "table"

-- CacheFs reads and writes under a prefix for the running game; the save
-- root is the empty prefix.
local function atRoot(fn, ...)
  if not M.available or type(fn) ~= "function" then return nil, "no file access" end
  local saved = CacheFs.prefix
  CacheFs.prefix = ""
  local ok, a, b = pcall(fn, ...)
  CacheFs.prefix = saved
  if not ok then return nil, a end
  return a, b
end

function M.read(rel)
  local body = atRoot(CacheFs.readAt, rel)
  if type(body) == "string" then return body end
  return nil
end

function M.exists(rel)
  return M.read(rel) ~= nil
end

function M.write(rel, data)
  local dir = rel:match("^(.*)/[^/]+$")
  if dir then atRoot(CacheFs.createDirectory, dir) end
  local ok, err = atRoot(CacheFs.write, rel, data)
  if not ok then return false, tostring(err or "write failed") end
  return true
end

-- Names (not paths) in a folder under the save root, sorted.
function M.list(dir)
  local names
  local root = M.available and atRoot(CacheFs.root) or nil
  if root and okSd and type(SaveData.listNative) == "function" then
    local ok, items = pcall(SaveData.listNative, root .. "/" .. dir)
    if ok and type(items) == "table" then names = items end
  end
  if not names and okSd and type(SaveData.persistenceFs) == "function" then
    -- the standard (non-portable) save folder is LÖVE's, listed by the engine
    local ok, items = pcall(function() return SaveData.persistenceFs().getDirectoryItems(dir) end)
    if ok and type(items) == "table" then names = items end
  end
  local out = {}
  for _, n in ipairs(names or {}) do
    if n ~= "." and n ~= ".." then out[#out + 1] = n end
  end
  table.sort(out)
  return out
end

-- The first free "<stem>-NNN.<ext>" in dir.
function M.nextName(dir, stem, ext)
  local taken = {}
  for _, n in ipairs(M.list(dir)) do taken[n] = true end
  for n = 1, 9999 do
    local name = ("%s-%03d.%s"):format(stem, n, ext)
    if not taken[name] and not M.exists(dir .. "/" .. name) then return dir .. "/" .. name end
  end
  return nil
end

return M
