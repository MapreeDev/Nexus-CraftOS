-- generic bridge to the game's hardware: fake APIs and peripherals on a simulated computer
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local W = S.world()
local C = W.computer(1, {files = {["/hw.js"] = read("test/node/app/hw.js")}})
local env, os_ = C.env, C.env.os
local function wait(s) local t = os_.startTimer(s) repeat local _, id = os_.pullEvent("timer") until id == t end
-- call that runs on the game's main thread: waits for the notice
local serial = 0
local function main(f)
  return function(...)
    serial = serial + 1
    local id = serial
    local r = {n = select("#", f(...)), f(...)}
    os_.queueEvent("task_complete", id)
    repeat local _, got = os_.pullEvent("task_complete") until got == id
    return unpack(r, 1, r.n)
  end
end
local got
local flux = {
  getFlux = main(function() return 88 end),
  setFlux = main(function(t) got = t return true end),
  pair = main(function() return 1, "dois" end),
  sparse = main(function() return {[1] = "a", [3] = "c"} end),
  refuse = main(function() return false, "sem energia" end),
  explode = main(function() error("bum", 0) end),
}
local screen = {}
local mon = {write = function(s) screen[#screen + 1] = s end, blit = function() end, getSize = function() return 7, 5 end}
env.peripheral = {
  getNames = function() return {"back", "right"} end,
  getType = function(n) return n == "back" and "fluxcapacitor" or n == "right" and "monitor" or nil end,
  hasType = function(n, t) return env.peripheral.getType(n) == t end,
  wrap = function(n) return n == "back" and flux or n == "right" and mon or nil end,
  call = function(n, m, ...) return env.peripheral.wrap(n)[m](...) end,
}
local out = {}
local rsapi = {setOutput = function(s, v) if s == "nowhere" then error("invalid side", 0) end out[s] = v end, getOutput = function(s) return out[s] or false end}
env.redstone, env.rs = rsapi, rsapi
env.colors = {red = 16384, blue = 2048, lightGray = 256, yellow = 16, combine = function(a, b) return a + b end}
env.textutils = {serialize = function(t) return "{" .. table.concat(t, ",") .. "}" end}
local current = env.term
env.term.redirect = function(t) local old = current current = t return old end
env.term.current = function() return current end
env.window = {create = function(parent) return {write = function(s) parent.write("[" .. s .. "]") end} end}
env.sleep = wait
local backs = 0
env.turtle = {
  forward = function() wait(0.4) return true end,
  back = function() wait(0.1) return false, "Movement obstructed" end,
  inspect = function() wait(0.1) return true, {name = "minecraft:stone", state = {}} end,
}
-- the program only knows the hardware through the computer's environment
setmetatable(env, {__index = _G})

C.node("/hw.js")
W.run(100)
C.push("modem_message", "left", 1, 2, {n = 1, list = {"x"}}, 3)
C.push("redstone")
C.push("monitor_touch", "right", 3, 4)
C.push("key", 30, false)
W.run(60000)
S.eq(C.text(), table.concat({
  "undefined undefined undefined function true",
  "[ 'back', 'right' ] true undefined",
  "[ 'explode', 'getFlux', 'pair', 'refuse', 'setFlux', 'sparse' ]",
  "88 true",
  "[ 1, 'dois' ] { '1': 'a', '3': 'c' } 88",
  "false sem energia",
  "true bum",
  "sync invalid side",
  "true 18432 {1,2}",
  "[ 7, 5 ] true",
  "true undefined",
  "modem [ 'left', 1, 2, { list: [ 'x' ], n: 1 }, 3 ]",
  "redstone mudou",
  "toque right 3 4",
  "[ 30, false ]",
  "andando 2",
  "chegou",
  "false Movement obstructed",
  "[ true, { name: 'minecraft:stone', state: [] } ]",
}, "\n") .. "\n", "hardware")
S.eq(C.alive(), false, "no listeners, the program ends")
S.eq(table.concat(screen), "oi[janela]", "monitor")
S.eq(got and got.power, 7, "number") S.eq(got and got.tags[2], "b", "array becomes sequence") S.eq(got and got.raw, "\0\255", "Buffer becomes bytes")
S.done("CRAFTOS")
