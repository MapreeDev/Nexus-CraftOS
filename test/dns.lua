-- DNS da rede do jogo (names.lua + os ganchos de net.lua): com o mod (nexus_dns) e sem ele (rednet)
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")

-- um programa hospedeiro: atende HTTP e WebSocket na porta e registra o nome
local function serve(C, name, port, tag)
  C.spawn(function()
    local net = assert(C.env.loadfile("/nexus/net.lua"))()
    C.host = net
    net.listen(port, function(req, reply) reply(200, {["x-host"] = req.headers.host or ""}, tag .. req.path) end)
    net.upgrade(port, function(conn) conn.on = {message = function(d) conn:send(tag .. ":" .. d) end} return true end)
    if name then net.names().register(name, port, function(code) C.reg = code or "ok" end) end
    net.run()
  end)
end
local function client(C)
  C.spawn(function() C.net = assert(C.env.loadfile("/nexus/net.lua"))() C.net.run() end)
end
local function after(W, ms) local t = W.now + ms W.run(ms) W.now = math.max(W.now, t) end
local function get(W, C, url, o)
  local out, host, computer = "sem resposta"
  o = o or {}
  o.url, o.timeout = url, 3
  C.net.request(o, function(err, _, h, body, from) out, host, computer = err or body, h and h["x-host"], from end)
  after(W, 4000)
  return out, host, computer
end
local function world(mod)
  local W, reg = S.world(), {}
  local function computer(id)
    local C = W.computer(id)
    if mod then C.env.nexus_dns = S.dns(reg, id) end
    return C
  end
  return W, computer, reg
end

