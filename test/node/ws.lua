-- WebSocket: two pages (computers 2 and 3) and a Node server (1), with lost packets
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end

-- client and server on the same computer, and the internet through CraftOS http
local W = S.world()
local C = W.computer(1, {files = {["/a.js"] = read("test/node/app/wsclient.js")}})
W.internet["wss://eco.test/s"] = function(data, binary, send) send("eco:" .. data, binary) end
C.node("/a.js")
W.run(60000)
S.eq(C.text(), table.concat({"estado true", "texto ol\225 mundo true", "binario [ 0, 255, 10, 13 ]", "grande true",
  "servidor viu fechar 4001 tchau", "fechou 4001 tchau true true", "ws true bytes true", "servidor viu fechar 1005 ", "ws fechou 1005",
  "erro", "recusado 1006 false", "internet eco:fora", "fim 1005", "sem websocket"}, "\n") .. "\n", "client and server")
S.eq(C.alive(), false, "everything closed releases the program")
S.eq(C.closedSocket, "wss://eco.test/s", "internet socket closed")

W = S.world()
local server = W.computer(1, {files = {["/chat.js"] = read("test/node/app/chat.js")}})
local a, b = W.computer(2), W.computer(3)
local n = 0
W.drop = function(_, _, msg) if msg.kind == "w" then n = n + 1 return n % 4 == 0 end end
server.node("/chat.js")
W.run(100)
a.browser("pc1")
b.browser("pc1")
local all = "m1 m2 m3 m4 m5 m6 m7 m8 m9 m10 m11 m12"
local function line(C) return (C.screen():gsub("%s+", " ")) end
W.run(30000)
S.has(line(a), all, "page on computer 2 receives in order")
S.has(line(b), all, "page on computer 3 receives in order")
S.eq(n > 12, true, "there was loss")
-- computer 3 vanishes: the server notices and the other page goes on
b.gone = true
W.run(60000)
S.has(server.text(), "saiu pc3 1006 1", "drop detected")
S.has(line(a), "foi-pc3", "the other page goes on")

-- burst, full queue, junk over the modem, and a program that quits closes the sockets at once
W = S.world()
local srv = W.computer(1, {files = {["/s.js"] = [[
const { WebSocketServer } = require('ws')
new WebSocketServer({ port: 1 }).on('connection', ws => {
  const got = []
  ws.on('message', d => got.push(String(d)))
  ws.on('close', code => console.log('fechou', code, got.length, got.slice(0, 300).every((v, i) => v === String(i))))
})
]]}})
local cli = W.computer(2, {files = {["/c.js"] = [[
const ws = new WebSocket('ws://pc1:1')
ws.onopen = () => {
  for (let i = 0; i < 300; i++) ws.send(String(i))
  const big = 'x'.repeat(250000)
  try { for (let i = 0; i < 8; i++) ws.send(big + i) } catch (e) { console.log('fila cheia') }
  setTimeout(() => process.exit(0), 50)
}
]]}})
srv.node("/s.js")
W.run(100)
cli.node("/c.js")
for _ = 1, 3 do W.run(10) end
for _, m in ipairs{{v = 1, kind = "w"}, {v = 1, kind = "w", t = "d", id = "z", s = "c", seq = "1"}, {v = 1, kind = "w", t = "o", id = "z", s = "c", seq = 1, port = "1"},
  {v = 1, kind = "w", t = "k", id = {}, s = "c"}} do srv.push("rednet_message", 2, m, "nxh1") end
W.run(1000)
S.has(cli.text(), "fila cheia", "sending has a limit")
S.has(srv.text(), "fechou 1006", "client exit tells the server without waiting for the ping")
S.has(srv.text(), " true", "burst order")

-- as in the ws package: terminate() drops the connection on the server side, and send after close does not throw
W = S.world()
srv = W.computer(1, {files = {["/s.js"] = [[
const { WebSocketServer } = require('ws')
new WebSocketServer({ port: 1 }).on('connection', ws => {
  ws.on('message', () => {
    ws.terminate()
    ws.send('tarde')
    ws.send('tarde', e => console.log('send', !!e))
    console.log('segue vivo')
  })
  ws.on('close', () => console.log('fechou'))
})
]]}})
cli = W.computer(2, {files = {["/c.js"] = [[
const ws = new WebSocket('ws://pc1:1')
ws.onopen = () => ws.send('oi')
ws.onclose = () => { console.log('client closed'); ws.send('tarde') ; console.log('sem erro') }
]]}})
srv.node("/s.js")
W.run(100)
cli.node("/c.js")
W.run(5000)
S.has(srv.text(), "segue vivo", "terminate on the server: " .. srv.text())
S.has(srv.text(), "send true", "the callback gets the error")
S.has(srv.text(), "fechou", "the server sees the close")
S.has(cli.text(), "sem erro", "send after closing on the client")
-- maxPayload, as in the ws package: a larger message closes with 1009
W = S.world()
srv = W.computer(1, {files = {["/s.js"] = [[
const { WebSocketServer } = require('ws')
new WebSocketServer({ port: 1, maxPayload: 4 }).on('connection', ws => {
  ws.on('message', d => console.log('veio', String(d)))
  ws.on('close', code => console.log('fechou', code))
})
]]}})
cli = W.computer(2, {files = {["/c.js"] = [[
const ws = new WebSocket('ws://pc1:1')
ws.onopen = () => { ws.send('1234'); ws.send('12345') }
ws.onclose = e => console.log('cliente', e.code)
]]}})
srv.node("/s.js")
W.run(100)
cli.node("/c.js")
W.run(5000)
S.has(srv.text(), "veio 1234\n", "at the limit passes")
S.eq(srv.text():find("veio 12345", 1, true), nil, "larger does not arrive")
S.has(cli.text(), "cliente 1009", "the sender finds out")
S.done("WS")
