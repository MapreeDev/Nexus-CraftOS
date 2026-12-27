-- standard library, part 2: console, Promise, timers, RegExp, Date, Reflect/Proxy, typed arrays.
-- Installs into R.global; uses the object model of core.lua (lib.lua loads first).
return function(R)
local type, tostring, tonumber, pairs, ipairs, select, pcall, error = type, tostring, tonumber, pairs, ipairs, select, pcall, error
local floor, huge, min, max = math.floor, math.huge, math.min, math.max
local sub, byte, char, find, format = string.sub, string.byte, string.char, string.find, string.format
local getmetatable, setmetatable, rawget, rawset = getmetatable, setmetatable, rawget, rawset
local concat, sort, remove, co = table.concat, table.sort, table.remove, coroutine
local unpack = table.unpack or unpack
local NULL, HOST, NAN = R.NULL, R.HOST, R.NAN
local G, S, TOS, TN, T, FN, hidden, newobj, call, isfn, isobj = R.G, R.S, R.TOS, R.TN, R.T, R.FN, R.hidden, R.newobj, R.call, R.isfn, R.isobj
local global = R.global

local function method(o, name, len, f) local fn = FN(f, name, len) hidden(o, name, fn) return fn end
local function getter(o, name, f) R.define(o, name, {get = FN(f, name, 0), enumerable = false, configurable = true}) end
local function obj() return newobj(R.ObjectProto) end
local function arr(t, n) return R.newarr(t, n or #t) end
local function plain(t) local o = obj() for i = 1, #t, 2 do S(o, t[i], t[i + 1]) end return o end
local function host(o) return type(o) == "table" and rawget(o, HOST) or nil end
-- constructor: new -> ctor(nt, ...); direct call -> plainCall(this, ...)
local function class(name, len, ctor, plainCall)
  local proto = obj()
  local f = FN(plainCall or function() R.typeError("Constructor " .. name .. " requires 'new'") end, name, len)
  rawset(f, R.CT, ctor)
  hidden(f, "prototype", proto)
  hidden(proto, "constructor", f)
  hidden(global, name, f)
  return f, proto
end
local function create(nt, proto)
  local p = nt.prototype
  return newobj(isobj(p) and p or proto)
end

---------------------------------------------------------------- console
R.logs = R.logs or {}
local function emit(level, text)
  if R.log then return R.log(level, text) end
  local l = R.logs
  l[#l + 1] = text
  if #l > 200 then remove(l, 1) end
end
local function show(v)
  if type(v) == "string" then return v end
  if v == 0 and 1 / v < 0 then return "-0" end
  local ok, s = pcall(function()
    -- error: show the stack instead of "object"
    if type(v) == "table" and v ~= NULL and R.HAS(v, "stack") then return R.TOS(v.name) .. ": " .. R.TOS(v.message) .. "\n" .. R.TOS(v.stack) end
    return R.inspect(v)
  end)
  return ok and s or tostring(v)
end
local indent = ""
local function formatArgs(...)
  local n, out, i = select("#", ...), {}, 1
  local a = {...}
  if n > 1 and type(a[1]) == "string" and a[1]:find("%", 1, true) then
    i = 2
    out[1] = a[1]:gsub("%%([sdifoOjc%%])", function(c)
      if c == "%" then return "%" end
      if i > n then return "%" .. c end
      local v = a[i] i = i + 1
      if c == "c" then return "" end
      if c == "d" or c == "i" then
        local x = type(v) == "table" and NAN or TN(v)
        if c == "i" and x == x then x = x < 0 and -floor(-x) or floor(x) end
        return R.numstr(x)
      end
      if c == "f" then return R.numstr(TN(v)) end
      return show(v)
    end)
  end
  for j = i, n do out[#out + 1] = show(a[j]) end
  return concat(out, " ")
end
local console = obj()
hidden(global, "console", console)
for _, level in ipairs{"log", "warn", "error", "info", "debug", "trace"} do
  method(console, level, 0, function(_, ...)
    local text = formatArgs(...)
    if indent ~= "" then text = indent .. text:gsub("\n", "\n" .. indent) end
    emit(level, text)
  end)
end
method(console, "group", 0, function(_, ...) if select("#", ...) > 0 then emit("log", indent .. formatArgs(...)) end indent = indent .. "  " end)
method(console, "groupEnd", 0, function() indent = sub(indent, 3) end)

local function report(e, prefix)
  if R.uncaught then return R.uncaught(e) end -- the host decides (on Node, it exits)
  local v = R.CATCH(e)
  local s = type(v) == "table" and v ~= NULL and rawget(v, "stack") or show(v)
  emit("error", (prefix or "Uncaught ") .. tostring(s))
end
-- calls a user callback without letting its error crash the program
local function guard(f, ...)
  local ok, e = pcall(f, ...)
  if ok then return end
  if not R.catchable(e) then error(e, 0) end
  report(e)
end

---------------------------------------------------------------- microtasks and Promise
local queue, head, tail, rejected = {}, 1, 0, {}
local function enqueue(f) tail = tail + 1 queue[tail] = f end
function R.jobs()
  local n = 0
  while head <= tail do
    local f = queue[head]
    queue[head] = nil
    head = head + 1
    guard(f)
    n = n + 1
    if n > 100000 then emit("error", "too many microtasks; stopped") break end
  end
  if head > tail then head, tail = 1, 0 end
  local r = rejected
  rejected = {}
  for _, s in ipairs(r) do if not s.handled then report(setmetatable({v = s.v}, R.EXC), "Uncaught (in promise) ") end end
end

local PromiseProto, Promise
local function settle(s, state, v)
  if s.state then return end
  s.state, s.v = state, v
  local cbs = s.cbs
  s.cbs = nil
  for i = 1, #cbs do local c = cbs[i] enqueue(function() c(state, v) end) end
  if state == 2 and not s.handled then rejected[#rejected + 1] = s end
end
local function subscribe(p, cb)
  local s = rawget(p, HOST)
  s.handled = true
  if s.state then enqueue(function() cb(s.state, s.v) end)
  else s.cbs[#s.cbs + 1] = cb end
end
local function resolvers(p)
  local s, done = rawget(p, HOST), false
  local resolve, reject
  local function res(v)
    if v == p then return settle(s, 2, R.mkerr("TypeError", "Chaining cycle detected for promise")) end
    if type(v) == "table" and v ~= NULL then
      local ok, th = pcall(G, v, "then")
      if not ok then return settle(s, 2, R.CATCH(th)) end
      if isfn(th) then
        enqueue(function()
          local r, j = resolvers(p)
          local k, e = pcall(call, th, v, FN(function(_, x) r(x) end), FN(function(_, x) j(x) end))
          if not k then j(R.CATCH(e)) end
        end)
        return
      end
    end
    settle(s, 1, v)
  end
  function resolve(v) if not done then done = true res(v) end end
  function reject(v) if not done then done = true settle(s, 2, v) end end
  return resolve, reject
end
local function newPromise(o)
  o = o or newobj(PromiseProto)
  rawset(o, HOST, {cbs = {}, kind = "Promise"})
  return o
end
local function resolved(v)
  if type(v) == "table" and v ~= NULL then local s = rawget(v, HOST) if s and s.kind == "Promise" then return v end end
  local p = newPromise()
  resolvers(p)(v)
  return p
end
local function rejectedP(v)
  local p = newPromise()
  settle(rawget(p, HOST), 2, v)
  return p
end
local function thenDo(p, onF, onR)
  local q = newPromise()
  local res, rej = resolvers(q)
  subscribe(p, function(state, v)
    local h
    if state == 1 then h = onF else h = onR end
    if not isfn(h) then if state == 1 then res(v) else rej(v) end return end
    local ok, r = pcall(call, h, nil, v)
    if ok then res(r) elseif R.catchable(r) then rej(R.CATCH(r)) else error(r, 0) end
  end)
  return q
end
R.newPromise, R.resolve, R.reject, R.then_ = newPromise, resolved, rejectedP, thenDo
-- pwrap: creates a promise and returns resolve/reject to Lua
function R.deferred() local p = newPromise() return p, resolvers(p) end

-- async/await via coroutine: R.async(body, ...) -> Promise; inside, R.await(v)
local AWAIT = {}
function R.async(f, ...)
  local p = newPromise()
  local res, rej = resolvers(p)
  local th = co.create(f)
  local function step(...)
    local r = {co.resume(th, ...)}
    if not r[1] then
      if not R.catchable(r[2]) then error(r[2], 0) end
      return rej(R.CATCH(r[2]))
    end
    if co.status(th) == "dead" then return res(r[2]) end
    if r[2] == AWAIT then
      local v = r[3]
      -- a primitive needs no wrapper promise: the same single microtask resumes the body
      if type(v) ~= "table" or v == NULL then enqueue(function() step(true, v) end)
      else subscribe(resolved(v), function(state, x) step(state == 1, x) end) end
    else step(co.yield(unpack(r, 2))) end -- foreign yield (os.pullEvent etc.)
  end
  step(...)
  return p
end
function R.await(v)
  local ok, x = co.yield(AWAIT, v)
  if ok then return x end
  error(setmetatable({v = x}, R.EXC), 0)
end

Promise, PromiseProto = class("Promise", 1, function(nt, ex)
  if not isfn(ex) then R.typeError("Promise resolver is not a function") end
  local p = newPromise(create(nt, PromiseProto))
  local res, rej = resolvers(p)
  local ok, e = pcall(call, ex, nil, FN(function(_, v) res(v) end), FN(function(_, v) rej(v) end))
  if not ok then if not R.catchable(e) then error(e, 0) end rej(R.CATCH(e)) end
  return p
end)
method(PromiseProto, "then", 2, function(this, a, b) return thenDo(this, a, b) end)
method(PromiseProto, "catch", 1, function(this, b) return thenDo(this, nil, b) end)
method(PromiseProto, "finally", 1, function(this, f)
  if not isfn(f) then return thenDo(this) end
  local function after(ok)
    return FN(function(_, v)
      return thenDo(resolved(call(f, nil)), FN(function() if ok then return v end return R.THROWV(v) end))
    end)
  end
  return thenDo(this, after(true), after(false))
end)
function R.THROWV(v) error(setmetatable({v = v}, R.EXC), 0) end
method(Promise, "resolve", 1, function(_, v) return resolved(v) end)
method(Promise, "reject", 1, function(_, v) return rejectedP(v) end)
method(Promise, "withResolvers", 0, function()
  local p = newPromise()
  local res, rej = resolvers(p)
  return plain{"promise", p, "resolve", FN(function(_, v) res(v) end), "reject", FN(function(_, v) rej(v) end)}
end)
local function combinator(name, each, empty)
  method(Promise, name, 1, function(_, list)
    local p = newPromise()
    local res, rej = resolvers(p)
    local ok, e = pcall(function()
      local out, n, left = {}, 0, 0
      for i, v in R.ITER(list) do
        n, left = i, left + 1
        subscribe(resolved(v), function(state, x)
          each(state, x, i, out, res, rej, function() left = left - 1 return left == 0 end, function() return n end)
        end)
      end
      if n == 0 and empty then empty(res, rej) end
    end)
    if not ok then rej(R.CATCH(e)) end
    return p
  end)
end
combinator("all", function(state, x, i, out, res, rej, last, n)
  if state == 2 then return rej(x) end
  out[i] = x
  if last() then res(arr(out, n())) end
end, function(res) res(arr({}, 0)) end)
combinator("allSettled", function(state, x, i, out, res, _, last, n)
  out[i] = plain{"status", state == 1 and "fulfilled" or "rejected", state == 1 and "value" or "reason", x}
  if last() then res(arr(out, n())) end
end, function(res) res(arr({}, 0)) end)
combinator("race", function(state, x, _, _, res, rej) if state == 1 then res(x) else rej(x) end end)
local function aggregate(out, n)
  local e = R.mkerr("AggregateError", "All promises were rejected")
  hidden(e, "errors", arr(out, n))
  return e
end
combinator("any", function(state, x, i, out, res, rej, last, n)
  if state == 1 then return res(x) end
  out[i] = x
  if last() then rej(aggregate(out, n())) end
end, function(_, rej) rej(aggregate({}, 0)) end)
method(global, "queueMicrotask", 1, function(_, f) enqueue(function() call(f, nil) end) end)

---------------------------------------------------------------- timers
R.now = R.now or function()
  if os.epoch then return os.epoch("utc") end
  return os.time() * 1000
end
local timers, nextId, seq = {}, 1, 0
local function addTimer(f, ms, rep, args)
  ms = ms == nil and 0 or TN(ms)
  if not (ms >= 0) then ms = 0 end
  local id = nextId
  nextId, seq = id + 1, seq + 1
  timers[id] = {f = f, at = R.now() + ms, rep = rep and max(ms, 1), args = args, seq = seq, id = id}
  return id
end
local function clear(_, id) if id ~= nil then timers[id] = nil end end
method(global, "setTimeout", 2, function(_, f, ms, ...) return addTimer(f, ms, false, {n = select("#", ...), ...}) end)
method(global, "setInterval", 2, function(_, f, ms, ...) return addTimer(f, ms, true, {n = select("#", ...), ...}) end)
method(global, "requestAnimationFrame", 1, function(_, f) local id = addTimer(f, 16, false) timers[id].raf = true return id end)
method(global, "clearTimeout", 1, clear)
method(global, "clearInterval", 1, clear)
method(global, "cancelAnimationFrame", 1, clear)
local start = R.now()
function R.nextTimer()
  if head <= tail then return 0 end
  local m
  for _, t in pairs(timers) do if not m or t.at < m then m = t.at end end
  return m and max(0, m - R.now())
end
function R.runTimers()
  R.jobs()
  local now, due = R.now(), {}
  for _, t in pairs(timers) do if t.at <= now then due[#due + 1] = t end end
  sort(due, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.seq < b.seq end)
  for _, t in ipairs(due) do
    if timers[t.id] == t then
      if t.rep then seq = seq + 1 t.at, t.seq = now + t.rep, seq else timers[t.id] = nil end
      if isfn(t.f) then
        if t.raf then guard(call, t.f, nil, now - start)
        else guard(call, t.f, nil, unpack(t.args, 1, t.args.n)) end
      end
      R.jobs()
    end
  end
  return #due
end

---------------------------------------------------------------- RegExp: engine
local LIMIT = 2000000
local steps, beat = 0, 0
local function step()
  steps, beat = steps + 1, beat + 1
  if beat > 4000 then beat = 0 R.pulse() end
  if steps > LIMIT then R.throw("RangeError", "Regular expression too complex") end
end
local function isWord(b) return b and (b == 95 or (b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122)) end
local CLASS = {
  d = function(b) return b >= 48 and b <= 57 end,
  w = isWord,
  s = function(b) return b == 32 or (b >= 9 and b <= 13) or b == 160 end,
}
for _, k in ipairs{"d", "w", "s"} do local f = CLASS[k] CLASS[k:upper()] = function(b) return not f(b) end end
local ESC = {n = 10, t = 9, r = 13, f = 12, v = 11, ["0"] = 0}
-- \uXXXX: returns the letter as it appears on the page (one byte) and the original code
local function letter(c)
  local s = R.latin(c)
  return #s == 1 and s or "?", c
end

-- \p{...}: only what exists in Latin-1
local PROP = {}
local function prop(names, f) for k in names:gmatch("%S+") do PROP[k] = f end end
prop("White_Space space", CLASS.s)
prop("Pattern_White_Space", function(b) return b == 32 or b >= 9 and b <= 13 or b == 133 end)
local function sign(b) return b >= 33 and b <= 47 or b >= 58 and b <= 64 or b >= 91 and b <= 94 or b == 96 or b >= 123 and b <= 126 end
prop("Pattern_Syntax Pat_Syn", function(b)
  return sign(b) or b >= 145 and b <= 148 or b >= 161 and b <= 167 or b == 169 or b == 171 or b == 172 or b == 174 or b == 176 or b == 177 or b == 182 or b == 187 or b == 191 or b == 215 or b == 247
end)
local SYM = {[36] = true, [43] = true, [60] = true, [61] = true, [62] = true, [94] = true, [96] = true, [124] = true, [126] = true}
prop("S Symbol", function(b) return SYM[b] or b >= 162 and b <= 166 or b == 168 or b == 169 or b == 172 or b >= 174 and b <= 177 or b == 180 or b == 184 or b == 215 or b == 247 or false end)
prop("P Punctuation punct", function(b) return (sign(b) or b == 95) and not SYM[b] or b >= 145 and b <= 148 or b == 161 or b == 167 or b == 171 or b == 182 or b == 183 or b == 187 or b == 191 end)
prop("Alphabetic Alpha ID_Start XID_Start IDS", function(b) return b >= 65 and b <= 90 or b >= 97 and b <= 122 or b == 170 or b == 181 or b == 186 or b >= 192 and b ~= 215 and b ~= 247 end)
prop("ID_Continue XID_Continue IDC", function(b) return PROP.ID_Start(b) or b >= 48 and b <= 57 or b == 95 or b == 183 end)
prop("M Mark Mn Extended_Pictographic Emoji_Presentation Emoji_Modifier Script=Han Script=Hiragana Script=Katakana Script=Hangul Script=Arabic Script=Hebrew Script=Cyrillic Script=Thai", function() return false end)
prop("L Letter Script=Latin", PROP.ID_Start)
prop("Lu Uppercase_Letter Uppercase", function(b) return b >= 65 and b <= 90 or b >= 192 and b <= 222 and b ~= 215 end)
prop("Ll Lowercase_Letter Lowercase", function(b) return b >= 97 and b <= 122 or b == 181 or b >= 223 and b ~= 247 end)
prop("N Nd Number Decimal_Number", CLASS.d)
prop("Any", function() return true end)
prop("ASCII", function(b) return b < 128 end)
local function compile(src, flags)
  local icase, multi, dotall = find(flags, "i"), find(flags, "m"), find(flags, "s")
  local p, ncap, names, backnames = 1, 0, {}, {}
  local function bad(msg) R.throw("SyntaxError", "Invalid regular expression: /" .. src .. "/: " .. msg) end
  local function peek() return sub(src, p, p) end
  local function eat(s) if sub(src, p, p + #s - 1) == s then p = p + #s return true end end
  -- node: m(s, i, c, k) -> end or nil
  local function single(test) -- one byte
    return {one = test, m = function(s, i, c, k)
      local b = byte(s, i)
      if b and test(b) then return k(i + 1) end
    end}
  end
  local function fold(b)
    if icase then
      if b >= 65 and b <= 90 then return b + 32 end
      if b >= 97 and b <= 122 then return b - 32 end
    end
    return b
  end
  local function lit(str)
    if #str == 1 then local a = byte(str) local o = fold(a) return single(function(b) return b == a or b == o end) end
    local n, low = #str, icase and str:lower() or str
    local a = byte(str)
    local o = fold(a)
    return {first = function(b) return b == a or b == o end, m = function(s, i, c, k)
      local x = sub(s, i, i + n - 1)
      if icase then x = x:lower() end
      if x == low then return k(i + n) end
    end}
  end
  local function hex(n)
    local h = sub(src, p, p + n - 1)
    if #h == n and not h:find("%X") then p = p + n return tonumber(h, 16) end
  end
  -- escape shared by class and atom: returns a predicate or a string
  local function escape()
    local ch = peek()
    p = p + 1
    if ch == "" then bad("\\ at end of pattern") end
    if CLASS[ch] then return CLASS[ch] end
    if ch == "x" then local v = hex(2) if v then return char(v), v end return "x" end
    if ch == "u" then
      if eat("{") then local h = src:match("^(%x+)}", p) if h then p = p + #h + 1 return letter(tonumber(h, 16)) end end
      local v = hex(4)
      if v then return letter(v) end
      return "u"
    end
    if (ch == "p" or ch == "P") and eat("{") then
      local name = src:match("^([^}]*)}", p) or bad("invalid property")
      p = p + #name + 1
      local f
      f = PROP[name:gsub("^General_Category=", ""):gsub("^gc=", ""):gsub("^sc=", "Script=")] or bad("unsupported property")
      if ch == "P" then local g = f f = function(b) return not g(b) end end
      return f
    end
    if ch == "c" then local x = peek() p = p + 1 return char(byte(x) % 32) end
    if ESC[ch] then return char(ESC[ch]) end
    return ch
  end
  local function charclass()
    local neg = eat("^")
    local set, preds = {}, {}
    local function item()
      if eat("\\") then
        if eat("b") then return "\8" end
        return escape()
      end
      local ch = peek() p = p + 1
      return ch
    end
    while peek() ~= "]" do
      if peek() == "" then bad("unterminated character class") end
      local a, ca = item()
      if type(a) == "function" then preds[#preds + 1] = a
      elseif peek() == "-" and sub(src, p + 1, p + 1) ~= "]" and sub(src, p + 1, p + 1) ~= "" then
        p = p + 1
        local b, cb = item()
        if type(b) == "function" then preds[#preds + 1] = b set[byte(a)] = true set[45] = true
        else
          ca, cb = ca or byte(a), cb or byte(b)
          if cb < ca then bad("range out of order") end
          for x = ca, min(cb, 255) do set[x] = true end
          -- above Latin-1 only the letters the page stores outside ASCII count (curly quotes)
          for x = max(ca, 0x2010), min(cb, 0x2040) do local l = R.latin(x) if #l == 1 and byte(l) >= 128 then set[byte(l)] = true end end
        end
      else for j = 1, #a do set[byte(a, j)] = true end end
    end
    p = p + 1
    local function has(b)
      if set[b] then return true end
      for i = 1, #preds do if preds[i](b) then return true end end
      return false
    end
    return single(function(b)
      local r = has(b) or (icase and has(fold(b))) or false
      if neg then return not r end
      return r
    end)
  end
  local function seq(list)
    if #list == 1 then return list[1] end
    local m = function(s, i, c, k) return k(i) end
    for j = #list, 1, -1 do
      local a, rest = list[j].m, m
      m = function(s, i, c, k) return a(s, i, c, function(e) return rest(s, e, c, k) end) end
    end
    local head = list[1]
    return {m = m, first = head and (head.one or head.first)}
  end
  local disjunction
  local function look(body, ahead, neg)
    local m = body.m
    return {m = function(s, i, c, k)
      local saved = {unpack(c, 1, ncap * 2)}
      local found
      if ahead then found = m(s, i, c, function(e) return e end)
      else
        for j = i, 1, -1 do
          if m(s, j, c, function(e) if e == i then return e end end) then found = true break end
        end
      end
      if neg then if found then found = false else found = true end end
      if found then
        local r = k(i)
        if r then return r end
      end
      for n = 1, ncap * 2 do c[n] = saved[n] end
    end}
  end
  local function atom()
    local ch = peek()
    p = p + 1
    if ch == "." then return single(function(b) return dotall or (b ~= 10 and b ~= 13) end) end
    if ch == "^" then return {assert = true, m = function(s, i, c, k) if i == 1 or (multi and byte(s, i - 1) == 10) then return k(i) end end} end
    if ch == "$" then return {assert = true, m = function(s, i, c, k) if i == #s + 1 or (multi and byte(s, i) == 10) then return k(i) end end} end
    if ch == "[" then return charclass() end
    if ch == "(" then
      local node
      if eat("?:") then node = disjunction()
      elseif eat("?=") then node = look(disjunction(), true, false)
      elseif eat("?!") then node = look(disjunction(), true, true)
      elseif eat("?<=") then node = look(disjunction(), false, false)
      elseif eat("?<!") then node = look(disjunction(), false, true)
      else
        local name
        if eat("?<") then name = src:match("^([^>]*)>", p) or bad("invalid group name") p = p + #name + 1
        elseif peek() == "?" then bad("invalid group") end
        ncap = ncap + 1
        local n = ncap
        if name then names[#names + 1] = name names[name] = n end
        local body = disjunction().m
        node = {m = function(s, i, c, k)
          return body(s, i, c, function(e)
            local a, b = c[n * 2 - 1], c[n * 2]
            c[n * 2 - 1], c[n * 2] = i, e
            local r = k(e)
            if not r then c[n * 2 - 1], c[n * 2] = a, b end
            return r
          end)
        end}
      end
      if not eat(")") then bad("unterminated group") end
      return node
    end
    if ch == "*" or ch == "+" or ch == "?" then bad("nothing to repeat") end
    if ch == "\\" then
      if eat("b") or eat("B") then
        local neg = sub(src, p - 1, p - 1) == "B"
        return {assert = true, m = function(s, i, c, k)
          local at = (not not isWord(byte(s, i - 1 > 0 and i - 1 or #s + 1))) ~= (not not isWord(byte(s, i)))
          if at ~= neg then return k(i) end
        end}
      end
      local ref = src:match("^[1-9]%d*", p)
      local name = not ref and src:match("^k<([^>]*)>", p)
      if ref or name then
        p = p + (ref and #ref or #name + 3)
        local n = tonumber(ref)
        if name then backnames[#backnames + 1] = name end
        return {m = function(s, i, c, k)
          local g = n or names[name]
          local a, b = c[g * 2 - 1], c[g * 2]
          if not a then return k(i) end
          local x, y = sub(s, a, b - 1), sub(s, i, i + b - a - 1)
          if x == y or (icase and x:lower() == y:lower()) then return k(i + b - a) end
        end}
      end
      local e = escape()
      if type(e) == "function" then return single(e) end
      return lit(e)
    end
    local b = byte(ch)
    if b >= 192 then local rest = src:match("^[\128-\191]+", p) or "" p = p + #rest return lit(ch .. rest) end
    return lit(ch)
  end
  local function repeated(a, lo, hi, lazy, first, last)
    if a.one then -- one byte: no recursion per repetition
      local test = a.one
      return {m = function(s, i, c, k)
        local n = 0
        if lazy then
          while true do
            step()
            if n >= lo then local r = k(i + n) if r then return r end end
            local b = byte(s, i + n)
            if n >= hi or not b or not test(b) then return end
            n = n + 1
          end
        end
        while n < hi do local b = byte(s, i + n) if not b or not test(b) then break end n = n + 1 end
        for j = n, lo, -1 do
          step()
          local r = k(i + j)
          if r then return r end
        end
      end}
    end
    local m = a.m
    return {m = function(s, i, c, k)
      local function try(n, at)
        step()
        local function more()
          local saved
          if last >= first then
            saved = {}
            for g = first * 2 - 1, last * 2 do saved[g] = c[g] c[g] = nil end
          end
          local r = m(s, at, c, function(e)
            if e == at and n >= lo then return nil end
            return try(n + 1, e)
          end)
          if not r and saved then for g = first * 2 - 1, last * 2 do c[g] = saved[g] end end
          return r
        end
        if n < lo then return more() end
        if n >= hi then return k(at) end
        if lazy then return k(at) or more() end
        return more() or k(at)
      end
      return try(0, i)
    end}
  end
  local function term()
    local first = ncap + 1
    local a = atom()
    local lo, hi
    if eat("*") then lo, hi = 0, huge elseif eat("+") then lo, hi = 1, huge elseif eat("?") then lo, hi = 0, 1
    else
      local x, comma, y, e = src:match("^{(%d+)(,?)(%d*)}()", p)
      if x then
        p = e
        lo = tonumber(x)
        if comma == "" then hi = lo elseif y == "" then hi = huge else hi = tonumber(y) end
      end
    end
    if not lo then return a end
    if a.assert then bad("nothing to repeat") end
    return repeated(a, lo, hi, eat("?"), first, ncap)
  end
  function disjunction()
    local alts = {}
    repeat
      local list = {}
      while p <= #src and peek() ~= "|" and peek() ~= ")" do list[#list + 1] = term() end
      alts[#alts + 1] = seq(list)
    until not eat("|")
    if #alts == 1 then
      -- a new node: a group must not inherit "assert" or "one" from its only term
      local a = alts[1]
      return {m = a.m, first = a.one or a.first}
    end
    return {m = function(s, i, c, k)
      for j = 1, #alts do
        step()
        local r = alts[j].m(s, i, c, k)
        if r then return r end
      end
    end}
  end
  local tree = disjunction()
  -- start positions that cannot match: all but the first under ^, and those not holding a mandatory first byte
  local root, first = tree.m, tree.one or tree.first
  local anchored = not multi and sub(src, 1, 1) == "^" and not find(src, "|", 1, true)
  if p <= #src then bad("unmatched ')'") end
  for _, n in ipairs(backnames) do if not names[n] then bad("invalid named reference") end end
  local function done(e) return e end
  -- matches in s from i (1-based); returns start, end (exclusive), captures
  local function exec(s, i, sticky)
    steps = 0
    for at = i, (sticky or anchored) and i or #s + 1 do
      beat = beat + 1
      if beat > 4000 then beat = 0 R.pulse() end
      local b = first and byte(s, at)
      if not first or b and first(b) then
        local c = {}
        local e = root(s, at, c, done)
        if e then return at, e, c end
      end
    end
  end
  return exec, ncap, names
end

---------------------------------------------------------------- RegExp: objects
local RegExpProto, RegExp
local cache = {}
local function makeRegex(source, flags, proto)
  flags = flags or ""
  if flags:find("[^dgimsuvy]") then R.throw("SyntaxError", "Invalid flags supplied to RegExp constructor '" .. flags .. "'") end
  local key = flags .. "/" .. source
  local c = cache[key]
  if not c then c = {compile(source, flags)} cache[key] = c end
  local o = newobj(proto or RegExpProto)
  rawset(o, HOST, {kind = "RegExp", exec = c[1], ncap = c[2], names = c[3], source = source == "" and "(?:)" or source, flags = flags,
    global = find(flags, "g") ~= nil, sticky = find(flags, "y") ~= nil})
  hidden(o, "lastIndex", 0)
  return o
end
R.regex = makeRegex
function R.RX(source, flags) return makeRegex(source, flags) end
local function isRegex(v) local h = host(v) return h and h.kind == "RegExp" and h or nil end
local function capture(s, c, n) if c[n * 2 - 1] then return sub(s, c[n * 2 - 1], c[n * 2] - 1) end end
local function result(h, s, a, e, c)
  local t = {[0] = sub(s, a, e - 1)}
  for n = 1, h.ncap do t[n] = capture(s, c, n) end
  t.length = h.ncap + 1
  local m = R.ARR(t)
  S(m, "index", a - 1)
  S(m, "input", s)
  local groups
  if h.names[1] then
    groups = obj()
    for _, name in ipairs(h.names) do S(groups, name, t[h.names[name]]) end
  end
  S(m, "groups", groups)
  return m
end
-- exec honoring lastIndex
local function run(re, s)
  local h = isRegex(re) or R.typeError("Receiver is not a RegExp")
  local moves = h.global or h.sticky
  local i = moves and floor(TN(G(re, "lastIndex")) or 0) or 0
  if i ~= i then i = 0 end
  if i > #s then if moves then S(re, "lastIndex", 0) end return nil end
  local a, e, c = h.exec(s, i + 1, h.sticky)
  if not a then if moves then S(re, "lastIndex", 0) end return nil end
  if moves then S(re, "lastIndex", e - 1) end
  return a, e, c, h
end
RegExp, RegExpProto = class("RegExp", 2, function(nt, src, flags)
  local h = isRegex(src)
  if h then src, flags = h.source, flags == nil and h.flags or flags end
  local p = nt.prototype
  return makeRegex(src == nil and "" or TOS(src), flags == nil and "" or TOS(flags), isobj(p) and p or RegExpProto)
end, function(_, src, flags)
  if flags == nil and isRegex(src) then return src end
  return R.construct(RegExp, RegExp, src, flags)
end)
method(RegExpProto, "exec", 1, function(this, s)
  s = TOS(s)
  local a, e, c, h = run(this, s)
  if not a then return NULL end
  return result(h, s, a, e, c)
end)
method(RegExpProto, "test", 1, function(this, s) return run(this, TOS(s)) ~= nil end)
method(RegExpProto, "toString", 0, function(this) return "/" .. TOS(G(this, "source")) .. "/" .. TOS(G(this, "flags")) end)
for name, flag in pairs{global = "g", ignoreCase = "i", multiline = "m", dotAll = "s", unicode = "u", sticky = "y"} do
  getter(RegExpProto, name, function(this) local h = isRegex(this) if h then return find(h.flags, flag) ~= nil end end)
end
getter(RegExpProto, "source", function(this) local h = isRegex(this) return h and h.source or "(?:)" end)
getter(RegExpProto, "flags", function(this) local h = isRegex(this) return h and h.flags or "" end)

---------------------------------------------------------------- String with regex
local SP = R.StringProto
local function str(this)
  if this == nil or this == NULL then R.typeError("String.prototype method called on null or undefined") end
  return TOS(this)
end
local function toRegex(v, flags)
  if isRegex(v) then return v end
  return makeRegex(v == nil and "" or TOS(v), flags)
end
-- all occurrences {a, e, c} of a global regex
local function allMatches(h, s, from)
  local out, i = {}, from or 1
  while i <= #s + 1 do
    local a, e, c = h.exec(s, i, h.sticky)
    if not a then break end
    out[#out + 1] = {a, e, c}
    if e == a then i = e + 1 else i = e end
    if #out > 100000 then break end
  end
  return out
end
method(SP, "match", 1, function(this, re)
  local s = str(this)
  re = toRegex(re)
  local h = isRegex(re)
  if not h.global then
    local a, e, c = run(re, s)
    if not a then return NULL end
    return result(h, s, a, e, c)
  end
  local t = {}
  for i, m in ipairs(allMatches(h, s)) do t[i] = sub(s, m[1], m[2] - 1) end
  S(re, "lastIndex", 0)
  if #t == 0 then return NULL end
  return arr(t)
end)
method(SP, "matchAll", 1, function(this, re)
  local s = str(this)
  local h = isRegex(re)
  if h and not h.global then R.typeError("String.prototype.matchAll called with a non-global RegExp argument") end
  h = h or isRegex(makeRegex(TOS(re), "g"))
  local t = {}
  for i, m in ipairs(allMatches(h, s)) do t[i] = result(h, s, m[1], m[2], m[3]) end
  local a = arr(t)
  return call(G(a, R.symIterator), a)
end)
method(SP, "search", 1, function(this, re)
  local a = isRegex(toRegex(re)).exec(str(this), 1)
  return a and a - 1 or -1
end)
local function expand(tok, s, a, e, caps, ncap, names)
  local k = sub(tok, 2, 2)
  if k == "$" then return "$" end
  if k == "&" then return sub(s, a, e - 1) end
  if k == "`" then return sub(s, 1, a - 1) end
  if k == "'" then return sub(s, e) end
  local name = tok:match("^%$<([^>]*)>$")
  if name and names and names[1] then return names[name] and caps[names[name]] or "" end
  local n = tonumber(sub(tok, 2))
  if n and n >= 1 and n <= ncap then return caps[n] or "" end
  return tok
end
local function replacer(all)
  return function(this, pat, rep)
    local s = str(this)
    local h = isRegex(pat)
    local matches, ncap, names = {}, 0, nil
    if h then
      if all and not h.global then R.typeError("replaceAll must be called with a global RegExp") end
      ncap, names = h.ncap, h.names
      if h.global then matches = allMatches(h, s)
      else local a, e, c = run(pat, s) if a then matches[1] = {a, e, c} end end
    else
      local needle, i = TOS(pat), 1
      while i <= #s + 1 do
        local a, b = find(s, needle, i, true)
        if not a then break end
        matches[#matches + 1] = {a, b + 1, {}}
        if not all then break end
        i = b >= a and b + 1 or a + 1
      end
    end
    local fn = isfn(rep)
    if not fn then rep = TOS(rep) end
    local out, last = {}, 1
    for _, m in ipairs(matches) do
      local a, e, c = m[1], m[2], m[3]
      local caps = {}
      for n = 1, ncap do caps[n] = capture(s, c, n) end
      out[#out + 1] = sub(s, last, a - 1)
      if fn then
        local args, n = {sub(s, a, e - 1)}, 1
        for j = 1, ncap do n = n + 1 args[n] = caps[j] end
        args[n + 1], args[n + 2], n = a - 1, s, n + 2
        if names and names[1] then
          local g = obj()
          for _, name in ipairs(names) do S(g, name, caps[names[name]]) end
          n = n + 1 args[n] = g
        end
        out[#out + 1] = TOS(call(rep, nil, unpack(args, 1, n)))
      elseif find(rep, "$", 1, true) then
        -- expands one "$x" at a time
        local parts, j = {}, 1
        while true do
          local d = find(rep, "$", j, true)
          if not d then parts[#parts + 1] = sub(rep, j) break end
          parts[#parts + 1] = sub(rep, j, d - 1)
          local len = 2
          if find(rep, "^%$<[^>]*>", d) then len = select(2, find(rep, "^%$<[^>]*>", d)) - d + 1
          elseif find(rep, "^%$%d%d", d) and tonumber(sub(rep, d + 1, d + 2)) <= ncap then len = 3 end
          parts[#parts + 1] = expand(sub(rep, d, d + len - 1), s, a, e, caps, ncap, names)
          j = d + len
        end
        out[#out + 1] = concat(parts)
      else out[#out + 1] = rep end
      last = e
    end
    out[#out + 1] = sub(s, last)
    return concat(out)
  end
end
method(SP, "replace", 2, replacer(false))
method(SP, "replaceAll", 2, replacer(true))
method(SP, "split", 2, function(this, sep, limit)
  local s = str(this)
  local lim = limit == nil and huge or R.toUint(limit)
  local out, n = {}, 0
  local function push(v) if n < lim then n = n + 1 out[n] = v end end
  local h = isRegex(sep)
  if sep == nil then push(s)
  elseif h then
    if s == "" then
      local a = h.exec(s, 1, true)
      if not a then push(s) end
    else
      local last, i = 1, 1
      while i <= #s and n < lim do
        local a, e, c = h.exec(s, i, true)
        if a and e ~= last and e > a - 1 and not (e == a and a == last) then
          push(sub(s, last, a - 1))
          for j = 1, h.ncap do push(capture(s, c, j)) end
          last = e
          i = e > a and e or a + 1
        else i = i + 1 end
      end
      push(sub(s, last))
    end
  else
    sep = TOS(sep)
    if sep == "" then for i = 1, min(#s, lim) do push(sub(s, i, i)) end
    else
      local i = 1
      while true do
        local a, b = find(s, sep, i, true)
        if not a then break end
        push(sub(s, i, a - 1))
        i = b + 1
      end
      push(sub(s, i))
    end
  end
  return arr(out, n)
end)

---------------------------------------------------------------- Date
do
R.tz = R.tz or 0
local DAY = 86400000
local function days(y, m, d) -- m 1..12
  if m <= 2 then y = y - 1 end
  local era = floor(y / 400)
  local yoe = y - era * 400
  local doy = floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
  return era * 146097 + yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy - 719468
end
local function civil(z)
  z = z + 719468
  local era = floor(z / 146097)
  local doe = z - era * 146097
  local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
  local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
  local mp = floor((5 * doy + 2) / 153)
  local d = doy - floor((153 * mp + 2) / 5) + 1
  local m = mp < 10 and mp + 3 or mp - 9
  return yoe + era * 400 + (m <= 2 and 1 or 0), m, d
end
-- fields: year, month 0.., day, hour, min, sec, ms
local function split(t)
  local z = floor(t / DAY)
  local y, m, d = civil(z)
  local r = t - z * DAY
  return {y, m - 1, d, floor(r / 3600000), floor(r / 60000) % 60, floor(r / 1000) % 60, r % 1000}, (z + 4) % 7
end
local function join(f)
  for i = 1, 7 do
    local v = f[i]
    if v ~= v or v == huge or v == -huge then return NAN end
    f[i] = v < 0 and -floor(-v) or floor(v)
  end
  local y, m = f[1] + floor(f[2] / 12), f[2] % 12
  return (days(y, m + 1, 1) + f[3] - 1) * DAY + f[4] * 3600000 + f[5] * 60000 + f[6] * 1000 + f[7]
end
local function clip(t) if not (t >= -8.64e15 and t <= 8.64e15) then return NAN end return t < 0 and -floor(-t) or floor(t) end
R.splitTime = split
local function offset() return R.tz * 60000 end
local MONTHS = {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}
local WEEK = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"}
local function parse(s)
  local y, rest = s:match("^%s*(%d%d%d%d)(.-)%s*$")
  if y then
    local m, d, r = 1, 1, rest
    local x, t = r:match("^%-(%d%d)(.*)$")
    if x then m, r = tonumber(x), t x, t = r:match("^%-(%d%d)(.*)$") if x then d, r = tonumber(x), t end end
    local h, mi, sec, ms, zone, localtime = 0, 0, 0, 0, 0, false
    if r ~= "" then
      local a, b, t2 = r:match("^[T ](%d%d):(%d%d)(.*)$")
      if not a then return NAN end
      h, mi, r, localtime = tonumber(a), tonumber(b), t2, true
      local c, t3 = r:match("^:(%d%d)(.*)$")
      if c then sec, r = tonumber(c), t3 end
      local f, t4 = r:match("^%.(%d+)(.*)$")
      if f then ms, r = tonumber(sub(f .. "00", 1, 3)), t4 end
      if r == "Z" then localtime = false
      elseif r ~= "" then
        local sg, zh, zm = r:match("^([+-])(%d%d):?(%d%d)$")
        if not sg then return NAN end
        zone, localtime = (sg == "+" and 1 or -1) * (zh * 60 + zm) * 60000, false
      end
    end
    if m < 1 or m > 12 or d < 1 or d > 31 or h > 24 or mi > 59 or sec > 59 then return NAN end
    return join{y + 0, m - 1, d, h, mi, sec, ms} - (localtime and offset() or zone)
  end
  -- RFC 1123, Date#toString and "Month d, yyyy"
  s = s:gsub("%b()", ""):gsub("^%s*%a+,%s*", ""):gsub("^%s*%a%a%a%s+(%a%a%a)", "%1")
  local d, mon, yr, rest = s:match("^%s*(%d%d?)[ %-](%a+)[ %-](%d%d%d%d)(.*)$")
  if not d then mon, d, yr, rest = s:match("^%s*(%a+)%.? (%d%d?),? (%d%d%d%d)(.*)$") end
  if not d then return NAN end
  local h, mi, t = rest:match("^,?%s*(%d%d?):(%d%d)(.*)$")
  local sec, after = (t or ""):match("^:(%d%d)(.*)$")
  rest = (after or t or rest):match("^%s*(.-)%s*$")
  local zone = rest:gsub("^GMT", ""):gsub("^UTC", "")
  local sg, zh, zm = zone:match("^([+-])(%d%d):?(%d%d)$")
  if zone ~= "" and zone ~= "Z" and not sg then return NAN end
  local shift = rest == "" and offset() or sg and (sg == "-" and -1 or 1) * (zh * 60 + zm) * 60000 or 0
  for i = 1, 12 do
    if MONTHS[i] == mon:sub(1, 3) then return join{yr + 0, i - 1, d + 0, (h or 0) + 0, (mi or 0) + 0, (sec or 0) + 0, 0} - shift end
  end
  return NAN
end
local DateProto, DateF
local function dateString(this, t)
  if t ~= t then return "Invalid Date" end
  local f, wd = split(t + offset())
  return format("%s %s %02d %04d", WEEK[wd + 1], MONTHS[f[2] + 1], f[3], f[1])
end
local function timeString(t)
  local f = split(t + offset())
  local z = math.abs(R.tz)
  return format("%02d:%02d:%02d GMT%s%02d%02d", f[4], f[5], f[6], R.tz < 0 and "-" or "+", floor(z / 60), z % 60)
end
local function full(t) if t ~= t then return "Invalid Date" end return dateString(nil, t) .. " " .. timeString(t) end
local function fromFields(a)
  local f = {0, 0, 1, 0, 0, 0, 0}
  for i = 1, min(a.n, 7) do f[i] = TN(a[i]) end
  if f[1] >= 0 and f[1] <= 99 then f[1] = 1900 + floor(f[1]) end
  return join(f)
end
DateF, DateProto = class("Date", 7, function(nt, ...)
  local a = {n = select("#", ...), ...}
  local t
  if a.n == 0 then t = R.now()
  elseif a.n == 1 then
    local v = a[1]
    local h = host(v)
    if h and h.kind == "Date" then t = h.t
    else
      v = R.TOPRIM(v)
      t = type(v) == "string" and parse(v) or TN(v)
    end
  else t = fromFields(a) - offset() end
  local o = create(nt, DateProto)
  rawset(o, HOST, {kind = "Date", t = clip(t)})
  return o
end, function() return full(R.now()) end)
method(DateF, "now", 0, function() return R.now() end)
method(DateF, "parse", 1, function(_, s) return parse(TOS(s)) end)
method(DateF, "UTC", 7, function(_, ...) return fromFields{n = select("#", ...), ...} end)
local function time(this)
  local h = host(this)
  if not h or h.kind ~= "Date" then R.typeError("this is not a Date object.") end
  return h.t, h
end
local FIELDS = {"FullYear", "Month", "Date", "Hours", "Minutes", "Seconds", "Milliseconds"}
for i, name in ipairs(FIELDS) do
  for _, utc in ipairs{false, true} do
    local prefix = utc and "UTC" or ""
    method(DateProto, "get" .. prefix .. name, 0, function(this)
      local t = time(this)
      if t ~= t then return NAN end
      return split(t + (utc and 0 or offset()))[i]
    end)
    local arity = i <= 3 and 4 - i or 8 - i
    method(DateProto, "set" .. prefix .. name, arity, function(this, ...)
      local t, h = time(this)
      local off = utc and 0 or offset()
      if t ~= t then if i ~= 1 then return NAN end t = -off end
      local f = split(t + off)
      for j = 1, min(select("#", ...), arity) do f[i + j - 1] = TN((select(j, ...))) end
      h.t = clip(join(f) - off)
      return h.t
    end)
  end
end
method(DateProto, "getDay", 0, function(this) local t = time(this) if t ~= t then return NAN end local _, w = split(t + offset()) return w end)
method(DateProto, "getUTCDay", 0, function(this) local t = time(this) if t ~= t then return NAN end local _, w = split(t) return w end)
method(DateProto, "getTimezoneOffset", 0, function() return R.tz == 0 and 0 or -R.tz end)
method(DateProto, "getTime", 0, function(this) return (time(this)) end)
method(DateProto, "valueOf", 0, function(this) return (time(this)) end)
method(DateProto, "setTime", 1, function(this, v) local _, h = time(this) h.t = clip(TN(v)) return h.t end)
local function iso(this)
  local t = time(this)
  if t ~= t then R.throw("RangeError", "Invalid time value") end
  local f = split(t)
  return format("%04d-%02d-%02dT%02d:%02d:%02d.%03dZ", f[1], f[2] + 1, f[3], f[4], f[5], f[6], f[7])
end
method(DateProto, "toISOString", 0, iso)
method(DateProto, "toJSON", 1, function(this) local t = time(this) if t ~= t then return NULL end return iso(this) end)
method(DateProto, "toString", 0, function(this) return full((time(this))) end)
method(DateProto, "toDateString", 0, function(this) return dateString(this, (time(this))) end)
method(DateProto, "toTimeString", 0, function(this) local t = time(this) if t ~= t then return "Invalid Date" end return timeString(t) end)
method(DateProto, "toUTCString", 0, function(this)
  local t = time(this)
  if t ~= t then return "Invalid Date" end
  local f, w = split(t)
  return format("%s, %02d %s %04d %02d:%02d:%02d GMT", WEEK[w + 1], f[3], MONTHS[f[2] + 1], f[1], f[4], f[5], f[6])
end)
for name, need in pairs{toLocaleDateString = "date", toLocaleTimeString = "time", toLocaleString = "all"} do
  method(DateProto, name, 0, function(this, l, o) local t = time(this) if t ~= t then return "Invalid Date" end return R.intl().date(t, l, o, need) end)
end
if R.symToPrimitive then
  hidden(DateProto, R.symToPrimitive, FN(function(this, hint)
    if hint == "number" then return (time(this)) end
    return full((time(this)))
  end, "[Symbol.toPrimitive]", 1))
end
local perf = obj()
hidden(global, "performance", perf)
method(perf, "now", 0, function() return R.now() - start end)

end
---------------------------------------------------------------- eval, Iterator, WeakRef
do
local function nop() end
local function obj(t) local o = newobj(R.ObjectProto) for k, v in pairs(t or {}) do S(o, k, v) end return o end
local function arr(t) return R.newarr(t, #t) end
-- ===== indirect eval (always in the global scope) =====
method(global, "eval", 1, function(_, src)
  if type(src) ~= "string" then return src end
  local function try(code) local ok, f = pcall(R.compile, code, "eval") if ok then return f end return nil, f end
  -- eval value: the whole source as an expression, or what follows the last ";"
  local main
  if not src:find("^%s*{") and not src:find("^%s*function%f[%W]") then
    main = try("globalThis.__eval = (" .. src:gsub("[;%s]+$", "") .. "\n)")
  end
  if not main then
    local body = src:gsub("[;%s]+$", "")
    local head, tail = body:match("^(.*;)(.*)$")
    if head and not tail:find("^%s*[%a_$][%w_$]*%s*:") then main = try(head .. "\nglobalThis.__eval = (" .. tail .. "\n)") end
  end
  if not main then
    local err
    main, err = try(src)
    if not main then error(err, 0) end
  end
  R.DEL(global, "__eval")
  main()
  local v = G(global, "__eval")
  R.DEL(global, "__eval")
  return v
end)

-- ===== Iterator and helpers =====
local IP = R.IteratorProto
local Helper = newobj(IP)
local function stepper(it)
  if not R.isobj(it) then R.typeError("not an object") end
  local nx = G(it, "next")
  return function()
    local r = call(nx, it)
    if not R.isobj(r) then R.typeError("iterator result is not an object") end
    if R.T(G(r, "done")) then return true end
    return false, G(r, "value")
  end
end
local function close(it) local r = G(it, "return") if R.isfn(r) then call(r, it) end end
local function helper(src, pull)
  local o = newobj(Helper)
  local done = false
  method(o, "next", 0, function()
    if not done then
      local d, v = pull()
      if not d then return obj{value = v, done = false} end
      done = true
    end
    return obj{done = true}
  end)
  method(o, "return", 0, function() if not done then done = true close(src) end return obj{done = true} end)
  return o
end
local function checkfn(f, it) if not R.isfn(f) then close(it) R.typeError("argument is not a function") end end
local function lazily(name, make)
  method(IP, name, 1, function(this, f)
    local step = stepper(this)
    checkfn(f, this)
    return helper(this, make(step, f, this))
  end)
end
lazily("map", function(step, f)
  local i = -1
  return function() local d, v = step() if d then return true end i = i + 1 return false, call(f, nil, v, i) end
end)
lazily("filter", function(step, f)
  local i = -1
  return function()
    while true do
      local d, v = step()
      if d then return true end
      i = i + 1
      if R.T(call(f, nil, v, i)) then return false, v end
    end
  end
end)
lazily("flatMap", function(step, f)
  local i, inner = -1, nil
  return function()
    while true do
      if inner then
        local d, v = inner()
        if not d then return false, v end
        inner = nil
      end
      local d, v = step()
      if d then return true end
      i = i + 1
      local r = call(f, nil, v, i)
      local iter = R.isobj(r) and G(r, R.symIterator)
      inner = stepper(iter and call(iter, r) or r)
    end
  end
end)
local function limit(name, make)
  method(IP, name, 1, function(this, n)
    local step = stepper(this)
    local k = R.TN(n)
    if k ~= k or k < 0 then close(this) R.throw("RangeError", "limit must be a positive number") end
    return helper(this, make(step, math.floor(k), this))
  end)
end
limit("take", function(step, k, src)
  return function()
    if k <= 0 then close(src) return true end
    k = k - 1
    return step()
  end
end)
limit("drop", function(step, k)
  return function()
    while k > 0 do k = k - 1 if step() then return true end end
    return step()
  end
end)
method(IP, "toArray", 0, function(this)
  local step, out = stepper(this), {}
  while true do local d, v = step() if d then return arr(out) end out[#out + 1] = v end
end)
-- walks until test returns something
local function each(name, test, last)
  method(IP, name, 1, function(this, f)
    local step = stepper(this)
    checkfn(f, this)
    local i = 0
    while true do
      local d, v = step()
      if d then return last end
      local hit, r = test(call(f, nil, v, i), v)
      if hit then close(this) return r end
      i = i + 1
    end
  end)
end
each("forEach", nop, nil)
each("some", function(x) if R.T(x) then return true, true end end, false)
each("every", function(x) if not R.T(x) then return true, false end end, true)
each("find", function(x, v) if R.T(x) then return true, v end end, nil)
method(IP, "reduce", 1, function(this, f, ...)
  local step = stepper(this)
  checkfn(f, this)
  local acc, i = ..., 0
  if select("#", ...) == 0 then
    local d, v = step()
    if d then R.typeError("Reduce of empty iterator with no initial value") end
    acc, i = v, 1
  end
  while true do
    local d, v = step()
    if d then return acc end
    acc, i = call(f, nil, acc, v, i), i + 1
  end
end)
local Iterator = FN(function() R.typeError("Constructor Iterator requires 'new'") end, "Iterator", 0)
rawset(Iterator, R.CT, function(nt) return create(nt, IP) end)
hidden(Iterator, "prototype", IP)
method(Iterator, "from", 1, function(_, x)
  local f = (R.isobj(x) or type(x) == "string") and R.P(x, R.symIterator)
  local it = f and call(f, x) or x
  local p = R.protoOf(it)
  while p do if p == IP then return it end p = R.protoOf(p) end
  local step = stepper(it)
  return helper(it, step)
end)
hidden(global, "Iterator", Iterator)

-- no weak state in Lua: the reference is strong and the finalizer never runs (the spec allows it)
class("WeakRef", 1, function(nt, v)
  if not isobj(v) then R.typeError("WeakRef: invalid target") end
  local o = create(nt, R.ObjectProto)
  method(o, "deref", 0, function() return v end)
  return o
end)
local _, registry = class("FinalizationRegistry", 1, function(nt, f)
  if not isfn(f) then R.typeError("FinalizationRegistry: cleanup must be callable") end
  return create(nt, R.ObjectProto)
end)
method(registry, "register", 2, nop)
method(registry, "unregister", 1, function() return false end)
end

---------------------------------------------------------------- Reflect and Proxy
local function need(o) if not isobj(o) then R.typeError("Reflect method called on non-object") end return o end
local function descObj(v, a, e)
  if a and (a.get or a.set) and not a.ro then return plain{"get", a.get, "set", a.set, "enumerable", e, "configurable", not a.nc} end
  return plain{"value", v, "writable", not (a and a.ro), "enumerable", e, "configurable", not (a and a.nc)}
end
local function toDesc(d)
  local r = {}
  for _, k in ipairs{"value", "get", "set", "writable", "enumerable", "configurable"} do
    if R.HAS(d, k) then
      r[k] = G(d, k)
      if k == "value" then r.hasValue = true elseif k ~= "get" and k ~= "set" then r[k] = not not T(r[k]) end
    end
  end
  return r
end
local function listOf(a) local n = floor(TN(G(a, "length"))) local t = {} for i = 1, n do t[i] = G(a, i - 1) end return t, n end
local function allKeys(o)
  local r = R.ownKeys(o, true)
  if not getmetatable(o).proxy then
    local syms = R.ownKeys(o, true, true)
    for i = 1, #syms do r[#r + 1] = syms[i] end
  end
  return r
end
local Reflect = obj()
hidden(global, "Reflect", Reflect)
method(Reflect, "get", 2, function(_, o, k, recv)
  need(o)
  k = R.propkey(k)
  if recv ~= nil and recv ~= o then
    local p = o
    while p and not getmetatable(p).proxy do
      local ok, v, a = R.getown(p, k)
      if ok then if a and a.get then return call(a.get, recv) end return v end
      p = R.protoOf(p)
    end
  end
  return G(o, k)
end)
method(Reflect, "set", 3, function(_, o, k, v) need(o) return (pcall(S, o, k, v)) end)
method(Reflect, "has", 2, function(_, o, k) return R.HAS(need(o), k) end)
method(Reflect, "deleteProperty", 2, function(_, o, k) return R.DEL(need(o), k) end)
method(Reflect, "ownKeys", 1, function(_, o) return arr(allKeys(need(o))) end)
method(Reflect, "apply", 3, function(_, f, this, args) local t, n = listOf(args) return call(f, this, unpack(t, 1, n)) end)
method(Reflect, "construct", 2, function(_, f, args, nt) local t, n = listOf(args) return R.construct(f, nt or f, unpack(t, 1, n)) end)
method(Reflect, "getPrototypeOf", 1, function(_, o) return R.protoOf(need(o)) or NULL end)
method(Reflect, "setPrototypeOf", 2, function(_, o, p) return (pcall(R.setproto, need(o), p)) end)
method(Reflect, "defineProperty", 3, function(_, o, k, d) return R.define(need(o), k, toDesc(d)) ~= false end)
method(Reflect, "getOwnPropertyDescriptor", 2, function(_, o, k)
  local ok, v, a, e = R.getown(need(o), R.propkey(k))
  if ok then return descObj(v, a, e) end
end)

local function makeProxy(target, handler)
  if not isobj(target) or not isobj(handler) then R.typeError("Cannot create proxy with a non-object as target or handler") end
  local tm = getmetatable(target)
  local p = {}
  local function trap(name)
    local f = handler[name]
    if f ~= nil and f ~= NULL then return f end
  end
  local function key(k) if type(k) == "number" then return R.numstr(k) end return k end
  local m = {proxy = true, arr = tm.arr, proto = R.protoOf(target), fun = nil, target = target}
  m.__index = function(_, k)
    if type(k) == "table" and not (getmetatable(k) or {}).sym then return nil end
    if type(k) == "boolean" then return nil end
    local f = trap("get")
    if f then return call(f, handler, target, key(k), p) end
    return G(target, k)
  end
  m.__newindex = function(_, k, v)
    local f = trap("set")
    if f then
      if not T(call(f, handler, target, key(k), v, p)) then R.typeError("'set' on proxy: trap returned falsish for property '" .. tostring(k) .. "'") end
    else S(target, k, v) end
  end
  m.has = function(_, k)
    local f = trap("has")
    if f then return not not T(call(f, handler, target, k)) end
    return R.HAS(target, k)
  end
  m.del = function(_, k)
    local f = trap("deleteProperty")
    if f then return not not T(call(f, handler, target, k)) end
    return R.DEL(target, k)
  end
  m.getown = function(_, k)
    local f = trap("getOwnPropertyDescriptor")
    if f then
      local d = call(f, handler, target, key(k))
      if d == nil then return false end
      return true, G(d, "value"), nil, not not T(G(d, "enumerable"))
    end
    local ok, v, a, e = R.getown(target, k)
    if ok and trap("get") then return true, m.__index(p, k), nil, e end
    return ok, v, a, e
  end
  m.keys = function(_, all, syms)
    local f = trap("ownKeys")
    if not f then return R.ownKeys(target, all, syms) end
    local t, n = listOf(call(f, handler, target))
    local r = {}
    for i = 1, n do if (type(t[i]) == "table") == (syms or false) then r[#r + 1] = t[i] end end
    return r
  end
  m.define = function(_, k, d)
    local f = trap("defineProperty")
    if f then
      local o = obj()
      for _, n in ipairs{"value", "get", "set", "writable", "enumerable", "configurable"} do if d[n] ~= nil then S(o, n, d[n]) end end
      return not not T(call(f, handler, target, k, o))
    end
    return R.define(target, k, d)
  end
  setmetatable(p, m)
  if rawget(target, true) then
    rawset(p, true, function(this, ...)
      local f = trap("apply")
      if f then return call(f, handler, target, this, arr({...}, select("#", ...))) end
      return call(target, this, ...)
    end)
    rawset(p, R.CT, function(nt, ...)
      local f = trap("construct")
      if nt == p then nt = f and p or target end
      if f then
        local r = call(f, handler, target, arr({...}, select("#", ...)), nt)
        if not isobj(r) then R.typeError("proxy [[Construct]] must return an object") end
        return r
      end
      return R.construct(target, nt, ...)
    end)
  end
  return p
end
class("Proxy", 2, function(_, t, h) return makeProxy(t, h) end)
rawset(global.Proxy, "prototype", nil)

---------------------------------------------------------------- ArrayBuffer, typed arrays, DataView
do
local BufferProto, ArrayBufferF
local function newBuffer(n, proto)
  if not (n >= 0 and n <= 4194304) then R.throw("RangeError", "Array buffer allocation failed") end
  n = floor(n)
  local o = newobj(proto or BufferProto)
  local b = {}
  for i = 1, n do b[i] = 0 end
  rawset(o, HOST, {kind = "ArrayBuffer", b = b, n = n})
  hidden(o, "byteLength", n)
  return o
end
ArrayBufferF, BufferProto = class("ArrayBuffer", 1, function(nt, n)
  local p = nt.prototype
  return newBuffer(n == nil and 0 or TN(n), isobj(p) and p or BufferProto)
end)
local function relative(v, n, def)
  if v == nil then return def end
  v = TN(v)
  if v ~= v then v = 0 end
  if v < 0 then return max(0, n + floor(v)) end
  return min(n, floor(v))
end
method(BufferProto, "slice", 2, function(this, a, z)
  local h = host(this)
  a, z = relative(a, h.n, 0), relative(z, h.n, h.n)
  local o = newBuffer(max(0, z - a))
  local d = host(o).b
  for i = 1, z - a do d[i] = h.b[a + i] end
  return o
end)

local function floatBytes(v, ebits, mbits)
  local bias, sign = 2 ^ (ebits - 1) - 1, 0
  if v < 0 or (v == 0 and 1 / v < 0) then sign, v = 1, -v end
  local e, m
  if v ~= v then e, m = bias * 2 + 1, 2 ^ (mbits - 1)
  elseif v == huge then e, m = bias * 2 + 1, 0
  elseif v == 0 then e, m = 0, 0
  else
    local fr, ex = math.frexp(v)
    e = ex - 1 + bias
    if e <= 0 then m, e = floor(v / 2 ^ (1 - bias - mbits) + 0.5), 0
    else
      m = (fr * 2 - 1) * 2 ^ mbits
      local f = floor(m)
      if m - f > 0.5 or (m - f == 0.5 and f % 2 == 1) then f = f + 1 end
      m = f
      if m >= 2 ^ mbits then m, e = 0, e + 1 end
      if e >= bias * 2 + 1 then e, m = bias * 2 + 1, 0 end
    end
  end
  local out, n = {}, (1 + ebits + mbits) / 8
  for i = 1, n - 1 do
    if i <= floor(mbits / 8) then out[i] = m % 256 m = floor(m / 256) end
  end
  local low = 2 ^ (mbits % 8)
  out[n - 1] = m % low + (e % (256 / low)) * low
  out[n] = sign * 128 + floor(e / (256 / low))
  return out
end
local function bytesFloat(t, ebits, mbits)
  local n, low = #t, 2 ^ (mbits % 8)
  local bias = 2 ^ (ebits - 1) - 1
  local sign = t[n] >= 128 and -1 or 1
  local e = (t[n] % 128) * (256 / low) + floor(t[n - 1] / low)
  local m = t[n - 1] % low
  for i = n - 2, 1, -1 do m = m * 256 + t[i] end
  if e == bias * 2 + 1 then if m ~= 0 then return NAN end return sign * huge end
  if e == 0 then return sign * m * 2 ^ (1 - bias - mbits) end
  return sign * (1 + m / 2 ^ mbits) * 2 ^ (e - bias)
end
local function toByte8(v) v = TN(v) if not (v > 0) then return 0 end if v >= 255 then return 255 end local f = floor(v) if v - f > 0.5 or (v - f == 0.5 and f % 2 == 1) then f = f + 1 end return f end
-- type -> size, read (little-endian bytes), write (value)
local function intType(size, signed)
  local mod = 256 ^ size
  return {size = size,
    get = function(t) local v = 0 for i = size, 1, -1 do v = v * 256 + t[i] end if signed and v >= mod / 2 then v = v - mod end return v end,
    set = function(v)
      v = TN(v)
      if v ~= v or v == huge or v == -huge then v = 0 end
      v = (v < 0 and -floor(-v) or floor(v)) % mod
      local out = {}
      for i = 1, size do out[i] = v % 256 v = floor(v / 256) end
      return out
    end}
end
local function floatType(size, ebits, mbits)
  return {size = size, get = function(t) return bytesFloat(t, ebits, mbits) end, set = function(v) return floatBytes(TN(v), ebits, mbits) end}
end
local TYPES = {Int8 = intType(1, true), Uint8 = intType(1), Uint8Clamped = {size = 1, get = function(t) return t[1] end, set = function(v) return {toByte8(v)} end},
  Int16 = intType(2, true), Uint16 = intType(2), Int32 = intType(4, true), Uint32 = intType(4), Float32 = floatType(4, 8, 23), Float64 = floatType(8, 11, 52)}
local function load(b, at, ty) local t = {} for i = 1, ty.size do t[i] = b[at + i] end return ty.get(t) end
local function store(b, at, ty, v, big)
  local t = ty.set(v)
  for i = 1, ty.size do b[at + i] = t[big and ty.size - i + 1 or i] end
end

local TypedProto = obj()
local ArrayProto = R.ArrayProto
if ArrayProto then
  for _, n in ipairs{"join", "indexOf", "lastIndexOf", "includes", "find", "findIndex", "findLast", "findLastIndex", "forEach", "some", "every",
    "reduce", "reduceRight", "reverse", "at", "entries", "keys", "values", "toString"} do
    if ArrayProto[n] then hidden(TypedProto, n, ArrayProto[n]) end
  end
end
if R.symIterator and R.arrayValues then hidden(TypedProto, R.symIterator, R.arrayValues) end
local function view(proto, ty, bufobj, off, len)
  local b = host(bufobj).b
  local o = {[HOST] = {kind = "TypedArray", ty = ty, buf = bufobj, off = off, len = len}, length = len}
  -- unsigned bytes (Uint8Array and so Node's Buffer) are stored as they are read
  local byte8 = ty.size == 1 and ty ~= TYPES.Int8
  local function index(k)
    if type(k) == "number" then return k end
    if type(k) == "string" and find(k, "^%d+$") then return tonumber(k) end
  end
  return setmetatable(o, {proto = proto, getown = function(t, k)
    local i = index(k)
    if i and i < len then return true, t[i], nil, true end
    if k == "length" then return true, len, nil, false end
    return false
  end, __index = function(_, k)
    local i = index(k)
    if i then
      if i >= 0 and i < len and i % 1 == 0 then
        if byte8 then return b[off + i + 1] end
        return load(b, off + i * ty.size, ty)
      end
      return nil
    end
    -- prototype getters must receive the view, not the prototype
    local p = proto
    while p do
      local ok, v, a = R.getown(p, k)
      if ok then if a and a.get then return call(a.get, o) end return v end
      p = R.protoOf(p)
    end
  end, __newindex = function(t, k, v)
    local i = index(k)
    if i then
      if i >= 0 and i < len and i % 1 == 0 then
        -- a byte in range is stored as is by every one-byte type
        if ty.size == 1 and type(v) == "number" and v >= 0 and v < 256 and v % 1 == 0 then b[off + i + 1] = v
        else store(b, off + i * ty.size, ty, v) end
      end
      return
    end
    R.newkey(t, k, v)
  end})
end
local function typed(name, ty)
  local F, proto
  local function alloc(len, p)
    local bytes = len * ty.size
    local bo = newBuffer(bytes)
    return view(p or proto, ty, bo, 0, floor(len))
  end
  local function fromList(t, n, p)
    local o = alloc(n, p)
    for i = 1, n do o[i - 1] = t[i] end
    return o
  end
  F, proto = class(name, 3, function(nt, a, off, len)
    local p = nt.prototype
    p = isobj(p) and p or proto
    if type(a) ~= "table" or a == NULL then return alloc(a == nil and 0 or TN(a), p) end
    local h = host(a)
    if h and h.kind == "ArrayBuffer" then
      off = off == nil and 0 or TN(off)
      if off % ty.size ~= 0 then R.throw("RangeError", "start offset should be a multiple of " .. ty.size) end
      len = len == nil and (h.n - off) / ty.size or TN(len)
      if len < 0 or len % 1 ~= 0 or off + len * ty.size > h.n then R.throw("RangeError", "Invalid typed array length") end
      return view(p, ty, a, off, len)
    end
    if G(a, "length") ~= nil then local t, n = listOf(a) return fromList(t, n, p) end
    local t, n = {}, 0
    for _, v in R.ITER(a) do n = n + 1 t[n] = v end
    return fromList(t, n, p)
  end)
  R.setproto(proto, TypedProto)
  hidden(F, "BYTES_PER_ELEMENT", ty.size)
  hidden(proto, "BYTES_PER_ELEMENT", ty.size)
  method(F, "from", 1, function(_, src, fn)
    local t, n = {}, 0
    if type(src) == "table" and G(src, R.symIterator) == nil then t, n = listOf(src)
    else for _, v in R.ITER(src) do n = n + 1 t[n] = v end end
    if isfn(fn) then for i = 1, n do t[i] = call(fn, nil, t[i], i - 1) end end
    return fromList(t, n)
  end)
  method(F, "of", 0, function(_, ...) return fromList({...}, select("#", ...)) end)
  method(proto, "subarray", 2, function(this, a, z)
    local h = host(this)
    a, z = relative(a, h.len, 0), relative(z, h.len, h.len)
    return view(proto, ty, h.buf, h.off + a * ty.size, max(0, z - a))
  end)
  method(proto, "slice", 2, function(this, a, z)
    local len = host(this).len
    a, z = relative(a, len, 0), relative(z, len, len)
    local o = alloc(max(0, z - a))
    for i = 0, z - a - 1 do o[i] = this[a + i] end
    return o
  end)
  method(proto, "map", 1, function(this, fn, self)
    local len = host(this).len
    local o = alloc(len)
    for i = 0, len - 1 do o[i] = call(fn, self, this[i], i, this) end
    return o
  end)
  method(proto, "filter", 1, function(this, fn, self)
    local t, n = {}, 0
    for i = 0, host(this).len - 1 do local v = this[i] if T(call(fn, self, v, i, this)) then n = n + 1 t[n] = v end end
    return fromList(t, n)
  end)
end
for _, n in ipairs{"Int8", "Uint8", "Uint8Clamped", "Int16", "Uint16", "Int32", "Uint32", "Float32", "Float64"} do typed(n .. "Array", TYPES[n]) end
method(TypedProto, "fill", 1, function(this, v, a, z)
  local len = host(this).len
  for i = relative(a, len, 0), relative(z, len, len) - 1 do this[i] = v end
  return this
end)
method(TypedProto, "set", 1, function(this, src, off)
  -- a view of the same type keeps its bytes: copied without reading each element, backwards if they overlap
  local from, to = host(src), host(this)
  local same = from and from.kind == "TypedArray" and from.ty == to.ty
  local t, n
  if same then n = from.len else t, n = listOf(src) end
  off = off == nil and 0 or floor(TN(off))
  if off < 0 or off + n > to.len then R.throw("RangeError", "offset is out of bounds") end
  if same then
    local a, b = host(from.buf).b, host(to.buf).b
    local at, start, last, step = from.off, to.off + off * to.ty.size, n * to.ty.size, 1
    local first = 1
    if a == b and start > at then first, last, step = last, 1, -1 end
    for i = first, last, step do b[start + i] = a[at + i] end
    return
  end
  for i = 1, n do this[off + i - 1] = t[i] end
end)
method(TypedProto, "sort", 1, function(this, fn)
  local t, len = {}, host(this).len
  for i = 1, len do t[i] = this[i - 1] end
  sort(t, fn and function(a, b) return TN(call(fn, nil, a, b)) < 0 end or nil)
  for i = 1, len do this[i - 1] = t[i] end
  return this
end)
getter(TypedProto, "buffer", function(this) local h = host(this) return h and h.buf end)
getter(TypedProto, "byteLength", function(this) local h = host(this) return h and h.len * h.ty.size end)
getter(TypedProto, "byteOffset", function(this) local h = host(this) return h and h.off end)
method(ArrayBufferF, "isView", 1, function(_, v) local h = host(v) return h ~= nil and (h.kind == "TypedArray" or h.kind == "DataView") end)

local ViewProto, ViewF
ViewF, ViewProto = class("DataView", 1, function(nt, buf, off, len)
  local h = host(buf)
  if not h or h.kind ~= "ArrayBuffer" then R.typeError("First argument to DataView constructor must be an ArrayBuffer") end
  off = off == nil and 0 or TN(off)
  len = len == nil and h.n - off or TN(len)
  if off < 0 or len < 0 or off + len > h.n then R.throw("RangeError", "Start offset is outside the bounds of the buffer") end
  local o = create(nt, ViewProto)
  rawset(o, HOST, {kind = "DataView", b = h.b, off = off, len = len})
  hidden(o, "buffer", buf)
  hidden(o, "byteOffset", off)
  hidden(o, "byteLength", len)
  return o
end)
local function at(this, i, size)
  local h = host(this)
  i = TN(i)
  if i < 0 or i + size > h.len then R.throw("RangeError", "Offset is outside the bounds of the DataView") end
  return h.b, h.off + i
end
for _, n in ipairs{"Int8", "Uint8", "Int16", "Uint16", "Int32", "Uint32", "Float32", "Float64"} do
  local ty = TYPES[n]
  method(ViewProto, "get" .. n, 1, function(this, i, little)
    local b, o = at(this, i, ty.size)
    local t = {}
    for j = 1, ty.size do t[j] = b[o + (T(little) and j or ty.size - j + 1)] end
    return ty.get(t)
  end)
  method(ViewProto, "set" .. n, 2, function(this, i, v, little)
    local b, o = at(this, i, ty.size)
    store(b, o, ty, v, not T(little))
  end)
end

-- ===== text <-> UTF-8 bytes =====
-- code of each letter stored outside Latin-1: Windows-1252 and the game font's glyphs (see webnet.lua)
local CODE = {[128] = 0x20AC, [133] = 0x2026, [139] = 0x2039, [145] = 0x2018, [146] = 0x2019, [147] = 0x201C, [148] = 0x201D,
  [150] = 0x2013, [151] = 0x2014, [153] = 0x2122, [155] = 0x203A, [1] = 0x1F600, [3] = 0x2665, [4] = 0x1F539, [5] = 0x2663, [6] = 0x2660,
  [7] = 0x2022, [14] = 0x266A, [16] = 0x25B6, [17] = 0x25C0, [24] = 0x2191, [25] = 0x2193, [26] = 0x2192, [27] = 0x2190, [30] = 0x25B2, [31] = 0x25BC}
local SEQ = {}
for b = 1, 255 do
  local n = CODE[b] or b
  if n >= 0x10000 then SEQ[char(b)] = char(240 + floor(n / 262144), 128 + floor(n / 4096) % 64, 128 + floor(n / 64) % 64, 128 + n % 64)
  elseif n >= 0x800 then SEQ[char(b)] = char(224 + floor(n / 4096), 128 + floor(n / 64) % 64, 128 + n % 64)
  elseif n >= 128 then SEQ[char(b)] = char(192 + floor(n / 64), 128 + n % 64) end
end
local function utf8(s) return (s:gsub("[\1-\7\14\16\17\24-\27\30\31\128-\255]", SEQ)) end
local function text(s)
  if not s:find("[\128-\255]") then return s end
  return (s:gsub("[\194-\244][\128-\191]+", function(u)
    local a, b, c, d = byte(u, 1, 4)
    local want = a < 224 and 2 or a < 240 and 3 or 4
    if #u < want then return u end
    local n = want == 2 and (a - 192) * 64 + b - 128 or want == 3 and (a - 224) * 4096 + (b - 128) * 64 + c - 128
      or (a - 240) * 262144 + (b - 128) * 4096 + (c - 128) * 64 + d - 128
    return R.latin(n) .. sub(u, want + 1)
  end))
end
-- bytes move in blocks: a call per byte is what costs in the game
local BLOCK = 1024
local function pour(s)
  local o = R.construct(global.Uint8Array, global.Uint8Array, #s)
  local b = host(host(o).buf).b
  for at = 0, #s - 1, BLOCK do
    local block = {byte(s, at + 1, at + BLOCK)}
    for i = 1, #block do b[at + i] = block[i] end
  end
  return o
end
local function raw(a)
  local h, t = host(a), {}
  local b, off, n = h.b, h.off or 0, h.n
  if h.kind == "TypedArray" then b, n = host(h.buf).b, h.len * h.ty.size
  elseif h.kind == "DataView" then n = h.len end
  for at = off + 1, off + n, BLOCK do t[#t + 1] = char(unpack(b, at, min(at + BLOCK - 1, off + n))) end
  return concat(t)
end
-- for webapi.lua: bytes in a Lua string
R.bytes = {utf8 = utf8, text = text, pour = pour, raw = raw}
local _, EncProto = class("TextEncoder", 0, function(nt) return create(nt, obj()) end)
method(EncProto, "encode", 1, function(_, s) return pour(utf8(s == nil and "" or TOS(s))) end)
local _, DecProto = class("TextDecoder", 0, function(nt) return create(nt, obj()) end)
local half = setmetatable({}, {__mode = "k"}) -- letter split between two pieces ({stream: true})
method(DecProto, "decode", 1, function(this, a, o)
  local s = (half[this] or "") .. (a == nil and "" or raw(a))
  half[this] = nil
  if type(o) == "table" and T(o.stream) then
    local at, lead = s:match("()([\194-\244])[\128-\191]*$")
    if at then
      lead = byte(lead)
      if #s - at + 1 < (lead < 224 and 2 or lead < 240 and 3 or 4) then half[this], s = sub(s, at), sub(s, 1, at - 1) end
    end
  end
  return text(s)
end)
end
for _, n in ipairs{"Array", "Map", "Set", "RegExp", "Promise"} do
  getter(R.G(global, n), R.symSpecies, function(this) return this end)
end
end
