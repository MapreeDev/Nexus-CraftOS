-- imagem com width em % e sem height: usa a proporcao medida (nxratio)
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local p = E.parse{html = '<style>body{margin:0}</style><img src=a width="50%" nxratio="4">', entities = function(s) return s end, load = function() return {} end}
local function find(n) if n.attrs and n.attrs.nxratio then n.attrs.nxratio = 4 end for _, c in ipairs(n.kids or n.children or n) do if type(c) == "table" then find(c) end end end
find(p.root or p.doc or p)
local pg = E.render(p, {cols = 100, rows = 38})
assert(pg.h >= 8 and pg.h <= 10, "altura " .. pg.h) -- 400 px / 4 = 100 px = 8,3 linhas
print("RATIO OK")
