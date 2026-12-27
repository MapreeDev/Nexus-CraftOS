-- rede do jogo verificada: chave combinada pelo bilhete, mensagens com MAC, e um computador hostil no meio
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local eq, has = S.eq, S.has

local SERVER = [[
const http = require('http'), { WebSocketServer } = require('ws');
const who = req => req.socket.player ? req.socket.player.name + '/' + req.socket.player.uuid : 'anonimo';
let hits = 0;
const server = http.createServer((req, res) => { hits++; let b = ''; req.on('data', d => b += d); req.on('end', () => res.end(who(req) + ' ' + hits + ' ' + b)) });
new WebSocketServer({ server }).on('connection', (s, req) => { s.send(who(req)); s.on('message', m => s.send('eco ' + m)) });
server.listen(80);
]]

-- o servidor do jogo de mentira: bilhetes de uso unico, so no computador de destino
local function game()
  local pending, n, G = {}, 0, {challenges = {}, away = {}}
  function G.api(id)
    return {
      ticket = function(server, challenge)
        if G.away[id] then return nil, "ninguem na tela" end
        assert(#challenge <= 64, "desafio grande")
        n = n + 1
        local token = ("t%031d"):format(n * 7919 + id)
        pending[token] = {client = id, server = server, challenge = challenge}
        G.challenges[#G.challenges + 1] = challenge
        return token
      end,
      redeem = function(token)
        local p = pending[token]
        if not p or p.server ~= id then return nil, "bilhete invalido ou vencido" end
        pending[token] = nil
        return {uuid = "u" .. p.client, name = "Ana" .. p.client, from = p.client, challenge = p.challenge}
      end,
      watch = function() end, using = function() return {} end, list = function() return {} end,
    }
  end
  return G
end

-- servidor pc1, cliente pc2 (net.lua, como o navegador usa), intruso pc3
local function scene(o)
  o = o or {}
  local W, G = S.world(), game()
  local srv = W.computer(1, {files = {["/s.js"] = SERVER}})
  local cli = W.computer(2)
  local bad = W.computer(3)
  if not o.plainServer then srv.env.nexus_players = G.api(1) end
  if not o.plainClient then cli.env.nexus_players = G.api(2) end
  bad.env.nexus_players = G.api(3)
  local wire = {}
  W.drop = function(from, to, msg)
    wire[#wire + 1] = {from = from, to = to, msg = msg}
    return W.hook and W.hook(from, to, msg)
  end
  srv.node("/s.js")
  local net = assert(cli.env.loadfile("/nexus/net.lua"))()
  cli.spawn(net.run)
  local C = {W = W, G = G, srv = srv, cli = cli, bad = bad, wire = wire, net = net}
  -- roda f no cliente ate terminar
  function C.run(f)
    local out
    cli.spawn(function() out = {f()} end)
    W.run(8000)
    assert(out, "o cliente nao terminou")
    return (table.unpack or unpack)(out)
  end
  function C.verify() return C.run(function() return net.verify(1, cli.env.nexus_players) end) end
  function C.get(body)
    return C.run(function()
      net.request({url = "http://pc1/x", body = body, timeout = 3}, function(err, status, _, data) cli.env.os.queueEvent("got", err or data) end)
      local _, v = cli.env.os.pullEvent("got")
      return v
    end)
  end
  -- WebSocket: devolve a conexao e o que chegou
  function C.open()
    local got = {}
    local conn = C.run(function()
      return net.connect("ws://pc1/", {}, {message = function(d) got[#got + 1] = d end, close = function(code) got[#got + 1] = "fechou " .. code end})
    end)
    return conn, got
  end
  function C.say(conn, text) C.run(function() conn:send(text) end) end
  -- o intruso entrega ao pc "to" uma mensagem dizendo vir de "as"
  function C.forge(as, to, msg) (to == 1 and srv or cli).push("rednet_message", as, msg, "nxh1") W.run(3000) end
  W.run(2000)
  return C
end

-- sem verificar, segue como hoje
local C = scene()
eq(C.get("a"), "anonimo 1 a", "http sem verificacao")
local conn, got = C.open()
eq(got[1], "anonimo", "ws sem verificacao")
eq(C.net.verified(1), false, "sem verificacao ainda")

-- verificada: o servidor sabe quem e, e as respostas sao conferidas
eq(C.verify(), true, "verificou")
eq(C.net.verified(1), true, "fica verificado")
eq(C.get("b"), "Ana2/u2 2 b", "http verificado")
eq(C.get(string.rep("z", 20000)), "Ana2/u2 3 " .. string.rep("z", 20000), "http verificado em pedacos")
local vconn, vgot = C.open()
eq(vgot[1], "Ana2/u2", "ws verificado")
C.say(vconn, "oi") C.say(vconn, string.rep("w", 20000))
eq(vgot[2], "eco oi", "ws vai e volta")
eq(vgot[3], "eco " .. string.rep("w", 20000), "ws em pedacos")
C.say(conn, "velha") eq(got[#got], "eco velha", "a conexao aberta antes segue, sem verificacao")

-- a chave nunca passa pelo rednet
local key
for _, c in ipairs(C.G.challenges) do if c:find("^nx1") then key = c end end
assert(key, "falhou: sem chave no bilhete")
local function flat(v) if type(v) ~= "table" then return tostring(v) end local t = {} for k, x in pairs(v) do t[#t + 1] = tostring(k) .. flat(x) end return table.concat(t) end
for _, w in ipairs(C.wire) do assert(not flat(w.msg):find(key:sub(4, 40), 1, true), "falhou: a chave passou pelo rednet") end

-- repeticao: o que foi capturado e mandado de novo nao roda outra vez
local captured = {}
for _, w in ipairs(C.wire) do captured[#captured + 1] = w end
for _, w in ipairs(captured) do if w.from == 2 and w.to == 1 and w.msg.mac and (w.msg.kind == "q" or w.msg.kind == "h") then C.forge(2, 1, w.msg) end end
C.W.run(3000)
eq(C.get("c"), "Ana2/u2 4 c", "pedido repetido nao roda de novo")

-- forjado sem MAC na conexao verificada: ignorado nos dois sentidos
local open
for _, w in ipairs(captured) do if w.msg.kind == "w" and w.msg.t == "o" and w.msg.mac then open = w.msg end end
assert(open, "falhou: abertura sem MAC")
local before = #vgot
C.forge(1, 2, {v = 1, kind = "w", t = "d", id = open.id, s = "s", seq = 4, bin = false, last = true, data = "falso"})
C.forge(1, 2, {v = 1, kind = "w", t = "r", id = open.id, s = "s", code = "ECONNRESET"})
eq(#vgot, before, "quadro e reset forjados ignorados")
C.say(vconn, "ainda") eq(vgot[#vgot], "eco ainda", "conexao segue")
-- alterado no caminho: descartado, e o reenvio entrega o certo
local once = false
C.W.hook = function(from, to, msg)
  if not once and from == 1 and msg.kind == "w" and msg.t == "d" then once = true msg.data = "eco trocado" end
end
C.say(vconn, "certo")
C.W.run(8000)
eq(once, true, "o teste alterou")
eq(vgot[#vgot], "eco certo", "quadro alterado nao entra")
C.W.hook = function(from, to, msg) if from == 1 and msg.kind == "s" then msg.data = "pagina trocada" end end
eq(C.get("d"), "ETIMEDOUT", "resposta alterada nao entra")
C.W.hook = nil

-- o servidor reiniciou e perdeu a chave: a conexao cai e o estado passa a nao verificado, sem travar
C.srv.env.__nexus_sessions[2] = nil
eq(C.get("e"), "EAUTH", "sessao perdida")
eq(C.net.verified(1), false, "deixa de dizer que e verificado")
has(C.get("f"), "anonimo", "depois segue sem verificacao")

-- intruso respondendo pelo servidor (homem no meio): nao consegue o MAC, e o cliente nao verifica
C = scene()
C.W.hook = function(from, to, msg)
  if from == 2 and msg.kind == "h" then
    C.cli.push("rednet_message", 1, {v = 1, kind = "h", t = "ok", mac = string.rep("0", 64)}, "nxh1")
    return true -- a mensagem verdadeira nunca chega ao servidor
  end
end
eq(C.verify(), nil, "intruso nao verifica")
eq(C.net.verified(1), false, "nao verificado")
C.W.hook = nil
eq(C.verify(), true, "sem o intruso verifica")
-- o intruso com o bilhete dele nao vira o pc2
C = scene()
eq(C.verify(), true, "pc2 verificado")
local token = C.bad.env.nexus_players.ticket(1, "nx1" .. string.rep("a", 61))
C.forge(2, 1, {v = 1, kind = "h", t = "hi", ticket = token, mac = string.rep("0", 64)})
eq(C.get("g"), "Ana2/u2 1 g", "a sessao do pc2 nao muda")

-- sem o mod de um lado: tudo funciona como antes, e nunca diz que e verificado
for _, o in ipairs{{plainServer = true}, {plainClient = true}} do
  C = scene(o)
  eq(C.verify(), nil, "sem mod nao verifica")
  eq(C.net.verified(1), false, "sem mod")
  eq(C.get("h"), "anonimo 1 h", "sem mod funciona")
  local _, plain = C.open()
  eq(plain[1], "anonimo", "sem mod ws")
end
-- ninguem na tela do cliente: idem
C = scene() C.G.away[2] = true
eq(C.verify(), nil, "sem jogador")
eq(C.get("i"), "anonimo 1 i", "sem jogador funciona")
S.done("SECURE")
