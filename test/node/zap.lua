-- the real Zap: server.js on our Node (computer 1) and the Nexus browser on computers 2 and 3.
-- Fake only players.lua and the modem (test/node/sim.lua).
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end

local ANA, BIA = {uuid = "u-ana", name = "Ana"}, {uuid = "u-bia", name = "Bia"}
local game = {online = {ANA, BIA}, here = {}, tickets = {}} -- here[id]: who has that computer's screen open
local PLAYERS = [[
local M = {}
function M.list() return GAME.online end
function M.using() return GAME.here[os.getComputerID()] or {} end
-- the ticket contract: bound to the two computers and the challenge, used once
function M.ticket(server, challenge)
  local here = M.using()
  if #here ~= 1 then return nil, "ninguem na tela" end
  GAME.n = (GAME.n or 0) + 1
  GAME.tickets["t" .. GAME.n] = {uuid = here[1].uuid, name = here[1].name, from = os.getComputerID(), server = server, challenge = challenge}
  return "t" .. GAME.n
end
function M.redeem(t)
  local i = GAME.tickets[t]
  if not i or i.server ~= os.getComputerID() then return nil, "bilhete invalido" end
  GAME.tickets[t] = nil
  return i
end
return M
]]
local W = S.world()
local function computer(id, o)
  local C = W.computer(id, o)
  local lf = C.env.loadfile
  C.env.GAME = game
  C.env.loadfile = function(p, m, e)
    if p == "/nexus/players.lua" then return load(PLAYERS, "=players", "t", e or C.env) end
    return lf(p, m, e)
  end
  return C
end
local server = computer(1)
local a, b = computer(2), computer(3)

local function screen(C) return C.screen() end
local function find(C, word)
  local y = 0
  for row in (screen(C) .. "\n"):gmatch("([^\n]*)\n") do
    y = y + 1
    local x = row:find(word, 1, true)
    if x then return x, y end
  end
end
local function dump(what)
  S.eq(screen(a) .. "\n---\n" .. screen(b) .. "\n--- server\n" .. server.text() .. "\n--- js a\n" .. a.text() .. "\n--- js b\n" .. b.text(), "", what)
  S.done("ZAP")
  os.exit(1)
end
local function wait(pred, what, ms)
  local limit = W.now + (ms or 20000)
  while not pred() do
    if W.now >= limit then dump(what) end
    local t = W.now
    W.run(100)
    W.now = math.max(W.now, t + 100) -- with no timer in the interval, the world clock does not move by itself
  end
end
local function see(C, word, ms) wait(function() return find(C, word) end, "computer " .. C.id .. " should show " .. word, ms) end
local function gone(C, word, ms) wait(function() return not find(C, word) end, "computer " .. C.id .. " should not show " .. word, ms) end
local function click(C, word)
  see(C, word)
  local x, y = find(C, word)
  C.push("mouse_click", 1, x, y) C.push("mouse_up", 1, x, y)
  W.run(300)
end
local function typed(C, s) for c in s:gmatch(".") do C.push("char", c) end W.run(300) end
local function enter(C) C.push("key", "enter") C.push("key_up", "enter") W.run(300) end
local function times(C, word) return select(2, screen(C):gsub(word, "")) end
-- the button of the chat header, not the one of the browser
local function back(C)
  local y = 0
  for row in (screen(C) .. "\n"):gmatch("([^\n]*)\n") do
    y = y + 1
    local x = y > 1 and row:find("<", 1, true)
    if x then
      C.push("mouse_click", 1, x, y) C.push("mouse_up", 1, x, y)
      W.run(300)
      return see(C, "Novo grupo")
    end
  end
  dump("no back button on computer " .. C.id)
end
-- colour of the ticks of the message that says word
local function ticks(C, word)
  local x, y = find(C, word)
  local row = x and C.env.PC.rows[y]
  local at = row and row[1]:find("vv", x, true)
  return at and row[2]:sub(at, at)
end

-- the server computer has the mod: the connection of whoever approved is now checked
server.env.nexus_players = {redeem = function(t)
  local i = game.tickets[t]
  if i and i.server == 1 then game.tickets[t] = nil return i end
end}
server.spawn(function() assert(server.env.loadfile("src/zap.lua"))() end)
W.run(1000)
S.has(server.text(), "Zap em http://localhost:80", "the server starts on our Node")
S.has(server.text(), "m http://zap.local", "and registers the name")
-- the home page finds the server on the game network
a.browser("")
see(a, "Zap", 30000)
click(a, "Zap")
b.browser("pc1")
local notes = 0 -- speaker on computer 3
b.env.peripheral = {getNames = function() return {"back", "left"} end, hasType = function(n, t) return t == (n == "left" and "speaker" or "modem") end,
  wrap = function() return {playNote = function() notes = notes + 1 return true end} end}

