-- o Lua do jogo (e o LuaJIT) aceita 60 upvalues por funcao: capturas e ajudantes tem de caber
package.path = "src/?.lua;" .. package.path
if not bit32 then local b = require("bit") bit32 = {} for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = function(...) return b[k](...) % 4294967296 end end end
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
local open, close, use = {}, {}, {}
for i = 1, 45 do
  open[i] = "{ let v" .. i .. " = " .. i .. ";"
  close[i] = "}"
  use[i] = "v" .. i
end
local src = table.concat(open) .. [==[
globalThis.f = function(o) {
  var s = ]==] .. table.concat(use, " + ") .. [==[, k = 'a', c = class { m(){ return 1 } }, r = /x+/g, a = [...[1, 2]], t = `n${s}`
  with (o) { s += q }
  for (const x of a) s += x
  for (var p in o) s += o[p]
  delete o.z; o[k] = typeof nada; s += new c().m() + (r.test('xx') ? 1 : 0) + Object.keys({...o}).length
  o.n = o?.b?.c ?? null; o.d ||= 2; o.e = o instanceof Object && 'q' in o; o.g = o.q ** 2; o.h = -o.q; o.i = o.q | 3
  try { null.x } catch (e) { s += 1 } finally { o.j = s % 7 }
  return t + ',' + s
}]==] .. table.concat(close) .. "\nif (f({q: 1}) !== 'n1035,1045') throw new Error(f({q: 1}))"
local ok, err = R.run(src, "up")
assert(ok, "falhou: " .. tostring(err))
print("UPVALUES OK")
