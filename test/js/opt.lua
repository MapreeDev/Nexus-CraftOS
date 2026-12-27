-- the optimizer must not change behaviour: random programs (test/js/fuzz.js) against Node's output,
-- and the shape of the code it promises to generate
_ENV = _ENV or _G
if jit then jit.off() end
bit32 = bit32 or bit
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local function engine() return assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js") end
local failed = 0
local function check(ok, msg) if not ok then failed = failed + 1 print("failed: " .. msg) end end

for i = 1, 6 do
  local name = "test/js/opt/fuzz" .. i
  local R, out = engine(), {}
  R.log = function(_, text) out[#out + 1] = text end
  local ok, err = R.run(read(name .. ".js"), "fuzz" .. i .. ".js")
  if not ok then out[#out + 1] = "!! " .. tostring(err) end
  local got, want = table.concat(out, "\n") .. "\n", read(name .. ".out")
  -- Cobalt (the game's Lua) keeps whole numbers as integers: -0 does not exist there
  if 1 / (-1 / (1 / 0)) > 0 then want = want:gsub("%-0%f[^%d%.]", "0") end
  if got ~= want then
    local a, b = got:gmatch("[^\n]*"), want:gmatch("[^\n]*")
    local n = 0
    repeat n = n + 1 local x, y = a(), b() until x ~= y or not x
    a, b = got:gmatch("[^\n]*"), want:gmatch("[^\n]*")
    for _ = 1, n - 1 do a() b() end
    check(false, ("fuzz%d line %d: got %s, Node says %s"):format(i, n, tostring(a()), tostring(b())))
  end
end

-- the Lua generated for a source, already loaded
local function lua(src)
  local R, seen = engine(), {}
  R.compile(src, "t")
  for _, text in pairs(R.sources) do seen[#seen + 1] = text end
  return table.concat(seen, "\n")
end

-- printable text goes as is: "\097" for each letter quadrupled the generated Lua
local plain = "abc XYZ 019 []^_`{|}~ !#$%&'()*+,-./:;<=>?@"
check(lua("var s = '" .. plain:gsub("'", "\\'") .. "';"):find('"' .. plain .. '"', 1, true), "text escaped without need")

-- a function that may never run is not generated at load (V8: preparser): only on the first call
local later = lua("function soma(lista) { var t = 0; for (var i = 0; i < lista.length; i++) t += lista[i].preco; return t }")
check(not later:find("preco", 1, true), "function body generated before the call")

-- the common case (numbers) in the helpers of the generated code no longer calls any Lua function
local R = engine()
local function calls(f, ...)
  local n = 0
  debug.sethook(function() local i = debug.getinfo(2, "S") if i.what == "Lua" then n = n + 1 end end, "c")
  f(...)
  debug.sethook()
  return n
end
for _, op in ipairs{"SUB", "MUL", "DIV", "MOD", "ADD", "LT", "GT", "LE", "GE", "SHL", "SHR", "USHR", "BNOT"} do
  -- the bit32 borrowed from LuaJIT is Lua; in the game it is native
  local n = calls(R[op], 7, 3)
  local shim = (op == "SHL" or op == "SHR" or op == "USHR" or op == "BNOT") and debug.getinfo(bit32.lshift, "S").what == "Lua" and 1 or 0
  check(n == 1 + shim, op .. " made " .. n .. " calls")
end
local arr = R.ARR({[0] = 1, 2, length = 2})
check(calls(R.G, arr, 1) == 1 and calls(R.S, arr, 1, 5) == 1 and R.G(arr, 1) == 5, "array index goes through several functions")

-- the Math and text shortcuts only hold while nobody replaced the built-in
local function value(src) local ok, v = engine().run(src, "t") return ok and v or "!! " .. tostring(v) end
check(value("Math.floor = () => 'x'; (function () { let a = 1.5; return Math.floor(a) })()") == "x", "replaced Math.floor was ignored")
check(value("var M = Math; (function () { let a = 4; Math = { sqrt: () => 'y' }; var r = Math.sqrt(a); Math = M; return r + Math.sqrt(a) })()") == "y2", "replaced Math was ignored")
check(value("(function () { let a = -1.5; return [Math.floor(a), Math.ceil(a), Math.abs(a), Math.sqrt(a), Math.floor(1 / 0)].join() })()") == "-2,-1,1.5,NaN,Infinity", "built-in Math")
check(calls(R.P("abc", "charCodeAt")[true], "abc", 1) == 1, "charCodeAt goes through several functions")
check(value("['abc'.charCodeAt(), 'abc'.charCodeAt(1.5), 'abc'.charCodeAt('2'), 'abc'.charCodeAt(-1), 'abc'.charCodeAt(9)].join()") == "97,98,99,NaN,NaN", "charCodeAt")
check(value("String.prototype.charCodeAt.call(123, 0)") == 49, "charCodeAt with numeric this")

-- a parameter of a deferred function hides the outer name: the outer variable stays local and numeric
local outer = lua("let e = 1; let t = 2; function f(e, ...t) { var x = e + 1; return e + x + t.length + e + x + e } e + t + f(1)")
check(not outer:find("B%d%.j_"), "variable became a table field because of a same-named parameter")
check(value("(function () { let e = 10; function f(e, a = e) { var x = e + 1; return e + x + a + e + x + e } return e + f(1) })()") == 18, "parameter with default")

-- the type guard must not evaluate a target that goes through a getter twice
check(value("var n = 0; var o = { get d() { n++; return { v: [7], w: 1 } } }; (function () { var p = o; var i = 0; var r = p.d.w + p.d.v[i]; return r + ':' + n })()") == "8:2", "getter in the middle of the chain called twice")
check(value("class A { constructor() { this.n = 0 } get d() { this.n++; return [5] } f() { var i = 0; return this.d[i] + this.d.length + ':' + this.n } } new A().f()") == "6:2", "this getter called twice")

print(failed == 0 and "OPT OK" or "OPT failures: " .. failed)
