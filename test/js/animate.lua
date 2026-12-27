-- an endless animation on a page that is slow to draw leaves the computer time for everything else
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>A</title><p id=p>hello</p><script>var i = 0, p = document.getElementById('p')
function step() { p.style.marginLeft = (i++ % 9) + 'px'; requestAnimationFrame(step) } step()
addEventListener('click', () => { p.textContent = 'clicked'; setTimeout(() => { p.textContent = 'opened' }, 700) })</script>]]
http.get = function()
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end,
    getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS.right = nil PC.w, PC.h = 60, 32
local COST = 300 -- ms of each drawing
local now, draws, timers, id = 1e6, 0, {}, 0
os.epoch = function() return now end
os.clock = function() return now / 1000 end
os.startTimer = function(s) id = id + 1 timers[id] = now + s * 1000 return id end
os.cancelTimer = function(i) timers[i] = nil end
local lf = loadfile
loadfile = function(p, ...)
  local f, why = lf(p, ...)
  if not (f and p:find("engine/init.lua", 1, true)) then return f, why end
  return function(...)
    local E = f(...)
    local render = E.render
    E.render = function(...) draws, now = draws + 1, now + COST return render(...) end
    return E
  end
end
local function shows(s) for y = 1, PC.h do if PC.rows[y] and PC.rows[y][1]:find(s, 1, true) then return true end end end
local start, from, clicked, seen
function IDLE()
  local next_, at
  for k, t in pairs(timers) do if not at or t < at then next_, at = k, t end end
  now = math.max(now, at or now + 50)
  if next_ then timers[next_] = nil end
  start = start or now
  if not from and now - start > 5000 then from, draws = now, 0 end
  if from and not clicked and now - from > 20000 then
    local busy = draws * COST / (now - from)
    assert(draws > 5, "failed: the animation stopped")
    assert(busy < 0.35, ("failed: drawing took %d%% of the time"):format(busy * 100))
    clicked = now
    for y = 1, PC.h do if PC.rows[y][1]:find("hello", 1, true) then Q[#Q + 1] = {"mouse_click", 1, 4, y} end end
  end
  if clicked and not seen and shows("clicked") then
    assert(now - clicked <= 200 + 2 * COST, "failed: the click showed after " .. now - clicked .. " ms")
    seen = true
  end
  if clicked and shows("opened") then -- what the click opens a little later does not wait for the long rest either
    assert(seen and now - clicked <= 700 + 200 + 2 * COST, "failed: what the click opened showed after " .. now - clicked .. " ms")
    print("ANIMATE OK") os.exit(0)
  end
  assert(not clicked or now - clicked < 5000, "failed: the click never showed")
  return {"timer", next_ or 0}
end
assert(loadfile("/nexus/web.lua"))("https://page.test/")
