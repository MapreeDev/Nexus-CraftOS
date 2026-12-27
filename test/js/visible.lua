-- IntersectionObserver, ResizeObserver and the scroll event follow the real screen
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>t</title><p id=log>log</p><p><a id=perto href=/a><b>perto</b></a></p><p id=some style="display:none">x</p>
<div id=gap style="height:900px">.</div><p><a id=longe href=/b>longe</a></p><div style="height:900px">.</div>
<script>var L=[],log=function(x){L.push(x);document.getElementById('log').textContent=L.join(' ')};window.L=L
var io=new IntersectionObserver(function(es){es.forEach(function(e){log((e.isIntersecting?'+':'-')+e.target.id+(e.intersectionRatio>.9?'1':'0'))})})
;['perto','some','longe'].forEach(function(i){io.observe(document.getElementById(i))})
new IntersectionObserver(function(es){es.forEach(function(e){log('m'+(e.isIntersecting?'+':'-'))})},{rootMargin:'0px 0px 1000px 0px'}).observe(document.getElementById('longe'))
new ResizeObserver(function(es){log('r'+Math.round(es[0].contentRect.height))}).observe(document.getElementById('gap'))
var n=0;addEventListener('scroll',function(){if(!n++)log('scroll')})
document.getElementById('perto').onclick=function(e){e.preventDefault();document.getElementById('gap').style.height='600px'}
</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 60, 20
local function row() local t = "" for y = 2, 5 do t = t .. (PC.rows[y] and PC.rows[y][1] or "") .. " " end return (t:gsub("%s+", " ")) end
local function find(w) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local first
local steps = {
  function() first = row()
    for _, w in ipairs{"+perto1", "-some0", "-longe0", "m+", "r900"} do assert(first:find(w, 1, true), "failed: no " .. w .. ": " .. first) end
    assert(not first:find("scroll"), "failed: scroll without scrolling")
    local e = {"mouse_scroll", 1, 5, 10} for _ = 1, 26 do Q[#Q + 1] = e end end,
  function() assert(find("longe"), "failed: did not scroll") for _ = 1, 40 do Q[#Q + 1] = {"mouse_scroll", -1, 5, 10} end end,
  function() local r = row()
    for _, w in ipairs{"scroll", "-perto0", "+longe1"} do assert(r:find(w, 1, true), "failed: no " .. w .. ": " .. r) end
    local x, y
    for i = 3, PC.h do local a = PC.rows[i][1]:find("^%s*perto%s*$") if a then x, y = 2, i end end
    Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end,
  function() assert(row():find("r600", 1, true), "failed: no r600: " .. row()) end,
}
local n, t = 0, os.clock()
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.6 then return {"nada"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(n > #steps, "failed: stopped early")
print("VISIBLE OK")
