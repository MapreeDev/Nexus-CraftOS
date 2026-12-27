-- tunnel: publishes an HTTP server of this computer at an outside address, through the nexus-relay
--   local t, err = open{port = 3000, onRequest = function(req, reply) end}; t.url, t.run(), t.close()
--   req = {method, path, headers, body}; reply{status, headers, body}, once per request
local PADRAO = "http://craft-tv:8791"
local count = 0
local i18n = assert(loadfile((NEXUS_DIR or "/nexus") .. "/i18n.lua", nil, _ENV))((NEXUS_DIR or "/nexus"))

-- a relay has send(path, body) -> mark; read(event, expected) -> mark, status, body
local function mod(api, event)
  return {
    send = api.request,
    read = function(e, waiting)
      if e[1] == event and waiting[e[2]] then return e[2], e[3], e[4] end
    end,
  }
end
local function web(base)
  local id = "id=" .. os.getComputerID()
  return {
    send = function(path, body)
      count = count + 1
      local url = base .. path .. (path:find("?", 1, true) and "&" or "?") .. id .. "&n=" .. count
      http.request({url = url, body = body, method = body and "POST" or "GET", binary = true, timeout = 40})
      return url
    end,
    read = function(e, waiting)
      if (e[1] ~= "http_success" and e[1] ~= "http_failure") or not waiting[e[2]] then return end
      local r = e[1] == "http_success" and e[3] or e[4]
      if not r then return e[2], nil, e[3] end
      local status, body = r.getResponseCode(), r.readAll() or ""
      r.close()
      return e[2], status, body
    end,
  }
end
-- as in tv.lua: the mod; else nexus.tv; else the default address, if it answers
-- name: the channel ("tunnel" or "doom"); api: the mod's global nexus_NAME, if any
local function find(name, api)
  if api then return mod(api, "nexus_" .. name .. "_response") end
  local url = settings.get("nexus.tv")
  if url then return web(url) end
  local r = http.get({url = PADRAO .. "/ok", timeout = 3})
  if r then r.close() return web(PADRAO) end
end
-- the relay writes UTF-8; the game shows Latin-1
local function latin(s)
  return (tostring(s):gsub("\195([\128-\191])", function(c) return string.char(c:byte() + 64) end))
end

local function parse(s)
  local e = s:find("\n\n", 1, true)
  local lines, headers = {}, {}
  for line in s:sub(1, e):gmatch("([^\n]*)\n") do
    if #lines < 3 then
      lines[#lines + 1] = line
    else
      local name, value = line:match("^([^:]+): (.*)$")
      if name then headers[name] = value end
    end
  end
  return lines[1], {method = lines[2], path = lines[3], headers = headers, body = s:sub(e + 2)}
end

local function encode(headers)
  local out = {}
  for name, v in pairs(headers or {}) do
    for _, value in ipairs(type(v) == "table" and v or {v}) do
      name, value = tostring(name), tostring(value)
      -- a line break would make another header
      if not name:find("[:\r\n]") and not value:find("[\r\n]") then out[#out + 1] = name .. ": " .. value .. "\n" end
    end
  end
  return table.concat(out) .. "\n"
end

local function open(o)
  local relay = find("tunnel", nexus_tunnel)
  if not relay then return nil, i18n.t("tunnel.needs_relay") end
  local waiting = {} -- request mark -> kind
  local key, closed, sent, replies = nil, false, false, 0

  local function ask(kind, path, body)
    local ok, mark = pcall(relay.send, "/tunnel/" .. path, body)
    if ok then waiting[mark] = kind return true end
    return false, mark
  end
  -- next reply to one of our requests
  local function answer()
    while true do
      local mark, status, body = relay.read({os.pullEvent()}, waiting)
      if mark then
        local kind = waiting[mark]
        waiting[mark] = nil
        return kind, status, body
      end
    end
  end

  local asked, why = ask("open", "open?p=" .. math.floor(tonumber(o.port) or 0), "")
  if not asked then return nil, latin(why) end
  local _, status, body = answer()
  local t = {}
  if status == 200 then key, t.url = body:match("^(%x+) (%S+)$") end
  if not key then return nil, latin(body and body ~= "" and i18n.relay(body) or i18n.t("net.relay_no_reply")) end

  local function shut()
    if not sent then sent = true ask("close", "close?k=" .. key, "") end
  end
  -- with a reply on the way, closes after it arrives
  function t.close()
    closed = true
    if replies == 0 then shut() end
  end
  local function serve(data)
    local id, req = parse(data)
    local done = false
    local function reply(r)
      if done or closed then return end
      done = true
      local ok = ask("reply", ("reply?k=%s&r=%s&s=%d"):format(key, id, r and r.status or 200),
        encode(r and r.headers) .. (r and r.body or ""))
      if ok then replies = replies + 1 end
    end
    local ok, err = pcall(o.onRequest, req, reply)
    if not ok then
      print("tunnel: " .. tostring(err))
      reply{status = 500, body = "server error"}
    end
  end
  -- serves until close() or the relay closes the tunnel; the caller runs it in parallel with the rest
  function t.run()
    local failures = 0
    if not closed then ask("next", "next?k=" .. key) end
    while not sent do
      local kind, code, data = answer()
      if kind == "reply" then
        replies = replies - 1
        if closed and replies == 0 then shut() end
      elseif kind == "next" then
        if code == 200 then
          failures = 0
          serve(data)
        elseif code == 204 then
          failures = 0
        elseif code == 404 or code == 410 then
          closed, sent = true, true
        else
          failures = failures + 1
          if failures == 5 then closed, sent = true, true else sleep(1) end
        end
        if not closed then ask("next", "next?k=" .. key) end
      end
    end
  end
  return t
end

return {open = open, find = find}
