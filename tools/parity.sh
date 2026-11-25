#!/bin/sh
# Field Notes: checks the web page reads every bundled checklist into the
# same lines and keys as the game, for every version each file names.
# Run from the repo root: sh tools/parity.sh   (needs luajit and node)
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/keys.lua" <<'EOF'
local f = assert(io.open("field_notes/lib/checklist.lua", "rb"))
local Checklist = assert(loadstring(f:read("*a")))()
f:close()
for _, path in ipairs(arg) do
  local h = assert(io.open(path, "rb"))
  local body = h:read("*a")
  h:close()
  local versions = { "" }
  for v in pairs(Checklist.parse(body).versions) do versions[#versions + 1] = v end
  table.sort(versions)
  for _, v in ipairs(versions) do
    local list = Checklist.parse(body, { version = v ~= "" and v or nil })
    io.write(path, "\t", v, "\t", list.title, "\n")
    for _, it in ipairs(list.items) do io.write(path, "\t", v, "\t", it.key, "\n") end
  end
end
EOF

cat > "$tmp/keys.js" <<'EOF'
const fs = require("fs");
const html = fs.readFileSync("index.html", "utf8");
const script = html.slice(html.indexOf('"use strict";'), html.indexOf("// ---------- a little markdown"));
const parse = new Function(script.replace(/^const FORMAT[\s\S]*?\n(?=function load)/m, "") + "\nreturn parse;")();
const out = [];
for (const path of process.argv.slice(2)) {
  const body = fs.readFileSync(path, "utf8");
  const versions = ["", ...[...parse(body, null).versions].sort()];
  for (const v of versions) {
    const list = parse(body, v || null);
    out.push(path + "\t" + v + "\t" + list.title);
    for (const it of list.items) out.push(path + "\t" + v + "\t" + it.key);
  }
}
process.stdout.write(out.join("\n") + "\n");
EOF

files=$(ls field_notes/checklists/*.md)
cat > "$tmp/extra.md" <<'EOF'
# Edge cases {only: red}

<!-- one line comment -->
## Section **bold** {only: gen1}
- [ ] `code` and [link](http://x) {map: A; only: blue}
- [ ] Braces {not settings} stay
- [ ] Two groups {only: red} {map: B*}
* [x] Star bullet ticked
## Second
- [ ] ****
EOF
luajit "$tmp/keys.lua" $files "$tmp/extra.md" > "$tmp/lua.txt"
node "$tmp/keys.js" $files "$tmp/extra.md" > "$tmp/js.txt"
if diff "$tmp/lua.txt" "$tmp/js.txt"; then
  echo "parity: $(wc -l < "$tmp/lua.txt") lines match"
else
  echo "parity: the web page and the game read the checklists differently" >&2
  exit 1
fi
