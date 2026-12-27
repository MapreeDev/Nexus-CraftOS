-- <img> with only width (or only width in CSS): when the photo arrives, the height becomes its own
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local f = assert(io.open("test/webp/a.webp", "rb")) -- 100x75
local webp = f:read("*a") f:close()
local page = "<title>t</title><style>body{margin:0}img{display:block}p{margin:0}.c{width:192px}</style><img src=a.webp width=192><p>UM</p><img class=c src=b.webp><p>DOIS</p>"
local function answer(u) return {getResponseHeaders = function() return {["Content-Type"] = u:find("webp") and "image/webp" or "text/html"} end,
  readAll = function() return u:find("webp") and webp or page end, getResponseCode = function() return 200 end, close = function() end} end
http.get = function(o) return answer(o.url) end
MON = nil MONS = {}
PC.w, PC.h = 51, 40
local function row(s) for y = 2, PC.h - 1 do local r = PC.rows[y] if r and r[1]:find(s, 1, true) then return y end end end
local start = os.clock()
function IDLE() if os.clock() - start < 1.5 then return {"nada"} end return nil end
assert(pcall(assert(loadfile("/nexus/web.lua")), "https://t.test/"))
-- 192x144 px = 12 lines each, below the bar
assert(row("UM") == 14 and row("DOIS") == 27, "failed: UM on line " .. tostring(row("UM")) .. ", DOIS on line " .. tostring(row("DOIS")))
print("IMGWIDTH OK")
