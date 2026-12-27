-- o script falhou e apagou a pagina: o navegador volta a pagina que o servidor mandou, sem script
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local WORDS = ("palavra "):rep(60)
local function site(js) return "<title>t</title><div id=root><h3>TITULO</h3><p>" .. WORDS .. "</p></div><script>" .. js .. "</script>" end
local cases = {
  -- troca tudo por um aviso, com erro: volta
  {"document.getElementById('root').innerHTML='<p>couldnt load</p>';setTimeout(function(){naoExiste()},1)", "palavra", "couldnt"},
  -- sem erro, a troca vale
  {"document.getElementById('root').innerHTML='<p>pronto</p>'", "pronto", "TITULO"},
  -- erro que nao estraga a pagina: o resto do script continua valendo
  {"document.querySelector('h3').textContent='TITULO novo';setTimeout(function(){naoExiste()},1)", "TITULO novo", "couldnt"},
}
MON = nil MONS.right = nil PC.w, PC.h = 60, 16
local i, gets = tonumber(arg[1]), 0
if not i then
  for k = 1, #cases do local r = os.execute((arg[-1] or "luajit") .. " test/js/fallback.lua " .. k) if r ~= 0 and r ~= true then os.exit(1) end end
  print("FALLBACK OK") return
end
http.get = function() gets = gets + 1 return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return site(cases[i][1]) end, getResponseCode = function() return 200 end, close = function() end} end
local start = os.clock()
function IDLE() if #Q > 0 then return table.remove(Q, 1) end if os.clock() - start < 0.8 then return {"nada"} end return nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
local t = {}
for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
t = table.concat(t, "\n")
assert(t:find(cases[i][2], 1, true) and not t:find(cases[i][3], 1, true), "falhou no caso " .. i .. ":\n" .. t)
assert(gets == 1, "falhou: baixou de novo")
