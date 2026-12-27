-- object model, operators and errors. undefined = nil, null = NULL.
-- Object: Lua table; raw string keys; [false] = shape (key order); __index = prototype.
-- Function: object with [true] = impl(this, ...). Array: indices 0.. and a raw "length".
return function(R)
-- char for a Unicode code point; beyond Latin-1 the host decides (same glyphs as the page)
function R.latin(n) if n < 256 then return string.char(n) end return R.cp and R.cp(n) or "?" end
local type, getmetatable, setmetatable, rawget, rawset, error = type, getmetatable, setmetatable, rawget, rawset, error
local floor, huge, fmod, format = math.floor, math.huge, math.fmod, string.format
local tostring, tonumber, pairs, select, sub = tostring, tonumber, pairs, select, string.sub
local unpack = table.unpack or unpack
local INF, NZ = huge, -1 / huge
local NAN = -(0 / 0) NAN = 0 / 0
R.INF, R.NZ, R.NAN = INF, NZ, NAN
-- internal keys (never reachable from JS)
local ACC, NE, HOLEY, NAME, LEN, NOEXT, HOST, PRIM, CT, NT = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
R.ACC, R.NE, R.HOLEY, R.NAME, R.LEN, R.NOEXT, R.HOST, R.PRIM, R.CT, R.NT = ACC, NE, HOLEY, NAME, LEN, NOEXT, HOST, PRIM, CT, NT

local THROW, typeError, G, S, P, TOS, TN, call, ownKeys, newkey

---------------------------------------------------------------- errors
local EXC = {__tostring = function(e) local v = e.v return type(v) == "table" and (tostring(rawget(v, "name") or v.name) .. ": " .. tostring(v.message)) or "Uncaught " .. tostring(v) end}
local FATAL = {__tostring = function(e) return e.m end}
local RET = {}
R.EXC, R.FATAL, R.RET = EXC, FATAL, RET
function R.pulse() end -- init.lua: yields time and charges the budget
-- JS line of the current frame (--L markers in the generated code)
R.sources, R.strictName, R.jssrc = {}, {}, {}
function R.jsline(chunk, n)
  local src = R.sources[chunk]
  if not src then return nil end
  local line, col, i, code = 1, 1, 0, ""
  for text in src:gmatch("([^\n]*)\n?") do
    i = i + 1
    local l, c = text:match("%-%-L(%d+):(%d+)$")
    if l then line, col = tonumber(l), tonumber(c) end
    if i >= n then code = text break end
  end
  return line, col, code
