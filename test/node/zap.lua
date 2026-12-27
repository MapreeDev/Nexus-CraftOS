-- o Zap de verdade: o server.js no nosso Node (computador 1) e o navegador Nexus nos computadores 2 e 3.
-- De mentira so o players.lua e o modem (test/node/sim.lua).
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end

local ANA, BIA = {uuid = "u-ana", name = "Ana"}, {uuid = "u-bia", name = "Bia"}
local game = {online = {ANA, BIA}, here = {}, tickets = {}} -- here[id]: quem esta com a tela daquele computador aberta
local PLAYERS = [[
local M = {}
function M.list() return GAME.online end
function M.using() return GAME.here[os.getComputerID()] or {} end
-- o contrato do bilhete: preso aos dois computadores e ao desafio, uma vez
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
  S.eq(screen(a) .. "\n---\n" .. screen(b) .. "\n--- servidor\n" .. server.text() .. "\n--- js a\n" .. a.text() .. "\n--- js b\n" .. b.text(), "", what)
  S.done("ZAP")
  os.exit(1)
end
local function wait(pred, what, ms)
  local limit = W.now + (ms or 20000)
  while not pred() do
    if W.now >= limit then dump(what) end
    local t = W.now
    W.run(100)
    W.now = math.max(W.now, t + 100) -- sem timer no intervalo o relogio do mundo nao anda sozinho
  end
end
local function see(C, word, ms) wait(function() return find(C, word) end, "computador " .. C.id .. " devia mostrar " .. word, ms) end
local function gone(C, word, ms) wait(function() return not find(C, word) end, "computador " .. C.id .. " nao devia mostrar " .. word, ms) end
local function click(C, word)
  see(C, word)
  local x, y = find(C, word)
  C.push("mouse_click", 1, x, y) C.push("mouse_up", 1, x, y)
  W.run(300)
end
local function typed(C, s) for c in s:gmatch(".") do C.push("char", c) end W.run(300) end
local function enter(C) C.push("key", "enter") C.push("key_up", "enter") W.run(300) end
local function times(C, word) return select(2, screen(C):gsub(word, "")) end

-- o computador do servidor tem o mod: a conexao de quem aprovou passa a ser conferida
server.env.nexus_players = {redeem = function(t)
  local i = game.tickets[t]
  if i and i.server == 1 then game.tickets[t] = nil return i end
end}
server.spawn(function() assert(server.env.loadfile("src/zap.lua"))() end)
W.run(1000)
S.has(server.text(), "Zap em http://localhost:80", "o servidor sobe no nosso Node")
S.has(server.text(), "Zap tambem em http://zap.local", "e registra o nome")
-- a pagina inicial acha o servidor na rede do jogo
a.browser("")
see(a, "Zap", 30000)
click(a, "Zap")
b.browser("pc1")
local notes = 0 -- speaker no computador 3
b.env.peripheral = {getNames = function() return {"back", "left"} end, hasType = function(n, t) return t == (n == "left" and "speaker" or "modem") end,
  wrap = function() return {playNote = function() notes = notes + 1 return true end} end}

-- ===== vincular pelo codigo =====
local function login(C, p)
  see(C, "Abra a tela")
  local seen = #server.text()
  game.here[1] = {p}
  server.push("nexus_player_using", p.uuid, p.name)
  wait(function() return server.text():sub(seen + 1):find("%d%d%d%d%d%d") end, "o servidor mostra o codigo")
  local code = server.text():sub(seen + 1):match("%d%d%d%d%d%d")
  game.here[1] = {}
  click(C, "______") typed(C, code) enter(C)
  see(C, "Zap " .. p.name)
end
login(a, ANA)
login(b, BIA)

-- ===== mensagem, lido e digitando =====
see(a, "Bia  online")
click(a, "Bia")
click(a, "Mensagem") typed(a, "oi bia") enter(a)
see(a, "entregue")
see(b, "Ana (1)")
click(b, "Ana (1)")
see(b, "Ana: oi bia")
see(a, "lido")
click(b, "Mensagem") typed(b, "oi")
see(a, "Bia digitando")
typed(b, " ana") enter(b)
see(a, "Bia: oi ana")
gone(a, "digitando")

-- ===== grupo =====
click(a, "Voltar") click(a, "Novo grupo") click(a, "[ ] Bia")
click(a, "Nome do grupo") typed(a, "Mina") click(a, "Criar")
see(a, "Mina")
click(a, "Mensagem") typed(a, "tem ferro") enter(a)
click(b, "Voltar")
see(b, "Mina (1)") click(b, "Mina (1)") see(b, "Ana: tem ferro")

-- ===== cai e volta: nada se perde, nada dobra =====
click(a, "Voltar") click(a, "Bia")
click(b, "Voltar") click(b, "Ana  online")
W.drop = function(from, to) return from == 2 or to == 2 end
click(a, "Mensagem") typed(a, "na queda") enter(a)
see(a, "enviando")
click(b, "Mensagem") typed(b, "voce caiu") enter(b)
see(a, "reconectando", 90000)
W.run(20000)
W.drop = nil
see(a, "voce caiu", 90000)
see(b, "Ana: na queda", 90000)
gone(a, "enviando")
gone(a, "reconectando")
W.run(5000)
S.eq(times(a, "na queda"), 1, "quem enviou ve uma vez")
S.eq(times(b, "na queda"), 1, "quem recebeu ve uma vez")
S.eq(times(a, "voce caiu"), 1, "a que veio durante a queda aparece uma vez")

-- ===== chamada =====
click(a, "Chamar")
see(a, "chamando Bia")
see(b, "Ana est\225 chamando")
wait(function() return notes >= 2 end, "o speaker do outro computador toca")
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

-- ===== bilhete: outro computador entra sem codigo, com a aprovacao de quem esta na tela =====
local CAIO = {uuid = "u-caio", name = "Caio"}
game.online[#game.online + 1] = CAIO
game.here[4] = {CAIO}
local c = computer(4)
c.browser("zap.local") -- pelo nome que o Zap registrou
do -- browser() troca o loadfile pelo do test/sim.lua
  local lf = c.env.loadfile
  c.env.loadfile = function(p, m, e)
    if p == "/nexus/players.lua" then return load(PLAYERS, "=players", "t", c.env) end
    return lf(p, m, e)
  end
end
see(c, "Entrar em zap.local (pc1) como Caio?")
W.run(600)
click(c, "Sim")
see(c, "Zap Caio")
-- reconecta sozinho, agora verificado: entra sem segredo nenhum guardado
local function saved() return (server.files["/zap/dados/zap-a.json"] or "") .. (server.files["/zap/dados/zap-b.json"] or "") end
wait(function() return saved():find('"u%-caio":{[^{}]-{[^{}]-}[^{}]-"tok":%[%]') end, "Caio devia entrar verificado", 30000)
W.run(3000)
see(c, "Zap Caio")
S.eq(server.env.__nexus_sessions[4].player.name, "Caio", "o servidor sabe quem e")

for _, C in ipairs{a, b, c} do S.eq(C.text():find("error", 1, true), nil, "sem erro de script no computador " .. C.id .. ": " .. C.text()) end
-- um segundo Zap na rede: o nome ja e de outro, avisa e segue por pcN
local other = computer(5)
other.spawn(function() assert(other.env.loadfile("src/zap.lua"))() end)
wait(function() return other.text():find("sem o nome zap.local", 1, true) end, "o segundo Zap avisa")
S.has(other.text(), "use http://pc5", "e diz o endereco que vale")
S.eq(other.alive(), true, "e continua no ar")
S.done("ZAP")
