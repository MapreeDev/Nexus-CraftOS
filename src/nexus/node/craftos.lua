-- ponte generica entre o JavaScript e as APIs Lua do computador (modulo "craftos")
-- valores: nil<->undefined, sequencia<->Array (tabela vazia = []), outra tabela<->objeto, string = latin1,
-- Buffer/Uint8Array/ArrayBuffer -> string de bytes, varios retornos -> Array, erro Lua -> Error.
-- (false ou nil, "motivo") devolve so o primeiro, e o motivo fica em craftos.lastError.
-- Promise: turtle.*, commands.*, peripheral.call, os metodos dos perifericos (menos os de tela, com blit)
-- e a lista ASYNC. O resto e sincrono, mesmo quando a funcao cede por dentro.
return function(R, host)
local NULL, env = R.NULL, host.env
local unpack = table.unpack or unpack
local ASYNC = {turtle = true, commands = true, ["peripheral.call"] = true, sleep = true, read = true, ["os.sleep"] = true, ["os.run"] = true,
  ["os.pullEvent"] = true, ["os.pullEventRaw"] = true, ["shell.run"] = true, ["shell.execute"] = true, ["gps.locate"] = true,
  ["rednet.receive"] = true, ["rednet.lookup"] = true, ["http.get"] = true, ["http.post"] = true, ["textutils.slowWrite"] = true,
  ["textutils.slowPrint"] = true, ["textutils.pagedPrint"] = true, ["textutils.pagedTabulate"] = true}
-- bibliotecas do Lua, que o JavaScript nao precisa
local PLAIN = {_G = true, _ENV = true, arg = true, coroutine = true, debug = true, io = true, math = true, package = true, string = true, table = true, utf8 = true,
  bit = true, bit32 = true, jit = true, load = true, loadfile = true, loadstring = true, dofile = true, require = true, module = true}
local originals = setmetatable({}, {__mode = "k"}) -- objeto JS -> tabela Lua de onde veio
local mirrors = setmetatable({}, {__mode = "k"}) -- o mesmo objeto de funcoes volta como o mesmo objeto JS
local craftos

local tojs, tolua, method

