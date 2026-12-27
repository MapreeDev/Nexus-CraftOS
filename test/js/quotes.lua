-- typographic characters must not turn into syntax (react.dev: the page JSON and the scripts were breaking)
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local W = dofile("src/nexus/webnet.lua")
local V = dofile("src/nexus/engine/value.lua")
assert(not W.decode("\226\128\156a\226\128\157 \226\128\152b\226\128\153 \226\128\185c\226\128\186"):find("[\"'<>]"), "curly quote became a syntax quote")
assert(V.show(W.decode("\226\128\156a\226\128\157 \226\128\152b\226\128\153 \226\128\185c\226\128\186")) == "\"a\" 'b' <c>", "still readable on screen")
assert(V.show(W.entities("&#8220;x&#8217;")) == "\"x'")
local page = [[<title>t</title><body class=x>
<p id=attr title="diz “oi” ‹b›">atributo</p><p>texto “curvo” ’s</p>
<script id=D type="application/json">{"a":"How to “lift state up” to","b":"it’s caf\u00e9 é"}</script>
<p id=o1>-</p><p id=o2>-</p><p id=o3>-</p><p id=o4>-</p>
<input id=i value="v“1”">
<script>
var s = 'don’t “stop” é”'
document.getElementById('o1').textContent = 'um ' + s
var d = JSON.parse(document.getElementById('D').textContent)
document.getElementById('o2').textContent = 'dois ' + d.a + ' ' + d.b
document.getElementById('o3').textContent = 'tres ' + ['“', '\u201c', String.fromCharCode(8220), JSON.parse('"\\u201c"')].every(x => x === '“') + /[\u2018-\u201d]/.test(s) + /[“”]/.test('"') + 'ação'.length
document.getElementById('o1').textContent += ' / ' + [/[\u00e0-\u00ff]/.test('é'), /^[\u0020-\uffff]+$/.test(s), /[\u0100-\uffff]/.test('abc'), /\u00e9/.test('é'), 'a–b'.length].join()
document.getElementById('o4').innerHTML = '<b title="x“y”z">quatro “ok”</b>'
</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 80, 30
local start = os.clock()
function IDLE() if #Q > 0 then return table.remove(Q, 1) end if os.clock() - start < 0.5 then return {"nada"} end return nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
local t = {}
for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
t = table.concat(t, "\n")
for _, w in ipairs{"atributo", 'texto "curvo" \'s', "um don't \"stop\" \233\" / true,true,false,true,3", 'dois How to "lift state up" to it\'s caf\233 \233', "tres truetruefalse4", 'quatro "ok"', 'v"1"'} do
  assert(t:find(w, 1, true), "falhou: " .. w .. "\n" .. t)
end
print("QUOTES OK")
