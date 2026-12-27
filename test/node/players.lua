-- craftos.players sobre um players.lua falso que cumpre o contrato
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local FAKE = [[
local M = {}
local function wait() local t = os.startTimer(0.1) repeat local _, id = os.pullEvent("timer") until id == t end
function M.list() wait() return {{uuid = "u1", name = "Ana"}, {uuid = "u2", name = "Bia"}} end
function M.using() return {} end
function M.near(r) wait() if r > 32 then return nil, "raio maior que 32" end return {{uuid = "u1", name = "Ana", distance = 3}} end
function M.ticket(server, challenge) wait() return ("t-%d-%s"):format(server, challenge) end
function M.redeem(t) wait() if t ~= "t-5-xyz" then return nil, "bilhete invalido" end return {uuid = "u1", name = "Ana", from = 2, challenge = "xyz"} end
return M
]]
local function run(fake, code, events)
  local W = S.world()
  local C = W.computer(1)
  local loadfile_ = C.env.loadfile
  C.env.loadfile = function(p, m, e)
    if p == "/nexus/players.lua" then
      if fake then return load(fake, "=players", "t", e or C.env) end
      return nil, "File not found"
    end
    return loadfile_(p, m, e)
  end
  C.node("-e", code)
  W.run(100)
  for _, ev in ipairs(events or {}) do C.push(unpack(ev)) end
  W.run(30000)
  S.eq(C.alive(), false, "terminou")
  return C.text()
end
local unpack = table.unpack or unpack

S.eq(run(FAKE, [[
const { players } = require('craftos')
let n = 0
for (const name of ['join', 'leave', 'using']) players.on(name, p => {
  console.log(name, p)
  if (++n === 3) players.removeAllListeners()
})
players.list().then(async l => {
  console.log(l.map(p => p.name), await players.using(), await players.near(8))
  await players.near(99).catch(e => console.log(e.code, e.message))
})
]], {{"nexus_player_join", "u3", "Caio"}, {"nexus_player_using", "u1", "Ana"}, {"nexus_player_leave", "u3", "Caio"}}), table.concat({
  "join { name: 'Caio', uuid: 'u3' }",
  "using { name: 'Ana', uuid: 'u1' }",
  "leave { name: 'Caio', uuid: 'u3' }",
  "[ 'Ana', 'Bia' ] [] [ { distance: 3, name: 'Ana', uuid: 'u1' } ]",
  "ENOPLAYERS raio maior que 32",
}, "\n") .. "\n", "jogadores")

S.eq(run(FAKE, [[
const { players } = require('craftos')
players.ticket(5, 'xyz').then(async t => {
  console.log(t, await players.redeem(t))
  await players.redeem('outro').catch(e => console.log(e.code, e.message))
})
]]), "t-5-xyz { challenge: 'xyz', from: 2, name: 'Ana', uuid: 'u1' }\nENOPLAYERS bilhete invalido\n", "bilhete")

S.eq(run(nil, "require('craftos').players.list().catch(e => console.log(e.code))"), "ENOPLAYERS\n", "sem players.lua")
S.eq(run('return {list = function() return nil, "sem o mod" end}', "require('craftos').players.list().catch(e => console.log(e.code, e.message))"),
  "ENOPLAYERS sem o mod\n", "sem o mod")
S.done("PLAYERS")
