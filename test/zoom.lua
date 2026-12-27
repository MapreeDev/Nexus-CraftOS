-- page zoom: CSS px per letter = 8/zoom and 12/zoom
package.preload["cc.audio.dfpwm"] = function() return {make_decoder = function() return function() return {} end end} end
dofile("test/sim.lua")
local E = assert(loadfile("/nexus/engine/init.lua"))("src/nexus/engine")
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local function parse(h) return E.parse{html = h, entities = function(s) return s end, load = function() return {} end} end
local function page(h, zoom, cols, get)
  local pg = E.render(parse(h), {cols = cols or 164, rows = 50, zoom = zoom})
  return pg, E.strip(pg, 1, pg.h, get or function() end)
end
local H = "<style>body{margin:0}p,h1,h2{margin:0}</style>"

-- window and media queries
local Q = H .. "<style>p{display:none}@media (max-width:875px){.a{display:block}}@media (min-resolution:1.5dppx){.b{display:block}}</style><p class=a>estreita</p><p class=b>densa</p>"
local _, s = page(Q, 1.5)
eq(E.V.vw, 875, "width at 150%") eq(E.V.vh, 400, "height at 150%")
eq(s.text[1]:sub(1, 8), "estreita", "max-width at 150%") eq(s.text[2]:sub(1, 5), "densa", "resolution at 150%")
_, s = page(Q, 1) eq(E.V.vw, 1312, "width at 100%") eq((s.text[1] or ""):find("%a"), nil, "media does not apply at 100%")
eq(E.C.media("(-webkit-min-device-pixel-ratio:1.5)"), false, "dpr at 100%")

-- images get dots
local function dots(zoom)
  local tw, th
  page(H .. "<img src=a.png width=80 height=48>", zoom, 164, function(_, _, _, a, b) tw, th = a, b end)
  return tw .. "x" .. th
end
eq(dots(1), "20x12", "dots at 100%") eq(dots(1.5), "30x18", "dots at 150%") eq(dots(2), "40x24", "dots at 200%") eq(dots(0.75), "15x9", "dots at 75%")
-- box: 48px tall
for _, t in ipairs{{1, 4}, {1.5, 6}, {2, 8}} do
  eq(page(H .. "<div style='height:48px;background:red'></div>", t[1]).h, t[2], "48px box at " .. t[1])
end
-- headings grow with blocks; plain text keeps one letter per cell
eq(page(H .. "<h2 style='font-size:24px'>Ola</h2>", 1).h, 2, "24px heading at 100% uses blocks")
eq(page(H .. "<h2 style='font-size:24px'>Ola</h2>", 1.5).h, 2, "h2 at 150% in blocks")
eq(page(H .. "<h1 style='font-size:32px'>Ola</h1>", 1.5).h, 3, "h1 at 150% with 3 lines")
_, s = page(H .. "<p style='font-size:16px'>texto comum</p>", 2) eq(s.text[1]:sub(1, 11), "texto comum", "16px at 200%")

-- real browser on the 164x52 monitor
local HTML = H .. [[<title>Z</title><div style='height:480px'></div><p>marca</p><a href="http://t/dois" style='display:block;width:80px;height:48px;background:blue'>ir</a>
<form><input name=q style='display:block;width:160px;height:24px;border:0;padding:0'></form><div onclick="location.href='http://t/tres'" style='width:80px;height:48px;background:red'></div><div style='height:2000px'></div>]]
local real = http.get
local asked = {}
http.get = function(o)
  if not o.url:find("^http://t/") then return real(o) end
  asked[#asked + 1] = o.url
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return HTML end, getResponseCode = function() return 200 end, close = function() end}
end
local set = {}
settings = {get = function(k, d) local v = set[k] if v == nil then return d end return v end, set = function(k, v) set[k] = v end, save = function() end}
local m = MONS.right
m.w, m.h = 164, 52
local function find(word) for y = 2, m.h - 1 do local x = m.rows[y] and m.rows[y][1]:find(word, 1, true) if x then return x, y end end end
local function bar() return m.rows[m.h][1] end
local function touch(x, y) return {"monitor_touch", "right", x, y} end
local function plus() return touch(m.w - 1, m.h) end
local function minus() return touch(m.w - 10, m.h) end
local steps = {
  function() eq(bar():sub(-12), " -  100%  + ", "bar") return {"mouse_scroll", 11, 1, 1} end,
  function() local x, y = find("marca") eq(y ~= nil, true, "'marca' on screen") return {"mouse_scroll", 1, 1, 1} end,
  function() return plus() end,   -- 125%
  function() return plus() end,   -- 150%
  function()
    eq(bar():sub(-12), " -  150%  + ", "150% in the bar") eq(set["nexus.zoom"] and set["nexus.zoom"].right, 150, "remembered")
    local x, y = find("marca") eq(x, 1, "'marca' still on screen") eq(y and y < 20, true, "same spot at the top (" .. tostring(y) .. ")")
    local lx, ly = find("ir")
    local ix = ly + 6 -- 48px = 6 lines at 150%
    return touch(2, ix) -- field: 160px = 30 letters, 24px = 3 lines
  end,
  function() return {"char", "a"} end,
  function()
    local x, y = find("marca")
    eq(m.blink, true, "cursor on") eq(m.cy, y + 8, "cursor on the field line (150%)") eq(m.cx <= 3, true, "cursor in column (" .. m.cx .. ")")
    return {"key", "leftCtrl"}
  end,
  function() return {"key", "zero"} end,
  function() eq(bar():sub(-12), " -  100%  + ", "Ctrl+0") return {"key", "equals"} end,
  function() eq(bar():sub(-12), " -  125%  + ", "Ctrl +") return {"key", "minus"} end,
  function() return {"key", "minus"} end,
  function() eq(bar():sub(-12), " -  75%   + ", "Ctrl -") return {"key", "zero"} end,
  function() return {"key_up", "leftCtrl"} end,
  function() return plus() end,
  function() return plus() end,
  function() return plus() end, -- 200%
  function() eq(bar():sub(-12), " -  200%  + ", "200%") local x, y = find("marca") eq(y ~= nil, true, "'marca' at 200%") return touch(20, y + 20) end, -- box with onclick: bottom corner, 80px = 20 letters, 48px = 8 lines
  function() return {"web_js"} end,
  function() eq(asked[#asked], "http://t/tres", "tap on the box at 200%") return minus() end,
}
local i, last = 0, nil
function IDLE()
  if not last then last = true return {"web_img"} end
  last = false
  i = i + 1
  return steps[i] and steps[i]() or nil
end
local ok, err = pcall(assert(loadfile("/nexus/web.lua")), "http://t/um")
if not ok then eq(err, nil, "web.lua") end
eq(i > #steps - 1, true, "all steps (" .. i .. ")")
print(fails == 0 and "ZOOM OK" or fails .. " falhas")
