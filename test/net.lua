-- net.lua direto, sem navegador: o que um computador hostil ou um programa errado consegue mandar
local Q, sent, socketsAsked = {}, {}, {}
local now, tid = 1000, 0
os.queueEvent = function(...) Q[#Q + 1] = {...} end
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

if fails > 0 then os.exit(1) end
print("net OK")
