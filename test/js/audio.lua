-- minimal AudioContext wired to the speaker: only after a gesture on the page, and with a cap
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
MON = nil MONS.right = nil
local played = {}
peripheral = {getNames = function() return {"left"} end, hasType = function(_, t) return t == "speaker" end,
  wrap = function() return {playNote = function(inst, vol, pitch) played[#played + 1] = {inst = inst, vol = vol, pitch = pitch, at = os.epoch("utc")} return true end} end}
local page = [==[<title>Som</title><body><button id=b>Tocar</button> <button id=l>Sempre</button><p id=out>-</p>
<script>
var ctx = new AudioContext(), out = document.getElementById('out')
function note(f, type, when) {
  var o = ctx.createOscillator(); o.type = type || 'sine'; o.frequency.value = f
  o.connect(ctx.destination); o.start(when); return o
}
note(370)
out.textContent = 'antes:' + ctx.state
document.getElementById('b').onclick = function () {
  note(370); note(740, 'square'); note(880, 'triangle')
  note(185, 'sawtooth', ctx.currentTime + 0.3)
  note(440, 'sine', ctx.currentTime + 0.3).stop(ctx.currentTime)
  var loose = ctx.createOscillator(); loose.start()
  note(NaN); note(-1)
  out.textContent = 'depois:' + ctx.state
}
document.getElementById('l').onclick = function () { setInterval(function () { note(370) }, 20) }
</script>]==]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end,
  readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
local now = 0
os.epoch = function() return now end
local timers, id = {}, 0
os.startTimer = function(s) id = id + 1 timers[id] = now + s * 1000 return id end
os.cancelTimer = function(i) timers[i] = nil end
local log = ""
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log = s end end, close = function() end} end
local function find(s) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(s, 1, true) if x then return x, y end end end
local function screen() local t = {} for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local function check(c, what) if not c then error("failed: " .. what .. " (" .. #played .. " notas)\n" .. screen() .. "\n" .. log, 0) end end

local script = coroutine.wrap(function()
  -- the clock is fake: each pass with no event advances 10 ms and fires the timers
  local function pass(ms)
    for _ = 1, ms / 10 do
      now = now + 10
      for k, at in pairs(timers) do if now >= at then timers[k] = nil Q[#Q + 1] = {"timer", k} end end
      coroutine.yield({"nada"})
    end
  end
  local function tap(s) local x, y = find(s) check(x, "find " .. s) coroutine.yield({"mouse_click", 1, x, y}) coroutine.yield({"mouse_up", 1, x, y}) end
  pass(1000)
  check(find("antes:suspended"), "no gesture, the context stays suspended")
  check(#played == 0, "no gesture, no sound")
  tap("Tocar") pass(100)
  check(find("depois:running"), "after the tap the context runs")
  local got = {}
  for _, n in ipairs(played) do got[#got + 1] = n.inst .. ":" .. n.pitch end
  check(table.concat(got, " ") == "harp:12 bit:24 pling:15", "notes right away: " .. table.concat(got, " "))
  pass(400)
  check(#played == 4 and played[4].pitch == 0 and played[4].inst == "banjo", "the scheduled note plays later; the one stopped early, not")
  pass(2000)
  played = {}
  tap("Sempre") pass(3000)
  check(#played > 8 and #played <= 24 + 8, "at most 8 per second")
  pass(20000)
  check(#played == 60, "one tap releases at most 60 notes")
  coroutine.yield({"mouse_click", 1, 40, 10}) pass(20000)
  check(#played == 120, "a new gesture releases 60 more")
  DONE = true
end)
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if DONE then return nil end
  return script()
end
local ok, err = pcall(assert(loadfile("/nexus/web.lua")), "https://som.test/")
if not ok or not DONE then print(tostring(err)) print(screen()) print(log) os.exit(1) end
check(not log:find("error"), "no script error")
print("AUDIO OK")
