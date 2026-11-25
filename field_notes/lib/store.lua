-- Field Notes: ticks and notes, kept in the save.
--
-- Each save keeps its own ticks, separately for each checklist, under
-- mod.save key "lists": { [checklist id] = { marks = {}, notes = {} } }.
-- "current" remembers which checklist that save last had open.
--
-- A mark is "done" or "issue".  A note belongs to a flagged line:
--   { tags = { "VISUAL", ... }, text = "...", where = "PEWTER_CITY (12,4)",
--     time = seconds into the session, log = { last log lines }, shot = "png" }
-- Notes made on the web page carry text and tags only.
--
-- The same marks and notes travel as a JSON tick file between the game and
-- the web page (format "field-notes"); Test Checklist's and the old Pink
-- page's "pokepink-checklist" files load too.
-- ------------------

local Json = select(1, ...) -- passed in by main.lua

local M = {}
M.FORMAT = "field-notes"

local Store = {}
Store.__index = Store

function M.new(mod)
  return setmetatable({ mod = mod, lists = {}, marks = {}, notes = {}, id = nil, ready = false }, Store)
end

-- Called once a save exists (the first frame after game.ready); main.lua
-- then opens the save's checklist with use().
function Store:attach()
  if self.ready then return true end
  if not self.mod.game then return false end
  local ok, lists = pcall(self.mod.save.get, self.mod.save, "lists", {})
  if not ok then return false end
  self.lists = type(lists) == "table" and lists or {}
  self.ready = true
  return true
end

-- A different save: drop what's in memory and read it again.
function Store:detach()
  self.ready, self.lists, self.marks, self.notes = false, {}, {}, {}
end

function Store:savedCurrent()
  if not self.ready then return nil end
  local ok, id = pcall(self.mod.save.get, self.mod.save, "current", nil)
  return ok and type(id) == "string" and id or nil
end

-- Point marks and notes at one checklist's tables.  `list` (optional) lets a
-- save that only has Test Checklist ticks adopt the ones whose lines match.
function Store:use(id, list)
  self.id = id
  if not self.ready then
    self.marks, self.notes = {}, {}
    return
  end
  local entry = self.lists[id]
  if type(entry) ~= "table" then
    entry = { marks = {}, notes = {} }
    self.lists[id] = entry
    if list and self.legacy then
      local adopted = 0
      for _, item in ipairs(list.items) do
        local m = self.legacy.marks[item.key]
        if m == "done" or m == "issue" then
          entry.marks[item.key] = m
          entry.notes[item.key] = self.legacy.notes[item.key]
          adopted = adopted + 1
        end
      end
      if adopted > 0 then
        self.mod.log:info("field notes: carried over %d Test Checklist ticks into %s", adopted, id)
        self:save()
      end
    end
  end
  entry.marks = type(entry.marks) == "table" and entry.marks or {}
  entry.notes = type(entry.notes) == "table" and entry.notes or {}
  self.marks, self.notes = entry.marks, entry.notes
  pcall(self.mod.save.set, self.mod.save, "current", id)
end

function Store:save()
  if not self.ready then return end
  pcall(self.mod.save.set, self.mod.save, "lists", self.lists)
end

function Store:replace(marks, notes)
  local entry = self.lists[self.id] or {}
  self.lists[self.id] = entry
  entry.marks, entry.notes = marks, notes
  self.marks, self.notes = marks, notes
  self:save()
end

-- Test Checklist kept { marks, notes } in its own bucket of the save.
function Store:setLegacy(bucket)
  self.legacy = nil
  if type(bucket) == "table" and type(bucket.marks) == "table" and next(bucket.marks) then
    self.legacy = { marks = bucket.marks, notes = type(bucket.notes) == "table" and bucket.notes or {} }
  end
end

-- -------- tick files

function M.encode(info, marks, notes)
  return Json.encode({
    format = M.FORMAT, version = 1,
    checklist = { id = info.id, title = info.title },
    walkthrough = info.title,
    exported = info.exported, from = "game",
    marks = marks, notes = notes,
  }, "  ") .. "\n"
end

-- -> { marks, notes, title, exported } or nil, reason
function M.decode(text)
  local data = Json.decode(text)
  if type(data) ~= "table" or type(data.marks) ~= "table" then
    return nil, "not a tick file"
  end
  if data.format ~= M.FORMAT and data.format ~= "pokepink-checklist" then
    return nil, "not a tick file"
  end
  local marks, notes = {}, {}
  for k, v in pairs(data.marks) do
    if type(k) == "string" and (v == "done" or v == "issue") then marks[k] = v end
  end
  for k, v in pairs(type(data.notes) == "table" and data.notes or {}) do
    if marks[k] == "issue" then
      -- a web note is text, or a table with text and tags
      if type(v) == "string" then v = { text = v } end
      if type(v) == "table" then notes[k] = v end
    end
  end
  local title = type(data.checklist) == "table" and data.checklist.title or data.walkthrough
  return {
    marks = marks, notes = notes,
    title = type(title) == "string" and title or nil,
    id = type(data.checklist) == "table" and data.checklist.id or nil,
    exported = type(data.exported) == "string" and data.exported or nil,
  }
end

return M
