-- used by relay/test.sh (TunnelTest): the real src/nexus/tunnel.lua against the relay over HTTP
local base = assert(..., "usage: luajit test/tunnel_e2e.lua http://127.0.0.1:port")
local say = print
print = function() end
NEXUS_DIR = "src/nexus"
settings = {get = function(name) if name == "nexus.lang" then return "pt" end return base end}
os.getComputerID = function() return 3 end
sleep = function() os.execute("sleep 0.05") end

-- real asynchronous http.request: one background curl per request
local flying = {}
http = {request = function(o)
  local tmp = os.tmpname()
  local f = assert(io.open(tmp .. ".in", "wb"))
  f:write(o.body or "")
  f:close()
  os.execute(("(curl -s -m 30 %s -o '%s.out' -w '%%{http_code}' '%s' >'%s.tmp'; mv '%s.tmp' '%s.code') >/dev/null 2>&1 &")
    :format(o.body and ("-X POST --data-binary '@" .. tmp .. ".in'") or "", tmp, o.url, tmp, tmp, tmp))
  flying[#flying + 1] = {url = o.url, tmp = tmp}
end}
local function read(path)
  local f = io.open(path, "rb")
  if not f then return end
  local s = f:read("*a")
  f:close()
  return s
end
os.pullEvent = function()
  for _ = 1, 3000 do
    for i, r in ipairs(flying) do
      local code = tonumber(read(r.tmp .. ".code") or "")
      if code then
        table.remove(flying, i)
        local body = read(r.tmp .. ".out") or ""
        for _, e in ipairs{"", ".in", ".out", ".code"} do os.remove(r.tmp .. e) end
        local h = {getResponseCode = function() return code end, readAll = function() return body end, close = function() end}
        if code == 0 then return "http_failure", r.url, "Could not connect" end
        if code >= 400 then return "http_failure", r.url, "HTTP " .. code, h end
        return "http_success", r.url, h
      end
    end
    os.execute("sleep 0.02")
  end
  error("simulator has no events")
end

local tunnel = assert(loadfile("src/nexus/tunnel.lua"))()
local t, held = nil, nil
t = assert(tunnel.open{port = 3000, onRequest = function(req, reply)
  if req.path:find("/eco", 1, true) then
    local function answer()
      reply{status = 201, headers = {["x-lua"] = "sim"}, body = ("%s %s %s %s"):format(req.method, req.path, tostring(req.headers["x-nome"]), req.body)}
    end
    -- the first is answered only when the second arrives
    if held then held() answer() else held = answer end
  elseif req.path == "/erro" then
    error("de proposito")
  else
    reply{body = "tchau"}
    t.close()
  end
end})
say("URL " .. t.url)
io.stdout:flush()
t.run()
say("OK")
