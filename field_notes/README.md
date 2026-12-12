# Field Notes

A tester's checklist for every Gen1Recomp game. Tick off the story as you
play, flag a problem right where it happens with a tag and a screenshot, and
export a report with the game log. It grew out of Test Checklist, the one I
made for the Pokémon Pink beta, and now works for any mod and any game.

It changes nothing in the game itself.

## Where it shows

- **On a second screen**, like the AYN Thor's bottom screen or the companion
  window on desktop, it's there from the start. **CLOSE** puts it away, and
  **NOTES** in the START menu brings it back.
- **With Kanto Gear installed**, it's an app in Gear's Silph Store instead.
  Install it there and tap its tile; **CLOSE** hands the screen back to Gear.
- **On a one-screen device**, **NOTES** in the START menu opens Field Notes
  over the game, and the game waits until you close it. Use the d-pad and
  buttons or tap the screen.

**FIELD NOTES** in the Mods manager picks between **SECOND SCREEN** (the
second screen when there is one, the START menu when there isn't), **START
MENU** (always the START menu) and **OFF**.

The screen is the same size and shape as Recomp Achievements' (720x628, the
Thor's bottom screen, so it fills it edge to edge), with the same larger text.

### Sharing the second screen

Field Notes and Recomp Achievements take turns on the second screen. Kanto
Gear isn't needed for this:

- Whichever you opened last is the one you see. The other waits behind it,
  right where you left it.
- Each has a button for the other at the bottom of its list (**TROPHIES** in
  Field Notes, **Field Notes** in Recomp Achievements), so you can switch on
  the screen itself.
- Close the one in front and the other comes back. The display only turns
  off when you close the last one.
- Both stay off the screen while Galar Rising's raid pad is up, and step
  aside for NaviPlay as before.

This needs Recomp Achievements 2.9.1 or later. An older one still works,
but Field Notes waits behind it whenever it's open.

## Ticking

- Tap a line to tick it. Tap again to flag it as a problem (red !), and once
  more to clear it.
- Flagging asks what kind of problem it is: **VISUAL**, **TEXT**, **AUDIO**,
  **CRASH** or **SOFTLOCK**. Pick any that fit, then **DONE**. You can skip
  it by going straight to DONE.
- A flag notes where you are and the last 40 lines of the log. With
  **SCREENSHOT ON FLAG** on (it is by default), it also saves a screenshot of
  the game as it was, without Field Notes on top.
- Some lines tick themselves when you reach a place or catch a Pokémon.
  These auto-ticks only ever fill an empty box. They never undo a tick or a
  flag. Turn them off with **AUTO-TICKS** in the Mods manager.
- Drag to scroll. **SECTIONS** lists every section with its progress; tap one
  to jump to it.
- Ticks are kept in your save, so each playthrough has its own, and each
  checklist has its own within it. Load a save before ticking.

With buttons: up and down move, left and right jump a section, A ticks, B
goes back (and closes Field Notes from the list), SELECT opens SECTIONS and
START opens MENU.

## The menu

- **CHECKLIST** picks which checklist to use. The game you're playing comes
  first, then any a mod has handed over, then any of your own, then the
  other games'. Each save remembers its choice.
- **HIDE DONE** hides the lines you've ticked.
- **EXPORT REPORT** (also **EXPORT** at the bottom of the list) writes
  `field_notes/reports/report-001.txt` (then 002, 003...) and
  `field_notes/reports/latest.txt` in the game's save folder. The report
  holds:
  - your flagged lines with their tags, notes, where they happened and their
    screenshots
  - progress per section
  - the game, the cart and the COLORS setting
  - your mods and their versions
  - the log since the game started
- **SAVE TICKS FILE** writes your ticks to `field_notes/ticks/` as a tick
  file for the web page.
- **LOAD TICKS FILE** lists the tick files in `field_notes/ticks/` (and
  `field_notes/`), newest first. Pick one to replace this save's ticks for
  the current checklist with it. It asks first if you already have some.

## On your phone

The web page at **elvieblooms.github.io/field_notes** opens the same
checklists, with the same ticks, tags and notes. Ticks are kept in your
browser. To carry on from one to the other:

- From the page: **Export** saves a tick file. Put it in
  `field_notes/ticks/` in the game's save folder, then use **LOAD TICKS
  FILE**.
- From the game: **SAVE TICKS FILE**, copy the file to your phone, and use
  **Import** on the page.

The page can also open any checklist by link, so you can share
`elvieblooms.github.io/field_notes/?url=` followed by the raw link to your
mod's walkthrough.

## The checklists

There's one for each game, written for Field Notes:

- Red and Blue
- Yellow
- Gold and Silver
- Crystal
- Ruby and Sapphire
- Emerald
- FireRed and LeafGreen

Each one follows the story with every badge, rival battle, key item and HM,
and a line for each town, route and dungeon. Version pairs share a file, and
lines only one version has show only when you're playing it.

The **Pokémon Pink beta** walkthrough is bundled too, for now, until there's
a fuller Pink checklist. It opens first when you're playing the Pink cart
(or Yellow with Pink's mods), and ticks from Test Checklist carry over. The
copy here is a snapshot: the latest one is in the Pink repo, at
`docs/WALKTHROUGH.md`.

## Writing your own

Put a markdown file in `field_notes/` in the save folder, say
`field_notes/my_mod.md`, and pick it from **CHECKLIST**.

```markdown
# My Mod test

Anything that isn't a heading or a box is left out, so notes for testers
can go here.

## Setup

- [ ] Install the mod and start a new game: the title screen shows the new logo.
- [ ] Open OPTIONS: there's a MY MOD row. **Expected:** it's OFF by default.

## Pallet Town

- [ ] Walk into Pallet Town: the music is the new arrangement. {map: PALLET_TOWN}
- [ ] Only on Blue, the sign says something else. {only: blue}
```

- `# ` names the checklist, `## ` starts a section and `- [ ] ` is a line
  to tick. Everything else is left out, and so is anything inside
  `<!-- -->`.
- A line's ticks belong to its section and text, so you can add, remove and
  move other lines without losing them. Changing the line itself, or its
  section's heading, starts it fresh.
- Settings go in braces at the end of a line, and stay out of what's shown:
  - `{only: red, blue}` shows the line only on those versions. It takes
    `red`, `blue`, `yellow`, `gold`, `silver`, `crystal`, `ruby`,
    `sapphire`, `emerald`, `firered`, `leafgreen`, or `gen1`, `gen2`,
    `gen3`, `rse` and `frlg`. A heading can take it too.
  - `{map: PEWTER_CITY}` ticks the line when you enter that map. End it with
    `*` (`{map: MT_MOON*}`) to match any map whose name starts that way.
  - `{caught: PIKACHU}` ticks it when you catch one.
  - `{flag: EVENT_NAME}` ticks it when that story flag is set.
  - `{goal: PEWTER_GYM}` never ticks anything. It says where the line
    happens, for tools that play toward the story, like Infinite Mankeys'
    DIRECT mode. Use it on lines someone has to check by eye, where reaching
    the map doesn't mean the check was done.
  - Put several in one pair of braces with `;` between them:
    `{only: red; caught: EKANS}`.
- Map names are matched without caring about case, underscores or a `MAP_`
  or `FR_` in front, so `ROUTE_101`, `ROUTE101` and `MAP_ROUTE101` all
  match. Every map you enter is written to the log as `field notes: map ...`,
  so a report shows you the exact names.

Test Checklist's `test_checklist/walkthrough.md` shows up in the list too, if
you have one.

## For mod authors

A mod can hand Field Notes its own checklist, so testers don't have to copy a
file anywhere. List `field_notes` in `optional_dependencies`, then:

```lua
local notes = mod.find("field_notes")
if notes and notes.exports.api == 1 then
  notes.exports.register({
    id = "my_mod", title = "My Mod test", modId = mod.id,
    body = mod:read("checklist.md"),
    default = true, -- open it before the game's own checklist
  })
end
```

`default = true` is meant for a cart's own mod, where the checklist is the
point of the cart.

### Sharing the second screen from your own mod

Field Notes and Recomp Achievements share the screen through one small file,
`lib/screenshare.lua` (Screen Share). Copy it into your mod to take turns
with them too:

```lua
local ScreenShare = assert(load(mod:read("screenshare.lua")))()
local share = ScreenShare.new({
  mod = mod, id = mod.id, name = "My Mod",
  shown = function() return myScreenIsOpen end,   -- wants the screen now
  open = function() myScreenIsOpen = true end,     -- the others' button for you
})
mod.exports.secondScreen = share.exports
-- when the player opens yours: share:claim()
-- in render.compose, before pushing or polling touches:
local front, regained = share:frame(ctx.secondScreen)
if not front then return end
```

Only the one in front pushes frames, reads touches and turns the display on,
and `share:others()` lists the mods to show switch buttons for. The file
explains the rest.

## Coming from Test Checklist

Field Notes is a new mod with its own id, so the two can sit side by side.
The first time you open a checklist in a save that has Test Checklist ticks,
any ticks whose lines are in that checklist are carried over. The web page
brings over the old Pokémon Pink page's ticks the same way.

## Needs

`engine_internals`, to keep a longer log than the engine's 200 lines, to see
which game is running, and to read and write the `field_notes/` folder in the
save folder.

Field Notes runs on all three generations. The checklists' auto-ticks use the
map names from the pret disassemblies. If one of them never fires, please
send me the map name from your report.
