-- image with width in % and no height: uses the measured ratio (nxratio)
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local p = E.parse{html = '<style>body{margin:0}</style><img src=a width="50%" nxratio="4">', entities = function(s) return s end, load = function() return {} end}
local function find(n) if n.attrs and n.attrs.nxratio then n.attrs.nxratio = 4 end for _, c in ipairs(n.kids or n.children or n) do if type(c) == "table" then find(c) end end end
find(p.root or p.doc or p)
local pg = E.render(p, {cols = 100, rows = 38})
assert(pg.h >= 8 and pg.h <= 10, "height " .. pg.h) -- 400 px / 4 = 100 px = 8.3 rows
print("RATIO OK")
-- with width only, a photo that has not arrived holds the space of a photo, not of a line; an icon stays square
local function height(html)
  local q = E.parse{html = "<style>body{margin:0}img{display:block}</style>" .. html, entities = function(s) return s end, load = function() return {} end}
  return E.render(q, {cols = 100, rows = 38}).h
end
assert(height('<img src=a width=360>') == 20, "photo height: " .. height('<img src=a width=360>'))
assert(height('<img src=a width=48>') == 4, "icon: " .. height('<img src=a width=48>'))
print("LARGURA OK")
