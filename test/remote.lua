-- the central opening the terminal of a device and naming it, with a stranger who hears and sends everything
_ENV = _ENV or _G
local unpack = table.unpack or unpack
if not bit32 then
  local b = require("bit")
  bit32 = {}
  for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "ror"} do bit32[k == "ror" and "rrotate" or k] = function(...) return b[k](...) % 4294967296 end end
end
local VT, PCS, AIR = 1000000000, {}, {}
local texts = dofile("src/nexus/lang/en.lua")
local function t(key, args) return (assert(texts[key], "failed: no text " .. key):gsub("{(%w+)}", function(n) return tostring(args[n]) end)) end
local function eq(a, b, what) assert(a == b, "failed: " .. what .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end
-- a terminal with lines, as the window of CraftOS
local function terminal(w, h)
  local T, x, y, blink, fg, pal = {}, 1, 1, false, 1, {}
  local rows = {}
  local function row(n) return rows[n] or {(" "):rep(w), ("0"):rep(w), ("f"):rep(w)} end
  function T.getSize() return w, h end
  function T.setCursorPos(a, b) x, y = a, b end
  function T.getCursorPos() return x, y end
  function T.setCursorBlink(v) blink = v end
  function T.getCursorBlink() return blink end
  function T.setTextColor(c) fg = c end
  function T.getTextColor() return fg end
  function T.setBackgroundColor() end
  function T.setPaletteColour(c, r, g, b) pal[c] = g and {r, g, b} or {math.floor(r / 65536) / 255, math.floor(r / 256) % 256 / 255, r % 256 / 255} end
  function T.getPaletteColour(c) return unpack(pal[c] or {0, 0, 0}) end
  function T.nativePaletteColour() return 0, 0, 0 end
  function T.clear() rows = {} end
  function T.blit(s, f, b)
    assert(#s == #f and #s == #b, "failed: blit with uneven sizes")
    if y < 1 or y > h then return end
    local r, new = row(y), {}
    for i, v in ipairs{s, f, b} do new[i] = (r[i]:sub(1, x - 1) .. v .. r[i]:sub(x + #v)):sub(1, w) end
    rows[y], x = new, x + #s
  end
  function T.write(s) T.blit(s, ("0"):rep(#s), ("f"):rep(#s)) end
  function T.getLine(n) return unpack(row(n)) end
  function T.text() local r = {} for i = 1, h do r[i] = (row(i)[1]:gsub(" +$", "")) end return table.concat(r, "\n") end
  return T
end
local function computer(id, config, w, h)
  local pc = {id = id, config = config, queue = {}, timers = {}, screen = terminal(w or 51, h or 19), printed = {}, cos = {}}
  PCS[id] = pc
  local env = setmetatable({}, {__index = _G})
  pc.env, env._ENV, env._G, env.NEXUS_DIR = env, env, env, "/nexus"
  env.loadfile = function(path) return loadfile((path:gsub("^/nexus", "src/nexus")), "t", env) end
  env.fs = {exists = function() return true end}
  env.settings = {get = function(k, d) local v = pc.config[k] if v == nil then return d end return copy(v) end,
    set = function(k, v) pc.config[k] = copy(v) end, unset = function(k) pc.config[k] = nil end, save = function() return true end}
  local now = pc.screen
  env.term = setmetatable({redirect = function(new) local old = now now = new return old end, current = function() return now end,
    nativePaletteColour = pc.screen.nativePaletteColour}, {__index = function(_, k) return now[k] end})
  env.window = {create = function(_, _, _, a, b) return terminal(a, b) end}
  env.colors, env.keys = {white = 1, black = 32768}, {f10 = 299, enter = 257}
  local timer = 0
  env.os = {getComputerID = function() return id end, epoch = function() return VT end, clock = function() return VT / 1000 end,
    startTimer = function(s) timer = timer + 1 pc.timers[timer] = VT + s * 1000 return timer end,
    queueEvent = function(...) pc.queue[#pc.queue + 1] = {...} end, setComputerLabel = function(s) pc.label = s end}
  env.os.pullEventRaw = function(want) while true do local e = {coroutine.yield(want)} if not want or e[1] == want then return unpack(e, 1, 6) end end end
  env.os.pullEvent = function(want) local e repeat e = {env.os.pullEventRaw()} if e[1] == "terminate" then error("Terminated", 0) end until not want or e[1] == want return unpack(e, 1, 6) end
  -- the shell of the device: shows what is typed; enter runs it
  env.os.run = function(given, path)
    eq(path, "/rom/programs/shell.lua", "what runs") eq(given.shell, "SHELL", "the shell above it")
    env.term.write("CraftOS> ")
    local line = ""
    while true do
      local ok, e, a = pcall(env.os.pullEvent)
      pc.seen = (pc.seen or 0) + 1
      if not ok then env.term.write("^T")
      elseif e == "char" or e == "paste" then line = line .. a env.term.write(a)
      elseif e == "key" and a == 257 then if line == "exit" then return end env.term.setCursorPos(1, 2) env.term.write("ran " .. line) line = "" end
    end
  end
  env.print = function(s) pc.printed[#pc.printed + 1] = tostring(s) end
  env.write = env.print
  env.read = function() return table.remove(pc.typed or {}, 1) or "" end
  env.peripheral = {getNames = function() return {"back"} end, hasType = function(_, k) return k == "modem" end}
  env.rednet = {isOpen = function() return true end, open = function() end, send = function(to, m, proto)
    AIR[#AIR + 1] = {from = id, to = to, m = copy(m), proto = proto}
    if PCS[to] and not PCS[to].off then table.insert(PCS[to].queue, {"rednet_message", id, copy(m), proto}) end
    return true
  end}
  return pc
end
local function start(pc, f)
  local co = coroutine.create(f)
  pc.cos[#pc.cos + 1] = co
  assert(coroutine.resume(co))
  return co
end
local function run(seconds)
  local stop = VT + seconds * 1000
  while VT < stop do
    VT = VT + 50
    for id = 1, 9 do
      local pc = PCS[id]
      if pc then
        local rung = {}
        for n, at in pairs(pc.timers) do if at <= VT then rung[#rung + 1] = n end end
        table.sort(rung)
        for _, n in ipairs(rung) do pc.timers[n] = nil pc.queue[#pc.queue + 1] = {"timer", n} end
        local events = pc.queue
        pc.queue = {}
        if not pc.off then for _, e in ipairs(events) do for _, co in ipairs(pc.cos) do
          if coroutine.status(co) ~= "dead" then
            local ok, why = coroutine.resume(co, unpack(e, 1, 6))
            assert(ok, "failed: computer " .. id .. ": " .. tostring(why))
          end
        end end end
      end
    end
  end
end
local function module(pc) return assert(pc.env.loadfile("/nexus/remote.lua"))(nil, t) end
local function call(pc, f, seconds)
  local out
  local co = start(pc, function() out = {f()} end)
  run(seconds or 4)
  assert(coroutine.status(co) == "dead", "failed: still waiting")
  return unpack(out, 1, 3)
end
local function press(pc, s) for c in s:gmatch(".") do pc.queue[#pc.queue + 1] = {"char", c} end pc.queue[#pc.queue + 1] = {"key", 257, false} end

-- ===== the code =====
local central = computer(1, {["nexus.fleet"] = {central = 1}, ["nexus.fleet_pcs"] = {{id = 1, name = "Base"}, {id = 7, name = "Mine"}, {id = 8, name = "Farm"}, {id = 9, name = "farm"}}})
local mine, stranger = computer(7, {["nexus.fleet"] = {central = 1}}, 26, 20), computer(3, {["nexus.fleet"] = {central = 3}, ["nexus.fleet_code"] = "aaaa-bbbb-cccc"})
local C, D, X = module(central), module(mine), module(stranger)
eq(select(2, C.open(7, "Mine")), texts["remote.restart"], "no code yet")
start(central, function() C.serve("SHELL") end)
local code = central.config["nexus.fleet_code"]
assert(code and code:find("^%w%w%w%w%-%w%w%w%w%-%w%w%w%w$"), "failed: code: " .. tostring(code))
eq(C.code(true), code, "the code stays")
eq(select(2, call(mine, function() return D.pair(1, "zzzz-zzzz-zzzz") end)), texts["remote.wrong_code"], "wrong code")
local key = call(mine, function() return D.pair(1, " " .. code:upper():gsub("-", " ")) end)
eq(key, D.key(code, 7), "right code, typed with spaces and capitals")
assert(key ~= D.key(code, 8), "failed: a device could open another")
eq(select(2, call(mine, function() return D.pair(5, code) end)), texts["remote.no_check"], "nobody there")

-- ===== without the code there, nothing opens =====
local co = start(mine, function() D.serve("SHELL") end)
eq(coroutine.status(co), "dead", "serves without a key")
eq(select(2, call(central, function() return C.open(7, "Mine") end)), texts["remote.no_answer"], "device without a key")
mine.config["nexus.fleet"] = {central = 1, key = key}
co = start(mine, function() mine.ended = D.serve("SHELL") end)

-- ===== the terminal =====
local id, name = C.find("mine") eq(id, 7, "by name") eq(name, "Mine", "name") eq(C.find("7"), 7, "by number")
eq(select(2, C.find("FARM")), t("remote.same_name", {name = "FARM"}), "two with the same name")
eq(select(2, C.find("x")), t("remote.unknown", {name = "x"}), "unknown") eq(C.find("1"), nil, "itself")
central.typed = {"8"} eq(C.find(), 8, "asks")
local result
local function open() local from = #AIR local c = start(central, function() result = {C.open(7, "Mine")} end) run(1) return c, from end
local c1, from = open()
local function sees(s) assert(central.screen.text():find(s, 1, true), "failed: not on the screen: " .. s .. "\n" .. central.screen.text()) end
sees("CraftOS>") sees("Mine pc7") sees("[x]")
press(central, "secret words") run(1)
sees("ran secret words")
eq(mine.screen.text():find("%S"), nil, "drew on the screen of the device")
mine.queue[#mine.queue + 1] = {"char", "Q"} run(1)
assert(not central.screen.text():find("Q", 1, true), "failed: keys of the device reach the remote program")
central.queue[#central.queue + 1] = {"terminate"} run(1) sees("^T")
eq(coroutine.status(c1), "suspended", "Ctrl+T is for the device")
-- what the stranger hears says nothing, and saying it again does nothing
local heard = {}
for i = from + 1, #AIR do
  local a = AIR[i]
  heard[#heard + 1] = a
  assert(not tostring(a.m.c):find("secret", 1, true) and not tostring(a.m.c):find("CraftOS", 1, true), "failed: readable in the air")
end
local seen = mine.seen
local function forge(from_, to, m) table.insert(PCS[to].queue, {"rednet_message", from_, copy(m), C.PROTO}) end
for _, a in ipairs(heard) do if a.m.t == "d" then forge(a.from, a.to, a.m) end end
for _, bad in ipairs{"x", {}, {v = 1}, {v = 1, t = "d"}, {v = 1, t = "d", n = 1e9, c = "x", mac = "x"}, {v = 1, t = "d", n = 0 / 0, c = {}, mac = {}}, {v = 1, t = "open", a = 5}, {v = 1, t = "check", a = ("a"):rep(64)}, {v = 1, t = "hi", b = 1}} do
  forge(1, 7, bad) forge(7, 1, bad) forge(3, 1, bad) forge(3, 7, bad)
end
run(1)
local tampered = copy(heard[#heard].m) tampered.n = 1e6 forge(1, 7, tampered) run(1)
sees("ran secret words")
local text = central.screen.text()
press(central, "more") run(1) sees("ran more")
-- a new "open" by a stranger does not end the conversation
forge(1, 7, {v = 1, t = "open", a = ("0"):rep(64)}) run(1)
press(central, "still") run(1) sees("ran still")
press(central, "exit") run(1)
eq(coroutine.status(c1), "dead", "exit there comes back here") eq(result[1], true, "without a complaint")
-- the whole old conversation again, now that none is open
for _, a in ipairs(heard) do if a.to == 7 then forge(1, 7, a.m) end end
seen = mine.seen run(2) eq(mine.seen, seen, "an old conversation was repeated")
-- the stranger, with its own code and with the number of the central
eq(select(2, call(stranger, function() return X.open(7, "") end)), texts["remote.no_answer"], "a stranger got in")
stranger.env.os.getComputerID = function() return 1 end
eq(select(2, call(stranger, function() return X.open(7, "") end)), texts["remote.no_answer"], "a forged number got in")

-- F10, the [x] and a device that goes away
c1 = open() central.queue[#central.queue + 1] = {"key", 299, false} run(1)
eq(coroutine.status(c1), "dead", "F10")
c1 = open() central.queue[#central.queue + 1] = {"mouse_click", 1, 49, 19} run(1)
eq(coroutine.status(c1), "dead", "[x]")
c1 = open() run(60) eq(coroutine.status(c1), "suspended", "an idle terminal closes")
mine.off = true run(40)
eq(coroutine.status(c1), "dead", "a device that went away") eq(result[2], texts["remote.lost"], "why")
mine.off = nil mine.queue = {} run(30)

-- ===== names =====
eq(call(central, function() return C.rename(7, " Iron \n mine ") end), true, "renamed") eq(mine.label, "Iron   mine", "label")
eq(call(central, function() return C.rename(1, "HQ") end), true, "itself") eq(central.label, "HQ", "own label")
eq(select(2, call(central, function() return C.rename(8, "x") end)), texts["remote.no_answer"], "nobody there")
-- after an update the new version takes over, but not under a terminal in use
c1 = open() mine.queue[#mine.queue + 1] = {"nexus_updated"} run(1)
eq(coroutine.status(co), "suspended", "cut a terminal in use")
press(central, "exit") run(1)
eq(coroutine.status(co), "dead", "keeps the old version") eq(mine.ended, "reload", "asks for the new one")
print("REMOTE OK")
