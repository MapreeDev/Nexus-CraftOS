-- Devices page in the real browser: from home, become the central, order the update; and what a site cannot do
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
http.request = function() return true end
http.get = function(o)
  if not o.url:find("bad.test", 1, true) then return nil, "no network" end
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end, close = function() end,
    readAll = function() return '<title>Bad</title><p><a href="browser:fleet:central:">CLICK</a>' end}
end
PC.w, PC.h = 51, 19
MONS = {}
peripheral = {getNames = function() return {"back"} end, hasType = function(_, k) return k == "modem" end, getType = function() return "modem" end, wrap = function() end}
local config = {["nexus.lang"] = "pt"}
settings = {get = function(k, d) if config[k] == nil then return d end return config[k] end, set = function(k, v) config[k] = v end,
  unset = function(k) config[k] = nil end, save = function() return true end}
os.getComputerID = function() return 1 end
local files = {}
fs = {exists = function(p) return files[p] ~= nil end, isDir = function(p) return files[p] == true end, makeDir = function(p) files[p] = true end, delete = function(p) files[p] = nil end,
  list = function() return {} end, open = function(p, m)
    if m:sub(1, 1) ~= "w" then return nil end
    return {write = function(s) files[p] = s end, close = function() end}
  end}
rednet = {isOpen = function() return true end, open = function() end, lookup = function() end, send = function() return true end, broadcast = function() end}
local id, due = 0, {}
os.startTimer = function(s) id = id + 1 if s == 0.5 then due[#due + 1] = id end return id end
local orders = {}
local queue = os.queueEvent
os.queueEvent = function(k, a, b) if k == "nexus_fleet" then orders[#orders + 1] = a .. ":" .. tostring(b) return end return queue(k, a, b) end
local function text() local r = {} for y = 1, PC.h do r[y] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(r, "\n") end
local function find(w) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local function sees(w) assert(find(w), "failed: missing " .. w .. "\n" .. text()) end
local function tap(w)
  local x, y = find(w)
  assert(x, "failed: nothing to tap: " .. w .. "\n" .. text())
  Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y}
end
local function browse(steps)
  local at, t = 0, os.clock()
  Q, due = {}, {}
  function IDLE()
    if #Q > 0 then return table.remove(Q, 1) end
    if #due > 0 then return {"timer", table.remove(due, 1)} end
    if os.clock() - t < 0.3 then return {"idle"} end
    at, t = at + 1, os.clock()
    if not steps[at] then return nil end
    steps[at]()
    return table.remove(Q, 1) or {"idle"}
  end
  return assert(loadfile("/nexus/web.lua"))(), at
end
local result, at = browse{
  function() for c in ("bad.test"):gmatch(".") do Q[#Q + 1] = {"char", c} end Q[#Q + 1] = {"key", "enter"} end,
  function() tap("CLICK") end,
  function() assert(config["nexus.fleet"] == nil, "failed: a site made this the central") for _ = 1, 3 do Q[#Q + 1] = {"mouse_click", 1, 2, 1} end end,
  function() tap("Aparelhos") end,
  function() sees("nexus join") tap("Usar este PC como central") end,
}
assert(result == "restart" and at == 5, "failed: did not ask for a restart: " .. tostring(result) .. " at " .. at .. "\n" .. text())
assert(config["nexus.fleet"].central == 1 and files["/startup/nexus-fleet.lua"], "failed: not the central")
-- after the restart, the service runs beside the browser
local G = _ENV._G or _G
config["nexus.fleet_code"] = "abcd-efgh-jkmn"
local pcs = {[1] = {name = "Central", kind = "computer", at = 0, seen = 1}, [7] = {name = "Mina", kind = "turtle", at = 0, seen = 1, r = true}, [8] = {name = "Velho", kind = "computer", at = 0, seen = 1}}
G.__nexus_fleet = {order = 0, pcs = pcs, running = {}}
result, at = browse{
  function() tap("Aparelhos") end,
  function() sees("Mina") sees("ainda n\227o atualizado") sees("abcd-efgh-jkmn") tap("Atualizar todos") end,
  function()
    assert(orders[#orders] == "order:nil", "failed: no order: " .. tostring(orders[#orders]))
    G.__nexus_fleet.running[7] = 1
    Q[#Q + 1] = {"nexus_fleet_news"}
  end,
  function() sees("atualizando...") tap("[x]") end,
  function() assert(orders[#orders] == "forget:7", "failed: not forgotten: " .. tostring(orders[#orders])) G.__nexus_updated = 5 Q[#Q + 1] = {"nexus_updated"} end,
}
assert(result == "reopen" and at == 5, "failed: the open Nexus did not reopen after the update: " .. tostring(result) .. " at " .. at .. "\n" .. text())
-- open and name leave the screen to the launcher
G.__nexus_updated = nil
result = browse{function() tap("Aparelhos") end, function() tap("[abrir]") end}
assert(result == "open:7", "failed: open: " .. tostring(result))
result = browse{function() tap("Aparelhos") end, function() tap("[nome]") end}
assert(result == "name:1", "failed: name: " .. tostring(result))
print("FLEETPAGE OK")
