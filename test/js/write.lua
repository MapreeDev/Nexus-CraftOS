-- o que o duckduckgo pede na carga: document.write (entra logo depois do script), link.relList.supports e replaceState com endereco que nao e http
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>W</title><body><p>antes</p><script>document.write('<p>escrito <b>um</b></p>'); document.writeln('<p>dois</p>')</script><p>depois</p>
<script>history.replaceState(null, '', 'about:blank')</script>
<script>var l = document.createElement('link'); if (!l.relList.supports('prefetch') || l.relList.supports('preload')) document.write('<p>relList errado</p>')</script>
<script>setTimeout(function(){ document.write('<p>tarde</p>') }, 10)</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end,
  getResponseCode = function() return 200 end, close = function() end} end
local log = ""
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log = s end end, close = function() end} end
MON = nil MONS.right = nil
local start = os.clock()
function IDLE() if #Q > 0 then return table.remove(Q, 1) end if os.clock() - start < 0.8 then return {"nada"} end return nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
local t = {}
for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
t = table.concat(t, "\n")
assert(t:find("antes.-escrito um.-dois.-depois"), "falhou: fora de ordem\n" .. t .. log)
-- depois da carga nao ha onde escrever: a pagina fica
assert(not t:find("tarde"), "falhou: escreveu depois da carga\n" .. t)
assert(not t:find("relList errado"), "falhou: relList\n" .. t)
assert(not log:find("error"), "falhou: " .. log)
print("WRITE OK")
