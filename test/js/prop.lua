-- \p{...} nas regex (o carregador de textos da neotrip usa White_Space e Pattern_Syntax)
_ENV = _ENV or _G
if not bit32 then local b = require("bit") bit32 = {} for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = function(...) return b[k](...) % 4294967296 end end end
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
R.tick = function() end
for src, want in pairs{
  ["/([^\\p{White_Space}\\p{Pattern_Syntax}]*)/u.exec('nome, x')[1]"] = "nome",
  ["'Ol\195\161, Mundo!'.replace(/\\P{L}/gu,'')"] = "Ol\225Mundo",
  ["'a-b_c'.split(/\\p{P}/u).join('|')"] = "a|b|c",
  ["/^\\p{Lu}\\p{Ll}+$/u.test('\195\137der')+''"] = "true",
  ["/\\p{Script=Han}|\\p{Extended_Pictographic}/u.test('abc')+''"] = "false",
  ["'x1'.replace(/\\p{Nd}/u,'n')+/^[\\p{ID_Start}$_]\\p{ID_Continue}*$/u.test('$ab')"] = "xntrue",
} do
  local ok, v = R.run(src, "prop")
  assert(ok and v == want, "falhou: " .. src .. " -> " .. tostring(v))
end
print("PROP OK")
