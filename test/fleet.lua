-- one computer updating the others: a small world where every device runs the service beside its own programs
_ENV = _ENV or _G
local unpack = table.unpack or unpack
local VT = 1000000000 -- ms
local PCS, busy, most = {}, 0, 0
local texts = dofile("src/nexus/lang/en.lua")
local function t(key, args) return (assert(texts[key], "failed: no text " .. key):gsub("{(%w+)}", function(n) return tostring(args[n]) end)) end
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end
local INSTALL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua"
local function computer(id, extra)
  local pc = {id = id, config = {}, files = {}, screen = {}, ran = {}, updates = 0, reboots = 0}
  PCS[id] = pc
  local env = setmetatable({}, {__index = _G})
  pc.env, env._ENV, env._G, env.NEXUS_DIR = env, env, env, "/nexus"
  for k, v in pairs(extra or {}) do env[k] = v end
  env.loadfile = function(path) return loadfile((path:gsub("^/nexus", "src/nexus")), "t", env) end
  env.settings = {get = function(k, d) local v = pc.config[k] if v == nil then return d end return copy(v) end,
    set = function(k, v) pc.config[k] = copy(v) end, unset = function(k) pc.config[k] = nil end, save = function() return true end}
  local timer = 0
  env.os = {getComputerID = function() return id end, getComputerLabel = function() return "Name" .. id end, epoch = function() return VT end,
    startTimer = function(s) timer = timer + 1 pc.timers[timer] = VT + s * 1000 return timer end,
    queueEvent = function(...) pc.queue[#pc.queue + 1] = {...} end, reboot = function() pc.reboots = pc.reboots + 1 end, shutdown = function() pc.down = true end}
  env.os.pullEventRaw = function(want) while true do local e = {coroutine.yield()} if not want or e[1] == want then return unpack(e, 1, 5) end end end
  env.os.pullEvent = function(want) while true do local e = {env.os.pullEventRaw()} if e[1] == "terminate" then error("Terminated", 0) end if not want or e[1] == want then return unpack(e, 1, 5) end end end
  env.sleep = function(s) local n = env.os.startTimer(s) repeat local _, x = env.os.pullEvent("timer") until x == n end
  env.parallel = {waitForAny = function(...)
    local cos = {}
    for i, f in ipairs{...} do cos[i] = coroutine.create(f) end
    local e = {}
    while true do
      for _, co in ipairs(cos) do
        local ok, why = coroutine.resume(co, unpack(e, 1, 5))
        assert(ok, "failed: device " .. id .. ": " .. tostring(why))
        if coroutine.status(co) == "dead" then return end
      end
      e = {coroutine.yield()}
    end
  end}
  env.peripheral = {getNames = function() return pc.nomodem and {} or {"back"} end, hasType = function(_, k) return k == "modem" end}
  local function deliver(to, m, proto) local o = PCS[to] if o and o.co and o.open then table.insert(o.queue, {"rednet_message", id, copy(m), proto}) end end
  env.rednet = {isOpen = function() return pc.open end, open = function() pc.open = true end,
    send = function(to, m, proto) assert(to ~= id) deliver(to, m, proto) return true end, broadcast = function(m, proto) for to in pairs(PCS) do if to ~= id then deliver(to, m, proto) end end end}
  env.fs = {exists = function(p) return pc.files[p] ~= nil end, isDir = function(p) return pc.files[p] == true end, makeDir = function(p) pc.files[p] = true end,
    delete = function(p) pc.files[p] = nil end,
    list = function(p) local r = {} for f in pairs(pc.files) do if f:find(p .. "/", 1, true) == 1 then r[#r + 1] = f:sub(#p + 2) end end return r end,
    open = function(p, m)
      if m:sub(1, 1) == "r" then return pc.files[p] and {readAll = function() return pc.files[p] end, close = function() end} end
      return {write = function(s) pc.files[p] = s end, close = function() end}
    end}
  env.print = function(s) pc.screen[#pc.screen + 1] = tostring(s) end
  env.term = {clear = function() pc.screen = {"CLEARED"} end}
  env.read = function() return pc.typed end
  -- the installer takes 10 s, writes on the screen and notes the time
  env.http = {get = function(url)
    assert(url == INSTALL, "failed: asked for " .. tostring(url))
    busy = busy + 1
    most = math.max(most, busy)
    pcall(env.sleep, 10)
    busy = busy - 1
    if pc.offline then return nil, "no network" end
    return {readAll = function() return 'print("LOUD") term.clear() term.setCursorPos(1, 1) settings.set("nexus.updated", os.epoch("utc")) UPDATED()' end, close = function() end}
  end}
  env.UPDATED = function() pc.updates = pc.updates + 1 end
  -- programs: the shell and the player's own never end; the launcher of the service is the real one
  env.shell = {run = function(path, ...)
    pc.ran[#pc.ran + 1] = table.concat({path, ...}, " ")
    if path == "/nexus.lua" then return env.loadfile("/nexus/fleet.lua")(nil, t).run(... == "fleet" and select(2, ...) == "first") end
    if path == "shell" or pc.files[path] == "forever" then while true do env.os.pullEventRaw("never") end end
    if type(pc.files[path]) == "string" and pc.files[path]:find("nexus.lua", 1, true) then
      local f = assert(load(pc.files[path], path, "t", env)) f()
    end
  end}
  return pc
end
local function start(pc, f)
  pc.queue, pc.timers, pc.open, pc.ran = {}, {}, false, {}
  pc.env.__nexus_fleet, pc.env.__nexus_updated = nil, nil
  pc.co = coroutine.create(f)
  assert(coroutine.resume(pc.co))
end
-- as rom/startup.lua: the player's file, then the folder
local function boot(pc)
  start(pc, function()
    if pc.files["/startup.lua"] then pc.env.shell.run("/startup.lua") end
    for _, name in ipairs(pc.env.fs.list("/startup")) do pc.env.shell.run("/startup/" .. name) end
    pc.env.shell.run("shell")
  end)
end
local function off(pc) pc.co = nil end
local function run(seconds)
  local stop = VT + seconds * 1000
  while VT < stop do
    VT = VT + 250
    for id = 1, 9 do
      local pc = PCS[id]
      if pc and pc.co then
        local rung = {}
        for n, at in pairs(pc.timers) do if at <= VT then rung[#rung + 1] = n end end
        table.sort(rung)
        for _, n in ipairs(rung) do pc.timers[n] = nil pc.queue[#pc.queue + 1] = {"timer", n} end
        local events = pc.queue
        pc.queue = {}
        for _, e in ipairs(events) do
          if pc.co and coroutine.status(pc.co) ~= "dead" then
            local ok, why = coroutine.resume(pc.co, unpack(e, 1, 5))
            assert(ok, "failed: device " .. id .. ": " .. tostring(why))
          end
        end
      end
    end
  end
end
local function module(pc) return assert(pc.env.loadfile("/nexus/fleet.lua"))(nil, t) end
local function join(pc, id)
  local ok, why
  start(pc, function() ok, why = module(pc).join(id) end)
  run(3)
  assert(coroutine.status(pc.co) == "dead", "failed: still joining")
  return ok, why
end
local function eq(a, b, what) assert(a == b, "failed: " .. what .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local function page() return (module(PCS[1]).page():gsub("<[^>]*>", "|")) end
local function shows(s) assert(page():find(s, 1, true), "failed: page without " .. s .. "\n" .. page()) end

-- ===== the central and who joins it =====
local central = computer(1)
assert(module(central).page():find("browser:fleet:central:", 1, true), "failed: the role is not offered")
eq(module(central).tap("central"), true, "a new central restarts")
local OWN = "shell.run(\"/nexus.lua\", \"fleet\")\n"
eq(central.files["/startup/nexus-fleet.lua"], OWN, "starts with the computer")
shows("Restart this computer")
local base = computer(2) -- the player's own startup never ends
base.files["/startup.lua"] = "forever"
local lonely, why = join(base)
eq(lonely, nil, "joined nobody") eq(why, texts["fleet.not_found"], "why")
eq(base.files["/startup.lua"], "forever", "touched without joining")
boot(central)
eq(central.ran[#central.ran], "shell", "the shell opens beside the service")
local turtle, phone, plain = computer(3, {turtle = {}}), computer(4, {pocket = {}}), computer(5)
for id = 6, 9 do computer(id) end
for _, id in ipairs{2, 3, 4, 6, 7, 8, 9} do eq(join(PCS[id]), true, "join " .. id) end
local LINE = 'if fs.exists("/nexus.lua") then shell.run("/nexus.lua", "fleet", "first") end -- nexus-fleet\n'
eq(base.files["/startup.lua"], LINE .. "forever", "the player's startup keeps its content")
eq(join(PCS[9]), true, "join twice") eq(PCS[9].files["/startup/nexus-fleet.lua"], OWN, "one hook only")
eq(join(PCS[9], 77), nil, "a central that does not exist")
-- NexusNet's startup opens the folder by itself: not touched
PCS[8].files["/startup.lua"] = "-- NEXUSNET-AUTO\nx"
join(PCS[8]) eq(PCS[8].files["/startup.lua"], "-- NEXUSNET-AUTO\nx", "NexusNet's startup") PCS[8].files["/startup.lua"] = nil
base.files["/startup.lua"] = LINE .. "forever"
base.env.fs.exists = function(p) return p == "/nexus.lua" or base.files[p] ~= nil end
-- startup with the player's program: the line runs it beside the service
local plainrun = base.env.shell.run
base.env.shell.run = function(path, ...)
  if path == "/startup.lua" and not base.env.__nexus_fleet then base.files["/startup.lua"] = LINE return plainrun(path, ...) end
  if path == "/startup.lua" then base.files["/startup.lua"] = "forever" end
  return plainrun(path, ...)
end
for _, id in ipairs{2, 4, 6, 7, 8, 9} do boot(PCS[id]) end
boot(plain)
off(turtle)
eq(table.concat(base.ran, ","), "/startup.lua,/nexus.lua fleet first,/startup.lua", "the player's program runs inside")
run(2)

-- ===== the order =====
for _, s in ipairs{"Name2", "pc4 pocket", "Name9", "not updated yet"} do shows(s) end
assert(not page():find("pc5", 1, true), "failed: a device that did not join is listed")
phone.offline = true
module(central).tap("order")
run(8)
shows("updating...")
run(120)
for _, id in ipairs{1, 2, 6, 7, 8, 9} do eq(PCS[id].updates, 1, "updates of " .. id) end
assert(most <= 3, "failed: " .. most .. " at once") eq(busy, 0, "all finished")
eq(turtle.updates + phone.updates + plain.updates, 0, "off, without network or not joined")
shows("failed: " .. t("launcher.no_installer", {err = "no network"}))
shows("updated 1 min ago")
for id = 1, 9 do
  eq(PCS[id].reboots, 0, "restarted " .. id)
  assert(not table.concat(PCS[id].screen, "\n"):find("LOUD") and PCS[id].screen[1] ~= "CLEARED", "failed: the installer drew over the program of " .. id)
end
assert(base.env.__nexus_updated and not phone.env.__nexus_updated, "failed: the open Nexus is not told")
-- off at the time: as soon as it is back. A failure waits for a new order or for the device to start again
boot(turtle)
run(20)
eq(turtle.updates, 1, "the turtle came back")
shows("Name3 |") shows("pc3 turtle")
phone.offline = false
run(700)
eq(phone.updates, 0, "a failure does not insist")
off(phone) boot(phone) run(20)
eq(phone.updates, 1, "started again")
for _, id in ipairs{1, 2, 3, 6} do eq(PCS[id].updates, 1, "nobody updates twice: " .. id) end

eq(central.config["nexus.fleet_pcs"][1] ~= nil, true, "the list is saved")
-- ===== a device that goes silent, a stranger, garbage =====
PCS[6].env.http.get = function() while true do coroutine.yield() end end
module(central).tap("order")
run(260)
shows("failed: " .. texts["fleet.silent"])
for _, id in ipairs{1, 2, 3, 4, 7, 8, 9} do eq(PCS[id].updates, 2, "second order: " .. id) end
start(plain, function() plain.env.rednet.open() while true do coroutine.yield() end end)
local function say(m) plain.env.rednet.broadcast(m, "nexus-fleet") end
say({v = 1, t = "update", order = VT + 5000})
for _, bad in ipairs{"x", {}, {t = "me"}, {v = 1, t = "me", name = 5, at = 1, kind = "x"}, {v = 1, t = "me", name = "a", at = 0 / 0, kind = "x"},
  {v = 1, t = "me", name = "<b>evil", at = 0, kind = "<i>", s = "failed", why = {}}, {v = 1, t = "update", order = {}}, {v = 1, t = "find"}} do say(bad) end
run(30)
eq(base.updates, 2, "obeyed a stranger")
say({v = 1, t = "me", name = "<b>evil", at = 0, kind = "<i>"})
run(1)
assert(not module(central).page():find("<b>evil", 1, true) and module(central).page():find("&lt;b>evil", 1, true), "failed: a name became HTML")
module(central).tap("forget", 5) run(1)
assert(not page():find("evil", 1, true), "failed: not forgotten")
-- Ctrl+T on the program in front does not end the service
base.queue[#base.queue + 1] = {"terminate"}
run(1)
module(central).tap("order") run(200)
eq(base.updates, 3, "after Ctrl+T")

-- ===== joining with the code: the key is kept, and the central knows it may open this device =====
plain.typed = {"wrong", "right"}
local load_ = plain.env.loadfile
plain.env.read = function() return table.remove(plain.typed, 1) end
plain.env.loadfile = function(path)
  if path ~= "/nexus/remote.lua" then return load_(path) end
  return function() return {pair = function(id, code) assert(id == 1) if code == "right" then return "KEY" end return nil, "Wrong code." end, serve = function() end} end
end
eq(join(plain), true, "join with the code") eq(plain.config["nexus.fleet"].key, "KEY", "key")
assert(table.concat(plain.screen, "\n"):find("Wrong code.", 1, true), "failed: the wrong code was not explained")
boot(plain) run(3)
assert(module(central).page():find("browser:fleet:open:5", 1, true) and not module(central).page():find("browser:fleet:open:2", 1, true), "failed: which devices can be opened")
eq(module(central).tap("open", 5), "open:5", "open") eq(module(central).tap("name", 5), "name:5", "name")
plain.env.os.getComputerLabel = function() return "Renamed" end
run(60) plain.queue[#plain.queue + 1] = {"nexus_named"} run(1) shows("Renamed")

-- ===== leaving =====
base.files["/startup.lua"] = LINE .. "forever\nmore\n"
module(base).leave()
eq(base.files["/startup.lua"], "forever\nmore\n", "the player's startup comes back as it was")
eq(base.files["/startup/nexus-fleet.lua"], nil, "hook") eq(base.config["nexus.fleet"], nil, "setting")
run(400) assert(not base.down, "failed: leaving turned the computer off")
module(central).tap("order") run(200)
eq(base.updates, 3, "updated after leaving")
print("FLEET OK")
