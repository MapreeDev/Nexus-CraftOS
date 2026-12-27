-- a script the page inserts that does not fit: no "error" for it (frameworks would give up on the whole page),
-- and the user hears about the site's own, not about another host's
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local function page(src) return "<title>t</title><p id=r>waiting</p><script>var s=document.createElement('script');s.src='" .. src ..
  "';s.onerror=function(){document.getElementById('r').textContent='refused'};document.body.appendChild(s)</script>" end
local function run(src)
  http.get = function(o)
    local b = o.url:find("big%.js") and ("/"):rep(500000) or page(src)
    return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return b end, getResponseCode = function() return 200 end, close = function() end}
  end
  MON = nil MONS.right = nil PC.w, PC.h = 60, 20
  local n, seen = 0
  function IDLE()
    if #Q > 0 then return table.remove(Q, 1) end
    n = n + 1
    if n < 100 then return {"nada"} end
    local t = {} for y = 1, PC.h do t[y] = PC.rows[y] and PC.rows[y][1] or "" end
    seen = seen or table.concat(t, "\n")
  end
  assert(loadfile("/nexus/web.lua"))("https://t.test/")
  assert(seen:find("waiting", 1, true), "failed: the page was told of an error: " .. seen)
  return seen:find("grande demais", 1, true) ~= nil
end
assert(run("/big.js"), "failed: nothing said about the site's own script")
assert(not run("https://other.test/big.js"), "failed: status about another host's script")
print("INSERTED OK")
