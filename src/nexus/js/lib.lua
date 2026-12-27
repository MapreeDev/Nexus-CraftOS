-- standard JS library built on the core.lua model. Strings are Latin-1 (1 byte per character).
return function(R)
local type, getmetatable, setmetatable, rawget, rawset, pairs, select, tostring, tonumber = type, getmetatable, setmetatable, rawget, rawset, pairs, select, tostring, tonumber
local floor, ceil, abs, huge, fmod, sqrt, mlog, exp, format = math.floor, math.ceil, math.abs, math.huge, math.fmod, math.sqrt, math.log, math.exp, string.format
local MAXSTR = 8 * 1024 * 1024
local sub, byte, char, find, rep = string.sub, string.byte, string.char, string.find, string.rep
local concat, unpack = table.concat, table.unpack or unpack
local NULL, NAN, INF = R.NULL, R.NAN, R.INF
local FN, hidden, newobj, addkey, ownKeys, typeError, throw = R.FN, R.hidden, R.newobj, R.addkey, R.ownKeys, R.typeError, R.throw
local G, S, TOS, TN, T, call, isfn, isobj, numstr = R.G, R.S, R.TOS, R.TN, R.T, R.call, R.isfn, R.isobj, R.numstr
local PRIM, HOLEY, NOEXT = R.PRIM, R.HOLEY, R.NOEXT
R.BOUND, R.BARGS, R.ISCLASS = R.BOUND or {}, R.BARGS or {}, R.ISCLASS or {}
R.chunkNames = R.chunkNames or {}
local BOUND, BARGS, CT = R.BOUND, R.BARGS, R.CT

---------------------------------------------------------------- base prototypes
-- init.lua may already have created ObjectProto and global
local ObjectProto = R.ObjectProto or {}
if not getmetatable(ObjectProto) then setmetatable(ObjectProto, {__newindex = R.newkey, own = ObjectProto}) end
R.ObjectProto = ObjectProto
R.objectMT = R.instmt(ObjectProto)
local FunctionProto = R.FunctionProto
setmetatable(FunctionProto, R.objectMT)

local function def(o, name, len, f)
  local fn = FN(f, type(name) == "string" and name or "[" .. (rawget(name, "description") or "") .. "]", len)
  rawset(fn, R.NT, true)
  hidden(o, name, fn)
  return fn
end

---------------------------------------------------------------- symbols
local SymbolProto = newobj(ObjectProto)
local symMT = {__index = SymbolProto, __newindex = function() end, proto = SymbolProto, sym = true,
  __tostring = function(s) return "Symbol(" .. (rawget(s, "description") or "") .. ")" end}
local function newsym(desc) return setmetatable({description = desc}, symMT) end
local wk = {}
for _, n in ipairs{"iterator", "asyncIterator", "hasInstance", "toPrimitive", "toStringTag", "match", "matchAll", "replace", "search", "split", "species"} do
  wk[n] = newsym("Symbol." .. n)
end
local symIterator, symTag = wk.iterator, wk.toStringTag
R.symSpecies = wk.species
R.symIterator, R.symAsyncIterator, R.symHasInstance, R.symToPrimitive, R.symToStringTag = symIterator, wk.asyncIterator, wk.hasInstance, wk.toPrimitive, symTag

local global = R.global or newobj(ObjectProto)
R.global = global

-- constructor: fn(this, ...) when called; ct(nt, ...) with new
local function class(name, len, proto, fn, ct)
  local f = FN(fn, name, len)
  hidden(f, "prototype", proto)
  hidden(proto, "constructor", f)
  if ct then rawset(f, CT, ct) end
  hidden(global, name, f)
  return f
end

-- throw for generated code (used if core does not export one)
R.THROW = R.THROW or function(v)
  local c, n = R.curline()
  error(setmetatable({v = v, c = c, n = n}, R.EXC), 0)
end

local function checkfn(f)
  local i = type(f) == "table" and rawget(f, true)
  if not i then typeError((R.inspect(f)) .. " is not a function") end
  return i
end
R.inspect = R.inspect or function(v)
  if type(v) == "string" then return '"' .. v .. '"' end
  if type(v) ~= "table" or v == NULL then return TOS(v) end
  if rawget(v, true) then return rawget(v, R.NAME) or "function" end
  if getmetatable(v).sym then return tostring(v) end
  if getmetatable(v).big then return tostring(v) .. "n" end
  return getmetatable(v).arr and "array" or "object"
end

-- beyond Latin-1 becomes "?", as in the lexer
local latin = R.latin
-- Latin-1 <-> UTF-8, only for URIs
local function toUtf8(c) c = byte(c) if c < 128 then return char(c) end return char(192 + floor(c / 64), 128 + c % 64) end
local function fromUtf8(s)
  return (s:gsub("[\192-\255][\128-\191]*", function(u)
    local a, b = byte(u, 1, 2)
    if (a == 194 or a == 195) and b and #u == 2 then return char((a - 192) * 64 + b - 128) end
    return "?"
  end))
end

local function toInt(v, d)
  if v == nil then return d end
  v = TN(v)
  if v ~= v then return 0 end
  if v == INF or v == -INF then return v end
  return v < 0 and -floor(-v) or floor(v)
end
-- relative index (negative counts from the end), clamped to [0, n]
local function rel(v, n, d)
  local i = toInt(v, d)
  if i < 0 then i = n + i if i < 0 then i = 0 end elseif i > n then i = n end
  return i
end

local function newArray(t, n)
  t.length = n
  return setmetatable(t, R.arrayMT)
end

---------------------------------------------------------------- iterators
local IteratorProto = newobj(ObjectProto)
R.IteratorProto = IteratorProto
def(IteratorProto, symIterator, 0, function(this) return this end)
local VD = R.SHAPE{"value", "done"}
local function result(v, done) return R.LIT(VD, {value = v, done = done}) end
local STEP = {}
local function iterProto(tag)
  local p = newobj(IteratorProto)
  def(p, "next", 0, function(this)
    local f = type(this) == "table" and rawget(this, STEP)
    if not f then typeError("next called on incompatible receiver") end
    local ok, v = f()
    if ok then return result(v, false) end
    rawset(this, STEP, function() return false end)
    return result(nil, true)
  end)
  hidden(p, symTag, tag)
  return p
end
local function iterator(p, step)
  local it = newobj(p)
  rawset(it, STEP, step)
  return it
end

---------------------------------------------------------------- Object
local function toObject(v) return R.toObject(v) end
local ObjectCtor = class("Object", 1, ObjectProto, function(_, v)
  if v == nil or v == NULL then return newobj(ObjectProto) end
  return toObject(v)
end)

