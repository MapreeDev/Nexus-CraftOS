-- o Lua gerado nao pode ter comando vazio (";" sozinho): o Lua 5.1 e o LuaJIT do Ubuntu recusam o script inteiro
_ENV = _ENV or _G
if not bit32 then local b = require("bit") bit32 = {} for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = function(...) return b[k](...) % 4294967296 end end end
local real, bad, seen = load, nil, 0
load = function(src, name, ...)
  if type(src) == "string" then
    seen = seen + 1
    bad = bad or ("\n" .. src):match("\n%s*(;[^\n]*)")
  end
  return real(src, name, ...)
end
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
R.tick = function() end
for src, want in pairs{
  ["var a=[1,2,3]; if (a) a.pop(); a.length"] = 2,
  ["var a=[1]; function f(){ a.push(5) } f(); a[1]"] = 5,
  ["var n=0; class A { static x = 4; static { n = A.x } } n"] = 4,
  ["var o={v:0,m(){this.v++; return this}}; o.m(); (o.m)(); (function(){ o.m() })(); o.v"] = 3,
  ["var a=[3], b=a\n;(b).pop(); a.length"] = 0,
} do
  local ok, v = R.run(src, "t")
  assert(ok and v == want, "falhou: " .. src .. " -> " .. tostring(v))
end
assert(seen >= 5, "falhou: nada foi compilado")
assert(not bad, "falhou: comando vazio: " .. tostring(bad))
print("EMPTYSTAT OK")
