-- net.lua directly, no browser: what a hostile computer or a faulty program can send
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

-- close before the internet WebSocket connects: the socket that arrives later is closed, and does not become another connection's
local function fake() local ws = {closed = 0} function ws.close() ws.closed = ws.closed + 1 end return ws end
local heard = {}
local function on(tag) return {open = function() heard[#heard + 1] = tag .. " opened" end, close = function(c) heard[#heard + 1] = tag .. " closed " .. c end} end
local a = net.connect("wss://eco.test/s", {}, on("a"))
a:close(1000)
local b = net.connect("wss://eco.test/s", {}, on("b"))
local late, mine = fake(), fake()
net.event({"websocket_success", socketsAsked[1], late})
net.event({"websocket_success", socketsAsked[2], mine})
eq(late.closed, 1, "late socket is closed")
eq(mine.closed, 0, "the new connection's stays open")
eq(table.concat(heard, ", "), "a closed 1000, b opened", "avisos")
b:close(1000)

-- server on this computer
local got = {}
net.listen(80, function(req, reply)
  got[#got + 1] = req.from
  if req.path == "/mau" then reply(200, {["x-quebra"] = "a\nb"}, "oi")
  elseif req.path == "/texto" then reply("200", {}, "oi")
  else reply(200, {}, req.body) end
end)

-- one computer filling requests halfway must not block the others'
for i = 1, 40 do
  from(9, {v = 1, kind = "q", id = "lixo" .. i, seq = 1, n = 2, data = "x", port = 80, method = "POST", path = "/", headers = {}})
end
from(2, {v = 1, kind = "q", id = "bom", seq = 1, n = 2, data = "a", port = 80, method = "POST", path = "/", headers = {}})
from(2, {v = 1, kind = "q", id = "bom", seq = 2, n = 2, data = "b"})
eq(replies(2)[1] and replies(2)[1].data, "ab", "request in pieces from another computer")

-- an invalid reply or request shows up at once, without waiting for the timeout
local function fetch(o)
  local out = "no reply"
  net.request(o, function(err, status) out = err or status end)
  pump()
  return out
end
eq(fetch({url = "http://localhost/mau"}), 500, "invalid header in reply becomes 500")
eq(fetch({url = "http://localhost/texto"}), 500, "non-numeric status becomes 500")
eq(fetch({url = "http://localhost/", headers = {["x y"] = "1"}}), "EINVAL", "invalid header in request")
eq(fetch({url = "http://localhost/", method = "G T"}), "EINVAL", "invalid method")

-- one computer does not take all the connections
net.upgrade(80, function() return true end)
local function open(id, k) from(id, {v = 1, kind = "w", t = "o", id = k, s = "c", seq = 1, port = 80, path = "/", headers = {}}) end
sent = {}
for i = 1, 40 do open(9, "c" .. i) end
local refused = 0
for _, m in ipairs(replies(9)) do if m.t == "r" then refused = refused + 1 end end
eq(refused, 40 - net.WS.PERPEER, "connection cap per computer")
sent = {}
open(2, "d")
eq(replies(2)[1] and replies(2)[1].t, "k", "another computer still connects")

-- only whoever received the request replies
local answered
sent = {}
net.request({url = "http://pc2/"}, function(err, status) answered = err or status end)
local asked = sent[1].msg.id
local function answer(who) from(who, {v = 1, kind = "s", id = asked, seq = 1, n = 1, data = "", status = 200, headers = {}}) end
answer(3)
eq(answered, nil, "reply from another computer")
answer(2)
eq(answered, 200, "reply from the right computer")

-- caps
local many = {}
for i = 1, 33 do many["h" .. i] = "v" end
eq(fetch({url = "http://localhost/", headers = many}), "EINVAL", "too many headers")
eq(fetch({url = "http://localhost/", headers = {a = ("x"):rep(9000)}}), "EINVAL", "headers too large")
eq(fetch({url = "http://localhost/", body = ("x"):rep(net.MAXBODY + 1)}), "EMSGSIZE", "body too large")
eq(fetch({url = "http://localhost:81/"}), "ECONNREFUSED", "port with no server on this computer")
net.listen(82, function(_, reply) reply(200, {}, ("x"):rep(net.MAXBODY + 1)) end)
eq(fetch({url = "http://localhost:82/"}), 500, "reply too large")

-- websocket: message too large, invented confirmation
local server, ended
net.upgrade(80, function(conn) server = conn conn.on = {close = function(code) ended = code end} return true end)
open(3, "g")
eq(server:send(("x"):rep(net.MAXBODY + 1)), false, "send too large")
sent = {}
server:send("oi")
from(3, {v = 1, kind = "w", t = "k", id = "g", s = "c", ack = 99})
from(3, {v = 1, kind = "w", t = "k", id = "g", s = "c", ack = "1"})
now = now + 1100
for i = 1, tid do net.event({"timer", i}) end
eq(#replies(3) > 1, true, "invented confirmation does not erase what is still to deliver")
local seq = 1
for _ = 1, net.MAXBODY / net.CHUNK + 1 do
  seq = seq + 1
  from(3, {v = 1, kind = "w", t = "d", id = "g", s = "c", seq = seq, bin = false, last = false, data = ("x"):rep(net.CHUNK)})
end
eq(ended, 1009, "received message too large")
-- connection from another tab on this computer: whoever is not the owner stays quiet
local other = _ENV or getfenv()
other.__nexus_conns["4:dela:s"] = true
sent = {}
from(4, {v = 1, kind = "w", t = "d", id = "dela", s = "c", seq = 1, bin = false, last = true, data = "x"})
eq(#sent, 0, "connection from another tab")

-- CC drops events once 256 are queued: a lost clock tick must not stop keepalives and retransmissions for good
net.upgrade(80, function() return true end)
open(6, "clock")
sent, now = {}, now + 8000
net.event({"key", 1})
eq(replies(6)[1] and replies(6)[1].t, "a", "clock rearmed after a lost timer event: unacked accept sent again")

if fails > 0 then os.exit(1) end
print("net OK")
