-- TextEncoder/TextDecoder em UTF-8 de verdade: o Next.js mede blocos de texto em bytes ("2f:Tb07,...")
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>t</title><p id=o>-</p><script>
var s = 'ação — “fim”… é • 5\u00a0€ 😀', r = [];
var b = new TextEncoder().encode(s);
r.push(b.length, new TextDecoder().decode(b) === s);
var d = new TextDecoder(), t = ''; for (var i = 0; i < b.length; i++) t += d.decode(b.slice(i, i + 1), {stream: true}); t += d.decode();
r.push(t === s, new Blob(['é—']).size);
document.getElementById('o').textContent = 'antes ' + r.join();
new Response('é—“').arrayBuffer().then(function(a){ r.push(a.byteLength); return new Blob(['ção', new Uint8Array([195, 169])]).text() })
  .then(function(x){ r.push(x === 'çãoé'); document.getElementById('o').textContent = 'fim ' + r.join() })
</script><p>a — b… 5&nbsp;€</p>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 60, 12
local start = os.clock()
function IDLE() if #Q > 0 then return table.remove(Q, 1) end if os.clock() - start < 0.6 then return {"nada"} end return nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
local t = {}
for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
t = table.concat(t, "\n")
assert(t:find("fim 42,true,true,5,8,true", 1, true), "falhou: " .. t)
assert(t:find("a - b... 5\160EUR", 1, true), "falhou: na tela: " .. t)
print("UTF8 OK")
