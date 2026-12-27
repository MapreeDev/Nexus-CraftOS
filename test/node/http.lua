-- http server on computer 1, client on 2, linked by modem
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local APP = {["/app/server.js"] = read("test/node/app/server.js"), ["/app/client.js"] = read("test/node/app/client.js")}
local function app() local t = {} for k, v in pairs(APP) do t[k] = v end return t end

local W = S.world()
local server, client = W.computer(1, {files = app()}), W.computer(2, {files = app()})
server.node("/app/server.js")
W.run(100)
S.eq(server.text(), "no ar na porta 8080\n", "server up")
client.node("/app/client.js")
W.run(30000)
local want = table.concat({
  "200 true text/html; charset=utf-8",
  "<title>Loja</title><h1>Ol\225 do pc1</h1><a href=\"/sobre\">sobre</a><p>loja do pc1</p>",
  "201 { soma: 5, de: 'Jo\227o' }",
  "ordem [ '<h1>Sobre a loja</h1><p>desde 2026</p>', 'devagar 1' ]",
  "grande 40003 fim",
  "eco 20000",
  "redirecionado <h1>Sobre a loja</h1><p>desde 2026</p>",
  "404",
  "TypeError fetch failed ECONNREFUSED",
  "ETIMEDOUT",
  "get 200 <h1>Sobre a loja</h1><p>desde 2026</p>",
  "request 201 {\"soma\":2,\"de\":\"eu\"}",
  "timeout",
  "erro ECONNRESET",
}, "\n") .. "\n"
S.eq(client.text(), want, "client")
S.eq(client.alive(), false, "client finished")
S.eq(server.alive(), true, "server still up")

-- port in use: another program on the same computer
local before = server.text()
server.node("/app/server.js")
W.run(1000)
S.eq(server.text():sub(#before + 1), "erro EADDRINUSE listen EADDRINUSE: address already in use :::8080\n", "EADDRINUSE")

-- hostile messages over the modem do not bring down the server
local bad = {
  "texto", 5, {}, {v = 2}, {v = 1, kind = "q"}, {v = 1, kind = "z", id = "a", seq = 1, n = 1, data = ""},
  {v = 1, kind = "q", id = "a", seq = 1, n = 9999, data = "", port = 8080, method = "GET", path = "/", headers = {}},
  {v = 1, kind = "q", id = "b", seq = 1, n = 1, data = string.rep("x", 9000), port = 8080, method = "GET", path = "/", headers = {}},
  {v = 1, kind = "q", id = "c", seq = 1, n = 1, data = "", port = "8080", method = "GET", path = "/", headers = {}},
  {v = 1, kind = "q", id = "d", seq = 1, n = 1, data = "", port = 8080, method = "get x", path = "/", headers = {}},
  {v = 1, kind = "q", id = "e", seq = 1, n = 1, data = "", port = 8080, method = "GET", path = "sem barra", headers = {}},
  {v = 1, kind = "q", id = "f", seq = 1, n = 1, data = "", port = 8080, method = "GET", path = "/", headers = {[1] = 2}},
  {v = 1, kind = "q", id = "g", seq = 1, n = 1, data = "", port = 8080, method = "GET", path = "/", headers = {a = "x\r\ny"}},
  {v = 1, kind = "q", id = "h", seq = 2, n = 3, data = ""},
  {v = 1, kind = "s", id = "i", seq = 1, n = 1, data = "", status = 200, headers = {}},
}
before = server.text()
for _, m in ipairs(bad) do server.push("rednet_message", 9, m, "nxh1") end
W.run(1000)
S.eq(server.text(), before, "hostile messages ignored")
S.eq(server.alive(), true, "server alive")
server.push("terminate")
W.run(1000)
S.eq(server.alive(), false, "Ctrl+T ends it")

-- the computer reaches itself without a modem; internet keeps going through CraftOS http
local W2 = S.world()
local C = W2.computer(5, {modem = false, files = app()})
W2.internet["https://exemplo.test/x"] = function(req) return 200, {["Content-Type"] = "text/plain"}, "da internet " .. (req.method or "") end
C.node("-e", [[
const http = require('http'), https = require('https')
const s = http.createServer((q, r) => r.end('eu mesmo ' + q.url)).listen(3000, async () => {
  console.log(await (await fetch('http://localhost:3000/a b')).text())
  console.log(await (await fetch('http://127.0.0.1:3000/')).text())
  console.log(await (await fetch('https://exemplo.test/x')).text())
  https.get('https://exemplo.test/x', r => r.on('data', d => console.log(String(d))))
  try { await fetch('http://pc1:80/') } catch (e) { console.log(e.cause.code) }
  try { await fetch('https://fora.test/') } catch (e) { console.log(e.cause.code) }
  s.close(() => console.log('fechado'))
})
]])
W2.run(30000)
local text = C.text()
for _, part in ipairs{"eu mesmo /a%20b", "eu mesmo /\n", "da internet GET", "ENETUNREACH", "ECONNREFUSED", "fechado"} do S.has(text, part, "loopback and internet") end
S.eq(C.alive(), false, "close releases the program")
S.done("HTTP")
