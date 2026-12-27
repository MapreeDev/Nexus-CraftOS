-- a reply that arrives while the screen is rebuilt in the middle of the scripts must not be lost
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = "<title>T</title><body><p id=r>esperando</p>" .. ("<p>linha <b>de</b> <i>texto</i> para a montagem demorar</p>"):rep(1500)
  .. [[<script>var t = Date.now(); while (Date.now() - t < 300) {}
document.getElementById('r').textContent = 'pediu'
fetch('https://t.test/d').then(function(x){ return x.text() }).then(function(x){ document.getElementById('r').textContent = 'chegou ' + x })</script>]]
http.get = function(o)
  local b = o.url:find("/d$") and "ok" or page
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return b end,
    getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS.right = nil
local idle = 0
function IDLE() idle = idle + 1 if idle < 2000 then return {"nada"} end end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
for y = 1, PC.h do if PC.rows[y] and PC.rows[y][1]:find("chegou ok", 1, true) then print("LOSTREPLY OK") return end end
error("failed: the reply was lost")
