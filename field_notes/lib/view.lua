-- Field Notes: the checklist screen.
--
-- Draws one 720x628 frame and takes taps, drags and Game Boy buttons.
-- main.lua shows that frame on the second screen, or over the game as an
-- overlay on a one-screen device; this file doesn't know which.  The size,
-- the text sizes and the header and footer follow Recomp Achievements' second
-- screen (Modern.drawSecond), so the two look alike side by side: 720x628 is
-- the AYN Thor's bottom screen shape (1240x1080), so it fills it edge to edge.
--
-- Pages: the list, SECTIONS, MENU, the checklist picker, the tick-file
-- picker, and two pop-ups (quick tags for a flag, and yes/no).  Buttons:
-- up/down move, left/right jump a section or a page, A picks, B goes back,
-- SELECT opens SECTIONS and START opens MENU.
-- ------------------

local Checklist = select(1, ...) -- passed in by main.lua

local W, H = 720, 628
local HEADER, FOOTER, PAD, ROW = 92, 72, 18, 64
-- text sizes: title, body, small, tiny
local F_TITLE, F_BODY, F_SMALL, F_TINY = 27, 21, 18, 16
local BOX = 30 -- the tick box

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
  local f = self:font(F_BODY)
  for _, s in ipairs(list.sections) do
    local d, _, t = Checklist.counts(list, marks, s.first, s.last)
    if not (self.hideDone and d == t) then
      rows[#rows + 1] = { kind = "section", section = s, y = y, h = 52 }
      y = y + 52
      for i = s.first, s.last do
        if not (self.hideDone and marks[list.items[i].key] == "done") then
          local _, lines = f:getWrap(self:itemText(i), W - PAD * 2 - BOX - 16)
          local h = math.max(58, #lines * f:getHeight() + 22)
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

-- Laid out right to left from the edge, as Recomp Achievements does: the
-- page's own buttons, then CLOSE.  The other mods sharing the second screen
-- (lib/screenshare.lua) get a button each on the list, to switch to them.
function V:footerButtons()
  local list = {}
  if self.page == "list" then
    for _, peer in ipairs(self.app.peers and self.app.peers() or {}) do
      list[#list + 1] = { label = tostring(peer.name):upper(), peer = peer }
    end
    list[#list + 1] = { label = "SECTIONS" }
    list[#list + 1] = { label = "EXPORT" }
    list[#list + 1] = { label = "MENU", accent = true }
  else
    list[#list + 1] = { label = "BACK" }
  end
  if self.app.closable() then list[#list + 1] = { label = "CLOSE" } end
  local f = self:font(F_BODY)
  local x, y, h = W - PAD, H - FOOTER + 12, FOOTER - 24
  for i = #list, 1, -1 do
    local b = list[i]
    b.w = math.max(96, f:getWidth(b.label) + 34)
    x = x - b.w
    b.x, b.y, b.h = x, y, h
    x = x - 10
  end
  -- too many to fit: the switch buttons go first
  while list[1] and list[1].x < PAD and list[1].peer do table.remove(list, 1) end
  return list
end

function V:back()
  if self.page == "list" then
    if self.app.closable() then self.app.close() end
  elseif self.page == "pick" or self.page == "files" then self:open("menu")
  else self:open("list") end
end

function V:footer(b)
  local label = b.label
  if b.peer then
    -- hand the second screen to that mod; ours waits behind it
    pcall(b.peer.open)
  elseif label == "CLOSE" then self.app.close()
  elseif label == "SECTIONS" then self:open("sections")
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
  if y < HEADER then return end
  if y >= H - FOOTER then
    for _, b in ipairs(self:footerButtons()) do
      if inBox(b, x, y) then return self:footer(b) end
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

local G = love and love.graphics

-- Text is printed twice a pixel apart, as Recomp Achievements does on its
-- second screen (Modern.drawSecond), so it holds up scaled onto a panel and
-- the two screens match.
local function print2(s, x, y)
  x, y = math.floor(x + 0.5), math.floor(y + 0.5)
  G.print(s, x, y)
  G.print(s, x + 1, y)
end

local function printf2(s, x, y, w, align)
  x, y = math.floor(x + 0.5), math.floor(y + 0.5)
  G.printf(s, x, y, w, align)
  G.printf(s, x + 1, y, w, align)
end

local function rrect(mode, x, y, w, h, r, c, a)
  setColor(c, a)
  G.rectangle(mode, x, y, w, h, r, r)
end

-- text cut to a width, with "..." when it doesn't fit
local function fit(f, s, w)
  s = tostring(s or "")
  if f:getWidth(s) <= w then return s end
  while #s > 1 and f:getWidth(s .. "...") > w do
    -- drop a whole UTF-8 character (é in Pokémon)
    s = s:sub(1, -2)
    while #s > 0 and s:byte(-1) >= 0x80 and s:byte(-1) < 0xC0 do s = s:sub(1, -2) end
    if #s > 0 and s:byte(-1) >= 0xC0 then s = s:sub(1, -2) end
  end
  return s .. "..."
end

function V:drawCursor(i, x, y, w, h)
  if not self.padMode or i ~= self.cursor then return end
  G.setLineWidth(3)
  rrect("line", x, y, w, h, 10, C.cursor)
end

function V:drawList()
  local list, marks = self.app.list, self.app.store.marks
  local fBody, fSmall = self:font(F_BODY), self:font(F_SMALL)
  local top = HEADER - self.scroll
  for i, row in ipairs(self:listRows().rows) do
    local y = top + row.y
    if y + row.h >= HEADER and y < H - FOOTER then
      if row.kind == "section" then
        local d, n, t = Checklist.counts(list, marks, row.section.first, row.section.last)
        rrect("fill", 0, y + 4, W, row.h - 4, 0, C.panel)
        local right = ("%d/%d"):format(d, t) .. (n > 0 and ("  " .. n .. " flagged") or "")
        local rw = fSmall:getWidth(right)
        setColor(n > 0 and C.issue or C.dim); G.setFont(fSmall)
        print2(right, W - PAD - rw, y + 4 + (row.h - 4 - fSmall:getHeight()) / 2)
        setColor(d == t and C.done or C.section); G.setFont(fBody)
        print2(fit(fBody, row.section.title, W - PAD * 3 - rw), PAD, y + 4 + (row.h - 4 - fBody:getHeight()) / 2)
        self:drawCursor(i, 3, y + 6, W - 6, row.h - 8)
      else
        local item = list.items[row.index]
        local mark = marks[item.key]
        local bx, by = PAD, y + 12
        G.setLineWidth(2)
        if mark == "done" then
          rrect("fill", bx, by, BOX, BOX, 7, C.done)
          setColor(C.bg); G.setLineWidth(4)
          G.line(bx + 7, by + 15, bx + 13, by + 22, bx + 24, by + 8)
        elseif mark == "issue" then
          rrect("fill", bx, by, BOX, BOX, 7, C.issue)
          setColor(C.bg); G.setFont(fBody)
          printf2("!", bx, by + (BOX - fBody:getHeight()) / 2, BOX, "center")
        else
          rrect("line", bx + 1, by + 1, BOX - 2, BOX - 2, 7, C.dim)
        end
        setColor(mark == "done" and C.dim or C.text); G.setFont(fBody)
        printf2(self:itemText(row.index), PAD + BOX + 16, y + 11, W - PAD * 2 - BOX - 16, "left")
        setColor(C.panel); G.setLineWidth(1)
        G.line(PAD, y + row.h - 0.5, W - PAD, y + row.h - 0.5)
        self:drawCursor(i, 3, y + 3, W - 6, row.h - 6)
      end
    end
  end
  if #self:listRows().rows == 0 then
    setColor(C.dim); G.setFont(fBody)
    local msg = #list.items == 0 and "This checklist has no lines to tick."
      or "Everything here is ticked. Turn HIDE DONE off in MENU to see it all."
    printf2(msg, PAD * 2, HEADER + 50, W - PAD * 4, "center")
  end
  -- a scroll thumb, as on the achievements list
  local total, view = self:listRows().height, H - HEADER - FOOTER
  if total > view then
    local thumb = math.max(30, view * view / total)
    local ty = HEADER + (view - thumb) * (self.scroll / math.max(1, total - view))
    rrect("fill", W - 6, ty, 3, thumb, 1.5, C.dim, 0.7)
  end
end

function V:drawPage()
  local fBody, fSmall = self:font(F_BODY), self:font(F_SMALL)
  for i, r in ipairs(self:pageRows()) do
    local y = HEADER + (i - 1) * ROW - self.scroll
    if y + ROW >= HEADER and y < H - FOOTER then
      rrect("fill", PAD, y + 5, W - PAD * 2, ROW - 10, 10, C.panel)
      local right = r.right or ""
      local rw = math.min(fSmall:getWidth(right), W * 0.42)
      local ty = y + (ROW - fBody:getHeight()) / 2
      setColor(r.color or C.text); G.setFont(fBody)
      print2(fit(fBody, r.label, W - PAD * 4 - rw - 16), PAD * 2, ty)
      setColor(C.dim); G.setFont(fSmall)
      local shown = fit(fSmall, right, rw)
      print2(shown, W - PAD * 2 - fSmall:getWidth(shown), y + (ROW - fSmall:getHeight()) / 2)
      self:drawCursor(i, PAD - 3, y + 2, W - PAD * 2 + 6, ROW - 4)
    end
  end
end

function V:drawPopup()
  local p = self.popup
  local fTitle, fBody, fSmall = self:font(F_TITLE), self:font(F_BODY), self:font(F_SMALL)
  rrect("fill", 0, 0, W, H, 0, C.bg, 0.8)
  rrect("fill", PAD, 160, W - PAD * 2, p.kind == "tags" and 250 or 260, 14, C.panel)
  setColor(C.text); G.setFont(p.kind == "tags" and fTitle or fBody)
  printf2(p.kind == "tags" and "What kind of problem?" or p.text, PAD * 2, 180, W - PAD * 4, "center")
  if p.kind == "tags" then
    setColor(C.dim); G.setFont(fSmall)
    printf2("Pick any that fit, then DONE.", PAD * 2, 180 + fTitle:getHeight() + 6, W - PAD * 4, "center")
  end
  for i, b in ipairs(popupButtons(p)) do
    local on = (p.kind == "tags" and p.chosen[b.tag]) or b.done or b.yes
    rrect("fill", b.x, b.y, b.w, b.h, 12, on and (b.tag and C.tagOn or C.done) or C.button)
    setColor(on and not b.tag and C.bg or C.text); G.setFont(fBody)
    printf2(b.label, b.x, b.y + (b.h - fBody:getHeight()) / 2, b.w, "center")
    if self.padMode and i == p.cursor then
      G.setLineWidth(3)
      rrect("line", b.x - 4, b.y - 4, b.w + 8, b.h + 8, 14, C.cursor)
    end
  end
end

function V:draw()
  G = love.graphics
  local app = self.app
  local fTitle, fBody, fSmall = self:font(F_TITLE), self:font(F_BODY), self:font(F_SMALL)
  G.clear(C.bg[1], C.bg[2], C.bg[3], 1)
  G.setScissor(0, HEADER, W, H - HEADER - FOOTER)
  if self.page == "list" then self:drawList() else self:drawPage() end
  G.setScissor()

  -- header: the page or checklist, progress, the version being played
  rrect("fill", 0, 0, W, HEADER, 0, C.bg)
  local done, issues, total = Checklist.counts(app.list, app.store.marks)
  local titles = { sections = "Sections", menu = "Menu", pick = "Choose a checklist", files = "Load a tick file" }
  local right = app.info.versionName or ""
  local rw = right ~= "" and fSmall:getWidth(right) + 16 or 0
  setColor(C.text); G.setFont(fTitle)
  print2(fit(fTitle, titles[self.page] or app.list.title, W - PAD * 2 - rw), PAD, 14)
  if right ~= "" then
    setColor(C.section); G.setFont(fSmall)
    print2(right, W - PAD - fSmall:getWidth(right), 14 + (fTitle:getHeight() - fSmall:getHeight()) / 2)
  end
  local status = app.status()
  setColor(C.dim); G.setFont(fSmall)
  print2(status or ("%d of %d done"):format(done, total), PAD, 14 + fTitle:getHeight() + 6)
  if issues > 0 and not status then
    local s = issues .. " flagged"
    setColor(C.issue); print2(s, W - PAD - fSmall:getWidth(s), 14 + fTitle:getHeight() + 6)
  end
  rrect("fill", PAD, HEADER - 12, W - PAD * 2, 5, 2.5, C.panel)
  if total > 0 and done > 0 then rrect("fill", PAD, HEADER - 12, (W - PAD * 2) * done / total, 5, 2.5, C.done) end

  -- footer
  rrect("fill", 0, H - FOOTER, W, FOOTER, 0, C.panel)
  G.setFont(fBody)
  for _, b in ipairs(self:footerButtons()) do
    rrect("fill", b.x, b.y, b.w, b.h, 12, b.accent and C.done or C.button)
    setColor(b.accent and C.bg or C.text)
    print2(b.label, b.x + (b.w - fBody:getWidth(b.label)) / 2, b.y + (b.h - fBody:getHeight()) / 2)
  end

  if self.popup then self:drawPopup() end
  if self.toast and love.timer.getTime() < self.toastUntil then
    G.setFont(fSmall)
    local _, lines = fSmall:getWrap(self.toast, W - PAD * 4)
    local th = #lines * fSmall:getHeight() + 22
    rrect("fill", PAD, H - FOOTER - th - 10, W - PAD * 2, th, 10, C.bg, 0.95)
    setColor(C.text); printf2(self.toast, PAD * 2, H - FOOTER - th - 10 + 11, W - PAD * 4, "center")
  end
end

-- true while a toast is up, so the screen redraws when it goes away
function V:toastShowing()
  return self.toast ~= nil and love.timer.getTime() < self.toastUntil
end

return V
