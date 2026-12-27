-- boxes with overflow auto scroll their own content: a locked page stays under its overlay while the
-- dialog moves, clicks land on what is drawn, and scripts see the offsets
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local lines = {}
for i = 1, 40 do lines[i] = "<p>page line " .. i .. "</p>" end
local function filler(a, z) local t = {} for i = a, z do t[#t + 1] = "<p>field " .. i .. "</p>" end return table.concat(t) end
local page = [[<title>t</title><style>p{margin:0}.f{position:fixed;top:0;left:0;right:0;bottom:0}</style>
<header style="position:relative;z-index:50"><nav style="position:fixed;top:0;left:0;right:0;z-index:100;background:#000;color:#fff">NAV</nav></header>
<div id=side style="height:48px;overflow-y:auto">]] .. filler(101, 110) .. [[</div>
<p><button id=open>OPEN</button></p><p><button id=read>READ</button></p><p id=log>log</p>
]] .. table.concat(lines) .. [[
<div id=portal></div>
<script>
var log = document.getElementById('log'), side = document.getElementById('side')
document.getElementById('read').onclick = function(){ log.textContent = 'side ' + side.scrollTop + ' ' + (side.scrollHeight > side.clientHeight) }
document.getElementById('open').onclick = function(){
  document.documentElement.style.overflow = 'hidden'
  document.getElementById('portal').innerHTML = '<div style="position:relative;z-index:100"><div class=f style="background:#222"></div>' +
    '<div class=f id=scroller style="overflow:auto"><div style="background:#fff;margin:0 40px"><p>DIALOG TOP</p><p><button id=focus>FOCUS</button></p>]] .. filler(1, 30) .. [[<p><input id=name placeholder=NAMEFIELD></p><p><button id=ok>CONFIRM</button></p><p id=out>out</p><p><button id=top>TOTOP</button></p></div></div></div>'
  var s = document.getElementById('scroller'), out = document.getElementById('out')
  document.getElementById('ok').onclick = function(){ out.textContent = 'ok ' + (s.scrollTop > 0) + ' ' + (s.scrollHeight - s.clientHeight >= s.scrollTop) }
  document.getElementById('focus').onclick = function(){ document.getElementById('name').focus() }
  document.getElementById('top').onclick = function(){ s.scrollTop = 0 }
}
</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 40, 20
local function find(w) for y = 2, PC.h - 1 do local x = PC.rows[y] and PC.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local function screen() local t = {} for y = 1, PC.h do t[y] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local function need(w) assert(find(w), "failed: no " .. w .. ": " .. screen()) end
local function gone(w) assert(not find(w), "failed: " .. w .. " on screen: " .. screen()) end
local function click(w) local x, y = find(w) assert(x, "failed: no " .. w .. ": " .. screen()) Q[#Q + 1] = {"mouse_click", 1, x, y} end
local function wheel(n, d, y) for _ = 1, n do Q[#Q + 1] = {"mouse_scroll", d, 5, y or 10} end end
local function key(k) Q[#Q + 1] = {"key", keys[k], false} end
local nav_row
local steps = {
  -- an unlocked page: the wheel over a box moves the box, then the page
  function() need("field 101") gone("field 108") nav_row = select(2, find("field 101")) wheel(1, 1, nav_row) end,
  function() gone("field 101") need("field 104") need("OPEN") click("READ") end,
  function() need("side 36 true") wheel(1, 1, nav_row) end,
  function() need("field 110") wheel(5, -1, 10) end,
  -- locked: the overlay covers everything, keys and wheel move the dialog
  function() click("OPEN") end,
  function() need("DIALOG TOP") gone("NAV") gone("page line") wheel(2, 1) end,
  function() gone("DIALOG TOP") gone("page line") gone("NAV") need("field 8") key("pageDown") end,
  function() key("pageDown") key("pageDown") end,
  function() need("CONFIRM") gone("page line") wheel(10, 1) end,
  function() need("CONFIRM") gone("page line") click("CONFIRM") end,
  function() need("ok true true") click("TOTOP") end,
  function() need("DIALOG TOP") gone("CONFIRM") end,
  -- focus moved by the keyboard scrolls the dialog, not the page
  function() click("FOCUS") end,
  function() need("NAMEFIELD") gone("DIALOG TOP") gone("page line") end,
  function() for _ = 1, 40 do Q[#Q + 1] = {"mouse_scroll", -1, 5, 10} end end,
  function() need("DIALOG TOP") gone("page line") end,
}
local n, t = 0, os.clock()
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.5 then return {"nada"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(n > #steps, "failed: stopped early at " .. n)
print("SCROLLBOX OK")
