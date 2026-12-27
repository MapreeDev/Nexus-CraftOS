-- BigInt: an integer of any size. Each value is one unique object (the same number always gives
-- the same object), so ===, Map and switch work as they are; the digits live in a side table.
return function(R)
local getmetatable, setmetatable, tonumber, type = getmetatable, setmetatable, tonumber, type
local floor, format, sub = math.floor, string.format, string.sub
local TOPRIM, TN, throw = R.TOPRIM, R.TN, R.throw
local B = 10000000              -- base 1e7: the product of two fits exactly in a double
local MAXLIMBS = 3000           -- ~21k digits: a huge exponent must not freeze the computer

local data = setmetatable({}, {__mode = "k"})   -- object -> {neg, limbs from least to most significant}
local made = setmetatable({}, {__mode = "v"})   -- decimal text -> object
local proto = R.newobj(R.ObjectProto)
local meta = {__index = proto, __newindex = function() end, proto = proto, big = true}
meta.__tostring = function(v) return data[v].text end

local function trim(a) while #a > 0 and a[#a] == 0 do a[#a] = nil end return a end
local function new(neg, a)
  trim(a)
  if #a > MAXLIMBS then throw("RangeError", "Maximum BigInt size exceeded") end
  neg = neg and #a > 0
  local t = {neg and "-" or "", tostring(a[#a] or 0)}
  for i = #a - 1, 1, -1 do t[#t + 1] = format("%07d", a[i]) end
  local text = table.concat(t)
  local v = made[text]
  if not v then
    v = setmetatable({}, meta)
    data[v], made[text] = {neg = neg, a = a, text = text}, v
  end
  return v
end

---------------------------------------------------------------- unsigned arithmetic
local function cmp(a, b)
  if #a ~= #b then return #a < #b and -1 or 1 end
  for i = #a, 1, -1 do if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end end
  return 0
end
local function add(a, b)
  local r, c = {}, 0
  for i = 1, math.max(#a, #b) do
    local s = (a[i] or 0) + (b[i] or 0) + c
    c = s >= B and 1 or 0
    r[i] = s - c * B
  end
  if c > 0 then r[#r + 1] = c end
  return r
end
local function minus(a, b) -- a >= b
  local r, c = {}, 0
  for i = 1, #a do
    local s = a[i] - (b[i] or 0) - c
    c = s < 0 and 1 or 0
    r[i] = s + c * B
  end
  return trim(r)
end
local function scale(a, k, plus) -- a * k + plus, with k and plus both below B
  local r, c = {}, plus or 0
  for i = 1, #a do
    local s = a[i] * k + c
    r[i] = s % B
    c = floor(s / B)
  end
  while c > 0 do r[#r + 1] = c % B c = floor(c / B) end
  return trim(r)
end
local function mul(a, b)
  if #a + #b > MAXLIMBS + 1 then throw("RangeError", "Maximum BigInt size exceeded") end
  local r = {}
  for i = 1, #a + #b do r[i] = 0 end
  for i = 1, #a do
    local c = 0
    for j = 1, #b do
      local s = r[i + j - 1] + a[i] * b[j] + c
      r[i + j - 1] = s % B
      c = floor(s / B)
    end
    r[i + #b] = c
  end
  return trim(r)
end
local function short(a, d) -- divide by a small number
  local q, rem = {}, 0
  for i = #a, 1, -1 do
    local s = rem * B + a[i]
    q[i] = floor(s / d)
    rem = s - q[i] * d
  end
  return trim(q), rem
end
local function divide(a, b)
  if #b == 1 then local q, rem = short(a, b[1]) return q, trim{rem} end
  local q, rem = {}, {}
  for i = #a, 1, -1 do
    table.insert(rem, 1, a[i])
    trim(rem)
    local lo, hi = 0, B - 1 -- the quotient digit, found by binary search
    while lo < hi do
      local mid = floor((lo + hi + 1) / 2)
      if cmp(scale(b, mid), rem) <= 0 then lo = mid else hi = mid - 1 end
    end
    q[i] = lo
    if lo > 0 then rem = minus(rem, scale(b, lo)) end
  end
  return trim(q), rem
end

---------------------------------------------------------------- conversions
local function parse(s)
  local t = s:match("^%s*(.-)%s*$")
  local sign, digits = t:match("^([+-]?)(%d+)$")
  local radix = 10
  if not digits then
    local p, d = t:match("^0([xXoObB])(%x+)$")
    if not p then if t == "" then return new(false, {}) end return nil end
    radix = ({x = 16, o = 8, b = 2})[p:lower()]
    sign, digits = "", d
  end
  local a = {}
  for c in digits:gmatch(".") do
    local d = tonumber(c, radix)
    if not d then return nil end
    a = scale(a, radix, d)
    if #a > MAXLIMBS then break end
  end
  return new(sign == "-", a)
end
local function integer(n) return n == n and n - n == 0 and n == floor(n) end
local function isbig(v) local m = type(v) == "table" and getmetatable(v) return m and m.big end
-- primitive value -> BigInt, like the BigInt() function
local function from(v)
  if isbig(v) then return v end
  if type(v) == "number" then
    if not integer(v) then throw("RangeError", "The number " .. R.numstr(v) .. " cannot be converted to a BigInt because it is not an integer") end
    return parse(format("%.0f", v))
  end
  if type(v) == "boolean" then return parse(v and "1" or "0") end
  if type(v) == "string" then return parse(v) or throw("SyntaxError", "Cannot convert " .. v .. " to a BigInt") end
  throw("TypeError", "Cannot convert " .. R.TOS(v) .. " to a BigInt")
end

---------------------------------------------------------------- operators
local function sum(x, y, flip)
  local yneg = y.neg
  if flip then yneg = not yneg end
  if x.neg == yneg then return new(x.neg, add(x.a, y.a)) end
  if cmp(x.a, y.a) >= 0 then return new(x.neg, minus(x.a, y.a)) end
  return new(yneg, minus(y.a, x.a))
end
local function nonzero(y) if #y.a == 0 then throw("RangeError", "Division by zero") end end
local OPS = {
  ["+"] = function(x, y) return sum(x, y) end,
  ["-"] = function(x, y) return sum(x, y, true) end,
  ["*"] = function(x, y) return new(x.neg ~= y.neg, mul(x.a, y.a)) end,
  ["/"] = function(x, y) nonzero(y) return new(x.neg ~= y.neg, (divide(x.a, y.a))) end,
  ["%"] = function(x, y) nonzero(y) local _, rem = divide(x.a, y.a) return new(x.neg, rem) end,
  ["**"] = function(x, y)
    if y.neg then throw("RangeError", "Exponent must be non-negative") end
    local n, r, base = tonumber(y.text), {1}, x.a
    local odd = n % 2 == 1
    while n > 0 do
      if n % 2 == 1 then r = mul(r, base) end
      n = floor(n / 2)
      if n > 0 then base = mul(base, base) end
    end
    return new(x.neg and odd, r)
  end,
}
-- two's complement, 16 bits at a time
local function halves(x)
  local a, t = x.neg and minus(x.a, {1}) or x.a, {}
  while #a > 0 do local q, r = short(a, 65536) t[#t + 1] = x.neg and 65535 - r or r a = q end
  return t, x.neg and 65535 or 0
end
local function bits(x, y, f)
  local p, px = halves(x)
  local q, qx = halves(y)
  local neg = f(px, qx) % 65536 ~= 0
  local a = {}
  for i = math.max(#p, #q), 1, -1 do
    local d = f(p[i] or px, q[i] or qx) % 65536
    a = scale(a, 65536, neg and 65535 - d or d)
  end
  return new(neg, neg and add(a, {1}) or a)
end
local function shift(x, n)
  if #x.a == 0 then return new(false, {}) end
  if n < 0 and -n > 100000 then return new(x.neg, x.neg and {1} or {}) end
  if n > 100000 then throw("RangeError", "Maximum BigInt size exceeded") end
  local two, p = {2}, {1}
  for _ = 1, math.abs(n) % 20 do p = mul(p, two) end
  for _ = 1, floor(math.abs(n) / 20) do p = scale(p, 1048576) end
  if n >= 0 then return new(x.neg, mul(x.a, p)) end
  local q, rem = divide(x.a, p)
  if x.neg and #rem > 0 then q = add(q, {1}) end -- rounds toward -infinity
  return new(x.neg, q)
end
OPS["&"] = function(x, y) return bits(x, y, bit32.band) end
OPS["|"] = function(x, y) return bits(x, y, bit32.bor) end
OPS["^"] = function(x, y) return bits(x, y, bit32.bxor) end
OPS["~"] = function(x) return sum(data[from(-1)], x, true) end
OPS["<<"] = function(x, y) return shift(x, tonumber(y.text)) end
OPS[">>"] = function(x, y) return shift(x, -tonumber(y.text)) end
OPS[">>>"] = function() throw("TypeError", "BigInts have no unsigned right shift, use >> instead") end
-- JS operator with at least one BigInt side (both sides already primitive)
function R.big(op, a, b)
  if not (isbig(a) and isbig(b)) then throw("TypeError", "Cannot mix BigInt and other types, use explicit conversions") end
  return OPS[op](data[a], data[b])
end
-- -1, 0 or 1; nil when there is no order (NaN, text that is not an integer)
function R.bigcmp(a, b)
  local x, y = a, b
  if not isbig(x) then x = type(x) == "string" and parse(x) or x end
  if not isbig(y) then y = type(y) == "string" and parse(y) or y end
  if isbig(x) and isbig(y) then
    local p, q = data[x], data[y]
    if p.neg ~= q.neg then return p.neg and -1 or 1 end
    local c = cmp(p.a, q.a)
    return p.neg and -c or c
  end
  x, y = TN(x), TN(y) -- fractional number or infinity: compare as numbers
  if x ~= x or y ~= y then return nil end
  return x < y and -1 or x > y and 1 or 0
end

-- plain Lua arithmetic the compiler emits when it thinks the operands are numbers (and ++/--)
local function wrap(op) return function(a, b) return OPS[op](data[from(a)], data[from(b)]) end end
meta.__add, meta.__sub, meta.__mul, meta.__div, meta.__mod, meta.__pow = wrap("+"), wrap("-"), wrap("*"), wrap("/"), wrap("%"), wrap("**")
meta.__unm = function(v) return new(not data[v].neg, data[v].a) end
meta.__lt = function(a, b) return R.bigcmp(a, b) == -1 end
meta.__le = function(a, b) local c = R.bigcmp(a, b) return c ~= nil and c <= 0 end

R.BIG0 = new(false, {})

---------------------------------------------------------------- BigInt(), toString
local ctor = R.FN(function(_, v)
  v = TOPRIM(v, "number")
  return from(v)
end, "BigInt", 1)
R.hidden(R.global, "BigInt", ctor)
R.hidden(ctor, "prototype", proto)
R.hidden(proto, "constructor", ctor)
local function this(v) if not isbig(v) then R.typeError("not a BigInt") end return v end
local function method(name, f) R.hidden(proto, name, R.FN(f, name, 0)) end
method("valueOf", this)
method("toLocaleString", function(v) return data[this(v)].text end)
method("toString", function(v, radix)
  local x = data[this(v)]
  radix = radix == nil and 10 or floor(TN(radix))
  if radix == 10 then return x.text end
  if not (radix >= 2 and radix <= 36) then throw("RangeError", "toString() radix must be between 2 and 36") end
  local chunk, k = radix, 1
  while chunk * radix <= B do chunk, k = chunk * radix, k + 1 end
  local a, t = x.a, {}
  repeat
    local d
    a, d = short(a, chunk)
    for _ = 1, k do
      local r = d % radix
      t[#t + 1], d = sub("0123456789abcdefghijklmnopqrstuvwxyz", r + 1, r + 1), (d - r) / radix
    end
  until #a == 0
  return (x.neg and "-" or "") .. table.concat(t):reverse():match("^0*(.+)$")
end)
end
