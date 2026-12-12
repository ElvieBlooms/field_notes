-- Field Notes: runs main.lua against a stand-in engine, without LÖVE.
-- Checks the flows end to end: opening the game's checklist, ticking and
-- flagging on the second screen, quick tags, screenshots, reports, tick
-- files both ways, auto-ticks, the START-menu overlay with buttons, other
-- mods' checklists and Test Checklist's ticks carrying over.
-- Run from the repo root: luajit tools/smoke.lua
-- ------------------

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local passed, failed = 0, 0
local function check(name, ok, detail)
  if ok then passed = passed + 1 else
    failed = failed + 1
    print("FAIL " .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
  end
end

-- -------- a pretend LÖVE
local clock = 100
local shotCallbacks = {}
local fontObj = {
  getWrap = function(_, text, w) local n = math.max(1, math.ceil(#text * 9 / w)); local t = {} for i = 1, n do t[i] = "" end return w, t end,
  getHeight = function() return 20 end,
  getWidth = function(_, s) return #tostring(s) * 9 end,
}
local noop = function() end
love = {
  timer = { getTime = function() return clock end },
  graphics = setmetatable({
    newFont = function() return fontObj end,
    getFont = function() return fontObj end,
    newCanvas = function()
      return { newImageData = function() return { fake = "image" } end, setFilter = noop }
    end,
    getWidth = function() return 1280 end,
    getHeight = function() return 720 end,
    captureScreenshot = function(cb) shotCallbacks[#shotCallbacks + 1] = cb end,
  }, { __index = function() return noop end }),
}

-- -------- a pretend save folder and engine modules
local disk = {}
local CacheFs = { prefix = "red" }
function CacheFs.readAt(rel) return disk[rel] end
function CacheFs.write(rel, data) disk[(CacheFs.prefix ~= "" and CacheFs.prefix .. "/" or "") .. rel] = data return true end
function CacheFs.createDirectory() return true end
function CacheFs.root() return nil end
local SaveData = {
  getCart = function() return nil end,
  persistenceFs = function()
    return { getDirectoryItems = function(dir)
      local out, seen = {}, {}
      for path in pairs(disk) do
        local rest = path:sub(#dir + 2)
        if path:sub(1, #dir + 1) == dir .. "/" and not rest:find("/") and not seen[rest] then
          seen[rest] = true
          out[#out + 1] = rest
        end
      end
      return out
    end }
  end,
}
local Logger = { history = { "boot line" } }
local logged = {}
for _, l in ipairs({ "info", "warn", "error" }) do Logger[l] = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end end
local currentVersion = "red"
local modules = {
  ["src.import.CacheFs"] = CacheFs,
  ["src.core.SaveData"] = SaveData,
  ["src.core.Logger"] = Logger,
  ["src.core.GameVersion"] = { get = function() return currentVersion end },
  ["src.render.SecondScreen"] = { usable = function() return true end },
}
require = function(name)
  if modules[name] then return modules[name] end
  error("no module " .. name)
end

-- -------- a pretend mod object
local hooks, events = {}, {}
local others = {} -- other mods, by id, as mod.find sees them
local saveData, options = {}, {}
local mod
mod = {
  id = "field_notes", generation = 1, exports = {},
  read = function(_, rel) return readFile("field_notes/" .. rel) end,
  options = {
    define = function(_, rows) for _, r in ipairs(rows) do options[r.key] = r.default end end,
    get = function(_, k) return options[k] end,
  },
  save = {
    get = function(_, k, d)
      if not mod.game or not mod.game.save then error("no save") end
      local v = saveData[k]
      if v == nil then return d end
      return v
    end,
    set = function(_, k, v) saveData[k] = v end,
  },
  events = { on = function(_, name, fn) events[name] = events[name] or {}; table.insert(events[name], fn) end },
  hooks = { wrap = function(_, name, fn) hooks[name] = fn end },
  log = { info = function(_, ...) Logger.info(...) end, warn = function(_, ...) Logger.warn(...) end },
  find = function(id) return others[id] end,
  ui = { insertBefore = function(items, anchor, item)
    for i, it in ipairs(items) do if it.label == anchor then table.insert(items, i, item) return items end end
    items[#items + 1] = item
    return items
  end },
  world = { current = function() return { mapId = "PEWTER_CITY", x = 3, y = 4 } end },
}
local function emit(name, payload) for _, fn in ipairs(events[name] or {}) do fn(payload) end end

-- -------- load the mod
local entry = assert(loadstring(readFile("field_notes/main.lua"), "@main.lua"))
entry()(mod)
check("hooks wrapped", hooks["render.compose"] and hooks["render.hud"] and hooks["core.update"]
  and hooks["input.pointer"] and hooks["ui.start_menu.items"])

-- second screen stand-in
local pushes, touches = 0, {}
local screen = {
  usable = function() return true end,
  push = function() pushes = pushes + 1 return true end,
  pollTouch = function() return table.remove(touches, 1) end,
  setEnabled = noop,
}
local function frame()
  clock = clock + 1 / 60
  hooks["render.compose"](function() return false end, {}, { secondScreen = screen })
  hooks["render.hud"](noop, mod.game, { width = 1280, height = 720 })
end
local function tap(x, y)
  touches[#touches + 1] = ("down,%d,%d"):format(x, y)
  touches[#touches + 1] = ("up,%d,%d"):format(x, y)
  frame()
end

-- the new layout (lib/view.lua): a 92px header, then a 52px section row
FIRST_LINE = 92 + 52 + 12
-- footer buttons sit right to left from the edge, each at least 96 wide;
-- the stand-in font is 9px a letter
local function footerX(labels, want)
  local x = 720 - 18
  for i = #labels, 1, -1 do
    local w = math.max(96, #labels[i] * 9 + 34)
    x = x - w
    if labels[i] == want then return x + w / 2 end
    x = x - 10
  end
end
local footerLabels = { "SECTIONS", "EXPORT", "MENU", "CLOSE" }
function tapButton(label, labels)
  tap(footerX(labels or footerLabels, label), 628 - 72 + 30)
end

-- before a save: drawn, but ticking waits
frame()
check("pushed a frame", pushes == 1, pushes)
tap(100, FIRST_LINE)
check("no ticks before a save", next(saveData) == nil)

-- a save with Test Checklist ticks in it
mod.game = { save = {}, mods = { loaded = { { manifest = { id = "field_notes", version = "0.1.0" } } } } }
emit("game.ready", { game = mod.game })
emit("save.loaded", { save = { modData = { test_checklist = {
  marks = { ["Pallet Town|Use the PC in your room: there's a POTION in it."] = "done", ["Old|gone"] = "done" },
  notes = {} } } } })
frame()
check("opened Red/Blue", saveData.current == "builtin:red-blue", saveData.current)
local lists = saveData.lists or {}
local rb = lists["builtin:red-blue"]
check("carried over a Test Checklist tick", rb and rb.marks["Pallet Town|Use the PC in your room: there's a POTION in it."] == "done")
check("left out a line that isn't there", rb and rb.marks["Old|gone"] == nil)

-- the list starts with the Pallet Town heading (44) then the first line
local firstKey = "Pallet Town|Start a new game: Oak's speech plays, you name yourself and your rival, and you wake up in your room."
tap(100, FIRST_LINE)
check("tap ticks", rb.marks[firstKey] == "done", rb.marks[firstKey])
tap(100, FIRST_LINE)
check("second tap flags", rb.marks[firstKey] == "issue")
check("flag notes where", rb.notes[firstKey] and rb.notes[firstKey].where == "PEWTER_CITY (3,4)")
check("flag keeps the log", rb.notes[firstKey] and #rb.notes[firstKey].log > 0)
-- the screenshot is asked for on the next frame and saved when LÖVE calls back
check("screenshot asked for", #shotCallbacks == 1, #shotCallbacks)
shotCallbacks[1]({ encode = function() return { getString = function() return "PNG" end } end })
check("screenshot saved", disk["field_notes/shots/red-blue-001.png"] == "PNG")
check("screenshot in the note", rb.notes[firstKey].shot == "field_notes/shots/red-blue-001.png")
-- quick tags: the pop-up's first button is VISUAL, then DONE is the sixth
tap(18 + 20 + 30, 260 + 20) -- VISUAL
tap(18 + 20 + 2 * (((720 - 36 - 40 - 20) / 3) + 10) + 30, 260 + 66 + 20) -- DONE
check("tagged", rb.notes[firstKey].tags and rb.notes[firstKey].tags[1] == "VISUAL",
  rb.notes[firstKey].tags and rb.notes[firstKey].tags[1])

-- auto-ticks
emit("map.entered", { mapId = "VIRIDIAN_CITY" })
check("map auto-tick", rb.marks["Route 1 and Viridian City|Reach Viridian City."] == "done")
emit("map.entered", { mapId = "VIRIDIAN_CITY" })
check("auto-tick leaves a flag alone", rb.marks[firstKey] == "issue")
emit("pokemon.caught", { species = "EKANS" })
check("caught auto-tick", rb.marks["Route 3 and Mt. Moon|Catch Ekans on Route 4."] == "done")
emit("pokemon.caught", { species = "SANDSHREW" })
check("other version's line isn't in Red", rb.marks["Route 3 and Mt. Moon|Catch Sandshrew on Route 4."] == nil)

-- progress, for tool mods such as Chaos Tester
local prog = mod.exports.progress()
check("progress export", type(prog) == "table" and prog.total > 0 and prog.done >= 1 and prog.issues >= 1
  and prog.done + prog.issues <= prog.total, prog and (prog.done .. "/" .. prog.total))

-- goals, for Infinite Mankeys' DIRECT mode
local goals = mod.exports.goals(3)
check("goals export", type(goals) == "table" and #goals >= 1 and #goals <= 3 and type(goals[1].maps) == "table"
  and goals[1].maps[1].value ~= nil, goals and #goals)

-- report
mod.exports.report()
local view = nil
tapButton("EXPORT")
local report = disk["field_notes/reports/report-001.txt"]
check("report written", report ~= nil)
check("report latest", disk["field_notes/reports/latest.txt"] == report)
check("report has the flag", report and report:find("Start a new game", 1, true) and report:find("tags: VISUAL", 1, true))
check("report has the shot", report and report:find("screenshot: field_notes/shots/red-blue-001.png", 1, true))
check("report has mods", report and report:find("field_notes 0.1.0", 1, true))
check("report has the log", report and report:find("boot line", 1, true))

-- MENU > SAVE TICKS FILE (menu rows: CHECKLIST, HIDE DONE, EXPORT, SAVE, LOAD, BACK)
local function menuRow(n) return 92 + (n - 1) * 64 + 20 end
tapButton("MENU")
tap(100, menuRow(4))
local tickPath
for path in pairs(disk) do if path:match("^field_notes/ticks/red%-blue%-.*%.json$") then tickPath = path end end
check("tick file saved", tickPath ~= nil)
check("tick file is JSON", tickPath and disk[tickPath]:find('"format": "field-notes"', 1, true))

-- a tick file from the web page, then MENU > LOAD TICKS FILE
disk["field_notes/ticks/from-phone.json"] = '{"format":"field-notes","version":1,"exported":"2099-01-01T00:00:00Z",'
  .. '"checklist":{"id":"builtin:red-blue","title":"Pokémon Red and Blue"},'
  .. '"marks":{"Pewter City|Visit the museum. It costs 50 to get in.":"issue"},'
  .. '"notes":{"Pewter City|Visit the museum. It costs 50 to get in.":{"text":"door warps wrong","tags":["TEXT"]}}}'
tap(100, menuRow(5)) -- still in MENU after saving: LOAD TICKS FILE
tap(100, menuRow(1)) -- newest file first: the phone's
-- ticks already exist, so it asks; YES is on the left
tap(18 + 20 + 30, 340 + 20)
lists = saveData.lists
rb = lists["builtin:red-blue"]
check("loaded from the web file", rb.marks["Pewter City|Visit the museum. It costs 50 to get in."] == "issue")
check("replaced the old ticks", rb.marks[firstKey] == nil)
check("web note kept", rb.notes["Pewter City|Visit the museum. It costs 50 to get in."].text == "door warps wrong")

-- a checklist of your own in the save folder, picked from MENU > CHECKLIST
disk["field_notes/my-mod.md"] = "# My mod test\n\n## Setup\n\n- [ ] Install it\n- [ ] Start the game\n"
tapButton("MENU")
tap(100, menuRow(1)) -- CHECKLIST
-- picker: this game's, then files (my-mod.md), then the other games
tap(100, menuRow(2))
check("switched checklist", saveData.current == "file:my-mod.md", saveData.current)
tap(100, FIRST_LINE)
check("own list ticks separately", saveData.lists["file:my-mod.md"].marks["Setup|Install it"] == "done")
check("Red/Blue ticks untouched", saveData.lists["builtin:red-blue"].marks["Pewter City|Visit the museum. It costs 50 to get in."] == "issue")

-- another mod's checklist
check("register", mod.exports.register({ id = "pink", title = "Pink beta", body = "# Pink beta\n\n## Intro\n\n- [ ] Clefairy falls in\n", default = true }))

-- the overlay: no second screen, NOTES in the START menu
options.screen = "menu"
local items = hooks["ui.start_menu.items"](function(_, it) return it end, mod.game, { { label = "ITEM" }, { label = "OPTION" } })
check("NOTES before OPTION", items[2] and items[2].label == "NOTES")
items[2].onSelect()
local pressed = {}
local input = {
  step = noop,
  wasPressed = function(_, b) return pressed[b] == true end,
  isDown = function(_, b) return pressed[b] == true end,
  reset = function() pressed = {} end,
}
mod.game.input = input
local simulated = 0
local function update(button)
  pressed = {}
  if button then pressed[button] = true end
  hooks["core.update"](function() simulated = simulated + 1 end, mod.game, 1 / 60)
  frame()
end
update()
check("game holds still", simulated == 0)
update("down") -- the cursor moves from the heading to the first line
update("a")
check("A ticks from the pad", saveData.lists["file:my-mod.md"].marks["Setup|Start the game"] == nil
  and saveData.lists["file:my-mod.md"].marks["Setup|Install it"] == "issue")
update("b") -- closes the tag pop-up (DONE)
update("b") -- closes the overlay
update()
check("game runs again", simulated == 1, simulated)

-- the overlay takes touches
items[2].onSelect()
frame()
local consumed = hooks["input.pointer"](function() return false end, mod.game, { phase = "pressed", x = 640, y = 360 })
check("overlay eats touches", consumed == true)

-- -------- sharing the second screen with Recomp Achievements
-- The other mod runs the same lib/screenshare.lua, as it ships in Recomp
-- Achievements, against the same screen.
update("b") -- close the overlay from the test before
options.screen = "show"
pressed = {}
local power = {}
screen.setEnabled = function(on) power[#power + 1] = on end
local ScreenShare = assert(loadstring(readFile("field_notes/lib/screenshare.lua")))()
local raOpen = false
local raMod = { find = function(id) return others[id] end, game = mod.game }
local ra = ScreenShare.new({ mod = raMod, id = "recomp_achievements", name = "Trophies",
  shown = function() return raOpen end, available = function() return true end,
  open = function() raOpen = true end })
others.recomp_achievements = { exports = { secondScreen = ra.exports } }
others.field_notes = { exports = mod.exports }
check("Field Notes exports Screen Share", type(mod.exports.secondScreen) == "table" and mod.exports.secondScreen.api == 1)
local function both()
  frame()
  ra:frame(screen, false)
end
both()
local before = pushes
clock = clock + 2; both()
check("Field Notes in front while Trophies is closed", pushes > before and mod.exports.secondScreenShown())
-- the Trophies button on Field Notes' list hands it the screen
local withPeer = { "TROPHIES", "SECTIONS", "EXPORT", "MENU", "CLOSE" }
clock = clock + 3; both() -- let the peer scan see Trophies
tapButton("TROPHIES", withPeer)
both(); both()
check("Trophies opened from Field Notes' button", raOpen and ra.front)
check("Field Notes steps behind", not mod.exports.secondScreenShown())
before = pushes
touches[#touches + 1] = "down,100,200"
both(); clock = clock + 2; both()
check("no frames from behind", pushes == before, pushes - before)
check("no touches taken from behind", #touches == 1)
touches = {}
-- NOTES in the START menu brings Field Notes back in front
local items2 = hooks["ui.start_menu.items"](function(_, it) return it end, mod.game, { { label = "OPTION" } })
items2[1].onSelect()
both(); both()
check("NOTES puts Field Notes in front again", mod.exports.secondScreenShown() and not ra.front)
-- Trophies opened again from its own menu, then closed: Field Notes comes back
ra.exports.open(); clock = clock + 1; both(); both()
check("Trophies in front after opening it", ra.front)
power = {}
raOpen = false
both(); both()
check("Field Notes back when Trophies closes", mod.exports.secondScreenShown())
local off = false
for _, on in ipairs(power) do if on == false then off = true end end
check("display stays on while Field Notes waits", not off)
-- CLOSE on Field Notes with nothing else waiting turns the display off
power = {}
tapButton("CLOSE", { "TROPHIES", "SECTIONS", "EXPORT", "MENU", "CLOSE" })
both()
check("display off when the last one closes", power[#power] == false)
-- Galar Rising's raid pad, the old way: everyone stays off
items2[1].onSelect()
both()
local raid = true
others.max_raids = { exports = { secondScreenShown = function() return raid end } }
before = pushes
clock = clock + 2; both(); clock = clock + 2; both()
check("off the screen during a raid", pushes == before)
raid = false
both()
check("back after the raid", mod.exports.secondScreenShown())
-- turned off during a raid (FIELD NOTES OFF in the Mods manager): the
-- display is left to the raid, then goes off once the raid lets go
raid = true
clock = clock + 2; both()
check("off the screen again in a raid", not mod.exports.secondScreenShown())
power = {}
options.screen = "off"
both(); both()
check("no power change while the raid holds", #power == 0, #power)
raid = false
both()
check("display off once the raid ends", power[#power] == false, tostring(power[#power]))
options.screen = "show"
-- an older Recomp Achievements without Screen Share counts the old way
others.recomp_achievements = { exports = { secondScreenShown = function() return true end } }
before = pushes
clock = clock + 3; both(); clock = clock + 2; frame()
check("waits for an old Recomp Achievements", pushes == before)
others.recomp_achievements = nil

-- a new save on Gold opens Gold and Silver, with its own ticks
currentVersion = "gold"
saveData = {}
emit("game.ready", { game = mod.game })
emit("save.loaded", { save = { modData = {} } })
frame()
-- Pink asked to be the default, so it opens first
check("registered default opens", saveData.current == "mod:pink", saveData.current)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
