-- minimal Node.js host for the JS engine: modules, event loop, console and access to CraftOS
local DIR, service = ... -- service (node/services.lua): {env, slice, budget, notify} of a background one
local env = _ENV or getfenv()
local t = assert(loadfile(DIR .. "/i18n.lua", nil, env))(DIR).t
local co, unpack = coroutine, table.unpack or unpack
-- event with its count: it may have nil in the middle
local function event(...) return {n = select("#", ...), ...} end
local R = assert(loadfile(DIR .. "/js/init.lua", nil, env))(DIR .. "/js")
local net = assert(loadfile(DIR .. "/net.lua", nil, env))()
local GO, NULL = R.global, R.NULL
R.budget = service and service.budget or math.huge

local function fn(f, name, len) return R.FN(function(_, ...) return f(...) end, name or "", len or 0) end
local function obj(t) local o = R.OBJ() for k, v in pairs(t or {}) do R.S(o, k, v) end return o end
local function arr(t, n) return R.newarr(t, n or #t) end
local function read(path)
  local f, why = fs.open(path, "rb")
  if not f then return nil, why end
  local s = f.readAll() or ""
  f.close()
  return s
end
local function mkerr(code, message)
  local e = R.mkerr("Error", message)
  R.S(e, "code", code)
  return e
end
local function jsError(code, message) R.THROW(mkerr(code, message)) end

---------------------------------------------------------------- output
local function out(s, color)
  local c = color and term.isColor() and colors[color]
  local old = c and term.getTextColor()
  if c then term.setTextColor(c) end
  write(s)
  if c then term.setTextColor(old) end
end

function net.onwarn(message) out(message .. "\n", "yellow") end

---------------------------------------------------------------- errors and program exit
local exiting, code = false, 0
local EXIT = setmetatable({m = "exit"}, R.FATAL)
local function stop(c) exiting, code = true, c error(EXIT, 0) end
local uncaughtHook, exitHook
local function errorText(e)
  local text = R.errtext(e)
  local v = type(e) == "table" and getmetatable(e) == R.EXC and e.v
  if type(v) == "table" and v ~= NULL and R.HAS(v, "stack") then
    local at = not e.c and R.TOS(R.G(v, "stack")):match("\n%s+at ([^\n]+)")
    if at then text = text .. "\n    at " .. at end
    if R.HAS(v, "code") then text = text .. " [" .. R.TOS(R.G(v, "code")) .. "]" end
  end
  return text
end
local function uncaught(e)
  if uncaughtHook and R.T(R.call(uncaughtHook, nil, R.CATCH(e))) then return end
  out(errorText(e) .. "\n", "red")
  stop(1)
end
R.uncaught = uncaught
R.log = function(level, text) if not exiting then out(text .. "\n", level == "error" and "red" or nil) end end
local function guard(f, ...)
  if exiting then return end
  local ok, e = pcall(f, ...)
  if ok or e == EXIT then return end
  local fine, why = pcall(uncaught, e)
  if not fine and why ~= EXIT then out(tostring(why) .. "\n", "red") exiting, code = true, 1 end
end

---------------------------------------------------------------- event loop: queues
local ticks, head, immediates, handles = {}, 1, {}, 0
local jobs = R.jobs
-- process.nextTick comes before promises; what a promise schedules runs after them
local function drain()
  repeat
    while head <= #ticks and not exiting do
      local t = ticks[head]
      ticks[head], head = false, head + 1
      guard(R.call, t[1], nil, unpack(t, 2, t.n))
    end
    ticks, head = {}, 1
    if not exiting then jobs() end
  until exiting or #ticks == 0
end
R.jobs = drain
local function hold(n) handles = handles + n end

-- a long synchronous loop must also yield, or CraftOS kills the program
local inbox, ceded, intask = {}, os.epoch("utc"), 0
R.tick = function()
  if os.epoch("utc") - ceded < (service and service.slice or 1000) then return end
  local stopped
  pcall(function()
    os.queueEvent("node_yield")
    repeat
      local e = event(os.pullEventRaw())
      if e[1] == "terminate" then stopped = true
      elseif e[1] ~= "node_yield" and intask == 0 then inbox[#inbox + 1] = e end -- inside a coroutine the loop has already handled them
    until stopped or e[1] == "node_yield"
  end)
  ceded = os.epoch("utc")
  if stopped then stop(130) end
end

---------------------------------------------------------------- coroutines (tunnel, calls that yield)
-- each one receives all the events it asks for, as in CraftOS parallel
local tasks = {}
local function resume(t, ...)
  intask = intask + 1
  local ok, filter = co.resume(t.co, ...)
  intask = intask - 1
  if not ok then tasks[t] = nil return guard(error, filter, 0) end
  if co.status(t.co) == "dead" then tasks[t] = nil else t.filter = filter end
end
local function spawn(f, ...)
  local t = {co = co.create(f)}
  tasks[t] = true
  resume(t, ...)
  return t
end
-- synchronous call to a function that may yield: finishes right here, without losing events
local function block(f)
  local t = spawn(f)
  while tasks[t] do
    local e = event(os.pullEventRaw())
    if e[1] == "terminate" then stop(130) end
    inbox[#inbox + 1] = e
    if not t.filter or t.filter == e[1] then resume(t, unpack(e, 1, e.n)) end
  end
end
local bridge -- craftos module, when loaded
local tunnels = {} -- open ones, to close on exit
local players -- players.lua
local services -- node/services.lua
local names -- node/dns.lua
local function listeners(o)
  local names = R.call(R.G(o, "eventNames"), o)
  for i = 0, R.G(names, "length") - 1 do
    if R.G(names, i) ~= "newListener" then return true end
  end
  return false
end
local function listening()
  return bridge and (listeners(bridge.target) or listeners(R.G(bridge.target, "players")))
end
local INTERNAL = {node_tick = true, node_yield = true, nexus_net = true}
local function craftosEvent(e)
  if not bridge or INTERNAL[e[1]] then return end
  e.n = e.n or #e
  local sub, args, n, name = bridge.event(e)
  local target = sub and R.G(bridge.target, sub) or bridge.target
  guard(R.call, R.G(target, "emit"), target, name, unpack(args, 1, n))
  drain()
end
local function deliver(e)
  local list = {}
  for t in pairs(tasks) do list[#list + 1] = t end
  for _, t in ipairs(list) do
    if tasks[t] and (not t.filter or t.filter == e[1] or e[1] == "terminate") then resume(t, unpack(e, 1, e.n or #e)) drain() end
  end
end

---------------------------------------------------------------- keyboard
local stdin, line = nil, ""
local function key(e)
  if not stdin then return end
  if e[1] == "char" or e[1] == "paste" then line = line .. e[2] out(e[2])
  elseif e[1] == "key" and e[2] == keys.backspace and line ~= "" then
    line = line:sub(1, -2)
    local x, y = term.getCursorPos()
    term.setCursorPos(x - 1, y) out(" ") term.setCursorPos(x - 1, y)
  elseif e[1] == "key" and (e[2] == keys.enter or e[2] == keys.numPadEnter) then
    local s = line
    line = ""
    out("\n")
    guard(stdin, s)
    drain()
  end
end

---------------------------------------------------------------- files (native of the fs module)
local function absolute(p)
  p = R.TOS(p)
  if p:sub(1, 1) ~= "/" then p = (shell and shell.dir() or "") .. "/" .. p end
  return "/" .. fs.combine("", p)
end
local CODES = {ENOENT = "no such file or directory", EEXIST = "file already exists", EISDIR = "illegal operation on a directory",
  ENOTDIR = "not a directory", ENOTEMPTY = "directory not empty", ENOSPC = "no space left on device", EROFS = "read-only file system"}
local function fail(code_, syscall, path)
  local e = mkerr(code_, code_ .. ": " .. CODES[code_] .. ", " .. syscall .. " '" .. path .. "'")
  R.S(e, "syscall", syscall) R.S(e, "path", path)
  R.THROW(e)
end
local function parent(p) return p:match("^(.*)/") == "" and "/" or p:match("^(.*)/") end
-- calls the CraftOS fs: a full disk (or read-only) becomes the Node error, never a Lua error
local function disk(syscall, path, f, ...)
  local ok, why = pcall(f, ...)
  if not ok then fail(tostring(why):find("space") and "ENOSPC" or "EROFS", syscall, path) end
  return why
end
local function need(p, syscall) if not fs.exists(p) then fail("ENOENT", syscall, p) end end
local function into(p, syscall)
  if not fs.exists(parent(p)) then fail("ENOENT", syscall, p) end
  if not fs.isDir(parent(p)) then fail("ENOTDIR", syscall, p) end
end

---------------------------------------------------------------- text <-> bytes
local function encoding(enc)
  enc = enc and R.TOS(enc):lower() or "utf8"
  if enc == "utf-8" then return "utf8" end
  if enc == "binary" or enc == "ascii" then return "latin1" end
  if enc == "utf8" or enc == "latin1" or enc == "hex" or enc == "base64" or enc == "base64url" then return enc end
  jsError("ERR_UNKNOWN_ENCODING", "Unknown encoding: " .. enc)
end
local function encode(s, enc)
  enc = encoding(enc)
  if enc == "utf8" then return R.bytes.utf8(s) end
  if enc == "latin1" then return s end
  if enc == "hex" then return (s:match("^%x*"):gsub("%x%x?", function(h) return #h == 2 and string.char(tonumber(h, 16)) or "" end)) end
  s = s:gsub("-", "+"):gsub("_", "/"):gsub("[^A-Za-z0-9+/]", "")
  if #s % 4 == 1 then s = s:sub(1, -2) end -- as Node does: leftover characters are not an error
  return R.call(R.G(GO, "atob"), nil, s)
end
local function decode(s, enc)
  enc = encoding(enc)
  if enc == "utf8" then return R.bytes.text(s) end
  if enc == "latin1" then return s end
  if enc == "hex" then return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
  local b64 = R.call(R.G(GO, "btoa"), nil, s)
  if enc == "base64url" then b64 = b64:gsub("%+", "-"):gsub("/", "_"):gsub("=", "") end
  return b64
end
-- Lua string with the bytes of a JS value: text (in the requested encoding) or Uint8Array
local function bytes(v, enc)
  if type(v) == "string" then return encode(v, enc) end
  if v == nil or v == NULL then return "" end
  return R.bytes.raw(v)
end

---------------------------------------------------------------- modules
local BUILTIN = {assert = true, buffer = true, console = true, events = true, fs = true, ["fs/promises"] = true, http = true,
  https = true, dns = true, ["dns/promises"] = true, os = true, path = true, process = true, querystring = true, timers = true, url = true, util = true, ws = true, craftos = true}
local cache, builtins = {}, {}
local native, requireFor, load_

local function wrap(src, name, params)
  local ok, f = pcall(R.compile, "(function (" .. params .. ") {" .. src .. "\n})", name)
  if ok then return f() end
  local v = type(f) == "table" and getmetatable(f) == R.EXC and f.v
  if type(v) == "table" then R.S(v, "message", t("node.error_in_file", {message = R.TOS(R.G(v, "message")), file = name})) end
  error(f, 0)
end

local LUA_BUILTIN = {
  os = function()
    return obj{EOL = "\n", platform = fn(function() return "craftos" end), type = fn(function() return "CraftOS" end),
      arch = fn(function() return "lua" end), hostname = fn(function() return "pc" .. os.getComputerID() end),
      homedir = fn(function() return "/" end), tmpdir = fn(function() return "/tmp" end),
      uptime = fn(function() return math.floor(os.clock()) end), cpus = fn(function() return arr{obj{model = "CC"}} end)}
  end,
  timers = function()
    local o = obj()
    for _, n in ipairs{"setTimeout", "setInterval", "setImmediate", "clearTimeout", "clearInterval", "clearImmediate"} do R.S(o, n, R.G(GO, n)) end
    return o
  end,
}
local function builtin(name)
  local m = builtins[name]
  if m then return R.G(m, "exports") end
  if name == "console" then return R.G(GO, "console") end
  if name == "fs/promises" then return R.G(builtin("fs"), "promises") end
  if name == "https" then return R.G(builtin("http"), "https") end
  if name == "dns/promises" then return R.G(builtin("dns"), "promises") end
  m = obj{exports = obj()}
  builtins[name] = m
  if LUA_BUILTIN[name] then R.S(m, "exports", LUA_BUILTIN[name]())
  else
    local f = wrap(assert(read(DIR .. "/node/" .. name .. ".js")), "node:" .. name, "exports, require, module, native")
    R.call(f, nil, R.G(m, "exports"), requireFor("/"), m, native)
  end
  return R.G(m, "exports")
end

local function file(p)
  for _, s in ipairs{"", ".js", ".json"} do
    if fs.exists(p .. s) and not fs.isDir(p .. s) then return p .. s end
  end
end
local function json(text)
  local JSON = R.G(GO, "JSON")
  return R.call(R.G(JSON, "parse"), JSON, text)
end
local function packageJson(dir)
  local s = read("/" .. fs.combine(dir, "package.json"))
  if s then return json(R.bytes.text(s)) end
end
local function folder(p)
  if not fs.isDir(p) then return nil end
  local pkg = packageJson(p)
  local main = pkg and R.G(pkg, "main")
  if main then
    local m = "/" .. fs.combine(p, main)
    local hit = file(m) or file(m .. "/index")
    if hit then return hit end
  end
  return file("/" .. fs.combine(p, "index"))
end
-- "node:name" for the built-ins, otherwise the file path
local function resolve(spec, dir)
  local name = spec:match("^node:(.*)")
  if BUILTIN[name or spec] then return "node:" .. (name or spec) end
  local hit
  if name then -- node:something we do not have
  elseif spec:match("^%.%.?/") or spec == "." or spec == ".." or spec:sub(1, 1) == "/" then
    local p = "/" .. fs.combine(spec:sub(1, 1) == "/" and "" or dir, spec)
    hit = file(p) or folder(p)
  else
    local d = dir
    while d do
      local p = "/" .. fs.combine(d, "node_modules/" .. spec)
      hit = file(p) or folder(p)
      if hit then break end
      d = d ~= "/" and parent(d) or nil
    end
  end
  if hit then return hit end
  jsError("MODULE_NOT_FOUND", "Cannot find module '" .. spec .. "'")
end

local function isModule(path, src)
  if path:match("%.mjs$") then return true end
  if path:match("%.cjs$") then return false end
  local d = parent(path)
  while d do
    local pkg = packageJson(d)
    if pkg then
      local t = R.G(pkg, "type")
      if t then return t == "module" end
      break
    end
    d = d ~= "/" and parent(d) or nil
  end
  src = "\n" .. src
  return (src:find("\n%s*import%s*[%w_{%*\"']") or src:find("\n%s*export[%s{%*]")) ~= nil
end
local function source(path)
  local s, why = read(path)
  if not s then jsError("ENOENT", tostring(why)) end
  return (R.bytes.text((s:gsub("^\239\187\191", ""))):gsub("^#!", "//"))
end

requireFor = function(dir)
  local require = fn(function(id)
    if type(id) ~= "string" or id == "" then R.typeError("The \"id\" argument must be a non-empty string") end
    local path = resolve(id, dir)
    local name = path:match("^node:(.*)")
    if name then return builtin(name) end
    return load_(path)
  end, "require", 1)
  R.S(require, "resolve", fn(function(id) return (resolve(id, dir)) end, "resolve", 1))
  return require
end

local main
load_ = function(path, isMain)
  local m = cache[path]
  if m then return R.G(m, "exports") end
  local dir = parent(path)
  m = obj{id = isMain and "." or path, filename = path, path = dir, exports = obj(), loaded = false}
  cache[path] = m
  if isMain then main = m end
  local ok, e = pcall(function()
    if path:match("%.json$") then return R.S(m, "exports", json(source(path))) end
    local src = source(path)
    if isModule(path, src) then return R.S(m, "exports", R.import(path, path)) end
    local require = requireFor(dir)
    R.S(require, "main", main)
    local exports = R.G(m, "exports")
    R.call(wrap(src, path, "exports, require, module, __filename, __dirname"), exports, exports, require, m, path, dir)
  end)
  if not ok then cache[path] = nil error(e, 0) end
  R.S(m, "loaded", true)
  return R.G(m, "exports")
end

-- import: an ES file goes straight in; CommonJS and built-ins get an ES module that re-exports
local RESERVED = {}
for w in ("await break case catch class const continue debugger default delete do else enum export extends false finally for function if implements "
  .. "import in instanceof interface let new null package private protected public return static super switch this throw true try typeof var void while with yield"):gmatch("%a+") do RESERVED[w] = true end
local function required(path)
  local name = path:match("^node:(.*)")
  if name then return builtin(name) end
  return load_(path)
end
R.hidden(GO, "__cjs", fn(required, "__cjs", 1))
R.loadModule = function(spec, from)
  local path = resolve(spec, from:sub(1, 1) == "/" and parent(from) or absolute("."))
  if not path:match("^node:") and not path:match("%.json$") then
    local src = source(path)
    if isModule(path, src) then return src, path end
  end
  local value = required(path)
  local names = {}
  if type(value) == "table" and value ~= NULL then
    for _, k in ipairs(R.ownKeys(value)) do
      if type(k) == "string" and k:match("^[%a_$][%w_$]*$") and not RESERVED[k] and k ~= "m__" and k ~= "prototype" and k ~= "name" and k ~= "length" then
        names[#names + 1] = k
      end
    end
  end
  local src = "const m__ = __cjs(" .. string.format("%q", path) .. ")\nexport default m__\n"
  if names[1] then src = src .. "export const {" .. table.concat(names, ",") .. "} = m__\n" end
  return src, path
end

---------------------------------------------------------------- native parts of the built-in modules
-- internet url -> requests in order
local waiting = {}
local function headerObj(t) local o = obj() for k, v in pairs(t) do R.S(o, k:lower(), v) end return o end
local function headerTable(h)
  local t = {}
  if type(h) == "table" then for _, k in ipairs(R.ownKeys(h)) do if type(k) == "string" then t[k] = R.TOS(R.G(h, k)) end end end
  return t
end
local function later(f) ticks[#ticks + 1] = {fn(f), n = 1} end
-- request from a server (game network or tunnel) to the JS handler
-- who asked, when net.lua checked it (req.socket.player); otherwise undefined
local function playerObj(p) return p and obj{uuid = p.uuid, name = p.name} or nil end
local function incoming(handler, req, from, reply)
  guard(R.call, handler, nil, req.method, req.path, headerObj(req.headers), R.bytes.pour(req.body or ""), from,
    fn(function(status, headers, body) return reply(status, headerTable(headers), bytes(body)) end), playerObj(req.player))
  drain()
end

native = obj{
  write = fn(function(s, color) out(R.TOS(s), color) end),
  cwd = fn(function() return absolute(".") end),
  id = fn(function() return os.getComputerID() end),
  nextTick = fn(function(f, ...)
    if not R.isfn(f) then R.typeError("Callback must be a function") end
    ticks[#ticks + 1] = {f, ..., n = select("#", ...) + 1}
  end),
  exit = fn(function(c) stop(tonumber(c) or 0) end),
  hooks = fn(function(onUncaught, onExit) uncaughtHook, exitHook = onUncaught, onExit end),
  stdin = fn(function(f)
    if not stdin then hold(1) end
    stdin = function(s) R.call(f, nil, s .. "\n") end
  end),
  -- files
  stat = fn(function(p)
    p = absolute(p)
    need(p, "stat")
    local a = fs.attributes(p)
    return obj{dir = a.isDir, size = a.size, mtime = a.modified or 0}
  end),
  exists = fn(function(p) return fs.exists(absolute(p)) end),
  read = fn(function(p, enc)
    p = absolute(p)
    need(p, "open")
    if fs.isDir(p) then fail("EISDIR", "read", p) end
    local s = read(p)
    if not enc then return R.bytes.pour(s) end
    return decode(s, enc)
  end),
  writeFile = fn(function(p, data, enc, append)
    p = absolute(p)
    into(p, "open")
    if fs.isDir(p) then fail("EISDIR", "open", p) end
    local s = bytes(data, enc)
    local f, why = fs.open(p, R.T(append) and "ab" or "wb")
    if not f then fail(tostring(why):find("space") and "ENOSPC" or "EROFS", "open", p) end
    local ok = pcall(f.write, s)
    local closed = pcall(f.close)
    if not (ok and closed) then fail("ENOSPC", "write", p) end
  end),
  readdir = fn(function(p)
    p = absolute(p)
    need(p, "scandir")
    if not fs.isDir(p) then fail("ENOTDIR", "scandir", p) end
    return arr(fs.list(p))
  end),
  mkdir = fn(function(p, recursive)
    p = absolute(p)
    if fs.exists(p) then
      if not (R.T(recursive) and fs.isDir(p)) then fail("EEXIST", "mkdir", p) end
      return
    end
    if not R.T(recursive) then into(p, "mkdir") end
    disk("mkdir", p, fs.makeDir, p)
  end),
  remove = fn(function(p, syscall, recursive, force)
    p = absolute(p)
    if not fs.exists(p) then
      if R.T(force) then return end
      fail("ENOENT", syscall, p)
    end
    local dir = fs.isDir(p)
    if syscall == "unlink" and dir then fail("EISDIR", syscall, p) end
    if syscall == "rmdir" and not dir then fail("ENOTDIR", syscall, p) end
    if dir and not R.T(recursive) then
      if syscall == "rm" then fail("EISDIR", syscall, p) end
      if #fs.list(p) > 0 then fail("ENOTEMPTY", syscall, p) end
    end
    fs.delete(p)
  end),
  rename = fn(function(a, b, copy)
    a, b = absolute(a), absolute(b)
    local syscall = R.T(copy) and "copyfile" or "rename"
    need(a, syscall)
    into(b, syscall)
    if a == b then return end
    if fs.isDir(b) then -- never delete a tree by mistake, as Node does
      if not fs.isDir(a) then fail("EISDIR", syscall, b) end
      if #fs.list(b) > 0 then fail("ENOTEMPTY", syscall, b) end
    end
    -- before deleting the target: copying must fit
    if R.T(copy) and fs.getSize(a) > fs.getFreeSpace("/") then fail("ENOSPC", syscall, b) end
    if fs.exists(b) then fs.delete(b) end
    disk(syscall, b, fs[R.T(copy) and "copy" or "move"], a, b)
  end),
  craftos = fn(function(target)
    local make = assert(loadfile(DIR .. "/node/craftos.lua", nil, env))()(R, {env = env, block = block, spawn = function(f, keep)
      if keep then
        hold(1)
        spawn(function() f() hold(-1) end)
      else spawn(f) end
    end})
    bridge = make(target)
    bridge.target = target
  end),
  players = fn(function(name, a, b, cb)
    hold(1)
    spawn(function()
      local ok, value, why = pcall(function()
        players = players or assert(loadfile(DIR .. "/players.lua", nil, env))()
        if not name then return true end
        return players[name](a, b) -- players.lua checks the types
      end)
      hold(-1)
      if not cb then return end
      if not ok then why, value = tostring(value), nil end
      -- later: whoever asked has not set the catch yet
      later(function() R.call(cb, nil, value == nil and tostring(why) or NULL, bridge.value(value)) end)
    end)
  end),
  -- services of config.json
  services = fn(function(op, name, options, cb)
    services = services or assert(loadfile(DIR .. "/node/services.lua", nil, env))(DIR, R)
    local ok, value = pcall(services[op], name, options)
    later(function() R.call(cb, nil, ok and NULL or tostring(value), ok and value or nil) end)
  end),
  isClass = fn(function(f) return rawget(f, R.ISCLASS) == true end),
  -- bytes
  encode = fn(function(s, enc) return R.bytes.pour(encode(R.TOS(s), enc)) end),
  decode = fn(function(a, enc) return decode(R.bytes.raw(a), enc) end),
  -- network
  dns = fn(function(...)
    names = names or assert(loadfile(DIR .. "/node/dns.lua", nil, env))()(R, net, {obj = obj, arr = arr, hold = hold, later = later,
      call = function(f, ...) if f then guard(R.call, f, nil, ...) drain() end end})
    return names(...)
  end),
  listen = fn(function(port, handler)
    local why = net.listen(port, function(req, reply) incoming(handler, req, "pc" .. req.from, reply) end)
    if why then return why end
    hold(1)
  end),
  unlisten = fn(function(port) if net.close(port) then hold(-1) end end),
  -- public address (tunnel.lua): returns {url, close} or the reason
  publish = fn(function(port, handler)
    local t, why
    block(function()
      local ok, a, b = pcall(function()
        return assert(loadfile(DIR .. "/tunnel.lua", nil, env))().open{port = port, onRequest = function(req, reply)
          if (req.headers or {}).upgrade then
            return reply{status = 426, headers = {["content-type"] = "text/plain"}, body = "WebSocket on the public address does not exist yet"}
          end
          incoming(handler, req, "tunnel", function(status, h, body) return reply{status = status, headers = h, body = body} end)
        end}
      end)
      t, why = ok and a, ok and b or a
    end)
    if not t then return tostring(why) end
    hold(1)
    local task = spawn(t.run)
    local open = true
    local function close()
      if not open then return end
      open, tunnels[task] = false, nil
      tasks[task] = nil
      hold(-1)
      pcall(t.close)
    end
    tunnels[task] = close
    return obj{url = t.url, close = fn(close)}
  end),
  -- server WebSocket: accept(conn, path, headers, from) says whether it accepts
  upgrade = fn(function(port, accept)
    net.upgrade(port, function(conn, req)
      local handlers, yes
      local function call(name, ...)
        guard(R.call, R.G(handlers, name), nil, ...)
        drain()
      end
      local link = obj{
        send = fn(function(data, binary) return conn:send(R.T(binary) and bytes(data) or R.TOS(data), R.T(binary)) end),
        close = fn(function(c, reason) conn:close(tonumber(c), type(reason) == "string" and reason or nil) end),
        terminate = fn(function() conn:terminate() end),
        on = fn(function(h) handlers = h end),
      }
      conn.on = {
        message = function(data, binary) if handlers then call("message", binary and R.bytes.pour(data) or data, binary) end end,
        error = function(why) if handlers then call("error", why) end end,
        close = function(c, reason) hold(-1) if handlers then call("close", c, reason) end end,
      }
      guard(function() yes = R.T(R.call(accept, nil, link, req.path, headerObj(req.headers), "pc" .. req.from, playerObj(req.player))) end)
      if yes then hold(1) end
      return yes
    end)
  end),
  request = fn(function(url, method, headers, body, redirect, timeout, cb)
    local o = {url = url, method = method, headers = headerTable(headers), binary = true,
      redirect = R.T(redirect), timeout = type(timeout) == "number" and timeout > 0 and timeout / 1000 or nil}
    if body ~= nil and body ~= NULL then o.body = bytes(body) end
    hold(1)
    local live, id = true, nil
    local function done(err, status, h, data)
      if not live then return end
      live = false
      hold(-1)
      guard(R.call, cb, nil, err or NULL, status or 0, h and headerObj(h) or obj(), data and R.bytes.pour(data) or NULL)
      drain()
    end
    local cancel = fn(function()
      if not live then return end
      live = false
      hold(-1)
      if id then net.cancel(id) end
    end)
    if net.parse(url) then id = net.request(o, done)
    elseif not (http and http.request(o)) then later(function() done("ENOTFOUND") end)
    else
      waiting[url] = waiting[url] or {}
      table.insert(waiting[url], done)
    end
    return cancel
  end),
}

---------------------------------------------------------------- globals
local function lazy(name, get)
  R.define(GO, name, {get = fn(get, name), set = fn(function(v) R.define(GO, name, {value = v, hasValue = true, writable = true, configurable = true}) end),
    enumerable = false, configurable = true})
end
for _, n in ipairs{"requestAnimationFrame", "cancelAnimationFrame"} do R.DEL(GO, n) end
R.hidden(GO, "global", GO)
lazy("Buffer", function() return R.G(builtin("buffer"), "Buffer") end)
lazy("URL", function() return R.G(builtin("url"), "URL") end)
lazy("URLSearchParams", function() return R.G(builtin("url"), "URLSearchParams") end)
lazy("fetch", function() return R.G(builtin("http"), "fetch") end)
lazy("process", function() return builtin("process") end)
-- the same WebSocket as the pages; each connection keeps the program alive until it closes
lazy("WebSocket", function()
  return assert(loadfile(DIR .. "/websocket.lua", nil, env))()(R, function(url, protocols, on)
    local message, error_, open, close = on.message, on.error, on.open, on.close
    hold(1)
    return net.connect(url, protocols, {
      open = function(p) guard(open, p) drain() end,
      message = function(d, b) guard(message, d, b) drain() end,
      error = function(why) guard(error_, why) drain() end,
      close = function(c, r, clean) hold(-1) guard(close, c, r, clean) drain() end,
    })
  end)
end)
R.hidden(GO, "setImmediate", fn(function(f, ...)
  if not R.isfn(f) then R.typeError("Callback must be a function") end
  local t = obj()
  immediates[#immediates + 1] = {f, ..., n = select("#", ...) + 1, t = t}
  return t
end, "setImmediate", 1))
R.hidden(GO, "clearImmediate", fn(function(t)
  for _, i in ipairs(immediates) do if i.t == t then i[1] = nil end end
end, "clearImmediate", 1))

local console, indent = obj(), ""
R.hidden(GO, "console", console)
local function util(name) return R.G(builtin("util"), name) end
R.inspect = function(v) return R.call(util("inspect"), nil, v) end
local function say(color, prefix, ...)
  local text = (prefix or "") .. R.call(util("format"), nil, ...)
  if indent ~= "" then text = indent .. text:gsub("\n", "\n" .. indent) end
  out(text .. "\n", color)
end
for name, color in pairs{log = false, info = false, debug = false, warn = "yellow", error = "red"} do
  R.hidden(console, name, fn(function(...) say(color or nil, nil, ...) end, name))
end
R.hidden(console, "trace", fn(function(...) say(nil, "Trace: ", ...) end, "trace"))
R.hidden(console, "dir", fn(function(v) out(R.inspect(v) .. "\n") end, "dir"))
R.hidden(console, "group", fn(function(...) if select("#", ...) > 0 then say(nil, nil, ...) end indent = indent .. "  " end, "group"))
R.hidden(console, "groupEnd", fn(function() indent = indent:sub(3) end, "groupEnd"))

---------------------------------------------------------------- loop
local function response(r)
  local h = {}
  for k, v in pairs(r.getResponseHeaders()) do h[k] = v end
  local status, body = r.getResponseCode(), r.readAll() or ""
  r.close()
  return status, h, body
end
local function dispatch(e)
  if net.event(e) then return end
  local list = (e[1] == "http_success" or e[1] == "http_failure") and waiting[e[2]]
  if list then
    local done = table.remove(list, 1)
    if #list == 0 then waiting[e[2]] = nil end
    local r = e[1] == "http_success" and e[3] or e[4]
    if not r then return done(tostring(e[3]):lower():find("time") and "ETIMEDOUT" or "ECONNREFUSED") end
    return done(nil, response(r))
  end
  key(e)
  deliver(e)
  craftosEvent(e)
end
-- phases as in Node: timers, an I/O event, setImmediate
local function loop()
  while not exiting do
    drain()
    local nt = R.nextTimer()
    if nt and nt <= 0 then R.runTimers() drain() nt = R.nextTimer() end
    if exiting or not (nt or #immediates > 0 or handles > 0 or listening()) then break end
    local timer
    if #immediates > 0 or nt == 0 then os.queueEvent("node_tick") elseif nt then timer = os.startTimer(nt / 1000) end
    local e = table.remove(inbox, 1) or event(os.pullEventRaw())
    if e[1] == "terminate" then code = 130 break end
    if timer and not (e[1] == "timer" and e[2] == timer) then os.cancelTimer(timer) end
    dispatch(e)
    local now = immediates
    immediates = {}
    for _, t in ipairs(now) do
      if t[1] then guard(R.call, t[1], nil, unpack(t, 2, t.n)) drain() end
    end
  end
end

return function(args)
  local argv = {"/node"}
  local start
  local function globals(name)
    local require = requireFor(absolute("."))
    local m = obj{id = name, exports = obj()}
    R.hidden(GO, "require", require) R.hidden(GO, "module", m) R.hidden(GO, "exports", R.G(m, "exports"))
    R.hidden(GO, "__filename", name) R.hidden(GO, "__dirname", ".")
  end
  if args[1] == "-e" then
    if not args[2] then print(t("node.usage")) return 9 end
    for i = 3, #args do argv[#argv + 1] = args[i] end
    start = function() globals("[eval]") R.compile(args[2], "[eval]")() end
  elseif args[1] then
    local path = absolute(args[1])
    argv[#argv + 1] = path
    for i = 2, #args do argv[#argv + 1] = args[i] end
    start = function() load_(resolve(path, "/"), true) end
  else
    start = function()
      globals("[repl]")
      out(t("node.repl_banner") .. "\n> ")
      hold(1)
      stdin = function(s)
        if s == ".exit" then stop(0) end
        if s:find("%S") then
          local ok, v = R.run(s:match("^%s*{") and "(" .. s .. ")" or s, "[repl]")
          if ok then out(R.inspect(v) .. "\n") else out("Uncaught " .. v .. "\n", "red") end
        end
        out("> ")
      end
    end
  end
  R.S(native, "argv", arr(argv))
  R.S(native, "env", obj(service and service.env))
  if service then R.S(native, "notify", fn(function(s) service.notify(R.TOS(s)) end)) end
  local ok, e = pcall(function()
    guard(start)
    loop()
  end)
  if exitHook then exiting = false pcall(R.call, exitHook, nil, code) end
  net.stop()
  for _, close in pairs(tunnels) do close() end
  if not ok and e ~= EXIT then error(e, 0) end
  return code
end
