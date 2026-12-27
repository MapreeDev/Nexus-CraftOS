-- HTTP pela rede do jogo (rednet, com ou sem fio), para o navegador e o Node.
-- enderecos: http://pcN:porta/ (N = id do computador), localhost e 127.0.0.1
-- protocolo "nxh1": pedaco = {v=1, kind="q"|"s"|"e", id, seq, n, data}; o primeiro leva
-- port, method, path, headers (pedido), status, headers (resposta) ou code (erro).
-- Tudo que chega e tratado como nao confiavel.
local env = _ENV or getfenv()
local os = os
local M = {CHUNK = 8192, MAXBODY = 262144, TIMEOUT = 10}
local PROTO, MAXPARTIAL = "nxh1", 16
local MAXCHUNKS = math.ceil(M.MAXBODY / M.CHUNK)

-- portas em uso, visiveis a todos os programas deste computador
local G = env._G or _G
G.__nexus_ports = G.__nexus_ports or {}
local ports = G.__nexus_ports
local servers, pending, partial, count = {}, {}, {}, 0

function M.parse(url)
  local host, rest = tostring(url):match("^https?://([^/?#]+)([^#]*)")
  if not host then return nil end
  local name, port = host:lower():match("^([^:]+):?(%d*)$")
  if not name then return nil end
  local id = tonumber(name:match("^pc(%d+)$"))
  if name == "localhost" or name == "127.0.0.1" then id = os.getComputerID() end
  port = port == "" and 80 or tonumber(port)
  if not id or port < 1 or port > 65535 then return nil end
  if rest:sub(1, 1) ~= "/" then rest = "/" .. rest end
  return id, port, rest
end

local function online()
  local any = false
  if rednet and peripheral then
    for _, name in ipairs(peripheral.getNames()) do
      if peripheral.hasType(name, "modem") then
        if not rednet.isOpen(name) then rednet.open(name) end
        any = true
      end
    end
  end
  return any
end

