-- new version notice: the real browser, controlled replies and nexus.lua
_ENV = _ENV or _G
dofile("test/sim.lua")
local VURL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/nexus/version.lua"
local VERSION = dofile("src/nexus/version.lua")
assert(type(VERSION) == "number" and VERSION % 1 == 0)
local NEW = VERSION + 4
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FAILED " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end

local asked = {}
local request, get = http.request, http.get
http.request = function(o)
  if o.url == VURL then asked[#asked + 1] = o return true end
  return request(o)
end
http.get = function(o)
  if o.url:find("^https://mal%.test") then
    return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end,
      close = function() end, readAll = function() return '<title>Mal</title><p><a href="browser:update">CLIQUE</a>' end}
  end
  return get(o)
end

local function find(t, s)
  for y = 1, t.h do
    local x = t.rows[y] and t.rows[y][1]:find(s, 1, true)
    if x then return x, y end
  end
end
local function shows(s, m) for _, t in ipairs{MON, PC} do eq(find(t, s) ~= nil, true, m .. " (missing '" .. s .. "')") end end
local function hides(s, m) for _, t in ipairs{MON, PC} do eq(find(t, s), nil, m .. " (should not have '" .. s .. "')") end end

local returned
local script = coroutine.wrap(function()
  local function send(...) for _, e in ipairs{...} do Q[#Q + 1] = e end coroutine.yield(true) end
  local function answer(body)
    send({"http_success", VURL, {readAll = function() return body end, close = function() end}})
  end
  local function typed(s)
    local ev = {}
    for c in s:gmatch(".") do ev[#ev + 1] = {"char", c} end
    ev[#ev + 1] = {"key", "enter"}
    send(unpack(ev))
  end
  local function reload() send({"mouse_click", 1, 6, 1}) end
  local back = {"mouse_click", 1, 2, 1}
  local function blits() return PC.blits + MON.blits end

  coroutine.yield(true)
  eq(#asked, 1, "check when opening home")
  eq(asked[1] and asked[1].timeout, 5, "short timeout")
  shows("YouTube", "the page does not wait for the check")

  local before = blits()
  answer("return " .. VERSION .. "\n")
  eq(blits(), before, "no new version does not repaint")
  hides("Atualizar", "no new version")

  for i, bad in ipairs{"<html>return 99</html>", "return 99 os.exit()", "", "return x", "404: Not Found"} do
    reload()
    eq(#asked, 1 + i, "reload checks again")
    before = blits()
    answer(bad)
    eq(blits(), before, "invalid reply does not repaint: " .. bad)
    hides("Atualizar", "invalid reply")
  end
  reload()
  before = blits()
  send({"http_failure", VURL, "sem rede"})
  eq(blits(), before, "no network stays quiet")

  -- leaves home before the reply
  reload()
  typed("mal.test")
  shows("CLIQUE", "external page")
  before = blits()
  answer("return " .. NEW)
  eq(blits(), before, "outside home does not repaint")

  -- external page does not trigger the update
  local x, y = find(PC, "CLIQUE")
  send({"mouse_click", 1, x, y})
  eq(returned, nil, "internal link on external page")
  hides("Atualizar", "still outside home")

  -- back to home: the button shows, even with the page kept
  send(back) send(back)
  shows("Atualizar para a vers\227o " .. NEW, "button")
  send({"key", "end"})
  eq(find(MON, "vers\227o " .. VERSION) ~= nil, true, "current version in the footer")
  send({"key", "home"})
  eq(select(2, find(MON, "Atualizar")) <= 4, true, "button at the top")

  -- going back from external: before home is drawn, the fake link is not valid yet
  typed("mal.test")
  x, y = find(PC, "CLIQUE")
  send(back, {"mouse_click", 1, x, y})
  eq(returned, nil, "fake link during the return")

  send(back) send(back)
  answer("return " .. VERSION)
  hides("Atualizar", "published version is current again")
  reload()
  answer("return " .. NEW)
  shows("Atualizar para a vers\227o " .. NEW, "button again")
  shot(PC, "update_pc") shot(MON, "update_mon")
  x, y = find(MON, "Atualizar")
  send({"monitor_touch", "right", x, y})
  eq("the browser did not quit", nil, "touch on the button")
end)
local over
function IDLE()
  if over then return end
  if not script() then over = true return end
  return table.remove(Q, 1) or {"nada"}
end
returned = nil
local web = assert(loadfile("/nexus/web.lua"))
returned = web()
eq(returned, "update", "signal for nexus.lua")

-- ===== nexus.lua: updates and reopens =====
local function launcher(installer, results, ...)
  local runs, log, env = {}, {}, {}
  env.pcall, env.error, env.tostring, env.table, env.assert = pcall, error, tostring, table, assert
  env.tonumber, env.type = tonumber, type
  env.term = {clear = function() end, setCursorPos = function() end}
  env.read = function() return "Typed" end
  env.os = {getComputerID = function() return 1 end, reboot = function() log[#log + 1] = "reboot" end,
    queueEvent = function(...) log[#log + 1] = table.concat({...}, " ") end}
  -- the installer runs in the program's environment, as in the game
  env.load = function(s, name) local f, e = load(s, name) if f then setfenv(f, env) end return f, e end
  env.print = function(s) log[#log + 1] = tostring(s) end
  env.printError = env.print
  env.sleep = function() end
  env.log = log
  env.shell = {getRunningProgram = function() return "nexus.lua" end}
  env.fs = {combine = function(a, b) return a == "" and b or a .. "/" .. b end, getDir = function() return "" end}
  env.http = {get = function(o)
    eq(o, "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua", "installer address")
    if not installer then return nil, "sem rede" end
    return {readAll = function() return installer end, close = function() end}
  end}
  local lf = loadfile
  env.settings = {get = function() end}
  env.loadfile = function(p)
    if p == "/nexus/i18n.lua" then return lf("src/nexus/i18n.lua") end
    if p == "/nexus/lang/en.lua" then return lf("src/nexus/lang/en.lua") end
    if p == "/nexus/get.lua" then return function() return {release = function() log[#log+1] = "released" end} end end
    if p == "/nexus/fleet.lua" then
      return function()
        return {central = function() return results.central end, leave = function() log[#log + 1] = "left" end,
          join = function(id) log[#log + 1] = "join " .. tostring(id) if results.alone then return nil, "nobody" end return true end,
          run = function(first) log[#log + 1] = "service " .. tostring(first) end}
      end
    end
    if p == "/nexus/remote.lua" then
      return function()
        return {find = function(who) if who == "nobody" then return nil, "unknown" end return tonumber(who) or 7, "Mine" end,
          open = function(id, name) log[#log + 1] = "open " .. id .. " " .. name return true end,
          rename = function(id, name) log[#log + 1] = "name " .. id .. " " .. name return true end}
      end
    end
    eq(p, "/nexus/web.lua", "opens the browser")
    return function(...)
      runs[#runs + 1] = select("#", ...)
      local r = results[#runs]
      if r == "Terminated" then error(r, 0) end
      return r
    end
  end
  env._ENV = env
  local chunk = assert(loadfile("src/nexus.lua")) -- the simulator's loadfile ignores the environment
  setfenv(chunk, env)
  if ... then chunk(...) else chunk("shop.test") end
  return runs, table.concat(log, "\n")
end
local runs, text = launcher('print("Baixando 1/1") log[#log+1] = "instalou"', {"update"})
eq(#runs, 2, "reopens after updating") eq(runs[1], 1, "with the requested address") eq(runs[2], 0, "reopens on home")
eq((text:find("released") or 1e9) < (text:find("instalou") or 0), true, "parts released before updating") eq(text:find("instalou") ~= nil, true, "ran the installer") eq(text:find("Baixando") ~= nil, true, "shows progress")
runs, text = launcher('error("Falta espaco", 0)', {"update"})
eq(#runs, 2, "reopens after failing") eq(text:find("Falta espaco") ~= nil, true, "shows the error")
runs, text = launcher(nil, {"update"})
eq(#runs, 2, "reopens without network") eq(text:find("sem rede") ~= nil, true, "shows the network error")
runs, text = launcher("isto nao e lua", {"update"})
eq(#runs, 2, "reopens with broken installer")
runs = launcher('error("Terminated", 0)', {"update"})
eq(#runs, 1, "Ctrl+T during the update quits")
runs = launcher(nil, {})
eq(#runs, 1, "normal exit does not reopen")

-- nexus update: the installer runs and the browser does not open
runs, text = launcher('log[#log+1] = "instalou"', {}, "update")
eq(#runs, 0, "nexus update does not open the browser") eq(text:find("instalou") ~= nil, true, "nexus update ran the installer")
runs, text = launcher(nil, {}, "update")
eq(#runs, 0, "nexus update without network") eq(text:find("sem rede") ~= nil, true, "nexus update shows the error")
eq(text:find(assert(loadfile("src/nexus/lang/pt.lua"))()["launcher.keeping_installed"], 1, true) ~= nil, true, "nexus update says the old version stays")
runs, text = launcher('error("Terminated", 0)', {}, "update")
eq(#runs, 0, "Ctrl+T during nexus update quits") eq(text:find("Terminated", 1, true), nil, "Ctrl+T is not an error")
runs = launcher(nil, {}, "update", "minecraft")
eq(#runs, 1, "a search that starts with update still opens the browser")

-- one computer updating the others: the commands
local function says(want, results, ...)
  local n, out = launcher(nil, results, ...)
  eq(#n, 0, want .. ": the browser stays closed")
  eq(out:find(want, 1, true) ~= nil, true, want .. " in: " .. out)
  return out
end
says("nexus_fleet order", {central = 1}, "update", "all")
eq(says(assert(loadfile("src/nexus/lang/pt.lua"))()["fleet.not_central"], {central = 2}, "update", "all"):find("nexus_fleet", 1, true), nil, "a member gives no order")
eq(says("join nil", {}, "join"):find("reboot", 1, true) ~= nil, true, "joining restarts") says("join 12", {}, "join", "12")
eq(says("nobody", {alone = true}, "join"):find("reboot", 1, true), nil, "no central, no restart")
says("left", {}, "leave") says("service false", {}, "fleet") says("service true", {}, "fleet", "first")
says("open 7 Mine", {central = 1}, "ssh") says("open 9 Mine", {central = 1}, "ssh", "9") says("unknown", {central = 1}, "ssh", "nobody")
says("name 9 Iron mine", {central = 1}, "name", "9", "Iron", "mine") says("name 1 HQ", {central = 1}, "name", "1", "HQ")
eq(says(assert(loadfile("src/nexus/lang/pt.lua"))()["fleet.not_central"], {central = 2}, "ssh", "9"):find("open", 1, true), nil, "a member opens nothing")
runs, text = launcher(nil, {"open:9", central = 1}, "shop.test")
eq(#runs, 2, "back to Nexus after the terminal") eq(text:find("open 9 Mine", 1, true) ~= nil, true, "terminal asked for by the page")
runs, text = launcher(nil, {"name:9", central = 1}, "shop.test")
eq(#runs, 2, "back to Nexus after the name") eq(text:find("name 9 Typed", 1, true) ~= nil, true, "name asked for by the page")
runs = launcher(nil, {}, "name", "of", "the", "rose") eq(#runs, 1, "a search that starts with name")
runs = launcher(nil, {}, "join", "minecraft") eq(#runs, 1, "a search that starts with join")
runs = launcher(nil, {"restart"}, "shop.test") eq(#runs, 1, "a restart does not reopen")

print(fails == 0 and "UPDATE OK" or fails .. " failures")
