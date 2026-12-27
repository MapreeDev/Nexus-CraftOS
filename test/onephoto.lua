-- the same Next.js photo on the monitor and the computer: one request only, at the larger size
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>t</title><style>body{margin:0}img{display:block;width:100%;height:120px;object-fit:cover}</style>
<img width=2504 height=1680 src="/_next/image?url=%2Fa.jpg&amp;w=3840&amp;q=75"><p>fim</p>]]
local asked = {}
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
http.request = function(a) local u = type(a) == "table" and a.url or a if u:find("_next/image", 1, true) then asked[#asked + 1] = u end return true end
MON = nil MONS.right.w, MONS.right.h = 164, 52 PC.w, PC.h = 51, 19
local n = 0
function IDLE() if #Q > 0 then return table.remove(Q, 1) end n = n + 1 if n > 6 then return nil end return {"nada"} end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(#asked == 1, "failed: " .. #asked .. " pedidos: " .. table.concat(asked, " "))
assert(tonumber(asked[1]:match("w=(%d+)")) >= 1080, "failed: asked for the smaller one: " .. asked[1])
print("ONEPHOTO OK")