-- ===== link by code =====
local function login(C, p)
  see(C, "Abra a tela")
  local seen = #server.text()
  game.here[1] = {p}
  server.push("nexus_player_using", p.uuid, p.name)
  wait(function() return server.text():sub(seen + 1):find("%d%d%d%d%d%d") end, "the server shows the code")
  local code = server.text():sub(seen + 1):match("%d%d%d%d%d%d")
  game.here[1] = {}
  click(C, "______") typed(C, code) enter(C)
  see(C, "Novo grupo")
  see(C, p.name)
end
login(a, ANA)
login(b, BIA)

-- ===== message, read and typing =====
click(a, "Bia")
see(a, "online")
click(a, "Mensagem") typed(a, "oi bia") enter(a)
wait(function() return ticks(a, "oi bia") end, "delivered: two ticks")
local plain = ticks(a, "oi bia")
see(b, "oi bia")
click(b, "Ana")
see(b, "online")
wait(function() return ticks(a, "oi bia") ~= plain end, "read: the ticks change colour")
click(b, "Mensagem") typed(b, "oi")
see(a, "Bia digitando")
typed(b, " ana") enter(b)
see(a, "oi ana")
gone(a, "digitando")

-- ===== group =====
back(a) click(a, "Novo grupo") click(a, "[ ] Bia")
click(a, "Nome do grupo") typed(a, "Mina") click(a, "Criar")
see(a, "Mina")
click(a, "Mensagem") typed(a, "tem ferro") enter(a)
back(b)
see(b, "Ana: tem ferro") click(b, "Mina") see(b, "tem ferro")

-- ===== drops and returns: nothing is lost, nothing doubles =====
back(a) click(a, "Bia")
back(b) click(b, "oi ana") -- the preview of the direct chat
W.drop = function(from, to) return from == 2 or to == 2 end
click(a, "Mensagem") typed(a, "na queda") enter(a)
see(a, " ...")
click(b, "Mensagem") typed(b, "voce caiu") enter(b)
see(a, "reconectando", 90000)
W.run(20000)
W.drop = nil
see(a, "voce caiu", 90000)
see(b, "na queda", 90000)
gone(a, " ...")
gone(a, "reconectando")
W.run(5000)
S.eq(times(a, "na queda"), 1, "sender sees it once")
S.eq(times(b, "na queda"), 1, "receiver sees it once")
S.eq(times(a, "voce caiu"), 1, "the one sent during the drop shows once")

-- ===== call =====
click(a, "Chamar")
see(a, "chamando Bia")
see(b, "Ana est\225 chamando")
wait(function() return notes >= 2 end, "the other computer's speaker plays")
click(b, "Atender")
see(a, "Ao vivo com Bia")
see(b, "Ao vivo com Ana")
click(a, "Escreva")
typed(a, "o") see(b, "Ana: o")
typed(a, "la") see(b, "Ana: ola")
enter(a) see(a, "Ana: ola")
click(b, "Desligar")
see(a, "desligou")
see(a, "Mensagem")

-- ===== ticket: another computer joins without a code, approved by whoever is at the screen =====
local CAIO = {uuid = "u-caio", name = "Caio"}
game.online[#game.online + 1] = CAIO
game.here[4] = {CAIO}
local c = computer(4)
c.browser("zap.local") -- by the name Zap registered
do -- browser() swaps loadfile for the one from test/sim.lua
  local lf = c.env.loadfile
  c.env.loadfile = function(p, m, e)
    if p == "/nexus/players.lua" then return load(PLAYERS, "=players", "t", c.env) end
    return lf(p, m, e)
  end
end
see(c, "Entrar em zap.local (pc1) como Caio?")
W.run(600)
click(c, "Sim")
see(c, "Novo grupo")
-- reconnects by itself, now verified: enters with no secret stored
local function saved() return (server.files["/zap/dados/zap-a.json"] or "") .. (server.files["/zap/dados/zap-b.json"] or "") end
wait(function() return saved():find('"u%-caio":{[^{}]-{[^{}]-}[^{}]-"tok":%[%]') end, "Caio should join verified", 30000)
W.run(3000)
see(c, "Novo grupo")
see(c, "Caio")
S.eq(server.env.__nexus_sessions[4].player.name, "Caio", "the server knows who it is")

for _, C in ipairs{a, b, c} do S.eq(C.text():find("error", 1, true), nil, "no script error on computer " .. C.id .. ": " .. C.text()) end
-- a second Zap on the network: the name already belongs to another, warns and goes on as pcN
local other = computer(5)
other.spawn(function() assert(other.env.loadfile("src/zap.lua"))() end)
wait(function() return other.text():find("sem o nome zap.local", 1, true) end, "the second Zap warns")
S.has(other.text(), "use http://pc5", "and says which address is valid")
S.eq(other.alive(), true, "and keeps running")
S.done("ZAP")
