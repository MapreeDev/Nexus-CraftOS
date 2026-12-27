-- disco cheio: o registro de tempos nao grava, mas o navegador segue de pe e mostra a imagem
if jit then jit.off() end
dofile("test/sim.lua")
local body = {
  ["https://t.test/"] = "<title>t</title><style>body{margin:0;background:#fff}img{display:block;width:96px;height:96px}</style><img src=b.svg><p>fim da pagina",
  ["https://t.test/b.svg"] = '<svg viewBox="0 0 10 10"><rect width="10" height="10" fill="#0000ff"/></svg>',
}
local function answer(u) return {getResponseHeaders = function() return {["Content-Type"] = u:find("svg") and "image/svg+xml" or "text/html"} end,
  readAll = function() return body[u] end, getResponseCode = function() return 200 end, close = function() end} end
http.get = function(o) return answer(o.url) end
http.request = function(o) Q[#Q + 1] = {"http_success", o.url, answer(o.url)} return true end
local tried, open = false, fs.open
fs.open = function(p, mode)
  if mode ~= "w" then return open(p, mode) end
  return {write = function() tried = true error("/nexus/tempos.log: Out of space", 0) end, close = function() end}
end
MON = nil MONS.right = nil PC.w, PC.h = 40, 30
local saved = false
settings.set = function() end
settings.save = function() saved = true error("Out of space", 0) end
local start, zoomed = os.clock(), false
function IDLE()
  if os.clock() - start < 0.6 then return {"nada"} end
  if not zoomed then zoomed = true Q[#Q + 1] = {"key", "equals"} return {"key", "leftCtrl"} end
  if os.clock() - start < 1.2 then return table.remove(Q, 1) or {"nada"} end
  return nil
end
local ok, err = pcall(assert(loadfile("/nexus/web.lua")), "https://t.test/")
assert(tried and saved, "falhou: o teste nao chegou a gravar")
assert(ok, "falhou: o disco cheio derrubou o navegador: " .. tostring(err))
print("FULLDISK OK")
