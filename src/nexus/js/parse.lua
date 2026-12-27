-- tokens -> AST. Large function bodies become "lazy" (only their references are collected)
return function(R)
local LAZY_MIN = 20
local ASSIGN = {}
for w in ("= += -= *= /= %= **= <<= >>= >>>= &= |= ^= &&= ||= ??="):gmatch("%S+") do ASSIGN[w] = true end
local PREC = {["??"] = 1, ["||"] = 2, ["&&"] = 3, ["|"] = 4, ["^"] = 5, ["&"] = 6, ["=="] = 7, ["!="] = 7, ["==="] = 7, ["!=="] = 7,
  ["<"] = 8, [">"] = 8, ["<="] = 8, [">="] = 8, ["instanceof"] = 8, ["in"] = 8, ["<<"] = 9, [">>"] = 9, [">>>"] = 9,
  ["+"] = 10, ["-"] = 10, ["*"] = 11, ["/"] = 11, ["%"] = 11, ["**"] = 12}

-- parses the token range starting at "from"; fc = function context
function R.parser(K, tick)
  local T, V, L, N, M = K.T, K.V, K.L, K.N, K.M
  local function use(k) K, T, V, L, N, M = k, k.T, k.V, k.L, k.N, k.M end
  local p = 1
  local fc = {async = false, gen = false, lz = {}}
  local inClass, noIn = 0, false
  local loops = {}
  local P = {}
  local function fail(msg) R.syntax(msg or ("Unexpected token '" .. tostring(V[p]) .. "'"), L[p]) end
  local function is(v) return V[p] == v and (T[p] == "p" or T[p] == "name") end
  local function eat(v) if is(v) then p = p + 1 return true end return false end
  local function need(v) if not eat(v) then fail() end end
  local function semi()
    if eat(";") then return end
    if V[p] == "}" or T[p] == "eof" or N[p] then return end
    fail()
  end
  local function ident()
    if T[p] ~= "name" then fail() end
    p = p + 1
    return V[p - 1]
  end
  local function assigned(name) for i = 1, #loops do loops[i][name] = true end end
  local statement0
  local assign, expression, statement, unary, lhs, block, funcRest, classRest, binding, primary

  local function toPattern(e)
    local t = e.t
    if t == "Id" then assigned(e.name) return e
    elseif t == "Member" then return e
    elseif t == "Assign" and e.op == "=" then return {t = "Default", pat = e.target, def = e.value}
    elseif t == "Default" or t == "ArrPat" or t == "ObjPat" then return e
    elseif t == "Arr" then
      local r = {t = "ArrPat", els = {}, n = e.n}
      for i = 1, e.n do
        local x = e.els[i]
        if x and x.t == "Spread" then r.rest = toPattern(x.arg) r.n = i - 1
        elseif x then r.els[i] = toPattern(x) end
      end
      return r
    elseif t == "Obj" then
      local r = {t = "ObjPat", props = {}}
      for _, x in ipairs(e.props) do
        if x.kind == "spread" then r.rest = toPattern(x.value)
        else r.props[#r.props + 1] = {key = x.key, kexpr = x.kexpr, value = toPattern(x.value)} end
      end
      return r
    end
    fail("Invalid destructuring assignment target")
  end

  -- property key: static name or expression
  local function propName()
    local t = T[p]
    if (t == "name" or t == "str") and not (V[p] == "BigInt" and V[p + 1] == "(" and V[p + 4] == ":") then p = p + 1 return V[p - 1]
    elseif t == "num" then p = p + 1 return R.numstr(V[p - 1])
    elseif t == "priv" then p = p + 1 return V[p - 1], nil, true
    elseif V[p] == "BigInt" and V[p + 1] == "(" and T[p + 2] == "str" and V[p + 4] == ":" then p = p + 4 return V[p - 2] -- key 1n
    elseif V[p] == "?" and V[p + 1] == ":" then p = p + 1 return "?" -- name outside Latin-1
    elseif eat("[") then
      local saved = noIn
      noIn = false
      local e = assign()
      noIn = saved
      need("]")
      return nil, e
    end
    fail()
  end

  -- names referenced between tokens a and b
  local function collect(a, b, set)
    local special = false
    for i = a, b do
      if T[i] == "name" then
        local v = V[i]
        if not (V[i - 1] == "." or V[i - 1] == "?.") or T[i - 1] ~= "p" then
          set[v] = true
          if v == "this" or v == "arguments" or v == "super" then special = true end
        end
      elseif T[i] == "lazy" then
        for v in pairs(V[i].refs) do
          set[v] = true
          if v == "this" or v == "arguments" or v == "super" then special = true end
        end
      end
    end
    return special
  end

  local function params()
    local list = {}
    need("(")
    local saved = noIn
    noIn = false
    while not is(")") do
      if eat("...") then list.rest = binding()
      else
        local x = binding()
        if eat("=") then x = {t = "Default", pat = x, def = assign()} end
        list[#list + 1] = x
      end
      if not eat(",") then break end
    end
    need(")")
    noIn = saved
    return list
  end

  local function strictBody() return T[p] == "str" and V[p] == "use strict" end

  -- body "{...}": lazy when large; start = first token of the function
  local function body(fn, start)
    local close = M[p]
    if not close then fail() end
    need("{")
    local saved = fc
    -- middle part the lexer did not keep: it can only be read later
    local part = T[p] == "lazy" and V[p]
    local lazy = part or inClass == 0 and close - p > LAZY_MIN
    if lazy then
      local refs = {}
      local special = collect(start, close, refs)
      -- every use of a parameter's name in here belongs to the parameter, not to an outer variable
      for _, x in ipairs(fn.params or {}) do if x.t == "Id" then refs[x.name] = nil end end
      if fn.params and fn.params.rest and fn.params.rest.t == "Id" then refs[fn.params.rest.name] = nil end
      -- arrows using this/arguments and methods using super need the parent's scope
      if special and fn.arrow and not part then lazy = false
      elseif refs["super"] then lazy = false
      else
        -- the tokens go into a function: whoever walks the tree must not pass through them
        local toks = K
        fn.lazy = {from = p, to = close, refs = refs, part = part, toks = function() return toks end}
        for k in pairs(refs) do saved.lz[k] = true end
        p = close + 1
        return
      end
    end
    fc = {async = fn.async, gen = fn.gen, lz = {}}
    fn.strict = fn.strict or strictBody()
    local sl, sn = loops, noIn
    loops, noIn = {}, false
    local list = {}
    while not is("}") do list[#list + 1] = statement() end
    need("}")
    loops, noIn = sl, sn
    fn.body, fn.lz = list, fc.lz
    for k in pairs(fc.lz) do saved.lz[k] = true end
    fc = saved
  end

  function funcRest(fn, start)
    local sa, sg = fc.async, fc.gen
    fc.async, fc.gen = fn.async, fn.gen
    local outer, lz = fc.lz, {}
    fc.lz = lz
    fn.params = params()
    fc.lz = outer
    fc.async, fc.gen = sa, sg
    body(fn, start)
    for k in pairs(lz) do outer[k] = true if fn.lz then fn.lz[k] = true end end
    return fn
  end

  local function func(async, start)
    local fn = {t = "Fn", async = async, line = L[p]}
    need("function")
    fn.gen = eat("*")
    if T[p] == "name" then fn.name = ident() end
    return funcRest(fn, start)
  end

  local function arrowRest(prms, async, start)
    local fn = {t = "Fn", arrow = true, async = async, params = prms, line = L[p]}
    need("=>")
    if is("{") then body(fn, start)
    else
      local saved = fc
      fc = {async = async, gen = false, lz = {}}
      local e = assign()
      fn.body = {{t = "Return", arg = e, line = fn.line, col = col}}
      fn.lz = fc.lz
      for k in pairs(fc.lz) do saved.lz[k] = true end
      fc = saved
    end
    return fn
  end

  function classRest()
    local c = {t = "Class", members = {}, line = L[p]}
    need("class")
    if T[p] == "name" and V[p] ~= "extends" then c.name = ident() end
    if eat("extends") then c.super = lhs() end
    need("{")
    inClass = inClass + 1
    while not eat("}") do
      if not eat(";") then
        local m = {line = L[p]}
        local function modifier(w)
          if is(w) and not (V[p + 1] == "(" or V[p + 1] == "=" or V[p + 1] == ";" or V[p + 1] == "}") and not (w ~= "static" and N[p + 1]) then p = p + 1 return true end
        end
        m.static = modifier("static")
        if m.static and is("{") then
          m.kind = "block"
          local fn = {t = "Fn", arrow = false, params = {}, strict = true}
          body(fn, p)
          m.value = fn
        else
          local async = modifier("async")
          local gen = eat("*")
          local kind = modifier("get") and "get" or modifier("set") and "set"
          m.key, m.kexpr, m.priv = propName()
          if is("(") then
            local fn = {t = "Fn", async = async, gen = gen, strict = true, method = true, line = m.line, name = m.key}
            funcRest(fn, p)
            m.kind, m.value = kind or "method", fn
            if m.key == "constructor" and not m.static and not m.priv then c.ctor = fn m = nil end
          else
            m.kind = "field"
            if eat("=") then
              local saved = fc
              fc = {async = false, gen = false, lz = {}}
              m.value = assign()
              for k in pairs(fc.lz) do saved.lz[k] = true end
              fc = saved
            end
            semi()
          end
        end
        if m then c.members[#c.members + 1] = m end
      end
    end
    inClass = inClass - 1
    return c
  end

  local function arrayLit()
    need("[")
    local els, n = {}, 0
    local saved = noIn
    noIn = false
    while not eat("]") do
      n = n + 1
      if is(",") then els[n] = false p = p + 1
      else
        if eat("...") then els[n] = {t = "Spread", arg = assign()} else els[n] = assign() end
        if not eat(",") then need("]") break end
      end
    end
    noIn = saved
    return {t = "Arr", els = els, n = n}
  end

  local function arguments() -- after the "("
    local args, saved = {}, noIn
    noIn = false
    while not eat(")") do
      if eat("...") then args[#args + 1] = {t = "Spread", arg = assign()} else args[#args + 1] = assign() end
      if not eat(",") then need(")") break end
    end
    noIn = saved
    return args
  end

  local function objectLit()
    need("{")
    local props = {}
    local saved = noIn
    noIn = false
    while not eat("}") do
      if eat("...") then props[#props + 1] = {kind = "spread", value = assign()}
      else
        local x = {line = L[p]}
        local async, gen, kind
        local nx = V[p + 1]
        local modified = not (nx == "(" or nx == ":" or nx == "," or nx == "}" or nx == "=")
        if is("async") and modified and not N[p + 1] then p = p + 1 async = true end
        if eat("*") then gen = true end
        if (is("get") or is("set")) and modified then kind = V[p] p = p + 1 end
        local start, t = p, T[p]
        x.key, x.kexpr = propName()
        if is("(") then
          local fn = {t = "Fn", async = async, gen = gen, method = true, line = x.line, name = x.key}
          funcRest(fn, p)
          x.kind, x.value = kind or "method", fn
        elseif eat(":") then x.kind, x.value = "init", assign()
        else
          if t ~= "name" then fail() end
          x.kind, x.value = "init", {t = "Id", name = x.key, line = L[start]}
          if eat("=") then x.value = {t = "Default", pat = x.value, def = assign()} end
        end
        props[#props + 1] = x
      end
      if not eat(",") then need("}") break end
    end
    noIn = saved
    return {t = "Obj", props = props}
  end

  local function template()
    local q, raw, ex = {}, {}, {}
    local kind = "tpl"
    while true do
      if T[p] ~= kind then fail() end
      kind = "tplm"
      local v = V[p]
      p = p + 1
      q[#q + 1], raw[#raw + 1] = v.c, v.r
      if v.tail then break end
      ex[#ex + 1] = expression()
    end
    return {t = "Tpl", q = q, raw = raw, ex = ex}
  end

  function primary()
    local t, v, line = T[p], V[p], L[p]
    if t == "num" then p = p + 1 return {t = "Num", v = v}
    elseif t == "str" then p = p + 1 return {t = "Str", v = v}
    elseif t == "tpl" then return template()
    elseif t == "regex" then p = p + 1 return {t = "Regex", src = v[1], flags = v[2], line = line}
    elseif t == "priv" then p = p + 1 return {t = "PrivName", name = v}
    elseif t == "p" then
      if v == "(" then
        local start, close = p, M[p]
        if V[close + 1] == "=>" then return arrowRest(params(), false, start) end
        p = p + 1
        local saved = noIn
        noIn = false
        local e = expression()
        noIn = saved
        need(")")
        if e.t == "Id" or e.t == "Member" then return e end
        return {t = "Paren", e = e}
      elseif v == "[" then return arrayLit()
      elseif v == "{" then return objectLit() end
      fail()
    elseif t ~= "name" then fail() end
    if v == "function" then return func(false, p)
    elseif v == "class" then return classRest()
    elseif v == "this" then p = p + 1 return {t = "This"}
    elseif v == "null" then p = p + 1 return {t = "Null"}
    elseif v == "true" or v == "false" then p = p + 1 return {t = "Bool", v = v == "true"}
    elseif v == "new" then
      p = p + 1
      if eat(".") then ident() return {t = "NewTarget"} end
      local callee
      if is("new") then callee = primary() else callee = primary() end
      while true do
        if eat(".") then
          if T[p] == "priv" then callee = {t = "Member", o = callee, priv = V[p]} p = p + 1
          else callee = {t = "Member", o = callee, name = ident()} end
        elseif eat("[") then callee = {t = "Member", o = callee, e = expression()} need("]")
        else break end
      end
      return {t = "New", f = callee, args = eat("(") and arguments() or {}, line = line}
    elseif v == "super" then p = p + 1 return {t = "Super"}
    elseif v == "import" then
      p = p + 1
      if eat(".") then ident() return {t = "ImportMeta"} end
      need("(")
      local a = assign()
      if eat(",") and not is(")") then assign() eat(",") end
      need(")")
      return {t = "ImportCall", arg = a}
    elseif v == "async" then
      local nx = V[p + 1]
      if nx == "function" and not N[p + 1] then p = p + 1 return func(true, p - 1) end
      if not N[p + 1] then
        if T[p + 1] == "name" and V[p + 2] == "=>" then
          local start = p
          p = p + 1
          return arrowRest({{t = "Id", name = ident()}}, true, start)
        end
        if nx == "(" and V[(M[p + 1] or 0) + 1] == "=>" then
          local start = p
          p = p + 1
          local sa = fc.async
          fc.async = true
          local prms = params()
          fc.async = sa
          return arrowRest(prms, true, start)
        end
      end
    end
    if V[p + 1] == "=>" and T[p + 1] == "p" then
      p = p + 1
      return arrowRest({{t = "Id", name = v}}, false, p - 1)
    end
    p = p + 1
    return {t = "Id", name = v, line = line}
  end

  -- member/call, with optional chaining
  function lhs()
    local e = primary()
    local chain = false
    while true do
      local v, line = V[p], L[p]
      if T[p] == "tpl" then e = {t = "Tagged", f = e, quasi = template(), line = line}
      elseif T[p] ~= "p" then break
      elseif v == "." then
        p = p + 1
        if T[p] == "priv" then e = {t = "Member", o = e, priv = V[p], line = line} p = p + 1
        else e = {t = "Member", o = e, name = ident(), line = line} end
      elseif v == "[" then
        p = p + 1
        local saved = noIn
        noIn = false
        e = {t = "Member", o = e, e = expression(), line = line}
        noIn = saved
        need("]")
      elseif v == "(" then
        p = p + 1
        e = {t = "Call", f = e, args = arguments(), line = line}
      elseif v == "?." then
        p = p + 1
        chain = true
        if is("(") or is("[") then
          -- the next loop handles the call/index
          local save = e
          if eat("[") then e = {t = "Member", o = save, e = expression(), opt = true, line = line} need("]")
          else
            p = p + 1
            e = {t = "Call", f = save, args = arguments(), opt = true, line = line}
          end
        elseif T[p] == "priv" then e = {t = "Member", o = e, priv = V[p], opt = true, line = line} p = p + 1
        else e = {t = "Member", o = e, name = ident(), opt = true, line = line} end
      else break end
    end
    if chain then e = {t = "Chain", e = e} end
    return e
  end

  function unary()
    local t, v, line = T[p], V[p], L[p]
    if t == "p" then
      if v == "!" or v == "-" or v == "+" or v == "~" then p = p + 1 return {t = "Unary", op = v, arg = unary(), line = line}
      elseif v == "++" or v == "--" then
        p = p + 1
        local a = unary()
        if a.t == "Id" then assigned(a.name) end
        return {t = "Update", op = v, prefix = true, target = a, line = line}
      end
    elseif t == "name" then
      if v == "typeof" or v == "void" or v == "delete" then p = p + 1 return {t = "Unary", op = v, arg = unary(), line = line}
      elseif v == "await" and (fc.async or fc.top) then p = p + 1 fc.awaited = true return {t = "Await", arg = unary(), line = line}
      end
    end
    local e = lhs()
    if (V[p] == "++" or V[p] == "--") and T[p] == "p" and not N[p] then
      if e.t == "Id" then assigned(e.name) end
      e = {t = "Update", op = V[p], target = e, line = line}
      p = p + 1
    end
    return e
  end

  local function binary(min)
    local left = unary()
    while true do
      local v = V[p]
      local prec = (T[p] == "p" or v == "in" or v == "instanceof") and T[p] ~= "str" and PREC[v]
      if not prec or prec < min or (v == "in" and noIn) then return left end
      local line = L[p]
      p = p + 1
      local right = binary(v == "**" and prec or prec + 1)
      left = {t = (v == "&&" or v == "||" or v == "??") and "Logical" or "Binary", op = v, l = left, r = right, line = line}
    end
  end

  function assign()
    if T[p] == "name" and V[p] == "yield" and fc.gen then
      local line = L[p]
      p = p + 1
      local delegate = eat("*")
      local a
      local v = V[p]
      if not N[p] and not (T[p] == "eof" or (T[p] == "p" and (v == ")" or v == "]" or v == "}" or v == "," or v == ";" or v == ":" or v == "?"))) then a = assign() end
      if delegate and not a then a = assign() end
      return {t = "Yield", arg = a, delegate = delegate, line = line}
    end
    local e = binary(1)
    if T[p] == "p" then
      local v = V[p]
      if v == "?" then
        local line = L[p]
        p = p + 1
        local saved = noIn
        noIn = false
        local a = assign()
        noIn = saved
        need(":")
        return {t = "Cond", c = e, a = a, b = assign(), line = line}
      elseif ASSIGN[v] then
        local line = L[p]
        p = p + 1
        if v == "=" and (e.t == "Arr" or e.t == "Obj") then e = toPattern(e)
        elseif e.t == "Id" then assigned(e.name)
        elseif e.t ~= "Member" then fail("Invalid left-hand side in assignment") end
        return {t = "Assign", op = v, target = e, value = assign(), line = line}
      end
    end
    return e
  end

  function expression()
    local e = assign()
    if is(",") then
      local list = {e}
      while eat(",") do list[#list + 1] = assign() end
      return {t = "Seq", list = list}
    end
    return e
  end

  function binding()
    if is("[") or is("{") then return toPattern(primary()) end
    return {t = "Id", name = ident()}
  end

  local function varDecl(kind)
    local d = {t = "Var", kind = kind, decls = {}, line = L[p - 1]}
    repeat
      local target = binding()
      local init
      if eat("=") then init = assign() end
      d.decls[#d.decls + 1] = {pat = target, init = init}
    until not eat(",")
    return d
  end

  function block()
    need("{")
    local list = {}
    while not eat("}") do list[#list + 1] = statement() end
    return list
  end

  local function paren()
    need("(")
    local e = expression()
    need(")")
    return e
  end

  local function loopBody(node)
    local set = {}
    loops[#loops + 1] = set
    node.body = statement()
    loops[#loops] = nil
    node.assigned = set
    return node
  end

  local function forStmt(line)
    local aw = eat("await")
    if aw then fc.awaited = true end
    need("(")
    local init, kind
    noIn = true
    if (is("var") or is("const") or (is("let") and (T[p + 1] == "name" or V[p + 1] == "[" or V[p + 1] == "{"))) then
      kind = V[p]
      p = p + 1
      local target = binding()
      if is("of") or is("in") then
        local of = V[p] == "of"
        p = p + 1
        noIn = false
        local right = of and assign() or expression()
        need(")")
        return loopBody({t = of and "ForOf" or "ForIn", kind = kind, left = target, right = right, await = aw, line = line})
      end
      local first
      if eat("=") then first = assign() end
      init = {t = "Var", kind = kind, decls = {{pat = target, init = first}}, line = line}
      while eat(",") do
        local x = binding()
        local v
        if eat("=") then v = assign() end
        init.decls[#init.decls + 1] = {pat = x, init = v}
      end
    elseif not is(";") then
      local e = expression()
      if is("of") or is("in") then
        local of = V[p] == "of"
        p = p + 1
        noIn = false
        local right = of and assign() or expression()
        need(")")
        return loopBody({t = of and "ForOf" or "ForIn", left = toPattern(e), right = right, await = aw, line = line})
      end
      init = {t = "Expr", e = e, line = line}
    end
    noIn = false
    need(";")
    local node = {t = "For", init = init, kind = kind, line = line}
    local set = {}
    loops[#loops + 1] = set
    if not is(";") then node.test = expression() end
    need(";")
    if not is(")") then
      loops[#loops] = nil
      node.update = expression()
      loops[#loops + 1] = set
    end
    need(")")
    node.body = statement()
    loops[#loops] = nil
    node.assigned = set
    return node
  end

  function statement()
    local col = K.C[p]
    local s = statement0()
    s.col = col
    return s
  end
  function statement0()
    tick()
    local t, v, line = T[p], V[p], L[p]
    if t == "p" then
      if v == "{" then return {t = "Block", body = block(), line = line}
      elseif v == ";" then p = p + 1 return {t = "Empty", line = line} end
    elseif t == "name" then
      local nx = V[p + 1]
      if nx == ":" and T[p + 1] == "p" then
        p = p + 2
        return {t = "Label", name = v, body = statement(), line = line}
      end
      if v == "var" or v == "const" or (v == "let" and (T[p + 1] == "name" or nx == "[" or nx == "{")) then
        p = p + 1
        local d = varDecl(v)
        semi()
        return d
      elseif v == "function" or (v == "async" and nx == "function" and not N[p + 1]) then
        local fn = func(v == "async" and eat("async"), p)
        return {t = "FnDecl", name = fn.name, fn = fn, line = line}
      elseif v == "class" then
        local c = classRest()
        return {t = "ClassDecl", name = c.name, cls = c, line = line}
      elseif v == "return" then
        p = p + 1
        local a
        if not (N[p] or V[p] == ";" or V[p] == "}" or T[p] == "eof") then a = expression() end
        semi()
        return {t = "Return", arg = a, line = line}
      elseif v == "if" then
        p = p + 1
        local c = paren()
        local a = statement()
        local b
        if eat("else") then b = statement() end
        return {t = "If", c = c, a = a, b = b, line = line}
      elseif v == "for" then p = p + 1 return forStmt(line)
      elseif v == "while" then
        p = p + 1
        return loopBody({t = "While", test = paren(), line = line})
      elseif v == "do" then
        p = p + 1
        local node = loopBody({t = "DoWhile", line = line})
        need("while")
        node.test = paren()
        eat(";")
        return node
      elseif v == "break" or v == "continue" then
        p = p + 1
        local label
        if T[p] == "name" and not N[p] then label = ident() end
        semi()
        return {t = v == "break" and "Break" or "Continue", label = label, line = line}
      elseif v == "throw" then
        p = p + 1
        local a = expression()
        semi()
        return {t = "Throw", arg = a, line = line}
      elseif v == "try" then
        p = p + 1
        local node = {t = "Try", block = block(), line = line}
        if eat("catch") then
          if eat("(") then node.param = binding() need(")") end
          node.handler = block()
        end
        if eat("finally") then node.finalizer = block() end
        return node
      elseif v == "switch" then
        p = p + 1
        local node = {t = "Switch", disc = paren(), cases = {}, line = line}
        need("{")
        while not eat("}") do
          local c = {body = {}}
          if eat("default") then node.default = #node.cases + 1 else need("case") c.test = expression() end
          need(":")
          while not (is("case") or is("default") or is("}")) do c.body[#c.body + 1] = statement() end
          node.cases[#node.cases + 1] = c
        end
        return node
      elseif v == "debugger" then p = p + 1 semi() return {t = "Empty", line = line}
      elseif v == "import" and nx ~= "(" and nx ~= "." then
        p = p + 1
        local node = {t = "Import", specs = {}, line = line}
        if T[p] ~= "str" then
          if T[p] == "name" then node.specs[#node.specs + 1] = {imported = "default", loc = ident()} eat(",") end
          if eat("*") then need("as") node.specs[#node.specs + 1] = {loc = ident()}
          elseif eat("{") then
            while not eat("}") do
              local a = V[p]
              p = p + 1
              local b = a
              if eat("as") then b = ident() end
              node.specs[#node.specs + 1] = {imported = a, loc = b}
              eat(",")
            end
          end
          need("from")
        end
        node.source = V[p]
        p = p + 1
        if is("with") and V[p + 1] == "{" then p = M[p + 1] + 1 end -- import attributes (type: "json")
        semi()
        return node
      elseif v == "export" then
        p = p + 1
        if eat("default") then
          if is("function") or (is("async") and V[p + 1] == "function") then
            local a = eat("async")
            local fn = func(a, p)
            fn.name = fn.name or "default"
            return {t = "FnDecl", name = fn.name, fn = fn, export = "default", line = line}
          elseif is("class") then
            local c = classRest()
            c.name = c.name or "default"
            return {t = "ClassDecl", name = c.name, cls = c, export = "default", line = line}
          end
          local e = assign()
          semi()
          return {t = "ExportDefault", e = e, line = line}
        elseif eat("{") then
          local node = {t = "Export", specs = {}, line = line}
          while not eat("}") do
            local a = V[p]
            p = p + 1
            local b = a
            if eat("as") then b = V[p] p = p + 1 end
            node.specs[#node.specs + 1] = {loc = a, exported = b}
            eat(",")
          end
          if eat("from") then node.source = V[p] p = p + 1 end
          semi()
          return node
        elseif eat("*") then
          local node = {t = "ExportAll", line = line}
          if eat("as") then node.name = ident() end
          need("from")
          node.source = V[p]
          p = p + 1
          semi()
          return node
        end
        local d = statement()
        d.export = true
        return d
      elseif v == "with" then
        if fc.top then fail("'with' statements are not allowed in modules") end
        p = p + 1
        need("(")
        local obj = expression()
        need(")")
        -- no lazy body: every function inside sees the scope of the "with"
        inClass = inClass + 1
        local body = statement()
        inClass = inClass - 1
        return {t = "With", obj = obj, body = body, line = line}
      end
    end
    local e = expression()
    semi()
    return {t = "Expr", e = e, line = line}
  end

  -- whole program
  function P.program(module)
    fc.top, fc.async = module, module
    local strict = module or strictBody()
    local list = {}
    while T[p] ~= "eof" do list[#list + 1] = statement() end
    return {t = "Fn", body = list, params = {}, strict = strict, lz = fc.lz, async = module and fc.awaited, program = true}
  end
  -- lazy body, on the first call
  local function lazy(fn)
    local part = fn.lazy.part
    use(part and R.lex(P.js, tick, true, part) or fn.lazy.toks())
    p = part and 1 or fn.lazy.from
    fc = {async = fn.async, gen = fn.gen, lz = {}}
    fn.strict = fn.strict or strictBody()
    local list = {}
    if part then while T[p] ~= "eof" do list[#list + 1] = statement() end
    else while p < fn.lazy.to do list[#list + 1] = statement() end end
    fn.body, fn.lz = list, fc.lz
  end
  -- parsing yields: an event may ask for another function of this script before this one is done
  function P.lazy(fn)
    local k, at, f, class, no, l = K, p, fc, inClass, noIn, loops
    inClass, noIn, loops = 0, false, {}
    local ok, e = pcall(lazy, fn)
    use(k)
    p, fc, inClass, noIn, loops = at, f, class, no, l
    if not ok then error(e, 0) end
  end
  return P
end
end
