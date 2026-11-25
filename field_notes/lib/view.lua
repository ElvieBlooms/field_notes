-- Field Notes: the checklist screen.
--
-- Draws one 540x620 frame (the size Test Checklist pushed to the Thor's
-- bottom screen) and takes taps, drags and Game Boy buttons.  main.lua shows
-- that frame on the second screen, or over the game as an overlay on a
-- one-screen device; this file doesn't know which.
--
-- Pages: the list, SECTIONS, MENU, the checklist picker, the tick-file
-- picker, and two pop-ups (quick tags for a flag, and yes/no).  Buttons:
-- up/down move, left/right jump a section or a page, A picks, B goes back,
-- SELECT opens SECTIONS and START opens MENU.
-- ------------------

local Checklist = select(1, ...) -- passed in by main.lua

local W, H = 540, 620
local HEADER, FOOTER, PAD, ROW = 64, 72, 14, 52

local C = {
  bg = { 0.09, 0.10, 0.12 }, panel = { 0.15, 0.16, 0.19 }, text = { 0.93, 0.93, 0.95 },
  dim = { 0.62, 0.64, 0.70 }, done = { 0.36, 0.78, 0.45 }, issue = { 0.95, 0.38, 0.38 },
  section = { 0.48, 0.74, 0.62 }, button = { 0.24, 0.26, 0.31 }, cursor = { 0.98, 0.82, 0.36 },
  tagOn = { 0.80, 0.30, 0.34 },
}

local V = {}
V.__index = V
V.W, V.H = W, H

-- app: the list and store plus the actions main.lua provides (see main.lua)
function V.new(app)
  return setmetatable({
    app = app, page = "list", scroll = 0, cursor = 1, padMode = false,
    hideDone = false, dirty = true, fonts = {}, toast = nil, toastUntil = 0,
  }, V)
end

function V:font(size)
  if not self.fonts[size] then
    local ok, f = pcall(love.graphics.newFont, size)
    self.fonts[size] = ok and f or love.graphics.getFont()
  end
  return self.fonts[size]
end

function V:say(text, seconds)
  self.toast, self.toastUntil, self.dirty = text, love.timer.getTime() + (seconds or 4), true
end

-- The checklist (or the hide-done setting) changed: rebuild the rows.
function V:reset(keepPlace)
  self.rowsCache = nil
  if not keepPlace then self.scroll, self.cursor = 0, 1 end
  self.dirty = true
end

local function setColor(c, a) love.graphics.setColor(c[1], c[2], c[3], a or 1) end

-- -------- the list's rows: { kind = "section"|"item", y, h, index|section }

