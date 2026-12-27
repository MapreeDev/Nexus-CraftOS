-- small drawings made of boxes are placed by points (2x3 per letter): a round button stays round and
-- the three bars of a menu button stay three, evenly spaced and in the middle
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
-- the screen as points: "#" where the colour is light
local function shot(html)
  local st = E.strip(E.render(E.parse{html = html, entities = function(s) return s end, load = function() return {} end}, {cols = 14, rows = 7}), 1, 7, function() end)
  local function light(hex) local v = st.pal[tonumber(hex, 16) + 1] return math.floor(v / 256) % 256 > 110 end
  local rows = {}
  for y = 0, 20 do
    local r = {}
    for x = 0, 27 do
      local cx, cy = math.floor(x / 2) + 1, math.floor(y / 3) + 1
      local c, i = st.text[cy]:byte(cx), x % 2 + (y % 3) * 2
      local on = c >= 128 and c < 160 and math.floor((c - 128) / 2 ^ i) % 2 == 1
      r[#r + 1] = light((on and st.fg or st.bg)[cy]:sub(cx, cx)) and "#" or "."
    end
    rows[y + 1] = table.concat(r)
  end
  return rows
end
local function page(box, bar)
  local bars = ""
  for _, top in ipairs{13.25, 18.75, 24.25} do bars = bars .. ('<i style="top:%spx"></i>'):format(top) end
  return "<style>body{margin:0;background:#000}div{position:absolute;left:21px;top:19px;width:39px;height:39px;" .. box ..
    "}i{position:absolute;left:11.5px;width:16px;height:1.5px;background:" .. bar .. "}</style><div>" .. bars .. "</div>"
end
local function mirrored(rows, name)
  local x1, x2, y1, y2 = 99, 0, 99, 0
  for y, r in ipairs(rows) do
    local a, b = r:find("#"), r:match(".*()#")
    if a then x1, x2, y1, y2 = math.min(x1, a), math.max(x2, b), math.min(y1, y), math.max(y2, y) end
  end
  for y = y1, y2 do
    local r = rows[y]:sub(x1, x2)
    assert(r == r:reverse(), name .. " not mirrored: " .. table.concat(rows, "\n"))
    assert(r == rows[y1 + y2 - y]:sub(x1, x2), name .. " not mirrored up and down:\n" .. table.concat(rows, "\n"))
  end
  return x1, x2, y1, y2
end
-- the bars alone
local rows = shot(page("", "#fff"))
local x1, x2, y1, y2 = mirrored(rows, "menu")
assert(x2 - x1 == 4, "bar width in points: " .. (x2 - x1 + 1))
local lit = ""
for y = y1, y2 do lit = lit .. (rows[y]:find("#") and "#" or ".") end
assert(lit == "#.#.#", "three bars expected, got " .. lit)
local cx, cy = (x1 + x2) / 2 - 0.5, (y1 + y2) / 2 - 0.5 -- middle of the drawing, in points
assert(math.abs(cx * 4 - 40.5) <= 2 and math.abs(cy * 4 - 38.5) <= 2, "menu off centre " .. cx .. " " .. cy)
-- the round button alone
x1, x2, y1, y2 = mirrored(shot(page("background:#fff;border-radius:9999px", "transparent")), "circle")
assert(x2 - x1 + 1 == 9 and y2 - y1 + 1 == 9, ("circle of 39px in points: %dx%d"):format(x2 - x1 + 1, y2 - y1 + 1))
-- dark bars inside the light circle
mirrored(shot(page("background:#fff;border-radius:9999px", "#000")), "button")
-- a one-colour logo too dark for what is behind it is lifted to white, not to a tint of the background
local st = E.strip(E.render(E.parse{html = '<style>body{margin:0;background:#283c6e}</style><svg width="80" height="24" viewBox="0 0 80 24" fill="#14285a"><path d="M0 0h80v24H0z"/></svg>',
  entities = function(s) return s end, load = function() return {} end}, {cols = 14, rows = 7}), 1, 7, function(b, w, h, tw, th) return E.decode(b.svg, w, h, tw, th, b.s.color) end)
local white = false
for _, v in ipairs(st.pal) do white = white or v == 0xFFFFFF end
assert(white, "lifted logo is not white")
print("DOTS OK")
