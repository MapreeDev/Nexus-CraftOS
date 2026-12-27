-- login de ponta a ponta contra um servidor de verdade (test/login/server.py): formulario com CSRF,
-- sessao, "lembrar" que sobrevive a fechar o navegador, sair, SPA por fetch, CORS e dados dos sites
_ENV = _ENV or _G
if jit then jit.off() end
local disk, open = {}, io.open
fs = {
  open = function(p, mode)
    if mode:find("r") then
      if not disk[p] then return nil end
      return {readAll = function() return disk[p] end, close = function() end}
    end
    local out = {}
    return {write = function(s) out[#out + 1] = s end, close = function() disk[p] = table.concat(out) end}
  end,
  delete = function(p) disk[p] = nil end,
  move = function(a, b) disk[b], disk[a] = disk[a], nil end,
}
dofile("test/sim.lua")

local tmp = "test/out/login"
os.execute("mkdir -p " .. tmp .. " && rm -f " .. tmp .. "/port && (python3 -I test/login/server.py " .. tmp .. "/port >" .. tmp .. "/server.log 2>&1 &)")
local port
for _ = 1, 100 do
  local f = open(tmp .. "/port")
  if f then port = f:read("*a") f:close() break end
  os.execute("sleep 0.1")
end
assert(port, "falhou: o servidor nao subiu")

-- o http do CC (test/login/client.py): https do navegador vai em http ao servidor local, cabecalhos repetidos juntos com virgula
local function call(o, method)
  local req = {method, o.url, o.redirect ~= false and "1" or "0"}
  for k, v in pairs(o.headers or {}) do req[#req + 1] = k .. ": " .. v end
  local f = open(tmp .. "/req", "wb") f:write(table.concat(req, "\n"), "\n\n", o.body or "") f:close()
  if os.execute("python3 -I test/login/client.py " .. port .. " " .. tmp .. "/req") ~= 0 then return nil, "sem resposta" end
  f = open(tmp .. "/req", "rb")
  local head, body = f:read("*a"):match("^(.-)\n\n(.*)$")
  f:close()
  local h, code = {}, tonumber(head:match("^%d+"))
  for k, v in head:gmatch("\n([%w%-]+): ([^\n]*)") do h[k] = h[k] and h[k] .. "," .. v or v end
  return {getResponseHeaders = function() return h end, readAll = function() return body end,
    getResponseCode = function() return code end, close = function() end}
end
local sockets = {}
http.get = function(o) return call(o, o.method or "GET") end
http.post = function(o) return call(o, "POST") end
http.request = function(o)
  if o.url:find("githubusercontent") then return false end
  local r = call(o, o.method or (o.body and "POST" or "GET"))
  local good = r and r.getResponseCode() < 400
  Q[#Q + 1] = {good and "http_success" or "http_failure", o.url, good and r or "erro", not good and r or nil}
  return true
end
http.websocketAsync = function(url, headers) sockets[#sockets + 1] = {url = url, headers = headers or {}} end

MON = nil MONS.right = nil PC.w, PC.h = 60, 24
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local function find(word)
  for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end
end
local function see(word) assert(find(word), "falhou: nao vi '" .. word .. "' em:\n" .. screen()) end
local function tap(word)
  see(word)
  local x, y = find(word)
  Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y}
end
local function typed(s) for c in s:gmatch(".") do Q[#Q + 1] = {"char", c} end end
local function key(k) Q[#Q + 1] = {"key", k} Q[#Q + 1] = {"key_up", k} end
local function visit(u) Q[#Q + 1] = {"mouse_click", 1, 10, 1} typed(u) key("enter") end

-- abre o navegador, roda os passos (cada um quando nada mais esta para acontecer) e fecha
local function browse(start, steps)
  Q, PC.rows = {}, {}
  local n, idle = 0, 0
  function IDLE()
    if #Q > 0 then return table.remove(Q, 1) end
    idle = idle + 1
    if idle < 30 then return {"nada"} end
    n, idle = n + 1, 0
    if not steps[n] then return nil end
    steps[n]()
    return table.remove(Q, 1) or {"nada"}
  end
  assert(loadfile("/nexus/web.lua"))(start)
  assert(n > #steps, "falhou: parou no passo " .. n)
end

local ok, err = pcall(function()
  browse("https://loja.test/login", {
    function() tap("Usuario") typed("ana") tap("Senha") typed("1234") tap("Lembrar") end,
    function() tap("Entrar ") end,
    function() see("Ola ana (sessao)") end,
  })
  local saved = assert(disk["/.nexus-dados"], "falhou: nada gravado")
  assert(saved:find("lembrar", 1, true), "falhou: o 'lembrar' nao foi para o disco")
  assert(not saved:find("s%-ana"), "falhou: cookie de sessao no disco")
  -- fechou e abriu: so o "lembrar" sobrou
  browse("https://loja.test/painel", {
    function() see("Ola ana (lembrado)") tap("Sair") end,
    function() see("Usuario") visit("loja.test/painel") end,
    function() see("Usuario") end,
  })
  assert(not disk["/.nexus-dados"]:find("lembrar", 1, true), "falhou: sair nao apagou do disco")

  -- SPA: fetch com cookie, localStorage, XHR com FormData, CORS e WebSocket
  browse("https://loja.test/spa", {
    function() see("spa fora") see("visto novo TypeError") tap("EntrarSPA") end,
    function() see("spa ana aninha") see("xhr multipart oculto") end,
  })
  local ws = assert(sockets[1], "falhou: sem websocket")
  assert(ws.headers.Origin == "https://loja.test", "falhou: Origin do websocket " .. tostring(ws.headers.Origin))
  assert((ws.headers.Cookie or ""):find("xsrf=x7", 1, true), "falhou: cookie do websocket")
  -- so o localStorage mudou: grava sem esperar o navegador fechar
  browse("https://loja.test/spa", {
    function() see("spa ana aninha") tap("spa ana") end,
    function() assert(disk["/.nexus-dados"]:find("escuro", 1, true), "falhou: localStorage so na memoria") end,
  })

  -- formularios: submit() e requestSubmit() do script, multipart e <base href>
  browse("https://loja.test/jsform", {
    function() tap("Enviar") end,
    function() see("recebi _csrf=abc extra=ok1") assert(not screen():find("botao"), "falhou: submit() nao leva botao") visit("loja.test/jsform") end,
    function() tap("Pedir") end,
    function() see("recebi _csrf=abc extra=ok1") visit("loja.test/multi") end,
    function() tap("Mandar") end,
    function() see("recebi multipart _csrf=abc nome=Jo\227o b=ok") visit("loja.test/base/") end,
    function() tap("SegueBase") end,
    function() see("alvo certo") end,
  })

  -- dados dos sites: lista, apaga um e esquece o login
  browse("https://loja.test/spa", {
    function() see("spa ana aninha") visit("local/dados") end,
    function() see("Dados dos sites") see("api.test") local x, y = find("loja.test  Apagar") assert(x, "falhou: loja.test nao listado")
      Q[#Q + 1] = {"mouse_click", 1, x + 12, y} Q[#Q + 1] = {"mouse_up", 1, x + 12, y} end,
    function() see("api.test") assert(not screen():find("loja.test  Apagar", 1, true), "falhou: continua listado:\n" .. screen()) visit("loja.test/spa") end,
    function() see("spa fora") end,
  })
  assert(not disk["/.nexus-dados"]:find("aninha", 1, true), "falhou: apagar nao tirou do disco")
end)
call({url = "http://loja.test/quit"}, "GET")
os.execute("rm -rf " .. tmp)
assert(ok, tostring(err) .. "\n" .. tostring(disk["/nexus/js.log"]))
print("LOGIN OK")
