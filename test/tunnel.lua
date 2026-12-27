-- src/nexus/tunnel.lua contra um relay de mentira, pelos dois caminhos: mod e HTTP
dofile("test/env.lua")
local Q, seq = {}, 0
os.pullEvent = coroutine.yield
os.getComputerID = function() return 7 end
sleep = function() end
unpack = table.unpack or unpack
local printed = {}
local say = print
print = function(s) printed[#printed + 1] = s end

local function check(ok, what) if not ok then error("falhou: " .. tostring(what), 2) end end
local function load() return assert(loadfile("src/nexus/tunnel.lua"))() end
-- roda f como o parallel: cada evento da fila acorda a rotina; o resultado diz se ela terminou
local function start(f)
  local co = coroutine.create(f)
  local function step(...)
    local ok, err = coroutine.resume(co, ...)
    if not ok then error(err, 0) end
  end
  step()
  return function()
    while Q[1] and coroutine.status(co) ~= "dead" do step(unpack(table.remove(Q, 1))) end
    return coroutine.status(co) == "dead"
  end
end

-- relay de mentira pelo global do mod
local sent = {}
nexus_tunnel = {request = function(path, body)
  seq = seq + 1
  sent[#sent + 1] = {id = seq, path = path, body = body}
  return seq
end}
local function take(kind)
  for i, s in ipairs(sent) do
    if s.path:find("/tunnel/" .. kind, 1, true) then return table.remove(sent, i) end
  end
end
local function answer(kind, status, body)
  local s = assert(take(kind), "sem pedido " .. kind)
  Q[#Q + 1] = {"nexus_tunnel_response", s.id, status, body}
  return s
end

-- abrir com recusa: nil e uma linha, em Latin-1
local got
local run = start(function() got = {load().open{port = 80, onRequest = function() end}} end)
Q[#Q + 1] = {"nexus_tunnel_response", 999, 200, "outro"} -- evento que nao e nosso
answer("open", 403, "t\195\186nel desligado")
check(run() and got[1] == nil and got[2] == "t\250nel desligado", got and got[2])

-- abrir, atender, responder depois
local seen, replies, t = {}, {}, nil
run = start(function()
  t = assert(load().open{port = 3000, onRequest = function(req, reply)
    seen[#seen + 1] = req
    replies[#replies + 1] = reply
    if req.path == "/erro" then error("quebrou") end
    if req.path == "/fim" then reply{body = "tchau"} t.close() end
  end})
  t.run()
end)
local o = answer("open", 200, "abc123 https://nome.trycloudflare.com")
check(o.path == "/tunnel/open?p=3000", o.path)
run()
check(t.url == "https://nome.trycloudflare.com", t.url)

answer("next", 200, "1\nPOST\n/a?b=1\nhost: h\nx-vazio: \n\nco\0rpo\n\nfim")
run()
local r = seen[1]
check(r.method == "POST" and r.path == "/a?b=1" and r.headers.host == "h" and r.headers["x-vazio"] == "" and r.body == "co\0rpo\n\nfim", r.body)
check(take("reply") == nil, "respondeu sozinho")
answer("next", 204, "") -- continua perguntando enquanto a resposta nao vem
run()
replies[1]{status = 201, headers = {["content-type"] = "text/x", ["set-cookie"] = {"a=1", "b=2"}, ["x-mau"] = "a\r\nX: 1", ["y\nz"] = "1"}, body = "ok\n"}
replies[1]{body = "de novo"}
local p = take("reply")
local first = p.id
check(p.path == "/tunnel/reply?k=abc123&r=1&s=201", p.path)
check(take("reply") == nil, "respondeu duas vezes")
local head, body = p.body:match("^(.-\n)\n(.*)$")
check(body == "ok\n" and head:find("content-type: text/x\n", 1, true) and head:find("set-cookie: a=1\n", 1, true)
  and head:find("set-cookie: b=2\n", 1, true) and not head:find("x-mau") and not head:find("z: 1"), p.body)

answer("next", 200, "2\nGET\n/erro\n\n")
run()
p = take("reply")
check(p.path == "/tunnel/reply?k=abc123&r=2&s=500", p.path)
check(printed[#printed]:find("quebrou"), "erro do onRequest sumiu")
-- o relay confirma as duas respostas
Q[#Q + 1] = {"nexus_tunnel_response", p.id, 200, "ok"}
Q[#Q + 1] = {"nexus_tunnel_response", first, 404, "vencido"}
run()

-- close com resposta a caminho: so fecha depois dela (por HTTP os dois pedidos podem se cruzar)
answer("next", 200, "3\nGET\n/fim\n\n")
run()
check(take("close") == nil, "fechou antes da resposta chegar")
local n = take("reply")
check(n.path:find("s=200", 1, true) and n.body == "\ntchau", n.body)
check(take("next") == nil, "perguntou depois de fechar")
Q[#Q + 1] = {"nexus_tunnel_response", n.id, 200, "ok"}
run()
check(take("close").path == "/tunnel/close?k=abc123", "sem close")
check(run(), "run nao voltou depois do close")

-- o relay fecha (computador sumiu, cloudflared caiu): run volta
sent = {}
run = start(function() assert(load().open{port = 1, onRequest = function() end}).run() end)
answer("open", 200, "ab https://u")
run()
answer("next", 410, "fechado")
check(run(), "410 nao encerrou")

-- cabecalho sem nome vindo de fora nao derruba o tunel
sent = {}
local asked
run = start(function() assert(load().open{port = 1, onRequest = function(req) asked = req end}).run() end)
answer("open", 200, "ab https://u")
run()
answer("next", 200, "1\nGET\n/\n: x\nhost: h\n\n")
run()
check(asked and asked.headers.host == "h", "o pedido nao chegou")

-- close de outra rotina, sem resposta pendente
sent = {}
run = start(function() t = assert(load().open{port = 1, onRequest = function() end}) t.run() end)
answer("open", 200, "ab https://u")
run()
t.close()
t.close()
check(take("close") and not take("close"), "um close so")
answer("next", 410, "fechado")
check(run(), "run preso")

-- sem o mod: nexus.tv por HTTP, com o id do computador e endereco unico por pedido
nexus_tunnel = nil
local reqs, configured = {}, "http://relay:1"
settings = {get = function() return configured end}
http = {request = function(o) reqs[#reqs + 1] = o end, get = function() return nil, "Unknown host" end}
local function handle(status, text, closed)
  return {getResponseCode = function() return status end, readAll = function() return text end,
    close = function() if closed then closed[1] = true end end}
end
run = start(function()
  t = assert(load().open{port = 3000, onRequest = function(_, reply) reply{body = "x"} end})
  t.run()
end)
check(reqs[1].url:find("^http://relay:1/tunnel/open%?p=3000&id=7&n=%d+$") and reqs[1].method == "POST" and reqs[1].binary, reqs[1].url)
local other = {false}
Q[#Q + 1] = {"http_success", "http://relay:1/home", handle(200, "", other)}
Q[#Q + 1] = {"http_success", reqs[1].url, handle(200, "ab https://u")}
run()
check(not other[1] and t.url == "https://u", "mexeu na resposta de outro")
check(reqs[2].method == "GET" and not reqs[2].body and reqs[2].url:find("/tunnel/next?k=ab&id=7&n=", 1, true), reqs[2].url)
Q[#Q + 1] = {"http_success", reqs[2].url, handle(200, "1\nGET\n/\n\n")}
run()
check(reqs[3].method == "POST" and reqs[3].body == "\nx" and reqs[3].url:find("s=200&id=7", 1, true), reqs[3].url)
check(reqs[4].url ~= reqs[2].url, "enderecos repetidos")
-- relay fora do ar: tenta algumas vezes e desiste
local done, last = run(), 4
while not done and #reqs < 20 do
  Q[#Q + 1] = {"http_failure", reqs[last].url, "Could not connect"}
  done, last = run(), #reqs
end
check(done and #reqs <= 9, "nao desistiu: " .. #reqs)
-- recusa por HTTP chega como falha com resposta
got = nil
run = start(function() got = {load().open{port = 1, onRequest = function() end}} end)
Q[#Q + 1] = {"http_failure", reqs[#reqs].url, "HTTP 429", handle(429, "limite")}
check(run() and got[2] == "limite", got and got[2])
-- sem relay nenhum
configured = nil
got = {load().open{port = 1, onRequest = function() end}}
check(got[1] == nil and got[2]:find("nexus%-relay") and not got[2]:find("\n"), got[2])

say("OK")
