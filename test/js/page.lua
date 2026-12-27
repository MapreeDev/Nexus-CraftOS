-- pages in the browser: a timer whose notice arrives while the script runs, and the error log
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>P</title><body><p id=a>a</p><p id=b>b</p>
<script>setTimeout(() => { document.getElementById('a').textContent = 'disparou' }, 100)
setTimeout(() => { document.getElementById('b').textContent = 'depois' }, 900)</script>
<script src=lento.js></script>
<script src=cur.js></script><script>var x; x.um</script><script>var y; y.dois</script>]]
local lento = "var t = Date.now(); while (Date.now() - t < 400) {}"
http.get = function(o)
  local b = o.url:find("lento") and lento or o.url:find("cur.js", 1, true) and "document.getElementById('b').setAttribute('title', document.currentScript.src)\nconsole.log(document.currentScript.getAttribute('src'))\nif (document.currentScript.getAttribute('src') !== 'cur.js') throw new Error('sem currentScript')" or page
  return {getResponseHeaders = function() return {["Content-Type"] = o.url:find("lento") and "text/javascript" or "text/html"} end,
    readAll = function() return b end, getResponseCode = function() return 200 end, close = function() end}
end
-- real timers: the notice arrives at the right time, even in the middle of a script
local timers, id = {}, 0
os.startTimer = function(s) id = id + 1 timers[id] = os.clock() + s return id end
local function due() for k, at in pairs(timers) do if os.clock() >= at then timers[k] = nil Q[#Q + 1] = {"timer", k} end end end
local pull = os.pullEvent
os.pullEvent = function(f) due() return pull(f) end
local queue = os.queueEvent
os.queueEvent = function(...) due() return queue(...) end
local log = ""
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log = s end end, close = function() end} end
MON = nil MONS.right = nil
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local start = os.clock()
function IDLE()
  -- only timers wake the browser: no decorative events
  while os.clock() - start < 2 do
    due()
    if #Q > 0 then return table.remove(Q, 1) end
  end
  assert(screen():find("disparou", 1, true) and screen():find("depois", 1, true), "failed: the timer stopped\n" .. screen())
  assert(log:find("reading 'um'", 1, true) and log:find("reading 'dois'", 1, true), "failed: log: " .. log)
  assert(not log:find("currentScript", 1, true) and not log:find("cur.js:", 1, true), "failed: currentScript: " .. log)
  print("PAGE OK")
end
assert(loadfile("/nexus/web.lua"))("https://pagina.test/")
