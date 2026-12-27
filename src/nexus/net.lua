-- HTTP over the game network (rednet, wired or wireless), for the browser and Node.
-- addresses: http://pcN:port/ (N = computer id), localhost, 127.0.0.1 and name.local (names.lua)
-- protocol "nxh1": chunk = {v=1, kind="q"|"s"|"e", id, seq, n, data}; the first one carries
-- port, method, path, headers (request), status, headers (response) or code (error).
-- Everything that arrives is treated as untrusted.
-- WebSocket (kind="w"): a connection with numbered frames, acknowledged and resent, ping and drop detection;
-- internet addresses use the CraftOS http.websocket.
-- Verification (M.verify, only with the nexus-relay as a mod): the client draws a key and sends it INSIDE the
-- challenge of a ticket, which only the destination computer reads, through the game server; from then on each
-- message carries a counter and an HMAC (auth.lua). kind="h": hi, ok, lost.
local env = _ENV or getfenv()
local os = os
local M = {CHUNK = 8192, MAXBODY = 262144, TIMEOUT = 10}
local PROTO, MAXPARTIAL = "nxh1", 16
local MAXCHUNKS = math.ceil(M.MAXBODY / M.CHUNK)

-- ports in use, visible to all programs on this computer
local G = env._G or _G
G.__nexus_ports = G.__nexus_ports or {}
local ports = G.__nexus_ports
local servers, pending, partial, count = {}, {}, {}, 0
local serial = 0
-- keys per computer on the other side: {key, n = send counter, marks = accepted ones, player = who it is}
G.__nexus_sessions = G.__nexus_sessions or {}
local sessions = G.__nexus_sessions
local hello, mine = {}, {} -- verifications in progress, and those this program made
local DIR = debug.getinfo(1, "S").source:match("^@(.*)/")
local t = assert(loadfile(DIR .. "/i18n.lua", nil, env))(DIR).t
local lib
local function auth()
  lib = lib or assert(loadfile(DIR .. "/auth.lua", nil, env))()
  return lib
end

function M.parse(url)
  local scheme, host, rest = tostring(url):match("^(%a+)://([^/?#]+)([^#]*)")
  scheme = scheme and scheme:lower()
  if not (scheme == "http" or scheme == "https" or scheme == "ws" or scheme == "wss") then return nil end
  local name, port = host:lower():match("^([^:]+):?(%d*)$")
  if not name then return nil end
  local id = tonumber(name:match("^pc(%d+)$"))
  if name == "localhost" or name == "127.0.0.1" then id = os.getComputerID() end
  if port ~= "" then port = tonumber(port)
    if port < 1 or port > 65535 then return nil end
  elseif not id then port = nil
  else port = 80 end
  -- name.local: the computer (and the port, if the address lacks it) comes from DNS at request time
  if not id and name:match("^[%w%-%.]+%.local$") then id = name end
  if not id then return nil end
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

local names
function M.names()
  if not names then
    names = assert(loadfile(DIR .. "/names.lua", nil, env))(online)
    names.onwarn = M.onwarn
  end
  return names
end

-- session: signs with the key and the next counter
local function emit(to, msg, session)
  if type(to) ~= "number" then return false end -- name not resolved yet
  if session then
    session.n = session.n + 1
    msg.nonce = session.n
    msg.mac = auth().seal(session.key, os.getComputerID(), to, msg)
  end
  if to == os.getComputerID() then os.queueEvent("nexus_net", to, msg) return true end
  return rednet and rednet.send(to, msg, PROTO)
end
local function signed(from, msg, session)
  return session ~= nil and type(msg.mac) == "string" and msg.mac == auth().seal(session.key, from, os.getComputerID(), msg)
end
local function newId()
  serial = serial + 1
  return os.getComputerID() .. "-" .. os.epoch("utc") .. "-" .. serial .. "-" .. math.random(1000000000)
end

