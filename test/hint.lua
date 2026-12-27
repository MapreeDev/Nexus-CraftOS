-- a flat one-colour logo is fitted to the dot grid: equal stems come out equal, gaps stay open
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
-- one dot every 4 units; returns the rows of dots
local function draw(body, tw, th)
  local im = E.decode(('<svg viewBox="0 0 %d %d" fill="#fff">%s</svg>'):format(tw * 4, th * 4, body), tw * 4, th * 4, tw, th, {1, 1, 1, 1})
  local rows = {}
  for y = 0, th - 1 do
    local r = {}
    for x = 1, tw do
      local a = im.a[y * tw + x]
      assert(a < 0.05 or a > 0.95, "half-lit dot: " .. a)
      r[x] = a > 0.5 and "#" or "."
    end
    rows[#rows + 1] = table.concat(r)
  end
  return rows
end
local function runs(row)
  local out = {}
  for a, s, b in row:gmatch("()(#+)()") do out[#out + 1] = {a, #s, b} end
  return out
end
-- stems of 1.5 dots, 1.07 dots apart, at any phase: three equal stems with a gap between them
for phase = 0, 3 do
  local body = ""
  for i = 0, 2 do body = body .. ('<path d="M%f 4h6v24h-6z"/>'):format(phase + i * 10.3) end
  local r = runs(draw(body, 14, 8)[4])
  assert(#r == 3, "stems merged or lost at phase " .. phase .. ": " .. #r)
  assert(r[1][2] == r[2][2] and r[2][2] == r[3][2], ("uneven stems at phase %d: %d %d %d"):format(phase, r[1][2], r[2][2], r[3][2]))
end
-- the same letter repeated at fractional positions looks the same each time
local function n(x) return ('<path d="M%f 6h6v3c2-3 12-5 16 1v18h-6v-15c-2-3-10-2-10 2v13h-6z"/>'):format(x) end
local rows = draw(n(1.3) .. n(30.1) .. n(58.9), 24, 8)
local starts = {}
for x = 1, 24 do
  local used, before = false, false
  for _, row in ipairs(rows) do used = used or row:sub(x, x) == "#" before = before or row:sub(x - 1, x - 1) == "#" and x > 1 end
  if used and not before then starts[#starts + 1] = x end
end
assert(#starts == 3, "letters merged: " .. #starts)
for _, row in ipairs(rows) do
  local w = starts[2] - starts[1] - 1
  local a = row:sub(starts[1], starts[1] + w - 1)
  assert(row:sub(starts[2], starts[2] + w - 1) == a and row:sub(starts[3], starts[3] + w - 1) == a, "letters differ: " .. table.concat(rows, "/"))
end
print("HINT OK")
