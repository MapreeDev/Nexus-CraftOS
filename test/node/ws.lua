-- WebSocket: duas paginas (computadores 2 e 3) e um servidor Node (1), com pacotes perdidos
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end

-- cliente e servidor no mesmo computador, e a internet pelo http do CraftOS
local W = S.world()
local C = W.computer(1, {files = {["/a.js"] = read("test/node/app/wsclient.js")}})
W.internet["wss://eco.test/s"] = function(data, binary, send) send("eco:" .. data, binary) end
C.node("/a.js")
W.run(60000)
S.eq(C.text(), table.concat({"estado true", "texto ol\225 mundo true", "binario [ 0, 255, 10, 13 ]", "grande true",
  "servidor viu fechar 4001 tchau", "fechou 4001 tchau true true", "ws true bytes true", "servidor viu fechar 1005 ", "ws fechou 1005",
  "erro", "recusado 1006 false", "internet eco:fora", "fim 1005", "sem websocket"}, "\n") .. "\n", "cliente e servidor")
S.eq(C.alive(), false, "tudo fechado libera o programa")
S.eq(C.closedSocket, "wss://eco.test/s", "socket da internet fechado")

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
S.has(line(a), all, "pagina do computador 2 recebe em ordem")
S.has(line(b), all, "pagina do computador 3 recebe em ordem")
S.eq(n > 12, true, "houve perda")
-- o computador 3 some: o servidor percebe e a outra pagina segue
b.gone = true
W.run(60000)
S.has(server.text(), "saiu pc3 1006 1", "queda detectada")
S.has(line(a), "foi-pc3", "a outra pagina segue")
S.done("WS")