local function entriesOf(o, mode)
  o = toObject(o)
  local keys = ownKeys(o)
  local r = {}
  for i = 1, #keys do
    local k = keys[i]
    if mode == 1 then r[i - 1] = k
    elseif mode == 2 then r[i - 1] = G(o, k)
    else r[i - 1] = newArray({[0] = k, [1] = G(o, k)}, 2) end
  end
  return newArray(r, #keys)
end
def(ObjectCtor, "keys", 1, function(_, o) return entriesOf(o, 1) end)
def(ObjectCtor, "values", 1, function(_, o) return entriesOf(o, 2) end)
def(ObjectCtor, "entries", 1, function(_, o) return entriesOf(o, 3) end)
def(ObjectCtor, "assign", 2, function(_, to, ...)
  to = toObject(to)
  for i = 1, select("#", ...) do
    local src = select(i, ...)
    if type(src) == "string" then
      for j = 1, #src do S(to, tostring(j - 1), sub(src, j, j)) end
    elseif type(src) == "table" and src ~= NULL then
      local keys = ownKeys(src)
      for j = 1, #keys do S(to, keys[j], G(src, keys[j])) end
      local syms = ownKeys(src, false, true)
      for j = 1, #syms do S(to, syms[j], G(src, syms[j])) end
    end
  end
  return to
end)

local function defineProp(o, k, desc)
  if not isobj(o) then typeError("Object.defineProperty called on non-object") end
  if not isobj(desc) then typeError("Property description must be an object") end
  local d = {}
  for _, f in ipairs{"writable", "enumerable", "configurable"} do
    if R.HAS(desc, f) then d[f] = not not T(desc[f]) end
  end
  if R.HAS(desc, "value") then d.value, d.hasValue = desc.value, true end
  d.get, d.set = desc.get, desc.set
  if d.get then checkfn(d.get) end
  if d.set then checkfn(d.set) end
  if R.define(o, k, d) == false then typeError("Cannot redefine property: " .. tostring(k)) end
  return o
end
def(ObjectCtor, "defineProperty", 3, function(_, o, k, d) return defineProp(o, k, d) end)
local function defineAll(o, props)
  props = toObject(props)
  local keys = ownKeys(props)
  for i = 1, #keys do defineProp(o, keys[i], G(props, keys[i])) end
  local syms = ownKeys(props, false, true)
  for i = 1, #syms do defineProp(o, syms[i], G(props, syms[i])) end
  return o
end
def(ObjectCtor, "defineProperties", 2, function(_, o, p) return defineAll(o, p) end)
def(ObjectCtor, "create", 2, function(_, p, props)
  if p ~= NULL and not isobj(p) then typeError("Object prototype may only be an Object or null") end
  local o = newobj(p)
  if props ~= nil then defineAll(o, props) end
  return o
end)
local function getProto(o)
  o = toObject(o)
  return R.protoOf(o) or NULL
end
def(ObjectCtor, "getPrototypeOf", 1, function(_, o) return getProto(o) end)
def(ObjectCtor, "setPrototypeOf", 2, function(_, o, p)
  if p ~= NULL and not isobj(p) then typeError("Object prototype may only be an Object or null") end
  if isobj(o) then R.setproto(o, p) end
  return o
end)

local function allKeys(o)
  local keys = ownKeys(o, true)
  local syms = ownKeys(o, true, true)
  for i = 1, #syms do keys[#keys + 1] = syms[i] end
  return keys
end
local function integrity(o, frozen)
  if not isobj(o) then return o end
  R.slow(o)
  local keys = allKeys(o)
  for i = 1, #keys do
    local k = keys[i]
    if not (k == "length" and getmetatable(o).arr) then
      local _, _, a = R.getown(o, k)
      local d = {configurable = false}
      if frozen and not (a and (a.get or a.set)) then d.writable = false end
      R.define(o, k, d)
    end
  end
  rawset(o, NOEXT, frozen and "frozen" or "sealed")
  return o
end
local function testIntegrity(o, frozen)
  if not isobj(o) then return true end
  if not rawget(o, NOEXT) then return false end
  local keys = allKeys(o)
  for i = 1, #keys do
    local k = keys[i]
    if not (k == "length" and getmetatable(o).arr) then
      local _, _, a = R.getown(o, k)
      if not a or not a.nc or (frozen and not (a.ro or a.get or a.set)) then return false end
    end
  end
  return true
end
def(ObjectCtor, "freeze", 1, function(_, o) return integrity(o, true) end)
def(ObjectCtor, "seal", 1, function(_, o) return integrity(o, false) end)
def(ObjectCtor, "preventExtensions", 1, function(_, o)
  if isobj(o) then R.slow(o) rawset(o, NOEXT, rawget(o, NOEXT) or true) end
  return o
end)
def(ObjectCtor, "isFrozen", 1, function(_, o) return testIntegrity(o, true) end)
def(ObjectCtor, "isSealed", 1, function(_, o) return testIntegrity(o, false) end)
def(ObjectCtor, "isExtensible", 1, function(_, o) return isobj(o) and not rawget(o, NOEXT) end)
def(ObjectCtor, "fromEntries", 1, function(_, it)
  local o = newobj(ObjectProto)
  for _, e in R.ITER(it) do
    if not isobj(e) then typeError("Iterator value is not an entry object") end
    R.DEFF(o, R.propkey(G(e, 0)), G(e, 1))
  end
  return o
end)
local function groupBy(src, f, put)
  local i = 0
  for _, v in R.ITER(src) do put(call(f, nil, v, i), v) i = i + 1 end
end
def(ObjectCtor, "groupBy", 2, function(_, src, f)
  local o = newobj(nil)
  groupBy(src, f, function(k, v)
    k = R.propkey(k)
    local list = rawget(o, k)
    if not list then list = newArray({}, 0) R.DEFF(o, k, list) end
    R.S(list, list.length, v)
  end)
  return o
end)
def(ObjectCtor, "getOwnPropertyNames", 1, function(_, o)
  local k = ownKeys(toObject(o), true)
  return R.newarr(k, #k)
end)
def(ObjectCtor, "getOwnPropertySymbols", 1, function(_, o)
  local k = ownKeys(toObject(o), true, true)
  return R.newarr(k, #k)
end)
local function ownDescriptor(o, k)
  o = toObject(o)
  if type(k) ~= "table" then k = TOS(k) end
  local ok, v, a, e = R.getown(o, k)
  if not ok then return nil end
  local d = newobj(ObjectProto)
  if a and (a.get or a.set) and not a.ro and a.value == nil then
    S(d, "get", a.get) S(d, "set", a.set)
  else
    S(d, "value", v)
    S(d, "writable", not (a and a.ro) and not (getmetatable(o).fun and (k == "name" or k == "length")))
  end
  S(d, "enumerable", not not e)
  S(d, "configurable", not (a and a.nc) and not (k == "length" and getmetatable(o).arr))
  return d
end
def(ObjectCtor, "getOwnPropertyDescriptor", 2, function(_, o, k) return ownDescriptor(o, k) end)
def(ObjectCtor, "getOwnPropertyDescriptors", 1, function(_, o)
  o = toObject(o)
  local r, keys = newobj(ObjectProto), allKeys(o)
  for i = 1, #keys do S(r, keys[i], ownDescriptor(o, keys[i])) end
  return r
end)
local function sameValue(a, b)
  if a == b then return a ~= 0 or 1 / a == 1 / b end
  return a ~= a and b ~= b
end
def(ObjectCtor, "is", 2, function(_, a, b) return sameValue(a, b) end)
local function hasOwn(o, k)
  -- a raw string key is always an own property
  if type(o) == "table" and type(k) == "string" and rawget(o, k) ~= nil then return true end
  o = toObject(o)
  if type(k) ~= "table" then k = TOS(k) end
  return (R.getown(o, k))
end
def(ObjectCtor, "hasOwn", 2, function(_, o, k) return hasOwn(o, k) end)

def(ObjectProto, "hasOwnProperty", 1, function(this, k) return hasOwn(this, k) end)
def(ObjectProto, "isPrototypeOf", 1, function(this, v)
  if not isobj(v) then return false end
  local p = R.protoOf(v)
  while p do if p == this then return true end p = R.protoOf(p) end
  return false
end)
def(ObjectProto, "propertyIsEnumerable", 1, function(this, k)
  if type(k) ~= "table" then k = TOS(k) end
  local ok, _, _, e = R.getown(toObject(this), k)
  return ok and not not e
end)
local ErrorProto = newobj(ObjectProto)
def(ObjectProto, "toString", 0, function(this)
  local tag
  if this == nil then tag = "Undefined"
  elseif this == NULL then tag = "Null"
  elseif type(this) == "string" then tag = "String"
  elseif type(this) == "number" then tag = "Number"
  elseif type(this) == "boolean" then tag = "Boolean"
  else
    local m = getmetatable(this)
    local custom = this[symTag]
    if type(custom) == "string" then tag = custom
    elseif m.arr then tag = "Array"
    elseif rawget(this, true) then tag = "Function"
    else
      tag = "Object"
      local p = this
      while p do if p == ErrorProto then tag = "Error" break end p = R.protoOf(p) end
    end
  end
  return "[object " .. tag .. "]"
end)
def(ObjectProto, "toLocaleString", 0, function(this) return call(G(this, "toString"), this) end)
def(ObjectProto, "valueOf", 0, function(this) return toObject(this) end)

---------------------------------------------------------------- Function
do -- own scope: the game's Lua allows up to 200 locals
-- new Function(a, b, body): compiles through R.compile from init.lua
local function makeFunction(_, ...)
  if not R.compile then throw("EvalError", "Function constructor is not supported") end
  local n = select("#", ...)
  local params = {}
  for i = 1, n - 1 do params[i] = TOS((select(i, ...))) end
  local body = n > 0 and TOS((select(n, ...))) or ""
  R.compile("globalThis.__newFunction = function anonymous(" .. concat(params, ",") .. "\n) {\n" .. body .. "\n}", "anonymous")()
  local f = rawget(global, "__newFunction")
  R.DEL(global, "__newFunction")
  return f
end
class("Function", 1, FunctionProto, makeFunction, makeFunction)
def(FunctionProto, "call", 1, function(f, this, ...) return checkfn(f)(this, ...) end)
def(FunctionProto, "apply", 2, function(f, this, args)
  local impl = checkfn(f)
  if args == nil or args == NULL then return impl(this) end
  if not isobj(args) then typeError("CreateListFromArrayLike called on non-object") end
  local n = toInt(args.length, 0)
  if n > 7000 then throw("RangeError", "Too many arguments") end
  local t = {}
  for i = 0, n - 1 do t[i + 1] = G(args, i) end
  return impl(this, unpack(t, 1, n))
end)
def(FunctionProto, "bind", 1, function(f, this, ...)
  local impl = checkfn(f)
  local args = {n = select("#", ...), ...}
  local n = args.n
  local bound
  if n == 0 then bound = function(_, ...) return impl(this, ...) end
  else
    bound = function(_, ...)
      local t = {unpack(args, 1, n)}
      local m = select("#", ...)
      for i = 1, m do t[n + i] = (select(i, ...)) end
      return impl(this, unpack(t, 1, n + m))
    end
  end
  local len = (f.length or 0) - n
  local r = FN(bound, "bound " .. (f.name or ""), len > 0 and len or 0)
  rawset(r, BOUND, f)
  rawset(r, BARGS, args)
  return r
end)
def(FunctionProto, "toString", 0, function(f) checkfn(f) return "function " .. (f.name or "") .. "() { [native code] }" end)
local hasInstance = FN(function(f, v)
  if not isfn(f) or not isobj(v) then return false end
  local p, q = f.prototype, R.protoOf(v)
  while q do if q == p then return true end q = R.protoOf(q) end
  return false
end, "[Symbol.hasInstance]", 1)
hidden(FunctionProto, wk.hasInstance, hasInstance)
R.defaultHasInstance = hasInstance

end
---------------------------------------------------------------- Symbol
do -- own scope: the game's Lua allows up to 200 locals
local SymbolCtor = class("Symbol", 0, SymbolProto, function(_, d)
  if d ~= nil then d = TOS(d) end
  return newsym(d)
end, function() typeError("Symbol is not a constructor") end)
for n, s in pairs(wk) do hidden(SymbolCtor, n, s) end
local registry = {}
def(SymbolCtor, "for", 1, function(_, k)
  k = TOS(k)
  local s = registry[k]
  if not s then s = newsym(k) registry[k] = s end
  return s
end)
def(SymbolCtor, "keyFor", 1, function(_, s)
  for k, v in pairs(registry) do if v == s then return k end end
end)
local function thisSym(this)
  if type(this) == "table" and getmetatable(this) == symMT then return this end
  local p = type(this) == "table" and rawget(this, PRIM)
  return p or this
end
def(SymbolProto, "toString", 0, function(this) return tostring(thisSym(this)) end)
def(SymbolProto, "valueOf", 0, function(this) return thisSym(this) end)

end
---------------------------------------------------------------- Array
do -- own scope: the game's Lua allows up to 200 locals
local ArrayProto = setmetatable({}, {__index = ObjectProto, __newindex = R.newkey, proto = ObjectProto})
getmetatable(ArrayProto).own = ArrayProto
R.ArrayProto = ArrayProto
R.arrayMT = R.arrmt(ArrayProto)

-- generic this: returns the object, its length, and whether it is an array
-- a native loop does not yield time: above this limit the computer would freeze for 7 s
local function bounded(n) if n > 2000000 then throw("RangeError", "Invalid array length") end return n end
local function arr(this)
  if type(this) ~= "table" or this == NULL then this = toObject(this) end
  local m = getmetatable(this)
  if m.arr and not m.proxy then return this, bounded(rawget(this, "length")), true end
  local n = toInt(G(this, "length"), 0)
  if n < 0 then n = 0 end
  return this, bounded(n), false
end

-- an array proxy has m.arr: R.setlen does not work for it
local function setLength(o, n) if getmetatable(o).proxy then o.length = n else S(o, "length", n) end end
local function get(o, i, a) if a then return o[i] end return G(o, i) end
local function put(o, i, v, a) if a then o[i] = v else S(o, numstr(i), v) end end
local function has(o, i, a)
  if a then
    if rawget(o, i) ~= nil or not rawget(o, HOLEY) then return true end
    return (R.getown(o, i))
  end
  return R.HAS(o, i)
end
local function del(o, i, a)
  if a then rawset(o, HOLEY, true) rawset(o, i, nil) else R.DEL(o, i) end
end

local function ArrayNew(nt, ...)
  local n = select("#", ...)
  local r
  local v = ...
  if n == 1 and type(v) == "number" then
    if v < 0 or v % 1 ~= 0 or v >= 4294967296 then throw("RangeError", "Invalid array length") end
    r = {length = v}
    if v > 0 then r[HOLEY] = true end
  else
    r = {length = n}
    for i = 1, n do r[i - 1] = (select(i, ...)) end
  end
  local p = nt and nt.prototype
  return setmetatable(r, p and p ~= ArrayProto and R.arrmt(p) or R.arrayMT)
end
local ArrayCtor = class("Array", 1, ArrayProto, function(_, ...) return ArrayNew(nil, ...) end, ArrayNew)
def(ArrayCtor, "isArray", 1, function(_, v) return type(v) == "table" and v ~= NULL and not not getmetatable(v).arr end)
def(ArrayCtor, "of", 0, function(_, ...) return R.newarr({...}, select("#", ...)) end)
def(ArrayCtor, "from", 1, function(_, src, fn, this)
  if src == nil or src == NULL then typeError("Array.from requires an array-like object") end
  local f = fn ~= nil and checkfn(fn)
  local r, n = {}, 0
  if type(src) == "string" or src[symIterator] ~= nil then
    for _, v in R.ITER(src) do
      if f then v = f(this, v, n) end
      r[n] = v
      n = n + 1
      if n > 1000000 then throw("RangeError", "Invalid array length") end
    end
  elseif type(src) == "table" then
    n = toInt(src.length, 0)
    if n < 0 then n = 0 end
    if n > 1000000 then throw("RangeError", "Invalid array length") end
    for i = 0, n - 1 do
      local v = G(src, i)
      if f then v = f(this, v, i) end
      r[i] = v
    end
  end
  return newArray(r, n)
end)

def(ArrayProto, "push", 1, function(this, ...)
  -- one value on a plain array is the hot case (stacks, lists being built): no calls
  local m = type(this) == "table" and getmetatable(this)
  if m and m.arr and not m.proxy and not m.slow and select("#", ...) == 1 then
    local n = rawget(this, "length")
    if n < 2000000 then
      rawset(this, n, (...))
      rawset(this, "length", n + 1)
      return n + 1
    end
  end
  local o, n, a = arr(this)
  local c = select("#", ...)
  if a and not getmetatable(o).slow then
    if c == 1 then rawset(o, n, (...))
    else for i = 1, c do rawset(o, n + i - 1, (select(i, ...))) end end
    rawset(o, "length", n + c)
  else
    if a and rawget(o, NOEXT) then typeError("Cannot add property, object is not extensible") end
    for i = 1, c do put(o, n + i - 1, (select(i, ...)), a) end
    setLength(o, n + c)
  end
  return n + c
end)
local function frozenCheck(o) if rawget(o, NOEXT) and rawget(o, NOEXT) ~= true then typeError("Cannot modify a frozen or sealed array") end end
def(ArrayProto, "pop", 0, function(this)
  local m = type(this) == "table" and getmetatable(this)
  if m and m.arr and not m.proxy and not rawget(this, NOEXT) then
    local n = rawget(this, "length")
    if n > 0 and n <= 2000000 then
      local v = this[n - 1]
      rawset(this, n - 1, nil)
      rawset(this, "length", n - 1)
      return v
    end
  end
  local o, n, a = arr(this)
  frozenCheck(o)
  if n == 0 then if not a then setLength(o, 0) end return nil end
  local v = get(o, n - 1, a)
  if a then rawset(o, n - 1, nil) rawset(o, "length", n - 1)
  else R.DEL(o, n - 1) setLength(o, n - 1) end
  return v
end)

-- removes `dc` items at `start` and inserts the data; returns the removed ones
local function splice(o, n, a, start, dc, items, ic)
  frozenCheck(o)
  local removed = {}
  for i = 0, dc - 1 do removed[i] = get(o, start + i, a) end
  local shift = ic - dc
  if shift < 0 then
    for i = start + ic, n + shift - 1 do put(o, i, get(o, i - shift, a), a) end
    for i = n - 1, n + shift, -1 do if a then rawset(o, i, nil) else R.DEL(o, i) end end
  elseif shift > 0 then
    for i = n - 1, start + dc, -1 do put(o, i + shift, get(o, i, a), a) end
  end
  for i = 1, ic do put(o, start + i - 1, items[i], a) end
  if a then rawset(o, "length", n + shift) else setLength(o, n + shift) end
  return newArray(removed, dc)
end
def(ArrayProto, "shift", 0, function(this)
  local o, n, a = arr(this)
  if n == 0 then if not a then setLength(o, 0) end return nil end
  return splice(o, n, a, 0, 1, nil, 0)[0]
end)
def(ArrayProto, "unshift", 1, function(this, ...)
  local o, n, a = arr(this)
  local c = select("#", ...)
  splice(o, n, a, 0, 0, {...}, c)
  return n + c
end)
def(ArrayProto, "splice", 2, function(this, ...)
  local o, n, a = arr(this)
  local c = select("#", ...)
  local start, dc = ...
  start = rel(start, n, 0)
  if c == 0 then dc = 0
  elseif c == 1 then dc = n - start
  else
    dc = toInt(dc, 0)
    if dc < 0 then dc = 0 elseif dc > n - start then dc = n - start end
  end
  local items = {}
  for i = 3, c do items[i - 2] = (select(i, ...)) end
  return splice(o, n, a, start, dc, items, c > 2 and c - 2 or 0)
end)
def(ArrayProto, "slice", 2, function(this, s, e)
  local o, n, a = arr(this)
  s, e = rel(s, n, 0), rel(e, n, n)
  local r = {}
  local c = e > s and e - s or 0
  for i = 0, c - 1 do r[i] = get(o, s + i, a) end
  if rawget(o, HOLEY) then r[HOLEY] = true end
  return newArray(r, c)
end)
def(ArrayProto, "concat", 1, function(this, ...)
  local r, n = {}, 0
  local function add(v)
    if type(v) == "table" and v ~= NULL and getmetatable(v).arr then
      if rawget(v, HOLEY) then r[HOLEY] = true end
      for i = 0, bounded(rawget(v, "length")) - 1 do r[n + i] = v[i] end
      n = n + rawget(v, "length")
    else r[n] = v n = n + 1 end
  end
  add(toObject(this))
  for i = 1, select("#", ...) do add((select(i, ...))) end
  return newArray(r, n)
end)

local joining = {}
local function join(o, n, a, sep)
  if joining[o] then return "" end
  if (n - 1) * math.max(1, #sep) > MAXSTR then throw("RangeError", "Invalid string length") end
  joining[o] = true
  local t = {}
  local ok, err = pcall(function()
    for i = 0, n - 1 do
      local v = get(o, i, a)
      if type(v) == "string" then t[i + 1] = v
      elseif v == nil or v == NULL then t[i + 1] = ""
      else t[i + 1] = TOS(v) end
    end
  end)
  joining[o] = nil
  if not ok then error(err, 0) end
  return concat(t, sep, 1, n)
end
def(ArrayProto, "join", 1, function(this, sep)
  local o, n, a = arr(this)
  return join(o, n, a, sep == nil and "," or TOS(sep))
end)
def(ArrayProto, "toString", 0, function(this)
  local o = toObject(this)
  local j = o.join
  if isfn(j) then return j[true](o) end
  return call(ObjectProto.toString, o)
end)
def(ArrayProto, "toLocaleString", 0, function(this, l, o)
  local o, n, a = arr(this)
  local t = {}
  for i = 0, n - 1 do
    local v = get(o, i, a)
    t[i + 1] = (v == nil or v == NULL) and "" or TOS(call(G(v, "toLocaleString"), v, l, o))
  end
  return concat(t, ",")
end)
def(ArrayProto, "reverse", 0, function(this)
  local o, n, a = arr(this)
  frozenCheck(o)
  for i = 0, floor(n / 2) - 1 do
    local j = n - 1 - i
    local hi, hj = has(o, i, a), has(o, j, a)
    local x, y = get(o, i, a), get(o, j, a)
    if hj then put(o, i, y, a) else del(o, i, a) end
    if hi then put(o, j, x, a) else del(o, j, a) end
  end
  return o
end)

-- forEach and friends: skip holes
local function iterating(name, body)
  def(ArrayProto, name, 1, function(this, fn, that)
    local o, n, a = arr(this)
    return body(o, n, a, checkfn(fn), that, a and not getmetatable(o).slow)
  end)
end
-- plain array: read the element from the table directly, without has() and get()
iterating("forEach", function(o, n, a, f, t, fast)
  for i = 0, n - 1 do
    local v
    if fast then v = rawget(o, i) end
    if v ~= nil then f(t, v, i, o) elseif has(o, i, a) then f(t, get(o, i, a), i, o) end
  end
end)
iterating("map", function(o, n, a, f, t, fast)
  local r = {}
  for i = 0, n - 1 do
    local v
    if fast then v = rawget(o, i) end
    if v ~= nil then r[i] = f(t, v, i, o) elseif has(o, i, a) then r[i] = f(t, get(o, i, a), i, o) else r[HOLEY] = true end
  end
  return newArray(r, n)
end)
iterating("filter", function(o, n, a, f, t, fast)
  local r, c = {}, 0
  for i = 0, n - 1 do
    local v
    if fast then v = rawget(o, i) end
    if v ~= nil or has(o, i, a) then
      if v == nil then v = get(o, i, a) end
      local keep = f(t, v, i, o)
      if keep == true or keep ~= false and T(keep) then r[c] = v c = c + 1 end
    end
  end
  return newArray(r, c)
end)
iterating("some", function(o, n, a, f, t)
  for i = 0, n - 1 do if has(o, i, a) and T(f(t, get(o, i, a), i, o)) then return true end end
  return false
end)
iterating("every", function(o, n, a, f, t)
  for i = 0, n - 1 do if has(o, i, a) and not T(f(t, get(o, i, a), i, o)) then return false end end
  return true
end)
local function finder(name, last, wantIndex)
  iterating(name, function(o, n, a, f, t)
    for i = last and n - 1 or 0, last and 0 or n - 1, last and -1 or 1 do
      local v = get(o, i, a)
      if T(f(t, v, i, o)) then if wantIndex then return i end return v end
    end
    if wantIndex then return -1 end
  end)
end
finder("find", false, false) finder("findIndex", false, true)
finder("findLast", true, false) finder("findLastIndex", true, true)
local function reducer(name, right)
  def(ArrayProto, name, 1, function(this, fn, ...)
    local o, n, a = arr(this)
    local f = checkfn(fn)
    local i, last, step = 0, n - 1, 1
    if right then i, last, step = n - 1, 0, -1 end
    local acc
    if select("#", ...) > 0 then acc = ...
    else
      while i >= 0 and i < n and not has(o, i, a) do i = i + step end
      if i < 0 or i >= n then typeError("Reduce of empty array with no initial value") end
      acc = get(o, i, a)
      i = i + step
    end
    local fast = a and not getmetatable(o).slow
    for j = i, last, step do
      local v
      if fast then v = rawget(o, j) end
      if v ~= nil then acc = f(nil, acc, v, j, o) elseif has(o, j, a) then acc = f(nil, acc, get(o, j, a), j, o) end
    end
    return acc
  end)
end
reducer("reduce", false) reducer("reduceRight", true)

local function sameZero(a, b) return a == b or (a ~= a and b ~= b) end
def(ArrayProto, "indexOf", 1, function(this, v, from)
  local o, n, a = arr(this)
  for i = rel(from, n, 0), n - 1 do
    if get(o, i, a) == v and (v ~= nil or has(o, i, a)) then return i end
  end
  return -1
end)
def(ArrayProto, "lastIndexOf", 1, function(this, v, from)
  local o, n, a = arr(this)
  local s = toInt(from, n - 1)
  if s < 0 then s = n + s elseif s > n - 1 then s = n - 1 end
  for i = s, 0, -1 do
    if get(o, i, a) == v and (v ~= nil or has(o, i, a)) then return i end
  end
  return -1
end)
def(ArrayProto, "includes", 1, function(this, v, from)
  local o, n, a = arr(this)
  for i = rel(from, n, 0), n - 1 do if sameZero(get(o, i, a), v) then return true end end
  return false
end)
def(ArrayProto, "at", 1, function(this, i)
  local o, n, a = arr(this)
  i = toInt(i, 0)
  if i < 0 then i = n + i end
  if i >= 0 and i < n then return get(o, i, a) end
end)
def(ArrayProto, "fill", 1, function(this, v, s, e)
  local o, n, a = arr(this)
  frozenCheck(o)
  for i = rel(s, n, 0), rel(e, n, n) - 1 do put(o, i, v, a) end
  return o
end)
def(ArrayProto, "copyWithin", 2, function(this, t, s, e)
  local o, n, a = arr(this)
  t, s, e = rel(t, n, 0), rel(s, n, 0), rel(e, n, n)
  local c = e - s
  if c > n - t then c = n - t end
  local tmp = {}
  for i = 0, c - 1 do tmp[i] = get(o, s + i, a) end
  for i = 0, c - 1 do put(o, t + i, tmp[i], a) end
  return o
end)
local function flatten(r, c, o, n, a, depth, f, t)
  for i = 0, n - 1 do
    if has(o, i, a) then
      local v = get(o, i, a)
      if f then v = f(t, v, i, o) end
      if depth > 0 and type(v) == "table" and v ~= NULL and getmetatable(v).arr then
        c = flatten(r, c, v, rawget(v, "length"), true, depth - 1)
      else r[c] = v c = c + 1 end
    end
  end
  return c
end
def(ArrayProto, "flat", 0, function(this, depth)
  local o, n, a = arr(this)
  local r = {}
  return newArray(r, flatten(r, 0, o, n, a, toInt(depth, 1)))
end)
iterating("flatMap", function(o, n, a, f, t)
  local r = {}
  return newArray(r, flatten(r, 0, o, n, a, 1, f, t))
end)

-- stable merge sort; less(b, a) decides whether b goes first
local function msort(t, n, before)
  local src, dst = t, {}
  for lo = 1, n, 8 do
    if lo % 2048 == 1 then R.pulse() end
    local hi = lo + 7 < n and lo + 7 or n
    for i = lo + 1, hi do
      local v, j = t[i], i - 1
      while j >= lo and before(v, t[j]) do t[j + 1] = t[j] j = j - 1 end
      t[j + 1] = v
    end
  end
  local w = 8
  while w < n do
    for lo = 1, n, 2 * w do
      if (lo - 1) % 2048 == 0 then R.pulse() end
      local mid, hi = lo + w, lo + 2 * w - 1
      if hi > n then hi = n end
      local i, j = lo, mid
      for k = lo, hi do
        if i < mid and (j > hi or not before(src[j], src[i])) then dst[k] = src[i] i = i + 1
        else dst[k] = src[j] j = j + 1 end
      end
    end
    src, dst = dst, src
    w = w * 2
  end
  return src
end
local function sortInto(o, n, a, cmp)
  local f = cmp ~= nil and checkfn(cmp)
  local list, c, undef = {}, 0, 0
  for i = 0, n - 1 do
    if has(o, i, a) then
      local v = get(o, i, a)
      if v == nil then undef = undef + 1 else c = c + 1 list[c] = v end
    end
  end
  if f then
    list = msort(list, c, function(x, y)
      local r = f(nil, x, y)
      if type(r) ~= "number" then r = TN(r) end
      return r < 0
    end)
  else
    local keys, idx = {}, {}
    for i = 1, c do keys[i] = TOS(list[i]) idx[i] = i end
    idx = msort(idx, c, function(x, y) return keys[x] < keys[y] end)
    local sorted = {}
    for i = 1, c do sorted[i] = list[idx[i]] end
    list = sorted
  end
  return list, c, undef
end
def(ArrayProto, "sort", 1, function(this, cmp)
  local o, n, a = arr(this)
  frozenCheck(o)
  local list, c, undef = sortInto(o, n, a, cmp)
  for i = 0, c - 1 do put(o, i, list[i + 1], a) end
  for i = c, c + undef - 1 do put(o, i, nil, a) end
  for i = c + undef, n - 1 do del(o, i, a) end
  return o
end)
local function copyArr(this)
  local o, n, a = arr(this)
  local r = {}
  for i = 0, n - 1 do r[i] = get(o, i, a) end
  return newArray(r, n), n
end
def(ArrayProto, "toSorted", 1, function(this, cmp)
  if cmp ~= nil then checkfn(cmp) end
  local r, n = copyArr(this)
  local list = sortInto(r, n, true, cmp)
  for i = 0, n - 1 do rawset(r, i, list[i + 1]) end
  return r
end)
def(ArrayProto, "toReversed", 0, function(this)
  local r, n = copyArr(this)
  for i = 0, floor(n / 2) - 1 do
    local x, y = rawget(r, i), rawget(r, n - 1 - i)
    rawset(r, i, y) rawset(r, n - 1 - i, x)
  end
  return r
end)
def(ArrayProto, "toSpliced", 2, function(this, ...)
  local r = copyArr(this)
  call(ArrayProto.splice, r, ...)
  return r
end)
def(ArrayProto, "with", 2, function(this, i, v)
  local r, n = copyArr(this)
  i = toInt(i, 0)
  if i < 0 then i = n + i end
  if i < 0 or i >= n then throw("RangeError", "Invalid index") end
  rawset(r, i, v)
  return r
end)

local ArrayIterProto = iterProto("Array Iterator")
local function arrayIter(this, kind)
  local o = toObject(this)
  local m = getmetatable(o)
  local a = m.arr and not m.proxy
  local i = 0
  return iterator(ArrayIterProto, function()
    local n = a and rawget(o, "length") or toInt(o.length, 0)
    if i >= n then i = INF return false end
    local k = i
    i = i + 1
    if kind == 1 then return true, k end
    if kind == 2 then return true, get(o, k, a) end
    return true, newArray({[0] = k, [1] = get(o, k, a)}, 2)
  end)
end
def(ArrayProto, "keys", 0, function(this) return arrayIter(this, 1) end)
R.arrayValues = def(ArrayProto, "values", 0, function(this) return arrayIter(this, 2) end)
def(ArrayProto, "entries", 0, function(this) return arrayIter(this, 3) end)
hidden(ArrayProto, symIterator, R.arrayValues)

end
---------------------------------------------------------------- String
local StringProto = newobj(ObjectProto)
R.StringProto = StringProto
local function str(this)
  if type(this) == "string" then return this end
  if this == nil or this == NULL then typeError("String.prototype method called on null or undefined") end
  return TOS(this)
end
local StringCtor = class("String", 1, StringProto, function(_, ...)
  if select("#", ...) == 0 then return "" end
  local v = ...
  if type(v) == "table" and getmetatable(v) == symMT then return tostring(v) end
  return TOS(v)
end, function(nt, v)
  v = v == nil and "" or TOS(v)
  local o = R.CREATE(nt)
  rawset(o, PRIM, v)
  for i = 1, #v do o[tostring(i - 1)] = sub(v, i, i) end
  hidden(o, "length", #v)
  return o
end)
def(StringCtor, "fromCharCode", 1, function(_, ...)
  local t = {}
  for i = 1, select("#", ...) do
    local c = toInt((select(i, ...)), 0) % 65536
    t[i] = latin(c)
  end
  return concat(t)
end)
def(StringCtor, "fromCodePoint", 1, function(_, ...)
  local t = {}
  for i = 1, select("#", ...) do
    local c = TN((select(i, ...)))
    if c < 0 or c > 1114111 or c % 1 ~= 0 then throw("RangeError", "Invalid code point " .. TOS(c)) end
    t[i] = latin(c)
  end
  return concat(t)
end)
def(StringCtor, "raw", 1, function(_, strings, ...)
  local raw = toObject(G(strings, "raw"))
  local n = toInt(raw.length, 0)
  local t = {}
  for i = 0, n - 1 do
    t[#t + 1] = TOS(G(raw, i))
    if i < n - 1 and i < select("#", ...) then t[#t + 1] = TOS((select(i + 1, ...))) end
  end
  return concat(t)
end)

local function smethod(name, len, f)
  def(StringProto, name, len, function(this, ...) return f(str(this), ...) end)
end
local function thisPrim(this, t, name)
  if type(this) == t then return this end
  local p = type(this) == "table" and rawget(this, PRIM)
  if type(p) == t then return p end
  typeError(name .. " requires that 'this' be a " .. name)
end
def(StringProto, "toString", 0, function(this) return thisPrim(this, "string", "String") end)
def(StringProto, "valueOf", 0, function(this) return thisPrim(this, "string", "String") end)
smethod("charAt", 1, function(s, i) i = toInt(i, 0) return i >= 0 and sub(s, i + 1, i + 1) or "" end)
-- hot in text loops: skips the smethod wrapper
def(StringProto, "charCodeAt", 1, function(s, i)
  if type(s) ~= "string" then s = str(s) end
  if type(i) ~= "number" or i % 1 ~= 0 then i = toInt(i, 0) end
  if i >= 0 and i < #s then return byte(s, i + 1) end
  return NAN
end)
smethod("codePointAt", 1, function(s, i)
  i = toInt(i, 0)
  if i >= 0 and i < #s then return byte(s, i + 1) end
end)
smethod("at", 1, function(s, i)
  i = toInt(i, 0)
  if i < 0 then i = #s + i end
  if i >= 0 and i < #s then return sub(s, i + 1, i + 1) end
end)
local function indexOf(s, x, from) return (find(s, x, from + 1, true) or 0) - 1 end
smethod("indexOf", 1, function(s, x, from)
  x = TOS(x)
  from = toInt(from, 0)
  if from < 0 then from = 0 elseif from > #s then from = #s end
  if x == "" then return from end
  return indexOf(s, x, from)
end)
smethod("lastIndexOf", 1, function(s, x, from)
  x = TOS(x)
  local n = from == nil and NAN or TN(from)
  if n ~= n then n = #s end
  local i = floor(n < 0 and 0 or n > #s - #x and #s - #x or n)
  for j = i, 0, -1 do if sub(s, j + 1, j + #x) == x then return j end end
  return -1
end)
smethod("includes", 1, function(s, x, from) return find(s, TOS(x), rel(from, #s, 0) + 1, true) ~= nil end)
smethod("startsWith", 1, function(s, x, from)
  x = TOS(x)
  local i = toInt(from, 0)
  if i < 0 then i = 0 end
  return sub(s, i + 1, i + #x) == x
end)
smethod("endsWith", 1, function(s, x, e)
  x = TOS(x)
  e = toInt(e, #s)
  if e > #s then e = #s end
  return e >= #x and sub(s, e - #x + 1, e) == x
end)
smethod("slice", 2, function(s, a, b)
  local n = #s
  a, b = rel(a, n, 0), rel(b, n, n)
  return sub(s, a + 1, b)
end)
smethod("substring", 2, function(s, a, b)
  local n = #s
  a, b = toInt(a, 0), toInt(b, n)
  a = a < 0 and 0 or a > n and n or a
  b = b < 0 and 0 or b > n and n or b
  if a > b then a, b = b, a end
  return sub(s, a + 1, b)
end)
smethod("substr", 2, function(s, a, len)
  local n = #s
  a = rel(a, n, 0)
  len = toInt(len, n)
  if len <= 0 then return "" end
  return sub(s, a + 1, len >= n and n or a + len)
end)
smethod("concat", 1, function(s, ...)
  for i = 1, select("#", ...) do s = R.CAT(s, TOS((select(i, ...)))) end
  return s
end)
-- upper/lower case: ASCII and Latin-1
local upperL, lowerL = {}, {}
for c = 192, 222 do
  if c ~= 215 then lowerL[char(c)] = char(c + 32) upperL[char(c + 32)] = char(c) end
end
local function upper(s) return (s:upper():gsub("[\224-\254]", upperL)) end
local function lower(s) return (s:lower():gsub("[\192-\222]", lowerL)) end
smethod("toUpperCase", 0, upper) smethod("toLocaleUpperCase", 0, upper)
smethod("toLowerCase", 0, lower) smethod("toLocaleLowerCase", 0, lower)
local WS = {[9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [32] = true, [160] = true}
local function trimStart(s)
  local i = 1
  while WS[byte(s, i)] do i = i + 1 end
  return sub(s, i)
end
local function trimEnd(s)
  local n = #s
  while WS[byte(s, n)] do n = n - 1 end
  return sub(s, 1, n)
end
smethod("trim", 0, function(s) return trimStart(trimEnd(s)) end)
smethod("trimStart", 0, trimStart) smethod("trimLeft", 0, trimStart)
smethod("trimEnd", 0, trimEnd) smethod("trimRight", 0, trimEnd)
local function pad(s, len, fill, start)
  len = toInt(len, 0)
  fill = fill == nil and " " or TOS(fill)
  local n = len - #s
  if n <= 0 or fill == "" then return s end
  if len > MAXSTR then throw("RangeError", "Invalid string length") end
  local p = sub(rep(fill, ceil(n / #fill)), 1, n)
  return start and p .. s or s .. p
end
smethod("padStart", 2, function(s, len, fill) return pad(s, len, fill, true) end)
smethod("padEnd", 2, function(s, len, fill) return pad(s, len, fill, false) end)
smethod("repeat", 1, function(s, n)
  n = toInt(n, 0)
  if n < 0 or n == INF or #s * n > MAXSTR then throw("RangeError", "Invalid count value") end
  if s == "" or n == 0 then return "" end
  return rep(s, n)
end)
smethod("localeCompare", 1, function(a, b, l, o)
  b = TOS(b)
  if a == b then return 0 end
  -- only unaccented lowercase: byte order is the same
  if not l and not o and a:find("^[a-z]*$") and b:find("^[a-z]*$") then return a < b and -1 or 1 end
  return R.intl().compare(a, b, l, o)
end)
smethod("normalize", 0, function(s) return s end)
smethod("isWellFormed", 0, function() return true end)

-- RegExp protocol method (installed by another module)
local function hook(x, sym)
  if type(x) == "table" and x ~= NULL then
    local f = x[sym]
    if f ~= nil then return f end
  end
end
def(StringProto, "split", 2, function(this, sep, limit)
  local h = hook(sep, wk.split)
  if h then return call(h, sep, str(this), limit) end
  local s = str(this)
  limit = limit == nil and 4294967295 or R.toUint(limit)
  local r, n = {}, 0
  if limit == 0 then return newArray(r, 0) end
  if sep == nil then r[0] = s return newArray(r, 1) end
  sep = TOS(sep)
  if sep == "" then
    n = #s < limit and #s or limit
    for i = 1, n do r[i - 1] = sub(s, i, i) end
    return newArray(r, n)
  end
  local pos = 1
  while n < limit do
    local a, b = find(s, sep, pos, true)
    if not a then r[n] = sub(s, pos) n = n + 1 break end
    r[n] = sub(s, pos, a - 1)
    n = n + 1
    pos = b + 1
  end
  return newArray(r, n)
end)
local function expand(rp, s, at, m)
  return (rp:gsub("%$([$&`'])", function(c)
    if c == "$" then return "$" elseif c == "&" then return m
    elseif c == "`" then return sub(s, 1, at - 1) end
    return sub(s, at + #m)
  end))
end
local function replace(s, pat, rp, all)
  pat = TOS(pat)
  local f = isfn(rp) and rp[true]
  if not f then rp = TOS(rp) end
  local t, pos, last = {}, 1, 1
  while pos <= #s + 1 do
    local a, b
    if pat == "" then a, b = pos, pos - 1 else a, b = find(s, pat, pos, true) end
    if not a then break end
    t[#t + 1] = sub(s, last, a - 1)
    t[#t + 1] = f and TOS(f(nil, pat, a - 1, s)) or expand(rp, s, a, pat)
    last = b + 1
    pos = b < a and a + 1 or b + 1
    if not all then break end
  end
  t[#t + 1] = sub(s, last)
  return concat(t)
end
def(StringProto, "replace", 2, function(this, pat, rp)
  local h = hook(pat, wk.replace)
  if h then return call(h, pat, str(this), rp) end
  return replace(str(this), pat, rp, false)
end)
def(StringProto, "replaceAll", 2, function(this, pat, rp)
  local h = hook(pat, wk.replace)
  if h then
    local flags = G(pat, "flags")
    if flags ~= nil and not find(TOS(flags), "g", 1, true) then typeError("replaceAll must be called with a global RegExp") end
    return call(h, pat, str(this), rp)
  end
  return replace(str(this), pat, rp, true)
end)
local function viaRegExp(name, sym, flags)
  def(StringProto, name, 1, function(this, x)
    local s = str(this)
    local h = hook(x, sym)
    if h then
      if name == "matchAll" then
        local fl = G(x, "flags")
        if fl ~= nil and not find(TOS(fl), "g", 1, true) then typeError("matchAll must be called with a global RegExp") end
      end
      return call(h, x, s)
    end
    local RE = global.RegExp
    if not RE then typeError("RegExp is not available") end
    local re = R.NEW(RE, x, flags)
    return call(re[sym], re, s)
  end)
end
viaRegExp("match", wk.match) viaRegExp("matchAll", wk.matchAll, "g") viaRegExp("search", wk.search)

local StringIterProto = iterProto("String Iterator")
def(StringProto, symIterator, 0, function(this)
  local s, i = str(this), 1
  return iterator(StringIterProto, function()
    if i > #s then return false end
    local c = sub(s, i, i)
    i = i + 1
    return true, c
  end)
end)

---------------------------------------------------------------- Number and Boolean
local NumberProto, BooleanProto = newobj(ObjectProto), newobj(ObjectProto)
R.NumberProto, R.BooleanProto = NumberProto, BooleanProto
local function wrapperCt(conv)
  return function(nt, ...)
    local o = R.CREATE(nt)
    rawset(o, PRIM, conv(nil, ...))
    return o
  end
end
local function toNumber(_, ...) if select("#", ...) == 0 then return 0 end return TN((...)) end
local NumberCtor = class("Number", 1, NumberProto, toNumber, wrapperCt(toNumber))
local function toBool(_, v) return not not T(v) end
class("Boolean", 1, BooleanProto, toBool, wrapperCt(toBool))
def(BooleanProto, "toString", 0, function(this) return tostring(thisPrim(this, "boolean", "Boolean")) end)
def(BooleanProto, "valueOf", 0, function(this) return thisPrim(this, "boolean", "Boolean") end)

local function thisNum(this) return thisPrim(this, "number", "Number") end
def(NumberProto, "valueOf", 0, thisNum)
def(NumberProto, "toString", 1, function(this, radix)
  local n = thisNum(this)
  radix = toInt(radix, 10)
  if radix < 2 or radix > 36 then throw("RangeError", "toString() radix must be between 2 and 36") end
  return numstr(n, radix)
end)
local function finite(n) return n == n and n ~= INF and n ~= -INF end
local function digitsArg(d, lo, hi, name)
  d = toInt(d, 0)
  if d < lo or d > hi then throw("RangeError", name .. "() argument must be between " .. lo .. " and " .. hi) end
  return d
end
def(NumberProto, "toFixed", 1, function(this, d)
  local n = thisNum(this)
  d = digitsArg(d, 0, 100, "toFixed")
  if not finite(n) or abs(n) >= 1e21 then return numstr(n) end
  if n == 0 then n = 0 end
  -- C limits the precision to 99
  return format("%." .. (d > 99 and 99 or d) .. "f", n)
end)
local function expo(s)
  local m, sign, e = s:match("^(.-)e([+-])0*(%d+)$")
  return m .. "e" .. sign .. e
end
def(NumberProto, "toExponential", 1, function(this, d)
  local n = thisNum(this)
  if not finite(n) then return numstr(n) end
  if d == nil then
    local s
    for p = 0, 16 do s = format("%." .. p .. "e", n) if tonumber(s) == n then break end end
    return expo(s)
  end
  return expo(format("%." .. digitsArg(d, 0, 99, "toExponential") .. "e", n))
end)
def(NumberProto, "toPrecision", 1, function(this, p)
  local n = thisNum(this)
  if p == nil or not finite(n) then return numstr(n) end
  p = digitsArg(p, 1, 99, "toPrecision")
  if n == 0 then n = 0 end
  local s = format("%." .. (p - 1) .. "e", n)
  local e = tonumber(s:match("e([+-]%d+)$"))
  if e < -6 or e >= p then return expo(s) end
  return format("%." .. (p - 1 - e) .. "f", n)
end)
def(NumberProto, "toLocaleString", 0, function(this, l, o)
  return R.intl().number(thisNum(this), l, o)
end)

local function parseIntJS(_, s, radix)
  s = trimStart(TOS(s))
  local sign = 1
  local c = sub(s, 1, 1)
  if c == "-" or c == "+" then if c == "-" then sign = -1 end s = sub(s, 2) end
  radix = radix == nil and 0 or R.toInt(radix)
  if (radix == 0 or radix == 16) and (sub(s, 1, 2) == "0x" or sub(s, 1, 2) == "0X") then s, radix = sub(s, 3), 16 end
  if radix == 0 then radix = 10 end
  if radix < 2 or radix > 36 then return NAN end
  local n, count = 0, 0
  for i = 1, #s do
    local b = byte(s, i)
    local d = b >= 48 and b <= 57 and b - 48 or b >= 97 and b <= 122 and b - 87 or b >= 65 and b <= 90 and b - 55
    if not d or d >= radix then break end
    n = n * radix + d
    count = i
  end
  if count == 0 then return NAN end
  if radix == 10 and count > 15 then n = tonumber(sub(s, 1, count)) end
  return sign * n
end
local function parseFloatJS(_, s)
  s = trimStart(TOS(s))
  local sign, rest = s:match("^([+-]?)(.*)$")
  if sub(rest, 1, 8) == "Infinity" then return sign == "-" and -INF or INF end
  local m = rest:match("^%d+%.?%d*") or rest:match("^%.%d+")
  if not m then return NAN end
  local e = sub(rest, #m + 1):match("^[eE][+-]?%d+")
  local v = tonumber(m .. (e or ""))
  if sign == "-" then return -v end
  return v
end
local pi = def(global, "parseInt", 2, parseIntJS)
local pf = def(global, "parseFloat", 1, parseFloatJS)
hidden(NumberCtor, "parseInt", pi)
hidden(NumberCtor, "parseFloat", pf)
def(global, "isNaN", 1, function(_, v) v = TN(v) return v ~= v end)
def(global, "isFinite", 1, function(_, v) return finite(TN(v)) end)
local MAXSAFE = 9007199254740991
def(NumberCtor, "isNaN", 1, function(_, v) return v ~= v end)
def(NumberCtor, "isFinite", 1, function(_, v) return type(v) == "number" and finite(v) end)
def(NumberCtor, "isInteger", 1, function(_, v) return type(v) == "number" and finite(v) and floor(v) == v end)
def(NumberCtor, "isSafeInteger", 1, function(_, v) return type(v) == "number" and finite(v) and floor(v) == v and abs(v) <= MAXSAFE end)
for k, v in pairs{MAX_SAFE_INTEGER = MAXSAFE, MIN_SAFE_INTEGER = -MAXSAFE, EPSILON = 2 ^ -52, MAX_VALUE = 1.7976931348623157e308, MIN_VALUE = 5e-324, POSITIVE_INFINITY = INF, NEGATIVE_INFINITY = -INF, NaN = NAN} do
  hidden(NumberCtor, k, v)
end

---------------------------------------------------------------- Math
do -- own scope: the game's Lua allows up to 200 locals
local M = newobj(ObjectProto)
hidden(global, "Math", M)
hidden(M, symTag, "Math")
for k, v in pairs{PI = math.pi, E = exp(1), LN2 = mlog(2), LN10 = mlog(10), LOG2E = 1 / mlog(2), LOG10E = 1 / mlog(10), SQRT2 = sqrt(2), SQRT1_2 = sqrt(0.5)} do hidden(M, k, v) end
local function m1(name, f) def(M, name, 1, function(_, x) if type(x) ~= "number" then x = TN(x) end return f(x) end) end
-- keeps -0 and NaN
local function keep(f) return function(x) if x == 0 or x ~= x then return x end return f(x) end end
local function trunc(x) if x < 0 then return -floor(-x) end return floor(x) end
local function flo(x) if x == 0 or not finite(x) then return x end return floor(x) end
local function cei(x) if x == 0 or not finite(x) then return x end local r = -floor(-x) if r == 0 then return R.NZ end return r end
m1("floor", flo)
m1("ceil", cei)
m1("trunc", function(x) if x < 0 then return cei(x) end return flo(x) end)
m1("round", function(x)
  if x == 0 or not finite(x) then return x end
  if x < 0 and x >= -0.5 then return R.NZ end
  local r = floor(x)
  if x - r >= 0.5 then return r + 1 end
  return r
end)
m1("abs", abs)
m1("sign", keep(function(x) return x > 0 and 1 or -1 end))
m1("sqrt", function(x) if x < 0 then return NAN end return sqrt(x) end)
m1("cbrt", keep(function(x)
  if not finite(x) then return x end
  local r = abs(x) ^ (1 / 3)
  r = r - (r * r * r - abs(x)) / (3 * r * r)
  if x < 0 then return -r end
  return r
end))
local function lg(f) return function(x) if x < 0 then return NAN elseif x == 0 then return -INF end return f(x) end end
m1("log", lg(mlog))
local LN2, LN10 = mlog(2), mlog(10)
m1("log2", lg(function(x)
  local r = mlog(x) / LN2
  local i = floor(r + 0.5)
  if 2 ^ i == x then return i end
  return r
end))
m1("log10", lg(math.log10 or function(x)
  local r = mlog(x) / LN10
  local i = floor(r + 0.5)
  if 10 ^ i == x then return i end
  return r
end))
m1("log1p", keep(function(x)
  if x < -1 then return NAN elseif x == -1 then return -INF end
  local u = 1 + x
  if u == 1 then return x end
  return mlog(u) * x / (u - 1)
end))
m1("exp", exp)
local function expm1(x)
  if abs(x) < 1e-5 then return x + x * x / 2 end
  return exp(x) - 1
end
m1("expm1", keep(expm1))
m1("sin", math.sin) m1("cos", math.cos) m1("tan", math.tan)
m1("asin", keep(math.asin)) m1("acos", math.acos) m1("atan", keep(math.atan))
m1("sinh", keep(function(x) return (exp(x) - exp(-x)) / 2 end))
m1("cosh", function(x) return (exp(x) + exp(-x)) / 2 end)
m1("tanh", keep(function(x) if x > 22 then return 1 elseif x < -22 then return -1 end local a, b = exp(x), exp(-x) return (a - b) / (a + b) end))
m1("asinh", keep(function(x) if x == -INF then return x end local r = mlog(abs(x) + sqrt(x * x + 1)) if x < 0 then return -r end return r end))
m1("acosh", function(x) if x < 1 then return NAN end return mlog(x + sqrt(x * x - 1)) end)
m1("atanh", keep(function(x) if abs(x) > 1 then return NAN end return 0.5 * mlog((1 + x) / (1 - x)) end))
m1("fround", keep(function(x)
  if not finite(x) then return x end
  local a = abs(x)
  local e = floor(mlog(a) / LN2)
  if 2 ^ e > a then e = e - 1 elseif 2 ^ (e + 1) <= a then e = e + 1 end
  if e < -126 then e = -126 end
  local unit = 2 ^ (e - 23)
  local q = a / unit
  local r = floor(q)
  if q - r > 0.5 or (q - r == 0.5 and r % 2 == 1) then r = r + 1 end
  r = r * unit
  if r >= 2 ^ 128 then r = INF end
  if x < 0 then return -r end
  return r
end))
m1("clz32", function(x)
  local n = R.toUint(x)
  if n == 0 then return 32 end
  local c = 0
  while n < 2147483648 do n = n * 2 c = c + 1 end
  return c
end)
local atan2 = math.atan2 or math.atan
def(M, "atan2", 2, function(_, y, x) return atan2(TN(y), TN(x)) end)
def(M, "pow", 2, function(_, x, y) return R.POW(x, y) end)
def(M, "imul", 2, function(_, a, b)
  a, b = R.toUint(a), R.toUint(b)
  local al, bl = a % 65536, b % 65536
  return R.toInt((al * bl + ((floor(a / 65536) * bl + al * floor(b / 65536)) % 65536) * 65536) % 4294967296)
end)
def(M, "random", 0, function() return math.random() end)
local function extreme(name, init, better)
  def(M, name, 2, function(_, ...)
    local r = init
    for i = 1, select("#", ...) do
      local v = select(i, ...)
      if type(v) ~= "number" then v = TN(v) end
      if v ~= v or (r == r and better(v, r)) then r = v end
    end
    return r
  end)
end
extreme("max", -INF, function(v, r) return v > r or (v == 0 and r == 0 and 1 / v > 0) end)
extreme("min", INF, function(v, r) return v < r or (v == 0 and r == 0 and 1 / v < 0) end)
def(M, "hypot", 2, function(_, ...)
  local s = 0
  for i = 1, select("#", ...) do local v = TN((select(i, ...))) s = s + v * v end
  return sqrt(s)
end)

end
---------------------------------------------------------------- JSON
do -- own scope: the game's Lua allows up to 200 locals
local JSON = newobj(ObjectProto)
hidden(global, "JSON", JSON)
hidden(JSON, symTag, "JSON")
local ESC = {['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t"}
for i = 0, 31 do local c = char(i) ESC[c] = ESC[c] or format("\\u%04x", i) end
local function quote(s)
  if find(s, '[%c"\\]') then s = s:gsub('[%c"\\]', ESC) end
  return '"' .. s .. '"'
end
local function stringify(value, replacer, space)
  local rfn = isfn(replacer) and replacer[true]
  local allow
  if not rfn and type(replacer) == "table" and replacer ~= NULL and getmetatable(replacer).arr then
    allow = {}
    local seen = {}
    for i = 0, rawget(replacer, "length") - 1 do
      local k = replacer[i]
      if type(k) == "table" and k ~= NULL then k = rawget(k, PRIM) end
      if type(k) == "number" then k = numstr(k) end
      if type(k) == "string" and not seen[k] then seen[k] = true allow[#allow + 1] = k end
    end
  end
  if type(space) == "table" and space ~= NULL then space = rawget(space, PRIM) end
  local indent = ""
  if type(space) == "number" then indent = rep(" ", space > 10 and 10 or space)
  elseif type(space) == "string" then indent = sub(space, 1, 10) end
  local out, n, stack = {}, 0, {}
  local function w(s) n = n + 1 out[n] = s end
  local function prep(holder, key, v)
    if type(v) == "table" and v ~= NULL and getmetatable(v) ~= symMT then
      local tj = v.toJSON
      if isfn(tj) then v = tj[true](v, tostring(key)) end
    end
    if rfn then v = rfn(holder, tostring(key), v) end
    if type(v) == "table" and v ~= NULL then
      local p = rawget(v, PRIM)
      if p ~= nil then v = p end
    end
    if type(v) == "table" and v ~= NULL and (rawget(v, true) or getmetatable(v) == symMT) then return nil end
    return v
  end
  local function emit(v, pad)
    local t = type(v)
    if t == "string" then w(quote(v))
    elseif t == "number" then w((v - v == 0) and numstr(v) or "null")
    elseif t == "boolean" then w(v and "true" or "false")
    elseif v == NULL then w("null")
    elseif getmetatable(v).big then typeError("Do not know how to serialize a BigInt")
    else
      if stack[v] then typeError("Converting circular structure to JSON") end
      stack[v] = true
      local inner = pad .. indent
      local nl = indent ~= "" and "\n" .. inner or ""
      if getmetatable(v).arr then
        local len = rawget(v, "length")
        if len == 0 then w("[]")
        else
          w("[")
          for i = 0, len - 1 do
            if i > 0 then w(",") end
            w(nl)
            local x = prep(v, i, v[i])
            if x == nil then w("null") else emit(x, inner) end
            if n > 1000000 then throw("RangeError", "Invalid string length") end
          end
          if nl ~= "" then w("\n" .. pad) end
          w("]")
        end
      else
        local keys = allow or ownKeys(v)
        w("{")
        local first = true
        for i = 1, #keys do
          local k = keys[i]
          local x = rawget(v, k)
          if x == nil then x = G(v, k) end
          x = prep(v, k, x)
          if x ~= nil then
            if not first then w(",") end
            first = false
            w(nl)
            w(quote(k))
            w(indent ~= "" and ": " or ":")
            emit(x, inner)
          end
        end
        if not first and nl ~= "" then w("\n" .. pad) end
        w("}")
      end
      stack[v] = nil
    end
  end
  local holder
  if rfn then holder = newobj(ObjectProto) R.DEFF(holder, "", value) end
  value = prep(holder, "", value)
  if value == nil then return nil end
  emit(value, "")
  return concat(out, "", 1, n)
end
def(JSON, "stringify", 3, function(_, v, r, s) return stringify(v, r, s) end)

local UNESC = {['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t"}
local function parse(s)
  local pos, depth = 1, 0
  local function fail()
    if pos > #s then throw("SyntaxError", "Unexpected end of JSON input") end
    throw("SyntaxError", "Unexpected token '" .. sub(s, pos, pos) .. "' in JSON at position " .. (pos - 1))
  end
  local function ws() pos = find(s, "[^ \t\r\n]", pos) or #s + 1 end
  local function hex4(at)
    local h = sub(s, at, at + 3)
    if not find(h, "^%x%x%x%x$") then fail() end
    return tonumber(h, 16)
  end
  local function pstring()
    local i = pos + 1
    local parts
    while true do
      local j = find(s, '["\\%c]', i)
      while j and byte(s, j) == 127 do j = find(s, '["\\%c]', j + 1) end
      if not j then pos = #s + 1 fail() end
      local c = sub(s, j, j)
      if c == '"' then
        pos = j + 1
        if not parts then return sub(s, i, j - 1) end
        parts[#parts + 1] = sub(s, i, j - 1)
        return concat(parts)
      end
      if c ~= "\\" then pos = j fail() end
      parts = parts or {}
      parts[#parts + 1] = sub(s, i, j - 1)
      local e = sub(s, j + 1, j + 1)
      if e == "u" then
        pos = j
        local u = hex4(j + 2)
        i = j + 6
        if u >= 0xD800 and u < 0xDC00 and sub(s, i, i + 1) == "\\u" then
          local lo = hex4(i + 2)
          if lo >= 0xDC00 and lo < 0xE000 then u = 0x10000 + (u - 0xD800) * 1024 + lo - 0xDC00 i = i + 6 end
        end
        parts[#parts + 1] = latin(u)
      else
        local r = UNESC[e]
        if not r then pos = j fail() end
        parts[#parts + 1] = r
        i = j + 2
      end
    end
  end
  local function value()
    ws()
    local c = sub(s, pos, pos)
    if c == '"' then return pstring() end
    if c == "{" then
      depth = depth + 1
      if depth > 500 then throw("RangeError", "JSON nesting too deep") end
      pos = pos + 1
      local o = newobj(ObjectProto)
      ws()
      if sub(s, pos, pos) == "}" then pos = pos + 1 depth = depth - 1 return o end
      while true do
        ws()
        if sub(s, pos, pos) ~= '"' then fail() end
        local k = pstring()
        ws()
        if sub(s, pos, pos) ~= ":" then fail() end
        pos = pos + 1
        local v = value()
        addkey(o, k)
        rawset(o, k, v)
        ws()
        local d = sub(s, pos, pos)
        if d == "}" then break elseif d ~= "," then fail() end
        pos = pos + 1
      end
      pos = pos + 1
      depth = depth - 1
      return o
    end
    if c == "[" then
      depth = depth + 1
      if depth > 500 then throw("RangeError", "JSON nesting too deep") end
      pos = pos + 1
      local a, n = {}, 0
      ws()
      if sub(s, pos, pos) == "]" then pos = pos + 1 depth = depth - 1 return newArray(a, 0) end
      while true do
        a[n] = value()
        n = n + 1
        ws()
        local d = sub(s, pos, pos)
        if d == "]" then break elseif d ~= "," then fail() end
        pos = pos + 1
      end
      pos = pos + 1
      depth = depth - 1
      return newArray(a, n)
    end
    local num = s:match("^-?%d+", pos)
    if num then
      if find(num, "^-?0%d") then fail() end
      local e = pos + #num
      local f = s:match("^%.%d+", e)
      if f then e = e + #f end
      local x = s:match("^[eE][+-]?%d+", e)
      if x then e = e + #x end
      local v = tonumber(sub(s, pos, e - 1))
      if v == 0 and c == "-" then v = R.NZ end
      pos = e
      return v
    end
    if sub(s, pos, pos + 3) == "true" then pos = pos + 4 return true end
    if sub(s, pos, pos + 4) == "false" then pos = pos + 5 return false end
    if sub(s, pos, pos + 3) == "null" then pos = pos + 4 return NULL end
    fail()
  end
  local v = value()
  ws()
  if pos <= #s then fail() end
  return v
end
def(JSON, "parse", 2, function(_, s, reviver)
  local v = parse(TOS(s))
  if not isfn(reviver) then return v end
  local f = reviver[true]
  local function walk(holder, key)
    local val = G(holder, key)
    if type(val) == "table" and val ~= NULL then
      local keys = ownKeys(val)
      for i = 1, #keys do
        local k = keys[i]
        local nv = walk(val, k)
        if nv == nil then R.DEL(val, k) else S(val, k, nv) end
      end
    end
    return f(holder, key, val)
  end
  local root = newobj(ObjectProto)
  R.DEFF(root, "", v)
  return walk(root, "")
end)

end
---------------------------------------------------------------- Error
do -- own scope: the game's Lua allows up to 200 locals
R.errorProtos = {}
local function errorClass(name, parent, proto, ctorParent)
  proto = proto or newobj(parent)
  R.errorProtos[name] = proto
  hidden(proto, "name", name)
  hidden(proto, "message", "")
  local f
  local aggregate = name == "AggregateError"
  local function ct(nt, a, b, c)
    local e = R.CREATE(nt)
    local msg, opts = a, b
    if aggregate then
      msg, opts = b, c
      local l = R.TAKE(a, 0, true)
      hidden(e, "errors", R.newarr(l, l.n))
    end
    if msg ~= nil then hidden(e, "message", TOS(msg)) end
    if isobj(opts) and R.HAS(opts, "cause") then hidden(e, "cause", opts.cause) end
    local chunk, line = R.curline()
    local head = TOS(e.name)
    if msg ~= nil and msg ~= "" then head = head .. ": " .. TOS(msg) end
    if chunk then head = head .. "\n    at " .. R.at(chunk, line) end
    hidden(e, "stack", head)
    return e
  end
  f = class(name, aggregate and 2 or 1, proto, function(_, ...) return ct(f, ...) end, ct)
  if ctorParent then R.setproto(f, ctorParent) end
  return f
end
local ErrorCtor = errorClass("Error", ObjectProto, ErrorProto)
def(ErrorProto, "toString", 0, function(this)
  local name, msg = this.name, this.message
  name = name == nil and "Error" or TOS(name)
  msg = msg == nil and "" or TOS(msg)
  if name == "" then return msg elseif msg == "" then return name end
  return name .. ": " .. msg
end)
for _, n in ipairs{"TypeError", "RangeError", "SyntaxError", "ReferenceError", "EvalError", "URIError", "AggregateError"} do
  errorClass(n, ErrorProto, nil, ErrorCtor)
end
def(ErrorCtor, "captureStackTrace", 1, function(_, o)
  if isobj(o) then hidden(o, "stack", TOS(call(ErrorProto.toString, o))) end
end)

end
---------------------------------------------------------------- Map and Set
do -- own scope: the game's Lua allows up to 200 locals
local STORE = {}
local DEL, UNDEF, NANK = {}, {}, {}
local function mkey(k)
  if k == nil then return UNDEF end
  if k ~= k then return NANK end
  return k
end
local function newStore() return {k = {}, v = {}, idx = {}, n = 0, dead = 0} end
local function store(this, kind)
  local s = type(this) == "table" and rawget(this, STORE)
  if not s or s.kind ~= kind then typeError("Method " .. kind .. ".prototype called on incompatible receiver") end
  return s
end
local function mset(o, s, k, v)
  local key = mkey(k)
  local i = s.idx[key]
  if not i then
    i = s.n + 1
    s.n = i
    s.idx[key] = i
    if k == 0 then k = 0 end
    s.k[i] = k == nil and UNDEF or k
    rawset(o, "size", i - s.dead)
  end
  s.v[i] = v
end
-- compacts, leaving a trail for the live iterators
local function compact(o, s)
  local ns = newStore()
  ns.kind = s.kind
  local n = 0
  for i = 1, s.n do
    local k = s.k[i]
    if k ~= DEL then
      n = n + 1
      ns.k[n], ns.v[n] = k, s.v[i]
      local key = k
      if key ~= key then key = NANK end
      ns.idx[key] = n
    end
  end
  ns.n = n
  s.nxt = ns
  s.idx = nil
  rawset(o, STORE, ns)
end
local function mdelete(o, s, k)
  local key = mkey(k)
  local i = s.idx[key]
  if not i then return false end
  s.idx[key] = nil
  s.k[i], s.v[i] = DEL, nil
  s.dead = s.dead + 1
  rawset(o, "size", s.n - s.dead)
  if s.dead > 32 and s.dead * 2 > s.n then compact(o, s) end
  return true
end
local function mclear(o, s)
  local ns = newStore()
  ns.kind = s.kind
  s.nxt, s.cleared = ns, true
  rawset(o, STORE, ns)
  rawset(o, "size", 0)
end
-- cursor: returns the next key/value
local function cursor(s)
  local i = 0
  return function()
    if not s then return nil end
    while s.nxt do
      local live = 0
      if not s.cleared then for j = 1, i do if s.k[j] ~= DEL then live = live + 1 end end end
      s, i = s.nxt, live
    end
    while i < s.n do
      i = i + 1
      local k = s.k[i]
      if k ~= DEL then
        local v = s.v[i]
        if k == UNDEF then k = nil end
        return true, k, v
      end
    end
    s = nil
  end
end
local function collection(name, isMap, weak)
  local proto = newobj(ObjectProto)
  hidden(proto, symTag, name)
  local adder = isMap and "set" or "add"
  local function ct(nt, src)
    local o = R.CREATE(nt)
    local s
    if weak then s = {w = setmetatable({}, {__mode = "k"})}
    else s = newStore() rawset(o, "size", 0) end
    s.kind = name
    rawset(o, STORE, s)
    if src ~= nil and src ~= NULL then
      local f = o[adder]
      for _, x in R.ITER(src) do
        if isMap then
          if not isobj(x) then typeError("Iterator value " .. TOS(x) .. " is not an entry object") end
          call(f, o, G(x, 0), G(x, 1))
        else call(f, o, x) end
      end
    end
    return o
  end
  local ctor = class(name, 0, proto, function() typeError("Constructor " .. name .. " requires 'new'") end, ct)
  return proto, ctor
end
local function mapLike(name, isMap)
  local proto, ctor = collection(name, isMap, false)
  if isMap then
    def(proto, "set", 2, function(this, k, v) mset(this, store(this, name), k, v) return this end)
    def(proto, "get", 1, function(this, k)
      local s = store(this, name)
      local i = s.idx[mkey(k)]
      if i then return s.v[i] end
    end)
  else
    def(proto, "add", 1, function(this, k) mset(this, store(this, name), k, nil) return this end)
  end
  def(proto, "has", 1, function(this, k) return store(this, name).idx[mkey(k)] ~= nil end)
  def(proto, "delete", 1, function(this, k) return mdelete(this, store(this, name), k) end)
  def(proto, "clear", 0, function(this) mclear(this, store(this, name)) end)
  def(proto, "forEach", 1, function(this, fn, that)
    local f, nx = checkfn(fn), cursor(store(this, name))
    while true do
      local ok, k, v = nx()
      if not ok then return end
      if not isMap then v = k end
      f(that, v, k, this)
    end
  end)
  local itp = iterProto(name .. " Iterator")
  local function iter(kind)
    return function(this)
      local nx = cursor(store(this, name))
      return iterator(itp, function()
        local ok, k, v = nx()
        if not ok then return false end
        if not isMap then v = k end
        if kind == 1 then return true, k elseif kind == 2 then return true, v end
        return true, newArray({[0] = k, [1] = v}, 2)
      end)
    end
  end
  local entries = def(proto, "entries", 0, iter(3))
  local values = def(proto, "values", 0, iter(2))
  if isMap then def(proto, "keys", 0, iter(1)) hidden(proto, symIterator, entries)
  else hidden(proto, "keys", values) hidden(proto, symIterator, values) end
  return proto, ctor
end
local MapProto, MapCtor = mapLike("Map", true)
def(MapCtor, "groupBy", 2, function(_, src, f)
  local m = R.construct(MapCtor, MapCtor)
  groupBy(src, f, function(k, v)
    local list = call(MapProto.get, m, k)
    if not list then list = newArray({}, 0) call(MapProto.set, m, k, list) end
    R.S(list, list.length, v)
  end)
  return m
end)
-- set algebra: the argument only needs has() and keys()
do
  local SetProto, SetCtor = mapLike("Set", false)
  local function copy(set) return R.construct(SetCtor, SetCtor, set) end
  local function has(set, v) return R.T(call(G(set, "has"), set, v)) end
  local function all(set, other, want)
    for _, v in R.ITER(set) do if has(other, v) ~= want then return false end end
    return true
  end
  local function keys(other) return R.ITER(call(G(other, "keys"), other)) end
  local function method(name, f)
    def(SetProto, name, 1, function(this, o) checkfn(G(o, "has")) checkfn(G(o, "keys")) return f(this, o) end)
  end
  method("union", function(this, o) local r = copy(this) for _, v in keys(o) do call(SetProto.add, r, v) end return r end)
  local function keep(want)
    return function(this, o)
      local r = copy()
      for _, v in R.ITER(this) do if has(o, v) == want then call(SetProto.add, r, v) end end
      return r
    end
  end
  method("intersection", keep(true))
  method("difference", keep(false))
  method("symmetricDifference", function(this, o)
    local r = copy(this)
    for _, v in keys(o) do call(has(this, v) and SetProto.delete or SetProto.add, r, v) end
    return r
  end)
  method("isSubsetOf", function(this, o) return all(this, o, true) end)
  method("isDisjointFrom", function(this, o) return all(this, o, false) end)
  method("isSupersetOf", function(this, o) for _, v in keys(o) do if not has(this, v) then return false end end return true end)
end
local function weakLike(name, isMap)
  local proto = collection(name, isMap, true)
  local function key(k)
    if not isobj(k) and not (type(k) == "table" and k ~= NULL) then typeError("Invalid value used " .. (isMap and "as weak map key" or "in weak set")) end
    return k
  end
  if isMap then
    def(proto, "set", 2, function(this, k, v) store(this, name).w[key(k)] = v == nil and UNDEF or v return this end)
    def(proto, "get", 1, function(this, k)
      local v = store(this, name).w[k == nil and UNDEF or k]
      if v ~= UNDEF then return v end
    end)
  else
    def(proto, "add", 1, function(this, k) store(this, name).w[key(k)] = true return this end)
  end
  def(proto, "has", 1, function(this, k) return k ~= nil and store(this, name).w[k] ~= nil end)
  def(proto, "delete", 1, function(this, k)
    local w = store(this, name).w
    if k == nil or w[k] == nil then return false end
    w[k] = nil
    return true
  end)
end
weakLike("WeakMap", true)
weakLike("WeakSet", false)

end
---------------------------------------------------------------- URI, base64, globals
do -- own scope: the game's Lua allows up to 200 locals
local function pct(c) return format("%%%02X", byte(c)) end
local function pct8(c) return (toUtf8(c):gsub(".", pct)) end
local function encoder(name, keep, enc)
  local pat = "[^A-Za-z0-9" .. keep .. "]"
  def(global, name, 1, function(_, s) return (TOS(s):gsub(pat, enc or pct8)) end)
end
encoder("encodeURIComponent", "%-_%.!~%*'%(%)")
encoder("encodeURI", "%-_%.!~%*'%(%);,/%?:@&=%+%$#")
encoder("escape", "@%*_%+%-%./", pct)
local function decoder(name, reserved)
  def(global, name, 1, function(_, s)
    s = TOS(s)
    if find((s:gsub("%%%x%x", "")), "%", 1, true) then throw("URIError", "URI malformed") end
    -- decodes escaped UTF-8 sequences to Latin-1
    local raw = s:gsub("%%(%x%x)", function(h)
      local c = char(tonumber(h, 16))
      if reserved and find(reserved, c, 1, true) then return "%" .. h end
      return c
    end)
    return fromUtf8(raw)
  end)
end
decoder("decodeURIComponent")
decoder("decodeURI", ";,/?:@&=+$#")
def(global, "unescape", 1, function(_, s)
  return (TOS(s):gsub("%%u(%x%x%x%x)", function(h) return latin(tonumber(h, 16)) end):gsub("%%(%x%x)", function(h) return char(tonumber(h, 16)) end))
end)
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
def(global, "btoa", 1, function(_, s)
  s = TOS(s)
  local t = {}
  for i = 1, #s, 3 do
    local a, b, c = byte(s, i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local function at(d) local x = floor(n / d) % 64 return sub(B64, x + 1, x + 1) end
    t[#t + 1] = at(262144) .. at(4096) .. (b and at(64) or "=") .. (c and at(1) or "=")
  end
  return concat(t)
end)
def(global, "atob", 1, function(_, s)
  s = TOS(s):gsub("[ \t\r\n\f]", ""):gsub("=+$", "")
  if #s % 4 == 1 or find(s, "[^A-Za-z0-9+/]") then throw("Error", "Invalid character") end
  local t, n, bits = {}, 0, 0
  for i = 1, #s do
    n = n * 64 + find(B64, sub(s, i, i), 1, true) - 1
    bits = bits + 6
    if bits >= 8 then
      bits = bits - 8
      t[#t + 1] = char(floor(n / 2 ^ bits))
      n = n % 2 ^ bits
    end
  end
  return concat(t)
end)
hidden(global, "NaN", NAN)
hidden(global, "Infinity", INF)
hidden(global, "globalThis", global)
end
end
