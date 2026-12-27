-- AST -> Lua source. Variables become locals; those seen by lazy functions (or in large scopes) go into tables
return function(R)
local format = string.format
local INF = math.huge

local function q(s)
  return '"' .. s:gsub('[^ !#-[%]^-~]', function(c) return format("\\%03d", c:byte()) end) .. '"'
end
local function numlit(v)
  if v ~= v then return "NAN" elseif v == INF then return "INF" elseif v == -INF then return "(-INF)"
  elseif v == 0 then return 1 / v > 0 and "0" or "NZ" end
  local s = format("%.17g", v)
  return v < 0 and "(" .. s .. ")" or s
end
local KEYWORDS = {}
for w in ("and break do else elseif end false for function goto if in local nil not or repeat return then true until while"):gmatch("%a+") do KEYWORDS[w] = true end
local function isident(s) return s:find("^[%a_][%w_]*$") and not KEYWORDS[s] end
local function mangle(name)
  return "j_" .. name:gsub("_", "__"):gsub("%$", "_S"):gsub("[\128-\255]", function(c) return "_x" .. c:byte() end)
end
local function simple(c) return c ~= "nil" and c ~= "true" and c ~= "false" and c:find("^[%a_][%w_%.]*$") ~= nil end
local function stable(c)
  return c:find("^t%d+$") or c:find('^"[^"]*"$') or c:find("^%-?%d[%d%.e%+%-]*$") or c == "nil" or c == "true" or c == "false" or c == "NULL" or c == "this"
end
local function pre(c)
  if simple(c) or c:find("^[%a_][%w_%.]*[%(%[]") then return c end
  return "(" .. c .. ")"
end
local function field(o, name)
  if isident(name) then return pre(o) .. "." .. name end
  return pre(o) .. "[" .. q(name) .. "]"
end
local function single(c) if c:sub(-1) == ")" then return "(" .. c .. ")" end return c end

local ARITH = {["-"] = "SUB", ["*"] = "MUL", ["/"] = "DIV", ["%"] = "MOD", ["**"] = "POW"}
local BITS = {["&"] = "BAND", ["|"] = "BOR", ["^"] = "BXOR", ["<<"] = "SHL", [">>"] = "SHR", [">>>"] = "USHR"}
local CMP = {["<"] = "LT", [">"] = "GT", ["<="] = "LE", [">="] = "GE"}
local MATH1 = {floor = true, ceil = true, abs = true, sqrt = true}

-- nodes without child nodes: tree walks stop there
local LEAF = {Id = true, Num = true, Str = true, Null = true, Bool = true, This = true}

