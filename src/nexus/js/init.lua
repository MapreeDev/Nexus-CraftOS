-- JS runtime: local R = assert(loadfile(dir.."/init.lua", nil, _ENV))(dir)
--   R.global                  global object (window)
--   R.run(source, name)       -> true, value | false, "Name: message (file:line)"
--   R.fn(name, arity, impl)   -> JS function; impl(this, ...) receives and returns JS values
--   R.jobs()                  runs the microtasks; R.runTimers() / R.nextTimer() (lib2)
--   R.tick                    optional: called from time to time to yield
--   R.budget                  CPU ms per entry before aborting (10000)
--   R.loadModule(spec, from)  -> source, name   (import/export)
-- values: undefined = nil, null = R.NULL, strings in Latin-1 (R.latin1(utf8) converts)
-- cp(n): optional, screen glyph for a Unicode code point outside Latin-1
local dir, cp = ...
local env = _ENV or getfenv()
local R = {cp = cp}
for _, m in ipairs{"lex", "parse", "core", "lib", "lib2", "bigint", "gen"} do
  local path = dir .. "/" .. m .. ".lua"
  if m == "lib" then
    -- what core and the libraries expect before lib.lua
    R.ObjectProto = {}
    R.global = R.newobj(R.ObjectProto)
    R.BOUND, R.BARGS, R.ISCLASS = {}, {}, {}
    R.chunkNames = {}
  end
  local f, err = loadfile(path, nil, env)
  if f then f()(R)
  elseif not (m == "lib" or m == "lib2") then error(err, 0) end
end
local unpack = table.unpack or unpack
local co, rawget, rawset, select, error, pcall, type = coroutine, rawget, rawset, select, error, pcall, type
local NULL, EXC, FATAL, RET = R.NULL, R.EXC, R.FATAL, R.RET
R.errorProtos = R.errorProtos or {Error = R.newobj(R.ObjectProto)}
R.ArrayProto = R.ArrayProto or R.newobj(R.ObjectProto)
R.StringProto = R.StringProto or R.newobj(R.ObjectProto)
R.NumberProto = R.NumberProto or R.newobj(R.ObjectProto)
R.BooleanProto = R.BooleanProto or R.newobj(R.ObjectProto)
R.objectMT = R.objectMT or R.instmt(R.ObjectProto)
R.arrayMT = R.arrayMT or R.arrmt(R.ArrayProto)
R.symIterator = R.symIterator or {}
R.symAsyncIterator = R.symAsyncIterator or {}
R.inspect = R.inspect or tostring
-- Intl is loaded only when the page asks for it (or a toLocaleString)
do
  local loaded
  function R.intl()
    if not loaded then loaded = assert(loadfile(dir .. "/intl.lua", nil, env))()(R) end
    return loaded
  end
  R.define(R.global, "Intl", {get = R.FN(function() return R.intl().Intl end, "Intl", 0), configurable = true})
end
if not getmetatable(R.FunctionProto) then setmetatable(R.FunctionProto, R.instmt(R.ObjectProto)) end
R.fn = function(name, n, impl) return R.FN(impl, name, n) end
function R.syntax(msg, line) R.throw("SyntaxError", msg .. (line and " (linha " .. line .. ")" or "")) end

local GO, LEX = R.global, {}
local H = setmetatable({}, {__index = R})

---------------------------------------------------------------- budget
R.budget = 10000
local used, last = 0, 0
local function clock() return R.now and R.now() or os.clock() * 1000 end
local function reset() used, last = 0, clock() end
function H.TK()
  local t = clock()
  if t - last > 2000 then used = 0 else used = used + (t - last) end
  if used > R.budget then
    last = t
    error(setmetatable({m = "script demorou demais (interrompido)"}, FATAL), 0)
  end
  if R.tick then R.tick() end
  last = clock()
  return 0
end
R.pulse = H.TK
local jobs, runTimers = R.jobs, R.runTimers
local function guarded(f)
  return function(...)
    reset()
    local ok, r = pcall(f, ...)
    if ok then return r end
    if R.log then R.log("error", tostring(r.m or r)) end
  end
end
R.jobs = guarded(jobs or function() end)
if runTimers then R.runTimers = guarded(runTimers) end

---------------------------------------------------------------- generators
local YIELD, AWAIT = {}, {}
local gens, agens = setmetatable({}, {__mode = "k"}), setmetatable({}, {__mode = "k"})
local RESULT = R.SHAPE{"value", "done"}
local function result(v, done) return R.LIT(RESULT, {value = v, done = done}) end
local function thrown(v) error(setmetatable({v = v}, EXC), 0) end
local function hidden(o, name, f) R.hidden(o, name, R.FN(f, name, 1)) end
local GenProto = R.newobj(R.IteratorProto or R.ObjectProto)
local AGenProto = R.newobj(R.ObjectProto)
hidden(GenProto, R.symIterator, function(this) return this end)
hidden(AGenProto, R.symAsyncIterator, function(this) return this end)

