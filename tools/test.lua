-- Field Notes: tests for the parts that run without LÖVE.
-- Run from the repo root: luajit tools/test.lua
-- ------------------

local function readFile(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local function loadLib(name, ...)
  return assert(loadstring(readFile("field_notes/lib/" .. name .. ".lua"), "@" .. name))(...)
end

local Json = loadLib("json")
local Checklist = loadLib("checklist")
local Store = loadLib("store", Json)

local passed, failed = 0, 0
local function check(name, ok, detail)
  if ok then passed = passed + 1 else
    failed = failed + 1
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

-- json round trip
do
  local t = { marks = { ["A|b"] = "done" }, notes = {}, list = { 1, 2, 3 }, s = 'q"\n\\é', n = 1.5 }
  local back = Json.decode(Json.encode(t, "  "))
  check("json marks", back.marks["A|b"] == "done")
  check("json empty object", Json.encode({}) == "{}")
  check("json array", #back.list == 3 and back.list[3] == 3)
  check("json string", back.s == t.s, back.s)
  check("json number", back.n == 1.5)
  check("json surrogate", Json.decode('"\\ud83d\\ude00"') == "\240\159\152\128")
  check("json bom", Json.decode("\239\187\191{}") ~= nil)
  check("json bad", Json.decode("{") == nil)
  check("json trailing", Json.decode("{} x") == nil)
end

-- parsing
do
  local body = [[
# Test walkthrough

Intro text.

<!-- a comment
- [ ] hidden in a comment
-->

## Notes

Nothing to tick here.

## Pallet Town

- [ ] Leave the house {map: PALLET_TOWN}
- [ ] **Bold** and `code` and [a link](http://x)
- [x] Already ticked in the file
- [ ] Only on Red {only: red}
- [ ] Only on Blue {only: blue; map: ROUTE_1}
- [ ] Gen 2 line {only: gen2}
- [ ] Mt. Moon {map: MT_MOON*}
- [ ] Braces {that aren't settings}

## Yellow extras {only: yellow}

- [ ] Pikachu follows you {caught: PIKACHU}
]]
  local all = Checklist.parse(body)
  check("title", all.title == "Test walkthrough", all.title)
  check("empty sections hidden", #all.sections == 2, #all.sections)
  check("comment skipped", not all.items[1].text:find("hidden"))
  check("item count", #all.items == 9, #all.items)
  check("markup cleaned", all.items[2].text == "Bold and code and a link", all.items[2].text)
  check("key", all.items[1].key == "Pallet Town|Leave the house", all.items[1].key)
  check("versions found", all.versions.red and all.versions.blue and all.versions.gold and all.versions.yellow)
  check("braces kept", all.items[8].text == "Braces {that aren't settings}", all.items[8].text)
  check("heading settings stripped", all.sections[2].title == "Yellow extras", all.sections[2].title)

  local red = Checklist.parse(body, { version = "red" })
  check("red count", #red.items == 6, #red.items)
  check("red sections", #red.sections == 1)
  local yellow = Checklist.parse(body, { version = "yellow" })
  check("yellow count", #yellow.items == 6, #yellow.items)
  check("yellow section kept", yellow.sections[2] and yellow.sections[2].title == "Yellow extras")

  local blue = Checklist.parse(body, { version = "blue" })
  local route
  for _, it in ipairs(blue.items) do if it.text == "Only on Blue" then route = it end end
  check("auto on combined settings", route and route.auto and route.auto[1].kind == "map")
  check("auto exact", Checklist.autoMatches(route.auto[1], "map", "ROUTE_1"))
  check("auto exact not prefix", not Checklist.autoMatches(route.auto[1], "map", "ROUTE_10"))
  check("auto spelling", Checklist.autoMatches(all.items[1].auto[1], "map", "FR_PALLET_TOWN"))
  check("auto gen3 spelling", Checklist.autoMatches({ kind = "map", value = Checklist.normId("ROUTE_101") }, "map", "MAP_ROUTE101"))
  check("auto prefix", Checklist.autoMatches(all.items[7].auto[1], "map", "MT_MOON_B2F"))
  check("auto kind", not Checklist.autoMatches(all.items[7].auto[1], "caught", "MT_MOON_B2F"))
end

-- goals: navigation only, never an auto-tick
do
  local list = Checklist.parse("## Pewter\n- [ ] Brock's team {flag: EVENT_BEAT_BROCK; goal: PEWTER_GYM}\n- [ ] Just a goal {goal: MT_MOON*}\n")
  local brock, moon = list.items[1], list.items[2]
  check("goal parsed", brock.goals and brock.goals[1].value == "PEWTERGYM", brock.goals and brock.goals[1].value)
  check("goal keeps the flag auto", brock.auto and #brock.auto == 1 and brock.auto[1].kind == "flag")
  check("goal alone isn't an auto", moon.auto == nil and list.autos == 1, list.autos)
  check("goal prefix", moon.goals[1].prefix == true and moon.goals[1].value == "MTMOON")
  check("goal stripped from text and key", brock.key == "Pewter|Brock's team", brock.key)
end

-- marks and counts
do
  check("cycle", Checklist.nextMark(nil) == "done" and Checklist.nextMark("done") == "issue"
    and Checklist.nextMark("issue") == nil)
  local list = Checklist.parse("## A\n- [ ] one\n- [ ] two\n- [ ] three\n")
  local d, i, t = Checklist.counts(list, { ["A|one"] = "done", ["A|two"] = "issue" })
  check("counts", d == 1 and i == 1 and t == 3)
end

-- tick files
do
  local text = Store.encode({ id = "red-blue", title = "Red and Blue", exported = "2026-11-23T22:00:00" },
    { ["A|one"] = "issue", ["A|two"] = "done" },
    { ["A|one"] = { tags = { "VISUAL" }, where = "PALLET_TOWN (1,2)", log = { "a", "b" } } })
  local back = assert(Store.decode(text))
  check("tick file marks", back.marks["A|one"] == "issue" and back.marks["A|two"] == "done")
  check("tick file notes", back.notes["A|one"].tags[1] == "VISUAL")
  check("tick file title", back.title == "Red and Blue")
  local web = Store.decode('{"format":"pokepink-checklist","version":1,"walkthrough":"Pink",'
    .. '"marks":{"A|x":"issue","A|y":"maybe"},"notes":{"A|x":"text note","A|z":"orphan"}}')
  check("old web file", web and web.marks["A|x"] == "issue" and web.marks["A|y"] == nil)
  check("old web note", web and web.notes["A|x"].text == "text note" and web.notes["A|z"] == nil)
  check("not a tick file", Store.decode('{"format":"other","marks":{}}') == nil)
end

-- every bundled checklist parses, has no duplicate keys, and each version
-- it names gets a sensible list
do
  local p = io.popen("ls field_notes/checklists/*.md 2>/dev/null")
  for path in p:lines() do
    local body = readFile(path)
    local all = Checklist.parse(body)
    check(path .. " has items", #all.items > 20, #all.items)
    local versions = {}
    for v in pairs(all.versions) do versions[#versions + 1] = v end
    if #versions == 0 then versions = { false } end
    for _, v in ipairs(versions) do
      local list = Checklist.parse(body, { version = v or nil })
      local seen = {}
      for _, it in ipairs(list.items) do
        check(path .. " unique key " .. it.key .. " (" .. tostring(v) .. ")", not seen[it.key])
        seen[it.key] = true
        check(path .. " no stray braces: " .. it.text, not it.text:find("[{}]"))
      end
    end
    -- a {only: ...} word that isn't a version would be silently ignored
    for value in body:gmatch("only:%s*([^;}]+)") do
      for word in value:gmatch("[%w_]+") do
        local known = false
        for _, v in ipairs(Checklist.VERSIONS) do if v == word:lower() then known = true end end
        for _, g in ipairs({ "gen1", "gen2", "gen3", "rse", "frlg" }) do if g == word:lower() then known = true end end
        check(path .. " known version " .. word, known)
      end
    end
  end
  p:close()
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
