-- scrolling: no page rebuild when a script changes nothing, one drawing per burst, only the new rows painted
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local rows = {}
for i = 1, 300 do rows[i] = "<p id=p" .. i .. " class=c style='color:red'>row " .. i .. "</p>" end
local page = "<title>S</title><style>p{margin:0}.box{background:linear-gradient(#123,#fed);height:900px}</style><body><div class=box>x</div>" .. table.concat(rows) .. [[
<script>var seen = 0, p = document.getElementById('p1')
addEventListener('scroll', () => { seen++; p.style.transform = ''; p.style.color = 'red'; p.className = 'c'; p.setAttribute('title', 't'); p.removeAttribute('lang') })
p.setAttribute('title', 't')
addEventListener('keydown', e => { if (e.key == 'z') document.title = 'seen ' + seen })</script>]]
http.get = function()
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end,
    getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS.right = nil PC.w, PC.h = 60, 32
local E, renders, painted = nil, 0, 0
local lf = loadfile
loadfile = function(p, ...)
  local f, why = lf(p, ...)
  if not f then return f, why end
  if p:find("engine/init.lua", 1, true) then
    return function(...)
      E = f(...)
      local render = E.render
      E.render = function(...) renders = renders + 1 return render(...) end
      return E
    end
  elseif p:find("engine/paint.lua", 1, true) then
    return function(...)
      local make = f(...)
      return function(...)
        local P = make(...)
        local paint = P.paint
        P.paint = function(root, cols, a, b, ...) painted = painted + b - a + 1 return paint(root, cols, a, b, ...) end
        return P
      end
    end
  end
  return f
end
local function shown() local t = {} for y = 1, PC.h - 1 do t[y] = table.concat(PC.rows[y], "\n") end return table.concat(t, "\n") .. table.concat(PC.pal, " ", 1, 16) end
local function wheel(n, d) for _ = 1, n do Q[#Q + 1] = {"mouse_scroll", d or 1, 5, 5} end end
local at, step, rest = os.clock(), 0, 0
local blits, before
local steps = {
  function() renders, painted, blits = 0, 0, PC.blits wheel(6) end,
  function()
    local frames = (PC.blits - blits) / PC.h
    assert(frames < 2.5, "failed: 6 wheel events in a row drew " .. frames .. " times")
    assert(renders == 0, "failed: a script that changed nothing rebuilt the page " .. renders .. " times")
    assert(painted <= 40, "failed: 18 rows of scrolling painted " .. painted)
    wheel(40) end,
  function() wheel(1) end,
  function() wheel(5, -1) end,
  function() before = shown() PC.w = 61 Q[#Q + 1] = {"term_resize"} end,
  function() PC.w = 60 Q[#Q + 1] = {"term_resize"} end, -- painted from scratch at the same place
  function() assert(shown() == before, "failed: the reused rows differ from a fresh drawing") end,
}
function IDLE()
  while os.clock() - at < 0.35 do return {"nothing"} end
  at, step = os.clock(), step + 1
  if not steps[step] then return end
  steps[step]()
  return table.remove(Q, 1) or {"nothing"}
end
assert(loadfile("/nexus/web.lua"))("https://page.test/")
assert(step > #steps, "failed: stopped early")
print("SCROLL OK")
