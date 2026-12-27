-- each page starts by giving back the parts the one before it used: a full disk may then remove them
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return "<p>hi</p><script>1</script>" end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil
local said, host = {}, loadfile
loadfile = function(p, ...)
  if p:find("nexus/get.lua", 1, true) then return function() return {need = function(key) said[#said + 1] = key return true end, release = function() said[#said + 1] = "release" end} end end
  return host(p, ...)
end
local at, asked = os.clock(), false
function IDLE()
  if os.clock() - at < 0.4 then return {"nothing"} end
  local order = table.concat(said, " ")
  assert(order:find("release js", 1, true), "failed: " .. order)
  print("RELEASE OK") os.exit(0)
end
assert(loadfile("/nexus/web.lua"))("https://page.test/")
