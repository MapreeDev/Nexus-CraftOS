-- a full disk: parts nobody is using leave to make room, the least recently used first
if jit then jit.off() end
table.unpack = table.unpack or unpack
_ENV = _ENV or _G
local G = assert(loadfile("src/nexus/get.lua"))()
local FILES = {"nexus/web.lua", "nexus/lang/en.lua", "nexus/lang/pt.lua", "nexus/doom.lua", "nexus/tunnel.lua", "nexus/screen.lua",
  "nexus/engine/webp.lua", "nexus/tv.lua", "nexus/files.lua", "nexus/node/init.lua", "nexus/js/init.lua", "nexus/js/dom.lua",
  "nexus/zap/server.js", "nexus/auth.lua"}
local SIZE = 2000
local body, lines = {}, {"base http://base/src/"}
for _, name in ipairs(FILES) do
  body[name] = 'return "' .. ("x"):rep(SIZE - 10) .. '"\n'
  lines[#lines + 1] = next(G.parts(name)) and name .. " " .. G.hash(body[name]) or name
end
local manifest = table.concat(lines, "\n") .. "\n"
local core = {["/nexus/web.lua"] = body["nexus/web.lua"], ["/nexus/lang/en.lua"] = body["nexus/lang/en.lua"],
  ["/nexus/manifest"] = manifest, ["/nexus/meu.lua"] = "mine", ["/startup.lua"] = "mine", ["/zap/dados/a"] = "saved"}

local disk, capacity, offline, lang
local function taken() local n = 0 for _, s in pairs(disk) do n = n + #s end return n end
fs = {exists = function(p) return disk[p] ~= nil end, getSize = function(p) return #disk[p] end,
  getFreeSpace = function() return capacity - taken() end, delete = function(p) disk[p] = nil end,
  move = function(a, b) disk[a], disk[b] = nil, disk[a] end,
  open = function(p, mode)
    if mode:sub(1, 1) == "r" then
      if not disk[p] then return nil end
      return {readAll = function() return disk[p] end, close = function() end}
    end
    return {write = function(s) disk[p] = s end, close = function() end}
  end}
http = {get = function(o)
  if offline then return nil, "Could not connect" end
  local data = body[o.url:match("^http://base/src/(.*)")]
  return {readAll = function() return data end, close = function() end}
end}
settings = {get = function(name, d) if name == "nexus.lang" then return lang end return d end}
local host = loadfile
loadfile = function(p, ...) return host((p:gsub("^/nexus", "src/nexus")), ...) end

-- each program has its own environment; the globals are the computer's
local said
local function program()
  local env = setmetatable({}, {__index = _G})
  env._ENV = env
  local chunk = assert(host("src/nexus/get.lua", "t", env))
  if setfenv then setfenv(chunk, env) end
  local get = chunk()
  return {need = function(key) return get.need(key, function(s) said[#said + 1] = s end) end, release = get.release}
end
local function has(name) return disk["/nexus/" .. name] ~= nil end
local function reset()
  disk, capacity, offline, lang, said, _G.__nexus_parts = {}, 1e6, false, "en", {}, nil
  for p, s in pairs(core) do disk[p] = s end
end
-- installs parts in this order of use, by a program that then ends
local function used(...)
  local p = program()
  for _, key in ipairs{...} do assert(p.need(key) == true, key) end
  p.release()
  said = {}
end
-- room for `files` more part files, on top of the margin that need() keeps
local function room(files) capacity = taken() + 10000 + files * SIZE + 100 end
local function untouched()
  for p, s in pairs(core) do assert(disk[p] == s, "failed: touched " .. p) end
end

-- least recently used first, only as many as needed
reset()
used("webp", "video", "files", "webp")
room(0)
assert(program().need("zap") == true and has("zap/server.js"), "failed: did not make room")
assert(not has("tv.lua") and has("files.lua") and has("engine/webp.lua"), "failed: not the least recently used")
assert(said[2] and said[2]:find("video player", 1, true) and said[2]:find("KB"), "failed: nothing said: " .. tostring(said[2]))
untouched()
reset()
used("webp", "video", "files")
room(-1)
assert(program().need("zap") == true, "failed: two parts")
assert(not has("engine/webp.lua") and not has("tv.lua") and has("files.lua"), "failed: wrong number of parts")
-- what left comes back when asked for
capacity = 1e6
assert(program().need("video") == true and has("tv.lua"), "failed: did not come back")

-- not enough even without all of them: nothing leaves
reset()
used("webp")
room(-3)
local ok, why = program().need("zap")
assert(not ok and why:find("Not enough space", 1, true) and has("engine/webp.lua") and #said == 1, "failed: " .. tostring(why))

-- a running program keeps its parts; when it ends, or after a restart, they can go
for _, how in ipairs{"release", "reboot"} do
  reset()
  local a = program()
  assert(a.need("webp") == true)
  room(0)
  assert(not program().need("zap") and has("engine/webp.lua"), "failed: removed a part in use")
  if how == "release" then a.release() else _G.__nexus_parts = nil end
  assert(program().need("zap") == true and not has("engine/webp.lua"), "failed: stale mark after " .. how)
end

-- shared files leave only when no part still in use needs them
reset()
used("node", "doom")
assert(program().need("doom") == true)
room(2)
assert(program().need("video") == true and program().need("files") == true)
room(0)
assert(program().need("zap") == true and program().need("webp") == true, "failed: room from node")
assert(not has("node/init.lua") and not has("js/init.lua") and not has("js/dom.lua") and not has("auth.lua"), "failed: node stayed")
assert(has("tunnel.lua") and has("screen.lua") and has("doom.lua"), "failed: removed what Doom uses")
-- JavaScript in use and Node not: only Node's own files leave
reset()
used("node")
assert(program().need("js") == true)
room(0)
assert(program().need("video") == true, "failed: room from node without js")
assert(not has("node/init.lua") and has("js/init.lua") and has("js/dom.lua"), "failed: removed the engine in use")

-- services of config.json keep their parts, running or not
reset()
used("node", "zap", "webp")
disk["/nexus/config.json"] = '{"services":{"zap":{"run":"zap/server.js"}}}'
room(0)
assert(program().need("video") == true and not has("engine/webp.lua"), "failed: webp should go")
assert(has("node/init.lua") and has("zap/server.js") and has("js/init.lua"), "failed: removed a service's part")
assert(disk["/nexus/config.json"], "failed: removed config.json")

-- the chosen language stays; the other one can go
reset()
used("lang_pt")
lang = "pt"
room(0)
assert(not program().need("video") and has("lang/pt.lua"), "failed: removed the language in use")
lang = "en"
assert(program().need("video") == true and not has("lang/pt.lua"), "failed: unused language stayed")

-- no network: nothing leaves
reset()
used("webp")
room(0)
offline = true
assert(not program().need("zap") and has("engine/webp.lua"), "failed: removed without a way back")

-- copied by hand, without the list: never removes
reset()
used("webp")
disk["/nexus/manifest"] = nil
room(0)
assert(program().need("zap") == true and has("engine/webp.lua"), "failed: removed without a manifest")

-- the commands end their marks, also when stopped with Ctrl+T
reset()
for _, cmd in ipairs{"node", "doom", "zap"} do
  local env = setmetatable({shell = {getRunningProgram = function() return cmd .. ".lua" end},
    fs = setmetatable({getDir = function() return "" end, combine = function(_, b) return b end}, {__index = fs})}, {__index = _G})
  env._ENV = env
  env.loadfile = function(p)
    local chunk
    if p:find("get.lua", 1, true) then chunk = assert(host("src/nexus/get.lua", "t", env))
    elseif p:find("i18n.lua", 1, true) then return function() return {t = function(k) return k end} end
    elseif p:find("services.lua", 1, true) then return function() return {add = function() error("Terminated", 0) end} end
    else return function() return setmetatable({run = function() error("Terminated", 0) end},
      {__call = function() error("Terminated", 0) end}) end end
    if setfenv then setfenv(chunk, env) end
    return chunk
  end
  env.printError, env.print = function() end, function() end
  if cmd == "zap" then
    env.loadfile = (function(lf) return function(p)
      if p:find("services.lua", 1, true) then return function() return {add = function() end, running = function() error("Terminated", 0) end} end end
      return lf(p)
    end end)(env.loadfile)
  end
  local chunk = assert(host("src/" .. cmd .. ".lua", "t", env))
  if setfenv then setfenv(chunk, env) end
  local ran, e = pcall(chunk)
  assert(not ran and tostring(e):find("Terminated"), "failed: " .. cmd .. ": " .. tostring(e))
  assert(not next(_G.__nexus_parts or {}), "failed: " .. cmd .. " left its parts marked")
end
print("EVICT OK")
