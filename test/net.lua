-- net.lua direto, sem navegador: o que um computador hostil ou um programa errado consegue mandar
dofile("test/env.lua")
local Q, sent, socketsAsked = {}, {}, {}
local now, tid = 1000, 0
local event = dofile("test/event.lua")
os.queueEvent = function(...) Q[#Q + 1] = {event(...)} end
os.startTimer = function() tid = tid + 1 return tid end
os.cancelTimer = function() end
os.epoch = function() return now end
os.getComputerID = function() return 1 end
rednet = {isOpen = function() return true end, open = function() end,
  send = function(to, msg) sent[#sent + 1] = {to = to, msg = msg} return true end}
peripheral = {getNames = function() return {"back"} end, hasType = function() return true end}
http = {websocketAsync = function(url) socketsAsked[#socketsAsked + 1] = url return true end}
unpack = table.unpack or unpack
local net = assert(loadfile("src/nexus/net.lua"))()

local fails = 0
local function eq(got, want, name)
  if got ~= want then fails = fails + 1 print("FALHOU " .. name .. ": " .. tostring(got) .. " ~= " .. tostring(want)) end
end
local function pump() while Q[1] do net.event(table.remove(Q, 1)) end end
local function from(id, msg) net.event({"rednet_message", id, msg, "nxh1"}) end
local function replies(to) local n = {} for _, s in ipairs(sent) do if s.to == to then n[#n + 1] = s.msg end end return n end

-- fechar antes de o WebSocket da internet conectar: o socket que chega depois e fechado, e nao vira de outra conexao
local function fake() local ws = {closed = 0} function ws.close() ws.closed = ws.closed + 1 end return ws end
local heard = {}
local function on(tag) return {open = function() heard[#heard + 1] = tag .. " abriu" end, close = function(c) heard[#heard + 1] = tag .. " fechou " .. c end} end
local a = net.connect("wss://eco.test/s", {}, on("a"))
a:close(1000)
local b = net.connect("wss://eco.test/s", {}, on("b"))
local late, mine = fake(), fake()
net.event({"websocket_success", socketsAsked[1], late})
net.event({"websocket_success", socketsAsked[2], mine})
eq(late.closed, 1, "socket que chegou tarde e fechado")
eq(mine.closed, 0, "o da conexao nova fica aberto")
eq(table.concat(heard, ", "), "a fechou 1000, b abriu", "avisos")
b:close(1000)

-- servidor neste computador
local got = {}
net.listen(80, function(req, reply)
  got[#got + 1] = req.from
  if req.path == "/mau" then reply(200, {["x-quebra"] = "a\nb"}, "oi")
  elseif req.path == "/texto" then reply("200", {}, "oi")
  else reply(200, {}, req.body) end
end)

-- um computador so enchendo pedidos pela metade nao pode travar os dos outros
for i = 1, 40 do
  from(9, {v = 1, kind = "q", id = "lixo" .. i, seq = 1, n = 2, data = "x", port = 80, method = "POST", path = "/", headers = {}})
end
from(2, {v = 1, kind = "q", id = "bom", seq = 1, n = 2, data = "a", port = 80, method = "POST", path = "/", headers = {}})
from(2, {v = 1, kind = "q", id = "bom", seq = 2, n = 2, data = "b"})
eq(replies(2)[1] and replies(2)[1].data, "ab", "pedido em pedacos de outro computador")

-- resposta ou pedido invalido aparece na hora, sem esperar o tempo acabar
local function fetch(o)
  local out = "sem resposta"
  net.request(o, function(err, status) out = err or status end)
  pump()
  return out
end
eq(fetch({url = "http://localhost/mau"}), 500, "cabecalho invalido na resposta vira 500")
eq(fetch({url = "http://localhost/texto"}), 500, "status que nao e numero vira 500")
eq(fetch({url = "http://localhost/", headers = {["x y"] = "1"}}), "EINVAL", "cabecalho invalido no pedido")
eq(fetch({url = "http://localhost/", method = "G T"}), "EINVAL", "metodo invalido")

-- um computador so nao toma todas as conexoes
net.upgrade(80, function() return true end)
local function open(id, k) from(id, {v = 1, kind = "w", t = "o", id = k, s = "c", seq = 1, port = 80, path = "/", headers = {}}) end
sent = {}
for i = 1, 40 do open(9, "c" .. i) end
local refused = 0
for _, m in ipairs(replies(9)) do if m.t == "r" then refused = refused + 1 end end
eq(refused, 40 - net.WS.PERPEER, "teto de conexoes por computador")
sent = {}
open(2, "d")
eq(replies(2)[1] and replies(2)[1].t, "k", "outro computador ainda conecta")

-- so quem recebeu o pedido responde
local answered
sent = {}
net.request({url = "http://pc2/"}, function(err, status) answered = err or status end)
local asked = sent[1].msg.id
local function answer(who) from(who, {v = 1, kind = "s", id = asked, seq = 1, n = 1, data = "", status = 200, headers = {}}) end
answer(3)
eq(answered, nil, "resposta de outro computador")
answer(2)
eq(answered, 200, "resposta do computador certo")

-- tetos
local many = {}
for i = 1, 33 do many["h" .. i] = "v" end
eq(fetch({url = "http://localhost/", headers = many}), "EINVAL", "cabecalhos demais")
eq(fetch({url = "http://localhost/", headers = {a = ("x"):rep(9000)}}), "EINVAL", "cabecalhos grandes demais")
eq(fetch({url = "http://localhost/", body = ("x"):rep(net.MAXBODY + 1)}), "EMSGSIZE", "corpo grande demais")
eq(fetch({url = "http://localhost:81/"}), "ECONNREFUSED", "porta sem servidor neste computador")
net.listen(82, function(_, reply) reply(200, {}, ("x"):rep(net.MAXBODY + 1)) end)
eq(fetch({url = "http://localhost:82/"}), 500, "resposta grande demais")

-- websocket: mensagem grande demais, confirmacao inventada
local server, ended
net.upgrade(80, function(conn) server = conn conn.on = {close = function(code) ended = code end} return true end)
open(3, "g")
eq(server:send(("x"):rep(net.MAXBODY + 1)), false, "envio grande demais")
sent = {}
server:send("oi")
from(3, {v = 1, kind = "w", t = "k", id = "g", s = "c", ack = 99})
from(3, {v = 1, kind = "w", t = "k", id = "g", s = "c", ack = "1"})
now = now + 1100
for i = 1, tid do net.event({"timer", i}) end
eq(#replies(3) > 1, true, "confirmacao inventada nao apaga o que falta entregar")
local seq = 1
for _ = 1, net.MAXBODY / net.CHUNK + 1 do
  seq = seq + 1
  from(3, {v = 1, kind = "w", t = "d", id = "g", s = "c", seq = seq, bin = false, last = false, data = ("x"):rep(net.CHUNK)})
end
eq(ended, 1009, "mensagem recebida grande demais")
-- conexao de outra aba deste computador: quem nao e o dono fica quieto
local other = _ENV or getfenv()
other.__nexus_conns["4:dela:s"] = true
sent = {}
from(4, {v = 1, kind = "w", t = "d", id = "dela", s = "c", seq = 1, bin = false, last = true, data = "x"})
eq(#sent, 0, "conexao de outra aba")

-- CC drops events once 256 are queued: a lost clock tick must not stop keepalives and retransmissions for good
net.upgrade(80, function() return true end)
open(6, "clock")
sent, now = {}, now + 8000
net.event({"key", 1})
eq(replies(6)[1] and replies(6)[1].t, "a", "clock rearmed after a lost timer event: unacked accept sent again")

if fails > 0 then os.exit(1) end
print("net OK")
