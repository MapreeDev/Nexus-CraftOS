-- the dns module, require('craftos').dns and server.listen({port, name}) in our Node, with and without the mod
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")

local SERVER = [[
const http = require('http')
const { WebSocketServer } = require('ws')
const server = http.createServer((req, res) => res.end('ola ' + req.headers.host))
new WebSocketServer({ server }).on('connection', s => s.on('message', m => s.send('eco ' + m)))
server.listen({ port: 8080, name: 'Zap' }, () => console.log('no ar'))
server.on('error', e => console.log('erro ' + e.code + ' ouvindo ' + server.listening))
setTimeout(() => server.close(() => console.log('fechou')), 20000)
]]
local CLIENT = [[
const dns = require('dns')
const http = require('http')
const WebSocket = require('ws')
const craftos = require('craftos')
const say = (...a) => console.log(a.join(' '))
async function main() {
  await new Promise(done => dns.lookup('zap.local', (e, address, family) => { say('lookup', e, address, family); done() }))
  await new Promise(done => dns.lookup('nada.local', e => { say('lookup', e.code, e.hostname); done() }))
  await new Promise(done => dns.resolve4('ZAP.local', (e, list) => { say('resolve4', list); done() }))
  say('promises', (await dns.promises.lookup('zap.local')).address, (await require('dns/promises').resolve4('pc9'))[0])
  say('all', (await dns.promises.lookup('localhost', { all: true }))[0].address)
  say('internet', (await dns.promises.lookup('example.test').catch(e => e)).code)
  say('sem .local', (await dns.promises.lookup('zap').catch(e => e)).code)
  const info = await craftos.dns.lookup('zap')
  say('craftos', info.name, info.host, info.id, info.port)
  say('lista', (await craftos.dns.list()).map(r => r.name + ' ' + r.host + ' ' + r.port + ' ' + r.up).join(';'))
  say('registrar', await craftos.dns.register('meu', 81))
  say('de outro', (await craftos.dns.register('zap', 81).catch(e => e)).code)
  say('invalido', (await craftos.dns.register('pc1', 81).catch(e => e)).code, (await craftos.dns.register('x', 'y').catch(e => e)).code)
  say('nada', (await craftos.dns.lookup('nada').catch(e => e)).code)
  await craftos.dns.register('solto', 82)
  await craftos.dns.unregister('solto')
  say('solto', (await craftos.dns.lookup('solto').catch(e => e)).code)
  http.get('http://zap.local/', res => res.setEncoding('utf8').on('data', d => say('http', d)))
  const ws = new WebSocket('ws://zap.local/')
  ws.on('open', () => ws.send('oi'))
  ws.on('message', m => { say('ws', m); ws.close() })
}
main()
]]
local CLOSED = [[
const http = require('http')
const s = http.createServer()
s.listen({ port: 80, name: 'breve' }, () => console.log('should not'))
s.close()
]]

local function world(mod)
  local W, reg = S.world(), {}
  local function computer(id, files)
    local C = W.computer(id, {files = files})
    if mod then C.env.nexus_dns = S.dns(reg, id) end
    return C
  end
  return W, computer, reg
end
local function run(W, ms) local t = W.now + ms W.run(ms) W.now = math.max(W.now, t) end

for _, mod in ipairs{true, false} do
  local how = mod and "with mod: " or "without mod: "
  local W, computer, reg = world(mod)
  local server, client = computer(4, {["/s.js"] = SERVER}), computer(7, {["/c.js"] = CLIENT, ["/b.js"] = CLOSED, ["/s.js"] = SERVER})
  server.node("/s.js")
  run(W, 1500)
  S.has(server.text(), "no ar", how .. "listen with name: " .. server.text())
  client.node("/c.js")
  run(W, 12000)
  local out = client.text()
  for _, line in ipairs{"lookup  pc4 4", "lookup ENOTFOUND nada.local", "resolve4 pc4", "promises pc4 pc9", "all pc7",
    "internet ENOTFOUND", "sem .local ENOTFOUND", "craftos zap.local pc4 4 8080", "lista zap.local pc4 8080 true",
    "registrar meu.local", "de outro EEXIST", "invalido EINVAL EINVAL", "nada ENOTFOUND", "solto ENOTFOUND",
    "http ola zap.local", "ws eco oi"} do
    S.has(out, line .. "\n", how .. line)
  end
  S.eq(client.alive(), false, how .. "the client ends")
  if mod then
    S.eq(reg.meu.id, 7, "ownership stays after the program exits")
    S.eq(reg.meu.up, false, "but offline")
  end

  -- another's name: the server does not keep listening and warns
  local second = computer(9, {["/s.js"] = SERVER})
  second.node("/s.js")
  run(W, 1500)
  S.has(second.text(), "erro EEXIST ouvindo false", how .. "name taken: " .. second.text())
  S.eq(second.text():find("no ar", 1, true), nil, how .. "does not announce")

  -- closing before the registration answers does not leave the name online
  client.node("/b.js")
  run(W, 3000)
  S.eq(client.text():find("should not", 1, true), nil, how .. "closed before")
  if mod then S.eq(reg.breve.up, false, "closed before: offline") end

  run(W, 30000)
  S.has(server.text(), "fechou", how .. "fechou")
  if mod then
    S.eq(reg.zap.id, 4, "ownership after closing")
    S.eq(reg.zap.up, false, "server.close: offline")
  end
end

-- without the mod, the dispute shows in the terminal of the querier
do
  local W, computer = world(false)
  local function fake(id)
    local C = computer(id)
    C.spawn(function()
      C.env.rednet.open("back")
      while true do
        local _, from, m, proto = C.env.os.pullEvent("rednet_message")
        if proto == "nxdns" and m.t == "q" then C.env.rednet.send(from, {v = 1, t = "a", id = m.id, names = {{name = "zap", port = 80}}}, proto) end
      end
    end)
  end
  fake(2) fake(3)
  local c = computer(7)
  run(W, 100)
  c.node("-e", "require('dns').lookup('zap.local', () => {})")
  run(W, 3000)
  S.has(c.text(), "zap.local em disputa", "node warning")
end
S.done("NODE DNS")