end
-- column of the property name in the JS source, searched from the statement
local function column(js, line, col, key)
  local pos = 1
  for _ = 2, line do pos = (js:find("\n", pos, true) or #js) + 1 end
  local k = key:gsub("%p", "%%%0")
  local from = pos + col - 1
  local a = js:find("%.%s*" .. k .. "%f[^%w_$]", from) or js:find("[\"']" .. k .. "[\"']", from)
  if a then
    a = js:find(k, a)
    local nl = js:find("\n", pos, true)
    if not nl or a < nl then return a - pos + 1 end
  end
  return col
end
-- "file:line:column" of point n of the generated code
function R.at(chunk, n, msg)
  local line, col = R.jsline(chunk, n)
  local name = R.chunkNames[chunk] or chunk
  if not line then return tostring(name) end
  local key = msg and (msg:match("reading '(.-)'%)") or msg:match("setting '(.-)'%)") or msg:match("([%w_$]+) is not a "))
  local js = R.jssrc[chunk]
  if key and js then col = column(js, line, col, key) end
  return name .. ":" .. line .. ":" .. col
end
-- name of the callee, read from the generated Lua (error path only)
local function demangle(n)
  if n:find("^j_") then n = n:sub(3):gsub("_S", "$"):gsub("__", "_") end
  return (n:gsub("\\(%d%d%d)", function(d) return string.char(tonumber(d)) end))
end
-- start of the expression that ends at position e
local function exprStart(s, e)
  local i, depth = e, 0
  while i > 0 do
    local ch = sub(s, i, i)
    if ch == '"' then i = i - 1 while i > 1 and sub(s, i, i) ~= '"' do i = i - 1 end
    elseif ch == ")" or ch == "]" then depth = depth + 1
    elseif ch == "(" or ch == "[" then if depth == 0 then break end depth = depth - 1
    elseif depth == 0 and not ch:find("^[%w_%.]") then break end
    i = i - 1
  end
  return i + 1
end
-- Lua expression -> as it was in JS; raw = the name the Lua message would use
local function pretty(x, c, n, depth)
  if depth > 8 then return nil end
  while x:find("^%b()$") do x = x:sub(2, -2) end
  local g = x:match('^GO%.([%w_]+) or GG%(') or x:match('^GO%["(.-)"%] or GG%(')
  if g then return demangle(g), nil end
  local inner = x:match('^TY%((.-)%) == "table" and ')
  if inner then return pretty(inner, c, n, depth + 1) end
  local function of(o) return pretty(o, c, n, depth + 1) or "(intermediate value)" end
  local function keyed(o, k)
    local str = k:match('^"(.*)"$')
    if str then str = demangle(str) end
    local base = of(o)
    if str and str:find("^[%a_$][%w_$]*$") then return base .. "." .. str, str end
    return base .. "[" .. (str and "'" .. str .. "'" or (k:find("^%-?%d") and k or of(k))) .. "]", str
  end
  local head, a = x:match("^([%u][%u%d]*)%((.*)%)$")
  if head == "G" or head == "P" then
    local o, k = a:match("^(.+), (.-)$")
    if o then
      local name = keyed(o, k)
      return name, nil
    end
  elseif head == "SUPG" then return "super." .. demangle(a:match('"([^"]*)"') or "?"), nil end
  if x:sub(-1) == "]" then
    local open = x:find("%b[]$")
    if open and open > 1 then return keyed(x:sub(1, open - 1), x:sub(open + 1, -2)) end
  end
  local o, name = x:match("^(.+)%.([%a_][%w_]*)$")
  if o then
    if o == "GO" or o:find("^B%d+$") then return demangle(name), name end
    return of(o) .. "." .. demangle(name), name
  end
  if x:find("^t%d+$") then
    local def, i = nil, 0
    for text in R.sources[c]:gmatch("([^\n]*)\n?") do
      i = i + 1
      if i >= n then break end
      def = text:match("^local " .. x .. " = (.*)$") or text:match("^" .. x .. " = (.*)$") or def
    end
    return def and pretty((def:gsub(" %-%-L%d+:%d+$", "")), c, n, depth + 1), x
  end
  if x:find('^"') then return x, nil end
  if x:find("^[%a_][%w_]*$") then return demangle(x), x end
end
-- call on line n that failed: var = name quoted by the Lua message (or nil)
local function callee(c, n, var)
  local _, _, code = R.jsline(c, n)
  local from = 1
  while code do
    local at = code:find("[true](", from, true)
    if not at then return nil end
    local x = code:sub(exprStart(code, at - 1), at - 1)
    local name, raw = pretty(x, c, n, 0)
    if raw == var then return name or "(intermediate value)" end
    from = at + 1
  end
end
-- the Lua message does not name the property: find it in the generated code
local function luaAccess(c, n, msg)
  local _, _, code = R.jsline(c, n)
  local var = msg:match("index %a+ '([%w_]+)'") or msg:match("index field '([%w_]+)'")
  local head = var and "%f[%w_]" .. var or "%)"
  local a, b, key = (code or ""):find(head .. "%.([%w_]+)")
  if not a then a, b, key = (code or ""):find(head .. '%["([^"]*)"%]') end
  if not a then return "Cannot read properties of undefined" end
  key = key:gsub("^j_", ""):gsub("\\(%d%d%d)", function(d) return string.char(tonumber(d)) end)
  if code:find("^%s*=[^=]", b + 1) then return "Cannot set properties of undefined (setting '" .. key .. "')" end
  return "Cannot read properties of undefined (reading '" .. key .. "')"
end
local getinfo = debug and debug.getinfo
function R.curline()
  if not getinfo then return nil end
  for level = 2, 40 do
    local d = getinfo(level, "Sl")
    if not d then return nil end
    if sub(d.source, 1, 3) == "=js" then return d.short_src, d.currentline end
  end
end
function THROW(v)
  local c, n = R.curline()
  error(setmetatable({v = v, c = c, n = n}, EXC), 0)
end
R.THROW = THROW
local function mkerr(class, msg)
  local e = R.newobj(R.errorProtos[class] or R.errorProtos.Error)
  R.hidden(e, "message", msg)
  local c, n = R.curline()
  R.hidden(e, "stack", class .. ": " .. msg .. (c and ("\n    at " .. R.at(c, n, msg)) or ""))
  return e
end
R.mkerr = mkerr
function R.throw(class, msg) THROW(mkerr(class, msg)) end
function typeError(msg) THROW(mkerr("TypeError", msg)) end
R.typeError = typeError

-- Lua error (or JS exception) -> JS value for catch
function R.CATCH(e)
  if type(e) == "table" then
    local m = getmetatable(e)
    if m == EXC then return e.v end
    if m == FATAL or e == RET then error(e, 0) end
    return e
  end
  local s = tostring(e)
  local c, n, msg = s:match("^(js%d+):(%d+): (.*)$")
  if not c then msg = s:match("^[^:]*:%d+: (.*)$") or s end
  local class = "Error"
  if msg:find("attempt to index") then
    class = "TypeError"
    local f = c and callee(c, tonumber(n), msg:match("'(.-)'"))
    msg = f and f .. " is not a function" or c and luaAccess(c, tonumber(n), msg) or "Cannot read properties of undefined"
  elseif msg:find("attempt to call") then
    local var = msg:match("call %a+ '([%w_]+)'")
    local name = var and not var:find("^t%d+$") and demangle(var)
    class, msg = "TypeError", (c and callee(c, tonumber(n), var) or c and callee(c, tonumber(n), nil) or name or "value") .. " is not a function"
  elseif msg:find("attempt to") then class = "TypeError"
  elseif msg:find("stack overflow") then class, msg = "RangeError", "Maximum call stack size exceeded"
  elseif msg:find("memory") or msg:find("overflow") then class = "RangeError" end
  local o = mkerr(class, msg)
  if c then o.stack = class .. ": " .. msg .. "\n    at " .. R.at(c, tonumber(n), msg) end
  return o
end
function R.catchable(e)
  return not (e == RET or (type(e) == "table" and getmetatable(e) == FATAL))
end

---------------------------------------------------------------- null and shapes
local function nullAccess(_, k) typeError("Cannot read properties of null (reading '" .. tostring(k) .. "')") end
local NULL = setmetatable({}, {__index = nullAccess, __newindex = nullAccess, null = true})
R.NULL = NULL
local EMPTY = {n = 0, has = {}, next = {}}
R.EMPTY = EMPTY
local function copyShape(s)
  local d = {dict = true, has = {}, n = 0, int = s.int, dead = 0}
  for i = 1, s.n do local k = s[i] if k ~= false then d.n = d.n + 1 d[d.n] = k d.has[k] = d.n end end
  return d
end
-- only a new shape (or a dictionary) needs to know: most keys follow an existing transition
local function isint(k) return type(k) == "string" and k:find("^%d+$") ~= nil end
local function addkey(o, k)
  local s = rawget(o, false) or EMPTY
  if s.has[k] then return end
  if s.dict then
    local n = s.n + 1
    s.n, s[n], s.has[k] = n, k, n
    if not s.int and isint(k) then s.int = true end
    return
  end
  local nx = s.next[k]
  if not nx then
    if s.n >= 24 then
      rawset(o, false, copyShape(s))
      return addkey(o, k)
    end
    nx = {n = s.n + 1, has = {}, next = {}, int = s.int or isint(k)}
    for i = 1, s.n do nx[i] = s[i] nx.has[s[i]] = i end
    nx[nx.n], nx.has[k] = k, nx.n
    s.next[k] = nx
  end
  rawset(o, false, nx)
end
local function delkey(o, k)
  local s = rawget(o, false)
  if not s or not s.has[k] then return end
  if not s.dict then s = copyShape(s) rawset(o, false, s) end
  s[s.has[k]] = false
  s.has[k] = nil
  s.dead = s.dead + 1
  if s.dead > 16 and s.dead > s.n / 2 then rawset(o, false, copyShape(s)) end
end
R.addkey, R.delkey = addkey, delkey
-- defines a non-enumerable data property (builtins, class methods)
function R.hidden(o, k, v)
  addkey(o, k)
  local ne = rawget(o, NE)
  if not ne then ne = {} rawset(o, NE, ne) end
  ne[k] = true
  rawset(o, k, v)
end

---------------------------------------------------------------- metatables and prototypes
local function protoOf(o)
  local m = getmetatable(o)
  return m and m.proto
end
R.protoOf = protoOf
local slowindex
function slowindex(o, k)
  local cur = o
  while cur do
    local v = rawget(cur, k)
    if v ~= nil then return v end
    local a = rawget(cur, ACC)
    a = a and a[k]
    if a then
      if a.get then return a.get[true](o) end
      return a.value
    end
    local m = getmetatable(cur)
    if m.fun and m.lazy then v = m.lazy(cur, k) if v ~= nil then return v end end
    if m.proxy then return m.__index(cur, k) end
    cur = m.proto
  end
end
-- setter / read-only along the chain
local function findAcc(o, k)
  while o do
    local a = rawget(o, ACC)
    if a and a[k] then return a[k] end
    if rawget(o, k) ~= nil then return nil end
    o = protoOf(o)
  end
end
-- write blocked on a frozen object: throws only when the writing code is strict
local function refuse(o, k)
  if rawget(o, NOEXT) ~= "frozen" then return end
  local c = R.curline()
  if c and R.strictName[R.chunkNames[c]] then R.typeError("Cannot assign to read only property '" .. tostring(k) .. "' of object") end
end
function newkey(o, k, v)
  local tk = type(k)
  if tk == "table" and not getmetatable(k).sym then rawset(o, k, v) return end
  local m = getmetatable(o)
  if m.slow then
    local a = findAcc(o, k)
    if a then
      -- read-only: ignored, as in non-strict code
      if a.set then a.set[true](o, v) else refuse(o, k) end
      return
    end
    if rawget(o, NOEXT) then
      local s = rawget(o, false)
      if not (s and s.has[k]) then return refuse(o, k) end
    end
  end
  if v == nil and k == "constructor" then return R.ownUndefined(o) end
  addkey(o, k)
  rawset(o, k, v)
end
R.newkey = newkey
-- array: a new index updates length
local function arrnew(a, k, v)
  if type(k) == "number" then
    local m = getmetatable(a)
    if m.slow and (rawget(a, NOEXT) or findAcc(a, k)) then return newkey(a, k, v) end
    local n = rawget(a, "length")
    if k >= n then
      if k > n then rawset(a, HOLEY, true) end
      rawset(a, "length", k + 1)
    end
    rawset(a, k, v)
  else newkey(a, k, v) end
end
local function register(parent, m)
  local pm = parent and getmetatable(parent)
  if pm then
    pm.kids = pm.kids or setmetatable({}, {__mode = "k"})
    pm.kids[m] = true
    if pm.slow then m.slow, m.__index = true, slowindex end
  end
end
local instmts, arrmts = setmetatable({}, {__mode = "k"}), setmetatable({}, {__mode = "k"})
local function instmt(p)
  local m = instmts[p]
  if not m then
    m = {__index = p, __newindex = newkey, proto = p}
    register(p, m)
    instmts[p] = m
  end
  return m
end
local function arrmt(p)
  local m = arrmts[p]
  if not m then
    m = {__index = p, __newindex = arrnew, proto = p, arr = true}
    register(p, m)
    arrmts[p] = m
  end
  return m
end
R.instmt, R.arrmt = instmt, arrmt
local NOPROTO = {__newindex = newkey}
function R.newobj(p)
  return setmetatable({}, p and p ~= NULL and instmt(p) or NOPROTO)
end
local function mslow(m)
  if m.slow then return end
  m.slow = true
  m.__index = slowindex
  if m.kids then for k in pairs(m.kids) do mslow(k) end end
end
-- give the object its own metatable before adding accessors
function R.slow(o)
  local m = getmetatable(o)
  if m.proxy then return end
  if m.own ~= o then
    local c = {}
    for k, v in pairs(m) do if k ~= "kids" then c[k] = v end end
    c.own = o
    -- existing children now depend on this metatable
    if instmts[o] then c.kids = {[instmts[o]] = true} end
    if arrmts[o] then c.kids = c.kids or {} c.kids[arrmts[o]] = true end
    setmetatable(o, c)
    m = c
  end
  m.slow = nil -- mark again, along with the children
  mslow(m)
end

---------------------------------------------------------------- functions
local FunctionProto = {}
local FM
local function lazyfun(f, k)
  if k == "prototype" then
    if rawget(f, NT) then return nil end
    local p = R.newobj(R.ObjectProto)
    R.hidden(p, "constructor", f)
    R.hidden(f, "prototype", p)
    return p
  elseif k == "name" then return rawget(f, NAME) or ""
  elseif k == "length" then return rawget(f, LEN) or 0 end
end
FM = {__index = function(f, k)
  local v = lazyfun(f, k)
  if v ~= nil then return v end
  return FunctionProto[k]
end, __newindex = newkey, proto = FunctionProto, fun = true, lazy = lazyfun}
R.FunctionProto, R.FM = FunctionProto, FM
local function FN(f, name, len)
  return setmetatable({[true] = f, [NAME] = name, [LEN] = len}, FM)
end
R.FN = FN
function R.isfn(v) return type(v) == "table" and rawget(v, true) ~= nil end
function call(f, this, ...)
  local i = type(f) == "table" and rawget(f, true)
  if not i then typeError(R.inspect(f) .. " is not a function") end
  return i(this, ...)
end
R.call = call
function R.setproto(o, p)
  if p == NULL then p = nil elseif p ~= nil and type(p) ~= "table" then return o end
  local m = getmetatable(o)
  if not m or m.proxy or m.sym then return o end
  local q = p
  while q do if q == o then typeError("Cyclic __proto__ value") end q = protoOf(q) end
  if m.fun then
    local _ = o.prototype
    if rawget(o, NAME) then R.hidden(o, "name", rawget(o, NAME)) end
  end
  local c = {__index = p, __newindex = m.arr and arrnew or newkey, proto = p, arr = m.arr, own = o, fun = m.fun, lazy = m.lazy}
  local slow = m.slow
  local q2 = p
  while q2 and not slow do slow = rawget(q2, ACC) ~= nil q2 = protoOf(q2) end
  if slow then c.slow, c.__index = true, slowindex end
  if instmts[o] then c.kids = {[instmts[o]] = true} if slow then mslow(instmts[o]) end end
  return setmetatable(o, c)
end

---------------------------------------------------------------- conversions
local function isbig(v) local m = type(v) == "table" and getmetatable(v) return m and m.big end -- bigint.lua
local function numstr(n, radix)
  if n ~= n then return "NaN" elseif n == INF then return "Infinity" elseif n == -INF then return "-Infinity" end
  if radix and radix ~= 10 then
    local neg = n < 0
    if neg then n = -n end
    local i, f, s = floor(n), n % 1, ""
    repeat local d = i % radix s = sub("0123456789abcdefghijklmnopqrstuvwxyz", d + 1, d + 1) .. s i = (i - d) / radix until i <= 0
    if f > 0 then
      s = s .. "."
      for _ = 1, 20 do f = f * radix local d = floor(f) s = s .. sub("0123456789abcdefghijklmnopqrstuvwxyz", d + 1, d + 1) f = f - d if f == 0 then break end end
    end
    return neg and "-" .. s or s
  end
  -- up to 2^53 every digit is exact; above that JS prints the shortest digits and pads with zeros
  if n == floor(n) and n < 2^53 and n > -2^53 then return n == 0 and "0" or format("%.0f", n) end
  if n == floor(n) and n < 1e21 and n > -1e21 then
    local d
    for p = 14, 16 do d = format("%." .. p .. "e", n) if tonumber(d) == n then break end end
    local sign, int, frac, e = d:match("^(%-?)(%d)%.(%d-)0*e%+(%d+)$")
    return sign .. int .. frac .. ("0"):rep(tonumber(e) - #frac)
  end
  local s
  for p = 15, 17 do s = format("%." .. p .. "g", n) if tonumber(s) == n then break end end
  local m, sign, e = s:match("^(.-)e([+-])0*(%d+)$")
  if m then
    e = tonumber(e)
    if sign == "-" and e <= 6 then
      local digits = m:gsub("[-.]", "")
      s = (n < 0 and "-0." or "0.") .. ("0"):rep(e - 1) .. digits
    else s = m .. "e" .. sign .. e end
  end
  return s
end
R.numstr = numstr
local function TOPRIM(v, hint)
  if type(v) ~= "table" or v == NULL then return v end
  local m = getmetatable(v)
  if m.sym or m.big then return v end
  local x = v[R.symToPrimitive]
  if x then return call(x, v, hint or "default") end
  local a, b = "valueOf", "toString"
  if hint == "string" then a, b = b, a end
  for _, n in ipairs{a, b} do
    local f = v[n]
    if type(f) == "table" and rawget(f, true) then
      local r = f[true](v)
      if type(r) ~= "table" or r == NULL or getmetatable(r).sym then return r end
    end
  end
  typeError("Cannot convert object to primitive value")
end
R.TOPRIM = TOPRIM
function TOS(v)
  local t = type(v)
  if t == "string" then return v elseif t == "number" then return numstr(v) elseif t == "nil" then return "undefined"
  elseif t == "boolean" then return v and "true" or "false" elseif v == NULL then return "null"
  elseif t ~= "table" then return "function" end
  if getmetatable(v).sym then typeError("Cannot convert a Symbol value to a string") end
  if isbig(v) then return tostring(v) end
  return TOS(TOPRIM(v, "string"))
end
function TN(v)
  local t = type(v)
  if t == "number" then return v elseif t == "nil" then return NAN elseif t == "boolean" then return v and 1 or 0
  elseif t == "string" then
    local s = v:match("^[%s\160]*(.-)[%s\160]*$")
    if s == "" then return 0 end
    local c = sub(s, 1, 2):lower()
    if c == "0x" then return tonumber(sub(s, 3), 16) or NAN elseif c == "0b" then return tonumber(sub(s, 3), 2) or NAN
    elseif c == "0o" then return tonumber(sub(s, 3), 8) or NAN end
    if s == "Infinity" or s == "+Infinity" then return INF elseif s == "-Infinity" then return -INF end
    if s:find("[^%d%.eE+-]") then return NAN end
    return tonumber(s) or NAN
  elseif v == NULL then return 0 end
  if getmetatable(v).sym then typeError("Cannot convert a Symbol value to a number") end
  if isbig(v) then return tonumber(tostring(v)) end
  return TN(TOPRIM(v, "number"))
end
R.TOS, R.TN = TOS, TN
function R.T(v) return v and v ~= 0 and v ~= "" and v ~= NULL and v == v and v ~= R.BIG0 end
function R.TYPEOF(v)
  local t = type(v)
  if t == "nil" then return "undefined" elseif t ~= "table" then return t elseif v == NULL then return "object" end
  if rawget(v, true) then return "function" end
  local m = getmetatable(v)
  return m.sym and "symbol" or m.big and "bigint" or "object"
end
function R.toObject(v)
  if v == nil or v == NULL then typeError("Cannot convert undefined or null to object") end
  if type(v) == "table" then return v end
  local o = R.newobj(type(v) == "string" and R.StringProto or type(v) == "number" and R.NumberProto or R.BooleanProto)
  rawset(o, PRIM, v)
  if type(v) == "string" then
    for i = 1, #v do o[tostring(i - 1)] = sub(v, i, i) end
    R.hidden(o, "length", #v)
  end
  return o
end

---------------------------------------------------------------- property access
function P(o, k)
  local t = type(o)
  if t == "table" then return o[k]
  elseif t == "string" then
    if k == "length" then return #o end
    if type(k) == "number" then if k >= 0 and k < #o and k % 1 == 0 then return sub(o, k + 1, k + 1) end return nil end
    local v = R.StringProto[k]
    if v == nil and type(k) == "string" and k:find("^%d+$") then return P(o, tonumber(k)) end
    return v
  elseif t == "number" then return R.NumberProto[k]
  elseif t == "boolean" then return R.BooleanProto[k]
  end
  typeError("Cannot read properties of " .. TOS(o) .. " (reading '" .. tostring(k) .. "')")
end
-- "o.x" on a primitive without calling P on the object path: BX(v).x == P(v, "x")
local boxed
local BOXED = setmetatable({}, {__index = function(_, k)
  -- string method (the hot case) without going through P
  if type(boxed) == "string" then local v = R.StringProto[k] if v ~= nil and k ~= "length" then return v end end
  return P(boxed, k)
end})
function R.BX(v) if v == nil then return nil end boxed = v return BOXED end
-- JS key -> raw key; arrays use numbers
local function propkey(k)
  local t = type(k)
  if t == "string" then return k elseif t == "number" then return numstr(k) end
  if t == "table" and k ~= NULL and getmetatable(k).sym then return k end
  return TOS(TOPRIM(k, "string"))
end
R.propkey = propkey
local function index(k)
  if type(k) == "number" then
    if k >= 0 and k % 1 == 0 and k < 4294967295 then return k end
  elseif type(k) == "string" then
    if k == "0" or k:find("^[1-9]%d*$") then local n = tonumber(k) if n < 4294967295 then return n end end
  end
end
-- a number on a number is the hot case: every extra call costs in the game (no JIT).
-- Only arrays have numeric raw keys: rawget finds the element without a getter or proxy
function G(o, k)
  if type(o) ~= "table" then return P(o, type(k) == "number" and k or propkey(k)) end
  if type(k) == "number" then
    local v = rawget(o, k)
    if v ~= nil then return v end
  end
  local m = getmetatable(o)
  if m.arr then
    local i = index(k)
    if i then return o[i] end
  end
  if type(k) ~= "string" then k = propkey(k) end
  return o[k]
end
function S(o, k, v)
  if type(o) ~= "table" then if o == nil then typeError("Cannot set properties of undefined") end return v end
  if type(k) == "number" and rawget(o, k) ~= nil and getmetatable(o).arr then o[k] = v return v end
  local m = getmetatable(o)
  if m.arr then
    local i = index(k)
    if i then o[i] = v return v end
    if k == "length" then R.setlen(o, v) return v end
  end
  if type(k) ~= "string" then k = propkey(k) end
  if k == "__proto__" then R.setproto(o, v) return v end
  o[k] = v
  return v
end
function R.setlen(o, v)
  if type(o) ~= "table" then return v end
  local m = getmetatable(o)
  if not m.arr then o.length = v return v end
  local n, len = TN(v), rawget(o, "length")
  if n < 0 or n % 1 ~= 0 or n >= 4294967296 then R.throw("RangeError", "Invalid array length") end
  if rawget(o, NOEXT) then return v end
  if n < len then
    if len - n < 1e5 then for i = n, len - 1 do rawset(o, i, nil) end
    else for i in pairs(o) do if type(i) == "number" and i >= n then rawset(o, i, nil) end end end
  elseif n > len then rawset(o, HOLEY, true) end
  rawset(o, "length", n)
  return v
end
R.G, R.S, R.P = G, S, P

---------------------------------------------------------------- reflection
-- own property exists? returns value, accessor, enumerable flag
function R.getown(o, k)
  local m = getmetatable(o)
  if m.getown then return m.getown(o, k) end
  if m.arr then
    local i = index(k)
    if i then
      local v = rawget(o, i)
      local a = rawget(o, ACC)
      a = a and a[i]
      if a then return true, a.value, a, not a.ne end
      return v ~= nil or (i < rawget(o, "length") and not rawget(o, HOLEY)), v, nil, true
    end
    if k == "length" then return true, rawget(o, "length"), nil, false end
    if type(k) == "number" then k = numstr(k) end
  end
  local ne = rawget(o, NE)
  local e = not (ne and ne[k])
  local a = rawget(o, ACC)
  a = a and a[k]
  if a then return true, a.value, a, not a.ne end
  local v = rawget(o, k)
  if v ~= nil then return true, v, nil, e end
  local s = rawget(o, false)
  if s and s.has[k] then return true, nil, nil, e end
  if m.fun and (k == "name" or k == "length" or (k == "prototype" and not rawget(o, NT))) then return true, o[k], nil, false end
  return false
end
function ownKeys(o, all, syms)
  local m = getmetatable(o)
  if m.proxy then return m.keys(o, all, syms) end
  local r, n = {}, 0
  local ne = not all and rawget(o, NE)
  local acc = rawget(o, ACC)
  if m.arr and not syms then
    local holey = rawget(o, HOLEY)
    local len = rawget(o, "length")
    if holey and len > 10000 then
      for k in pairs(o) do if type(k) == "number" then n = n + 1 r[n] = k end end
      table.sort(r)
      for i = 1, n do r[i] = numstr(r[i]) end
    else
      for i = 0, len - 1 do if not holey or rawget(o, i) ~= nil then n = n + 1 r[n] = tostring(i) end end
    end
    if all then n = n + 1 r[n] = "length" end
  end
  local s = rawget(o, false)
  if m.fun and all then for _, k in ipairs{"length", "name"} do if not (s and s.has[k]) then n = n + 1 r[n] = k end end end
  if not s then return r end
  local want = syms and "table" or "string"
  if s.int and not syms then
    local ints = {}
    for i = 1, s.n do local k = s[i] if k and type(k) == "string" and k:find("^%d+$") and not (ne and ne[k]) then ints[#ints + 1] = k end end
    table.sort(ints, function(a, b) return tonumber(a) < tonumber(b) end)
    for i = 1, #ints do n = n + 1 r[n] = ints[i] end
  end
  for i = 1, s.n do
    local k = s[i]
    if k and type(k) == want and not (ne and ne[k]) and not (s.int and not syms and k:find("^%d+$")) then
      local a = acc and acc[k]
      if not (a and a.ne and not all) then n = n + 1 r[n] = k end
    end
  end
  return r
end
R.ownKeys = ownKeys
function R.HAS(o, k)
  if type(o) ~= "table" or o == NULL then typeError("Cannot use 'in' operator on non-object") end
  local m = getmetatable(o)
  if m.proxy then return m.has(o, propkey(k)) end
  if type(k) ~= "number" then k = propkey(k) end
  while o do
    if R.getown(o, m.arr and k or propkey(k)) then return true end
    o = protoOf(o)
    m = o and getmetatable(o)
    if m and m.proxy then return m.has(o, propkey(k)) end
  end
  return false
end
function R.IN(k, o) return R.HAS(o, k) end
function R.DEL(o, k)
  if type(o) ~= "table" then if o == nil or o == NULL then typeError("Cannot convert undefined or null to object") end return true end
  local m = getmetatable(o)
  if m.proxy then return m.del(o, propkey(k)) end
  local rk = m.arr and index(k) or propkey(k)
  local a = rawget(o, ACC)
  if a and a[rk] then if a[rk].nc then typeError("Cannot delete property") end a[rk] = nil end
  if type(rk) == "number" then
    if rawget(o, NOEXT) then return false end
    if rk < rawget(o, "length") then rawset(o, HOLEY, true) rawset(o, rk, nil) end
    return true
  end
  if m.fun and (rk == "name" or rk == "length") then rawset(o, rk == "name" and NAME or LEN, nil) end
  delkey(o, rk)
  rawset(o, rk, nil)
  return true
end
-- defines a property from a descriptor {value,get,set,writable,enumerable,configurable}
function R.define(o, k, d)
  local m = getmetatable(o)
  if m.proxy then return m.define(o, k, d) end
  k = m.arr and index(k) or propkey(k)
  local exists, v, a, e = R.getown(o, k)
  if rawget(o, NOEXT) and not exists then return false end
  if a and a.nc then
    -- non-configurable: only repeating what is already there, or changing a writable value, is allowed
    if d.configurable or d.enumerable ~= nil and (not d.enumerable) ~= (not e) then return false end
    if a.get or a.set and a.ro == nil then return not d.hasValue and d.writable == nil and (not d.get or d.get == a.get) and (not d.set or d.set == a.set) end
    if d.get or d.set then return false end
    if not a.ro then
      if d.hasValue then a.value = d.value end
      if d.writable == false then a.ro, a.set = true, nil end
      return true
    end
    return not d.writable and (not d.hasValue or d.value == a.value or d.value ~= d.value and a.value ~= a.value)
  end
  local w, c = d.writable, d.configurable
  if w == nil then if a then w = not a.ro else w = exists end end
  if d.enumerable ~= nil then e = d.enumerable elseif not exists then e = false end
  if c == nil then c = exists and not a or (a and not a.nc) or false end
  if d.get or d.set or (a and (a.get or a.set) and d.value == nil and d.writable == nil) then
    R.slow(o)
    local acc = rawget(o, ACC) or {}
    rawset(o, ACC, acc)
    a = {get = d.get or (a and a.get), set = d.set or (a and a.set), ne = not e, nc = not c}
    if type(k) == "number" then
      if k >= rawget(o, "length") then rawset(o, "length", k + 1) end
    else addkey(o, k) end
    acc[k] = a
    rawset(o, k, nil)
    return true
  end
  local val = d.value
  if val == nil and d.hasValue ~= true then val = v end
  local acc = rawget(o, ACC)
  if acc then acc[k] = nil end
  if w and c then
    if type(k) == "number" then o[k] = val rawset(o, k, val)
    else
      addkey(o, k)
      rawset(o, k, val)
      local ne = rawget(o, NE)
      if e then if ne then ne[k] = nil end
      else ne = ne or {} ne[k] = true rawset(o, NE, ne) end
    end
  else
    -- read-only or non-configurable: becomes an accessor without a setter
    R.slow(o)
    acc = acc or {}
    rawset(o, ACC, acc)
    acc[k] = {value = val, ro = not w, ne = not e, nc = not c}
    if w then acc[k].set = FN(function(_, x) acc[k].value = x end) end
    if type(k) == "number" then
      if k >= rawget(o, "length") then rawset(o, "length", k + 1) end
    else addkey(o, k) end
    rawset(o, k, nil)
  end
  return true
end

function R.INSTOF(v, f)
  if type(f) ~= "table" then typeError("Right-hand side of 'instanceof' is not callable") end
  local h = f[R.symHasInstance]
  if h and h ~= R.defaultHasInstance then return R.T(call(h, f, v)) end
  if not rawget(f, true) then typeError("Right-hand side of 'instanceof' is not callable") end
  if rawget(f, R.BOUND) then f = rawget(f, R.BOUND) end
  if type(v) ~= "table" or v == NULL then return false end
  local p = f.prototype
  local q = protoOf(v)
  while q do if q == p then return true end q = protoOf(q) end
  return false
end

---------------------------------------------------------------- operadores
local MAXSTR = 8 * 1024 * 1024
local function CAT(a, b)
  if type(a) ~= "string" then a = TOS(TOPRIM(a)) end
  if type(b) ~= "string" then b = TOS(TOPRIM(b)) end
  if #a + #b > MAXSTR then R.throw("RangeError", "Invalid string length") end
  return a .. b
end
R.CAT = CAT
function R.ADD(a, b)
  if type(a) == "number" and type(b) == "number" then return a + b end
  a, b = TOPRIM(a), TOPRIM(b)
  if type(a) == "string" or type(b) == "string" then return CAT(a, b) end
  if isbig(a) or isbig(b) then return R.big("+", a, b) end
  return TN(a) + TN(b)
end
-- primitive operands; the third value says whether either one is a BigInt
local function operands(a, b)
  a, b = TOPRIM(a, "number"), TOPRIM(b, "number")
  if isbig(a) or isbig(b) then return a, b, true end
  return TN(a), TN(b)
end
function R.SUB(a, b)
  if type(a) == "number" and type(b) == "number" then return a - b end
  local x, y, big = operands(a, b) if big then return R.big("-", x, y) end return x - y
end
function R.MUL(a, b)
  if type(a) == "number" and type(b) == "number" then return a * b end
  local x, y, big = operands(a, b) if big then return R.big("*", x, y) end return x * y
end
function R.DIV(a, b)
  if type(a) == "number" and type(b) == "number" then return a / b end
  local x, y, big = operands(a, b) if big then return R.big("/", x, y) end return x / y
end
function R.MOD(a, b)
  if type(a) ~= "number" or type(b) ~= "number" then
    local big
    a, b, big = operands(a, b)
    if big then return R.big("%", a, b) end
  end
  if b == INF or b == -INF then return (a == INF or a == -INF) and NAN or a end
  local r = fmod(a, b)
  if r == 0 and (a < 0 or 1 / a < 0) then return NZ end
  return r
end
function R.POW(a, b)
  local big
  a, b, big = operands(a, b)
  if big then return R.big("**", a, b) end
  if b ~= b or ((a == 1 or a == -1) and (b == INF or b == -INF)) then return NAN end
  return a ^ b
end
-- ToNumeric, for ++ and --
function R.NUMERIC(v) v = TOPRIM(v, "number") if isbig(v) then return v end return TN(v) end
-- unary plus must reject BigInt instead of converting it
function R.PLUS(v)
  local n = R.NUMERIC(v)
  if isbig(n) then typeError("Cannot convert a BigInt value to a number") end
  return n
end
function R.NEG(a)
  a = R.NUMERIC(a)
  if isbig(a) then return -a end
  if a == 0 then return 1 / a > 0 and NZ or 0 end
  return -a
end
local function less(a, b)
  a, b = TOPRIM(a, "number"), TOPRIM(b, "number")
  if type(a) == "string" and type(b) == "string" then return a < b end
  if isbig(a) or isbig(b) then local c = R.bigcmp(a, b) if c == nil then return nil end return c < 0 end
  a, b = TN(a), TN(b)
  if a ~= a or b ~= b then return nil end
  return a < b
end
-- two numbers or two strings compare as in Lua (NaN gives false in all four)
function R.LT(a, b) local t = type(a) if t == type(b) and (t == "number" or t == "string") then return a < b end return less(a, b) == true end
function R.GT(a, b) local t = type(a) if t == type(b) and (t == "number" or t == "string") then return a > b end return less(b, a) == true end
function R.LE(a, b) local t = type(a) if t == type(b) and (t == "number" or t == "string") then return a <= b end return less(b, a) == false end
function R.GE(a, b) local t = type(a) if t == type(b) and (t == "number" or t == "string") then return a >= b end return less(a, b) == false end
local function EQ(a, b)
  if a == b then return true end
  if a == nil or a == NULL then return b == nil or b == NULL end
  if b == nil or b == NULL then return false end
  local x, y = type(a), type(b)
  if x == y then return false end
  if isbig(a) or isbig(b) then
    if x == "boolean" or y == "boolean" or x == "table" and not isbig(a) or y == "table" and not isbig(b) then
      return EQ(x == "boolean" and (a and 1 or 0) or TOPRIM(a), y == "boolean" and (b and 1 or 0) or TOPRIM(b))
    end
    return R.bigcmp(a, b) == 0
  end
  if x == "boolean" then return EQ(a and 1 or 0, b) end
  if y == "boolean" then return EQ(a, b and 1 or 0) end
  if x == "number" and y == "string" then return a == TN(b) end
  if x == "string" and y == "number" then return TN(a) == b end
  if x == "table" then return EQ(TOPRIM(a), b) end
  if y == "table" then return EQ(a, TOPRIM(b)) end
  return false
end
R.EQ = EQ
function R.NUL(v) return v == nil or v == NULL end
local B = bit32
local function int(v)
  if type(v) ~= "number" then v = TN(v) end
  if v ~= v or v == INF or v == -INF then return 0 end
  return (v < 0 and -floor(-v) or floor(v)) % 4294967296
end
local function signed(r) r = r % 4294967296 if r >= 2147483648 then return r - 4294967296 end return r end
R.toUint, R.toInt = int, function(v) return signed(int(v)) end
-- fast path for integers (masks and "|0"): in the game every extra call costs
local function bitop(f, op)
  return function(a, b)
    if type(a) ~= "number" or a % 1 ~= 0 then
      if isbig(a) then return R.big(op, a, b) end
      a = int(a)
    else a = a % 4294967296 end
    if type(b) ~= "number" or b % 1 ~= 0 then
      if isbig(b) then return R.big(op, a, b) end
      b = int(b)
    else b = b % 4294967296 end
    local r = f(a, b) % 4294967296
    if r >= 2147483648 then return r - 4294967296 end
    return r
  end
end
R.BAND, R.BXOR = bitop(B.band, "&"), bitop(B.bxor, "^")
local bor = bitop(B.bor, "|")
function R.BOR(a, b)
  if b == 0 and type(a) == "number" and a % 1 == 0 and a >= -2147483648 and a < 2147483648 then return a end
  return bor(a, b)
end
-- the "finite integer" test (a % 1 == 0) skips int(); NaN and Infinity do not pass
local bnot, lshift, rshift, arshift = B.bnot, B.lshift, B.rshift, B.arshift
function R.BNOT(a)
  if type(a) ~= "number" or a % 1 ~= 0 then if isbig(a) then return R.big("~", a, a) end a = int(a) end
  local r = bnot(a % 4294967296) % 4294967296
  if r >= 2147483648 then return r - 4294967296 end
  return r
end
function R.SHL(a, b)
  if type(a) ~= "number" or a % 1 ~= 0 then if isbig(a) then return R.big("<<", a, b) end a = int(a) end
  if type(b) ~= "number" or b % 1 ~= 0 then if isbig(b) then return R.big("<<", a, b) end b = int(b) end
  local r = lshift(a % 4294967296, b % 32) % 4294967296
  if r >= 2147483648 then return r - 4294967296 end
  return r
end
function R.SHR(a, b)
  if type(a) ~= "number" or a % 1 ~= 0 then if isbig(a) then return R.big(">>", a, b) end a = int(a) end
  if type(b) ~= "number" or b % 1 ~= 0 then if isbig(b) then return R.big(">>", a, b) end b = int(b) end
  local r = arshift(a % 4294967296, b % 32) % 4294967296
  if r >= 2147483648 then return r - 4294967296 end
  return r
end
function R.USHR(a, b)
  if type(a) ~= "number" or a % 1 ~= 0 then if isbig(a) then return R.big(">>>", a, b) end a = int(a) end
  if type(b) ~= "number" or b % 1 ~= 0 then if isbig(b) then return R.big(">>>", a, b) end b = int(b) end
  return rshift(a % 4294967296, b % 32) % 4294967296
end

---------------------------------------------------------------- literals
-- "{constructor: undefined}" must read undefined, not the inherited Object (Preact depends on this)
function R.ownUndefined(o)
  local function put(this, v) R.define(this, "constructor", {value = v, hasValue = true, writable = true, enumerable = true, configurable = true}) end
  R.define(o, "constructor", {get = FN(function() end, "constructor", 0), set = FN(put, "constructor", 1), enumerable = true, configurable = true})
  return o
end
function R.LIT(s, t)
  t[false] = s
  local o = setmetatable(t, R.objectMT)
  if s.has.constructor and rawget(o, "constructor") == nil then return R.ownUndefined(o) end
  return o
end
function R.SHAPE(keys)
  local t = {}
  for i = 1, #keys do addkey(t, keys[i]) end
  return rawget(t, false) or EMPTY
end
function R.OBJ() return setmetatable({}, R.objectMT) end
function R.ARR(t) return setmetatable(t, R.arrayMT) end
function R.newarr(list, n)
  local a = {length = n or #list}
  for i = 1, a.length do a[i - 1] = list[i] end
  return setmetatable(a, R.arrayMT)
end

---------------------------------------------------------------- iteration
local function iterError(v) typeError(R.inspect(v) .. " is not iterable") end
-- returns a Lua iterator: for i, v in ITER(x)
function R.ITER(x)
  if type(x) == "string" then
    local i, n = 0, #x
    return function() i = i + 1 if i <= n then return i, sub(x, i, i) end end
  end
  if type(x) ~= "table" or x == NULL then iterError(x) end
  local f = x[R.symIterator]
  local m = getmetatable(x)
  if f == R.arrayValues and m.arr then
    local i = -1
    return function() i = i + 1 if i < rawget(x, "length") then return i + 1, x[i] end end
  end
  if type(f) ~= "table" or not rawget(f, true) then iterError(x) end
  local it = f[true](x)
  if type(it) ~= "table" then typeError("Result of the Symbol.iterator method is not an object") end
  local nx, i, done = it.next, 0, false
  return function()
    if done then return nil end
    local r = call(nx, it)
    if type(r) ~= "table" then typeError("Iterator result is not an object") end
    if r.done and R.T(r.done) then done = true return nil end
    i = i + 1
    return i, r.value
  end, it
end
-- {n=} list for spread/destructuring
function R.LIST() return {n = 0} end
function R.APP(l, ...) local n = l.n for i = 1, select("#", ...) do l[n + i] = (select(i, ...)) end l.n = n + select("#", ...) return l end
function R.SPREAD(l, x)
  local n = l.n
  for _, v in R.ITER(x) do
    n = n + 1
    l[n] = v
    if n > 1000000 then R.throw("RangeError", "Invalid array length") end
  end
  l.n = n
  return l
end
function R.UNP(l) if l.n > 7000 then R.throw("RangeError", "Too many arguments") end return unpack(l, 1, l.n) end
function R.LARR(l) return R.newarr(l, l.n) end
function R.PACK(...) return R.newarr({...}, select("#", ...)) end
function R.ARGS(...) return R.newarr({...}, select("#", ...)) end
-- first n values of an iterable; all: every value
function R.TAKE(x, n, all)
  if x == nil or x == NULL then iterError(x) end
  local l = {n = 0}
  if n > 0 or all then
    for _, v in R.ITER(x) do
      l.n = l.n + 1
      l[l.n] = v
      if not all and l.n >= n then break end
    end
  end
  return l
end
function R.REST(l, from)
  local t = {}
  for i = from, l.n do t[i - from + 1] = l[i] end
  return R.newarr(t, l.n >= from and l.n - from + 1 or 0)
end
function R.REQ(v)
  if v == nil or v == NULL then typeError("Cannot destructure '" .. TOS(v) .. "' as it is undefined or null") end
  return v
end
-- copies own enumerable properties (object spread and rest)
function R.COPY(to, from, skip)
  if from == nil or from == NULL then return to end
  if type(from) == "string" then
    for i = 1, #from do to[tostring(i - 1)] = sub(from, i, i) end
    return to
  end
  if type(from) ~= "table" then return to end
  for _, list in ipairs{ownKeys(from), ownKeys(from, false, true)} do
    for i = 1, #list do
      local k = list[i]
      if not (skip and skip[k]) then R.define(to, k, {value = G(from, k), hasValue = true, writable = true, enumerable = true, configurable = true}) end
    end
  end
  return to
end
-- true when no prototype on the chain has an enumerable key
local function bareChain(o)
  while o do
    if getmetatable(o).proxy or rawget(o, ACC) then return false end
    local s = rawget(o, false)
    if s then
      local ne = rawget(o, NE)
      if not ne then return false end
      for i = 1, s.n do local k = s[i] if k and not ne[k] then return false end end
    end
    o = protoOf(o)
  end
  return true
end
local function none() end
-- a plain object enumerates its shape, which only ever grows by switching to another table
-- (dictionary shapes excepted): the same shape at a step means nothing was deleted
local function shapeKeys(o)
  local m = getmetatable(o)
  if m.arr or m.fun or m.proxy or m.getown or rawget(o, ACC) or rawget(o, NE) then return nil end
  local s = rawget(o, false)
  if s and (s.dict or s.int) or not bareChain(protoOf(o)) then return nil end
  if not s then return none end
  local i = 0
  return function()
    while true do
      i = i + 1
      local k = s[i]
      if k == nil then return nil end
      if type(k) == "string" and (rawget(o, false) == s or R.HAS(o, k)) then return i, k end
    end
  end
end
function R.FORIN(x)
  if x == nil or x == NULL then return none end
  if type(x) == "string" then x = R.toObject(x) end
  if type(x) == "table" then local f = shapeKeys(x) if f then return f end end
  local keys, seen, o = {}, {}, x
  while type(o) == "table" do
    for _, k in ipairs(ownKeys(o)) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end
    for _, k in ipairs(ownKeys(o, true)) do seen[k] = true end
    o = protoOf(o)
  end
  local i = 0
  return function()
    while true do
      i = i + 1
      local k = keys[i]
      if k == nil then return nil end
      if R.HAS(x, k) then return i, k end
    end
  end
end

---------------------------------------------------------------- new and classes
local function isobj(v) return type(v) == "table" and v ~= NULL and not getmetatable(v).sym and not isbig(v) end
R.isobj = isobj
-- constructs f with new.target nt
function R.construct(f, nt, ...)
  if type(f) ~= "table" or not rawget(f, true) then typeError(R.newName(f) .. " is not a constructor") end
  local c = rawget(f, CT)
  if c then return c(nt, ...) end
  local b = rawget(f, R.BOUND)
  if b then
    local args = R.APP({n = 0}, unpack(rawget(f, R.BARGS), 1, rawget(f, R.BARGS).n))
    R.APP(args, ...)
    return R.construct(b, nt == f and b or nt, unpack(args, 1, args.n))
  end
  if rawget(f, NT) then typeError((rawget(f, NAME) or "function") .. " is not a constructor") end
  local p = nt.prototype
  local o = R.newobj(isobj(p) and p or R.ObjectProto)
  R.newing, R.newt = o, nt -- read back by R.NTGT (new.target in a plain function)
  local r = f[true](o, ...)
  if isobj(r) then return r end
  return o
end
function R.NTGT(this)
  if this ~= nil and this == R.newing then R.newing = nil return R.newt end
end
function R.newName(f)
  local c, n = R.curline()
  local _, _, code = R.jsline(c, n or 0)
  local args = code and code:match("NEW(%b())")
  -- only the first argument
  local x = args and (args:sub(2, -2):match("^[%w_]*%b()") or args:match("^%(([^,%)]+)"))
  return x and pretty(x, c, n, 0) or R.inspect(f)
end
function R.NEW(f, ...)
  local c = type(f) == "table" and rawget(f, CT)
  if c then return c(f, ...) end
  return R.construct(f, f, ...)
end
function R.CREATE(nt)
  local p = nt.prototype
  return R.newobj(isobj(p) and p or R.ObjectProto)
end
-- creates the class; ctor(nt, ...) returns the object
function R.CLASS(parent, ctor, name, len)
  local protoParent, fparent = R.ObjectProto, nil
  if parent ~= false then
    if parent == NULL then protoParent = nil
    else
      if type(parent) ~= "table" or not rawget(parent, true) then typeError("Class extends value is not a constructor or null") end
      protoParent, fparent = parent.prototype, parent
    end
  end
  local f = FN(function() typeError("Class constructor " .. name .. " cannot be invoked without 'new'") end, name, len)
  rawset(f, R.ISCLASS, true)
  rawset(f, CT, ctor)
  local p = R.newobj(protoParent)
  R.hidden(p, "constructor", f)
  R.hidden(f, "prototype", p)
  if fparent then R.setproto(f, fparent) end
  return f, p
end
function R.SUPER(f, nt, ...)
  local parent = protoOf(f)
  if parent == FunctionProto then typeError("Super constructor null is not a constructor") end
  return R.construct(parent, nt, ...)
end
function R.CRET(v, this) if isobj(v) then return v end return this end
function R.METH(o, k, f, kind)
  k = propkey(k)
  if kind == "get" or kind == "set" then R.define(o, k, {[kind] = f, enumerable = false, configurable = true})
  else R.hidden(o, k, f) end
end
-- object literal method (enumerable)
function R.ACCESSOR(o, k, f, kind) R.define(o, propkey(k), {[kind] = f, enumerable = true, configurable = true}) end
function R.DEFF(o, k, v)
  R.define(o, k, {value = v, hasValue = true, writable = true, enumerable = true, configurable = true})
end
function R.SUPG(home, k, this)
  local p = protoOf(home)
  while p do
    local ok, v, a = R.getown(p, k)
    if ok then if a and a.get then return call(a.get, this) end return v end
    p = protoOf(p)
  end
end
function R.PSET(o, k, v)
  if type(o) ~= "table" then typeError("Cannot write private member") end
  rawset(o, k, v)
  return v
end
function R.PIN(k, o) return type(o) == "table" and rawget(o, k) ~= nil end
function R.PGET(o, k)
  if type(o) ~= "table" then typeError("Cannot read private member from an object whose class did not declare it") end
  return rawget(o, k)
end
function R.CONSTERR() typeError("Assignment to constant variable.") end
end
