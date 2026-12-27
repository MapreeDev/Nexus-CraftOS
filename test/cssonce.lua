-- the reading of the sheets skips what cannot matter, without changing the result
_ENV = _ENV or _G
table.unpack = table.unpack or unpack
settings = {get = function(_, d) return d end}
fs = {exists = function() return false end}
NEXUS_DIR = "src/nexus"
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function page(css, body)
  local p = E.parse({html = "<style>" .. table.concat(css, "</style><style>") .. "</style>" .. body, entities = function(s) return s end, load = function() return {} end})
  local pg = E.render(p, {cols = 30, rows = 10})
  return pg, E.strip(pg, 1, 3, function() end), p
end
local A, B = ".a{background:#f00}.b{color:#00f}", ".a{background:#0f0}"
local pg, st = page({A, B, A}, "<div class='a'>hi</div>")
assert(pg.rules == select(1, page({B, A}, "<div class='a'>hi</div>")).rules, "a repeated sheet is read once")
local red = false for _, c in ipairs(st.pal) do if c == 0xFF0000 then red = true end end
assert(red, "the last copy of the sheet wins")
-- the first of two equal sheets still sets the order of the layers
local L = "@layer x{.a{background:#f00}}"
_, st = page({L, "@layer y{.a{background:#00f}}", L}, "<div class='a'>hi</div>")
local blue = false for _, c in ipairs(st.pal) do if c == 0x0000FF then blue = true end end
assert(blue, "layer y comes after x")
-- a rule skipped for its class comes in when the class appears
local p
pg, st, p = page({A}, "<div id='n'>hi</div>")
local function find(n) for _, c in ipairs(n.children) do if c.tag then if c.attrs.id == "n" then return c end local r = find(c) if r then return r end end end end
local n = find(p.root)
E.rescan(p)
n.attrs.class, n.cls = "a", {a = true}
E.rescan(p)
st = E.strip(E.render(p, {cols = 30, rows = 10}), 1, 3, function() end)
red = false for _, c in ipairs(st.pal) do if c == 0xFF0000 then red = true end end
assert(red, "the class that appeared brings its rule")
print("CSSONCE OK")
