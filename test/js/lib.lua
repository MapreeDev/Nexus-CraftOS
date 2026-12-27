-- testa a biblioteca chamando os metodos direto por Lua
package.path = "src/?.lua;" .. package.path
if not bit32 then
  local b = require("bit")
  local function u(x) return x % 4294967296 end
  bit32 = {band = function(a, c) return u(b.band(a, c)) end, bor = function(a, c) return u(b.bor(a, c)) end,
    bxor = function(a, c) return u(b.bxor(a, c)) end, bnot = function(a) return u(b.bnot(a)) end,
    lshift = function(a, n) return u(b.lshift(a, n)) end, rshift = function(a, n) return u(b.rshift(a, n)) end,
    arshift = function(a, n) return u(b.arshift(a, n)) end}
end
local R = {}
require("nexus.js.core")(R)
require("nexus.js.lib")(R)
local g = R.global
local fails, total = 0, 0
local function eq(got, want, name)
  total = total + 1
  if got ~= want then fails = fails + 1 print("FALHOU " .. name .. ": " .. tostring(got) .. " ~= " .. tostring(want)) end
end
local function m(o, name, ...) return R.call(R.P(o, name), o, ...) end
local function A(...) return R.PACK(...) end
local function F(f) return R.FN(function(_, ...) return f(...) end, "", 0) end
local function J(v, r, s) return m(g.JSON, "stringify", v, r, s) end
local function parse(s) return m(g.JSON, "parse", s) end

local a = A(5, 1, 4, 2, 3)
eq(J(m(m(a, "slice"), "sort")), "[1,2,3,4,5]", "sort")
eq(J(m(A(10, 9, 1), "sort")), "[1,10,9]", "sort padrao")
local many = {} for i = 1, 100 do many[i] = (i * 37) % 10 * 1000 + i end
local s = m(R.newarr(many), "sort", F(function(x, y) return math.floor(x / 1000) - math.floor(y / 1000) end))
local stable = true
for i = 1, 99 do if s[i - 1] > s[i] then stable = false end end
eq(stable, true, "sort estavel")
local c = A(1, 2, 3, 4, 5)
eq(J(m(c, "splice", 1, 2, "a", "b", "c")), "[2,3]", "splice removidos")
eq(J(c), '[1,"a","b","c",4,5]', "splice")
eq(J(m(c, "splice", -1)), "[5]", "splice fim")
eq(m(c, "shift"), 1, "shift")
eq(m(c, "unshift", 0, 0), 6, "unshift")
eq(J(m(c, "reverse")), '[4,"c","b","a",0,0]', "reverse")
eq(J(m(A(1, A(2, A(3))), "flat", R.INF)), "[1,2,3]", "flat")
eq(m(a, "reduce", F(function(x, y) return x + y end)), 15, "reduce")
eq(m(a, "findLast", F(function(x) return x > 3 end)), 4, "findLast")
eq(m(a, "includes", 2), true, "includes")
eq(m(a, "at", -1), 3, "at")
local out = {} for _, v in R.ITER(m(A(1, 2), "entries")) do out[#out + 1] = J(v) end
eq(table.concat(out), "[0,1][1,2]", "entries")
eq(J(m(g.Array, "from", "ab")), '["a","b"]', "from")

eq(m("Hello", "toUpperCase"), "HELLO", "upper")
eq(J(m("a, b", "split", ", ")), '["a","b"]', "split")
eq(m("a-b-c", "replaceAll", "-", "+"), "a+b+c", "replaceAll")
eq(m("5", "padStart", 3, "0"), "005", "padStart")
eq(m("Hello", "lastIndexOf", "l"), 3, "lastIndexOf")
eq(m("a b\233", "substr", -2, 2), "b\233", "substr")
eq(g.encodeURIComponent[true](nil, "a b&\233"), "a%20b%26%C3%A9", "encodeURIComponent")
eq(g.btoa[true](nil, "hello"), "aGVsbG8=", "btoa")
eq(g.atob[true](nil, "aGVsbG8="), "hello", "atob")

local o = parse('{"b":1,"a":[true,null,"\\u00e9"],"10":2}')
eq(J(o), '{"10":2,"b":1,"a":[true,null,"\233"]}', "json ida e volta")
eq(J(A(1, parse('{"a":[]}')), nil, 2), '[\n  1,\n  {\n    "a": []\n  }\n]', "json indentado")
eq(J(o, A("b")), '{"b":1}', "replacer lista")
eq(pcall(parse, "{bad"), false, "json invalido")
eq(J(m(g.Object, "keys", o)), '["10","b","a"]', "keys")
m(g.Object, "freeze", o)
pcall(R.S, o, "b", 9)
eq(o.b, 1, "freeze")
eq(m(g.Object, "isFrozen", o), true, "isFrozen")
eq(J(o), '{"10":2,"b":1,"a":[true,null,"\233"]}', "json congelado")

local map = R.NEW(g.Map, A(A(1, "a"), A("1", "b")))
eq(map.size, 2, "map size")
eq(m(map, "get", 1), "a", "map get")
m(map, "set", R.NAN, "n")
eq(m(map, "get", R.NAN), "n", "map NaN")
eq(m(map, "delete", 1), true, "map delete")
local set = R.NEW(g.Set)
for i = 1, 500 do m(set, "add", i) end
local it = m(set, "values")
for _ = 1, 10 do m(it, "next") end
for i = 1, 400 do m(set, "delete", i) end
eq(m(it, "next").value, 401, "iterador apos compactar")
eq(set.size, 100, "set size")

eq(m(255, "toString", 16), "ff", "toString 16")
eq(m(3.14159, "toFixed", 2), "3.14", "toFixed")
eq(m(1234.5678, "toPrecision", 6), "1234.57", "toPrecision")
eq(g.parseInt[true](nil, "42px"), 42, "parseInt")
eq(g.parseFloat[true](nil, "3.5e1"), 35, "parseFloat")
eq(m(g.Math, "max", 1, 5, 3), 5, "max")
eq(m(g.Math, "imul", 3, 4), 12, "imul")

local e = R.NEW(g.TypeError, "x")
eq(R.INSTOF(e, g.Error), true, "instanceof Error")
eq(m(e, "toString"), "TypeError: x", "erro toString")
local bound = m(F(function(x, y) return x + y end), "bind", nil, 1)
eq(R.call(bound, nil, 2), 3, "bind")
eq(m(g.Symbol, "for", "k") == m(g.Symbol, "for", "k"), true, "Symbol.for")
eq(m(R.OBJ(), "toString"), "[object Object]", "object toString")

eq(g.decodeURIComponent[true](nil, "%C3%A9"), "\233", "decodeURIComponent")
eq(m("\201", "toLowerCase"), "\233", "lower latin-1")
-- casos .js, quando o motor completo existir
if io.open("src/nexus/js/init.lua") then print("init.lua presente: rode os casos pelo runner") end
print(("%d/%d ok"):format(total - fails, total))
if fails > 0 then os.exit(1) end
print("LIB OK")
