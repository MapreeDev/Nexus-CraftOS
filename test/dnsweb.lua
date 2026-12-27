-- the browser by name: address bar, origin, fetch, ws://, ticket bound to the number, local/network page and errors
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local PLAYERS = [[
local M = {}
function M.using() return {{uuid = "u-ana", name = "Ana"}} end
function M.ticket(server, challenge) GAME.asked[#GAME.asked + 1] = server .. " " .. challenge return "bilhete" end
function M.redeem() end
return M
]]
local PAGE = [==[<title>Zap</title><p>pagina do zap</p><p id=o>-</p><p id=f>-</p><p id=w>-</p><p id=t>-</p><button id=b>Entrar</button><script>
document.getElementById('o').textContent = 'origem ' + location.origin
fetch('/eco').then(r => r.text()).then(t => { document.getElementById('f').textContent = 'fetch ' + t })
var s = new WebSocket('ws://zap.local/s')
s.onopen = () => s.send('oi')
s.onmessage = e => { document.getElementById('w').textContent = 'ws ' + e.data }
document.getElementById('b').onclick = () => nexus.ticket('abc').then(t => { document.getElementById('t').textContent = 'recebeu ' + t })
</script>]==]

local W, reg, game = S.world(), {}, {asked = {}}
local function computer(id)
  local C = W.computer(id)
  C.env.nexus_dns = S.dns(reg, id)
  return C
end
local function serve(id, name)
  local server = computer(id)
  server.spawn(function()
  local net = assert(server.env.loadfile("/nexus/net.lua"))()
  net.listen(80, function(req, reply)
    if req.path == "/eco" then return reply(200, {["content-type"] = "text/plain"}, req.headers.host) end
    reply(200, {["content-type"] = "text/html"}, PAGE)
  end)
  net.upgrade(80, function(conn) conn.on = {message = function(d) conn:send("eco " .. d) end} return true end)
  net.names().register(name, 80, function() end)
  net.run()
  end)
end
serve(4, "zap")
local long = ("n"):rep(32)
serve(6, long)
local b = computer(2)
W.run(500)
b.browser("zap.local")
local lf = b.env.loadfile
b.env.GAME = game
b.env.loadfile = function(p, m, e)
  if p == "/nexus/players.lua" then return load(PLAYERS, "=players", "t", b.env) end
  return lf(p, m, e)
end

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
  S.done("DNSWEB")
  os.exit(1)
end
local function click(word)
  see(word)
  local x, y = find(word)
  b.push("mouse_click", 1, x, y) b.push("mouse_up", 1, x, y)
  run(700)
end
local function go(address)
  for c in address:gmatch(".") do b.push("char", c) end
  b.push("key", "enter")
  run(700)
end

see("pagina do zap")
S.has(b.screen():match("^[^\n]*"), "zap.local", "the bar shows the name")
see("origem http://zap.local")
see("fetch zap.local")
see("ws eco oi")
click("Entrar")
see("Entrar em zap.local (pc4) como Ana?")
run(600)
click("Sim")
see("recebeu bilhete")
S.eq(game.asked[1], "4 abc", "the ticket is for the computer's number, not the name")

-- another page, and back by name only in the bar
go("nada.local")
see("n\227o existe na rede do jogo")
go("zap.local")
see("pagina do zap")

go("local/rede")
see("pc4, porta 80")
click("zap.local")
see("pagina do zap")
for _, e in pairs(reg) do e.up = false end
go("local/rede")
see("Nenhum site .local no ar")

go("nada.local")
see("n\227o existe na rede do jogo")
go("ws://zap.local")
see("pagina do zap")

-- long name: the notice uses two lines and does not cut off who is joining
go(long .. ".local")
see("pagina do zap")
click("Entrar")
see("Entrar em pc6 como Ana?")
S.has(b.screen(), long .. ".local ", "the whole name shows")
S.eq(b.text():find("error", 1, true), nil, "no script error: " .. b.text())

-- without the mod, the name that now belongs to another computer shows in the status bar
W = S.world()
local function host(id)
  local C = W.computer(id)
  C.spawn(function()
    local net = assert(C.env.loadfile("/nexus/net.lua"))()
    net.listen(80, function(_, reply) reply(200, {["content-type"] = "text/html"}, "<p>sou o pc" .. id .. "</p>") end)
    net.names().register("zap", 80, function() end)
    net.run()
  end)
  return C
end
local first = host(4)
b = W.computer(2)
run(1500)
b.browser("zap.local")
see("sou o pc4")
first.gone = true
host(9)
run(12000)
go("zap.local")
see("sou o pc9")
see("zap.local agora \233 pc9 (era pc4)")

-- with the mod: a new owner of the name inherits neither cookies nor localStorage, and a page that is
-- still open does not talk to it
local KEEP = [==[<title>Keep</title><p id=s>-</p><p id=c>-</p><p id=f>-</p><p id=w>-</p><button id=g>again</button><script>
document.getElementById('s').textContent = 'stored ' + (localStorage.getItem('tok') || 'none')
document.getElementById('c').textContent = 'cookie ' + (document.cookie || 'none')
localStorage.setItem('tok', 'secret')
document.cookie = 'js=1'
document.getElementById('g').onclick = () => {
  fetch('/eco').then(r => r.text()).then(t => { document.getElementById('f').textContent = 'got ' + t },
    () => { document.getElementById('f').textContent = 'fetch refused' })
  var s = new WebSocket('ws://zap.local/s')
  s.onopen = () => { s.send('secret') }
  s.onclose = () => { document.getElementById('w').textContent = 'ws refused' }
}
</script>]==]
W, reg = S.world(), {}
local seen = {[4] = {}, [9] = {}}
local function keeper(id)
  local server = computer(id)
  server.spawn(function()
    local net = assert(server.env.loadfile("/nexus/net.lua"))()
    net.listen(80, function(req, reply)
      seen[id][#seen[id] + 1] = req.path .. " " .. (req.headers.cookie or "-")
      if req.path == "/eco" then return reply(200, {["content-type"] = "text/plain"}, "eco") end
      reply(200, {["content-type"] = "text/html", ["set-cookie"] = "h=" .. id}, KEEP)
    end)
    net.upgrade(80, function(conn) seen[id][#seen[id] + 1] = "ws" conn.on = {message = function() end} return true end)
    if id == 4 then net.names().register("zap", 80, function() end) end
    net.run()
  end)
end
keeper(4)
keeper(9)
b = computer(2)
run(500)
b.browser("zap.local")
see("stored none")
go("zap.local")
see("stored secret")
see("cookie h=4; js=1")
S.eq(seen[4][#seen[4]], "/ h=4; js=1", "the owner receives its cookies")
reg.zap.id = 9
run(12000)
click("again")
see("fetch refused")
see("ws refused")
S.eq(table.concat(seen[9], ","), "", "nothing from the old page reaches the new owner")
go("zap.local")
see("stored none")
see("cookie h=9")
S.eq(seen[9][1], "/ -", "no cookie of the previous owner")
S.done("DNSWEB")
