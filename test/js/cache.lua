-- the same script on another page: it is not compiled again, and each page has its own state
_ENV = _ENV or _G
if jit then jit.off() end
bit32 = bit32 or bit
local loads, oload = 0, load
load = function(...) loads = loads + 1 return oload(...) end
local function engine(cache)
  local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
  R.cache = cache
  return R
end
local many = {}
for i = 1, 80 do many[i] = "var w" .. i .. "=" .. i .. ";" end
local src = [[
var total = 0;
function soma(a){ function dentro(b){ return a + b + total } total += a; return dentro(1) }
class Caixa { constructor(v){ this.v = v } get dobro(){ return this.v * 2 } }
var saida = [soma(2), new Caixa(4).dobro, `t${total}`].join();
function fails(){ return naoExiste.x }
]]
local big = "function muitos(){" .. table.concat(many) .. "return (function(){return w1+w80})()} var m = muitos();"
local cache = {n = 0, size = 0}
local A = engine(cache)
assert(A.run(src, "a.js")) assert(A.run(big, "b.js"))
assert(A.global.saida == "5,8,t2", "failed: " .. tostring(A.global.saida))
local first = loads
assert(first > 0)
local ticks = 0
A.tick = function() error("failed: the old page was called") end
local B = engine(cache)
B.tick = function() ticks = ticks + 1 end
loads = 0
assert(B.run(src, "a.js")) assert(B.run(big, "b.js"))
assert(loads == 0, "failed: compiled again: " .. loads)
assert(B.global.saida == "5,8,t2" and B.global.m == 81, "failed: state split between pages: " .. tostring(B.global.saida))
assert(B.global.soma ~= A.global.soma)
-- a function only the second page calls is still compiled, and the error points to the right place
local ok, err = B.run("fails()", "c.js")
assert(not ok and err:find("naoExiste", 1, true) and err:find("a.js:5", 1, true), "failed: " .. tostring(err))
-- other text with the same name does not get the copy
assert(B.run("var z = 1", "a.js") and B.global.z == 1)
-- what is kept has a cap
for i = 1, 30 do assert(B.run("var k = " .. i .. ";//" .. ("x"):rep(100000), "g" .. i)) end
assert(cache.size <= 2000000, "failed: cache without a cap: " .. cache.size)
print("CACHE OK")
