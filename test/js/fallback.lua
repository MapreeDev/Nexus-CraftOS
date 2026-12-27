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
  -- o texto continua no DOM, mas nada aparece: volta tambem
  {"document.body.style.display='none';setTimeout(function(){naoExiste()},1)", "palavra", "couldnt"},
  -- sem script (desligado ou porque falhou) vale o meta refresh do <noscript>, como no duckduckgo
  {"", "OUTRA pagina", "TITULO", nojs = true, gets = 2},
  {"document.getElementById('root').innerHTML='';setTimeout(function(){naoExiste()},1)", "OUTRA pagina", "TITULO", gets = 2},
  -- com o script funcionando o noscript nao vale
  {"", "TITULO", "OUTRA"},
}
local NOSCRIPT = [[<noscript><meta http-equiv="refresh" content="0; url=&quot;https://t.test/sem&quot;"/><style>body { display: none }</style></noscript>]]
MON = nil MONS.right = nil PC.w, PC.h = 60, 16
local i, gets = tonumber(arg[1]), 0
if not i then
  for k = 1, #cases do local r = os.execute((arg[-1] or "luajit") .. " test/js/fallback.lua " .. k) if r ~= 0 and r ~= true then os.exit(1) end end
  print("FALLBACK OK") return
end
if cases[i].nojs then settings.get = function(k, d) if k == "nexus.js" then return false end return d end end
http.get = function(o) gets = gets + 1
  local body = o.url:find("/sem") and "<p>OUTRA pagina</p>" or site(cases[i][1])
  if i > 4 and not o.url:find("/sem") then body = NOSCRIPT .. body end
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return body end, getResponseCode = function() return 200 end, close = function() end} end
local start = os.clock()
function IDLE() if #Q > 0 then return table.remove(Q, 1) end if os.clock() - start < 0.8 then return {"nada"} end return nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
local t = {}
for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
t = table.concat(t, "\n")
assert(t:find(cases[i][2], 1, true) and not t:find(cases[i][3], 1, true), "falhou no caso " .. i .. ":\n" .. t)
assert(gets == (cases[i].gets or 1), "falhou: caso " .. i .. " pediu " .. gets)