local function sequence(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k % 1 ~= 0 or k < 1 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return n
end
tojs = function(v, async, seen)
  local kind = type(v)
  if kind == "function" then return method(v, "", async) end
  if kind == "thread" or kind == "userdata" then return nil end
  if kind ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  if mirrors[v] then return mirrors[v] end
  local n = sequence(v)
  local o = n and R.newarr({}, 0) or R.OBJ()
  seen[v] = o
  if n then
    for i = 1, n do R.S(o, i - 1, tojs(v[i], async, seen)) end
  else
    local keys_ = {}
    for k in pairs(v) do if type(k) == "string" or type(k) == "number" then keys_[#keys_ + 1] = k end end
    table.sort(keys_, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys_) do
      local x = v[k]
      if type(x) == "function" then originals[o], mirrors[v] = v, o end
      R.S(o, tostring(k), type(x) == "function" and method(x, tostring(k), async) or tojs(x, async, seen))
    end
  end
  return o
end

tolua = function(v, seen)
  if v == nil or v == NULL then return nil end
  if type(v) ~= "table" then return v end
  if originals[v] then return originals[v] end
  if R.isfn(v) then
    return function(...)
      local args = {}
      for i = 1, select("#", ...) do args[i] = tojs((select(i, ...))) end
      return tolua(R.call(v, nil, unpack(args, 1, select("#", ...))))
    end
  end
  local h = rawget(v, R.HOST)
  if h and (h.kind == "ArrayBuffer" or h.ty) then return R.bytes.raw(v) end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local t = {}
  seen[v] = t
  if getmetatable(v).arr then
    for i = 1, R.G(v, "length") do t[i] = tolua(R.G(v, i - 1), seen) end
  else
    for _, k in ipairs(R.ownKeys(v)) do
      if type(k) == "string" then t[k:match("^%-?%d+$") and tonumber(k) or k] = tolua(R.G(v, k), seen) end
    end
  end
  return t
end

-- resultado de uma chamada Lua, como o JavaScript o recebe
local function result(async, ok, ...)
  if not ok then
    local why = ...
    local e = R.mkerr("Error", tostring(why))
    return false, e
  end
  local n, r = select("#", ...), {...}
  while n > 0 and r[n] == nil do n = n - 1 end
  if n >= 2 and not r[1] and type(r[2]) == "string" then
    R.S(craftos, "lastError", r[2])
    n = 1
  end
  if n < 2 then return true, tojs(r[1], async) end
  local list = R.newarr({}, 0)
  for i = 1, n do R.S(list, i - 1, tojs(r[i], async)) end
  return true, list
end

method = function(f, name, async)
  return R.FN(function(_, ...)
    local args, n = {}, select("#", ...)
    for i = 1, n do args[i] = tolua((select(i, ...))) end
    if async then
      local p, resolve, reject = R.deferred()
      host.spawn(function()
        local good, v = result(async, pcall(f, unpack(args, 1, n)))
        if good then resolve(v) else reject(v) end
      end, true)
      return p
    end
    local r
    host.block(function() r = {result(false, pcall(f, unpack(args, 1, n)))} end)
    if not r[1] then R.THROW(r[2]) end
    return r[2]
  end, name, 0)
end

local function api(name, t)
  if type(t) == "function" then return method(t, name, ASYNC[name]) end
  local o = R.OBJ()
  originals[o], mirrors[t] = t, o
  local keys_ = {}
  for k in pairs(t) do if type(k) == "string" then keys_[#keys_ + 1] = k end end
  table.sort(keys_)
  for _, k in ipairs(keys_) do
    local v = t[k]
    R.S(o, k, type(v) == "function" and method(v, k, ASYNC[name] or ASYNC[name .. "." .. k]) or tojs(v))
  end
  return o
end

-- periferico: objeto com os metodos reais (inclusive os de mods)
local function wrapped(name)
  local p = name ~= nil and env.peripheral.wrap(name)
  if not p then return nil end
  return tojs(p, not p.blit)
end
local function peripherals()
  local o = api("peripheral", env.peripheral)
  local function find(kind)
    local out = {}
    for _, name in ipairs(env.peripheral.getNames()) do
      if env.peripheral.hasType(name, kind) then out[#out + 1] = name end
    end
    return out
  end
  local function fn_(name, f) R.S(o, name, R.FN(function(_, a) return f(a ~= nil and R.TOS(a) or nil) end, name, 1)) end
  fn_("wrap", wrapped)
  fn_("find", function(kind) return wrapped(find(kind)[1]) end)
  fn_("findAll", function(kind)
    local out = {}
    for i, name in ipairs(find(kind)) do out[i] = wrapped(name) end
    return R.newarr(out, #out)
  end)
  return o
end
local SHORTCUT = {speaker = true, monitor = true, printer = true, drive = true, modem = true}

return function(target)
  craftos = target
  local cache = {}
  local function lazy(name, get)
    R.define(craftos, name, {get = R.FN(function()
      local v = cache[name]
      if v == nil then v = get() cache[name] = v end
      return v
    end, name, 0), enumerable = true, configurable = true})
  end
  local names = {}
  for _, scope in ipairs{env._G or {}, env} do
    for k, v in pairs(scope) do
      if type(k) == "string" and not PLAIN[k] and k ~= "players" and (type(v) == "table" or type(v) == "function") then names[k] = true end
    end
  end
  for _, k in ipairs{"os", "fs", "term", "peripheral", "shell", "sleep"} do if env[k] then names[k] = true end end
  local sorted = {}
  for k in pairs(names) do sorted[#sorted + 1] = k end
  table.sort(sorted)
  local done = {}
  for _, k in ipairs(sorted) do
    if k ~= "peripheral" and not SHORTCUT[k] then
      local v = env[k]
      -- rs e redstone sao a mesma tabela: um objeto so
      done[v] = done[v] or k
      local owner = done[v]
      lazy(k, owner == k and function() return api(k, v) end or function() return R.G(craftos, owner) end)
    end
  end
  if env.peripheral then
    lazy("peripheral", peripherals)
    for k in pairs(SHORTCUT) do
      R.define(craftos, k, {get = R.FN(function()
        for _, name in ipairs(env.peripheral.getNames()) do
          if env.peripheral.hasType(name, k) then return wrapped(name) end
        end
      end, k, 0), configurable = true})
    end
  end
  return {value = tojs, event = function(e)
    local who = e[1]:match("^nexus_player_(%a+)$")
    if who then return "players", {tojs({uuid = e[2], name = e[3]})}, 1, who end
    local args = {}
    for i = 2, e.n do args[i - 1] = tojs(e[i]) end
    return nil, args, e.n - 1, e[1]
  end}
end
end
