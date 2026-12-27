-- a dialog opened from far down the page: fixed boxes show on screen, focus keeps the scroll,
-- the fields fill in and Escape reaches the page
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>t</title><p>top</p><div id=over></div><p><button id=open>OPEN</button></p><div id=under></div><div style="height:300px">.</div>
<script>
for (var i = 0; i < 15; i++) document.getElementById(i < 7 ? 'over' : 'under').innerHTML += '<p><button onclick="document.body.firstElementChild.textContent=\'under\'">------------------------------</button></p>'
document.getElementById('open').onclick = function(){
  document.documentElement.style.overflow = 'hidden'
  var box = document.createElement('div'); box.tabIndex = -1
  box.innerHTML = '<div style="position:fixed;top:0;left:0;right:0;bottom:0;background:#fff"><p>DIALOG</p><p><input id=name></p><p id=out>out</p><p><button id=ok>CONFIRM</button></p></div>'
  document.body.appendChild(box)
  setTimeout(function(){
    var before = scrollY
    box.focus({preventScroll: true})
    var kept = scrollY === before
    var name = document.getElementById('name'), clicked = ''
    document.getElementById('ok').onclick = function(){ clicked = 'confirmed' }
    name.focus()
    name.oninput = function(){ document.getElementById('out').textContent = 'typed ' + name.value }
    document.addEventListener('keydown', function(e){ if (e.key === 'Escape') { box.remove(); document.body.firstElementChild.textContent = 'closed ' + name.value + ' ' + kept + ' ' + clicked } })
    document.getElementById('out').textContent = 'ready'
  }, 100)
}
</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 60, 20
local function find(w) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local function screen() local t = {} for y = 1, PC.h do t[y] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local row
local steps = {
  function() for _ = 1, 6 do Q[#Q + 1] = {"mouse_scroll", 1, 5, 10} end end,
  function() local x, y = find("OPEN") assert(x, "failed: no button: " .. screen()) Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end,
  function() assert(find("DIALOG") and find("ready"), "failed: dialog not on screen: " .. screen())
    for c in ("ana"):gmatch(".") do Q[#Q + 1] = {"char", c} end end,
  -- while locked the wheel moves over the dialog, and a redraw leaves it where it is
  function() Q[#Q + 1] = {"mouse_scroll", 1, 5, 10} end,
  function() row = select(2, find("CONFIRM")) Q[#Q + 1] = {"char", "!"} end,
  function() assert(find("typed ana!") and select(2, find("CONFIRM")) == row, "failed: the dialog moved on redraw: " .. screen())
    local x, y = find("CONFIRM") Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end,
  function() Q[#Q + 1] = {"key", keys.escape, false} end,
  function() for _ = 1, 20 do Q[#Q + 1] = {"mouse_scroll", -1, 5, 10} end end,
  function() assert(find("closed ana! true confirmed"), "failed: Escape or preventScroll: " .. screen()) end,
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
print("DIALOG OK")
