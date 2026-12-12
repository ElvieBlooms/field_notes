-- Field Notes: reads a markdown checklist into sections and items.
--
-- "# Title" names the list, "## Heading" starts a section and "- [ ] text"
-- (or "- [x] text") is an item; everything else is left out, and so is
-- anything inside <!-- --> comments.  Sections with no items aren't shown.
--
-- An item's key is "section|text" after bold, code and link markup are
-- removed, so ticks survive the file being edited around them.  This is the
-- same key Test Checklist and the web page use.
--
-- A line can end with settings in braces, which are left out of the text
-- and the key:
--   {only: red, blue}     shown only when playing those versions
--   {map: PEWTER_CITY}    ticks itself when you enter that map
--   {map: MT_MOON*}       ...or any map whose id starts that way
--   {caught: PIKACHU}     ticks itself when you catch one
--   {flag: EVENT_NAME}    ticks itself when that story flag is set
-- Several go in one pair of braces with ";" between them.  A heading can
-- take {only: ...} too.  Auto-ticks only fill a blank line; they never undo
-- a tick or a flag.
-- ------------------

local M = {}

M.VERSIONS = { "red", "blue", "yellow", "gold", "silver", "crystal",
  "ruby", "sapphire", "emerald", "firered", "leafgreen" }
local KNOWN = {}
for _, v in ipairs(M.VERSIONS) do KNOWN[v] = true end
-- the generation names and pairs the engine's manifest takes, for convenience
local GROUPS = {
  gen1 = { "red", "blue", "yellow" }, gen2 = { "gold", "silver", "crystal" },
  gen3 = { "ruby", "sapphire", "emerald", "firered", "leafgreen" },
  rse = { "ruby", "sapphire", "emerald" }, frlg = { "firered", "leafgreen" },
}

-- Quick tags for a flagged line, for when there's no keyboard to write a note.
M.TAGS = { "VISUAL", "TEXT", "AUDIO", "CRASH", "SOFTLOCK" }

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function clean(text)
  text = text:gsub("%*%*(.-)%*%*", "%1"):gsub("`(.-)`", "%1")
  text = text:gsub("%[(.-)%]%((.-)%)", "%1")
  return trim(text)
end

-- Map ids differ in spelling between games (PALLET_TOWN, FR_PALLET_TOWN,
-- MAP_ROUTE101, Route101, SEVII_ONE_ISLAND), so both sides are compared
-- without case, underscores or those prefixes.
function M.normId(id)
  local s = tostring(id or ""):upper()
  s = s:gsub("^MAP_", ""):gsub("^FR_", ""):gsub("^SEVII_", "")
  return (s:gsub("[^%w]", ""))
end

