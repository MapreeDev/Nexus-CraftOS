-- Sound page in the real browser: from home, tick a speaker of another computer, and give this one the role
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
http.request = function() return true end
http.get = function(o)
  if not o.url:find("bad.test", 1, true) then return nil, "no network" end
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end, close = function() end,
    readAll = function() return '<title>Bad</title><p><a href="browser:speaker:none:">CLICK</a><p><a href="http://nexus.sound/?name=evil">ROLE</a>' end}
end
PC.w, PC.h = 51, 19
MONS = {}
local attached = {back = "modem", left = "speaker"}
peripheral = {getNames = function() local r = {} for n in pairs(attached) do r[#r + 1] = n end table.sort(r) return r end,
  hasType = function(n, k) return attached[n] == k end, getType = function(n) return attached[n] end, wrap = function() return {playNote = function() end} end}
local config = {["nexus.lang"] = "pt"}
settings = {get = function(k, d) if config[k] == nil then return d end return config[k] end, set = function(k, v) config[k] = v end,
  unset = function(k) config[k] = nil end, save = function() return true end}
os.getComputerID = function() return 1 end
local files = {}
fs = {exists = function(p) return files[p] ~= nil end, isDir = function(p) return files[p] == true end, makeDir = function(p) files[p] = true end, delete = function(p) files[p] = nil end,
  list = function() return {} end, open = function(p, m)
    if m ~= "w" then return nil end
    return {write = function(s) files[p] = s end, close = function() end}
  end}
-- the other computer: a speaker called <Sala>
local owner, sent, n = nil, {}, 0
rednet = {isOpen = function() return true end, open = function() end, lookup = function() end, send = function() return true end, broadcast = function(m, proto)
  if proto ~= "nexus-sound" then return end
  sent[#sent + 1] = m
  if m.t == "pair" then owner = m.from elseif m.t == "free" then owner = nil
  elseif m.t == "who" then
    n = n + 1
    Q[#Q + 1] = {"rednet_message", 5, {v = 1, from = 5, ttl = 8, n = "5:" .. n, t = "me", name = "<Sala>", owner = owner}, proto}
  end
end}
-- timers ring when nothing else is left
local id, due = 0, {}
os.startTimer = function(s) id = id + 1 if s == 1 then due[#due + 1] = id end return id end
local function text() local r = {} for y = 1, PC.h do r[y] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(r, "\n") end
local function find(w) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local function sees(w) assert(find(w), "failed: missing " .. w .. "\n" .. text()) end
local function tap(w)
  local x, y = find(w)
  assert(x, "failed: nothing to tap: " .. w .. "\n" .. text())
  Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y}
end
local function typed(s) for c in s:gmatch(".") do Q[#Q + 1] = {"char", c} end Q[#Q + 1] = {"key", "enter"} end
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
  local result = assert(loadfile("/nexus/web.lua"))()
  return result, at
end

local result, at = browse{
  function() typed("bad.test") end,
  function() tap("CLICK") end,
  function() sees("CLICK") tap("ROLE") end,
  function()
    assert(config["nexus.speaker"] == nil, "failed: a site gave this computer the role")
    for _ = 1, 3 do Q[#Q + 1] = {"mouse_click", 1, 2, 1} end end,
  function() tap("Som") end,
  function() sees("(x) Normal") tap("Grave") end,
  function() sees("(x) Grave") sees("( ) Normal") assert(config["nexus.sound"] == "bass", "failed: mode not saved") end,
  function() sees("[ ] <Sala>") sees("pc5") sees("Usar como speaker") tap("<Sala>") end,
  function() sees("[x] <Sala>") assert(config["nexus.speakers"][1].id == 5 and owner == 1, "failed: not chosen") tap("<Sala>") end,
  function() sees("[ ] <Sala>") assert(#config["nexus.speakers"] == 0 and owner == nil, "failed: not freed") owner = 9 Q[#Q + 1] = {"key", keys.f5} end,
  function() sees("em uso por pc9") assert(not find("[ ] <Sala>"), "failed: offered while in use") tap("Nome do speaker") end,
  function() typed("Cozinha \225") end,
}
assert(result == "speaker", "failed: the browser did not hand over to speaker.lua: " .. tostring(result) .. " at " .. at .. "\n" .. text())
assert(config["nexus.speaker"].name == "Cozinha \225", "failed: name: " .. tostring(config["nexus.speaker"].name))
assert(files["/startup/nexus-speaker.lua"], "failed: does not start with the computer")
result, at = browse{
  function() tap("Som") end,
  function() sees("speaker: Cozinha \225") sees("Salvar e ligar") tap("Deixar de ser speaker") end,
  function() assert(not find("Deixar de ser") and config["nexus.speaker"] == nil, "failed: still a speaker\n" .. text()) attached = {} Q[#Q + 1] = {"key", keys.f5} end,
  function() sees("Encoste um modem") sees("speaker e um modem.") assert(not find("Usar como speaker"), "failed: role offered without a speaker") end,
}
assert(result == nil and at == 5, "failed: stopped early: " .. at)
print("SOUNDPAGE OK")
