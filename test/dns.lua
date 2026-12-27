-- the game network's DNS (names.lua + net.lua hooks): with the mod (nexus_dns) and without it (rednet)
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")

-- a host program: serves HTTP and WebSocket on the port and registers the name
local function serve(C, name, port, tag)
  C.spawn(function()
    local net = assert(C.env.loadfile("/nexus/net.lua"))()
    C.host = net
    net.listen(port, function(req, reply) reply(200, {["x-host"] = req.headers.host or ""}, tag .. req.path) end)
    net.upgrade(port, function(conn) conn.on = {message = function(d) conn:send(tag .. ":" .. d) end} return true end)
    if name then net.names().register(name, port, function(code) C.reg = code or "ok" end) end
    net.run()
  end)
end
local function client(C)
  C.spawn(function() C.net = assert(C.env.loadfile("/nexus/net.lua"))() C.net.run() end)
end
local function after(W, ms) local t = W.now + ms W.run(ms) W.now = math.max(W.now, t) end
local function get(W, C, url, o)
  local out, host, computer = "no response"
  o = o or {}
  o.url, o.timeout = url, 3
  C.net.request(o, function(err, _, h, body, from) out, host, computer = err or body, h and h["x-host"], from end)
  after(W, 4000)
  return out, host, computer
end
local function world(mod)
  local W, reg = S.world(), {}
  local function computer(id)
    local C = W.computer(id)
    if mod then C.env.nexus_dns = S.dns(reg, id) end
    return C
  end
  return W, computer, reg
end

