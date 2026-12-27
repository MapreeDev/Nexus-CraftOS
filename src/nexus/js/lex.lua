-- fonte UTF-8 -> tokens (vetores paralelos) com pares de parenteses/chaves
return function(R)
local sub, find, byte, char = string.sub, string.find, string.byte, string.char
-- UTF-8 -> Latin-1 (codificacao da tela); fora disso vira "?"
function R.latin1(s)
  return (s:gsub("[\192-\255][\128-\191]*", function(u)
    local a, b = byte(u, 1, 2)
    if (a == 194 or a == 195) and b and #u == 2 then return char((a - 192) * 64 + b - 128) end
    return u
  end))
end
local function cp(n) return R.latin(n) end
local PUNCT = {}
for p in ([[>>>= === !== >>> <<= >>= **= ... &&= ||= ??= => == != <= >= && || ?? ?. ++ -- << >> += -= *= /= %= &= |= ^= **
{ } ( ) [ ] ; , < > + - * / % & | ^ ! ~ ? : = .]]):gmatch("%S+") do PUNCT[p] = true end
local ESC = {n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", v = "\v", ["0"] = "\0"}
-- decodifica escapes a partir de i (apos a barra)
local function escape(src, i, fail)
  local c = sub(src, i, i)
  if c == "x" then
    local h = src:match("^%x%x", i + 1) or fail("Invalid hexadecimal escape sequence")
    return cp(tonumber(h, 16)), i + 3
  elseif c == "u" then
    local h, e = src:match("^{(%x+)}()", i + 1)
    if not h then h = src:match("^%x%x%x%x", i + 1) or fail("Invalid Unicode escape sequence") e = i + 5 end
    return cp(tonumber(h, 16)), e
  elseif c == "\r" then return "", sub(src, i + 1, i + 1) == "\n" and i + 2 or i + 1
  elseif c == "\n" then return "", i + 1
  elseif find(c, "^[0-7]") then
    local o = src:match("^[0-3][0-7][0-7]", i) or src:match("^[0-7][0-7]?", i)
    return cp(tonumber(o, 8)), i + #o
  elseif byte(c) >= 192 then
    local u = src:match("^[\192-\255][\128-\191]*", i)
    if u == "\226\128\168" or u == "\226\128\169" then return "", i + 3 end
    return R.latin1(u), i + #u
  end
  return ESC[c] or c, i + 1
end
local VALUE_KW = {["this"] = true, ["super"] = true, ["true"] = true, ["false"] = true, ["null"] = true}
local REGEX_KW = {["return"] = true, ["typeof"] = true, ["instanceof"] = true, ["in"] = true, ["of"] = true, ["new"] = true, ["delete"] = true, ["void"] = true,
  ["throw"] = true, ["case"] = true, ["do"] = true, ["else"] = true, ["yield"] = true, ["await"] = true}
local SOLO = {}
for p in ("(){}[];,:"):gmatch(".") do SOLO[p:byte()] = p end
function R.lex(src, tick)
  local T, V, L, N, M, C = {}, {}, {}, {}, {}, {}
  local at, bol = 1, 1 -- inicio do token e da linha
  local n, i, line, nl = 0, 1, 1, false
  local stack, depth = {}, 0 -- aberturas
  local rxok = true -- uma barra aqui comeca regex?
  local function fail(msg) R.syntax(msg, line) end
  local function add(t, v)
    n = n + 1
    T[n], V[n], L[n], N[n], C[n] = t, v, line, nl, at - bol + 1
    nl = false
  end
  local function template(start, kind)
    local raw, out, j = {}, {}, start
    while true do
      local a = find(src, "[`\\$\r\n]", j) or fail("Unterminated template literal")
      local c = sub(src, a, a)
      local chunk = sub(src, j, a - 1)
      out[#out + 1] = R.latin1(chunk)
      raw[#raw + 1] = R.latin1(chunk)
      if c == "`" then i = a + 1 add(kind, {c = table.concat(out), r = table.concat(raw), tail = true}) rxok = false return
      elseif c == "$" and sub(src, a + 1, a + 1) == "{" then
        i = a + 2
        add(kind, {c = table.concat(out), r = table.concat(raw)})
        depth = depth + 1
        stack[depth] = "`"
        rxok = true
        return
      elseif c == "\\" then
        local v, e = escape(src, a + 1, fail)
        out[#out + 1] = v
        raw[#raw + 1] = R.latin1(sub(src, a, e - 1))
        j = e
      else
        if c == "\n" then line, bol = line + 1, a + 1 end
        if c ~= "\r" then out[#out + 1] = c raw[#raw + 1] = c end
        j = a + 1
      end
    end
  end
  local count = 0
  while true do
    count = count + 1
    if count > 2000 then count = 0 tick() end
    local c = byte(src, i)
    if not c then break end
    at = i
    if c == 32 or c == 9 or c == 13 then i = i + 1
    elseif c == 10 then line, nl, i = line + 1, true, i + 1 bol = i
    elseif c == 47 and byte(src, i + 1) == 47 then i = find(src, "\n", i, true) or #src + 1
    elseif c == 47 and byte(src, i + 1) == 42 then
      local e = find(src, "*/", i + 2, true) or fail("Invalid or unexpected token")
      for q in sub(src, i, e):gmatch("()\n") do line, bol, nl = line + 1, i + q, true end
      i = e + 2
    elseif (c >= 97 and c <= 122) or (c >= 65 and c <= 90) or c == 95 or c == 36 or c >= 128 or c == 92 or (c == 35 and find(src, "^[%a_$]", i + 1)) then
      local a, e, w = find(src, "^([%w_$\128-\255]+)", i + (c == 35 and 1 or 0))
      if c >= 128 then
        local u = src:match("^[\192-\255][\128-\191]*", i)
        if u == "\194\160" or u == "\239\187\191" then i = i + #u w = nil
        elseif u == "\226\128\168" or u == "\226\128\169" then line, nl, i, w = line + 1, true, i + 3, nil
        end
      end
      if c == 92 or (a and byte(src, e + 1) == 92) then -- \u em identificador
        local parts, j = {}, i
        while true do
          local s = src:match("^[%w_$\128-\255]+", j)
          if s then parts[#parts + 1] = s j = j + #s
          elseif byte(src, j) == 92 then local v, f = escape(src, j + 1, fail) parts[#parts + 1] = v j = f
          else break end
        end
        w, e = table.concat(parts), j - 1
      end
      if w then
        i = e + 1
        if c == 35 then add("priv", w) rxok = false
        else
          add("name", w)
          rxok = REGEX_KW[w] == true and not (n > 1 and (V[n - 1] == "." or V[n - 1] == "?.") and T[n - 1] == "p")
        end
      end
    elseif (c >= 48 and c <= 57) or (c == 46 and find(src, "^%d", i + 1)) then
      local s = src:match("^0[xXbBoO][%x_]+", i)
      local v
      if s then
        local base = sub(s, 2, 2):lower()
        v = tonumber((sub(s, 3):gsub("_", "")), base == "x" and 16 or base == "b" and 2 or 8)
      else
        s = src:match("^[%d_]*%.?[%d_]*", i)
        s = s .. (src:match("^[eE][+-]?%d+", i + #s) or "")
        v = tonumber((s:gsub("_", "")))
      end
      i = i + #s
      local big = byte(src, i) == 110 -- 123n vira BigInt("123"): o resto do motor nao muda
      if big then i = i + 1 end
      if not v or find(src, "^[%a_$]", i) or big and s:find("^%d*[%.eE]") then fail("Invalid or unexpected token") end
      if big then add("name", "BigInt") add("p", "(") add("str", (s:gsub("_", ""))) add("p", ")")
      else add("num", v) end
      rxok = false
    elseif c == 34 or c == 39 then
      local q, parts, j = sub(src, i, i), nil, i + 1
      local pat = c == 34 and '["\\\n]' or "['\\\n]"
      local v
      while true do
        local a = find(src, pat, j) or fail("Invalid or unexpected token")
        local d = sub(src, a, a)
        if d == q then
          v = R.latin1(sub(src, j, a - 1))
          if parts then parts[#parts + 1] = v v = table.concat(parts) end
          i = a + 1
          break
        elseif d == "\n" then fail("Invalid or unexpected token") end
        parts = parts or {}
        parts[#parts + 1] = R.latin1(sub(src, j, a - 1))
        parts[#parts + 1], j = escape(src, a + 1, fail)
      end
      add("str", v)
      rxok = false
    elseif c == 96 then template(i + 1, "tpl")
    elseif c == 47 and rxok then
      local j, class = i + 1, false
      while true do
        local d = sub(src, j, j)
        if d == "" or d == "\n" then fail("Invalid regular expression: missing /") end
        if d == "\\" then j = j + 1
        elseif d == "[" then class = true
        elseif d == "]" then class = false
        elseif d == "/" and not class then break end
        j = j + 1
      end
      local flags = src:match("^%a*", j + 1)
      add("regex", {R.latin1(sub(src, i + 1, j - 1)), flags})
      i = j + 1 + #flags
      rxok = false
    elseif c == 125 and stack[depth] == "`" then
      depth = depth - 1
      template(i + 1, "tplm")
    else
      -- a maioria da pontuacao minificada nunca e prefixo de outra
      local p = SOLO[c]
      if not p then
        for len = 4, 1, -1 do
          p = sub(src, i, i + len - 1)
          if PUNCT[p] and not (p == "?." and find(src, "^%d", i + 2)) then break end
          p = nil
        end
      end
      if not p then fail("Invalid or unexpected token") end
      i = i + #p
      add("p", p)
      rxok = true
      if p == "{" or p == "(" or p == "[" then
        depth = depth + 1
        stack[depth] = n
      elseif p == "}" or p == ")" or p == "]" then
        local o = stack[depth]
        if not o or o == "`" then fail("Unexpected token '" .. p .. "'") end
        depth = depth - 1
        M[o] = n
        if p == "]" then rxok = false
        elseif p == ")" then
          local w = V[o - 1]
          rxok = T[o - 1] == "name" and (w == "if" or w == "while" or w == "for" or w == "with")
        else -- "}" de bloco permite regex; de objeto literal nao
          local b = V[o - 1]
          rxok = o == 1 or b == ")" or b == "{" or b == "}" or b == ";" or b == "=>" or b == "else" or b == "do" or b == "try" or b == "finally"
        end
      elseif p == "++" or p == "--" then
        local t = T[n - 1]
        if t == "num" or t == "name" or V[n - 1] == ")" or V[n - 1] == "]" then rxok = false end
      end
    end
  end
  if depth > 0 then fail("Unexpected end of input") end
  add("eof", "<eof>")
  nl = true
  add("eof", "<eof>")
  N[n - 1] = true
  return {T = T, V = V, L = L, N = N, M = M, C = C, n = n}
end
end
