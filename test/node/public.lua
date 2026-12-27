-- server.listen(port, {public: true}) over a fake tunnel.lua that honours the contract
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local unpack = table.unpack or unpack

-- the fake tunnel: delivers the requests the test queues as "tunel" events
local function fake(log, why)
  return function(env)
    local M = {}
    function M.open(o)
      if why then return nil, why end
      log.port = o.port
      return {url = "https://exemplo.trycloudflare.test", close = function() log.closed = true end,
        run = function()
          while true do
            local _, req = env.os.pullEvent("tunel")
            o.onRequest(req, function(res) log[#log + 1] = res end)
          end
        end}
    end
    return M
  end
end
local function run(code, make, requests)
  local W = S.world()
  local C = W.computer(1)
  local loadfile_ = C.env.loadfile
  C.env.loadfile = function(p, m, e)
    if p == "/nexus/tunnel.lua" then
      if make then return function() return make(C.env) end end
      return nil, "File not found"
    end
    return loadfile_(p, m, e)
  end
  C.node("-e", code)
  W.run(100)
  for _, r in ipairs(requests or {}) do C.push("tunel", r) end
  W.run(30000)
  return C
end

local APP = [[
const http = require('http'), { WebSocketServer } = require('ws')
const server = http.createServer((req, res) => {
  if (req.url === '/sair') return server.close(() => console.log('fechado'))
  let body = ''
  req.on('data', d => { body += d })
  req.on('end', () => setTimeout(() => {
    res.writeHead(201, { 'x-de': 'pc1' })
    res.end(req.method + ' ' + req.url + ' ' + body + ' ' + req.socket.remoteAddress)
  }, 100))
})
new WebSocketServer({ server })
server.listen(3000, { public: true }, () => console.log(server.publicUrl))
]]
local log = {}
local C = run(APP, fake(log), {
  {method = "POST", path = "/a?b=1", headers = {["content-type"] = "text/plain"}, body = "ol\195\161"},
  {method = "GET", path = "/ws", headers = {upgrade = "websocket", connection = "Upgrade"}, body = ""},
  {method = "GET", path = "/sair", headers = {}, body = ""},
})
S.eq(C.text(), "https://exemplo.trycloudflare.test\nfechado\n", "public url and close")
S.eq(log.port, 3000, "port label")
local ws, post
for _, r in ipairs(log) do if r.status == 426 then ws = r elseif r.status == 201 then post = r end end
S.has(ws and ws.body, "WebSocket", "websocket through the tunnel refused clearly")
S.eq(post and post.body, "POST /a?b=1 ol\195\161 tunnel", "request and reply")
S.eq(post and post.headers["x-de"], "pc1", "header")
S.eq(log.closed, true, "tunnel closed")
S.eq(C.alive(), false, "close releases the program")

local ERR = "require('http').createServer().on('error', e => console.log(e.code, e.message)).listen(3000, {public: true}, () => console.log('no ar'))"
C = run(ERR, fake({}, "sem relay"))
S.eq(C.text(), "ETUNNEL sem relay\n", "tunnel error")
S.eq(C.alive(), false, "error releases the port")
C = run(ERR, nil)
S.has(C.text(), "ETUNNEL", "no tunnel.lua")

-- without public: true the tunnel is not even loaded
C = run("const s = require('http').createServer().listen(3000, () => { console.log(s.publicUrl); s.close() })",
  function() error("was not meant to open the tunnel") end)
S.eq(C.text(), "undefined\n", "default only on the game network")
S.done("PUBLIC")
