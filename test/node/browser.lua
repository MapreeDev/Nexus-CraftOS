-- the Nexus browser on computer 2 opens the Node server of computer 1
package.path = "./?.lua;" .. package.path
_ENV = _ENV or _G
dofile("test/sim.lua")
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end

local W = S.world()
local server = W.computer(1, {files = {["/app/server.js"] = read("test/node/app/server.js")}})
server.node("/app/server.js")
W.run(100)

-- computer 2 belongs to the browser simulator: its notices land in Q
local me = W.computer(2)
me.open.back = true
me.push = function(...) Q[#Q + 1] = {...} end
os.getComputerID = function() return 2 end
rednet = {isOpen = function() return true end, open = function() end,
  send = function(to, msg, proto) W.computers[to].push("rednet_message", 2, msg, proto) return true end}
local timers, tid = {}, 0
os.startTimer = function(s) tid = tid + 1 timers[#timers + 1] = {id = tid, at = W.now + s * 1000} return tid end
os.cancelTimer = function(id) for i, t in ipairs(timers) do if t.id == id then table.remove(timers, i) return end end end
fs = {exists = function() return false end, open = function(p) return {write = function(s) if p:find("js.log", 1, true) then io.write("JSLOG " .. s) end end, close = function() end} end}
MON = nil MONS.right = nil
peripheral = {getNames = function() return {"back"} end, hasType = function(_, t) return t == "modem" end}

local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local function find(word)
  for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end
end
local function click(word)
  local x, y = find(word)
  if not x then S.eq(screen(), word, "could not find it to tap") return end
  Q[#Q + 1] = {"mouse_click", 1, x, y}
end
local steps = {
  function() S.has(screen(), "loja do pc1", "server page") click("sobre") end,
  function() S.has(screen(), "desde 2026", "link relativo") Q[#Q + 1] = {"key", "backspace"} end,
  function() S.has(screen(), "loja do pc1", "voltar") click("pc1:8080") for c in ("pc1:8080/comjs"):gmatch(".") do Q[#Q + 1] = {"char", c} end Q[#Q + 1] = {"key", "enter"} end,
  function() S.has(screen(), "script somou 9", "fetch of a page script") end,
}
local n = 0
function IDLE()
  for _ = 1, 20000 do
    if #Q > 0 then return table.remove(Q, 1) end
    -- the server works; then the browser's timers fire, one at a time
    local first
    for i, t in ipairs(timers) do if not first or t.at < timers[first].at then first = i end end
    if not W.tick(first and timers[first].at or W.now) then
      if first and timers[first].at < W.now + 2000 then
        W.now = math.max(W.now, timers[first].at)
        return {"timer", table.remove(timers, first).id}
      end
      n = n + 1
      if not steps[n] then return end
      steps[n]()
    end
  end
  error("browser never ends")
end
assert(loadfile("src/nexus/web.lua"))("pc1:8080")
S.eq(n, #steps + 1, "all steps")
S.done("BROWSER")
