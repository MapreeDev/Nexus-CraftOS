-- teste da lib2 chamando direto por Lua: luajit test/js/lib2.lua
package.path = "src/nexus/js/?.lua;" .. package.path
bit32 = bit32 or (function()
  local b = require("bit")
  local function u(x) return x % 4294967296 end
  return {band = function(x, y) return u(b.band(x, y)) end, bor = function(x, y) return u(b.bor(x, y)) end,
    bxor = function(x, y) return u(b.bxor(x, y)) end, bnot = function(x) return u(b.bnot(x)) end,
    lshift = function(x, n) return u(b.lshift(x, n)) end, rshift = function(x, n) return u(b.rshift(x, n)) end,
    arshift = function(x, n) return u(b.arshift(x, n)) end}
end)()
local R = {chunkNames = {}}
require("core")(R)
local ok, lib = pcall(require, "lib")
if ok then lib(R) else
  R.ObjectProto = setmetatable({}, {__newindex = R.newkey})
  R.objectMT = R.instmt(R.ObjectProto)
  local ArrayProto = R.newobj(R.ObjectProto)
  R.ArrayProto, R.arrayMT = ArrayProto, R.arrmt(ArrayProto)
  R.StringProto, R.NumberProto, R.BooleanProto = R.newobj(R.ObjectProto), R.newobj(R.ObjectProto), R.newobj(R.ObjectProto)
  R.errorProtos = {Error = R.newobj(R.ObjectProto)}
  R.symIterator = setmetatable({}, {sym = true})
  R.hidden(ArrayProto, "join", R.FN(function(this, s)
    local t = {} for i = 0, this.length - 1 do t[#t + 1] = R.TOS(this[i]) end return table.concat(t, s or ",")
  end))
  R.inspect = function(v) return R.TOS(v) end
  R.global = R.newobj(R.ObjectProto)
end
local clock = 0
R.now = function() return clock end
require("lib2")(R)

local G, call = R.G, R.call
local g = R.global
local logs = {}
R.log = function(_, t) logs[#logs + 1] = t end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " esperado " .. tostring(b) .. ", veio " .. tostring(a), 2) end end
local function m(o, name, ...) return call(G(o, name), o, ...) end
local function new(name, ...) return R.NEW(G(g, name), ...) end
local function fn(f) return R.FN(function(_, ...) return f(...) end) end

-- regex
local function S(s, name, ...) return call(R.StringProto[name], s, ...) end
local d = m(R.regex("(\\d{4})-(\\d\\d)", ""), "exec", "x 2024-03!")
eq(d[0], "2024-03") eq(d[2], "03") eq(d.index, 2)
eq(S("a1b2", "replace", R.regex("([a-z])(\\d)", "g"), "$2$1"), "1a2b")
eq(S("aaa", "replace", R.regex("a", ""), "$&$&"), "aaaa")
eq(S("ab", "replace", R.regex("(?<l>a)", ""), "[$<l>]"), "[a]b")
eq(S("a1b2", "replace", R.regex("\\d", "g"), fn(function(x) return x * 2 end)), "a2b4")
eq(m(S("a, b,c ,d", "split", R.regex("\\s*,\\s*", "")), "join", "|"), "a|b|c|d")
eq(m(S("abc", "split", R.regex("(b)", "")), "join", "|"), "a|b|c")
eq(S("aaa", "split", R.regex("a*?", "")).length, 3)
eq(S("price: $42", "match", R.regex("(?<=\\$)\\d+", ""))[0], "42")
eq(m(R.regex("^(?:(\\w)\\1)+$", ""), "test", "aabb"), true)
eq(m(R.regex("(a+)+b", ""), "test", "aaac"), false)
eq(m(R.regex("^b$", "m"), "test", "a\nb\nc"), true)
eq(S(("x"):rep(20000), "match", R.regex("^.*$", ""))[0]:len(), 20000)
eq(S(("ab"):rep(3000), "match", R.regex("^(?:ab)*$", ""))[0]:len(), 6000)

-- promise, async, timers
local out = {}
local function push(x) out[#out + 1] = tostring(x) end
m(m(G(g, "Promise"), "resolve", 1), "then", fn(push))
call(G(g, "setTimeout"), nil, fn(function() push("t10") end), 10)
call(G(g, "setTimeout"), nil, fn(function() error("boom") end), 0)
R.async(function() local v = R.await(2) push("a" .. v) end)
m(G(g, "Promise"), "all", R.newarr({1, m(G(g, "Promise"), "resolve", 2)}))
R.jobs()
eq(table.concat(out, ","), "1,a2")
R.runTimers() eq(R.nextTimer(), 10) clock = 10 R.runTimers() eq(R.nextTimer(), nil)
eq(out[3], "t10") eq(logs[1]:find("boom") ~= nil, true)
m(G(g, "Promise"), "reject", "x") R.jobs()
eq(logs[2], "Uncaught (in promise) x")

-- date
local D = new("Date", 2024, 0, 15, 10, 30, 45, 123)
eq(m(D, "toISOString"), "2024-01-15T10:30:45.123Z") eq(m(D, "getDay"), 1)
m(D, "setMonth", 13) eq(m(D, "getFullYear"), 2025) eq(m(D, "getMonth"), 1)
eq(m(new("Date", "2024-03-01T00:00:00Z"), "valueOf"), 1709251200000)
eq(m(new("Date", 0), "toDateString"), "Thu Jan 01 1970")

-- typed arrays
local buf = new("ArrayBuffer", 16)
local u8, i32, f32 = new("Uint8Array", buf), new("Int32Array", buf, 0, 2), new("Float32Array", buf, 8)
i32[0] = -2 eq(u8[0], 254) eq(u8[3], 255) eq(f32.length, 2)
f32[0] = 1.5 eq(f32[0], 1.5) eq(u8[10], 192) eq(u8[11], 63)
local f64 = new("Float64Array", R.newarr({1.25, -0.1})) eq(f64[1], -0.1)
eq(m(new("Uint8Array", R.newarr({300, -1, 3.7})), "join"), "44,255,3")

-- proxy e reflect
local t = R.newobj(R.ObjectProto) t.a = 1
local h = R.newobj(R.ObjectProto)
h.get = fn(function(o, k) return o[k] * 10 end)
local p = new("Proxy", t, h)
eq(p.a, 10) p.b = 5 eq(t.b, 5) eq(R.HAS(p, "a"), true)
eq(m(G(g, "Reflect"), "ownKeys", t).length, 2)
print("lib2 ok")
-- casos extras de regex
eq(S("$4 5", "match", R.regex("(?<!\\$)\\b\\d+", ""))[0], "5")
eq(S("12abc3", "match", R.regex("\\p{L}+", "u"))[0], "abc")
local y = R.regex("b", "y") y.lastIndex = 1
eq(m(y, "test", "abc"), true) eq(y.lastIndex, 2) eq(m(y, "test", "abc"), false)
eq(table.concat({m(R.regex("(a|ab)(c|bcd)(d*)", ""), "exec", "abcd")[2]}), "bcd")
eq(S("aBc", "replace", R.regex("b", "i"), fn(function(x, off, str) return x .. ":" .. off .. ":" .. str end)), "aB:1:aBcc")
eq(S("abc", "search", R.regex("c", "")), 2)
eq(m(new("RegExp", "a.c", "gi"), "toString"), "/a.c/gi")
print("lib2 regex ok")
-- ponte com o gerador de codigo
local got
local af = R.AFN(function(this, x) return R.AW(x) + 1 end)
m(af(nil, 1), "then", fn(function(v) got = v end))
local ag = R.AGF(function() coroutine.yield(R.AW(7)) end)(nil)
local y1
m(m(ag, "next"), "then", fn(function(r) y1 = r.value end))
R.jobs()
eq(got, 2) eq(y1, 7) eq(R.RX("a", "g").global, true)
print("lib2 async ok")
print("LIB2 OK")