local function send(to, kind, id, meta, body, session)
  local n = math.max(1, math.ceil(#body / M.CHUNK))
  for seq = 1, n do
    local msg = {v = 1, kind = kind, id = id, seq = seq, n = n, data = body:sub((seq - 1) * M.CHUNK + 1, seq * M.CHUNK)}
    if seq == 1 then for k, v in pairs(meta) do msg[k] = v end end
    if not emit(to, msg, session) then return false end
  end
  return true
end

---------------------------------------------------------------- validation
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

---------------------------------------------------------------- websocket
M.WS = {WINDOW = 16, RTO = 1, RETRIES = 8, PING = 5, DEAD = 20, MAXQUEUE = 1048576, MAXCONN = 64, PERPEER = 16}
local W_ = M.WS
G.__nexus_conns = G.__nexus_conns or {} -- connections of this computer: another tab handles its own
local taken = G.__nexus_conns
local conns, nconns, clock, due = {}, 0, nil, nil
local web = {} -- url -> internet connection

local function now() return os.epoch("utc") end
local function control(to, t, id, side, more, session)
  local msg = {v = 1, kind = "w", t = t, id = id, s = side}
  for k, v in pairs(more or {}) do msg[k] = v end
  emit(to, msg, session)
end
local function arm() if not clock and nconns > 0 then clock, due = os.startTimer(0.5), now() + 2000 end end

local function drop(c)
  if conns[c.key] then conns[c.key], taken[c.key], nconns = nil, nil, nconns - 1 end
end
local function closed(c, code, reason, clean)
  if c.done then return end
  c.done, c.state = true, "closed"
  if c.host and code ~= 1000 then names.forget(c.host) end -- the name may have changed owner
  if code ~= 1000 and code ~= 1005 and not clean and c.on.error then c.on.error(reason ~= "" and reason or t("net.connection_lost")) end
  if c.on.close then c.on.close(code, reason, clean) end
end
local function abort(c, code, reason) drop(c) closed(c, code, reason or "", false) end

local function transmit(c, f)
  c.sent = now()
  control(c.peer, f.t, c.id, c.side, f, c.auth)
end
local function pump(c)
  while #c.unacked < W_.WINDOW and c.queue[c.head] do
    local f = c.queue[c.head]
    c.queue[c.head], c.head = nil, c.head + 1
    c.queued = c.queued - #(f.data or "")
    c.seq = c.seq + 1
    f.seq = c.seq
    if not c.unacked[1] then c.since = now() end
    c.unacked[#c.unacked + 1] = f
    transmit(c, f)
  end
end
local function push(c, f)
  c.tail = c.tail + 1
  c.queue[c.tail], c.queued = f, c.queued + #(f.data or "")
  pump(c)
end

local Conn = {}
Conn.__index = Conn
function Conn:send(data, binary)
  if self.state ~= "open" then return false end
  if #data > M.MAXBODY or self.queued + #data > W_.MAXQUEUE then return false end
  local n = math.max(1, math.ceil(#data / M.CHUNK))
  for i = 1, n do push(self, {t = "d", bin = binary and true or false, last = i == n, data = data:sub((i - 1) * M.CHUNK + 1, i * M.CHUNK)}) end
  return true
end
function Conn:close(code, reason)
  if self.done or self.state == "closing" then return end
  if self.state == "connecting" then
    control(self.peer, "r", self.id, self.side, {code = "ECONNRESET"}, self.auth)
    return abort(self, 1006)
  end
  self.state, self.mine = "closing", {code = code or 1005, reason = (reason or ""):sub(1, 123)}
  push(self, {t = "c", code = self.mine.code, reason = self.mine.reason})
end

-- drops without a handshake: the other side gets a reset
function Conn:terminate()
  if self.done then return end
  control(self.peer, "r", self.id, self.side, {code = "ECONNRESET"}, self.auth)
  abort(self, 1006)
end

local function newConn(peer, id, side, on)
  local c = setmetatable({peer = peer, id = id, side = side, on = on, state = "connecting", key = peer .. ":" .. id .. ":" .. side,
    queue = {}, queued = 0, head = 1, tail = 0, unacked = {}, seq = 0, got = 0, ahead = {}, parts = {}, size = 0,
    tries = 0, heard = now(), sent = now(), since = now()}, Conn)
  conns[c.key], taken[c.key], nconns = c, true, nconns + 1
  arm()
  return c
end

-- frame in order
local function take(c, m)
  if m.t == "a" then
    if c.state == "connecting" then
      c.state = "open"
      if c.on.open then c.on.open(m.protocol or "") end
    end
  elseif m.t == "d" then
    if c.state == "closed" then return end
    c.size = c.size + #m.data
    if c.size > M.MAXBODY then return abort(c, 1009, t("net.message_too_big")) end
    c.parts[#c.parts + 1] = m.data
    if m.last then
      local data = table.concat(c.parts)
      c.parts, c.size = {}, 0
      if c.state == "open" and c.on.message then c.on.message(data, m.bin) end
    end
  elseif m.t == "c" then
    if c.state == "closing" then closed(c, c.mine.code, c.mine.reason, true)
    else
      push(c, {t = "c", code = m.code, reason = m.reason})
      closed(c, m.code, m.reason, true)
    end
  end
end

local function frame(m)
  if m.t == "d" then
    return type(m.data) == "string" and #m.data <= M.CHUNK and type(m.bin) == "boolean" and type(m.last) == "boolean"
  elseif m.t == "c" then return int(m.code, 1000, 4999) and type(m.reason) == "string" and #m.reason <= 123
  elseif m.t == "a" then return m.protocol == nil or type(m.protocol) == "string" and #m.protocol <= 128
  end
  return false
end

-- signed request for a port of this program: the session is checked; otherwise it sends "lost". Returns the
-- session, or false (nothing to do)
local function trusted(from, m)
  local session = sessions[from]
  if signed(from, m, session) then return session end
  emit(from, {v = 1, kind = "h", t = "lost"})
  return false
end
-- the counter only moves forward: a captured message sent again is not valid
local function fresh(session, port, nonce)
  if type(nonce) ~= "number" or nonce <= (session.marks[port] or 0) then return false end
  session.marks[port] = nonce
  return true
end

local function opening(from, m)
  if not (int(m.port, 1, 65535) and type(m.path) == "string" and #m.path <= 2048 and m.path:sub(1, 1) == "/"
    and not m.path:find("[%z\1-\32\127]")) then return end
  local h = headers(m.headers)
  if not h then return end
  local server, session = servers[m.port], nil
  if server and m.mac ~= nil then
    session = trusted(from, m)
    if not (session and fresh(session, m.port, m.nonce)) then return end
  end
  local function refuse(code) control(from, "r", m.id, "s", {code = code}, session) end
  if not server then
    if not ports[m.port] then control(from, "r", m.id, "s", {code = "ECONNREFUSED"}, m.mac ~= nil and sessions[from] or nil) end
    return
  end
  if not server.ws then return refuse("ENOWEBSOCKET") end
  local open = 0
  for _, c in pairs(conns) do if c.peer == from and c.side == "s" then open = open + 1 end end
  if nconns >= W_.MAXCONN or open >= W_.PERPEER then return refuse("EAGAIN") end
  local c = newConn(from, m.id, "s", {})
  c.got, c.state, c.auth = 1, "open", session
  local ok, protocol = server.ws(c, {path = m.path, headers = h, from = from, player = session and session.player})
  if not ok then
    drop(c)
    c.done = true
    return refuse("EREFUSED")
  end
  control(from, "k", m.id, "s", {ack = 1}, c.auth)
  push(c, {t = "a", protocol = protocol})
end

local function socket(from, m)
  if type(m.id) ~= "string" or #m.id > 64 or (m.s ~= "c" and m.s ~= "s") then return end
  local side = m.s == "c" and "s" or "c"
  local c = conns[from .. ":" .. m.id .. ":" .. side]
  if not c then
    if taken[from .. ":" .. m.id .. ":" .. side] then return end
    if m.t == "o" and m.s == "c" and m.seq == 1 then return opening(from, m) end
    local session = signed(from, m, sessions[from]) and sessions[from] or nil
    if m.t ~= "r" and m.t ~= "k" then control(from, "r", m.id, side, {code = "ECONNRESET"}, session) end
    return
  end
  -- verified connection: whatever is not signed with its key does not exist
  if c.auth and not signed(from, m, c.auth) then return end
  c.heard, c.tries = now(), 0
  if m.t == "r" then
    drop(c)
    return closed(c, c.mine and c.mine.code or 1006, type(m.code) == "string" and m.code:sub(1, 32) or "", c.mine ~= nil)
  end
  if m.t == "p" then return control(from, "k", c.id, c.side, {ack = c.got}, c.auth) end
  if m.t == "k" then
    if not int(m.ack, 0, c.seq) then return end
    while c.unacked[1] and c.unacked[1].seq <= m.ack do table.remove(c.unacked, 1) c.since = now() end
    pump(c)
  elseif m.t ~= "o" then
    if not (int(m.seq, 1, c.got + W_.WINDOW) and frame(m)) then
      if not int(m.seq, 1, c.got) then return end
    elseif m.seq > c.got then
      c.ahead[m.seq] = m
      while c.ahead[c.got + 1] do
        local next_ = c.ahead[c.got + 1]
        c.ahead[c.got + 1], c.got = nil, c.got + 1
        take(c, next_)
      end
    end
    control(from, "k", c.id, c.side, {ack = c.got}, c.auth)
  else
    control(from, "k", c.id, c.side, {ack = c.got}, c.auth) -- repeated open
  end
  if c.done and not c.unacked[1] and c.head > c.tail then drop(c) end
end

local function tick()
  local t, list = now(), {}
  for _, c in pairs(conns) do list[#list + 1] = c end
  for _, c in ipairs(list) do
    local waiting = c.unacked[1] ~= nil
    if waiting and t - c.since >= W_.RTO * 1000 then
      c.tries = c.tries + 1
      if c.tries > W_.RETRIES then abort(c, 1006)
      else
        c.since = t
        for _, f in ipairs(c.unacked) do transmit(c, f) end
      end
    end
    if conns[c.key] then
      if t - c.heard >= W_.DEAD * 1000 then abort(c, 1006)
      elseif c.state == "open" and t - c.sent >= W_.PING * 1000 then c.sent = t control(c.peer, "p", c.id, c.side, nil, c.auth) end
    end
  end
end

-- on = {open(protocol), message(data, binary), error(msg), close(code, reason, clean)}
-- returns the connection: send(data, binary), close(code, reason)
local function internet(url, protocols, on, more)
  local key, n = url, 1
  while web[key] do n = n + 1 key = url .. "#" .. n end
  local c = {on = on, state = "connecting"}
  function c:send(data, binary)
    if self.state ~= "open" then return false end
    return (pcall(self.ws.send, data, binary))
  end
  function c:close(code, reason)
    if self.done then return end
    -- connecting: the key stays, to close the socket that still arrives
    if self.ws then web[key] = nil pcall(self.ws.close) end
    closed(self, code or 1005, reason or "", self.ws ~= nil)
  end
  web[key] = c
  local headers_ = {["Sec-WebSocket-Protocol"] = protocols[1] and table.concat(protocols, ", ") or nil}
  for k, v in pairs(more or {}) do headers_[k] = v end
  if not next(headers_) then headers_ = nil end
  if not (http and http.websocketAsync) or not pcall(http.websocketAsync, key, headers_) then
    os.queueEvent("websocket_failure", key, t("net.websocket_off"))
  end
  return c
end

-- only: the computer a .local name must still point to
function M.connect(url, protocols, on, headers, only)
  local to, port, path = M.parse(url)
  if not to then return internet(url, protocols, on, headers) end
  local me = os.getComputerID()
  local c = newConn(to, newId(), "c", on)
  local headers_ = {["sec-websocket-protocol"] = protocols[1] and table.concat(protocols, ", ") or nil}
  local function dial()
    -- the session belongs to the computer number, whatever name led to it
    c.auth = c.peer ~= me and sessions[c.peer] or nil
    if c.peer ~= me and not online() then
      os.queueEvent("nexus_net", c.peer, {v = 1, kind = "w", t = "r", id = c.id, s = "s", code = "ECONNREFUSED"})
    else push(c, {t = "o", port = port, path = path, headers = headers_}) end
  end
  if type(to) == "number" then dial()
  else
    c.host, headers_.host = to, url:match("^%a+://([^/?#]+)")
    M.names().resolve(to, function(id, registered)
      if c.done then return end
      if not id then return abort(c, 1006, t("net.name_not_found", {host = c.host})) end
      if only and id ~= only then return abort(c, 1006, t("net.name_changed_owner", {host = c.host})) end
      conns[c.key], taken[c.key] = nil, nil
      c.peer, c.key, port = id, id .. ":" .. c.id .. ":c", port or registered
      conns[c.key], taken[c.key] = c, true
      dial()
    end)
  end
  return c
end

local function webEvent(e)
  local c = web[e[2]]
  if not c then return false end
  if c.done then
    web[e[2]] = nil
    if e[1] == "websocket_success" then pcall(e[3].close) end
  elseif e[1] == "websocket_success" then
    c.ws, c.state = e[3], "open"
    if c.on.open then c.on.open("") end
  elseif e[1] == "websocket_message" then
    if c.on.message then c.on.message(e[3], e[4] and true or false) end
  else
    web[e[2]] = nil
    if e[1] == "websocket_failure" then closed(c, 1006, tostring(e[3]), false)
    else closed(c, e[4] or 1006, e[3] or "", e[4] ~= nil) end
  end
  return true
end

---------------------------------------------------------------- reception
local function finish(id, err, ...)
  local p = pending[id]
  os.cancelTimer(p.timer)
  if err and p.retry and p.retry(err) then return end
  pending[id] = nil
  p.cb(err, ...)
end

local function serve(from, id, req, session)
  local server = servers[req.port]
  if not server then
    if not ports[req.port] then send(from, "e", id, {code = "ECONNREFUSED"}, "", session) end
    return
  end
  local answered = false
  req.from, req.player = from, session and session.player
  if not server.http then return send(from, "s", id, {status = 426, headers = {}}, "Upgrade Required", session) end
  server.http(req, function(status, h, body)
    if answered then return false end
    answered = true
    -- what the other side would refuse becomes 500, not a timeout
    if #body > M.MAXBODY or not CHECK.s{status = status, headers = h} then status, h, body = 500, {}, "" end
    return send(from, "s", id, {status = status, headers = h}, body, session)
  end)
end

-- the key of this computer with "from" is no longer valid: whatever depended on it falls
local function lost(from)
  if not sessions[from] then return end
  sessions[from] = nil
  local ids, list = {}, {}
  for id, p in pairs(pending) do if p.to == from and p.auth then ids[#ids + 1] = id end end
  for _, id in ipairs(ids) do finish(id, "EAUTH") end
  for _, c in pairs(conns) do if c.peer == from and c.side == "c" and c.auth then list[#list + 1] = c end end
  for _, c in ipairs(list) do abort(c, 1006, t("net.verification_lost")) end
  os.queueEvent("nexus_verified", from)
end

local function handshake(from, m)
  if m.t == "lost" then return lost(from) end
  if m.t == "ok" then
    local session = hello[from]
    if signed(from, m, session) then
      sessions[from], hello[from], mine[from] = session, nil, true
      os.queueEvent("nexus_verified", from)
    end
    return
  end
  local api = env.nexus_players
  if m.t ~= "hi" or not (api and next(servers)) or type(m.ticket) ~= "string" or #m.ticket > 64 then return end
  -- the game vouches for the client: the ticket says from which computer the key came
  local ok, who = pcall(api.redeem, m.ticket)
  if not (ok and who and who.from == from and type(who.challenge) == "string" and who.challenge:find("^nx1")) then return end
  local session = {key = who.challenge, n = 0, marks = {}, player = {uuid = who.uuid, name = who.name}}
  if not signed(from, m, session) then return end
  sessions[from] = session
  emit(from, {v = 1, kind = "h", t = "ok"}, session)
end

local function receive(from, m)
  if type(m) == "table" and m.v == 1 and m.kind == "w" then return socket(from, m) end
  if type(m) == "table" and m.v == 1 and m.kind == "h" then return handshake(from, m) end
  if type(m) ~= "table" or m.v ~= 1 or not CHECK[m.kind] then return end
  if type(m.id) ~= "string" or #m.id > 64 or not int(m.n, 1, MAXCHUNKS) or not int(m.seq, 1, m.n)
    or type(m.data) ~= "string" or #m.data > M.CHUNK then return end
  if m.kind ~= "q" then
    local p = pending[m.id]
    if not (p and p.to == from) or p.auth and not signed(from, m, p.auth) then return end
  end
  local key = m.kind .. tostring(from) .. ":" .. m.id
  local p = partial[key]
  if m.seq == 1 then
    local meta = CHECK[m.kind](m)
    if not meta then return end
    -- port of another tab on this computer: that tab reassembles the chunks itself
    if m.kind == "q" and not servers[meta.port] and ports[meta.port] then return end
    local session
    if m.kind == "q" and m.mac ~= nil and servers[meta.port] then
      session = trusted(from, m)
      if not session then return end
    end
    -- when full, the oldest goes: whoever sends only the first chunk does not block the others
    if not partial[key] then
      if count < MAXPARTIAL then count = count + 1
      else
        local oldest
        for k, old in pairs(partial) do if not oldest or old.at < partial[oldest].at then oldest = k end end
        partial[oldest] = nil
      end
    end
    serial = serial + 1
    p = {meta = meta, parts = {}, n = m.n, at = serial, auth = session, nonce = m.nonce}
    partial[key] = p
  elseif p and m.kind == "q" and p.auth and not signed(from, m, p.auth) then return end
  if not p or m.seq ~= #p.parts + 1 or m.n ~= p.n then return end
  p.parts[m.seq] = m.data
  if m.seq < p.n then return end
  partial[key], count = nil, count - 1
  local meta = p.meta
  meta.body = table.concat(p.parts)
  if m.kind == "q" then
    if p.auth and not fresh(p.auth, meta.port, p.nonce) then return end
    serve(from, m.id, meta, p.auth)
  elseif m.kind == "s" then finish(m.id, nil, meta.status, meta.headers, meta.body, from, pending[m.id].auth ~= nil)
  else finish(m.id, meta.code) end
end

-- true if the event was from this network
function M.event(e)
  -- CC drops events once 256 are queued: without this, a lost tick would leave the clock unarmed for good
  if clock and now() >= due then os.cancelTimer(clock) clock = nil tick() arm() end
  if names and names.event(e) then return true end
  if e[1] == "rednet_message" and e[4] == PROTO then receive(e[2], e[3]) return true end
  if e[1] == "nexus_net" then receive(e[2], e[3]) return true end
  if e[1] == "websocket_success" or e[1] == "websocket_message" or e[1] == "websocket_failure" or e[1] == "websocket_closed" then
    return webEvent(e)
  end
  if e[1] == "timer" then
    if e[2] == clock then
      clock = nil
      tick()
      arm()
      return true
    end
    for id, p in pairs(pending) do
      if p.timer == e[2] then finish(id, "ETIMEDOUT") return true end
    end
  end
  return false
end

---------------------------------------------------------------- server and client
-- game network computer that announces the protocol (rednet.host), or nil; waits up to 2 s
function M.find(protocol)
  if not online() then return nil end
  local ok, id = pcall(rednet.lookup, protocol)
  return ok and id or nil
end
-- handler(req, reply) serves HTTP; M.upgrade adds the WebSocket on the same port
function M.listen(port, handler)
  if ports[port] then return "EADDRINUSE" end
  ports[port], servers[port] = true, {http = handler}
  online()
end
-- ws(conn, req) returns true and the subprotocol to accept; the port must already be open
function M.upgrade(port, ws)
  if servers[port] then servers[port].ws = ws end
end
function M.close(port)
  if not servers[port] then return false end
  ports[port], servers[port] = nil, nil
  if names then names.down(port) end
  return true
end
function M.stop()
  for port in pairs(servers) do M.close(port) end
  if names then names.stop() end
  -- whoever leaves tells the other side, which need not wait for the ping
  for _, c in pairs(conns) do
    control(c.peer, "r", c.id, c.side, {code = "ECONNRESET"}, c.auth)
    taken[c.key] = nil
  end
  -- the approval belonged to this program: the keys it asked for leave with it
  for server in pairs(mine) do sessions[server] = nil end
  mine = {}
  conns, nconns = {}, 0
  for _, c in pairs(web) do if c.ws then pcall(c.ws.close) end end
  web = {}
end

-- o = {url, method, headers, body, timeout (s)}; cb(err) or cb(nil, status, headers, body, computer, verified), always later
function M.request(o, cb)
  local to, port, path = M.parse(o.url)
  local me, id = os.getComputerID(), newId()
  local p = {to = to, cb = cb}
  pending[id] = p
  local function arm() p.timer = os.startTimer(o.timeout or M.TIMEOUT) end
  arm()
  local body = o.body or ""
  local method = (o.method or (o.body and "POST" or "GET")):upper()
  local host = type(to) == "string" and to or nil
  local function go(to, port, headers_)
    -- the session belongs to the computer number: a name that changes owner gets none
    p.to, p.auth = to, to ~= me and sessions[to] or nil
    -- local errors skip the signature check on responses
    local function refuse(code) p.auth = nil os.queueEvent("nexus_net", to, {v = 1, kind = "e", id = id, seq = 1, n = 1, data = "", code = code}) end
    if to ~= me and not online() then return refuse("ENETUNREACH") end
    if #body > M.MAXBODY then return refuse("EMSGSIZE") end
    -- a .local name: only now is the computer known. false refuses it; headers may be filled in here
    if o.prepare and host and o.prepare(to, headers_) == false then return refuse("EMOVED") end
    local meta = {port = port, method = method, path = (path:gsub(" ", "%%20")), headers = headers_}
    if not CHECK.q(meta) then refuse("EINVAL")
    elseif not send(to, "q", id, meta, body, p.auth) then refuse("ENETUNREACH") end
  end
  if type(to) == "number" then
    go(to, port, o.headers or {})
    return id
  end
  local headers_ = {host = o.url:match("^%a+://([^/?#]+)")}
  for k, v in pairs(o.headers or {}) do headers_[k] = v end
  local used -- target taken from the cache: if it does not answer, DNS is asked again, once
  M.names().resolve(host, function(rid, registered, cached)
    if pending[id] ~= p then return end
    if not rid then return finish(id, "ENOTFOUND") end
    used = cached and {rid, port or registered}
    go(rid, port or registered, headers_)
  end)
  p.retry = function(err)
    names.forget(host)
    if not (used and (err == "ECONNREFUSED" or err == "ETIMEDOUT" and (method == "GET" or method == "HEAD"))) then return false end
    local old = used
    used, p.retry, p.to, p.auth = nil, nil, host, nil
    arm()
    names.resolve(host, function(rid, registered)
      if pending[id] ~= p then return end
      if not rid or rid == old[1] and (port or registered) == old[2] then return finish(id, err) end
      go(rid, port or registered, headers_)
    end)
    return true
  end
  return id
end
function M.cancel(id)
  local p = pending[id]
  if p then pending[id] = nil os.cancelTimer(p.timer) end
end

---------------------------------------------------------------- verification
function M.verified(server) return sessions[server] ~= nil end
function M.forget(server) sessions[server], mine[server] = nil, nil end
-- agrees the key with pc<server>. players: ticket/redeem (players.lua). true, or nil and the reason.
-- Reveals to it who is on this screen: only with the person's consent. Waits for the reply: call it in parallel with M.run
function M.verify(server, players)
  local me = os.getComputerID()
  if server == me or not players then return nil end
  if sessions[server] and not sessions[server].player then return true end
  if not online() then return nil, t("net.no_modem") end
  local got, fail = assert(loadfile(DIR .. "/get.lua", nil, env))().need("auth") -- only the verifier downloads it
  if got ~= true then return nil, fail or t("net.nexus_updated") end
  -- a ticket for this same computer is randomness from the game server, which never leaves here
  local seed, why = players.ticket(me, "")
  if not seed then return nil, why end
  players.redeem(seed)
  local key = "nx1" .. auth().hmac(seed, newId()):sub(1, 61)
  local ticket
  ticket, why = players.ticket(server, key)
  if not ticket then return nil, why end
  local session = {key = key, n = 0, marks = {}}
  hello[server] = session
  local timer = os.startTimer(2)
  emit(server, {v = 1, kind = "h", t = "hi", ticket = ticket}, session)
  repeat
    local e, a = os.pullEvent()
  until e == "nexus_verified" and a == server or e == "timer" and a == timer
  hello[server] = nil
  os.cancelTimer(timer)
  if sessions[server] == session then return true end
  return nil, t("net.key_unconfirmed", {id = server})
end

---------------------------------------------------------------- in place of the CraftOS http (browser)
-- requests to game addresses become the same http_success/http_failure events; M.run() runs in parallel
local function answer(status, h, body, from, verified)
  local named = {}
  for k, v in pairs(h) do named[(k:gsub("^%a", string.upper):gsub("%-%a", string.upper))] = v end
  return {getComputer = function() return from end, getVerified = function() return verified end, getResponseCode = function() return status end, getResponseHeaders = function() return named end,
    readAll = function() local s = body body = nil return s end, close = function() end}
end
-- os.queueEvent in CC drops functions: the event carries only a number, and M.pull returns the stored reply
local held, last = {}, 0
local function hold(r)
  last = last + 1
  held[last], held[last - 64] = r, nil
  return {nexus = last}
end
local function real(v) return type(v) == "table" and held[v.nexus or 0] or v end
local function restore(e, u, a, b, ...) return e, u, real(a), real(b), ... end
function M.pull(filter) return restore(os.pullEvent(filter)) end
function M.wrap(real)
  local W = setmetatable({}, {__index = real})
  function W.checkURL(u)
    if M.parse(u) then return true end
    return real.checkURL(u)
  end
  local function ask(o, method)
    M.request({url = o.url, method = method or o.method, headers = o.headers, body = o.body, timeout = o.timeout, prepare = o.prepare}, function(err, status, h, body, from, verified)
      if err == "ENOTFOUND" then err = t("net.name_not_found", {host = tostring(M.parse(o.url))}) end
      if err then os.queueEvent("http_failure", o.url, err)
      elseif status >= 400 then os.queueEvent("http_failure", o.url, "HTTP " .. status, hold(answer(status, h, body, from, verified)))
      else os.queueEvent("http_success", o.url, hold(answer(status, h, body, from, verified))) end
    end)
  end
  function W.request(a, ...)
    if type(a) == "table" and M.parse(a.url) then ask(a) return true end
    return real.request(a, ...)
  end
  local function sync(method, o)
    ask(o, method)
    while true do
      local e, url, a, b = M.pull()
      if url == o.url and e == "http_success" then return a end
      if url == o.url and e == "http_failure" then return nil, a, b end
    end
  end
  for _, name in ipairs{"get", "post"} do
    W[name] = function(a, ...)
      if type(a) == "table" and M.parse(a.url) then return sync(name:upper(), a) end
      return real[name](a, ...)
    end
  end
  return W
end
-- dispute warning for the address name (without the mod), or nothing
function M.warning(url)
  local host = M.parse(url)
  if type(host) == "string" then return M.names().warning(host) end
end
-- page of the .local sites online; needs M.run() in parallel
function M.sites()
  local dns, got = M.names(), nil
  dns.list(function(rows) got = rows os.queueEvent("nexus_sites") end)
  while not got do os.pullEvent("nexus_sites") end
  return dns.page(got)
end
function M.run() while true do M.event({os.pullEvent()}) end end

return M