-- resumes the coroutine; a yield that is not ours (os.pullEvent in the tick) goes up to the host
local function resume(g, ...)
  local r = {co.resume(g.co, ...)}
  while r[1] and co.status(g.co) ~= "dead" and r[2] ~= YIELD and r[2] ~= AWAIT do
    r = {co.resume(g.co, co.yield(unpack(r, 2)))}
  end
  return r
end
local function step(g, mode, val)
  if g.done or (not g.started and mode ~= "next") then
    g.done = true
    if mode == "throw" then thrown(val) end
    if mode == "return" then return result(val, true) end
    return result(nil, true)
  end
  if g.running then R.typeError("Generator is already running") end
  g.running, g.started = true, true
  local r = resume(g, mode, val)
  g.running = false
  if not r[1] then
    g.done = true
    if r[2] == RET then return result(g.ret, true) end
    error(r[2], 0)
  end
  if co.status(g.co) == "dead" then g.done = true return result(r[2], true) end
  return result(r[3], false)
end
local function makeGen(f, map, this, ...)
  local args = {n = select("#", ...), ...}
  local g = {}
  g.co = co.create(function() return f(this, unpack(args, 1, args.n)) end)
  map[g.co] = g
  return g
end
for _, mode in ipairs{"next", "return", "throw"} do
  hidden(GenProto, mode, function(this, v)
    local g = type(this) == "table" and rawget(this, R.HOST)
    if not g then R.typeError("not a generator") end
    return step(g, mode, v)
  end)
end
function H.GFN(f)
  return function(this, ...)
    local o = R.newobj(GenProto)
    rawset(o, R.HOST, makeGen(f, gens, this, ...))
    return o
  end
end
local function received(mode, val)
  if mode == "throw" then thrown(val)
  elseif mode == "return" then
    local g = gens[co.running()] or agens[co.running()]
    g.ret = val
    error(RET, 0)
  end
  return val
end
function H.YD(v) return received(co.yield(YIELD, v)) end
function H.YDS(x)
  if type(x) ~= "table" then
    for _, v in R.ITER(x) do H.YD(v) end
    return
  end
  local it = R.call(R.G(x, R.symIterator), x)
  local sent
  while true do
    local r = R.call(it.next, it, sent)
    if r.done and R.T(r.done) then return r.value end
    sent = H.YD(r.value)
  end
end

-- async
function H.AFN(f) return function(this, ...) return R.async(f, this, ...) end end
function H.AW(v)
  if agens[co.running()] then
    local ok, x = co.yield(AWAIT, v)
    if ok then return x end
    thrown(x)
  end
  return R.await(v)
end
local function then_(v, onF, onR) R.then_(R.resolve(v), R.FN(function(_, x) onF(x) end), R.FN(function(_, x) onR(x) end)) end
local function pump(g)
  if g.busy then return end
  local req = g.queue[1]
  if not req then return end
  g.busy = true
  local function finish(ok, v)
    table.remove(g.queue, 1)
    g.busy = false
    if ok then req.res(v) else req.rej(v) end
    pump(g)
  end
  local function go(mode, val)
    if g.done or (not g.started and mode ~= "next") then
      g.done = true
      return finish(mode ~= "throw", mode == "throw" and val or result(mode == "return" and val or nil, true))
    end
    g.started = true
    local r = resume(g, mode, val)
    if not r[1] then
      g.done = true
      if r[2] == RET then return finish(true, result(g.ret, true)) end
      if not R.catchable(r[2]) then error(r[2], 0) end
      return finish(false, R.CATCH(r[2]))
    end
    if co.status(g.co) == "dead" then g.done = true return finish(true, result(r[2], true)) end
    if r[2] == AWAIT then
      return then_(r[3], function(x) go(true, x) end, function(e) go(false, e) end)
    end
    finish(true, result(r[3], false))
  end
  go(req.mode, req.val)
