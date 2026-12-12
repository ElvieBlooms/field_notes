-- Field Notes
--
-- A tester's checklist for any Gen1Recomp game.  It opens the checklist for
-- the game you're playing (or your own, or one another mod hands it), lets
-- you tick each line, flag a problem where it happens with a quick tag and a
-- screenshot, and export a report with the game log to the save folder.
-- Ticks also travel as a JSON file to and from the web page.
--
-- Where it shows:
--   - on the second screen (the Thor's bottom screen, or the desktop
--     companion window), drawn here and pushed through ctx.secondScreen from
--     render.compose, with that screen's touches;
--   - as an app in Kanto Gear's Silph Store when Gear is installed;
--   - over the game from a NOTES row in the START menu on a one-screen
--     device: drawn in render.hud, the game held still in core.update, read
--     with the game's own buttons and the touchscreen (input.pointer).
--
-- Logger is wrapped to keep a longer log than the engine's 200 lines,
-- GameVersion says which game is running, CacheFs and SaveData read and
-- write the save folder (all engine_internals).  It changes nothing in the
-- game itself.
-- ------------------

return function(mod)
  local function lib(name, ...)
    return assert(load(mod:read("lib/" .. name .. ".lua"), "@field_notes/lib/" .. name .. ".lua"))(...)
  end
  local Json = lib("json")
  local Checklist = lib("checklist")
  local Store = lib("store", Json)
  local Files = lib("files")
  local View = lib("view", Checklist)
  local ScreenShare = lib("screenshare")

  local LOG_KEEP = 3000
  local DIR = "field_notes"

  mod.options:define({
    { key = "screen", type = "choice", label = "FIELD NOTES",
      choices = { { "SECOND SCREEN", "show" }, { "START MENU", "menu" }, { "OFF", "off" } },
      default = "show" },
    { key = "shots", type = "toggle", label = "SCREENSHOT ON FLAG", default = true },
    { key = "auto", type = "toggle", label = "AUTO-TICKS", default = true },
  })

  -- -------- the log, kept from load
  local logLines, started = {}, love.timer.getTime()
  local okL, Logger = pcall(require, "src.core.Logger")
  if okL and type(Logger) == "table" then
    for _, line in ipairs(Logger.history or {}) do logLines[#logLines + 1] = "[early] " .. line end
    for _, level in ipairs({ "info", "warn", "error" }) do
      local original = Logger[level]
      if type(original) == "function" then
        Logger[level] = function(fmt, ...)
          local ok, msg = pcall(string.format, tostring(fmt), ...)
          logLines[#logLines + 1] = ("%8.1f [%s] %s"):format(love.timer.getTime() - started, level,
            ok and msg or tostring(fmt))
          if #logLines > LOG_KEEP then table.remove(logLines, 1) end
          return original(fmt, ...)
        end
      end
    end
  end
  local function lastLog(n)
    local out = {}
    for i = math.max(1, #logLines - n + 1), #logLines do out[#out + 1] = logLines[i] end
    return out
  end

  -- -------- which game this is
  local okV, GameVersion = pcall(require, "src.core.GameVersion")
  local function version()
    local ok, v = pcall(function() return GameVersion.get() end)
    return okV and ok and type(v) == "string" and v:lower() or nil
  end

  -- one bundled checklist per game; version pairs share a file
  local BUILTINS = {
    { id = "builtin:red-blue", file = "red-blue.md", versions = { "red", "blue" } },
    { id = "builtin:yellow", file = "yellow.md", versions = { "yellow" } },
    { id = "builtin:gold-silver", file = "gold-silver.md", versions = { "gold", "silver" } },
    { id = "builtin:crystal", file = "crystal.md", versions = { "crystal" } },
    { id = "builtin:ruby-sapphire", file = "ruby-sapphire.md", versions = { "ruby", "sapphire" } },
    { id = "builtin:emerald", file = "emerald.md", versions = { "emerald" } },
    { id = "builtin:firered-leafgreen", file = "firered-leafgreen.md", versions = { "firered", "leafgreen" } },
    -- the Pokémon Pink beta walkthrough (ElvieBlooms/pokepink-g1r docs/WALKTHROUGH.md),
    -- bundled for now; its lines and keys are Test Checklist's, so ticks carry over
    { id = "builtin:pokepink", file = "pokepink.md", versions = { "yellow" }, pink = true },
  }
  -- Playing Pokémon Pink: its cart, or its partner mod loaded on Yellow.
  local function pinkPlaying()
    local okS, SaveData = pcall(require, "src.core.SaveData")
    local okC, cart = pcall(function() return okS and SaveData.getCart and SaveData.getCart() end)
    if okC and type(cart) == "string" and cart:lower():find("pink", 1, true) then return true end
    local okF, partner = pcall(function() return mod.find and mod.find("pink_partner") end)
    return okF and partner ~= nil or false
  end

  local function builtinFor(v)
    if pinkPlaying() then
      for _, b in ipairs(BUILTINS) do if b.pink then return b end end
    end
    for _, b in ipairs(BUILTINS) do
      if not b.pink then
        for _, bv in ipairs(b.versions) do if bv == v then return b end end
      end
    end
    return nil
  end

  local VERSION_NAMES = { red = "Red", blue = "Blue", yellow = "Yellow", gold = "Gold", silver = "Silver",
    crystal = "Crystal", ruby = "Ruby", sapphire = "Sapphire", emerald = "Emerald",
    firered = "FireRed", leafgreen = "LeafGreen" }

  -- checklists other mods hand over through exports.register
  local registered, registeredOrder = {}, {}

  local function titleOf(body, fallback)
    local t = body and body:match("^%s*#%s+([^\r\n]+)") or (body and body:match("\n#%s+([^\r\n]+)"))
    if t then t = t:gsub("%s*{[^}]*}%s*$", ""):gsub("%*%*", "") end
    return t or fallback
  end

  -- Every checklist on offer: this game's first, then other mods', then the
  -- ones in the save folder, then the other games'.
  local function sources()
    local out, v = {}, version()
    local mine = builtinFor(v)
    if mine then
      out[#out + 1] = { id = mine.id, kind = "builtin", builtin = mine, note = mine.pink and "Pink beta" or "this game" }
    end
    for _, id in ipairs(registeredOrder) do
      local r = registered[id]
      out[#out + 1] = { id = id, kind = "mod", reg = r, title = r.title, note = r.modId }
    end
    for _, name in ipairs(Files.list(DIR)) do
      if name:lower():match("%.md$") then
        out[#out + 1] = { id = "file:" .. name, kind = "file", path = DIR .. "/" .. name, note = "your file" }
      end
    end
    if Files.exists("test_checklist/walkthrough.md") then
      out[#out + 1] = { id = "file:test_checklist/walkthrough.md", kind = "file",
        path = "test_checklist/walkthrough.md", note = "Test Checklist's" }
    end
    for _, b in ipairs(BUILTINS) do
      if b ~= mine then
        out[#out + 1] = { id = b.id, kind = "builtin", builtin = b, note = b.pink and "Pink beta" or "other game" }
      end
    end
    for _, src in ipairs(out) do
      if not src.title then
        local body = src.builtin and mod:read("checklists/" .. src.builtin.file) or (src.path and Files.read(src.path))
        src.title = titleOf(body, src.id)
      end
    end
    return out
  end

  local function readSource(id)
    for _, b in ipairs(BUILTINS) do
      if b.id == id then
        local v = version()
        local own = false
        for _, bv in ipairs(b.versions) do if bv == v then own = true end end
        return mod:read("checklists/" .. b.file), own and v or b.versions[1]
      end
    end
    if registered[id] then return registered[id].body, version() end
    local path = id:match("^file:(.+)$")
    if path then
      if not path:find("/", 1, true) then path = DIR .. "/" .. path end
      return Files.read(path), version()
    end
    return nil
  end

  -- -------- state shared with the view
  local store = Store.new(mod)
  local app = {
    store = store,
    list = Checklist.parse(""),
    info = { id = "none", title = "No checklist" },
  }
  local view = View.new(app)
  local dirty = true

  local function openChecklist(id, quiet)
    local body, v = readSource(id)
    if type(body) ~= "string" then
      if not quiet then view:say("Couldn't read that checklist") end
      return false
    end
    local list = Checklist.parse(body, { version = v })
    app.list = list
    app.info = { id = id, title = list.title, version = v, versionName = VERSION_NAMES[v or ""] }
    store:use(id, list)
    view:reset()
    dirty = true
    mod.log:info("field notes: %s, %d lines in %d sections (%s), %d auto-ticks",
      id, #list.items, #list.sections, tostring(v), list.autos)
    return true
  end

  -- The save's own choice, else a checklist another mod asked to be the
  -- default (a cart's), else this game's.
  local function openDefault()
    local want = store:savedCurrent()
    if want and openChecklist(want, true) then return end
    for _, id in ipairs(registeredOrder) do
      if registered[id].default and openChecklist(id, true) then return end
    end
    local mine = builtinFor(version())
    if mine and openChecklist(mine.id, true) then return end
    openChecklist(BUILTINS[1].id, true)
  end
  app.openChecklist = function(id) openChecklist(id) end
  app.sources = sources

  local function where()
    local okW, pos = pcall(function() return mod.world:current() end)
    if okW and type(pos) == "table" then
      return ("%s (%s,%s)"):format(tostring(pos.mapId), tostring(pos.x), tostring(pos.y))
    end
    return "not on a map"
  end

  local function stamp() return os.date("%Y-%m-%d-%H%M") end
  local function safeName(s) return (tostring(s):gsub("^%a+:", ""):gsub("%.md$", ""):gsub("[^%w%-_]+", "-")) end

  -- -------- screenshots: taken on the next frame, with the overlay hidden
  local pendingShot
  local function requestShot(key)
    if not mod.options:get("shots") or not Files.available then return end
    local path = Files.nextName(DIR .. "/shots", safeName(app.info.id), "png")
    if path then pendingShot = { key = key, path = path, id = app.info.id } end
  end
  local function takeShot()
    local shot = pendingShot
    pendingShot = nil
    local ok = pcall(love.graphics.captureScreenshot, function(image)
      local okE, data = pcall(function() return image:encode("png"):getString() end)
      if not okE then return mod.log:warn("field notes: screenshot failed: %s", tostring(data)) end
      local okW, err = Files.write(shot.path, data)
      if not okW then return mod.log:warn("field notes: screenshot not saved: %s", tostring(err)) end
      -- the line may have been cleared, or the checklist changed, meanwhile
      local note = store.notes[shot.key]
      if app.info.id == shot.id and type(note) == "table" then
        note.shot = shot.path
        store:save()
      end
      mod.log:info("field notes: screenshot %s", shot.path)
    end)
    if not ok then mod.log:warn("field notes: screenshots aren't available here") end
  end

  -- -------- actions the view calls
  app.cycle = function(index)
    if not store.ready then
      view:say("Load a save first. Ticks are kept in it.")
      return nil
    end
    local item = app.list.items[index]
    local mark = Checklist.nextMark(store.marks[item.key])
    store.marks[item.key] = mark
    if mark == "issue" then
      store.notes[item.key] = { where = where(), time = love.timer.getTime() - started, log = lastLog(40) }
      requestShot(item.key)
    else
      store.notes[item.key] = nil
    end
    store:save()
    dirty = true
    return mark
  end

  app.setTags = function(key, tags)
    local note = store.notes[key]
    if store.marks[key] == "issue" and type(note) == "table" then
      note.tags = #tags > 0 and tags or nil
      store:save()
      view:say("Flagged at " .. tostring(note.where))
    end
    dirty = true
  end

  app.status = function()
    if not store.ready then return "Load a save to start ticking" end
    return nil
  end

  -- -------- the report
  local function report()
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    local list, marks, notes = app.list, store.marks, store.notes
    local done, issues, total = Checklist.counts(list, marks)
    add("Field Notes report")
    add("Checklist: " .. list.title .. " (" .. tostring(app.info.id) .. ")")
    add("Game: " .. tostring(version()) .. ", generation " .. tostring(mod.generation))
    local okS, SaveData = pcall(require, "src.core.SaveData")
    local cart = okS and SaveData.getCart and SaveData.getCart() or nil
    add("Cart: " .. tostring(cart or "none"))
    local okP, P = pcall(require, "src.render.PaletteFX")
    if okP and type(P) == "table" and P.modeLabel then
      local okM, label = pcall(P.modeLabel, P.mode)
      if okM then add("COLORS: " .. tostring(label)) end
    end
    add("Position: " .. where())
    add("Written: " .. os.date("%Y-%m-%d %H:%M"))
    add(("Session time: %.0f s"):format(love.timer.getTime() - started))
    add(("Progress: %d of %d done, %d flagged"):format(done, total, issues))
    add("")
    add("== Flagged ==")
    for _, item in ipairs(list.items) do
      if marks[item.key] == "issue" then
        add("- [" .. item.section.title .. "] " .. item.text)
        local note = notes[item.key]
        if type(note) == "table" then
          if type(note.tags) == "table" and #note.tags > 0 then add("  tags: " .. table.concat(note.tags, ", ")) end
          if type(note.text) == "string" and note.text ~= "" then add("  note: " .. note.text:gsub("\n", "\n        ")) end
          if note.where then
            add("  flagged at " .. tostring(note.where) .. (" after %.0f s"):format(tonumber(note.time) or 0))
          end
          if note.shot then add("  screenshot: " .. tostring(note.shot)) end
          for _, l in ipairs(type(note.log) == "table" and note.log or {}) do add("    " .. l) end
        end
      end
    end
    add("")
    add("== Sections ==")
    for _, s in ipairs(list.sections) do
      local d, i, t = Checklist.counts(list, marks, s.first, s.last)
      add(("%-44s %3d/%-3d %s"):format(s.title, d, t, i > 0 and (i .. " flagged") or ""))
    end
    add("")
    add("== Mods ==")
    local okG, loaded = pcall(function() return mod.game.mods.loaded end)
    for _, m in ipairs(okG and type(loaded) == "table" and loaded or {}) do
      local man = m.manifest or {}
      add(("%s %s"):format(tostring(man.id), tostring(man.version)))
    end
    add("")
    add("== Log ==")
    for _, l in ipairs(logLines) do add(l) end
    return table.concat(lines, "\n") .. "\n"
  end

  app.exportReport = function()
    if not Files.available then return view:say("Can't write files on this build") end
    local path = Files.nextName(DIR .. "/reports", "report", "txt")
    local text = report()
    local ok, err = Files.write(path or "", text)
    if not path or not ok then
      mod.log:warn("field notes: report not written: %s", tostring(err))
      return view:say("Export failed")
    end
    Files.write(DIR .. "/reports/latest.txt", text)
    mod.log:info("field notes: report written to %s", path)
    view:say("Saved " .. path)
  end

  -- -------- tick files, to and from the web page
  app.saveTicks = function()
    if not store.ready then return view:say("Load a save first. Ticks are kept in it.") end
    local path = ("%s/ticks/%s-%s.json"):format(DIR, safeName(app.info.id), stamp())
    local text = Store.encode({ id = app.info.id, title = app.list.title,
      exported = os.date("!%Y-%m-%dT%H:%M:%SZ") }, store.marks, store.notes)
    local ok, err = Files.write(path, text)
    if not ok then
      mod.log:warn("field notes: tick file not written: %s", tostring(err))
      return view:say("Couldn't save the tick file")
    end
    view:say("Saved " .. path .. ". Import it on the web page.", 6)
  end

  app.tickFiles = function()
    local out = {}
    for _, dir in ipairs({ DIR .. "/ticks", DIR }) do
      for _, name in ipairs(Files.list(dir)) do
        if name:lower():match("%.json$") then
          local path = dir .. "/" .. name
          local data = Store.decode(Files.read(path) or "")
          if data then
            local matches, count = 0, 0
            for k in pairs(data.marks) do
              count = count + 1
              for _, item in ipairs(app.list.items) do
                if item.key == k then matches = matches + 1 break end
              end
            end
            out[#out + 1] = { path = path, name = name, matches = matches > 0, data = data,
              note = ("%d ticks%s"):format(count, data.exported and (", " .. data.exported:sub(1, 10)) or "") }
          end
        end
      end
    end
    -- newest first, by the date in the file
    table.sort(out, function(a, b) return (a.data.exported or a.name) > (b.data.exported or b.name) end)
    return out
  end

  app.loadTicks = function(path)
    if not store.ready then return view:say("Load a save first. Ticks are kept in it.") end
    local data = Store.decode(Files.read(path) or "")
    if not data then return view:say("That isn't a tick file") end
    local known = 0
    for _, item in ipairs(app.list.items) do if data.marks[item.key] then known = known + 1 end end
    if known == 0 then return view:say("None of that file's lines are in this checklist") end
    local function apply()
      store:replace(data.marks, data.notes)
      view:reset(true)
      view:open("list")
      dirty = true
      view:say(("Loaded %d ticks from %s"):format(known, path))
    end
    local have = 0
    for _ in pairs(store.marks) do have = have + 1 end
    if have > 0 then
      view:ask(("Replace the %d ticks in this save with the %d in the file?"):format(have, known), apply)
    else
      apply()
    end
  end

  -- -------- auto-ticks
  local function autoTick(kind, value)
    if not store.ready or mod.options:get("auto") == false or app.list.autos == 0 then return end
    local ticked
    for _, item in ipairs(app.list.items) do
      if item.auto and store.marks[item.key] == nil then
        for _, rule in ipairs(item.auto) do
          if Checklist.autoMatches(rule, kind, value) then
            store.marks[item.key] = "done"
            ticked = ticked or item
            break
          end
        end
      end
    end
    if ticked then
      store:save()
      view:reset(true)
      view:say("Ticked: " .. ticked.text, 3)
      dirty = true
    end
  end
  mod.events:on("map.entered", function(ev)
    if type(ev) ~= "table" then return end
    -- in the log, so a checklist author can see each map's id in a report
    mod.log:info("field notes: map %s", tostring(ev.mapId))
    autoTick("map", ev.mapId)
  end)
  mod.events:on("pokemon.caught", function(ev)
    if type(ev) == "table" then autoTick("caught", ev.species) end
  end)
  mod.events:on("flag.changed", function(ev)
    if type(ev) == "table" and ev.value then autoTick("flag", ev.name) end
  end)

  -- -------- saves: each keeps its own ticks
  local function reattach()
    store:detach()
    dirty = true
  end
  mod.events:on("game.ready", reattach)
  mod.events:on("save.created", reattach)
  mod.events:on("save.loaded", function(ev)
    reattach()
    local okB, bucket = pcall(function() return ev.save.modData.test_checklist end)
    store:setLegacy(okB and bucket or nil)
  end)
  local function attach()
    if store.ready or not mod.game then return end
    if store:attach() then openDefault() end
  end

  -- -------- Kanto Gear, the option and the START menu decide where it shows
  local gearOpen, overlayOpen = false, false
  local share -- lib/screenshare.lua, set up below
  local gear = mod.find and mod.find("kanto_gear")
  local modules = gear and gear.exports and gear.exports.modules
  local viaGear = false
  if type(modules) == "table" and modules.api == 1 and type(modules.register) == "function" then
    local rows = {}
    for r = 1, 24 do
      local row = {}
      for c = 1, 24 do
        local ch = "."
        -- a notebook: cover, spine rings and ruled lines
        if r >= 3 and r <= 22 and c >= 5 and c <= 20 then ch = "p" end
        if (r == 3 or r == 22) and c >= 5 and c <= 20 or (c == 5 or c == 20) and r >= 3 and r <= 22 then ch = "d" end
        if c >= 3 and c <= 6 and (r == 6 or r == 10 or r == 14 or r == 18) then ch = "g" end
        for _, line in ipairs({ 8, 12, 16 }) do
          if r == line and c >= 9 and c <= 17 then ch = "d" end
        end
        row[c] = ch
      end
      rows[r] = table.concat(row)
    end
    local okR, result = pcall(modules.register, {
      id = "field_notes", label = "Field Notes", category = "Tools", accent = "green",
      description = { "Tick off a checklist as you play,", "flag problems where they happen,", "and export a report with the log." },
      icon = { pal = { g = "3fa34d", p = "e8f5e9", d = "1b5e20" }, rows = rows },
      open = function() gearOpen = true; dirty = true; if share then share:claim() end; return true end,
      shown = function() return gearOpen end,
      available = function() return true end,
    })
    viaGear = okR and result == true
  end

  -- Without Gear, SECOND SCREEN starts Field Notes shown there; CLOSE puts it
  -- away, and NOTES in the START menu or its button on another mod's screen
  -- brings it back.
  local secondOpen = true
  local function secondShown()
    if mod.options:get("screen") ~= "show" then return false end
    if viaGear then return gearOpen end
    return secondOpen
  end

  -- Taking turns on the second screen with other mods (lib/screenshare.lua):
  -- Recomp Achievements carries the same file.  Galar Rising's raid pad only
  -- says when it's up, so it's listed the old way, as is an older Recomp
  -- Achievements without the file.
  share = ScreenShare.new({
    mod = mod, id = "field_notes", name = "Field Notes",
    legacy = { "max_raids", "recomp_achievements" },
    shown = secondShown,
    available = function() return mod.options:get("screen") == "show" end,
    open = function()
      attach()
      if viaGear then gearOpen = true else secondOpen = true end
      dirty = true
    end,
  })
  mod.exports.secondScreen = share.exports
  -- for mods that step aside for one with this name (NaviPlay, Recomp Achievements 2.9.0)
  mod.exports.secondScreenShown = function() return share.front == true end

  local function hasSecondScreen()
    local okS, S = pcall(require, "src.render.SecondScreen")
    return okS and type(S) == "table" and S.usable and S.usable() or false
  end

  app.closable = function() return overlayOpen or secondShown() end
  app.close = function()
    if overlayOpen then overlayOpen = false
    elseif viaGear then gearOpen = false
    else secondOpen = false end
    view:open("list")
    dirty = true
  end
  app.peers = function()
    if overlayOpen then return {} end
    return share:others()
  end

  -- -------- drawing the frame
  local canvas
  local function render()
    canvas = canvas or love.graphics.newCanvas(View.W, View.H, { dpiscale = 1 })
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.origin()
    love.graphics.setScissor()
    love.graphics.setShader()
    view:draw()
    love.graphics.pop()
  end
  local function needsDraw()
    local toast = view:toastShowing()
    if toast ~= view.lastToast then view.lastToast, view.dirty = toast, true end
    return dirty or view.dirty
  end

  -- -------- the second screen
  local nextPush, touch = 0, nil
  local function onTouch(action, x, y)
    if action == "down" then
      touch = { x = x, y = y, lastY = y, moved = false }
    elseif action == "move" and touch then
      if math.abs(y - touch.y) > 12 then touch.moved = true end
      if touch.moved then view:drag(y - touch.lastY) end
      touch.lastY = y
    elseif action == "up" or action == "tap" then
      local t = touch or { moved = false }
      touch = nil
      if not t.moved then view:tap(x, y) end
    elseif action == "cancel" then
      touch = nil
    end
  end

  mod.hooks:wrap("render.compose", function(next, renderer, ctx)
    local handled = next(renderer, ctx)
    attach()
    local screen = type(ctx) == "table" and ctx.secondScreen
    if not (screen and screen.push and screen.usable and screen.usable()) then return handled end
    -- only the mod in front pushes and reads touches; the rest wait
    local front, regained = share:frame(screen, viaGear)
    if regained then dirty, touch = true, nil end
    if not front then return handled end
    for _ = 1, 64 do
      local event = screen.pollTouch and screen.pollTouch()
      if not event then break end
      local action, sx, sy = tostring(event):match("^(%a+),(%-?%d+),(%-?%d+)$")
      if not action then sx, sy = tostring(event):match("^(%d+),(%d+)$"); action = "tap" end
      if sx and not overlayOpen then onTouch(action, tonumber(sx), tonumber(sy)) end
    end
    local now = love.timer.getTime()
    if not needsDraw() and now < nextPush then return handled end
    render()
    local okI, image = pcall(canvas.newImageData, canvas)
    if okI and image then pcall(screen.push, image, View.W, View.H, 0x17191f, "secondary") end
    dirty, view.dirty, nextPush = false, false, now + 1
    return handled
  end)

  -- -------- NOTES in the START menu: on the second screen when there is
  -- one (in front of anything else there), otherwise over the game
  mod.hooks:wrap("ui.start_menu.items", function(next, game, items)
    local mode = mod.options:get("screen")
    if mode ~= "off" then
      mod.ui.insertBefore(items, "OPTION", {
        label = "NOTES",
        onSelect = function()
          attach()
          if mode == "show" and hasSecondScreen() then
            share.exports.open()
            view:say("Field Notes is on the second screen", 2)
          else
            overlayOpen, dirty = true, true
            view:open("list")
          end
        end,
      })
    end
    return next(game, items)
  end)

  local panel -- where the frame sits in the window, for touches
  mod.hooks:wrap("render.hud", function(next, game, viewport)
    next(game, viewport)
    attach()
    if pendingShot then
      -- this frame goes to the screenshot without the overlay on it
      return takeShot()
    end
    if not overlayOpen or type(viewport) ~= "table" then return end
    local ww, wh = viewport.width or love.graphics.getWidth(), viewport.height or love.graphics.getHeight()
    local scale = math.min(ww * 0.96 / View.W, wh * 0.96 / View.H)
    local pw, ph = View.W * scale, View.H * scale
    panel = { x = (ww - pw) / 2, y = (wh - ph) / 2, scale = scale }
    if needsDraw() or not canvas then
      render()
      dirty, view.dirty = false, false
    end
    love.graphics.push("all")
    love.graphics.origin()
    love.graphics.setColor(0, 0, 0, 0.55)
    love.graphics.rectangle("fill", 0, 0, ww, wh)
    love.graphics.setColor(1, 1, 1, 1)
    canvas:setFilter("linear", "linear")
    love.graphics.draw(canvas, panel.x, panel.y, 0, scale, scale)
    love.graphics.pop()
  end)

  -- While the overlay is up the game holds still and its buttons drive the
  -- list.  The game's own Input does the reading, so remapped keys, a pad and
  -- the on-screen controls all work.
  local BUTTONS = { "up", "down", "left", "right", "a", "b", "start", "select" }
  local held = {}
  mod.hooks:wrap("core.update", function(next, game, dt)
    if not overlayOpen then
      held = {}
      return next(game, dt)
    end
    local input = type(game) == "table" and game.input
    if type(input) ~= "table" or type(input.step) ~= "function" then
      overlayOpen = false
      return next(game, dt)
    end
    pcall(input.step, input)
    for _, b in ipairs(BUTTONS) do
      local okP, pressed = pcall(input.wasPressed, input, b)
      local okD, down = pcall(input.isDown, input, b)
      if okP and pressed then
        held[b] = 0
        view:button(b)
      elseif okD and down and held[b] then
        -- hold up or down to keep moving
        held[b] = held[b] + (dt or 1 / 60)
        if held[b] > 0.4 and (b == "up" or b == "down" or b == "left" or b == "right") then
          held[b] = 0.4 - 0.07
          view:button(b)
        end
      else
        held[b] = nil
      end
    end
    if not overlayOpen then
      -- closed with B: don't let that press reach the game as well
      pcall(input.reset, input)
    end
  end)

  local pointer
  mod.hooks:wrap("input.pointer", function(next, game, ev)
    if not overlayOpen or not panel or type(ev) ~= "table" then return next(game, ev) end
    local x = ((ev.x or 0) - panel.x) / panel.scale
    local y = ((ev.y or 0) - panel.y) / panel.scale
    if ev.phase == "pressed" then
      pointer = { y = y, lastY = y, moved = false }
    elseif ev.phase == "moved" and pointer then
      if math.abs(y - pointer.y) > 12 then pointer.moved = true end
      if pointer.moved then view:drag(y - pointer.lastY) end
      pointer.lastY = y
    elseif ev.phase == "released" and pointer then
      local moved = pointer.moved
      pointer = nil
      if not moved and x >= 0 and x < View.W and y >= 0 and y < View.H then view:tap(x, y) end
    else
      pointer = nil
    end
    return true
  end)

  -- -------- for other mods
  -- exports.register{ id, title?, body, default? } offers a checklist; a
  -- cart's own mod can pass default = true to open it before the game's.
  mod.exports.api = 1
  mod.exports.register = function(def)
    if type(def) ~= "table" or type(def.body) ~= "string" or type(def.id) ~= "string" then
      return false, "needs id and body"
    end
    local id = "mod:" .. def.id
    if not registered[id] then registeredOrder[#registeredOrder + 1] = id end
    registered[id] = { body = def.body, title = def.title or titleOf(def.body, def.id),
      default = def.default == true, modId = tostring(def.modId or def.id) }
    return true
  end
  mod.exports.report = report
  -- exports.progress() -> { done, issues, total, title } for the open
  -- checklist, or nil before a save is loaded.  Read-only; a tool mod such
  -- as Chaos Tester polls it to show how far a run has got.
  mod.exports.progress = function()
    attach()
    if not store.ready or type(app.list) ~= "table" then return nil end
    local done, issues, total = Checklist.counts(app.list, store.marks)
    return { done = done, issues = issues, total = total, title = app.list.title }
  end
  -- exports.goals(limit) -> the next unticked lines that name a map, through
  -- {goal: ...} or {map: ...}, in checklist order: { { text, maps = { { value, prefix } } } }.
  -- Map ids are normalized the way Checklist.normId does it.  Read-only;
  -- Infinite Mankeys' DIRECT mode uses it as "where to go next".
  mod.exports.goals = function(limit)
    attach()
    if not store.ready or type(app.list) ~= "table" then return nil end
    limit = tonumber(limit) or 5
    local out = {}
    for _, item in ipairs(app.list.items) do
      if store.marks[item.key] == nil and (item.auto or item.goals) then
        local maps = {}
        for _, rule in ipairs(item.goals or {}) do
          maps[#maps + 1] = { value = rule.value, prefix = rule.prefix }
        end
        for _, rule in ipairs(item.auto or {}) do
          if rule.kind == "map" then maps[#maps + 1] = { value = rule.value, prefix = rule.prefix } end
        end
        if #maps > 0 then
          out[#out + 1] = { text = item.text, maps = maps }
          if #out >= limit then break end
        end
      end
    end
    return out
  end
  mod.exports.open = function()
    attach()
    overlayOpen, dirty = true, true
  end

  openDefault()
end
