-- speakers on other computers: a small world with computers in a line, each hearing only its neighbours.
-- 1 plays a video, 2 and 3 are speakers (3 only hears 2), 4 is an ordinary computer next to 1
_ENV = _ENV or _G
local unpack = table.unpack or unpack
local floor = math.floor
local VT = 1000000 -- ms
local HEARS = {[1] = {2, 4}, [2] = {1, 3}, [3] = {2}, [4] = {1}}
local PCS, SENT = {}, {}
local texts = dofile("src/nexus/lang/en.lua")
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end
local function computer(id, config, speakers)
  local pc = {id = id, queue = {}, timers = {}, config = config, files = {}, screen = {}, spk = {}}
  local env = setmetatable({}, {__index = _G})
  env._ENV = env
  env.NEXUS_DIR = "/nexus"
  env.loadfile = function(path) return loadfile((path:gsub("^/nexus", "src/nexus")), "t", env) end
  env.settings = {get = function(k, d) local v = pc.config[k] if v == nil then return d end return copy(v) end,
    set = function(k, v) pc.config[k] = copy(v) end, unset = function(k) pc.config[k] = nil end, save = function() pc.saves = (pc.saves or 0) + 1 return true end}
  local timer = 0
  env.os = {getComputerID = function() return id end, epoch = function() return VT end,
    startTimer = function(s) timer = timer + 1 pc.timers[timer] = VT + s * 1000 return timer end, cancelTimer = function(n) pc.timers[n] = nil end,
    queueEvent = function(...) pc.queue[#pc.queue + 1] = {...} end,
    pullEvent = function(want) while true do local e = {coroutine.yield()} if not want or e[1] == want then return unpack(e) end end end}
  local all = {back = "modem"}
  for i = 1, speakers do
    local s = {log = {}, fin = 0}
    -- as in the game: takes the next piece only when little is left to play
    s.playAudio = function(buf, volume)
      if s.fin - VT > 500 then return false end
      local at = math.max(VT, s.fin)
      s.log[#s.log + 1] = {at = at, media = buf[1], n = #buf, volume = volume}
      s.fin = at + #buf / 48
      return true
    end
    s.stop = function() s.fin, s.stopped = VT, VT end
    pc.spk[i], all["speaker_" .. i] = s, "speaker"
  end
  env.peripheral = {getNames = function() local r = {} for n in pairs(all) do r[#r + 1] = n end table.sort(r) return r end,
    hasType = function(n, k) return all[n] == k end, wrap = function(n) return pc.spk[tonumber(n:match("%d+"))] end}
  env.rednet = {isOpen = function() return pc.open end, open = function() pc.open = true end, broadcast = function(msg, proto)
    assert(pc.open, "failed: modem not open")
    SENT[#SENT + 1] = {id = id, msg = msg}
    for _, other in ipairs(HEARS[id]) do
      if PCS[other] and PCS[other].open and not PCS[other].off then table.insert(PCS[other].queue, {"rednet_message", id, copy(msg), proto}) end
    end
  end}
  env.fs = {exists = function(p) return pc.files[p] ~= nil end, isDir = function(p) return pc.files[p] == true end, makeDir = function(p) pc.files[p] = true end,
    delete = function(p) pc.files[p] = nil end, list = function(p) local r = {} for f in pairs(pc.files) do if f:find(p .. "/", 1, true) == 1 then r[#r + 1] = f end end return r end,
    open = function(p, m) assert(m == "w") return {write = function(s) pc.files[p] = s end, close = function() end} end}
  env.term = {clear = function() pc.screen = {} end, setCursorPos = function() end, getSize = function() return 51, 19 end}
  env.print = function(s) pc.screen[#pc.screen + 1] = tostring(s or "") end
  env.write = env.print
  env.read = function() return pc.typed end
  -- a fake decoder: every sample says where in the video it is (byte = second)
  env.require = function(name)
    assert(name == "cc.audio.dfpwm")
    return {make_decoder = function() return function(s) local out, sec = {}, s:byte(1) for i = 1, #s * 8 do out[i] = sec * 48000 + i - 1 end return out end end}
  end
  pc.env = env
  PCS[id] = pc
  return pc
end
local function boot(pc, path, ...)
  local args, n = {...}, select("#", ...)
  pc.co = coroutine.create(function() local f = assert(pc.env.loadfile(path)) pc.result = {f(unpack(args, 1, n))} end)
  assert(coroutine.resume(pc.co))
end
local function run(ms)
  local stop = VT + ms
  while VT < stop do
    VT = VT + 25
    for id = 1, 4 do
      local pc = PCS[id]
      if pc then
        for n, at in pairs(copy(pc.timers)) do if at <= VT then pc.timers[n] = nil pc.queue[#pc.queue + 1] = {"timer", n} end end
        local events = pc.queue
        pc.queue = {}
        for _, e in ipairs(events) do
          if pc.co and coroutine.status(pc.co) ~= "dead" then
            local ok, why = coroutine.resume(pc.co, unpack(e, 1, 4))
            assert(ok, "failed: computer " .. id .. ": " .. tostring(why))
          end
        end
      end
    end
  end
end
local function shows(pc, s) assert(table.concat(pc.screen, "\n"):find(s, 1, true), "failed: computer " .. pc.id .. " does not show " .. s .. "\n" .. table.concat(pc.screen, "\n")) end
local function t(key, args) return (assert(texts[key], "failed: no text " .. key):gsub("{(%w+)}", function(n) return tostring(args[n]) end)) end

local kitchen = computer(2, {["nexus.speaker"] = {name = "Kitchen"}}, 2)
local farm = computer(3, {["nexus.speaker"] = {name = "Farm"}}, 1)
local main = computer(1, {}, 1)
local other = computer(4, {}, 1)
boot(kitchen, "/nexus/speaker.lua", "/nexus", t)
boot(farm, "/nexus/speaker.lua", "/nexus", t)
shows(kitchen, "Kitchen")

-- ===== finding and choosing =====
local function module(pc) return assert(pc.env.loadfile("/nexus/speakers.lua"))(nil, t) end
local function ask(pc, f) -- runs f on the computer, which may wait for events
  local out
  pc.co = coroutine.create(function() out = f() end)
  assert(coroutine.resume(pc.co))
  run(1500)
  assert(coroutine.status(pc.co) == "dead", "failed: still waiting")
  return out
end
local M, N = module(main), module(other)
local html = ask(main, M.page)
assert(html:find("browser:speaker:on:2", 1, true) and html:find("Kitchen", 1, true), "failed: near speaker not listed\n" .. html)
assert(html:find("browser:speaker:on:3", 1, true) and html:find("Farm", 1, true), "failed: far speaker not found through the near one\n" .. html)
assert(not html:find("pc4", 1, true) and not html:find("speaker:on:4", 1, true), "failed: an ordinary computer is listed")
M.tap("on", 2) M.tap("on", 3)
html = ask(main, M.page)
assert(html:find("browser:speaker:off:2", 1, true) and html:find("browser:speaker:off:3", 1, true), "failed: not ticked\n" .. html)
assert(kitchen.config["nexus.speaker"].owner == 1 and farm.config["nexus.speaker"].owner == 1, "failed: owner not saved")
shows(farm, "pc1")
-- one owner at a time: 4 sees it in use and cannot take it (it hears 2 through 1? no: put them in range)
HEARS[4], HEARS[2] = {1, 2}, {1, 3, 4}
html = ask(other, N.page)
assert(html:find("Kitchen", 1, true) and html:find("pc1", 1, true) and not html:find("speaker:on:2", 1, true), "failed: in use, still offered\n" .. html)
N.tap("on", 2)
run(200)
assert(kitchen.config["nexus.speaker"].owner == 1, "failed: taken from its owner")

-- ===== playing =====
local asked, answers = 0, {}
local LENGTH = 20
local opened
local relay = {request = function(path)
  if path:find("^/open") then opened = path end
  local body = "ok"
  if path:find("^/open") then body = "abc " .. LENGTH .. " 2\nSong"
  elseif path:find("^/c/") then
    local k = tonumber(path:match("(%d+)$"))
    local sound = string.char(k * 2):rep(6000) .. string.char(k * 2 + 1):rep(6000)
    body = "2 1 2 12000 " .. 48 + 2 * 45 .. "\n" .. sound .. ("\0"):rep(48) .. (" "):rep(90)
    if k * 2 >= LENGTH then body = nil end
  end
  asked = asked + 1
  answers[asked] = {path, body and 200 or 410, body or ""}
  main.env.os.queueEvent("answer", asked)
end, read = function(e) if e[1] == "answer" then return unpack(answers[e[2]]) end end}
main.env.colors = {white = 1, black = 32768}
main.env.keys = {s = "s", space = "space", left = "left", right = "right", up = "up", down = "down", backspace = "backspace"}
local screen = {setCursorPos = function() end, setCursorBlink = function() end, blit = function() end, setPaletteColour = function() end}
local tv = assert(main.env.loadfile("/nexus/tv.lua"))()
local function play()
  main.co = coroutine.create(function() tv.play({relay = relay, id = "x", views = function() return {{t = screen, w = 15, h = 5}} end, detect = function() end, decode = function(s) return s end}) end)
  assert(coroutine.resume(main.co))
end
-- where in the video a speaker is now, in ms
local function heard(s)
  for i = #s.log, 1, -1 do
    local l = s.log[i]
    if l.at <= VT then return VT < math.min(l.at + l.n / 48, s.fin) and l.media / 48 + VT - l.at or nil end
  end
end
local function together(what)
  local here = assert(heard(main.spk[1]), "failed: " .. what .. ": the main computer is silent")
  for name, s in pairs{kitchen1 = kitchen.spk[1], kitchen2 = kitchen.spk[2], farm = farm.spk[1]} do
    local there = assert(heard(s), "failed: " .. what .. ": " .. name .. " is silent")
    assert(math.abs(there - here) <= 25, -- the timers of this world are up to 25 ms apart
      "failed: " .. what .. ": " .. name .. " is " .. floor(there - here) .. " ms off")
  end
end
local function quiet(what)
  for name, s in pairs{kitchen1 = kitchen.spk[1], kitchen2 = kitchen.spk[2], farm = farm.spk[1]} do assert(not heard(s), "failed: " .. what .. ": " .. name .. " still plays") end
end
play()
assert(not opened:find("&e=", 1, true), "failed: a mode nobody chose: " .. opened)
run(1000) together("start")
run(4000) together("after 5 s")
assert(#other.spk[1].log == 0, "failed: an ordinary computer played")
main.queue[#main.queue + 1] = {"key", "up", false}
run(1600) together("volume")
assert(farm.spk[1].log[#farm.spk[1].log].volume == 1.25, "failed: volume did not follow")
main.queue[#main.queue + 1] = {"key", "space", false}
run(200) quiet("pause")
run(3000) quiet("still paused")
main.queue[#main.queue + 1] = {"key", "space", false}
run(1000) together("resumed")
main.queue[#main.queue + 1] = {"key", "right", false}
run(1500) together("jumped")
main.queue[#main.queue + 1] = {"key", "s", false}
run(100) quiet("starting again")
run(1000) together("synchronized")
-- only the owner is obeyed
local spoof = module(other)
local fake = {v = 1, from = 4, n = "4:x:1", ttl = 8, t = "stop", s = 9e15}
other.env.rednet.open("back") other.env.rednet.broadcast(fake, spoof.PROTO)
run(200) together("a stranger's stop")
-- garbage does not bring a speaker down
for _, bad in ipairs{"x", {}, {v = 1}, {v = 1, from = 1, n = 5, ttl = 8, t = "a"}, {v = 1, from = 1, n = "a", ttl = 8, t = "a", s = 9e15, k = "x", at = {}, d = 5, to = 3},
  {v = 1, from = 1, n = "b", ttl = 8, t = "a", to = {2}, s = 0 / 0, k = 0 / 0, at = 0 / 0, vol = 1, d = "x"}, {v = 1, from = 1, n = "c", ttl = 1e9, t = "who"}} do
  other.env.rednet.broadcast(bad, spoof.PROTO)
end
run(300) together("garbage")
main.queue[#main.queue + 1] = {"key", "backspace", false}
run(300) quiet("closed")
assert(coroutine.status(main.co) == "dead", "failed: the player did not close")

-- unticked: it passes the sound on, but does not play
M.tap("off", 2)
run(200)
assert(kitchen.config["nexus.speaker"].owner == nil, "failed: not freed")
local before = #kitchen.spk[1].log
M.tap("original")
play()
assert(opened:find("&e=off$"), "failed: mode not asked for: " .. opened)
run(1500)
assert(#kitchen.spk[1].log == before, "failed: an unticked speaker played")
assert(math.abs(assert(heard(farm.spk[1]), "failed: farm silent behind an unticked speaker") - heard(main.spk[1])) <= 60, "failed: farm off")
-- each message goes once through each computer
local times = {}
for _, s in ipairs(SENT) do
  if type(s.msg) == "table" and type(s.msg.n) == "string" then
    local key = s.id .. "|" .. s.msg.n
    times[key] = (times[key] or 0) + 1
    assert(times[key] == 1, "failed: message repeated: " .. key)
  end
end
main.queue[#main.queue + 1] = {"key", "backspace", false}
run(300)

-- ===== on the speaker itself =====
farm.queue[#farm.queue + 1] = {"char", "2"} -- free it
run(100)
assert(farm.config["nexus.speaker"].owner == nil, "failed: key 2 did not free the speaker")
farm.typed = "Barn"
farm.queue[#farm.queue + 1] = {"char", "1"}
run(100)
assert(farm.config["nexus.speaker"].name == "Barn", "failed: key 1 did not rename")
shows(farm, "Barn")
farm.queue[#farm.queue + 1] = {"char", "3"}
run(100)
assert(farm.config["nexus.speaker"] == nil and coroutine.status(farm.co) == "dead", "failed: key 3 did not end the role")
kitchen.queue[#kitchen.queue + 1] = {"char", "4"}
run(100)
assert(kitchen.config["nexus.speaker"].name == "Kitchen" and coroutine.status(kitchen.co) == "dead", "failed: key 4 leaves and keeps the role")

-- the role starts with the computer, and leaves nothing behind
local K = module(farm)
K.setRole("Attic")
assert(farm.files["/startup/nexus-speaker.lua"]:find('"speaker"', 1, true), "failed: does not start with the computer")
K.setRole(nil)
assert(farm.files["/startup/nexus-speaker.lua"] == nil and farm.files["/startup"] == nil, "failed: startup left behind")
farm.files["/startup"] = true farm.files["/startup/mine.lua"] = "x"
K.setRole("Attic") K.setRole(nil)
assert(farm.files["/startup"] and farm.files["/startup/mine.lua"] == "x", "failed: touched the player's startup")
K.setRole("  <b>" .. ("x"):rep(60) .. "\n")
assert(#farm.config["nexus.speaker"].name <= 20 and not farm.config["nexus.speaker"].name:find("%c"), "failed: name not cleaned")
assert(not ask(farm, K.page):find("<b>xx", 1, true), "failed: name not escaped")
-- first run without a role asks for the name
farm.config["nexus.speaker"], farm.typed = nil, "Tower"
boot(farm, "/nexus/speaker.lua", "/nexus", t)
assert(farm.config["nexus.speaker"].name == "Tower", "failed: did not ask for the name")
print("SPEAKERS OK")
