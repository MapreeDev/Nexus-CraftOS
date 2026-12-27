-- several links with the same address: the tap reaches the one tapped (tabs and menus with href="#")
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>t</title><p><a href="#">um</a> e <a href="#"><b>dois</b></a> e <a href="#">tres</a></p><p id=r>-</p>
<script>document.querySelectorAll('a').forEach(function(a){a.addEventListener('click',function(e){e.preventDefault();document.getElementById('r').textContent='tocou '+a.textContent+' '+e.target.tagName})})</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 50, 12
local function find(word) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end end
local want = {{"um", "tocou um A"}, {"dois", "tocou dois B"}, {"tres", "tocou tres A"}}
local n, t0 = 0, os.clock()
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t0 < 0.4 then return {"nada"} end
  if n > 0 then assert(find(want[n][2]), "failed: " .. want[n][2] .. ", got " .. tostring(PC.rows[4] and PC.rows[4][1])) end
  n, t0 = n + 1, os.clock()
  if not want[n] then return nil end
  local x, y = find(want[n][1])
  return {"mouse_click", 1, x, y}
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(n == 4, "failed: stopped early")
print("SAMELINK OK")