-- "text {a: b; c: d} {e: f}" -> "text", { {key, value}, ... }
local function settings(text)
  local found = {}
  while true do
    local before, inner = text:match("^(.-)%s*{([^{}]*)}%s*$")
    if not before then break end
    local group, plain = {}, false
    for part in inner:gmatch("[^;]+") do
      local k, v = part:match("^%s*([%a_]+)%s*:%s*(.-)%s*$")
      if not k then plain = true break end
      group[#group + 1] = { k:lower(), v }
    end
    -- braces that aren't settings stay in the text
    if plain or #group == 0 then break end
    for i = #group, 1, -1 do table.insert(found, 1, group[i]) end
    text = before
  end
  return text, found
end

local function versionsOf(value)
  local set, any = {}, false
  for word in value:gmatch("[%w_]+") do
    word = word:lower()
    local group = GROUPS[word]
    if group then
      for _, v in ipairs(group) do set[v] = true end
      any = true
    elseif KNOWN[word] then
      set[word], any = true, true
    end
  end
  return any and set or nil
end

local function readSettings(found, into)
  for _, kv in ipairs(found) do
    local k, v = kv[1], kv[2]
    if k == "only" then
      into.only = versionsOf(v) or into.only
    elseif k == "goal" then
      -- where to go for this line, for tools like Infinite Mankeys' DIRECT
      -- mode; never ticks anything
      into.goals = into.goals or {}
      for one in v:gmatch("[^,]+") do
        one = trim(one)
        local prefix = one:sub(-1) == "*"
        if prefix then one = one:sub(1, -2) end
        if one ~= "" then into.goals[#into.goals + 1] = { value = M.normId(one), prefix = prefix } end
      end
    elseif k == "map" or k == "caught" or k == "flag" then
      into.auto = into.auto or {}
      for one in v:gmatch("[^,]+") do
        one = trim(one)
        local prefix = one:sub(-1) == "*"
        if prefix then one = one:sub(1, -2) end
        if one ~= "" then
          into.auto[#into.auto + 1] = {
            kind = k, prefix = prefix,
            value = k == "flag" and one or M.normId(one),
          }
        end
      end
    end
  end
end

local function shownFor(only, version)
  return not only or not version or only[version] == true
end

-- opts.version (a version id) leaves out lines marked {only: ...} for other
-- versions.  Without it every line is kept, and list.versions says which
-- versions the file names, so a picker can offer them.
function M.parse(body, opts)
  opts = opts or {}
  local version = opts.version and tostring(opts.version):lower() or nil
  local list = { title = "Checklist", sections = {}, items = {}, versions = {}, autos = 0 }
  local section, hidden, inComment = nil, false, false
  local function noteVersions(only)
    if only then for v in pairs(only) do list.versions[v] = true end end
  end
  for raw in (body or ""):gmatch("[^\r\n]+") do
    local line = raw
    if inComment then
      if line:find("-->", 1, true) then inComment = false end
      line = ""
    elseif line:find("^%s*<!%-%-") then
      if not line:find("-->", 1, true) then inComment = true end
      line = ""
    end
    local title = line:match("^#%s+(.+)$")
    local heading = line:match("^##%s+(.+)$")
    local item = line:match("^%s*[-*]%s+%[[ xX]%]%s+(.+)$")
    if title and #list.sections == 0 and not section then
      list.title = clean((settings(title)))
    elseif heading then
      local text, found = settings(heading)
      local s = { title = clean(text), first = #list.items + 1, last = #list.items }
      readSettings(found, s)
      noteVersions(s.only)
      hidden = not shownFor(s.only, version)
      section = s
      if not hidden then list.sections[#list.sections + 1] = s end
    elseif item and not hidden then
      if not section then
        section = { title = "General", first = #list.items + 1, last = #list.items }
        list.sections[#list.sections + 1] = section
      end
      local text, found = settings(item)
      local entry = { section = section, text = clean(text) }
      readSettings(found, entry)
      noteVersions(entry.only)
      if shownFor(entry.only, version) and entry.text ~= "" then
        entry.key = section.title .. "|" .. entry.text
        list.items[#list.items + 1] = entry
        section.last = #list.items
        if entry.auto then list.autos = list.autos + 1 end
      end
    end
  end
  local kept = {}
  for _, s in ipairs(list.sections) do
    if s.last >= s.first then kept[#kept + 1] = s end
  end
  list.sections = kept
  return list
end

-- Does an auto-tick rule match something that just happened?
-- kind is "map", "caught" or "flag"; value is the raw id from the game.
function M.autoMatches(rule, kind, value)
  if rule.kind ~= kind then return false end
  if kind == "flag" then return tostring(value) == rule.value end
  local v = M.normId(value)
  if rule.prefix then return v:sub(1, #rule.value) == rule.value end
  return v == rule.value
end

-- none -> done -> issue -> none
function M.nextMark(mark)
  if mark == nil then return "done" end
  if mark == "done" then return "issue" end
  return nil
end

function M.counts(list, marks, from, to)
  local done, issues, total = 0, 0, 0
  for i = from or 1, to or #list.items do
    local m = marks[list.items[i].key]
    total = total + 1
    if m == "done" then done = done + 1 elseif m == "issue" then issues = issues + 1 end
  end
  return done, issues, total
end

return M