function V:listRows()
  if self.rowsCache then return self.rowsCache end
  local list, marks = self.app.list, self.app.store.marks
  local rows, y = {}, 0
  local f = self:font(18)
  for _, s in ipairs(list.sections) do
    local d, _, t = Checklist.counts(list, marks, s.first, s.last)
    if not (self.hideDone and d == t) then
      rows[#rows + 1] = { kind = "section", section = s, y = y, h = 44 }
      y = y + 44
      for i = s.first, s.last do
        if not (self.hideDone and marks[list.items[i].key] == "done") then
          local _, lines = f:getWrap(self:itemText(i), W - PAD * 2 - 48)
          local h = math.max(44, #lines * f:getHeight() + 16)
          rows[#rows + 1] = { kind = "item", index = i, y = y, h = h }
          y = y + h
        end
      end
    end
  end
  self.rowsCache = { rows = rows, height = y }
  return self.rowsCache
end

function V:itemText(i)
  local item = self.app.list.items[i]
  local note = self.app.store.notes[item.key]
  if self.app.store.marks[item.key] == "issue" and type(note) == "table" and type(note.tags) == "table" and #note.tags > 0 then
    return item.text .. "  [" .. table.concat(note.tags, ", ") .. "]"
  end
  return item.text
end

-- -------- simple pages: { label, right, color, run }

function V:pageRows()
  local app, rows = self.app, {}
  local function add(label, right, run, color) rows[#rows + 1] = { label = label, right = right, run = run, color = color } end
  if self.page == "sections" then
    local list, marks = app.list, app.store.marks
    for _, s in ipairs(list.sections) do
      local d, n, t = Checklist.counts(list, marks, s.first, s.last)
      add(s.title, ("%d/%d"):format(d, t) .. (n > 0 and ("  " .. n .. "!") or ""), function()
        self:open("list")
        self:jumpTo(s)
      end, d == t and C.done or (n > 0 and C.issue or nil))
    end
  elseif self.page == "menu" then
    add("CHECKLIST", app.info.title, function() self:open("pick") end)
    add("HIDE DONE", self.hideDone and "ON" or "OFF", function()
      self.hideDone = not self.hideDone
      self:reset()
    end)
    add("EXPORT REPORT", "report + log", function() app.exportReport() end)
    add("SAVE TICKS FILE", "for the web page", function() app.saveTicks() end)
    add("LOAD TICKS FILE", "from the web page", function() self:open("files") end)
    if app.closable() then add("CLOSE FIELD NOTES", "", function() app.close() end) end
    add("BACK", "", function() self:open("list") end)
  elseif self.page == "pick" then
    for _, src in ipairs(self.cached or {}) do
      add(src.title, src.note, function()
        app.openChecklist(src.id)
        self:open("list")
      end, src.id == app.info.id and C.done or nil)
    end
    add("BACK", "", function() self:open("menu") end)
  elseif self.page == "files" then
    local files = self.cached or {}
    if #files == 0 then add("No tick files in field_notes/", "", function() end, C.dim) end
    for _, f in ipairs(files) do
      add(f.name, f.note, function() app.loadTicks(f.path) end, f.matches and nil or C.dim)
    end
    add("BACK", "", function() self:open("menu") end)
  end
  return rows
end

function V:open(page)
  self.page, self.scroll, self.cursor, self.dirty = page, 0, 1, true
  self.rowsCache = nil
  -- both pages read files, so once when they open rather than every frame
  self.cached = nil
  if page == "pick" then self.cached = self.app.sources()
  elseif page == "files" then self.cached = self.app.tickFiles() end
end

function V:jumpTo(section)
  for i, row in ipairs(self:listRows().rows) do
    if row.kind == "section" and row.section == section then
      self.scroll, self.cursor = row.y, i
    end
  end
  self:clampScroll()
end

-- -------- pop-ups

-- Quick tags for the line just flagged.
function V:askTags(key)
  local note = self.app.store.notes[key]
  local chosen = {}
  if type(note) == "table" and type(note.tags) == "table" then
    for _, t in ipairs(note.tags) do chosen[t] = true end
  end
  self.popup = { kind = "tags", key = key, chosen = chosen, cursor = 1 }
  self.dirty = true
end

function V:ask(question, yes)
  self.popup = { kind = "confirm", text = question, yes = yes, cursor = 2 }
  self.dirty = true
end

local function popupButtons(p)
  local out = {}
  if p.kind == "tags" then
    local bw, bh = (W - PAD * 2 - 40 - 20) / 3, 56
    for i, tag in ipairs(Checklist.TAGS) do
      local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
      out[#out + 1] = { label = tag, tag = tag, x = PAD + 20 + col * (bw + 10), y = 260 + row * (bh + 10), w = bw, h = bh }
    end
    local col = #Checklist.TAGS % 3
    local row = math.floor(#Checklist.TAGS / 3)
    out[#out + 1] = { label = "DONE", done = true, x = PAD + 20 + col * (bw + 10), y = 260 + row * (bh + 10), w = bw, h = bh }
  else
    local bw = (W - PAD * 2 - 40 - 10) / 2
    out[1] = { label = "YES", yes = true, x = PAD + 20, y = 340, w = bw, h = 56 }
    out[2] = { label = "NO", x = PAD + 30 + bw, y = 340, w = bw, h = 56 }
  end
  return out
end

function V:popupPick(b)
  local p = self.popup
  if p.kind == "tags" then
    if b.done then
      local tags = {}
      for _, t in ipairs(Checklist.TAGS) do if p.chosen[t] then tags[#tags + 1] = t end end
      self.popup = nil
      self.app.setTags(p.key, tags)
      self.rowsCache = nil
    else
      p.chosen[b.tag] = not p.chosen[b.tag] or nil
    end
  else
    self.popup = nil
    if b.yes then p.yes() end
  end
  self.dirty = true
end

-- -------- scrolling

function V:contentHeight()
  if self.page == "list" then return self:listRows().height end
  return #self:pageRows() * ROW
end

function V:clampScroll()
  local maxScroll = math.max(0, self:contentHeight() - (H - HEADER - FOOTER))
  self.scroll = math.max(0, math.min(self.scroll, maxScroll))
end

function V:rowCount()
  if self.page == "list" then return #self:listRows().rows end
  return #self:pageRows()
end

function V:rowBox(i)
  if self.page == "list" then
    local r = self:listRows().rows[i]
    return r and r.y, r and r.h
  end
  return (i - 1) * ROW, ROW
end

function V:showCursor()
  local y, h = self:rowBox(self.cursor)
  if not y then return end
  local view = H - HEADER - FOOTER
  if y < self.scroll then self.scroll = y
  elseif y + h > self.scroll + view then self.scroll = y + h - view end
  self:clampScroll()
end

-- -------- footer

function V:footerButtons()
  local labels
  if self.page == "list" then labels = { "SECTIONS", "EXPORT", "MENU" }
  else labels = { "BACK" } end
  local out, n = {}, #labels
  local bw = (W - PAD * (n + 1)) / n
  for i, label in ipairs(labels) do
    out[i] = { label = label, x = PAD + (i - 1) * (bw + PAD), y = H - FOOTER + 12, w = bw, h = FOOTER - 24 }
  end
  return out
end

function V:back()
  if self.page == "list" then
    if self.app.closable() then self.app.close() end
  elseif self.page == "pick" or self.page == "files" then self:open("menu")
  else self:open("list") end
end

function V:footer(label)
  if label == "SECTIONS" then self:open("sections")
  elseif label == "MENU" then self:open("menu")
  elseif label == "EXPORT" then self.app.exportReport()
  elseif label == "BACK" then self:back() end
  self.dirty = true
end

-- -------- picking a row (tap or A)

function V:activate(i)
  if self.page == "list" then
    local row = self:listRows().rows[i]
    if not row or row.kind ~= "item" then return end
    local item = self.app.list.items[row.index]
    local mark = self.app.cycle(row.index)
    if mark == "issue" then self:askTags(item.key) end
    -- with HIDE DONE on, a ticked line leaves the list; keep the place
    self.rowsCache = nil
    self.cursor = math.min(self.cursor, math.max(1, #self:listRows().rows))
  else
    local r = self:pageRows()[i]
    if r and r.run then r.run() end
  end
  self.dirty = true
end

-- -------- input

local function inBox(b, x, y) return x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h end

function V:tap(x, y)
  self.padMode = false
  self.dirty = true
  if self.popup then
    for _, b in ipairs(popupButtons(self.popup)) do
      if inBox(b, x, y) then return self:popupPick(b) end
    end
    return
  end
  if y < HEADER then
    if self.app.closable() and x > W - 120 then self.app.close() end
    return
  end
  if y >= H - FOOTER then
    for _, b in ipairs(self:footerButtons()) do
      if inBox(b, x, y) then return self:footer(b.label) end
    end
    return
  end
  local ly = y - HEADER + self.scroll
  for i = 1, self:rowCount() do
    local ry, rh = self:rowBox(i)
    if ly >= ry and ly < ry + rh then
      self.cursor = i
      return self:activate(i)
    end
  end
end

function V:drag(dy)
  if self.popup then return end
  self.scroll = self.scroll - dy
  self:clampScroll()
  self.dirty = true
end

function V:button(name)
  self.padMode, self.dirty = true, true
  local p = self.popup
  if p then
    local buttons = popupButtons(p)
    if name == "left" or name == "up" then p.cursor = (p.cursor - 2) % #buttons + 1
    elseif name == "right" or name == "down" then p.cursor = p.cursor % #buttons + 1
    elseif name == "a" then self:popupPick(buttons[p.cursor])
    elseif name == "b" then
      if p.kind == "tags" then self:popupPick(buttons[#buttons]) else self.popup = nil end
    end
    return
  end
  local n = self:rowCount()
  if name == "up" or name == "down" then
    if n == 0 then return end
    self.cursor = math.max(1, math.min(n, self.cursor + (name == "up" and -1 or 1)))
    self:showCursor()
  elseif name == "left" or name == "right" then
    if self.page == "list" then
      -- the previous or next section heading
      local rows, step = self:listRows().rows, name == "left" and -1 or 1
      local i = self.cursor + step
      while rows[i] and rows[i].kind ~= "section" do i = i + step end
      if rows[i] then self.cursor = i elseif step < 0 then self.cursor = 1 end
    else
      local page = math.floor((H - HEADER - FOOTER) / ROW)
      self.cursor = math.max(1, math.min(n, self.cursor + (name == "left" and -page or page)))
    end
    self:showCursor()
  elseif name == "a" then
    self:activate(self.cursor)
  elseif name == "b" then
    self:back()
  elseif name == "select" then
    self:open(self.page == "sections" and "list" or "sections")
  elseif name == "start" then
    self:open(self.page == "menu" and "list" or "menu")
  end
end

-- -------- drawing

function V:drawList()
  local list, marks = self.app.list, self.app.store.marks
  local f, top = self:font(18), HEADER - self.scroll
  for i, row in ipairs(self:listRows().rows) do
    local y = top + row.y
    if y + row.h >= HEADER and y < H - FOOTER then
      if row.kind == "section" then
        setColor(C.panel); love.graphics.rectangle("fill", 0, y, W, row.h)
        local d, n, t = Checklist.counts(list, marks, row.section.first, row.section.last)
        setColor(C.section); love.graphics.setFont(self:font(19))
        love.graphics.print(row.section.title, PAD, y + 11)
        setColor(n > 0 and C.issue or C.dim); love.graphics.setFont(self:font(16))
        love.graphics.printf(("%d/%d"):format(d, t) .. (n > 0 and ("  " .. n .. "!") or ""), 0, y + 13, W - PAD, "right")
      else
        local item = list.items[row.index]
        local mark = marks[item.key]
        local bx, by = PAD, y + 10
        setColor(C.dim); love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", bx, by, 26, 26, 4)
        if mark == "done" then
          setColor(C.done); love.graphics.setLineWidth(4)
          love.graphics.line(bx + 5, by + 13, bx + 11, by + 20, bx + 22, by + 6)
        elseif mark == "issue" then
          setColor(C.issue); love.graphics.rectangle("fill", bx + 2, by + 2, 22, 22, 3)
          setColor(C.bg); love.graphics.setFont(self:font(18)); love.graphics.printf("!", bx, by + 2, 26, "center")
        end
        setColor(mark == "done" and C.dim or C.text); love.graphics.setFont(f)
        love.graphics.printf(self:itemText(row.index), PAD + 44, y + 8, W - PAD * 2 - 48, "left")
        setColor(C.panel); love.graphics.setLineWidth(1)
        love.graphics.line(PAD, y + row.h - 1, W - PAD, y + row.h - 1)
      end
      if self.padMode and i == self.cursor then
        setColor(C.cursor); love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", 3, y + 2, W - 6, row.h - 4, 6)
      end
    end
  end
  if #self:listRows().rows == 0 then
    setColor(C.dim); love.graphics.setFont(self:font(18))
    local msg = #list.items == 0 and "This checklist has no lines to tick."
      or "Everything here is ticked. Turn HIDE DONE off in MENU to see it all."
    love.graphics.printf(msg, PAD * 2, HEADER + 40, W - PAD * 4, "center")
  end
end

function V:drawPage()
  for i, r in ipairs(self:pageRows()) do
    local y = HEADER + (i - 1) * ROW - self.scroll
    if y + ROW >= HEADER and y < H - FOOTER then
      setColor(C.panel); love.graphics.rectangle("fill", PAD, y + 4, W - PAD * 2, ROW - 8, 6)
      setColor(r.color or C.text); love.graphics.setFont(self:font(18))
      local f = self:font(18)
      local right = r.right or ""
      local rw = self:font(15):getWidth(right)
      local maxLabel = W - PAD * 4 - math.min(rw, 220) - 12
      local label = r.label
      while f:getWidth(label) > maxLabel and #label > 4 do label = label:sub(1, -5) .. "..." end
      love.graphics.print(label, PAD * 2, y + 15)
      setColor(C.dim); love.graphics.setFont(self:font(15))
      love.graphics.printf(right, W / 2 - 40, y + 17, W / 2 + 40 - PAD * 2, "right")
      if self.padMode and i == self.cursor then
        setColor(C.cursor); love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", PAD - 2, y + 2, W - PAD * 2 + 4, ROW - 4, 7)
      end
    end
  end
end

function V:drawPopup()
  local p = self.popup
  setColor(C.bg, 0.75); love.graphics.rectangle("fill", 0, 0, W, H)
  setColor(C.panel); love.graphics.rectangle("fill", PAD, 170, W - PAD * 2, 300, 10)
  setColor(C.text); love.graphics.setFont(self:font(19))
  local title = p.kind == "tags" and "What kind of problem?" or p.text
  love.graphics.printf(title, PAD * 2, 190, W - PAD * 4, "center")
  if p.kind == "tags" then
    setColor(C.dim); love.graphics.setFont(self:font(15))
    love.graphics.printf("Pick any that fit, then DONE.", PAD * 2, 222, W - PAD * 4, "center")
  end
  for i, b in ipairs(popupButtons(p)) do
    local on = p.kind == "tags" and p.chosen[b.tag]
    setColor(on and C.tagOn or C.button); love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8)
    setColor(C.text); love.graphics.setFont(self:font(17))
    love.graphics.printf(b.label, b.x, b.y + (b.h - self:font(17):getHeight()) / 2, b.w, "center")
    if self.padMode and i == p.cursor then
      setColor(C.cursor); love.graphics.setLineWidth(3)
      love.graphics.rectangle("line", b.x - 3, b.y - 3, b.w + 6, b.h + 6, 9)
    end
  end
end

function V:draw()
  local app = self.app
  love.graphics.clear(C.bg[1], C.bg[2], C.bg[3], 1)
  love.graphics.setScissor(0, HEADER, W, H - HEADER - FOOTER)
  if self.page == "list" then self:drawList() else self:drawPage() end
  love.graphics.setScissor()
  -- header
  setColor(C.panel); love.graphics.rectangle("fill", 0, 0, W, HEADER)
  local done, issues, total = Checklist.counts(app.list, app.store.marks)
  local titles = { sections = "Sections", menu = "Menu", pick = "Choose a checklist", files = "Load a tick file" }
  setColor(C.text); love.graphics.setFont(self:font(20))
  local title = titles[self.page] or app.list.title
  local f, maxW = self:font(20), W - PAD * 2 - (app.closable() and 110 or 0)
  while f:getWidth(title) > maxW and #title > 4 do title = title:sub(1, -5) .. "..." end
  love.graphics.print(title, PAD, 10)
  setColor(C.dim); love.graphics.setFont(self:font(15))
  local status = app.status()
  love.graphics.print(status or ("%d of %d done"):format(done, total), PAD, 38)
  if issues > 0 and not status then
    setColor(C.issue); love.graphics.printf(issues .. " flagged", 0, 38, W - PAD, "right")
  end
  if app.closable() then
    setColor(C.button); love.graphics.rectangle("fill", W - 104, 10, 92, 26, 6)
    setColor(C.text); love.graphics.setFont(self:font(15))
    love.graphics.printf("CLOSE", W - 104, 14, 92, "center")
  end
  setColor(C.done); love.graphics.rectangle("fill", 0, HEADER - 4, W * (total > 0 and done / total or 0), 4)
  -- footer
  setColor(C.panel); love.graphics.rectangle("fill", 0, H - FOOTER, W, FOOTER)
  love.graphics.setFont(self:font(17))
  for _, b in ipairs(self:footerButtons()) do
    setColor(C.button); love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8)
    setColor(C.text); love.graphics.printf(b.label, b.x, b.y + (b.h - self:font(17):getHeight()) / 2, b.w, "center")
  end
  if self.popup then self:drawPopup() end
  if self.toast and love.timer.getTime() < self.toastUntil then
    love.graphics.setFont(self:font(16))
    local _, lines = self:font(16):getWrap(self.toast, W - PAD * 4)
    local th = #lines * self:font(16):getHeight() + 20
    setColor(C.bg, 0.94); love.graphics.rectangle("fill", PAD, H - FOOTER - th - 10, W - PAD * 2, th, 8)
    setColor(C.text); love.graphics.printf(self.toast, PAD * 2, H - FOOTER - th, W - PAD * 4, "center")
  end
end

-- true while a toast is up, so the screen redraws when it goes away
function V:toastShowing()
  return self.toast ~= nil and love.timer.getTime() < self.toastUntil
end

return V