-- let/const variables are always numeric (fixed-point inference by name)
local function infer(fn)
  local cand, bad, uses = {}, {}, {}
  local function names(p)
    if not p then return end
    if p.t == "Id" then bad[p.name] = true
    else for _, v in pairs(p) do if type(v) == "table" then names(v) end end end
  end
  local function walk(n)
    local t = n.t
    if t == "Var" then
      for _, d in ipairs(n.decls) do
        if d.pat.t == "Id" and d.init and n.kind ~= "var" then
          cand[d.pat.name] = true
          uses[#uses + 1] = {d.pat.name, d.init}
        else names(d.pat) end
      end
    elseif t == "Assign" then
      local tg = n.target
      if tg.t == "Id" then
        if n.op == "=" or n.op == "+=" then uses[#uses + 1] = {tg.name, n.value}
        elseif n.op == "||=" or n.op == "&&=" or n.op == "??=" then bad[tg.name] = true end
      elseif tg.t ~= "Member" then names(tg) end
    elseif t == "Fn" then
      for _, p in ipairs(n.params) do names(p) end
      names(n.params.rest)
      if n.name then bad[n.name] = true end
    elseif t == "ForOf" or t == "ForIn" then names(n.left)
    elseif t == "Try" then names(n.param)
    elseif t == "Class" and n.name then bad[n.name] = true
    elseif LEAF[t] then return end
    for _, v in pairs(n) do if type(v) == "table" then walk(v) end end
  end
  walk(fn)
  for k in pairs(bad) do cand[k] = nil end
  local function isnum(e)
    local t = e.t
    if t == "Num" or t == "Update" then return true
    elseif t == "Unary" then return e.op == "-" or e.op == "+" or e.op == "~"
    elseif t == "Binary" then
      if e.op == "+" then return isnum(e.l) and isnum(e.r) end
      return ARITH[e.op] ~= nil or BITS[e.op] ~= nil
    elseif t == "Id" then return cand[e.name] == true
    elseif t == "Paren" then return isnum(e.e)
    elseif t == "Call" then return e.f.t == "Member" and e.f.o.t == "Id" and e.f.o.name == "Math" and e.f.name ~= nil
    elseif t == "Cond" then return isnum(e.a) and isnum(e.b)
    elseif t == "Assign" then
      local op = e.op
      if op == "=" or op == "+=" then return isnum(e.value) end
      return op ~= "||=" and op ~= "&&=" and op ~= "??="
    end
    return false
  end
  local changed = true
  while changed do
    changed = false
    for _, u in ipairs(uses) do
      if cand[u[1]] and not isnum(u[2]) then cand[u[1]] = nil changed = true end
    end
  end
  return cand
end

local function patNames(p, out)
  if p.t == "Id" then out[#out + 1] = p.name
  elseif p.t == "Default" then patNames(p.pat, out)
  elseif p.t == "ArrPat" then
    for i = 1, p.n do if p.els[i] then patNames(p.els[i], out) end end
    if p.rest then patNames(p.rest, out) end
  elseif p.t == "ObjPat" then
    for _, x in ipairs(p.props) do patNames(x.value, out) end
    if p.rest then patNames(p.rest, out) end
  end
end
-- "var" names in the body (not entering functions)
local function varNames(s, out)
  if not s then return end
  local t = s.t
  if t == "Var" then
    if s.kind == "var" then for _, d in ipairs(s.decls) do patNames(d.pat, out) end end
  elseif t == "If" then varNames(s.a, out) varNames(s.b, out)
  elseif t == "For" then varNames(s.init, out) varNames(s.body, out)
  elseif t == "ForIn" or t == "ForOf" then if s.kind == "var" then patNames(s.left, out) end varNames(s.body, out)
  elseif t == "While" or t == "DoWhile" or t == "Label" or t == "With" then varNames(s.body, out)
  elseif t == "Block" then for _, x in ipairs(s.body) do varNames(x, out) end
  elseif t == "Try" then
    for _, l in ipairs{s.block, s.handler or {}, s.finalizer or {}} do for _, x in ipairs(l) do varNames(x, out) end end
  elseif t == "Switch" then for _, c in ipairs(s.cases) do for _, x in ipairs(c.body) do varNames(x, out) end end
  end
end

-- generates a chunk. C: {limit, flat, parser, sites, name, module}; flat: helpers come from the environment, no upvalues
local function generator(C)
  local used, shapes = {}, {}
  local ex, test, stmt, stmts, func, class, bind, lvalue
  local F, scope -- current function and scope
  local boxn, tplsites = 0, 0

  local function H(name) used[name] = true return name end
  local function emit(s) local o = F.out o[#o + 1] = s end
  local function tname() F.tmp = F.tmp + 1 return "t" .. F.tmp end
  local function temp(code) local t = tname() emit("local " .. t .. (code and " = " .. code or "")) return t end
  local function tick() H("TK") emit("TC = TC + 1 if TC > 999 then TC = TK() end") end
  -- stores into a temporary inserted at position "at"
  local function hoist(at, code) local t = tname() table.insert(F.out, at, "local " .. t .. " = " .. code) return t end
  -- wraps in do...end what used temporaries since the mark
  local function close(mark, tm)
    if F.tmp > tm then table.insert(F.out, mark + 1, "do") emit("end") F.tmp = tm end
  end

  -- across a "with", the variable depends at run time on whether the object has the name
  local function lookup(name, s)
    s = s or scope
    while s do
      local v = s.vars[name]
      if v then return v end
      if s.with then return {with = s.with, name = name, outer = s.parent and lookup(name, s.parent)} end
      s = s.parent
    end
  end
  -- reads an identifier; soft: a missing global is undefined (typeof)
  local function idRead(name, v, soft)
    if v and v.with then
      local t = temp()
      emit("if " .. H("HAS") .. "(" .. v.with .. ", " .. q(name) .. ") then")
      emit(t .. " = " .. H("G") .. "(" .. v.with .. ", " .. q(name) .. ")")
      emit("else")
      local c = idRead(name, v.outer, soft)
      emit(t .. " = " .. c)
      emit("end")
      return t
    end
    if v then return v.ref, v.num and "num" end
    if name == "undefined" then return "nil" elseif name == "NaN" then return H("NAN"), "num" elseif name == "Infinity" then return H("INF"), "num"
    elseif name == "arguments" then return "nil" end
    if soft then return H("GL") .. "(" .. q(name) .. ")" end
    return "(" .. field(H("GO"), name) .. " or " .. H("GG") .. "(" .. q(name) .. "))"
  end
  local function idWrite(name, v, c)
    if v and v.with then
      emit("if " .. H("HAS") .. "(" .. v.with .. ", " .. q(name) .. ") then")
      emit(H("S") .. "(" .. v.with .. ", " .. q(name) .. ", " .. c .. ")")
      emit("else")
      idWrite(name, v.outer, c)
      emit("end")
    elseif not v then
      local s = field(H("GO"), name) .. " = " .. c
      emit(s)
    elseif v.const then emit(H("CONSTERR") .. "()")
    elseif not v.fnself then
      emit(v.ref .. " = " .. c)
      if v.export then emit(v.export .. " = " .. v.ref) end
    end
  end
  local function push() scope = {vars = {}, parent = scope} end
  local function pop() scope = scope.parent end
  -- declares names in the current scope; large scope: all of them go in a table
  -- lexical: the names are let/const, the only ones inference can find numeric; most functions
  -- have none, so the walk of the tree waits for the first one
  local function declare(list, const, lexical)
    local all = #list > C.limit
    local locals = {}
    for _, name in ipairs(list) do
      if not scope.vars[name] then
        local v = {const = const}
        if all or F.lz[name] then
          if not scope.box then
            boxn = boxn + 1
            scope.box = "B" .. boxn
            emit("local " .. scope.box .. " = {}")
          end
          v.box, v.field = scope.box, mangle(name)
          v.ref = v.box .. "." .. v.field
        else
          v.ref = mangle(name)
          if lexical then
            F.num = F.num or infer(F.node)
            v.num = F.num[name]
          end
          locals[#locals + 1] = v.ref
        end
        scope.vars[name] = v
      end
    end
    for i = 1, #locals, 20 do
      emit("local " .. table.concat(locals, ", ", i, math.min(i + 19, #locals)))
    end
  end

  -- evaluates n expressions, keeping the order of side effects
  local function ordered(n, gen)
    local codes, types = {}, {}
    for i = 1, n do
      local mark = #F.out
      codes[i], types[i] = gen(i)
      if #F.out > mark then
        for j = 1, i - 1 do
          if not stable(codes[j]) then
            mark = mark + 1
            codes[j] = hoist(mark, codes[j])
          end
        end
      end
    end
    return codes, types
  end
  local function two(a, b) local c, t = ordered(2, function(i) return ex(i == 1 and a or b) end) return c[1], c[2], t[1], t[2] end

  local function truth(c, t)
    if t == "bool" or t == "obj" then return c
    elseif t == "num" and simple(c) then return "(" .. c .. " ~= 0 and " .. c .. " == " .. c .. ")"
    elseif t == "str" then return "(" .. c .. ' ~= "")' end
    return H("T") .. "(" .. c .. ")"
  end
  function test(n)
    if n.t == "Paren" then return test(n.e) end
    if n.t == "Logical" and n.op ~= "??" then
      local a = test(n.l)
      local mark = #F.out
      local b = test(n.r)
      local op = n.op == "&&" and "and" or "or"
      if #F.out == mark then return "(" .. a .. " " .. op .. " " .. b .. ")" end
      local t = hoist(mark + 1, a)
      table.insert(F.out, mark + 2, "if " .. (op == "and" and "" or "not ") .. t .. " then")
      emit(t .. " = " .. b)
      emit("end")
      return t
    end
    if n.t == "Unary" and n.op == "!" then return "not " .. pre(test(n.arg)) end
    local c, t = ex(n)
    return truth(c, t)
  end

  -- static property read on a value already in Lua
  local function getName(o, ot, name)
    if name == "__proto__" then return H("GETPROTO") .. "(" .. o .. ")" end
    if ot == "obj" then return field(o, name) end -- "this" may be a primitive
    if ot == "str" then
      if name == "length" then return "#" .. pre(o), "num" end
    elseif simple(o) then
      -- read once: "o.x or P(o, x)" called the getter twice when it returned false
      local base = "(" .. H("TY") .. "(" .. o .. ') == "table" and ' .. o .. " or " .. H("BX") .. "(" .. o .. "))"
      return isident(name) and base .. "." .. name or base .. "[" .. q(name) .. "]"
    end
    return H("P") .. "(" .. o .. ", " .. q(name) .. ")"
  end
  local function getKey(o, k, kt)
    if kt == "num" and simple(o) and simple(k) then
      return "(" .. H("TY") .. "(" .. o .. ') == "table" and ' .. o .. "[" .. k .. "] or " .. H("G") .. "(" .. o .. ", " .. k .. "))"
    end
    return H("G") .. "(" .. o .. ", " .. k .. ")"
  end
  local function static(n)
    if n.name then return n.name end
    if n.e and n.e.t == "Str" and not n.e.v:find("^%d+$") then return n.e.v end
  end
  -- computed key after the object: keeps the object if the key has side effects
  local function keyOf(o, e)
    local mark = #F.out
    local k, kt = ex(e)
    if #F.out > mark and not stable(o) then o = hoist(mark + 1, o) end
    return o, k, kt
  end
  local function priv(name)
    local s = scope
    while s do
      if s.priv and s.priv[name] then return s.priv[name] end
      s = s.parent
    end
    R.syntax("Private field '#" .. name .. "' must be declared in an enclosing class")
  end
  local function home() if not F.home then R.syntax("'super' keyword unexpected here") end return F.home end

  local function optcheck(t) if F.chain then emit("if " .. t .. " == nil or " .. t .. " == " .. H("NULL") .. " then break end") end end
  local function base(n, opt)
    local o, t = ex(n)
    if opt then
      o = temp(o)
      optcheck(o)
    end
    return o, t
  end
  local function privRead(o, name)
    local p = priv(name)
    if p.kind == "method" then return p.ref end
    if p.kind == "accessor" then return p.ref .. ".get[true](" .. o .. ")" end
    return H("PGET") .. "(" .. o .. ", " .. p.ref .. ")"
  end
  local function member(n)
    if n.o.t == "Super" then
      return H("SUPG") .. "(" .. home() .. ", " .. (n.name and q(n.name) or ex(n.e)) .. ", this)"
    end
    local o, ot = base(n.o, n.opt)
    if n.priv then return privRead(o, n.priv) end
    local name = static(n)
    if name then return getName(o, ot, name) end
    local k, kt
    o, k, kt = keyOf(o, n.e)
    return getKey(o, k, kt), ot == "str" and kt == "num" and "str" or nil
  end

  -- assignable target: returns a read and a write function
  function lvalue(n, reread)
    if n.t == "Id" then
      local v = lookup(n.name)
      local get, t
      if v and not v.with then get, t = v.ref, v.num and "num" else get = idRead(n.name, v) end
      return get, function(c) idWrite(n.name, v, c) end, t
    end
    local o = n.o.t == "Super" and "this" or ex(n.o)
    local function hold(c) if reread and not stable(c) then return temp(c) end return c end
    o = hold(o)
    if n.priv then
      local p = priv(n.priv)
      local get = privRead(o, n.priv)
      if p.kind == "accessor" then return get, function(c) emit(p.ref .. ".set[true](" .. o .. ", " .. c .. ")") end end
      if p.kind == "method" then return get, function() emit(H("CONSTERR") .. "()") end end
      return get, function(c) emit(H("PSET") .. "(" .. o .. ", " .. p.ref .. ", " .. c .. ")") end
    end
    local name = static(n)
    if name then
      return getName(o, nil, name), function(c)
        if name == "length" then emit(H("SETLEN") .. "(" .. o .. ", " .. c .. ")")
        elseif name == "__proto__" then emit(H("SETPROTO") .. "(" .. o .. ", " .. c .. ")")
        else
          local s = field(o, name) .. " = " .. c
          emit(s:sub(1, 1) == "(" and "do end " .. s or s)
        end
      end
    end
    local k
    o, k = keyOf(o, n.e)
    k = hold(k)
    return getKey(o, k), function(c) emit(H("S") .. "(" .. o .. ", " .. k .. ", " .. c .. ")") end
  end

  local function binop(op, a, b, at, bt)
    if op == "+" then
      if at == "num" and bt == "num" then return "(" .. a .. " + " .. b .. ")", "num" end
      if at == "str" and bt == "str" and (a:sub(1, 1) == '"' or b:sub(1, 1) == '"') then return "(" .. a .. " .. " .. b .. ")", "str" end
      if at == "str" or bt == "str" then return H("CAT") .. "(" .. a .. ", " .. b .. ")", "str" end
      return H("ADD") .. "(" .. a .. ", " .. b .. ")"
    end
    if ARITH[op] then
      if at == "num" and bt == "num" then
        if op == "**" then return "(" .. a .. " ^ " .. b .. ")", "num" end
        if op ~= "%" then return "(" .. a .. " " .. op .. " " .. b .. ")", "num" end
      end
      return H(ARITH[op]) .. "(" .. a .. ", " .. b .. ")", "num"
    end
    if BITS[op] then return H(BITS[op]) .. "(" .. a .. ", " .. b .. ")", "num" end
    if CMP[op] then
      if (at == "num" and bt == "num") or (at == "str" and bt == "str") then return "(" .. a .. " " .. op .. " " .. b .. ")", "bool" end
      return H(CMP[op]) .. "(" .. a .. ", " .. b .. ")", "bool"
    end
    local neg = op:sub(1, 1) == "!"
    if op == "===" or op == "!==" or (at and at == bt and at ~= "obj") then
      return "(" .. a .. (neg and " ~= " or " == ") .. b .. ")", "bool"
    end
    if a == "nil" or a == "NULL" then a, b = b, a end
    if b == "nil" or b == "NULL" then return (neg and "not " or "") .. H("NUL") .. "(" .. a .. ")", "bool" end
    return (neg and "not " or "") .. H("EQ") .. "(" .. a .. ", " .. b .. ")", "bool"
  end

  local function args(list)
    local spread = false
    for _, a in ipairs(list) do if a.t == "Spread" then spread = true end end
    if spread then
      local l = temp(H("LIST") .. "()")
      for _, a in ipairs(list) do
        if a.t == "Spread" then local c = ex(a.arg) emit(H("SPREAD") .. "(" .. l .. ", " .. c .. ")")
        else local c = ex(a) emit(H("APP") .. "(" .. l .. ", " .. single(c) .. ")") end
      end
      return H("UNP") .. "(" .. l .. ")"
    end
    local c = ordered(#list, function(i) return ex(list[i]) end)
    if #c > 0 then c[#c] = single(c[#c]) end
    return table.concat(c, ", ")
  end
  local function join(a, b) if b == "" then return a end return a .. ", " .. b end

  local function call(n)
    local f = n.f
    if f.t == "Super" then
      local a = args(n.args)
      emit("this = " .. H("SUPER") .. "(" .. join(F.cls .. ", " .. F.nt, a) .. ")")
      if F.init then emit(F.init .. "[true](this)") end
      return "this"
    end
    local this, fc = "nil", nil
    local isMember = f.t == "Member" and f.o.t ~= "Super"
    if f.t == "Member" and f.o.t == "Super" then
      this, fc = "this", member(f)
    elseif isMember then
      if f.name and f.o.t == "Id" and f.o.name == "Math" and MATH1[f.name] and #n.args == 1 and not lookup("Math") then
        local mark = #F.out
        local c, t = ex(n.args[1])
        if t == "num" then return H("m_" .. f.name) .. "(" .. c .. ")", "num" end
        while #F.out > mark do F.out[#F.out] = nil end
      end
      local o, ot = base(f.o, f.opt)
      if not stable(o) and not simple(o) then o = temp(o) end
      this = o
      if f.priv then fc = privRead(o, f.priv)
      elseif static(f) then fc = getName(o, ot, static(f))
      else
        local k, kt
        o, k, kt = keyOf(o, f.e)
        this = o
        fc = getKey(o, k, kt)
      end
    else
      fc = ex(f)
    end
    if n.opt then
      fc = temp(fc)
      optcheck(fc)
    end
    local mark = #F.out
    local a = args(n.args)
    if #F.out > mark then
      -- the arguments have side effects: fixes this and the function before them
      if not stable(this) then
        mark = mark + 1
        local t = hoist(mark, this)
        if isMember then fc = fc:gsub("%f[%w_]" .. this:gsub("%p", "%%%0") .. "%f[^%w_]", t) end
        this = t
      end
      if not stable(fc) then fc = hoist(mark + 1, fc) end
    end
    return pre(fc) .. "[true](" .. join(this, a) .. ")"
  end

  local function object(n)
    local props, plain, seen = n.props, #n.props <= 40, {}
    for _, p in ipairs(props) do
      if p.kind ~= "init" or not p.key or p.key == "__proto__" or p.key:find("^%d+$") or seen[p.key] or (p.value.t == "Fn" and p.value.method) then plain = false break end
      seen[p.key] = true
    end
    if #props == 0 then return H("OBJ") .. "()", "obj" end
    if plain then
      local c = ordered(#props, function(i) return ex(props[i].value, false, props[i].key) end)
      local keys = {}
      for i, p in ipairs(props) do
        keys[i] = q(p.key)
        c[i] = (isident(p.key) and p.key or "[" .. q(p.key) .. "]") .. " = " .. c[i]
      end
      shapes[#shapes + 1] = table.concat(keys, ",")
      return H("LIT") .. "(SH[" .. #shapes .. "], {" .. table.concat(c, ", ") .. "})", "obj"
    end
    local o = temp(H("OBJ") .. "()")
    local oldHome = F.home
    for _, p in ipairs(props) do
      F.home = o
      if p.kind == "spread" then local v = ex(p.value) emit(H("COPY") .. "(" .. o .. ", " .. v .. ")")
      else
        local k = p.key and q(p.key)
        if p.kexpr then k = temp(H("propkey") .. "(" .. ex(p.kexpr) .. ")") end
        local v
        if p.value.t == "Fn" and p.value.method then v = func(p.value, p.key, {home = o})
        else v = ex(p.value, false, p.key) end
        if p.kind == "get" or p.kind == "set" then emit(H("ACCESSOR") .. "(" .. o .. ", " .. k .. ", " .. v .. ', "' .. p.kind .. '")')
        elseif p.key == "__proto__" and p.value.t ~= "Id" then emit(H("SETPROTO") .. "(" .. o .. ", " .. v .. ")")
        else emit(H("S") .. "(" .. o .. ", " .. k .. ", " .. v .. ")") end
      end
    end
    F.home = oldHome
    return o, "obj"
  end

  local function array(n)
    local els, count = n.els, n.n
    local spread, hole = false, false
    for i = 1, count do
      if not els[i] then hole = true elseif els[i].t == "Spread" then spread = true end
    end
    if spread then
      local l = temp(H("LIST") .. "()")
      for i = 1, count do
        local a = els[i]
        if a and a.t == "Spread" then local c = ex(a.arg) emit(H("SPREAD") .. "(" .. l .. ", " .. c .. ")")
        elseif a then local c = ex(a) emit(H("APP") .. "(" .. l .. ", " .. single(c) .. ")")
        else emit(l .. ".n = " .. l .. ".n + 1") end
      end
      return H("LARR") .. "(" .. l .. ")", "obj"
    end
    if hole or count > 40 then
      local t = temp("{length = " .. count .. "}")
      for i = 1, count do if els[i] then local c = ex(els[i]) emit(t .. "[" .. (i - 1) .. "] = " .. c) end end
      if hole then emit(t .. "[" .. H("HOLEY") .. "] = true") end
      return H("ARR") .. "(" .. t .. ")", "obj"
    end
    if count == 0 then return H("ARR") .. "({length = 0})", "obj" end
    local c = ordered(count, function(i) return ex(els[i]) end)
    c[count] = single(c[count])
    c[1] = "[0] = " .. c[1]
    return H("ARR") .. "({" .. table.concat(c, ", ") .. ", length = " .. count .. "})", "obj"
  end

  local function strings(list)
    local r = {}
    for i = 1, #list do r[i] = q(list[i]) end
    return "{" .. table.concat(r, ", ") .. "}"
  end

  local exprs = {
    Num = function(n) return numlit(n.v), "num" end,
    Str = function(n) return q(n.v), "str" end,
    Bool = function(n) return n.v and "true" or "false", "bool" end,
    Null = function() return H("NULL") end,
    This = function() return "this" end,
    Paren = function(n, void) return ex(n.e, void) end,
    Id = function(n) return idRead(n.name, lookup(n.name)) end,
    Tpl = function(n)
      if #n.ex == 0 then return q(n.q[1]), "str" end
      local c, t = ordered(#n.ex, function(i) return ex(n.ex[i]) end)
      local parts = {}
      for i = 1, #n.q do
        if n.q[i] ~= "" then parts[#parts + 1] = q(n.q[i]) end
        if c[i] then parts[#parts + 1] = t[i] == "str" and c[i] or H("TOS") .. "(" .. c[i] .. ")" end
      end
      return "(" .. table.concat(parts, " .. ") .. ")", "str"
    end,
    Tagged = function(n)
      local this, fc = "nil", nil
      if n.f.t == "Member" then
        this = temp(ex(n.f.o))
        fc = temp(n.f.name and getName(this, nil, n.f.name) or getKey(this, ex(n.f.e)))
      else fc = temp(ex(n.f)) end
      tplsites = tplsites + 1
      local site = H("MKT") .. "(TS, " .. tplsites .. ", " .. strings(n.quasi.q) .. ", " .. strings(n.quasi.raw) .. ")"
      local c = ordered(#n.quasi.ex, function(i) return ex(n.quasi.ex[i]) end)
      if #c > 0 then c[#c] = single(c[#c]) end
      return pre(fc) .. "[true](" .. join(join(this, site), table.concat(c, ", ")) .. ")"
    end,
    Regex = function(n) return H("RX") .. "(" .. q(n.src) .. ", " .. q(n.flags) .. ")", "obj" end,
    Arr = array,
    Obj = object,
    Fn = function(n, _, name) return func(n, n.name or name), "obj" end,
    Class = function(n, _, name) return class(n, n.name or name), "obj" end,
    Member = member,
    Chain = function(n)
      local r = temp()
      local old = F.chain
      F.chain = true
      emit("repeat")
      local c = ex(n.e)
      emit(r .. " = " .. c)
      emit("until true")
      F.chain = old
      return r
    end,
    Call = call,
    New = function(n)
      local f = ex(n.f)
      local mark = #F.out
      local a = args(n.args)
      if #F.out > mark and not stable(f) then f = hoist(mark + 1, f) end
      return H("NEW") .. "(" .. join(f, a) .. ")", "obj"
    end,
    Seq = function(n, void)
      for i = 1, #n.list - 1 do stmts.expr(n.list[i]) end
      return ex(n.list[#n.list], void)
    end,
    Unary = function(n)
      local op = n.op
      if op == "!" then return "(not " .. pre(test(n.arg)) .. ")", "bool" end
      if op == "typeof" then
        if n.arg.t == "Id" and n.arg.name ~= "undefined" then
          local v = lookup(n.arg.name)
          if not v or v.with then
            local c = idRead(n.arg.name, v, true)
            return H("TYPEOF") .. "(" .. c .. ")", "str"
          end
        end
        local c = ex(n.arg)
        return H("TYPEOF") .. "(" .. c .. ")", "str"
      end
      if op == "delete" then
        local a, chain = n.arg, false
        if a.t == "Chain" then a, chain = a.e, true end
        if a.t ~= "Member" then local c = ex(a) if not simple(c) and not stable(c) then temp(c) end return "true", "bool" end
        local r, old = nil, F.chain
        if chain then r = temp("true") F.chain = true emit("repeat") end
        local o = temp(base(a.o, a.opt))
        local k = a.name and q(a.name) or ex(a.e)
        local c = H("DEL") .. "(" .. o .. ", " .. k .. ")"
        if chain then emit(r .. " = " .. c) emit("until true") F.chain = old return r, "bool" end
        return c, "bool"
      end
      local c, t = ex(n.arg)
      if op == "-" then
        if n.arg.t == "Num" then return numlit(-n.arg.v), "num" end
        if t == "num" then return "(-" .. c .. ")", "num" end
        return H("NEG") .. "(" .. c .. ")", "num"
      elseif op == "+" then
        if t == "num" then return c, "num" end
        return H("PLUS") .. "(" .. c .. ")", "num"
      elseif op == "~" then return H("BNOT") .. "(" .. c .. ")", "num"
      end
      if not simple(c) and not stable(c) then temp(c) end
      return "nil"
    end,
    Binary = function(n)
      local l, r = n.l, n.r
      if n.op == "in" then
        if l.t == "PrivName" then local c = ex(r) return H("PIN") .. "(" .. priv(l.name).ref .. ", " .. c .. ")", "bool" end
        local a, b = two(l, r)
        return H("IN") .. "(" .. a .. ", " .. b .. ")", "bool"
      end
      if l.t == "Num" and r.t == "Num" and ARITH[n.op] then
        local a, b, op = l.v, r.v, n.op
        local v
        if op == "-" then v = a - b elseif op == "*" then v = a * b elseif op == "/" then v = a / b
        elseif op == "**" then v = R.POW(a, b) else v = R.MOD(a, b) end
        return numlit(v), "num"
      end
      if n.op == "+" and l.t == r.t and (l.t == "Num" or l.t == "Str") then
        if l.t == "Num" then return numlit(l.v + r.v), "num" end
        return q(l.v .. r.v), "str"
      end
      local a, b, at, bt = two(l, r)
      if n.op == "instanceof" then return H("INSTOF") .. "(" .. a .. ", " .. b .. ")", "bool" end
      local c, t = binop(n.op, a, b, at, bt)
      -- long chains overflow the registers
      F.depth = F.depth + 1
      if #c > 400 or F.depth > 25 then c = temp(c) F.depth = 0 end
      return c, t
    end,
    Logical = function(n)
      local a, at = ex(n.l)
      local mark = #F.out
      if at == "bool" and n.op ~= "??" then
        local tm = F.tmp
        local b, bt = ex(n.r)
        if #F.out == mark and bt == "bool" then return "(" .. a .. (n.op == "&&" and " and " or " or ") .. b .. ")", "bool" end
        while #F.out > mark do F.out[#F.out] = nil end
        F.tmp = tm
      end
      local t = temp(a)
      local cond = n.op == "??" and H("NUL") .. "(" .. t .. ")" or (n.op == "&&" and truth(t, at) or "not " .. pre(truth(t, at)))
      emit("if " .. cond .. " then")
      local b, bt = ex(n.r)
      emit(t .. " = " .. b)
      emit("end")
      return t, at == bt and at or nil
    end,
    Cond = function(n, void)
      local r = temp()
      local rt
      emit("repeat")
      local c, first = n, true
      while c.t == "Cond" do
        local cond = test(c.c)
        emit("if " .. cond .. " then")
        local a, at = ex(c.a, void)
        emit(r .. " = " .. a)
        emit("break end")
        if first then rt, first = at, false elseif rt ~= at then rt = nil end
        c = c.b
      end
      local b, bt = ex(c, void)
      emit(r .. " = " .. b)
      emit("until true")
      return r, rt == bt and rt or nil
    end,
    Assign = function(n, void)
      local op, target = n.op, n.target
      if target.t == "ArrPat" or target.t == "ObjPat" then
        local v = temp(ex(n.value))
        bind(target, v)
        return v
      end
      if op == "=" then
        local mark, tm = #F.out, F.tmp
        local _, set = lvalue(target)
        local at = #F.out
        local v, vt = ex(n.value, false, target.t == "Id" and target.name)
        if #F.out > at and target.t == "Member" then
          -- fixes the target before the value's side effects
          while #F.out > mark do F.out[#F.out] = nil end
          F.tmp = tm
          _, set = lvalue(target, true)
          v, vt = ex(n.value)
        end
        if void then set(v) return "nil" end
        local t = temp(v)
        set(t)
        return t, vt
      end
      local get, set, lt = lvalue(target, true)
      op = op:sub(1, -2)
      if op == "||" or op == "&&" or op == "??" then
        local t = temp(get)
        local cond = op == "??" and H("NUL") .. "(" .. t .. ")" or (op == "&&" and H("T") .. "(" .. t .. ")" or "not " .. H("T") .. "(" .. t .. ")")
        emit("if " .. cond .. " then")
        local v = ex(n.value)
        emit(t .. " = " .. v)
        set(t)
        emit("end")
        return t
      end
      local mark = #F.out
      local v, vt = ex(n.value)
      if #F.out > mark then get = hoist(mark + 1, get) end
      local c, t = binop(op, get, v, lt, vt)
      if void and target.t == "Id" then set(c) return "nil" end
      local r = temp(c)
      set(r)
      return r, t
    end,
    Update = function(n, void)
      local get, set, t = lvalue(n.target, true)
      local op = n.op == "++" and " + 1" or " - 1"
      local num = t == "num" and get or H("NUMERIC") .. "(" .. get .. ")"
      if void then set(num .. op) return "nil" end
      local old = temp(num)
      if n.prefix then
        local nw = temp(old .. op)
        set(nw)
        return nw, "num"
      end
      set(old .. op)
      return old, "num"
    end,
    Spread = function() R.syntax("Unexpected token '...'") end,
    Super = function() R.syntax("'super' keyword unexpected here") end,
    Await = function(n) local c = ex(n.arg) return temp(H("AW") .. "(" .. c .. ")") end,
    Yield = function(n)
      local c = n.arg and ex(n.arg) or "nil"
      return temp(H(n.delegate and "YDS" or "YD") .. "(" .. c .. ")")
    end,
    NewTarget = function() return F.nt or "nil" end,
    ImportMeta = function() return H("META") .. "(" .. q(C.name) .. ")", "obj" end,
    ImportCall = function(n) local c = ex(n.arg) return H("IMPD") .. "(" .. c .. ", " .. q(C.name) .. ")", "obj" end,
    PrivName = function() R.syntax("Unexpected private name") end,
  }
  exprs.ArrPat, exprs.ObjPat, exprs.Default = exprs.Spread, exprs.Spread, exprs.Spread
  function ex(n, void, name) return exprs[n.t](n, void, name) end

  function bind(p, code, ct)
    local t = p.t
    if t == "Id" then
      local v = lookup(p.name)
      if v and v.with then idWrite(p.name, v, code)
      elseif v then
        if v.num and ct and ct ~= "num" then v.num = false end
        emit(v.ref .. " = " .. code)
        if v.export then emit(v.export .. " = " .. v.ref) end
      else emit(field(H("GO"), p.name) .. " = " .. code) end
    elseif t == "Member" then local _, set = lvalue(p) set(code)
    elseif t == "Default" then
      local x = temp(code)
      emit("if " .. x .. " == nil then")
      local d = ex(p.def, false, p.pat.name)
      emit(x .. " = " .. d)
      emit("end")
      bind(p.pat, x)
    elseif t == "ArrPat" then
      local l = temp(H("TAKE") .. "(" .. code .. ", " .. p.n .. (p.rest and ", true" or "") .. ")")
      for i = 1, p.n do if p.els[i] then bind(p.els[i], l .. "[" .. i .. "]") end end
      if p.rest then bind(p.rest, H("REST") .. "(" .. l .. ", " .. (p.n + 1) .. ")") end
    else
      local o = temp(H("REQ") .. "(" .. code .. ")")
      local skip = {}
      for _, x in ipairs(p.props) do
        if x.kexpr then
          local k = temp(H("propkey") .. "(" .. ex(x.kexpr) .. ")")
          skip[#skip + 1] = "[" .. k .. "] = true"
          bind(x.value, H("G") .. "(" .. o .. ", " .. k .. ")")
        else
          skip[#skip + 1] = "[" .. q(x.key) .. "] = true"
          bind(x.value, getName(o, nil, x.key))
        end
      end
      if p.rest then bind(p.rest, H("COPY") .. "(" .. H("OBJ") .. "(), " .. o .. ", {" .. table.concat(skip, ", ") .. "})") end
    end
  end

  -- compiles a function body; returns "function(...) ... end"
  local function body(fn, o)
    local oldF, oldScope = F, scope
    local ps = fn.params
    local up = fn.arrow and oldF or {}
    F = {out = {}, tmp = 0, depth = 0, lz = fn.lz or {}, node = fn, jumps = {}, try = 0, signals = {}, strict = fn.strict or (oldF and oldF.strict),
      home = o.home or up.home, cls = o.cls or up.cls, nt = o.nt or up.nt, init = o.init or up.init, ctor = o.ctor, root = oldF and oldF.root}
    push()
    local usesArgs = not fn.arrow and fn.usesArguments
    local head = {o.first or (fn.arrow and "_" or "this")}
    local names = {}
    for _, p in ipairs(ps) do patNames(p, names) end
    if ps.rest then patNames(ps.rest, names) end
    local direct = not ps.rest and not usesArgs
    for _, p in ipairs(ps) do if p.t ~= "Id" then direct = false end end
    local incoming = {}
    if usesArgs then head[#head + 1] = "..."
    else
      for i, p in ipairs(ps) do
        incoming[i] = direct and mangle(p.name) or "a" .. i
        head[#head + 1] = incoming[i]
      end
      if ps.rest then head[#head + 1] = "..." end
    end
    tick()
    if not fn.arrow and not F.strict and fn.usesThis then emit("if this == nil then this = " .. H("GO") .. " end") end
    if o.prologue then o.prologue() end
    if fn.usesNT and not fn.arrow and not o.ctor then F.nt = temp(H("NTGT") .. "(this)") end
    if usesArgs then
      declare({"arguments"})
      emit(scope.vars.arguments.ref .. " = " .. H("ARGS") .. "(...)")
      for i = 1, #ps do incoming[i] = "a" .. i end
      if #ps > 0 then emit("local " .. table.concat(incoming, ", ") .. " = ...") end
    end
    if direct then
      for i, p in ipairs(ps) do
        if F.lz[p.name] then declare({p.name}) emit(scope.vars[p.name].ref .. " = " .. incoming[i])
        else scope.vars[p.name] = {ref = incoming[i]} end
      end
    else
      declare(names)
      for i, p in ipairs(ps) do
        local mark, tm = #F.out, F.tmp
        bind(p, incoming[i])
        close(mark, tm)
      end
      if ps.rest then bind(ps.rest, usesArgs and H("REST") .. "({n = " .. H("SEL") .. "('#', ...), ...}, " .. (#ps + 1) .. ")" or H("PACK") .. "(...)") end
    end
    local vars = {}
    for _, s in ipairs(fn.body) do varNames(s, vars) end
    declare(vars)
    stmts.block(fn.body)
    if o.epilogue then emit(o.epilogue)
    else
      local last = fn.body[#fn.body]
      if not (last and last.t == "Return") then emit("do return nil end") end
    end
    local src = "function(" .. table.concat(head, ", ") .. ")\n" .. table.concat(F.out, "\n") .. "\nend"
    F, scope = oldF, oldScope
    return src
  end

  local function wrapAsync(fn, src)
    if fn.async and fn.gen then return H("AGF") .. "(" .. src .. ")"
    elseif fn.async then return H("AFN") .. "(" .. src .. ")"
    elseif fn.gen then return H("GFN") .. "(" .. src .. ")" end
    return src
  end
  local function arity(fn)
    local n = 0
    for _, p in ipairs(fn.params) do if p.t == "Default" then break end n = n + 1 end
    return n
  end

  -- analyzes use of this/arguments (not entering ordinary functions)
  local function scanUses(fn)
    local function walk(n)
      local t = n.t
      if t == "This" or t == "Super" then fn.usesThis = true
      elseif t == "Id" and n.name == "arguments" then fn.usesArguments = true
      elseif t == "NewTarget" then fn.usesNT = true
      elseif LEAF[t] or t == "Fn" and not n.arrow then return end
      for _, v in pairs(n) do if type(v) == "table" then walk(v) end end
    end
    for _, s in ipairs(fn.body) do walk(s) end
    for _, s in ipairs(fn.params) do walk(s) end
  end

  local function closure(fn, src, fname) return H("FN") .. "(" .. wrapAsync(fn, src) .. ", " .. fname .. ", " .. arity(fn) .. ")" end

  function func(fn, name, o)
    o = o or {}
    local fname = name and q(name) or "nil"
    if fn.lazy and not o.first then
      local site = {fn = fn, declared = o.declared, names = {}, parser = C.parser, name = C.name, strict = fn.strict or F.strict}
      local boxes, idx = {}, {}
      for ref in pairs(fn.lazy.refs) do
        local v = lookup(ref)
        if v then
          local box = v.box or v.import
          if box then
            if not idx[box] then boxes[#boxes + 1] = box idx[box] = #boxes end
            site.names[ref] = {idx = idx[box], field = v.field, const = v.const, export = v.export}
          end
        end
      end
      site.nboxes = #boxes
      C.sites[#C.sites + 1] = site
      return H("LZ") .. "(" .. join("SITE[" .. #C.sites .. "], " .. fname .. ", " .. arity(fn), table.concat(boxes, ", ")) .. ")"
    end
    if fn.lazy then C.parser.lazy(fn) end
    scanUses(fn)
    if fn.name and not fn.method and not o.declared then
      -- named function expression: the name points to itself
      local t = temp()
      local nm = mangle(fn.name)
      emit("do")
      push()
      local v = {fnself = true, ref = nm}
      if F.lz[fn.name] or (fn.lz and fn.lz[fn.name]) then
        boxn = boxn + 1
        v.box, v.field = "B" .. boxn, nm
        v.ref = v.box .. "." .. nm
        emit("local " .. v.box .. " = {}")
      else emit("local " .. nm) end
      scope.vars[fn.name] = v
      local src = body(fn, o)
      emit(v.ref .. " = " .. closure(fn, src, fname))
      emit(t .. " = " .. v.ref)
      pop()
      emit("end")
      return t
    end
    return closure(fn, body(fn, o), fname)
  end

  local classn = 0
  function class(n, name)
    classn = classn + 1
    local id = classn
    local r = temp()
    emit("do")
    local parent = "false"
    if n.super then parent = temp(ex(n.super)) end
    push()
    local cls, proto = "K" .. id, "KP" .. id
    if n.name then
      declare({n.name})
      scope.vars[n.name].fnself = true
    end
    scope.priv = {}
    local pn = 0
    for _, m in ipairs(n.members) do
      if m.priv and not scope.priv[m.key] then
        pn = pn + 1
        local kind = m.kind == "field" and "field" or (m.kind == "method" and "method" or "accessor")
        local ref = "PK" .. id .. "_" .. pn
        scope.priv[m.key] = {kind = kind, ref = ref}
        emit("local " .. ref .. (kind == "method" and "" or " = {}"))
      end
    end
    local ctor = n.ctor
    emit("local " .. cls .. ", " .. proto .. " = " .. H("CLASS") .. "(" .. parent .. ", nil, " .. q(name or "") .. ", " .. (ctor and arity(ctor) or 0) .. ")")
    if n.name then emit(scope.vars[n.name].ref .. " = " .. cls) end
    local keys, fields = {}, {}
    for i, m in ipairs(n.members) do
      if m.kexpr then keys[i] = "KK" .. id .. "_" .. i emit("local " .. keys[i] .. " = " .. H("propkey") .. "(" .. ex(m.kexpr) .. ")")
      elseif m.key then keys[i] = q(m.key) end
    end
    local oldHome = F.home
    for i, m in ipairs(n.members) do
      local target = m.static and cls or proto
      if m.kind == "field" then
        if not m.static then fields[#fields + 1] = i end
      elseif m.kind ~= "block" then
        local f = func(m.value, m.key, {home = target, first = "this"})
        if m.priv then
          local p = scope.priv[m.key]
          if m.kind == "method" then emit(p.ref .. " = " .. f)
          else emit(p.ref .. "." .. m.kind .. " = " .. f) end
        else emit(H("METH") .. "(" .. target .. ", " .. keys[i] .. ", " .. f .. ', "' .. m.kind .. '")') end
      end
    end
    local function field_(m, i, obj)
      local mark, tm = #F.out, F.tmp
      local v = m.value and ex(m.value, false, m.key) or "nil"
      if m.priv then emit(H("PSET") .. "(" .. obj .. ", " .. priv(m.key).ref .. ", " .. v .. ")")
      else emit(H("DEFF") .. "(" .. obj .. ", " .. keys[i] .. ", " .. v .. ")") end
      close(mark, tm)
    end
    local function synthetic() return {params = {}, body = {}, lz = F.lz, strict = true} end
    local init
    if #fields > 0 then
      init = "KI" .. id
      emit("local " .. init .. " = " .. H("FN") .. "(" .. body(synthetic(), {home = proto, first = "this", prologue = function()
        for _, i in ipairs(fields) do field_(n.members[i], i, "this") end
      end}) .. ")")
    end
    local derived = n.super ~= nil
    local co = {first = "NT", ctor = true, cls = cls, nt = "NT", init = derived and init or nil, home = proto, epilogue = "do return this end",
      prologue = function()
        if derived then emit("local this") return end
        emit("local this = " .. H("CREATE") .. "(NT)")
        if init then emit(init .. "[true](this)") end
      end}
    local after = init and init .. "[true](this)\n" or ""
    local cf
    if ctor then
      if ctor.lazy then C.parser.lazy(ctor) end
      scanUses(ctor)
      cf = body(ctor, co)
    elseif derived then
      cf = "function(NT, ...)\nlocal this = " .. H("SUPER") .. "(" .. cls .. ", NT, ...)\n" .. after .. "do return this end\nend"
    else
      cf = "function(NT)\nlocal this = " .. H("CREATE") .. "(NT)\n" .. after .. "do return this end\nend"
    end
    emit(H("SETCT") .. "(" .. cls .. ", " .. cf .. ")")
    F.home = cls
    for i, m in ipairs(n.members) do
      if m.static and m.kind == "field" then
        emit("do end (" .. body(synthetic(), {home = cls, first = "this", prologue = function() field_(m, i, "this") end}) .. ")(" .. cls .. ")")
      elseif m.kind == "block" then
        scanUses(m.value)
        emit("do end (" .. body(m.value, {home = cls, first = "this"}) .. ")(" .. cls .. ")")
      end
    end
    F.home = oldHome
    emit(r .. " = " .. cls)
    pop()
    emit("end")
    return r
  end

  ------------------------------------------------------------ statements
  local S = {}
  stmts = {}
  function stmt(s)
    local mark, tm = #F.out, F.tmp
    F.depth = 0
    S[s.t](s)
    if #F.out > mark then
      close(mark, tm)
      if s.line then
        local l = F.out[mark + 1]
        local marker = " --L" .. s.line .. ":" .. (s.col or 1)
        if l:find("\n", 1, true) then F.out[mark + 1] = l:gsub("\n", marker .. "\n", 1)
        else F.out[mark + 1] = l .. marker end
      end
    end
    F.tmp = tm
  end
  function stmts.expr(e)
    if e.t == "Seq" then for _, x in ipairs(e.list) do stmt{t = "Expr", e = x} end return end
    local c = ex(e, true)
    if e.t == "Call" or e.t == "New" or e.t == "Tagged" then
      if c ~= "this" and not stable(c) then
        local isCall = c:sub(-1) == ")" and (c:find("^[%a_]") or c:sub(1, 1) == "(") and not c:find("^not ")
        if isCall then emit(c:sub(1, 1) == "(" and "do end " .. c or c) else temp(c) end
      end
    elseif not simple(c) and not stable(c) and c:find("[%(%[%.]") then temp(c) end
  end
  -- declares what belongs to the block, hoists functions and compiles
  function stmts.block(list)
    local lets, consts, fns = {}, {}, {}
    local top = scope == F.root
    for _, s in ipairs(list) do
      if s.t == "Var" and s.kind ~= "var" then
        for _, d in ipairs(s.decls) do patNames(d.pat, s.kind == "const" and consts or lets) end
      elseif s.t == "ClassDecl" then lets[#lets + 1] = s.name
      elseif s.t == "FnDecl" then
        fns[#fns + 1] = s
        if not top or C.module then lets[#lets + 1] = s.name end
      end
    end
    if top and C.module then
      for _, s in ipairs(list) do
        if s.export == true then
          if s.t == "Var" then for _, d in ipairs(s.decls) do local nm = {} patNames(d.pat, nm) for _, x in ipairs(nm) do F.exports[x] = x end end
          else F.exports[s.name] = s.name end
        elseif s.export == "default" then F.exports[s.name] = "default"
        elseif s.t == "Export" and not s.source then for _, sp in ipairs(s.specs) do F.exports[sp.loc] = sp.exported end end
      end
    end
    declare(lets, false, true)
    declare(consts, true, true)
    if top and C.module then
      for loc, exp in pairs(F.exports) do
        local v = lookup(loc)
        if v then v.export = field(H("EXP"), exp) end
      end
    end
    for _, s in ipairs(list) do if s.t == "Import" then stmt(s) end end
    for _, s in ipairs(fns) do
      local v = lookup(s.name)
      local tm = F.tmp
      local ref = v and v.ref or field(H("GO"), s.name)
      local f = func(s.fn, s.name, {declared = true})
      emit(ref .. " = " .. f .. (s.line and " --L" .. s.line .. ":" .. (s.col or 1) or ""))
      if v and v.export then emit(v.export .. " = " .. ref) end
      F.tmp = tm
    end
    for _, s in ipairs(list) do
      if s.t ~= "FnDecl" and s.t ~= "Import" then stmt(s) end
    end
  end
  local function scoped(list)
    push()
    stmts.block(list)
    pop()
  end
  local function sub(s)
    if s.t == "Block" then scoped(s.body)
    else scoped({s}) end
  end

  S.Empty = function() end
  S.FnDecl = function() end
  S.Expr = function(s) stmts.expr(s.e) end
  S.Block = function(s) emit("do") scoped(s.body) emit("end") end
  S.With = function(s)
    emit("do")
    boxn = boxn + 1
    local name = "W" .. boxn
    local o = ex(s.obj)
    emit("local " .. name .. " = " .. H("toObject") .. "(" .. o .. ")")
    scope = {vars = {}, parent = scope, with = name}
    scoped({s.body})
    pop()
    emit("end")
  end
  S.Var = function(s)
    for _, d in ipairs(s.decls) do
      local tm, mark = F.tmp, #F.out
      if d.init then
        local v, vt = ex(d.init, false, d.pat.name)
        bind(d.pat, v, vt)
        if s.kind ~= "var" and d.pat.t == "Id" and scope == F.root and not C.module then
          emit(field(H("LEX"), d.pat.name) .. " = " .. lookup(d.pat.name).ref)
        end
      elseif s.kind ~= "var" then bind(d.pat, "nil") end
      close(mark, tm)
    end
  end
  S.ClassDecl = function(s)
    local c = class(s.cls, s.name)
    bind({t = "Id", name = s.name}, c)
    if scope == F.root and not C.module then emit(field(H("LEX"), s.name) .. " = " .. c) end
  end
  S.Return = function(s)
    local v = s.arg and ex(s.arg) or (F.ctor and "this" or "nil")
    if F.ctor and s.arg then v = H("CRET") .. "(" .. v .. ", this)" end
    -- no tail call in the access: the error must find this line
    if v:find("^[PG]%(") then v = "(" .. v .. ")" end
    if F.try > 0 then
      F.signals[1] = true
      emit("do return 1, " .. v .. " end")
    else emit("do return " .. v .. " end") end
  end
  S.Throw = function(s) local c = ex(s.arg) emit(H("THROW") .. "(" .. c .. ")") end
  S.If = function(s)
    local c = test(s.c)
    emit("if " .. c .. " then")
    sub(s.a)
    if s.b then
      emit("else")
      sub(s.b)
    end
    emit("end")
  end

  -- jumps
  local jumpn = 0
  local function jump(kind, label)
    local J = F.jumps
    local target
    for i = #J, 1, -1 do
      local j = J[i]
      if label then
        if j.labels[label] then target = j break end
      elseif j.kind == "loop" or (j.kind == "switch" and kind == "break") then target = j break end
    end
    if not target then R.syntax("Illegal " .. kind .. " statement") end
    if target.try < F.try then
      local code = target.id * 2 + (kind == "break" and 0 or 1)
      F.signals[code] = {kind, label}
      emit("do return " .. code .. " end")
      return
    end
    local inner
    for i = #J, 1, -1 do if J[i].kind ~= "label" then inner = J[i] break end end
    if kind == "break" then
      if target == inner and target.kind ~= "label" then emit("do break end")
      else target.brk = true emit("goto BR" .. target.id) end
    else
      target.cont = true
      emit("goto CT" .. target.id)
    end
  end
  S.Break = function(s) jump("break", s.label) end
  S.Continue = function(s) jump("continue", s.label) end
  local function enter(kind, labels)
    jumpn = jumpn + 1
    local j = {kind = kind, id = jumpn, try = F.try, labels = labels or {}}
    F.jumps[#F.jumps + 1] = j
    return j
  end
  local function leave(j)
    F.jumps[#F.jumps] = nil
    if j.brk then emit("::BR" .. j.id .. "::") end
  end
  S.Label = function(s)
    local labels = {[s.name] = true}
    local b = s.body
    while b.t == "Label" do labels[b.name] = true b = b.body end
    if b.t == "For" or b.t == "ForOf" or b.t == "ForIn" or b.t == "While" or b.t == "DoWhile" then
      F.labels = labels
      stmt(b)
    else
      local j = enter("label", labels)
      emit("do")
      sub(b)
      emit("end")
      leave(j)
    end
  end
  local function loop()
    local labels = F.labels
    F.labels = nil
    return enter("loop", labels)
  end
  local function loopBody(j, s)
    emit("do")
    sub(s.body)
    emit("end")
    if j.cont then emit("::CT" .. j.id .. "::") end
  end
  local function condBreak(e)
    local tm, mark = F.tmp, #F.out
    local c = test(e)
    emit("if not " .. pre(c) .. " then break end")
    close(mark, tm)
  end
  S.While = function(s)
    local j = loop()
    emit("while true do")
    tick()
    condBreak(s.test)
    loopBody(j, s)
    emit("end")
    leave(j)
  end
  S.DoWhile = function(s)
    local j = loop()
    emit("while true do")
    tick()
    loopBody(j, s)
    condBreak(s.test)
    emit("end")
    leave(j)
  end
  local function hasFn(n)
    if n.t == "Fn" or n.t == "Class" or n.lazy then return true end
    for _, v in pairs(n) do if type(v) == "table" and hasFn(v) then return true end end
  end
  -- for (let i = a; i < b; i++) becomes a numeric for
  local function numericFor(s)
    local init, t, u = s.init, s.test, s.update
    if not (init and init.t == "Var" and init.kind == "let" and #init.decls == 1 and t and u and t.t == "Binary" and CMP[t.op]) then return end
    local d = init.decls[1]
    local name = d.pat.name
    if not (name and d.init and t.l.t == "Id" and t.l.name == name) or s.assigned[name] or F.lz[name] then return end
    local lim = t.r
    if not (lim.t == "Num" or (lim.t == "Id" and not s.assigned[lim.name] and lookup(lim.name) and not lookup(lim.name).box)) then return end
    if not (d.init.t == "Num" or (d.init.t == "Id" and lookup(d.init.name) and lookup(d.init.name).num)) then return end
    local step
    if u.t == "Update" and u.target.name == name then step = u.op == "++" and 1 or -1
    elseif u.t == "Assign" and u.target.name == name and u.value.t == "Num" and (u.op == "+=" or u.op == "-=") then
      step = u.op == "+=" and u.value.v or -u.value.v
    end
    if not step or step == 0 or (step > 0) ~= (t.op:sub(1, 1) == "<") then return end
    local c = ex(d.init)
    local j = loop()
    local l, lt = ex(lim)
    if lt ~= "num" then l = temp(H("TN") .. "(" .. l .. ")") end
    push()
    local v = mangle(name)
    scope.vars[name] = {ref = v, num = true}
    emit("for " .. v .. " = " .. c .. ", " .. l .. ", " .. numlit(step) .. " do")
    tick()
    if #t.op == 1 then emit("if " .. v .. (step > 0 and " >= " or " <= ") .. l .. " then break end") end
    loopBody(j, s)
    emit("end")
    leave(j)
    pop()
    return true
  end
  S.For = function(s)
    local labels = F.labels
    if numericFor(s) then return end
    F.labels = labels
    push()
    local init = s.init
    local per = {}
    emit("do")
    if init then
      if init.t == "Var" and init.kind ~= "var" then
        local nm = {}
        for _, d in ipairs(init.decls) do patNames(d.pat, nm) end
        declare(nm, init.kind == "const", true)
        if init.kind == "let" and hasFn(s) then per = nm end
      end
      stmt(init)
    end
    local j = loop()
    local carry = {}
    for i, name in ipairs(per) do carry[i] = temp(lookup(name).ref) end
    local first = #per > 0 and temp("true")
    emit("while true do")
    tick()
    if first then
      push()
      declare(per, false, true)
      for i, name in ipairs(per) do emit(lookup(name).ref .. " = " .. carry[i]) end
      if s.update then
        emit("if not " .. first .. " then")
        stmt{t = "Expr", e = s.update}
        emit("end")
      end
      emit(first .. " = false")
    end
    if s.test then condBreak(s.test) end
    loopBody(j, s)
    if first then
      for i, name in ipairs(per) do emit(carry[i] .. " = " .. lookup(name).ref) end
      pop()
    elseif s.update then stmt{t = "Expr", e = s.update} end
    emit("end")
    leave(j)
    emit("end")
    pop()
  end
  local function forEach(s, iter)
    local r = ex(s.right)
    local j = loop()
    local x = tname()
    emit("for _, " .. x .. " in " .. H(iter) .. "(" .. r .. ") do")
    tick()
    push()
    if s.kind and s.kind ~= "var" then
      local nm = {}
      patNames(s.left, nm)
      declare(nm)
    end
    local tm, mark = F.tmp, #F.out
    bind(s.left, x)
    close(mark, tm)
    loopBody(j, s)
    pop()
    emit("end")
    leave(j)
  end
  S.ForOf = function(s) forEach(s, s.await and "AITER" or "ITER") end
  S.ForIn = function(s) forEach(s, "FORIN") end

  S.Switch = function(s)
    local d = temp(ex(s.disc))
    local c = temp()
    push()
    local lets = {}
    for _, cs in ipairs(s.cases) do
      for _, x in ipairs(cs.body) do
        if x.t == "Var" and x.kind ~= "var" then for _, dd in ipairs(x.decls) do patNames(dd.pat, lets) end
        elseif x.t == "FnDecl" or x.t == "ClassDecl" then lets[#lets + 1] = x.name end
      end
    end
    emit("do")
    declare(lets, false, true)
    for i, cs in ipairs(s.cases) do
      if cs.test then
        emit("if " .. c .. " == nil then")
        local tm, mark = F.tmp, #F.out
        local v = ex(cs.test)
        emit("if " .. d .. " == " .. v .. " then " .. c .. " = " .. i .. " end")
        close(mark, tm)
        emit("end")
      end
    end
    emit(c .. " = " .. c .. " or " .. (s.default or #s.cases + 1))
    local j = enter("switch", F.labels)
    F.labels = nil
    emit("repeat")
    for i, cs in ipairs(s.cases) do
      if #cs.body > 0 then
        emit("if " .. c .. " <= " .. i .. " then")
        for _, x in ipairs(cs.body) do
          if x.t == "FnDecl" then local f = func(x.fn, x.name, {declared = true}) emit(lookup(x.name).ref .. " = " .. f) else stmt(x) end
        end
        emit("end")
      end
    end
    emit("until true")
    leave(j)
    emit("end")
    pop()
  end

  S.Try = function(s)
    local ok, a, b = tname(), tname(), tname()
    local signals = {}
    local function protected(gen)
      local old = F.signals
      F.signals = signals
      F.try = F.try + 1
      gen()
      F.try = F.try - 1
      F.signals = old
      emit("end)")
    end
    emit("local " .. ok .. ", " .. a .. ", " .. b .. " = " .. H("PC") .. "(function()")
    protected(function() scoped(s.block) end)
    local function handler()
      push()
      if s.param then
        local nm = {}
        patNames(s.param, nm)
        declare(nm)
        local e = temp(H("CATCH") .. "(" .. a .. ")")
        bind(s.param, e)
      else emit(H("CATCH") .. "(" .. a .. ")") end
      stmts.block(s.handler)
      pop()
    end
    local function dispatch()
      local codes = {}
      for k in pairs(signals) do codes[#codes + 1] = k end
      table.sort(codes)
      for _, code in ipairs(codes) do
        emit("if " .. a .. " == " .. code .. " then")
        if code == 1 then
          if F.try > 0 then F.signals[1] = true emit("do return 1, " .. b .. " end")
          else emit("do return " .. b .. " end") end
        else jump(signals[code][1], signals[code][2]) end
        emit("end")
      end
    end
    if not s.finalizer then
      emit("if not " .. ok .. " then")
      handler()
      emit("else")
      dispatch()
      emit("end")
    else
      if s.handler then
        emit("if not " .. ok .. " and " .. H("catchable") .. "(" .. a .. ") then")
        emit(ok .. ", " .. a .. ", " .. b .. " = " .. H("PC") .. "(function()")
        protected(handler)
        emit("end")
      end
      emit("if not " .. ok .. " and " .. H("isfatal") .. "(" .. a .. ") then " .. H("ERR") .. "(" .. a .. ", 0) end")
      emit("do")
      scoped(s.finalizer)
      emit("end")
      emit("if not " .. ok .. " then " .. H("ERR") .. "(" .. a .. ", 0) end")
      dispatch()
    end
  end

  S.Import = function(s)
    boxn = boxn + 1
    local m = "M" .. boxn
    emit("local " .. m .. " = " .. H("IMPORT") .. "(" .. q(s.source) .. ", " .. q(C.name) .. ")")
    for _, sp in ipairs(s.specs) do
      if sp.imported then
        scope.vars[sp.loc] = {ref = field(m, sp.imported), import = m, field = sp.imported, const = true}
      else
        declare({sp.loc}, true)
        emit(scope.vars[sp.loc].ref .. " = " .. m)
      end
    end
  end
  S.ExportDefault = function(s) local c = ex(s.e, false, "default") emit(H("EXP") .. '["default"] = ' .. c) end
  S.Export = function(s)
    if s.source then
      for _, sp in ipairs(s.specs) do
        emit(H("REEXP") .. "(" .. H("EXP") .. ", " .. H("IMPORT") .. "(" .. q(s.source) .. ", " .. q(C.name) .. "), " .. q(sp.loc) .. ", " .. q(sp.exported) .. ")")
      end
    else
      for _, sp in ipairs(s.specs) do
        local c = ex({t = "Id", name = sp.loc})
        emit(field(H("EXP"), sp.exported) .. " = " .. c)
      end
    end
  end
  S.ExportAll = function(s)
    local m = H("IMPORT") .. "(" .. q(s.source) .. ", " .. q(C.name) .. ")"
    if s.name then emit(field(H("EXP"), s.name) .. " = " .. m)
    else emit(H("REEXP") .. "(" .. H("EXP") .. ", " .. m .. ")") end
  end

  -- assembles the chunk: locals for the helpers used
  local function finish(main)
    local head = {"local H, SITE = ..."}
    local names = {}
    used.NZ, used.INF, used.NAN = nil, nil, nil
    for k in pairs(used) do names[#names + 1] = k end
    table.sort(names)
    for i = 1, C.flat and 0 or #names, 10 do
      local l, r = {}, {}
      for k = i, math.min(i + 9, #names) do l[#l + 1] = names[k] r[#r + 1] = "H." .. names[k] end
      head[#head + 1] = "local " .. table.concat(l, ", ") .. " = " .. table.concat(r, ", ")
    end
    head[#head + 1] = C.flat and "local TC = 0" or "local TC, NZ, INF, NAN = 0, H.NZ, H.INF, H.NAN"
    if #shapes > 0 then
      head[#head + 1] = "local SH = {}"
      for i, s in ipairs(shapes) do head[#head + 1] = "SH[" .. i .. "] = H.SHAPE{" .. s .. "}" end
    end
    if tplsites > 0 then head[#head + 1] = "local TS = {}" end
    return table.concat(head, "\n") .. "\n" .. main
  end

  local G = {}
  function G.program(prog)
    F = {out = {}, tmp = 0, depth = 0, lz = prog.lz, node = prog, jumps = {}, try = 0, signals = {}, strict = prog.strict, exports = {}}
    push()
    F.root = scope
    local vars = {}
    for _, s in ipairs(prog.body) do varNames(s, vars) end
    -- module: var names are locals; script: they go to the global object
    if C.module then declare(vars)
    else for _, v in ipairs(vars) do emit(H("DECL") .. "(" .. q(v) .. ")") end end
    local list = prog.body
    local last = list[#list]
    if last and last.t == "Expr" and not C.module then
      -- value of the last expression
      list[#list] = {t = "Return", arg = last.e, line = last.line, col = last.col}
    end
    stmts.block(list)
    local main = table.concat(F.out, "\n")
    if C.module then
      local f = "function(this, EXP)\n" .. main .. "\nend"
      if prog.async then f = H("AFN") .. "(" .. f .. ")" end
      used.EXP = nil
      return finish("return " .. f)
    end
    H("GO")
    return finish("local this = GO\nreturn function()\n" .. main .. "\nend")
  end
  function G.lazy(site)
    local fn = site.fn
    F = {out = {}, tmp = 0, depth = 0, lz = {}, jumps = {}, try = 0, signals = {}, strict = site.strict}
    push()
    local exportsUsed = false
    for name, v in pairs(site.names) do
      scope.vars[name] = {box = "U" .. v.idx, field = v.field, ref = field("U" .. v.idx, v.field), const = v.const, export = v.export}
      if v.export then exportsUsed = true end
    end
    if fn.lazy then C.parser.lazy(fn) end
    F.lz = fn.lz or {}
    fn.lazy = nil
    scanUses(fn)
    local f
    -- in an expression, the name is its own even if an outer one has the same name;
    -- in a declaration the name is the outer variable
    if fn.name and not fn.method and not site.declared then
      push()
      declare({fn.name})
      scope.vars[fn.name].fnself = true
      local self = scope.vars[fn.name].ref
      local src = body(fn, {})
      emit(self .. " = " .. closure(fn, src, q(fn.name)))
      f = "return " .. self .. "[true]"
    else
      f = "return " .. wrapAsync(fn, body(fn, {}))
    end
    local ups = {}
    for i = 1, site.nboxes do ups[i] = "U" .. i end
    local main = "return function(" .. table.concat(ups, ", ") .. ")\n" .. table.concat(F.out, "\n") .. "\n" .. f .. "\nend"
    if exportsUsed then used.EXP = nil end
    return finish(main)
  end
  return G
end
R.generator = generator
end