for _, mod in ipairs{true, false} do
  local how = mod and "com o mod: " or "sem o mod: "
  local W, computer, reg = world(mod)
  local host, c, other = computer(4), computer(7), computer(9)
  serve(host, "zap", 8080, "quatro")
  client(c)
  after(W, 1500)
  S.eq(host.reg, "ok", how .. "registro")

  -- a porta do registro vale quando o endereco nao traz porta; Host mostra o nome
  local body, h, from = get(W, c, "http://ZAP.local/a")
  S.eq(body, "quatro/a", how .. "abre pelo nome")
  S.eq(h, "ZAP.local", how .. "cabecalho Host")
  S.eq(from, 4, how .. "de que computador veio")
  S.eq(get(W, c, "http://zap.local:8080/b"), "quatro/b", how .. "porta escrita")
  S.eq(get(W, c, "http://zap.local:81/b"), "ECONNREFUSED", how .. "porta escrita vale mais que a do registro")
  S.eq(get(W, c, "http://nada.local/"), "ENOTFOUND", how .. "nome que nao existe")
  S.eq(get(W, c, "http://a.b.local/"), "ENOTFOUND", how .. "nome invalido")

  -- no proprio computador, outro programa alcanca o nome sem a rede
  client(host)
  after(W, 100)
  S.eq(get(W, host, "http://zap.local/eu"), "quatro/eu", how .. "no mesmo computador")

  -- ws://
  local heard = {}
  local conn
  conn = c.net.connect("ws://zap.local/s", {}, {open = function() conn:send("oi") end,
    message = function(d) heard[#heard + 1] = d end, error = function(e) heard[#heard + 1] = "erro " .. e end})
  after(W, 2000)
  S.eq(table.concat(heard, ","), "quatro:oi", how .. "websocket pelo nome")
  conn:close(1000)
  heard = {}
  c.net.connect("ws://nada.local/", {}, {error = function(e) heard[#heard + 1] = e end})
  local early = c.net.connect("ws://zap.local/", {}, {open = function() heard[#heard + 1] = "abriu" end})
  early:close() -- antes de o nome ser resolvido
  after(W, 2000)
  S.eq(table.concat(heard, ","), "o nome nada.local nao existe na rede do jogo", how .. "websocket sem nome")

  -- o nome muda de dono: dentro do prazo do cache a resposta guardada e conferida quando o destino recusa
  S.eq(get(W, c, "http://zap.local/c"), "quatro/c", how .. "antes")
  host.host.close(8080)
  serve(other, "zap", 90, "nove")
  if mod then reg.zap = nil end
  after(W, 1500)
  S.eq(other.reg, "ok", how .. "novo dono")
  local t = W.now
  c.net.request({url = "http://zap.local/d", timeout = 3}, function(err, _, _, b) heard = err or b end)
  W.run(100)
  c.net.request({url = "http://zap.local/d2", timeout = 3}, function() end)
  after(W, 4000)
  S.eq(heard, "nove/d", how .. "destino recusou: consulta de novo")

  -- o cache vence: sem falha nenhuma, depois do prazo vale o registro novo
  if mod then
    S.eq(get(W, c, "http://zap.local/e"), "nove/e", how .. "cache")
    reg.zap = {name = "zap", id = 4, port = 8080, up = true}
    host.host.listen(8080, function(_, reply) reply(200, {}, "quatro de novo") end)
    local out
    c.net.request({url = "http://zap.local/", timeout = 3}, function(err, _, _, b) out = err or b end)
    after(W, 1000)
    S.eq(out, "nove/", how .. "cache ainda vale")
    after(W, 11000)
    S.eq(get(W, c, "http://zap.local/"), "quatro de novo", how .. "cache vencido")
    -- o computador sumiu: o tempo esgota e a consulta nova leva ao dono atual
    host.gone = true
    reg.zap = {name = "zap", id = 9, port = 90, up = true}
    local moved
    c.net.request({url = "http://zap.local/g", timeout = 3}, function(err, _, _, b) moved = err or b end)
    after(W, 8000)
    S.eq(moved, "nove/g", how .. "destino nao respondeu")
  end
end

-- com o mod: o nome e de quem registrou; fora do ar a posse fica
do
  local W, computer, reg = world(true)
  local a, b = computer(4), computer(9)
  serve(a, "zap", 80, "a")
  after(W, 500)
  serve(b, "zap", 81, "b")
  after(W, 500)
  S.eq(b.reg, "EEXIST", "nome ja tem dono")
  a.host.close(80)
  S.eq(reg.zap.up, false, "servidor fechado: fora do ar")
  S.eq(reg.zap.id, 4, "a posse fica")
  client(b)
  after(W, 100)
  S.eq(get(W, b, "http://zap.local/"), "ECONNREFUSED", "destino fora do ar")
  local why
  S.eq(b.net.names().unregister("zap"), "EACCES", "so o dono solta")
  S.eq(a.host.names().unregister("Zap.local"), nil, "o dono solta")
  S.eq(reg.zap, nil, "solto")
  a.host.names().register("pc3", 80, function(code) why = code end)
  after(W, 100)
  S.eq(why, "EINVAL", "pcN e reservado")
end

-- sem o mod: o remetente pode mentir sobre o nome
do
  local W, computer = world(false)
  local good, c, late = computer(4), computer(7), computer(9)
  serve(good, "zap", 80, "bom")
  client(c)
  after(W, 1500)
  S.eq(get(W, c, "http://zap.local/"), "bom/", "conhecido")
  S.eq(c.net.warning("http://zap.local/"), nil, "sem disputa")
  -- quem chega depois pela porta da frente e recusado
  serve(late, "zap", 80, "tarde")
  after(W, 1500)
  S.eq(late.reg, "EEXIST", "nome em uso na rede")
  -- o impostor responde mesmo assim, e antes: forja um rednet com o nome
  local forger = computer(2)
  serve(forger, nil, 80, "forjado")
  forger.spawn(function()
    forger.env.rednet.open("back")
    while true do
      local _, from, msg, proto = forger.env.os.pullEvent("rednet_message")
      if proto == "nxdns" and msg.t == "q" then
        forger.env.rednet.send(from, {v = 1, t = "a", id = msg.id, names = {{name = "zap", port = 80, id = 4}, {name = "<x>", port = 80}}}, "nxdns")
      end
    end
  end)
  after(W, 12000) -- o cache venceu
  S.eq(get(W, c, "http://zap.local/"), "bom/", "disputa: vale o ja conhecido")
  S.eq(c.net.warning("http://zap.local/x"), "zap.local: pc2 e pc4 respondem; usando pc4", "o usuario e avisado")
  -- forjado sem concorrencia: nada no rednet impede
  good.gone = true
  after(W, 12000)
  S.eq(get(W, c, "http://zap.local/"), "forjado/", "so o impostor responde")
  S.eq(c.net.warning("http://zap.local/"), "zap.local agora \233 pc2 (antes pc4)", "troca de dono avisada")
  -- quem fecha o programa deixa de responder
  local sites
  c.net.names().list(function(l) sites = l end)
  after(W, 1500)
  S.eq(sites and #sites, 1, "lista os que respondem, sem nomes invalidos")
  S.eq(sites and sites[1].id, 2, "o numero vem do remetente, nao da mensagem")
end
S.done("DNS")
