-- big script: the lexer does not keep function bodies (reads them again on the first call), without changing anything
package.path = "./?.lua;" .. package.path
local ok, bit = pcall(require, "bit")
if ok then
  bit32 = bit32 or {}
  for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = bit32[k] or function(...) return bit[k](...) % 4294967296 end end
end
table.unpack = table.unpack or unpack
if jit then jit.off() end
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local function engine(strip)
  local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
  if strip then R.stripFrom, R.stripBody = 0, 4 end
  return R
end
local body = "var x = a + 1, y = '}', z = /}/, w = `}${a}`; if (x > 2) { return x * 2 } return [x, y, z.source, w].join() "
local src = "var fs = [function (a) {" .. body .. "}, a => {" .. body .. "}]; var o = { m(a) {" .. body .. "}, 2(a) {" .. body .. "} };\n"
local R = engine(true)
local whole, short = engine().lex(src).n, R.lex(src, nil, true).n
assert(short < whole / 2, "kept the body: " .. short .. " de " .. whole .. " tokens")
-- os mesmos programas, a mesma saida (inclusive linha e coluna dos erros)
local programs = {
  src .. "console.log(fs[0](1), fs[1](5), o.m(1), o[2](9))",
  "var f = function outer(n) { var total = 0;\n  function add(v) { total += v; return total }\n  for (var i = 0; i < n; i++) { add(i) }\n  return () => { var t = this; return add(0) + n } };\nconsole.log(f(5)())",
  "class K { #p = 2; get v() { return [1].map(function (q) { return q + 1 + this.base }, { base: 5 }) } m() { var self = this; return (function () { var a = 1, b = 2, c = 3; return self.#p + a + b + c })() } }\nconsole.log(new K().v[0], new K().m())",
  "var u = { f: function () {\n  var a = 1;\n  var b = a + 2;\n    a.none.x = b } };\nu.f()",
  "(function () { 'use strict'; var z = function () { var q = 1; q = q + 1; return this === undefined };\n console.log(z()) })()",
}
for l in io.popen("ls test/js/cases/*.js test/js/opt/*.js"):lines() do programs[#programs + 1] = read(l) end
for i, p in ipairs(programs) do
  local got = {}
  for k, strip in ipairs{false, true} do
    local R, out = engine(strip), {}
    R.log = function(_, t) out[#out + 1] = t end
    R.tz, R.now = 0, function() return 0 end
    local random = 0
    R.random = function() random = (random * 31 + 7) % 101 return random / 101 end
    local ran, e = R.run(p, "p.js")
    for _ = 1, 100 do
      R.jobs()
      if not (R.nextTimer and R.nextTimer()) then break end
      R.now = function() return 1e9 end
      R.runTimers()
    end
    if not ran then out[#out + 1] = "!! " .. tostring(e) end
    got[k] = table.concat(out, "\n")
  end
  assert(got[1] == got[2], "program " .. i .. " changed:\n--- whole\n" .. got[1]:sub(1, 600) .. "\n--- cut\n" .. got[2]:sub(1, 600))
end
print("STRIP OK " .. #programs)