end
for _, mode in ipairs{"next", "return", "throw"} do
  hidden(AGenProto, mode, function(this, v)
    local g = rawget(this, R.HOST)
    local p, res, rej = R.deferred()
    g.queue[#g.queue + 1] = {mode = mode, val = v, res = res, rej = rej}
    pump(g)
    return p
  end)
end
function H.AGF(f)
  return function(this, ...)
    local o = R.newobj(AGenProto)
    local g = makeGen(f, agens, this, ...)
    g.queue = {}
    rawset(o, R.HOST, g)
    return o
  end
end
function H.AITER(x)
  local f = R.P(x, R.symAsyncIterator)
  local i = 0
  if f then
    local it = R.call(f, x)
    return function()
      local r = H.AW(R.call(it.next, it))
      if r.done and R.T(r.done) then return nil end
      i = i + 1
      return i, r.value
    end
  end
  local nx = R.ITER(x)
  return function()
    local k, v = nx()
    if k == nil then return nil end
    return k, H.AW(v)
  end
end

---------------------------------------------------------------- compilation
-- unit = Lua already loaded, with nothing from this page: reused by another page that gets the same R.cache
-- ({n = 0, size = 0}, from the host). bind links the unit to this runtime
R.cache = {n = 0, size = 0}
local CACHE_MAX = 2000000
-- source larger than stripFrom: function bodies over stripBody tokens are not kept in memory
R.stripFrom, R.stripBody = 60000, 40
local function bind(unit)
  local id = unit.id
  R.sources[id], R.chunkNames[id], R.jssrc[id] = unit.src, unit.name, unit.js
  local f = unit.f
  if unit.env and unit.env ~= H then f = load(unit.src, "=" .. id, "t", H) end
  local sites = {}
  for i, tpl in ipairs(unit.sites) do sites[i] = {tpl = tpl} end
  return f(H, sites)
end
-- tries with variables as locals; if a Lua limit is hit, all of them go into tables; if it still fails
-- above 60 upvalues, the helpers stop being locals and come from the chunk's environment
local function build(name, parser, module, emit, js)
  local err
  for _, limit in ipairs{40, 0, -1} do
    local sites = {}
    local src = emit(R.generator{limit = math.max(limit, 0), flat = limit < 0, parser = parser, sites = sites, name = name, module = module})
    local store = R.cache
    store.n = store.n + 1
    local id, env, f = "js" .. store.n, limit < 0 and H or nil, nil
    f, err = load(src, "=" .. id, "t", env or {})
    if f then return {f = f, id = id, env = env, src = src, name = name, js = js, sites = sites} end
  end
  R.syntax("code too big for Lua: " .. tostring(err))
end
local function compile(src, name, module)
  if src:sub(1, 3) == "\239\187\191" then src = src:sub(4) end
  if src:sub(1, 2) == "#!" then src = "//" .. src end
  -- two keys: joining everything into one would copy the whole source
  local key = (module and "m " or "s ") .. name
  local hit = R.cache[key] and R.cache[key][src]
  if not hit then
    hit = {}
    -- missing functions are compiled later, maybe by another page: the tick belongs to whoever asks
    local function tick() return R.cache.tick() end
    R.cache.tick = H.TK
    local parser = R.parser(R.lex(src, tick, #src > R.stripFrom), tick)
    parser.js = src
    local ast = parser.program(module)
    hit.strict = ast.strict or false
    hit.unit = build(name, parser, module, function(g) return g.program(ast) end, src)
    if R.cache.size + #src > CACHE_MAX then
      for k in pairs(R.cache) do if k ~= "n" and k ~= "tick" then R.cache[k] = nil end end
      R.cache.size = 0
    end
    R.cache[key] = R.cache[key] or {}
    R.cache[key][src], R.cache.size = hit, R.cache.size + #src
  end
  R.strictName[name] = hit.strict
  return bind(hit.unit)
end
R.compile = compile
function H.LZ(site, name, len, ...)
  local boxes = {...}
  local f
  f = R.FN(function(this, ...)
    local fac = site.factory
    if not fac then
      local tpl = site.tpl
      if not tpl.unit then
        R.cache.tick = H.TK
        tpl.unit = build(tpl.name, tpl.parser, nil, function(g) return g.lazy(tpl) end, tpl.parser.js)
      end
      fac = bind(tpl.unit)
      site.factory = fac
    end
    local impl = fac(unpack(boxes))
    rawset(f, true, impl)
    return impl(this, ...)
  end, name, len)
  return f
end

---------------------------------------------------------------- helpers of the generated code
H.GO, H.LEX, H.TY, H.SEL, H.PC, H.ERR = GO, LEX, type, select, pcall, error
-- Math.floor(number) and friends: a shortcut only while the Math object and function are the originals
do
  local floor, abs, sqrt = math.floor, math.abs, math.sqrt
  for name, fast in pairs{
    floor = function(x) if x == 0 or x - x ~= 0 then return x end return floor(x) end,
    ceil = function(x) if x == 0 or x - x ~= 0 then return x end local r = -floor(-x) if r == 0 then return R.NZ end return r end,
    abs = abs,
    sqrt = function(x) if x < 0 then return R.NAN end return sqrt(x) end,
  } do
    local own = GO.Math[name]
    H["m_" .. name] = function(x)
      local M = GO.Math
      if type(M) == "table" and rawget(M, name) == own then return fast(x) end
      return R.call(R.G(M, name), M, x)
    end
  end
end
H.SETLEN, H.SETPROTO = R.setlen, R.setproto
function H.GETPROTO(o)
  if type(o) == "table" and o ~= NULL then return R.protoOf(o) or NULL end
  local p = { string = R.StringProto, number = R.NumberProto, boolean = R.BooleanProto }
  return p[type(o)] or R.P(o, "__proto__")
end
function H.isfatal(e) return type(e) == "table" and getmetatable(e) == FATAL end
function H.SETCT(f, ctor) rawset(f, R.CT, ctor) end
function H.DECL(name) if not R.getown(GO, name) then GO[name] = nil end end
function H.GL(name)
  local v = GO[name]
  if v == nil then return LEX[name] end
  return v
end
function H.GG(name)
  local v = H.GL(name)
  if v ~= nil or R.HAS(GO, name) then return v end
  R.throw("ReferenceError", name .. " is not defined")
end
function H.MKT(cache, i, cooked, raw)
  local t = cache[i]
  if not t then
    t = R.newarr(cooked)
    R.hidden(t, "raw", R.newarr(raw))
    cache[i] = t
  end
  return t
end
function H.RX(source, flags)
  if not R.regex then R.throw("SyntaxError", "RegExp indisponivel") end
  return R.regex(source, flags)
end
local modules = {}
-- <script type="importmap">: bare name ("react") -> address; read at the first import that needs it
local imports
local function mapped(spec)
  if spec:find("^[%.]?%.?/") or spec:find("^%a[%w+.-]*:") then return spec end
  if not imports then
    imports = {}
    pcall(function()
      local doc = GO.document
      local node = R.call(R.G(doc, "querySelector"), doc, 'script[type="importmap"]')
      local json = GO.JSON
      imports = R.call(json.parse, json, R.G(node, "textContent")).imports
    end)
  end
  local url = rawget(imports, spec)
  if url then return url end
  for key, base in pairs(imports) do
    if type(key) == "string" and key:sub(-1) == "/" and spec:sub(1, #key) == key then return base .. spec:sub(#key + 1) end
  end
  return spec
end
function H.IMPORT(spec, from)
  if not R.loadModule then R.typeError("modulos indisponiveis") end
  local src, name = R.loadModule(mapped(spec), from)
  if not src then R.typeError("Cannot find module '" .. spec .. "'") end
  name = name or spec
  local ns = modules[name]
  if not ns then
    ns = R.newobj(nil)
    modules[name] = ns
    if name:find("%.json%f[%z?#]") then
      ns.default = R.call(GO.JSON.parse, GO.JSON, src)
      return ns
    end
    local f = compile(src, name, true)
    if type(f) == "function" then f(nil, ns) else R.call(R.FN(f), nil, ns) end
  end
  return ns
end
function H.IMPD(spec, from)
  local ok, ns = pcall(H.IMPORT, R.TOS(spec), from)
  if ok then return R.resolve(ns) end
  return R.reject(R.CATCH(ns))
end
function H.META(name) local o = R.OBJ() o.url = name return o end
function H.REEXP(to, ns, from, as)
  local list = from and {from} or R.ownKeys(ns)
  for _, k in ipairs(list) do
    if from or k ~= "default" then
      R.define(to, as or k, {get = R.FN(function() return ns[k] end), enumerable = true, configurable = true})
    end
  end
end

R.import = H.IMPORT

---------------------------------------------------------------- entry
local function errtext(e)
  if type(e) == "table" and getmetatable(e) == FATAL then return e.m end
  local c, n
  if type(e) == "table" and getmetatable(e) == EXC then
    c, n = e.c, e.n
  elseif type(e) == "string" then
    c, n = e:match("^(js%d+):(%d+):")
  end
  local ok, text = pcall(function()
    local v = R.CATCH(e)
    if type(v) == "table" and v ~= NULL and v.message ~= nil then return R.TOS(v.name) .. ": " .. R.TOS(v.message) end
    return "Uncaught " .. (type(v) == "string" and v or R.inspect(v))
  end)
  if not ok then text = tostring(e) end
  if c then text = text .. " (" .. R.at(c, tonumber(n), text) .. ")" end
  return text
end
R.errtext = errtext
function R.run(source, name, module)
  name = name or "script"
  reset()
  local ok, r = pcall(function()
    local main = compile(source, name, module)
    if module then
      -- script type=module: import and export work, as in an imported file
      local ns = R.newobj(nil)
      if type(main) == "function" then return main(nil, ns) end
      return R.call(main, nil, ns)
    end
    return main()
  end)
  if not ok then
    local text = errtext(r)
    R.jobs()
    return false, text
  end
  R.jobs()
  return true, r
end
return R
