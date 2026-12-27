-- simulated computers for Node: several in one process, linked by rednet, with a virtual clock
local ok, bit = pcall(require, "bit")
if ok and not bit32 then
  bit32 = {}
  for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift", "ror"} do bit32[k == "ror" and "rrotate" or k] = function(...) return bit[k](...) % 4294967296 end end
end
table.unpack = table.unpack or unpack
if jit then jit.off() end

local M = {}
local unpack = table.unpack

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end
local function real(p, mode) return io.open((p:gsub("^/nexus", "src/nexus"):gsub("^/node%.lua$", "src/node.lua")), mode) end

-- in-memory CraftOS fs; /nexus and /node.lua are the src/ ones
local function makefs(files)
  local dirs = {["/"] = true}
  local function norm(p)
    local t = {}
    for part in p:gmatch("[^/]+") do
      if part == ".." then t[#t] = nil elseif part ~= "." then t[#t + 1] = part end
    end
    return "/" .. table.concat(t, "/")
  end
  local function parents(p)
    for d in p:gmatch("()/") do if d > 1 then dirs[p:sub(1, d - 1)] = true end end
  end
  for p, s in pairs(files) do parents(p) files[p] = s end
  local function disk(p) return p == "/node.lua" or p:find("^/nexus/") ~= nil or p == "/nexus" end
  local fs = {}
  function fs.combine(a, b) return norm(a .. "/" .. (b or "")):sub(2) end
  function fs.getDir(p) return norm(p):match("^(.*)/"):sub(2) end
  function fs.exists(p)
    p = norm(p)
    if files[p] or dirs[p] then return true end
    local f = disk(p) and real(p, "rb")
    if f then f:close() return true end
    return false
  end
  function fs.isDir(p) p = norm(p) return dirs[p] == true or p == "/nexus" end
  function fs.getSize(p) return #(files[norm(p)] or "") end
  function fs.getFreeSpace() return 500000 end
  function fs.attributes(p)
    p = norm(p)
    if not fs.exists(p) then error(p .. ": No such file", 0) end
    return {size = fs.getSize(p), isDir = fs.isDir(p), modified = 1000, created = 1000}
  end
  function fs.list(p)
    p = norm(p)
    if not dirs[p] then error(p .. ": Not a directory", 0) end
    local pre, seen, out = p == "/" and "/" or p .. "/", {}, {}
    for _, set in ipairs{files, dirs} do
      for k in pairs(set) do
        local n = k:sub(1, #pre) == pre and k:sub(#pre + 1):match("^[^/]+")
        if n and not seen[n] then seen[n] = true out[#out + 1] = n end
      end
    end
    table.sort(out)
    return out
  end
  function fs.makeDir(p) p = norm(p) parents(p) dirs[p] = true end
  function fs.delete(p)
    p = norm(p)
    files[p], dirs[p] = nil, nil
    for _, set in ipairs{files, dirs} do
      for k in pairs(set) do if k:sub(1, #p + 1) == p .. "/" then set[k] = nil end end
    end
  end
  function fs.move(a, b)
    a, b = norm(a), norm(b)
    if fs.exists(b) then error("File exists", 0) end
    local moved = {}
    for k, v in pairs(files) do if k == a or k:sub(1, #a + 1) == a .. "/" then moved[k] = v end end
    if dirs[a] then dirs[a] = nil parents(b) dirs[b] = true end
    for k, v in pairs(moved) do files[k] = nil files[b .. k:sub(#a + 1)] = v parents(b .. k:sub(#a + 1)) end
  end
  function fs.copy(a, b) files[norm(b)] = files[norm(a)] parents(norm(b)) end
  function fs.open(p, mode)
    p = norm(p)
    if mode:find("r") then
      local s = files[p]
      if not s and disk(p) then local f = real(p, "rb") if f then s = f:read("*a") f:close() end end
      if not s then return nil, p .. ": No such file" end
      return {readAll = function() return s end, close = function() end}
    end
    if dirs[p] then return nil, p .. ": Cannot write to directory" end
    if not fs.isDir(p:match("^(.*)/") == "" and "/" or p:match("^(.*)/")) then return nil, p .. ": No such directory" end
    local buf = {mode:find("a") and files[p] or ""}
    files[p] = buf[1]
    return {write = function(s) buf[#buf + 1] = s files[p] = table.concat(buf) end, close = function() end}
  end
  return fs, files
end

-- W = M.world(); W.computer(id, {files=, modem=}) ; W.run(limit_ms)
local event = dofile("test/event.lua")
function M.world()
  local W = {now = 1000000, internet = {}, computers = {}, hosts = {}}
  local timers, tid = {}, 0
  function W.computer(id, o)
    o = o or {}
    local C = {id = id, queue = {}, procs = {}, out = {}, colors = {}, open = {}, modem = o.modem ~= false}
    local env = o.env or setmetatable({}, {__index = _G})
    C.env = env
    local fs, files = makefs(o.files or {})
    C.files = files
    local function push(...) C.queue[#C.queue + 1] = {...} end
    C.push = push
    local os_ = {
      queueEvent = function(...) push(event(...)) end,
      startTimer = function(s) tid = tid + 1 timers[tid] = {at = W.now + math.max(s, 0.05) * 1000, c = C} return tid end,
      cancelTimer = function(t) timers[t] = nil end,
      epoch = function() return W.now end,
      clock = function() return W.now / 1000 end,
      time = os.time, date = os.date,
      getComputerID = function() return id end,
      getComputerLabel = function() return nil end,
      pullEventRaw = function(f) return coroutine.yield(f) end,
      pullEvent = function(f)
        local e = {coroutine.yield(f)}
        if e[1] == "terminate" then error("Terminated", 0) end
        return unpack(e)
      end,
    }
    env.os, env.fs, env._G, env._ENV = os_, fs, env, env
    env.settings = {get = function(name, default) if name == "nexus.lang" then return "pt" end return default end}
    env.peripheral = {
      getNames = function() return C.modem and {"back"} or {} end,
      hasType = function(_, t) return t == "modem" end,
    }
    env.rednet = {
      host = function(protocol) W.hosts[protocol] = id end,
      unhost = function(protocol) if W.hosts[protocol] == id then W.hosts[protocol] = nil end end,
      lookup = function(protocol) assert(next(C.open), "modem closed") return W.hosts[protocol] end,
      open = function(side) assert(C.modem, "No such modem: " .. side) C.open[side] = true end,
      isOpen = function() return next(C.open) ~= nil end,
      send = function(to, msg, proto)
        if not next(C.open) then return false end
        local t = W.computers[to]
        -- W.drop simulates a lost packet; C.gone is a computer that vanished
        if t and next(t.open) and not t.gone and not C.gone and not (W.drop and W.drop(id, to, msg)) then
          t.push("rednet_message", id, copy(msg), proto)
        end
        return true
      end,
    }
    env.rednet.broadcast = function(msg, proto)
      for to in pairs(W.computers) do if to ~= id then env.rednet.send(to, msg, proto) end end
    end
    local color = 1
    env.term = {setTextColor = function(c) color = c end, getTextColor = function() return color end,
      isColor = function() return true end, getSize = function() return 51, 19 end, getCursorPos = function() return 1, 1 end, setCursorPos = function() end}
    env.colors = setmetatable({white = 1, red = 16384, yellow = 16, lightGray = 256, lime = 32}, {__index = function() return 1 end})
    env.keys = setmetatable({}, {__index = function(_, k) return k end})
    env.write = function(s) C.out[#C.out + 1] = s C.colors[#C.colors + 1] = {color, s} end
    env.print = function(s) env.write(tostring(s or "") .. "\n") end
    env.printError = env.print
    env.shell = {dir = function() return o.cwd or "" end, getRunningProgram = function() return "node.lua" end}
    env.http = {
      checkURL = function() return true end,
      request = function(req)
        local h = W.internet[req.url]
        if not h then push("http_failure", req.url, "Could not connect") return true end
        local code, headers, body = h(req)
        local r = {getResponseCode = function() return code end, getResponseHeaders = function() return headers end,
          readAll = function() return body end, close = function() end}
        if code >= 400 then push("http_failure", req.url, "erro", r) else push("http_success", req.url, r) end
        return true
      end,
    }
    env.http.websocketAsync = function(url)
      local h = W.internet[url]
      if not h then push("websocket_failure", url, "Could not connect") return end
      local ws = {}
      function ws.send(data, binary) h(data, binary, function(d, b) push("websocket_message", url, d, b or false) end) end
      function ws.close() C.closedSocket = url end
      push("websocket_success", url, ws)
    end
    env.loadfile = function(p, mode, e)
      local f = real(p, "rb")
      if not f then return nil, p .. ": No such file" end
      local s = f:read("*a") f:close()
      return load(s, "@" .. p, "t", e or env)
    end
    env.dofile = function(p) return assert(env.loadfile(p))() end
    function C.spawn(fn)
      local proc = {co = coroutine.create(fn)}
      C.procs[#C.procs + 1] = proc
      local function step(...)
        local ok, f = coroutine.resume(proc.co, ...)
        if not ok then error("computador " .. id .. ": " .. tostring(f) .. "\n" .. debug.traceback(proc.co), 0) end
        proc.filter = f
      end
      proc.step = step
      return proc
    end
    function C.alive()
      for _, p in ipairs(C.procs) do if coroutine.status(p.co) ~= "dead" then return true end end
      return false
    end
    -- "node ..." as in the shell
    function C.node(...)
      local args = {...}
      return C.spawn(function() local f = assert(env.loadfile("/node.lua")) C.code = f(unpack(args)) end)
    end
    function C.text() return table.concat(C.out) end
    function C.step()
      local e = table.remove(C.queue, 1)
      if not e then return false end
      for _, p in ipairs(C.procs) do
        if coroutine.status(p.co) ~= "dead" and (not p.filter or p.filter == e[1] or e[1] == "terminate") then p.step(unpack(e)) end
      end
      return true
    end
    -- the real browser on this computer: screen from test/sim.lua, events and the world's network
    function C.browser(address)
      local keep = {}
      for k, v in pairs(os_) do keep[k] = v end
      local real_http = env.http
      env._ENV = env
      assert(env.loadfile("test/sim.lua"))()
      for k, v in pairs(keep) do env.os[k] = v end
      env.http, env.MONS.right, env.MON = real_http, nil, nil
      env.peripheral = {getNames = function() return C.modem and {"back"} or {} end, hasType = function(_, t) return t == "modem" end}
      env.fs = setmetatable({open = function(p, m)
        if (m == "w" or m == "a") and not p:find("^/nexus/") then return {write = function(s) if p:find("js.log", 1, true) then C.out[#C.out + 1] = s end end, close = function() end} end
        return fs.open(p, m)
      end}, {__index = fs})
      env.parallel = {waitForAny = function(...)
        local cs, filters = {}, {}
        for i, f in ipairs{...} do cs[i] = coroutine.create(f) end
        local e = {}
        while true do
          for i, c in ipairs(cs) do
            if not filters[i] or filters[i] == e[1] then
              local ok, f = coroutine.resume(c, unpack(e))
              if not ok then error(f, 0) end
              filters[i] = f
              if coroutine.status(c) == "dead" then return i end
            end
          end
          e = {coroutine.yield()}
        end
      end}
      function C.screen()
        local t, pc = {}, env.PC
        for y = 1, pc.h do t[#t + 1] = pc.rows[y] and pc.rows[y][1] or "" end
        return table.concat(t, "\n")
      end
      return C.spawn(function() assert(env.loadfile("src/nexus/web.lua"))(address) end)
    end
    W.computers[id] = C
    return C
  end
  -- one event from a computer that has one; with no events, advance the clock to the next timer
  function W.tick(limit)
    local ran = false
    for _, C in pairs(W.computers) do
      for _, p in ipairs(C.procs) do if not p.started then p.started = true p.step() ran = true end end
      if C.step() then ran = true end
    end
    if ran then return true end
    local best, bid
    for i, t in pairs(timers) do if not best or t.at < best.at or (t.at == best.at and i < bid) then best, bid = t, i end end
    if not best or (limit and best.at > limit) then return false end
    timers[bid] = nil
    W.now = math.max(W.now, best.at)
    best.c.push("timer", bid)
    return true
  end
  function W.run(ms)
    local limit = W.now + (ms or 60000)
    local n = 0
    while W.tick(limit) do
      n = n + 1
      assert(n < 100000, "simulation never ends")
    end
  end
  return W
end

-- a fake of the relay's nexus_dns global: the same contract as DnsApi.java; reg is the server's registry
function M.dns(reg, id)
  local function mine(name, forget)
    local e = reg[name]
    if not e then return nil, "ENOTFOUND", "o nome nao existe" end
    if e.id ~= id then return nil, "EACCES", "o nome e de outro computador" end
    if forget then reg[name] = nil else e.up = false end
    return true
  end
  return {
    register = function(name, port)
      if reg[name] and reg[name].id ~= id then return nil, "EEXIST", "o nome ja e de outro computador" end
      reg[name] = {name = name, id = id, port = port, up = true}
      return true
    end,
    unregister = function(name) return mine(name, true) end,
    down = function(name) return mine(name) end,
    lookup = function(name)
      local e = reg[name]
      if not e then return nil, "ENOTFOUND", "o nome nao existe" end
      return copy(e)
    end,
    list = function()
      local out = {}
      for _, e in pairs(reg) do out[#out + 1] = copy(e) end
      return out
    end,
  }
end

-- end of test: counts and prints
local fails = 0
function M.eq(got, want, name)
  if got ~= want then fails = fails + 1 io.write("FALHA " .. name .. ":\n  got " .. string.format("%q", tostring(got)) .. "\n  wanted " .. string.format("%q", tostring(want)) .. "\n") end
end
function M.has(text, part, name)
  if not tostring(text):find(part, 1, true) then M.eq(text, part, name) end
end
function M.done(what)
  if fails > 0 then io.write(fails .. " falhas\n") os.exit(1) end
  io.write(what .. " OK\n")
end
return M
