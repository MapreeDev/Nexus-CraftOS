-- a script that measures what it just inserted needs the layout, not a drawing; the drawing after it reuses that layout
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>t</title><p id=out>top</p><div id=box></div><script>
document.getElementById('out').addEventListener('click', function(){
  var sizes = []
  for (var i = 1; i <= 5; i++) {
    var d = document.createElement('div'); d.style.height = (i * 12) + 'px'; d.textContent = 'item ' + i
    document.getElementById('box').appendChild(d)
    sizes.push(d.getBoundingClientRect().height)
  }
  document.getElementById('out').title = 'x'
  var last = document.createElement('div'); last.textContent = 'sizes ' + sizes.join(); document.body.appendChild(last)
  last.getBoundingClientRect()
})</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 60, 32
local renders, strips = 0, 0
local lf = loadfile
loadfile = function(p, ...)
  local f, why = lf(p, ...)
  if not (f and p:find("engine/init.lua", 1, true)) then return f, why end
  return function(...)
    local E = f(...)
    local render, strip = E.render, E.strip
    E.render = function(...) renders = renders + 1 return render(...) end
    E.strip = function(...) strips = strips + 1 return strip(...) end
    return E
  end
end
local at, step = os.clock(), 0
function IDLE()
  if os.clock() - at < 0.4 then return {"nothing"} end
  at, step = os.clock(), step + 1
  if step == 1 then renders, strips = 0, 0 return {"mouse_click", 1, 3, 3} end
  if step == 2 then return {"nothing"} end
  local text = {} for y = 1, PC.h do text[y] = PC.rows[y] and PC.rows[y][1] or "" end
  text = table.concat(text, "\n")
  assert(text:find("sizes 12,24,36,48,60", 1, true), "failed: wrong sizes: " .. text)
  assert(strips <= 2, "failed: measuring drew the page " .. strips .. " times")
  assert(renders <= 7, "failed: 6 measures and a drawing laid the page out " .. renders .. " times")
  print("MEASURE OK") os.exit(0)
end
assert(loadfile("/nexus/web.lua"))("https://page.test/")
