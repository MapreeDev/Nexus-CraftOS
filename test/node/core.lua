-- boundary: the engine starts without DOM, and Node has no document nor window
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local loaded = {}
local env = setmetatable({}, {__index = _G})
env.loadfile = function(p, m, e) loaded[#loaded + 1] = p return loadfile(p, m, e or env) end
local R = assert(loadfile("src/nexus/js/init.lua", "t", env))("src/nexus/js")
local ok, v = R.run("[typeof document, typeof window, typeof setTimeout, 1 + 1].join()")
S.eq(ok, true, "engine runs")
S.eq(v, "undefined,undefined,function,2", "engine without a browser host")
for _, p in ipairs(loaded) do S.eq(p:find("dom%.lua") or p:find("webapi"), nil, "engine loaded " .. p) end
for _, n in ipairs{"lex", "parse", "gen", "core", "lib", "lib2", "init"} do
  local src = io.open("src/nexus/js/" .. n .. ".lua", "rb"):read("*a")
  src = src:gsub("%-%-[^\n]*", "")
  S.eq(src:find("dom%.lua") or src:find("webapi%.lua"), nil, n .. " depends on the DOM")
end

local W = S.world()
local C = W.computer(1)
C.node("-e", "console.log(typeof document, typeof window, typeof globalThis.process, global === globalThis)")
W.run()
S.eq(C.text(), "undefined undefined object true\n", "node without DOM")
S.eq(C.alive(), false, "node finished")
S.done("CORE")
