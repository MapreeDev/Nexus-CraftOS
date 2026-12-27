-- window.nexus.ticket: the page asks, the browser asks the person, and the ticket server is always the one from the address
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")

local ANA, BIA = {uuid = "u-ana", name = "Ana"}, {uuid = "u-bia", name = "Bia"}
local game = {here = {ANA}, asked = {}, mod = true}
local PLAYERS = [[
local M = {}
local function wait() local t = os.startTimer(0.05) repeat local _, id = os.pullEvent("timer") until id == t end
function M.using() wait() if not GAME.mod then return nil, "sem o mod" end return GAME.here end
function M.redeem() return {} end
function M.ticket(server, challenge) wait()
  if challenge == "" then return "semente" end
  if challenge:find("^nx1") then GAME.key = challenge return "chave" end
  if GAME.swap then GAME.here, GAME.swap = GAME.swap end GAME.asked[#GAME.asked + 1] = server .. " " .. challenge return "bilhete" .. #GAME.asked end
return M
]]
local PAGE = [==[<title>Entrar</title><p id=out>-</p><button id=b>Pedir</button> <button id=c>Canal</button> <a href=/outra>sair</a> <button id=f>Fugir</button><script>
var out = document.getElementById('out'), n = 0
function ask(challenge) {
  if (!window.nexus) { out.textContent = 'sem nexus'; return }
  var i = ++n
  nexus.ticket(challenge, 99).then(t => { out.textContent = i + ' recebeu ' + t }, e => { out.textContent = i + ' erro ' + e.message })
}
document.getElementById('b').onclick = () => ask('abc')
document.getElementById('c').onclick = () => ask('nx1abc')
document.getElementById('f').onclick = () => { ask('abc'); setTimeout(() => { location.href = '/outra' }, 800) }
</script>]==]
local SERVER = [[
const http = require('http')
http.createServer((req, res) => {
  res.setHeader('Content-Type', 'text/html')
  res.end(req.url === '/quem' ? '<title>Quem</title><p>sou ' + (req.socket.player ? req.socket.player.name : 'ninguem') : req.url === '/outra' ? '<title>Outra</title><p>outra pagina</p>' : req.url === '/longo' ?
    '<p id=out></p><script>nexus.ticket("x".repeat(65)).catch(e => { document.getElementById("out").textContent = e.message })</script>' : PAGE)
}).listen(80)
]]

local W = S.world()
local server = W.computer(1, {files = {["/s.js"] = "const PAGE = " .. string.format("%q", PAGE):gsub("\\\n", "\\n") .. "\n" .. SERVER}})
local b = W.computer(2)
-- the server has the mod: it reads the key that came in the ticket challenge
server.env.nexus_players = {redeem = function(token) return token == "chave" and {uuid = "u-ana", name = "Ana", from = 2, challenge = game.key} or nil end}
server.node("/s.js")
W.run(500)
b.browser("pc1")
-- after browser(), which swaps loadfile for the one from test/sim.lua
local lf = b.env.loadfile
b.env.GAME = game
b.env.loadfile = function(p, m, e)
  if p == "/nexus/players.lua" then return load(PLAYERS, "=players", "t", b.env) end
  return lf(p, m, e)
end
-- a monitor on the client computer: touching it does not say who touched it
local rows = {}
local monitor = {getSize = function() return 60, 24 end, setTextScale = function() end, setCursorBlink = function() end, setPaletteColour = function() end,
  setCursorPos = function(_, y) rows.y = y end, blit = function(t) rows[rows.y] = t end, clear = function() end, write = function() end,
  setBackgroundColor = function() end, setTextColor = function() end}
b.env.peripheral = {getNames = function() return {"back", "right"} end,
  hasType = function(n, t) return t == (n == "right" and "monitor" or "modem") end, wrap = function() return monitor end}

local function find(word)
  local y = 0
  for row in (b.screen() .. "\n"):gmatch("([^\n]*)\n") do
    y = y + 1
    local x = row:find(word, 1, true)
    if x then return x, y end
  end
end
local function run(ms) local t = W.now W.run(ms) W.now = math.max(W.now, t + ms) end
local function see(word)
  for _ = 1, 100 do if find(word) then return true end run(100) end
  S.eq(b.screen(), word, "should show " .. word .. "\n" .. b.text())
  S.done("TICKET")
  os.exit(1)
end
local function click(word, wait)
  see(word)
  local x, y = find(word)
  b.push("mouse_click", 1, x, y) b.push("mouse_up", 1, x, y)
  run(wait or 700)
end

see("[n\227o verificado]")
click("Pedir")
see("Entrar em pc1 como Ana?")
S.eq(game.key, nil, "without consent, no key goes to the server")
S.eq(#game.asked, 0, "nothing is asked before the person accepts")
-- keyboard and monitor do not accept
b.push("key", "enter") b.push("char", "s")
for y = 1, 24 do
  local x = (rows[y] or ""):find("Sim", 1, true)
  if x then b.push("monitor_touch", "right", x, y) end
  S.eq(x, nil, "the prompt does not go to the monitor")
end
run(500)
S.eq(#game.asked, 0, "only a click on the computer screen accepts")
click("Sim")
see("1 recebeu bilhete1")
S.eq(game.asked[1], "1 abc", "the server comes from the address, not the page")
S.eq(find("Entrar em pc1"), nil, "the prompt disappears")
click("Pedir")
see("2 recebeu bilhete2")
S.eq(find("[verificado]"), nil, "the page already open stays unverified")
-- approved: from then on the connection is checked, and the page says
b.push("char", "p") for c in ("c1/quem"):gmatch(".") do b.push("char", c) end b.push("key", "enter")
see("sou Ana")
see("[verificado]")
b.push("key", "backspace") run(3000)
see("Pedir")
-- the page cannot ask for a ticket that looks like a connection key
click("Canal")
see("erro desafio reservado")
b.push("key", "f5") run(3000)
click("Pedir") see("1 recebeu bilhete3")
click("Pedir") see("2 recebeu bilhete4")

-- another person on the same screen: asks again, and the no does not apply to the whole page
game.here = {BIA}
click("Pedir")
see("Entrar em pc1 como Bia?")
run(600)
click("N\227o")
see("3 erro recusado")
click("Pedir")
see("4 erro recusado")
S.eq(find("Entrar em pc1"), nil, "does not insist")

-- a click at the moment the prompt appears does not count
b.push("key", "f5") run(3000)
click("Pedir", 200)
see("Entrar em pc1 como Bia?")
local x, y = find("Sim")
b.push("mouse_click", 1, x, y) run(100)
see("Entrar em pc1 como Bia?")
run(600)
click("N\227o")

game.here = {ANA, BIA}
click("Pedir") see("2 erro deixe s\243 uma pessoa")
game.here, game.mod = {ANA}, false
click("Pedir") see("3 erro sem o mod")
game.mod = true

-- the person on screen changes while the ticket is issued: it does not reach the page
b.push("key", "f5") run(3000)
game.swap = {ANA}
game.here = {{uuid = "u-davi", name = "Davi"}}
click("Pedir") see("Entrar em pc1 como Davi?") run(600) click("Sim")
see("1 erro a pessoa na tela mudou")

-- the page changes with the prompt open: the prompt disappears and nothing is issued
game.here = {{uuid = "u-caio", name = "Caio"}}
local before = #game.asked
click("Fugir", 200)
see("Entrar em pc1 como Caio?")
see("outra pagina")
S.eq(find("Entrar em pc1"), nil, "the prompt dies with the page")
S.eq(#game.asked, before, "no ticket")

b.push("char", "p") for c in ("c1/longo"):gmatch(".") do b.push("char", c) end b.push("key", "enter")
see("invalid challenge")

-- internet page: window.nexus does not exist
b.env.http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end,
  readAll = function() return PAGE end, getResponseCode = function() return 200 end, close = function() end} end
b.push("mouse_click", 1, 9, 1) for c in ("fora.test"):gmatch(".") do b.push("char", c) end b.push("key", "enter")
run(2000)
click("Pedir")
see("sem nexus")
S.done("TICKET")