for _, mod in ipairs{true, false} do
  local how = mod and "with the mod: " or "without the mod: "
  local W, computer, reg = world(mod)
  local host, c, other = computer(4), computer(7), computer(9)
  serve(host, "zap", 8080, "quatro")
  client(c)
  after(W, 1500)
  S.eq(host.reg, "ok", how .. "registration")

  -- the registered port applies when the address has no port; Host shows the name
  local body, h, from = get(W, c, "http://ZAP.local/a")
  S.eq(body, "quatro/a", how .. "opens by name")
  S.eq(h, "ZAP.local", how .. "Host header")
  S.eq(from, 4, how .. "which computer it came from")
  S.eq(get(W, c, "http://zap.local:8080/b"), "quatro/b", how .. "port written")
  S.eq(get(W, c, "http://zap.local:81/b"), "ECONNREFUSED", how .. "port written beats the registered one")
  S.eq(get(W, c, "http://nada.local/"), "ENOTFOUND", how .. "name that does not exist")
  S.eq(get(W, c, "http://a.b.local/"), "ENOTFOUND", how .. "invalid name")

  -- on the same computer, another program reaches the name without the network
  client(host)
  after(W, 100)
  S.eq(get(W, host, "http://zap.local/eu"), "quatro/eu", how .. "same computer")

  -- ws://
  local heard = {}
  local conn
  conn = c.net.connect("ws://zap.local/s", {}, {open = function() conn:send("oi") end,
    message = function(d) heard[#heard + 1] = d end, error = function(e) heard[#heard + 1] = "erro " .. e end})
  after(W, 2000)
  S.eq(table.concat(heard, ","), "quatro:oi", how .. "websocket by name")
  conn:close(1000)
  heard = {}
  c.net.connect("ws://nada.local/", {}, {error = function(e) heard[#heard + 1] = e end})
  local early = c.net.connect("ws://zap.local/", {}, {open = function() heard[#heard + 1] = "abriu" end})
  early:close() -- before the name is resolved
  after(W, 2000)
  S.eq(table.concat(heard, ","), "o nome nada.local n\227o existe na rede do jogo", how .. "websocket without name")

  -- the name changes owner: within the cache window the stored answer is checked when the target refuses
  S.eq(get(W, c, "http://zap.local/c"), "quatro/c", how .. "before")
  host.host.close(8080)
  serve(other, "zap", 90, "nove")
  if mod then reg.zap = nil end
  after(W, 1500)
  S.eq(other.reg, "ok", how .. "new owner")
  local t = W.now
  c.net.request({url = "http://zap.local/d", timeout = 3}, function(err, _, _, b) heard = err or b end)
  W.run(100)
  c.net.request({url = "http://zap.local/d2", timeout = 3}, function() end)
  after(W, 4000)
  S.eq(heard, "nove/d", how .. "target refused: query again")

  -- the cache expires: with no failure at all, after the window the new registration applies
  if mod then
    S.eq(get(W, c, "http://zap.local/e"), "nove/e", how .. "cache")
    reg.zap = {name = "zap", id = 4, port = 8080, up = true}
    host.host.listen(8080, function(_, reply) reply(200, {}, "quatro de novo") end)
    local out
    c.net.request({url = "http://zap.local/", timeout = 3}, function(err, _, _, b) out = err or b end)
    after(W, 1000)
    S.eq(out, "nove/", how .. "cache still valid")
    after(W, 11000)
    S.eq(get(W, c, "http://zap.local/"), "quatro de novo", how .. "cache expired")
    -- the computer vanished: the timeout runs out and the new query reaches the current owner
    host.gone = true
    reg.zap = {name = "zap", id = 9, port = 90, up = true}
    local moved
    c.net.request({url = "http://zap.local/g", timeout = 3}, function(err, _, _, b) moved = err or b end)
    after(W, 8000)
    S.eq(moved, "nove/g", how .. "target did not answer")
  end
end

-- with the mod: the name belongs to whoever registered it; ownership stays while offline
do
  local W, computer, reg = world(true)
  local a, b = computer(4), computer(9)
  serve(a, "zap", 80, "a")
  after(W, 500)
  serve(b, "zap", 81, "b")
  after(W, 500)
  S.eq(b.reg, "EEXIST", "name already owned")
  a.host.close(80)
  S.eq(reg.zap.up, false, "server closed: offline")
  S.eq(reg.zap.id, 4, "ownership stays")
  client(b)
  after(W, 100)
  S.eq(get(W, b, "http://zap.local/"), "ECONNREFUSED", "target offline")
  local why
  S.eq(b.net.names().unregister("zap"), "EACCES", "only the owner releases")
  S.eq(a.host.names().unregister("Zap.local"), nil, "the owner releases")
  S.eq(reg.zap, nil, "released")
  a.host.names().register("pc3", 80, function(code) why = code end)
  after(W, 100)
  S.eq(why, "EINVAL", "pcN is reserved")
end

-- without the mod: the sender can lie about the name
do
  local W, computer = world(false)
  local good, c, late = computer(4), computer(7), computer(9)
  serve(good, "zap", 80, "bom")
  client(c)
  after(W, 1500)
  S.eq(get(W, c, "http://zap.local/"), "bom/", "known")
  S.eq(c.net.warning("http://zap.local/"), nil, "no dispute")
  -- whoever arrives later through the front door is refused
  serve(late, "zap", 80, "tarde")
  after(W, 1500)
  S.eq(late.reg, "EEXIST", "name in use on the network")
  -- the impostor answers anyway, and first: forges a rednet with the name
  local forger = computer(2)
  serve(forger, nil, 80, "forjado")
  forger.spawn(function()
    forger.env.rednet.open("back")
    while true do
      local _, from, msg, proto = forger.env.os.pullEvent("rednet_message")
      if proto == "nxdns" and msg.t == "q" then
        forger.env.rednet.send(from, {v = 1, t = "a", id = msg.id, names = {{name = "zap", port = 80, id = 4}, {name = "<x>", port = 80}}}, "nxdns")
      end
    end
  end)
  after(W, 12000) -- the cache expired
  S.eq(get(W, c, "http://zap.local/"), "bom/", "dispute: the already-known one applies")
  S.eq(c.net.warning("http://zap.local/x"), "zap.local em disputa: usando pc4", "o usuario e avisado")
  -- forged with no competition: nothing in rednet stops it
  good.gone = true
  after(W, 12000)
  S.eq(get(W, c, "http://zap.local/"), "forjado/", "only the impostor answers")
  S.eq(c.net.warning("http://zap.local/"), "zap.local agora \233 pc2 (era pc4)", "owner change warned")
  -- whoever closes the program stops answering
  local sites
  c.net.names().list(function(l) sites = l end)
  after(W, 1500)
  S.eq(sites and #sites, 1, "lists those that answer, without invalid names")
  S.eq(sites and sites[1].id, 2, "the number comes from the sender, not the message")
end
S.done("DNS")
