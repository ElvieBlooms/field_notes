# Field Notes

A tester's checklist for every Gen1Recomp game, in the game and on your
phone. Tick off the story as you play, flag a problem right where it happens
with a tag and a screenshot, and export a report with the game log.

- **In the game:** download `field_notes-X.Y.Z.zip` from
  [Releases](https://github.com/ElvieBlooms/field_notes/releases) and import
  it from the launcher. It shows on a second screen, as a Kanto Gear app, or
  from the START menu. How it works, and how to write your own checklist, is
  in [field_notes/README.md](field_notes/README.md).
- **On the web:** [elvieblooms.github.io/field_notes](https://elvieblooms.github.io/field_notes/)
  opens the same checklists, and the same ticks travel between the two as a
  tick file. Add `?url=` and a raw link to open any checklist,
  or `?list=crystal` for a built-in one.

It changes nothing in the game itself.

## What's here

- `field_notes/` is the mod: `main.lua` wires it into the engine, `lib/` has
  the checklist reader, the screen, the save and file handling, and
  `checklists/` has one checklist per game.
- `index.html` is the web page, one self-contained file served by GitHub
  Pages from the repo root. It reads the checklists straight from
  `field_notes/checklists/`.
- `tools/` has the tests:
  - `luajit tools/test.lua` checks the reader, the tick files and every
    bundled checklist (unique lines for each version, known version names).
  - `luajit tools/smoke.lua` runs the whole mod against a stand-in engine:
    ticking, flagging, tags, screenshots, reports, tick files, auto-ticks,
    the START-menu overlay and Test Checklist ticks carrying over.
  - `sh tools/parity.sh` checks the web page reads every checklist into the
    same lines as the game, so ticks match between them.

## Releasing

Bump `version` in `field_notes/manifest.json`, commit, then tag and push:

```
git tag v0.1.0 && git push --follow-tags
```

The release workflow runs the tests and the engine's modkit (validate
--strict, lint, pack) and attaches `field_notes-0.1.0.zip` to the release.
It refuses to build if the tag and the manifest disagree.

## Credits

Made by ElvieBlooms. The checklists are written for Field Notes; map names
come from the pret disassemblies. MIT licensed.
