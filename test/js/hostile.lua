-- pagina hostil: laco longo dentro de um embutido cede o tempo ou para com erro, nunca passa dos 7 s do computador
package = package or {path = ""}
package.path = "./?.lua;" .. package.path
local ok, bit = pcall(require, "bit")
if ok then
  bit32 = bit32 or {}
  for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = bit32[k] or function(...) return bit[k](...) % 4294967296 end end
end
table.unpack = table.unpack or unpack
if jit then jit.off() end
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
local out, ticks = {}, 0
R.log = function(_, t) out[#out + 1] = t end
R.tick = function() ticks = ticks + 1 end
local function run(src)
  out, ticks = {}, 0
  local t = os.clock()
  local ran, e = R.run(src, "h.js")
  if os.getenv == nil then print(("%.2fs %d %s"):format(os.clock() - t, ticks, src:sub(1, 90))) end
  return ran and table.concat(out, "\n") or tostring(e), os.clock() - t, ticks
end
local BIG = "var a = new Array(1e9); "
for _, call in ipairs{"a.fill(0)", "a.indexOf(1)", "a.lastIndexOf(1)", "a.includes(1)", "a.reverse()", "a.sort()", "a.forEach(String)", "a.map(String)", "a.reduce(function(){}, 0)",
  "a.join()", "a.slice()", "a.concat([1])", "[...a]", "Array.from(a)", "a.find(x => x)", "a.flat()", "Array.prototype.some.call({length: 1e9}, x => x)", "a.splice(0, 1)", "a.shift()", "a.unshift(1)",
  "Object.keys(a)", "JSON.stringify(a)", "for (var k in a) {}", "Math.max.apply(null, a)", "Object.entries(a)", "a.toString()", "a.every(x => true)", "a.filter(x => x)"} do
  local got, took = run(BIG .. "try { " .. call .. " ; console.log('fim') } catch (e) { console.log(e.name) }")
  assert(took < 2, call .. " levou " .. took .. " s")
  assert(got == "RangeError" or got == "fim" or got:find("demorou", 1, true), call .. ": " .. got)
end
-- trabalho longo e legitimo cede o tempo no meio
for name, src in pairs{
  ["sort"] = "var a = []; for (var i = 0; i < 20000; i++) a.push((i * 7919) % 20000); a.sort((x, y) => x - y); a.sort(); console.log(a.length)",
  ["regex com retrocesso"] = "try { /(a+)+b/.test('a'.repeat(40)) } catch (e) { console.log(e.name) }",
  ["muitas buscas curtas"] = "console.log('a'.repeat(100000).replace(/a/g, 'b').length)",
  ["busca que nao casa"] = "console.log(/xyz/.test('a'.repeat(200000)))",
} do
  local before = run("1")
  local got, took, n = run(src)
  assert(took < 5, name .. " levou " .. took .. " s")
  assert(n > 2, name .. " nao cedeu: " .. n .. " " .. got)
end
print("HOSTILE OK")
