-- erros com arquivo, linha, coluna e nome da propriedade, como no Chrome
package.path = "./?.lua;" .. package.path
local bit = require("bit")
bit32 = bit32 or {}
for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = bit32[k] or function(...) return bit[k](...) % 4294967296 end end
table.unpack = table.unpack or unpack
if jit then jit.off() end
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
local logs = {}
R.log = function(_, t) logs[#logs + 1] = t end
local function check(src, want)
  local ok, e = R.run(src, "app.js")
  local got = ok and table.concat(logs, "\n") or e
  logs = {}
  assert(got:find(want, 1, true), "falhou: " .. want .. "\n   veio: " .. tostring(got))
end
local U = "TypeError: Cannot read properties of undefined (reading "
check("var a;\n  a.x", U .. "'x') (app.js:2:5)")
check("var a = {}; var b = 1; a.b.nome", U .. "'nome') (app.js:1:28)")
check("function f(o) { return o.p.q } f({})", U .. "'q') (app.js:1:28)")
check("const g = o => o.um.dois; g({})", U .. "'dois')")
check("var c; c['k-1']", U .. "'k-1')")
check("var d; d.y = 1", "TypeError: Cannot set properties of undefined (setting 'y') (app.js:1:10)")
check("var o = {}; try { o.z.w } catch (e) { console.log(e.message, e.stack) }", "Cannot read properties of undefined (reading 'w') TypeError")
check("Promise.resolve().then(() => { var u; u.tarde })", "(reading 'tarde')")
check("setTimeout(0); var m; m.n", "(reading 'n')")
-- chamada do que nao e funcao diz o nome, como no Chrome
local F = " is not a function"
check("var w={}; w.foo(1)", "TypeError: w.foo" .. F .. " (app.js:1:13)")
check("var o={}; o.a = {}; o.a.zzz()", "TypeError: o.a.zzz" .. F)
check("var o={p:1}; o.p()", "TypeError: o.p" .. F)
check("var x_y$; x_y$()", "TypeError: x_y$" .. F)
check("var f=1; f()", "TypeError: f" .. F)
check("var o={}; o()", "TypeError: o" .. F)
check("function g(){var x; x()} g()", "TypeError: x" .. F)
check("var m='y', o={}; o[m]()", "TypeError: o[m]" .. F)
check("var o={}; o['k-1']()", "TypeError: o['k-1']" .. F)
check("'abc'.nope()", 'TypeError: "abc".nope' .. F)
check("Math.zzz(1)", "TypeError: Math.zzz" .. F)
check("class A{m(){this.n()}} new A().m()", "TypeError: this.n" .. F)
check("var a=[]; a[0]()", "TypeError: a[0]" .. F)
check("var o={}; o?.x()", "TypeError: o.x" .. F)
check("var o={}; o.x(o).y", "TypeError: o.x" .. F)
check("var w={}; try { w.q() } catch (e) { console.log(e.message) }", "w.q" .. F)
check("var w={}; var y = new w.Foo()", "TypeError: w.Foo is not a constructor")
-- o hospedeiro entrega Latin-1: nome de fora dele chega como "?", e o objeto ainda tem de ler
check("var o={a:1,?:2,b:3}; console.log(o.a + o.b)", "4")
-- uma pagina nao trava o computador convertendo um BigInt grande para outra base
local t = os.clock()
check("console.log((10n ** 20000n).toString(2).length)", "66439")
assert(os.clock() - t < 1, "toString(2) de BigInt lento demais: " .. (os.clock() - t))
t = os.clock()
check("new Array(1e8).join()", "RangeError: Invalid")
check("new Array(1e6).join('123456789')", "RangeError: Invalid string length")
check("console.log([1,,3].join('-') + new Array(4).join('ab'))", "1--3ababab")
assert(os.clock() - t < 0.5, "join de lista enorme lento demais: " .. (os.clock() - t))
print("ERRORS OK")
