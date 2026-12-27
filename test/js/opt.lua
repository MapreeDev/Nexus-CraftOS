-- o otimizador nao pode mudar o comportamento: programas aleatorios (test/js/fuzz.js) contra a saida do Node,
-- e a forma do codigo que ele promete gerar
_ENV = _ENV or _G
if jit then jit.off() end
bit32 = bit32 or bit
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local function engine() return assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js") end
local failed = 0
local function check(ok, msg) if not ok then failed = failed + 1 print("falhou: " .. msg) end end

for i = 1, 6 do
  local name = "test/js/opt/fuzz" .. i
  local R, out = engine(), {}
  R.log = function(_, text) out[#out + 1] = text end
  local ok, err = R.run(read(name .. ".js"), "fuzz" .. i .. ".js")
  if not ok then out[#out + 1] = "!! " .. tostring(err) end
  local got, want = table.concat(out, "\n") .. "\n", read(name .. ".out")
  -- o Cobalt (o Lua do jogo) guarda numero inteiro como inteiro: -0 nao existe la
  if 1 / (-1 / (1 / 0)) > 0 then want = want:gsub("%-0%f[^%d%.]", "0") end
  if got ~= want then
    local a, b = got:gmatch("[^\n]*"), want:gmatch("[^\n]*")
    local n = 0
    repeat n = n + 1 local x, y = a(), b() until x ~= y or not x
    a, b = got:gmatch("[^\n]*"), want:gmatch("[^\n]*")
    for _ = 1, n - 1 do a() b() end
    check(false, ("fuzz%d linha %d: saiu %s, Node diz %s"):format(i, n, tostring(a()), tostring(b())))
  end
end

-- o Lua gerado para uma fonte, ja carregado
local function lua(src)
  local R, seen = engine(), {}
  R.compile(src, "t")
  for _, text in pairs(R.sources) do seen[#seen + 1] = text end
  return table.concat(seen, "\n")
end

-- texto imprimivel vai como esta: "\097" para cada letra quadruplicava o Lua gerado
local plain = "abc XYZ 019 []^_`{|}~ !#$%&'()*+,-./:;<=>?@"
check(lua("var s = '" .. plain:gsub("'", "\\'") .. "';"):find('"' .. plain .. '"', 1, true), "texto escapado sem precisar")

-- funcao que talvez nunca rode nao e gerada na carga (V8: preparser): so na primeira chamada
local later = lua("function soma(lista) { var t = 0; for (var i = 0; i < lista.length; i++) t += lista[i].preco; return t }")
check(not later:find("preco", 1, true), "corpo de funcao gerado antes da chamada")

-- o caso comum (numeros) nos ajudantes do codigo gerado nao chama mais nenhuma funcao Lua
local R = engine()
local function calls(f, ...)
  local n = 0
  debug.sethook(function() local i = debug.getinfo(2, "S") if i.what == "Lua" then n = n + 1 end end, "c")
  f(...)
  debug.sethook()
  return n
end
for _, op in ipairs{"SUB", "MUL", "DIV", "MOD", "ADD", "LT", "GT", "LE", "GE", "SHL", "SHR", "USHR", "BNOT"} do
  -- o bit32 emprestado do LuaJIT e Lua; no jogo e nativo
  local n = calls(R[op], 7, 3)
  local shim = (op == "SHL" or op == "SHR" or op == "USHR" or op == "BNOT") and debug.getinfo(bit32.lshift, "S").what == "Lua" and 1 or 0
  check(n == 1 + shim, op .. " fez " .. n .. " chamadas")
end
local arr = R.ARR({[0] = 1, 2, length = 2})
check(calls(R.G, arr, 1) == 1 and calls(R.S, arr, 1, 5) == 1 and R.G(arr, 1) == 5, "indice de array passa por varias funcoes")

-- os atalhos de Math e de texto valem so enquanto ninguem trocou o embutido
local function value(src) local ok, v = engine().run(src, "t") return ok and v or "!! " .. tostring(v) end
check(value("Math.floor = () => 'x'; (function () { let a = 1.5; return Math.floor(a) })()") == "x", "Math.floor trocado foi ignorado")
check(value("var M = Math; (function () { let a = 4; Math = { sqrt: () => 'y' }; var r = Math.sqrt(a); Math = M; return r + Math.sqrt(a) })()") == "y2", "Math trocado foi ignorado")
check(value("(function () { let a = -1.5; return [Math.floor(a), Math.ceil(a), Math.abs(a), Math.sqrt(a), Math.floor(1 / 0)].join() })()") == "-2,-1,1.5,NaN,Infinity", "Math embutido")
check(calls(R.P("abc", "charCodeAt")[true], "abc", 1) == 1, "charCodeAt passa por varias funcoes")
check(value("['abc'.charCodeAt(), 'abc'.charCodeAt(1.5), 'abc'.charCodeAt('2'), 'abc'.charCodeAt(-1), 'abc'.charCodeAt(9)].join()") == "97,98,99,NaN,NaN", "charCodeAt")
check(value("String.prototype.charCodeAt.call(123, 0)") == 49, "charCodeAt com this numero")

-- o parametro de uma funcao adiada esconde o nome de fora: a variavel de fora continua local e numerica
local outer = lua("let e = 1; let t = 2; function f(e, ...t) { var x = e + 1; return e + x + t.length + e + x + e } e + t + f(1)")
check(not outer:find("B%d%.j_"), "variavel virou campo de tabela por causa de um parametro de mesmo nome")
check(value("(function () { let e = 10; function f(e, a = e) { var x = e + 1; return e + x + a + e + x + e } return e + f(1) })()") == 18, "parametro com padrao")

-- o guarda de tipo nao pode avaliar duas vezes um alvo que passa por getter
check(value("var n = 0; var o = { get d() { n++; return { v: [7], w: 1 } } }; (function () { var p = o; var i = 0; var r = p.d.w + p.d.v[i]; return r + ':' + n })()") == "8:2", "getter no meio da cadeia chamado duas vezes")
check(value("class A { constructor() { this.n = 0 } get d() { this.n++; return [5] } f() { var i = 0; return this.d[i] + this.d.length + ':' + this.n } } new A().f()") == "6:2", "getter de this chamado duas vezes")

print(failed == 0 and "OPT OK" or "OPT falhas: " .. failed)
