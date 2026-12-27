-- game network verified: key combined by the ticket, messages with MAC, and a hostile computer in the middle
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

-- the fake game server: single-use tickets, only on the target computer
local function game()
  local pending, n, G = {}, 0, {challenges = {}, away = {}}
  function G.api(id)
    return {
      ticket = function(server, challenge)
        if G.away[id] then return nil, "nobody on screen" end
        assert(#challenge <= 64, "challenge too big")
        n = n + 1
        local token = ("t%031d"):format(n * 7919 + id)
        pending[token] = {client = id, server = server, challenge = challenge}
        G.challenges[#G.challenges + 1] = challenge
        return token
      end,
      redeem = function(token)
        local p = pending[token]
        if not p or p.server ~= id then return nil, "invalid or expired ticket" end
        pending[token] = nil
        return {uuid = "u" .. p.client, name = "Ana" .. p.client, from = p.client, challenge = p.challenge}
      end,
      watch = function() end, using = function() return {} end, list = function() return {} end,
    }
  end
  return G
end

-- server pc1, client pc2 (net.lua, as the browser uses it), intruder pc3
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
  -- runs f on the client until it finishes
  function C.run(f)
    local out
    cli.spawn(function() out = {f()} end)
    W.run(8000)
    assert(out, "the client did not finish")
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
  -- WebSocket: returns the connection and what arrived
  function C.open()
    local got = {}
    local conn = C.run(function()
      return net.connect("ws://pc1/", {}, {message = function(d) got[#got + 1] = d end, close = function(code) got[#got + 1] = "closed " .. code end})
    end)
    return conn, got
  end
  function C.say(conn, text) C.run(function() conn:send(text) end) end
  -- the intruder delivers to pc "to" a message saying it comes from "as"
  function C.forge(as, to, msg) (to == 1 and srv or cli).push("rednet_message", as, msg, "nxh1") W.run(3000) end
  W.run(2000)
  return C
end

-- without verifying, it works as today
local C = scene()
eq(C.get("a"), "anonimo 1 a", "http without verification")
local conn, got = C.open()
eq(got[1], "anonimo", "ws without verification")
eq(C.net.verified(1), false, "still without verification")

-- verified: the server knows who it is, and the replies are checked
eq(C.verify(), true, "verified")
eq(C.net.verified(1), true, "stays verified")
eq(C.get("b"), "Ana2/u2 2 b", "http verified")
eq(C.get(string.rep("z", 20000)), "Ana2/u2 3 " .. string.rep("z", 20000), "http verified in chunks")
local vconn, vgot = C.open()
eq(vgot[1], "Ana2/u2", "ws verified")
C.say(vconn, "oi") C.say(vconn, string.rep("w", 20000))
eq(vgot[2], "eco oi", "ws round trip")
eq(vgot[3], "eco " .. string.rep("w", 20000), "ws in chunks")
C.say(conn, "velha") eq(got[#got], "eco velha", "the connection opened before stays, without verification")

-- the key never goes through rednet
local key
for _, c in ipairs(C.G.challenges) do if c:find("^nx1") then key = c end end
assert(key, "failed: no key in the ticket")
local function flat(v) if type(v) ~= "table" then return tostring(v) end local t = {} for k, x in pairs(v) do t[#t + 1] = tostring(k) .. flat(x) end return table.concat(t) end
for _, w in ipairs(C.wire) do assert(not flat(w.msg):find(key:sub(4, 40), 1, true), "failed: the key went through rednet") end

-- replay: what was captured and sent again does not run again
local captured = {}
for _, w in ipairs(C.wire) do captured[#captured + 1] = w end
for _, w in ipairs(captured) do if w.from == 2 and w.to == 1 and w.msg.mac and (w.msg.kind == "q" or w.msg.kind == "h") then C.forge(2, 1, w.msg) end end
C.W.run(3000)
eq(C.get("c"), "Ana2/u2 4 c", "repeated request does not run again")

-- forged without MAC on the verified connection: ignored both ways
local open
for _, w in ipairs(captured) do if w.msg.kind == "w" and w.msg.t == "o" and w.msg.mac then open = w.msg end end
assert(open, "failed: open without MAC")
local before = #vgot
C.forge(1, 2, {v = 1, kind = "w", t = "d", id = open.id, s = "s", seq = 4, bin = false, last = true, data = "falso"})
C.forge(1, 2, {v = 1, kind = "w", t = "r", id = open.id, s = "s", code = "ECONNRESET"})
eq(#vgot, before, "forged frame and reset ignored")
C.say(vconn, "ainda") eq(vgot[#vgot], "eco ainda", "connection continues")
-- altered on the way: dropped, and the resend delivers the right one
local once = false
C.W.hook = function(from, to, msg)
  if not once and from == 1 and msg.kind == "w" and msg.t == "d" then once = true msg.data = "eco trocado" end
end
C.say(vconn, "certo")
C.W.run(8000)
eq(once, true, "the test altered it")
eq(vgot[#vgot], "eco certo", "altered frame does not get in")
C.W.hook = function(from, to, msg) if from == 1 and msg.kind == "s" then msg.data = "pagina trocada" end end
eq(C.get("d"), "ETIMEDOUT", "altered reply does not get in")
C.W.hook = nil

-- the server restarted and lost the key: the connection drops and the state becomes unverified, without hanging
C.srv.env.__nexus_sessions[2] = nil
eq(C.get("e"), "EAUTH", "session lost")
eq(C.net.verified(1), false, "stops saying it is verified")
has(C.get("f"), "anonimo", "then continues without verification")

-- intruder answering for the server (man in the middle): cannot get the MAC, and the client does not verify
C = scene()
C.W.hook = function(from, to, msg)
  if from == 2 and msg.kind == "h" then
    C.cli.push("rednet_message", 1, {v = 1, kind = "h", t = "ok", mac = string.rep("0", 64)}, "nxh1")
    return true -- the true message never reaches the server
  end
end
eq(C.verify(), nil, "intruder does not verify")
eq(C.net.verified(1), false, "not verified")
C.W.hook = nil
eq(C.verify(), true, "without the intruder it verifies")
-- the intruder with its own ticket does not become pc2
C = scene()
eq(C.verify(), true, "pc2 verified")
local token = C.bad.env.nexus_players.ticket(1, "nx1" .. string.rep("a", 61))
C.forge(2, 1, {v = 1, kind = "h", t = "hi", ticket = token, mac = string.rep("0", 64)})
eq(C.get("g"), "Ana2/u2 1 g", "pc2's session does not change")

-- without the mod on one side: everything works as before, and it never claims to be verified
for _, o in ipairs{{plainServer = true}, {plainClient = true}} do
  C = scene(o)
  eq(C.verify(), nil, "without mod does not verify")
  eq(C.net.verified(1), false, "sem mod")
  eq(C.get("h"), "anonimo 1 h", "without mod works")
  local _, plain = C.open()
  eq(plain[1], "anonimo", "without mod ws")
end
-- nobody on the client's screen: same
C = scene() C.G.away[2] = true
eq(C.verify(), nil, "no player")
eq(C.get("i"), "anonimo 1 i", "no player works")
S.done("SECURE")
