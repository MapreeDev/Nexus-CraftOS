-- fronteira: o motor sobe sem DOM, e o Node nao tem document nem window
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local loaded = {}
local env = setmetatable({}, {__index = _G})
env.loadfile = function(p, m, e) loaded[#loaded + 1] = p return loadfile(p, m, e or env) end
local R = assert(loadfile("src/nexus/js/init.lua", "t", env))("src/nexus/js")
local ok, v = R.run("[typeof document, typeof window, typeof setTimeout, 1 + 1].join()")
S.eq(ok, true, "motor roda")
S.eq(v, "undefined,undefined,function,2", "motor sem hospedeiro de navegador")
for _, p in ipairs(loaded) do S.eq(p:find("dom%.lua") or p:find("webapi"), nil, "motor carregou " .. p) end
for _, n in ipairs{"lex", "parse", "gen", "core", "lib", "lib2", "init"} do
  local src = io.open("src/nexus/js/" .. n .. ".lua", "rb"):read("*a")
  src = src:gsub("%-%-[^\n]*", "")
  S.eq(src:find("dom%.lua") or src:find("webapi%.lua"), nil, n .. " depende do DOM")
end

local W = S.world()
local C = W.computer(1)
C.node("-e", "console.log(typeof document, typeof window, typeof globalThis.process, global === globalThis)")
W.run()
S.eq(C.text(), "undefined undefined object true\n", "node sem DOM")
S.eq(C.alive(), false, "node terminou")
S.done("CORE")