local function send(to, kind, id, meta, body)
  local n = math.max(1, math.ceil(#body / M.CHUNK))
  for seq = 1, n do
    local msg = {v = 1, kind = kind, id = id, seq = seq, n = n, data = body:sub((seq - 1) * M.CHUNK + 1, seq * M.CHUNK)}
    if seq == 1 then for k, v in pairs(meta) do msg[k] = v end end
    if to == os.getComputerID() then os.queueEvent("nexus_net", to, msg)
    elseif not rednet.send(to, msg, PROTO) then return false end
  end
  return true
end

---------------------------------------------------------------- validacao
local function int(v, a, b) return type(v) == "number" and v % 1 == 0 and v >= a and v <= b end
local function headers(h)
  if type(h) ~= "table" then return nil end
  local out, n, size = {}, 0, 0
  for k, v in pairs(h) do
    if type(k) ~= "string" or type(v) ~= "string" or not k:match("^[%w%-_]+$") or v:find("[%z\r\n]") then return nil end
    n, size = n + 1, size + #k + #v
    out[k:lower()] = v
  end
  if n <= 32 and size <= 8192 then return out end
end
local CHECK = {
  q = function(m)
    if int(m.port, 1, 65535) and type(m.method) == "string" and #m.method <= 16 and m.method:match("^%u+$")
      and type(m.path) == "string" and #m.path <= 2048 and m.path:sub(1, 1) == "/" and not m.path:find("[%z\1-\32\127]") then
      local h = headers(m.headers)
      return h and {port = m.port, method = m.method, path = m.path, headers = h}
    end
  end,
  s = function(m)
    local h = headers(m.headers)
    return h and int(m.status, 100, 599) and {status = m.status, headers = h}
  end,
  e = function(m) return type(m.code) == "string" and #m.code <= 32 and {code = m.code} end,
}

---------------------------------------------------------------- recepcao
local function finish(id, ...)
  local p = pending[id]
  pending[id] = nil
  os.cancelTimer(p.timer)
  p.cb(...)
end

local function serve(from, id, req)
  local server = servers[req.port]
  if not server then
    if not ports[req.port] then send(from, "e", id, {code = "ECONNREFUSED"}, "") end
    return
  end
  local answered = false
  req.from = from
  server(req, function(status, h, body)
    if answered then return false end
    answered = true
    if #body > M.MAXBODY then status, h, body = 500, {}, "" end
    return send(from, "s", id, {status = status, headers = h}, body)
  end)
end

local function receive(from, m)
  if type(m) ~= "table" or m.v ~= 1 or not CHECK[m.kind] then return end
  if type(m.id) ~= "string" or #m.id > 64 or not int(m.n, 1, MAXCHUNKS) or not int(m.seq, 1, m.n)
    or type(m.data) ~= "string" or #m.data > M.CHUNK then return end
  if m.kind ~= "q" and not (pending[m.id] and pending[m.id].to == from) then return end
  local key = m.kind .. tostring(from) .. ":" .. m.id
  local p = partial[key]
  if m.seq == 1 then
    local meta = CHECK[m.kind](m)
    if not meta then return end
    -- porta de outra aba deste computador: ela mesma junta os pedacos
    if m.kind == "q" and not servers[meta.port] and ports[meta.port] then return end
    local now = os.epoch("utc")
    for k, old in pairs(partial) do
      if now - old.at > M.TIMEOUT * 1000 then partial[k], count = nil, count - 1 end
    end
    if not partial[key] then
      if count >= MAXPARTIAL then return end
      count = count + 1
    end
    p = {meta = meta, parts = {}, n = m.n, at = now}
    partial[key] = p
  end
  if not p or m.seq ~= #p.parts + 1 or m.n ~= p.n then return end
  p.parts[m.seq] = m.data
  if m.seq < p.n then return end
  partial[key], count = nil, count - 1
  local meta = p.meta
  meta.body = table.concat(p.parts)
  if m.kind == "q" then serve(from, m.id, meta)
  elseif m.kind == "s" then finish(m.id, nil, meta.status, meta.headers, meta.body)
  else finish(m.id, meta.code) end
end

-- true se o evento era desta rede
function M.event(e)
  if e[1] == "rednet_message" and e[4] == PROTO then receive(e[2], e[3]) return true end
  if e[1] == "nexus_net" then receive(e[2], e[3]) return true end
  if e[1] == "timer" then
    for id, p in pairs(pending) do
      if p.timer == e[2] then finish(id, "ETIMEDOUT") return true end
    end
  end
  return false
end

---------------------------------------------------------------- servidor e cliente
function M.listen(port, handler)
  if ports[port] then return "EADDRINUSE" end
  ports[port], servers[port] = true, handler
  online()
end
function M.close(port)
  if not servers[port] then return false end
  ports[port], servers[port] = nil, nil
  return true
end
function M.stop() for port in pairs(servers) do M.close(port) end end

local serial = 0
-- o = {url, method, headers, body, timeout (s)}; cb(erro) ou cb(nil, status, headers, body), sempre depois
function M.request(o, cb)
  local to, port, path = M.parse(o.url)
  serial = serial + 1
  local me = os.getComputerID()
  local id = me .. "-" .. os.epoch("utc") .. "-" .. serial .. "-" .. math.random(1000000000)
  pending[id] = {to = to, cb = cb, timer = os.startTimer(o.timeout or M.TIMEOUT)}
  local function refuse(code) os.queueEvent("nexus_net", to, {v = 1, kind = "e", id = id, seq = 1, n = 1, data = "", code = code}) end
  local body = o.body or ""
  if to == me and not ports[port] then refuse("ECONNREFUSED") return id end
  if to ~= me and not online() then refuse("ENETUNREACH") return id end
  if #body > M.MAXBODY then refuse("EMSGSIZE") return id end
  local meta = {port = port, method = (o.method or (o.body and "POST" or "GET")):upper(), path = (path:gsub(" ", "%%20")), headers = o.headers or {}}
  if not send(to, "q", id, meta, body) then refuse("ENETUNREACH") end
  return id
end
function M.cancel(id)
  local p = pending[id]
  if p then pending[id] = nil os.cancelTimer(p.timer) end
  return p ~= nil
end

---------------------------------------------------------------- no lugar do http do CraftOS (navegador)
-- os pedidos a enderecos do jogo viram os mesmos eventos http_success/http_failure; M.run() roda em paralelo
local function answer(status, h, body)
  local named = {}
  for k, v in pairs(h) do named[(k:gsub("^%a", string.upper):gsub("%-%a", string.upper))] = v end
  return {getResponseCode = function() return status end, getResponseHeaders = function() return named end,
    readAll = function() local s = body body = nil return s end, close = function() end}
end
function M.wrap(real)
  local W = setmetatable({}, {__index = real})
  function W.checkURL(u)
    if M.parse(u) then return true end
    return real.checkURL(u)
  end
  local function ask(o, method)
    M.request({url = o.url, method = method or o.method, headers = o.headers, body = o.body, timeout = o.timeout}, function(err, status, h, body)
      if err then os.queueEvent("http_failure", o.url, err)
      elseif status >= 400 then os.queueEvent("http_failure", o.url, "HTTP " .. status, answer(status, h, body))
      else os.queueEvent("http_success", o.url, answer(status, h, body)) end
    end)
  end
  function W.request(a, ...)
    if type(a) == "table" and M.parse(a.url) then ask(a) return true end
    return real.request(a, ...)
  end
  local function sync(method, o)
    ask(o, method)
    while true do
      local e, url, a, b = os.pullEvent()
      if url == o.url and e == "http_success" then return a end
      if url == o.url and e == "http_failure" then return nil, a, b end
    end
  end
  function W.get(a, ...)
    if type(a) == "table" and M.parse(a.url) then return sync("GET", a) end
    return real.get(a, ...)
  end
  function W.post(a, ...)
    if type(a) == "table" and M.parse(a.url) then return sync("POST", a) end
    return real.post(a, ...)
  end
  return W
end
function M.run() while true do M.event({os.pullEvent()}) end end

return M
