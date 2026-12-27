-- css: style sheets -> rules; rules + node -> final style (cascade, layers, var())
return function(V)
local M = {}
local split, trim = V.split, V.trim
local function words(s) local t = {} for w in s:gmatch("%S+") do t[w] = true end return t end
local KNOWN = words([[display position float clear width height min-width max-width min-height max-height margin margin-top margin-right
margin-bottom margin-left margin-inline margin-block margin-inline-start margin-inline-end margin-block-start margin-block-end padding
padding-top padding-right padding-bottom padding-left padding-inline padding-block padding-inline-start padding-inline-end
padding-block-start padding-block-end border border-top border-right border-bottom border-left border-width border-style border-color
border-top-width border-right-width border-bottom-width border-left-width border-top-style border-right-style border-bottom-style
border-left-style border-top-color border-right-color border-bottom-color border-left-color border-inline border-block
border-inline-width border-block-width border-inline-color border-block-color border-inline-style border-block-style
border-inline-start border-inline-end border-block-start border-block-end background background-color background-image background-size background-position background-clip
-webkit-background-clip -webkit-text-fill-color color font font-size white-space text-align text-transform list-style list-style-type
flex flex-direction flex-wrap flex-flow flex-grow flex-shrink flex-basis justify-content align-items align-self align-content
justify-items justify-self place-items place-content place-self order gap row-gap column-gap grid-gap grid-template-columns grid-template
grid-column grid-column-start grid-column-end grid-row grid-row-start grid-row-end grid-auto-flow overflow overflow-x overflow-y
visibility opacity z-index top right bottom left inset inset-inline inset-block inset-inline-start inset-inline-end inset-block-start
inset-block-end transform translate scale transform-origin aspect-ratio box-sizing vertical-align inline-size block-size max-inline-size min-inline-size
all content container container-type direction column-count column-width columns grid-template-rows grid-auto-rows grid-template-areas grid-area table-layout border-spacing border-collapse border-radius mask mask-image -webkit-mask -webkit-mask-image clip object-fit clip-path -webkit-line-clamp -ee-clearfix line-height
outline outline-color outline-style box-shadow text-decoration text-decoration-line]])
local INHERIT = {"direction", "border-collapse", "border-spacing", "color", "visibility", "white-space", "text-align", "text-transform", "list-style-type", "line-height", "text-decoration-line"} -- the underline applies to what is inside
local ALIAS = {["text-decoration"] = "text-decoration-line", -- only the line matters, so "inherit" works
  ["inline-size"] = "width", ["block-size"] = "height", ["max-inline-size"] = "max-width", ["min-inline-size"] = "min-width",
  ["grid-gap"] = "gap", mask = "mask-image", ["-webkit-mask"] = "mask-image", ["-webkit-mask-image"] = "mask-image", ["-webkit-background-clip"] = "background-clip"}
for _, p in ipairs({"margin", "padding"}) do
  ALIAS[p .. "-inline-start"], ALIAS[p .. "-inline-end"] = p .. "-left", p .. "-right"
  ALIAS[p .. "-block-start"], ALIAS[p .. "-block-end"] = p .. "-top", p .. "-bottom"
end
for a, b in pairs({["inline-start"] = "left", ["inline-end"] = "right", ["block-start"] = "top", ["block-end"] = "bottom"}) do
  ALIAS["inset-" .. a], ALIAS["border-" .. a] = b, "border-" .. b
end

-- ===== selectors =====
-- states: the DYN ones exist only after a touch or key; the others come from the element itself
local DYN = words("hover active focus focus-visible focus-within target")
local STATE = words("hover active focus focus-visible focus-within target disabled checked invalid required placeholder-shown")
local function checkedNow(n)
  if n.on ~= nil then return n.on end
  return n.attrs[n.tag == "option" and "selected" or "checked"] ~= nil
end
local function emptyNow(n)
  local v = n.val or (n.tag == "textarea" and n.children[1] and n.children[1].text) or (n.tag ~= "textarea" and n.attrs.value)
  return not v or v == ""
end
M.checkedNow, M.emptyNow = checkedNow, emptyNow
local function state(n, s)
  if DYN[s] then return n.ust and n.ust[s] end
  local a = n.attrs
  if s == "disabled" then return a.disabled ~= nil or n.off == true end
  if s == "required" then return a.required ~= nil end
  local ck, ev = n.uck, n.uev -- snapshot of the last drawing (M.state compares it with the current one)
  if ck == nil then ck = checkedNow(n) end
  if ev == nil then ev = emptyNow(n) end
  if s == "checked" then return ck and (n.tag == "input" or n.tag == "option") end
  if s == "placeholder-shown" then return a.placeholder ~= nil and ev end
  if a.required == nil then return false end
  if a.type == "checkbox" or a.type == "radio" then return not ck end
  return ev
end
local blind = false -- matches ignoring states: who could be affected
-- rule discarded for lack of a name: if it shows up on the page, the sheet must be read again
local function miss(used, w) used.miss = used.miss or {} used.miss[w] = true end
local compile
-- what the selectors read so far ask of an element: classes and ids by name, attributes by test
local NAMED, SEEN = {class = {}, id = {}, at = {}}, {}
local function named(kind, name)
  if not NAMED[kind][name] then NAMED[kind][name], SEEN = true, {} end
end
local function asked(a) -- {name, operator, value, ignores case}
  local l = NAMED.at[a[1]] or {}
  NAMED.at[a[1]] = l
  for _, b in ipairs(l) do if b[2] == a[2] and b[3] == a[3] and b[4] == a[4] then return end end
  l[#l + 1], SEEN = a, {}
end
local function ident(s, i)
  local n, out = #s, {}
  local j = i
  while j <= n do
    local a, b = s:find("^[%w_%-\128-\255]+", j)
    if a then out[#out + 1] = s:sub(a, b) j = b + 1
    elseif s:sub(j, j) == "\\" then
      local h = s:match("^%x%x?%x?%x?%x?%x?", j + 1)
      if h then
        local c = tonumber(h, 16)
        out[#out + 1] = c < 256 and string.char(c) or "?"
        j = j + 1 + #h
        if s:sub(j, j) == " " then j = j + 1 end
      else out[#out + 1] = s:sub(j + 1, j + 1) j = j + 2 end
    else break end
  end
  return table.concat(out), j
end
-- closes parentheses, respecting "\(" in Tailwind selectors
local function closing(s, i)
  local d = 0
  while true do
    local a = s:find("[%(%)\\\"]", i)
    if not a then return #s end
    local c = s:sub(a, a)
    if c == "\\" then i = a + 2
    elseif c == '"' then i = (s:find('"', a + 1, true) or #s) + 1
    else
      d = d + (c == "(" and 1 or -1)
      if d == 0 then return a end
      i = a + 1
    end
  end
end
local function splitSel(s)
  local out, st, i = {}, 1, 1
  while true do
    local a = s:find("[,%(\\%[]", i)
    if not a then break end
    local c = s:sub(a, a)
    if c == "\\" then i = a + 2 elseif c == "(" then i = closing(s, a) + 1
    elseif c == "[" then i = (s:find("]", a, true) or #s) + 1
    else out[#out + 1] = s:sub(st, a - 1) st = a + 1 i = st end
  end
  out[#out + 1] = s:sub(st)
  return out
end
M.splitSel = splitSel
local function list(s, used, lenient)
  local l, best = {}, 0
  for _, p in ipairs(splitSel(s)) do
    local c = compile(trim(p), used)
    if c then l[#l + 1] = c if c.spec > best then best = c.spec end end
  end
  return l, best
end
local function nth(a)
  a = a:gsub("%s+", "")
  if a == "odd" then return 2, 1 elseif a == "even" then return 2, 0 end
  local x, y = a:match("^([%+%-]?%d*)n([%+%-]?%d*)$")
  if x then return tonumber(x) or (x == "-" and -1 or 1), tonumber(y) or 0 end
  return 0, tonumber(a) or -1
end
-- returns the chain from right to left, or nil if it never matches
function compile(s, used)
  local parts, spec, i, n = {}, 0, 1, #s
  local cur, comb = {}, nil
  local any, pseudo = false, nil
  local function push(c)
    if any then parts[#parts + 1] = cur cur = {} any = false end
    cur.comb = c
  end
  while i <= n do
    local c = s:sub(i, i)
    if c:find("%s") or c == ">" or c == "+" or c == "~" then
      local _, e, k = s:find("^%s*([>%+~]?)%s*", i)
      push(k == "" and " " or k)
      i = e + 1
    else
      any = true
      if c == "*" then i = i + 1
      elseif c == "&" then i = i + 1 cur.root = true
      elseif c == "." then
        local w
        w, i = ident(s, i + 1)
        if used and not used.classes[w] then return miss(used, w) end
        cur.cls = cur.cls or {}
        cur.cls[#cur.cls + 1] = w
        named("class", w)
        spec = spec + 100
      elseif c == "#" then
        local w
        w, i = ident(s, i + 1)
        if used and not used.ids[w] then return miss(used, w) end
        cur.id = w
        named("id", w)
        spec = spec + 10000
      elseif c == "[" then
        local e = s:find("]", i, true) or n
        local body = s:sub(i + 1, e - 1)
        local name, op, v = body:match("^%s*([%w%-_:\\]+)%s*([~|%^%$%*]?=)%s*(.-)%s*$")
        local ci = name and v:find("%s+[iI]$")
        if name then v = v:gsub("%s+[iIsS]$", ""):gsub("^[\"'](.*)[\"']$", "%1") else name = trim(body) end
        cur.at = cur.at or {}
        name = name:gsub("\\", ""):lower()
        cur.at[#cur.at + 1] = {name, op, ci and v:lower() or v, ci}
        asked(cur.at[#cur.at])
        spec = spec + 100
        i = e + 1
      elseif c == ":" then
        -- ::before and ::after count only at the end: they become a box of the element itself
        local pe = s:sub(i):lower():match("^::?(%a+)$")
        if pe == "before" or pe == "after" then pseudo = pe break end
        local slotted = s:match("^::slotted%((.*)%)$", i)
        if slotted then
          -- what comes before (slot[name=x]) is not checked
          local l, b = list(slotted, used)
          if #l == 0 then return nil end
          return {{ps = {{"is", l}}}, spec = b + 1, slotted = true}
        end
        if s:sub(i + 1, i + 1) == ":" then return nil end
        local w
        w, i = ident(s, i + 1)
        w = w:lower()
        local arg
        if s:sub(i, i) == "(" then
          local e = closing(s, i)
          arg = s:sub(i + 1, e - 1)
          i = e + 1
        end
        cur.ps = cur.ps or {}
        if w == "is" or w == "where" or w == "-webkit-any" or w == "matches" then
          local l, b = list(arg or "", used)
          if #l == 0 then return nil end
          cur.ps[#cur.ps + 1] = {"is", l}
          if w ~= "where" then spec = spec + b end
        elseif w == "has" then
          local l = {}
          for _, p in ipairs(splitSel(arg or "")) do
            local comb, rest = trim(p):match("^([>%+~]?)%s*(.*)$")
            local c = compile(rest, used)
            if c then l[#l + 1] = {comb, c} if c.spec > 0 and l.spec == nil then l.spec = c.spec end end
          end
          if #l == 0 then return nil end
          cur.ps[#cur.ps + 1] = {"has", l}
          spec = spec + (l.spec or 0)
        elseif w == "not" then
          local l, b = list(arg or "", used)
          if #l > 0 then cur.ps[#cur.ps + 1] = {"not", l} end
          spec = spec + b
        elseif w == "root" then cur.tag = "html" spec = spec + 100
        elseif w == "host" then
          local l, b = list(arg or "", used)
          if arg and #l == 0 then return nil end
          cur.host = l
          spec = spec + 100 + b
        elseif w == "link" or w == "any-link" then cur.at = cur.at or {} cur.at[#cur.at + 1] = {"href"} asked(cur.at[#cur.at]) spec = spec + 100
        elseif w == "enabled" then
        elseif STATE[w] then
          cur.st = cur.st or {}
          cur.st[#cur.st + 1] = w
          spec = spec + 100
        elseif w == "nth-child" or w == "nth-last-child" or w == "nth-of-type" or w == "nth-last-of-type" then
          local a, b = nth(arg or "")
          cur.ps[#cur.ps + 1] = {w, a, b}
          spec = spec + 100
        elseif w == "first-child" or w == "last-child" or w == "only-child" or w == "first-of-type" or w == "last-of-type" or w == "only-of-type" or w == "empty" then
          cur.ps[#cur.ps + 1] = {w}
          spec = spec + 100
        else return nil end -- visited, autofill... never match here
      else
        local w, j = ident(s, i)
        if j == i then return nil end
        i = j
        cur.tag = w:lower()
        if used and not used.tags[cur.tag] then return miss(used, cur.tag) end
        spec = spec + 1
      end
    end
  end
  if any then parts[#parts + 1] = cur elseif #parts == 0 then return nil end
  local r = {spec = spec, pseudo = pseudo}
  for k = #parts, 1, -1 do r[#r + 1] = parts[k] end
  return r
end

local function countType(n, dir)
  local c, s, k = 1, n.sib, n.idx + dir
  while s[k] do if s[k].tag == n.tag then c = c + 1 end k = k + dir end
  return c
end
local function an(a, b, x)
  if a == 0 then return x == b end
  local q = (x - b) / a
  return q >= 0 and q == math.floor(q)
end
local match
local function has(n, comb, sel)
  if comb == "+" or comb == "~" then
    local s, i = n.sib, (n.idx or 0) + 1
    while s and s[i] do
      if match(s[i], sel, 1) then return true end
      if comb == "+" then break end
      i = i + 1
    end
    return false
  end
  for _, c in ipairs(n.children or {}) do
    if c.tag then
      c.parent = c.parent or n
      if match(c, sel, 1) or comb == "" and has(c, comb, sel) then return true end
    end
  end
  return false
end
local stated
local function states(c, out)
  for _, s in ipairs(c.st or {}) do out[s] = true end
  for _, p in ipairs(c.ps or {}) do
    if p[1] == "is" or p[1] == "not" or p[1] == "has" then
      for _, q in ipairs(p[2]) do
        for _, x in ipairs(p[1] == "has" and q[2] or q) do states(x, out) end
      end
    end
  end
  return out
end
function stated(l)
  for _, sel in ipairs(l) do for _, c in ipairs(sel) do if next(states(c, {})) then return true end end end
end
-- does the attribute's value pass the test a?
local function holds(v, a)
  local op, w = a[2], a[3]
  if a[4] then v = v:lower() end
  if op == "=" then return v == w
  elseif op == "^=" then return w ~= "" and v:sub(1, #w) == w
  elseif op == "$=" then return w ~= "" and v:sub(-#w) == w
  elseif op == "*=" then return w ~= "" and v:find(w, 1, true) ~= nil
  elseif op == "~=" then return (" " .. v .. " "):find(" " .. w .. " ", 1, true) ~= nil
  elseif op == "|=" then return v == w or v:sub(1, #w + 1) == w .. "-" end
  return true
end
-- scope (text of the sheets) of the rule being matched: it is what :host looks for
local scope
-- set when the answer depended on more than tags, classes, ids and attributes from n up: siblings, content, state
local loose = false
local function simple(n, c)
  if c.host then
    -- going up from the shadow tree, the root node plays the host's role
    if n.host then n = n.host elseif not (n.shadow and n.shadow.sk == scope) then return false end
    for _, sel in ipairs(c.host) do if match(n, sel, 1) then return true end end
    return #c.host == 0
  end
  if c.tag and c.tag ~= n.tag then return false end
  if c.id and n.attrs.id ~= c.id then return false end
  if c.root and n.tag ~= "html" then return false end
  if c.cls then
    local k = n.cls
    if not k then return false end
    for j = 1, #c.cls do if not k[c.cls[j]] then return false end end
  end
  if c.st and not blind then
    loose = true
    for j = 1, #c.st do if not state(n, c.st[j]) then return false end end
  end
  if c.at then
    for j = 1, #c.at do
      local a = c.at[j]
      local v = n.attrs[a[1]]
      if v == nil or a[2] and not holds(v, a) then return false end
    end
  end
  if c.ps then
    for j = 1, #c.ps do
      local p = c.ps[j]
      local k, ok = p[1], nil
      if k ~= "is" and k ~= "not" then loose = true end
      if k == "is" or k == "not" then
        ok = false
        for q = 1, #p[2] do if match(n, p[2][q], 1) then ok = true break end end
        if k == "not" then ok = not ok or blind and stated(p[2]) == true end
      elseif k == "has" then
        ok = false
        for q = 1, #p[2] do if has(n, p[2][q][1], p[2][q][2]) then ok = true break end end
      elseif not n.sib then ok = k == "first-child" or k == "last-child"
      elseif k == "first-child" then ok = n.idx == 1
      elseif k == "last-child" then ok = n.idx == #n.sib
      elseif k == "only-child" then ok = #n.sib == 1
      elseif k == "empty" then
        ok = true
        for _, x in ipairs(n.children) do if not x.comment then ok = false break end end
      elseif k == "nth-child" then ok = an(p[2], p[3], n.idx)
      elseif k == "nth-last-child" then ok = an(p[2], p[3], #n.sib - n.idx + 1)
      elseif k == "first-of-type" then ok = countType(n, -1) == 1
      elseif k == "last-of-type" then ok = countType(n, 1) == 1
      elseif k == "only-of-type" then ok = countType(n, -1) == 1 and countType(n, 1) == 1
      elseif k == "nth-of-type" then ok = an(p[2], p[3], countType(n, -1))
      elseif k == "nth-last-of-type" then ok = an(p[2], p[3], countType(n, 1)) end
      if not ok then return false end
    end
  end
  return true
end
function match(n, sel, k)
  local c = sel[k]
  if not simple(n, c) then return false end
  local nx = sel[k + 1]
  if not nx then return true end
  local m = c.comb
  if m == "+" or m == "~" then loose = true end
  if m == ">" then
    n = n.parent
    return n ~= nil and n.attrs ~= nil and match(n, sel, k + 1)
  elseif m == "+" then
    n = n.sib and n.sib[n.idx - 1]
    return n ~= nil and match(n, sel, k + 1)
  elseif m == "~" then
    local s, i = n.sib, (n.idx or 1) - 1
    while s and i > 0 do if match(s[i], sel, k + 1) then return true end i = i - 1 end
    return false
  end
  n = n.parent
  while n do if match(n, sel, k + 1) then return true end n = n.parent end
  return false
end
M.match, M.compile = match, compile
-- could the element n be the compound k of the rule, in some state?
function M.hits(n, e)
  blind = true
  local ok = simple(n, e.sel[e.k])
  blind = false
  return ok
end
-- rule with a state: notes in bk.dyn[state] where it appears, and its reach (siblings, :has)
local function watch(bk, sel)
  local sib, hot = false, nil
  for k = 1, #sel do
    local c = sel[k]
    if c.st or c.ps then
      local has = false
      for _, p in ipairs(c.ps or {}) do if p[1] == "has" then has = true end end
      for s in pairs(states(c, {})) do
        bk.dyn = bk.dyn or {}
        local l = bk.dyn[s] or {}
        bk.dyn[s] = l
        l[#l + 1] = {sel = sel, k = k, sib = sib, has = has}
      end
      for _, s in ipairs(c.st or {}) do if DYN[s] then hot = s end end
    end
    if c.comb == "+" or c.comb == "~" then sib = true end
  end
  return hot
end

-- ===== what a change reaches (incremental style) =====
-- names: ".class", "#id", "[attribute", ":state". up: applies to descendants; side: to the following siblings;
-- upside: to the descendants of the siblings
local STRUCT = words("first-child last-child only-child empty nth-child nth-last-child nth-of-type nth-last-of-type first-of-type last-of-type only-of-type")
local function deps(bk, sel, desc, sib) -- bk: the page's dep, summed over all the sheets read
  local function note(x)
    if desc then bk.up[x] = true end
    if sib then bk.side[x] = true if desc then bk.upside[x] = true end end
  end
  for _, c in ipairs(sel) do
    if desc or sib then
      for _, w in ipairs(c.cls or {}) do note("." .. w) end
      if c.id then note("#" .. c.id) end
      for _, a in ipairs(c.at or {}) do note("[" .. a[1]) end
      for _, w in ipairs(c.st or {}) do note(":" .. w) end
    end
    for _, p in ipairs(c.ps or {}) do
      if STRUCT[p[1]] then
        bk.struct = true
        if desc then bk.structUp = true end
      elseif p[1] == "is" or p[1] == "not" then
        for _, q in ipairs(p[2]) do deps(bk, q, desc, sib) end
      elseif p[1] == "has" then
        -- .a:has(x) changes the ancestors of x; before a combinator (or with siblings), any one of them
        if desc or sib then bk.hasAll = true else bk.hasSelf = true end
        for _, q in ipairs(p[2]) do
          if q[1] == "+" or q[1] == "~" then bk.hasAll = true end
          deps(bk, q[2], true, true)
        end
      end
    end
    if c.comb == " " or c.comb == ">" then desc = true
    elseif c.comb then
      sib, bk.anySib = true, true
      if desc then bk.sibUp = true end
    end
  end
end

-- ===== conditions =====
local function px(s) local v = V.len(trim(s), 16) return type(v) == "number" and v or 0 end
local function media1(q)
  q = trim(q:lower())
  local neg = false
  if q:find("^not%s") or q:find("^not%(") then neg = true q = trim(q:sub(4)) end
  q = q:gsub("^only%s+", "")
  local ok = true
  local t = q:match("^(%a+)")
  if t and t ~= "screen" and t ~= "all" and t ~= "and" and t ~= "not" then ok = false end
  if q:find("%)%s*or%s*%(") then
    ok = false
    for p in q:gmatch("%b()") do if media1(p) then ok = true end end
    return ok ~= neg
  end
  for b in q:gmatch("%b()") do
    b = trim(b:sub(2, -2))
    local r = true
    if b:find("^%(") or b:find("^not") then r = media1(b)
    else
      local k, v = b:match("^([%a%-]+)%s*:%s*(.+)$")
      if k then
        local dim = k:find("height") and V.vh or V.vw
        if k:find("resolution", 1, true) or k:find("device-pixel-ratio", 1, true) then
          local n, u = v:match("^([%d%.]+)(%a*)")
          n = (tonumber(n) or 0) / (u == "dpi" and 96 or 1)
          if k:find("min-", 1, true) then r = V.zoom >= n elseif k:find("max-", 1, true) then r = V.zoom <= n else r = V.zoom == n end
        elseif k == "min-width" or k == "min-height" then r = dim >= px(v)
        elseif k == "max-width" or k == "max-height" then r = dim <= px(v)
        elseif k == "prefers-color-scheme" then r = v == "light"
        elseif k == "prefers-reduced-motion" then r = v == "reduce"
        elseif k == "orientation" then r = (v == "landscape") == (V.vw > V.vh)
        elseif k == "scripting" then r = v == "none"
        else r = false end
      else
        local a, o, c, o2, d = b:match("^(.-)%s*([<>]=?)%s*(.-)%s*([<>]=?)%s*(.+)$")
        if not a then a, o, c = b:match("^(.-)%s*([<>]=?)%s*(.+)$") end
        if a then
          local function val(x) return (x == "width" or x == "inline-size") and V.vw or x == "height" and V.vh or px(x) end
          local function cmp(x, p, y) x, y = val(x), val(y)
            if p == "<" then return x < y elseif p == ">" then return x > y elseif p == "<=" then return x <= y end return x >= y end
          r = cmp(a, o, c) and (not d or cmp(c, o2, d))
        else r = b == "color" or b == "width" or b == "scripting" and false end
      end
    end
    ok = ok and r
  end
  return ok ~= neg
end
function M.media(q)
  if not q or q == "" then return true end
  for _, p in ipairs(split(q, ",")) do if media1(p) then return true end end
  return false
end
local DISPLAY = words("none block inline inline-block flex inline-flex grid inline-grid table inline-table contents flow-root list-item -webkit-box")
local function supports(q)
  q = trim(q)
  if q:find("^not[%s%(]") then return not supports(q:sub(4)) end
  local parts, op, i = {}, nil, 1
  while true do
    local a = q:find("(", i, true)
    if not a then break end
    local e = closing(q, a)
    local w = q:sub(i, a - 1):match("(%a+)%s*$")
    if w == "or" or w == "and" then op = w end
    parts[#parts + 1] = {w == "selector" and "selector" or "", q:sub(a + 1, e - 1)}
    i = e + 1
  end
  if #parts == 0 then
    local p, v = q:match("^([%w%-]+)%s*:%s*(.+)$")
    if not p then return false end
    if p:sub(1, 2) == "--" then return true end
    if p == "display" and not DISPLAY[v] then return false end
    return KNOWN[p] ~= nil and not v:find("-moz-", 1, true) and not v:find("%(from%s")
  end
  local ok = op ~= "or"
  for _, p in ipairs(parts) do
    local r
    if p[1] == "selector" then r = compile(p[2]) ~= nil else r = supports(p[2]) end
    if op == "or" then ok = ok or r else ok = ok and r end
  end
  return ok
end

-- ===== sheets =====
-- book: keeps everything the cascade needs
function M.book(used, tick, hot)
  return {used = used, hot = hot or {}, tick = tick or function() end, layers = {}, nlayer = 0, order = 0,
    byClass = {}, byId = {}, byTag = {}, byAttr = {}, any = {}, initial = {}, noInherit = {}, count = 0, seen = 0,
    stack = {}, on = {}, anc = {{}, {}, {}}, share = {}, inline = {}, pe = {}, memo = {sel = {}, media = {}, supports = {}},
    dep = {up = {}, side = {}, upside = {}}, typed = {}}
end
local function layerId(bk, name)
  if not bk.layers[name] then bk.nlayer = bk.nlayer + 1 bk.layers[name] = bk.nlayer end
  return bk.layers[name]
end
local function decl(out, s)
  local p, v = s:match("^%s*([%w%-_]+)%s*:%s*(.-)%s*$")
  if not p then return end
  local custom = p:sub(1, 2) == "--"
  if not custom then p = p:lower() if not KNOWN[p] then return end end
  local imp = false
  if v:find("!%s*[iI]mportant$") then imp = true v = v:gsub("%s*!%s*[iI]mportant$", "") end
  out[#out + 1] = {ALIAS[p] or p, v, imp, custom}
end
M.decl = decl
local function nextStop(s, i)
  while true do
    local a = s:find("[{};\"'%(\\]", i)
    if not a then return nil end
    local c = s:sub(a, a)
    if c == '"' or c == "'" then i = (s:find(c, a + 1, true) or #s) + 1
    elseif c == "(" then i = closing(s, a) + 1
    elseif c == "\\" then i = a + 2
    else return a, c end
  end
end
local addRules
-- the same selector, @media or @supports comes up again and again in a sheet: each is worked out once per reading
local function once(bk, kind, text, work, ...)
  local memo = bk.memo[kind]
  local v = memo[text]
  if v == nil then v = work(text, ...) or false memo[text] = v end
  return v
end
-- plain selector (no list, no functions) with a class the page does not have: the whole rule can be skipped
local function idle(bk, pre)
  local used = bk.used
  if not used or pre:find("[,%(%[\\&]") then return false end
  for w in pre:gmatch("%.([%w_%-\128-\255]+)") do
    if not used.classes[w] then miss(used, w) return true end
  end
  return false
end
local function block(bk, s, sels, layer)
  local i, decls, n = 1, nil, 0
  while true do
    local p, c = nextStop(s, i)
    n = n + 1
    if n % 40 == 0 then bk.tick() end
    if not p or c == ";" or c == "}" then
      local t = s:sub(i, (p or #s + 1) - 1)
      if t:find("^%s*@layer") then
        for nm in t:gsub("^%s*@layer", ""):gmatch("[^,%s]+") do layerId(bk, nm) end
      elseif sels and t:find(":", 1, true) and not t:find("^%s*@") then
        if not decls then decls = {} addRules(bk, sels, decls, layer) end
        decl(decls, t)
      end
      if not p then return end
      i = p + 1
    else
      local pre = trim(s:sub(i, p - 1))
      local _, e = s:find("^%b{}", p)
      e = e or #s
      i = e + 1
      if pre:sub(1, 1) == "@" then
        local at, q = pre:match("^@([%w%-]+)%s*(.*)$")
        local go, ly = false, layer
        if at == "media" then go = once(bk, "media", q, M.media)
        elseif at == "supports" then go = once(bk, "supports", q, supports)
        elseif at == "layer" then go = true ly = layerId(bk, q ~= "" and q or "anon" .. bk.nlayer)
        elseif at == "container" then
          go = true
          bk.cq = (q:gsub("^[%w_%-]+%s*%(", "("):gsub("cqw", "vw"))
        elseif at == "property" then
          local b = s:sub(p + 1, e - 1)
          local v = b:match("initial%-value%s*:%s*([^;}]*)")
          if v then bk.initial[q] = v end
          if b:find("inherits%s*:%s*false") then bk.noInherit[q] = true end
        elseif at == "scope" or at == "starting-style" then go = false end
        local outer = at == "container" and {bk.cq}
        if go then
          local cq = bk.cq
          block(bk, s:sub(p + 1, e - 1), sels, ly)
          if outer then bk.cq = nil else bk.cq = cq end
        end
      elseif idle(bk, pre) then bk.seen = bk.seen + 1
      else
        bk.seen = bk.seen + 1
        local keep = {}
        for _, q in ipairs(splitSel(pre)) do
          q = trim(q)
          if sels then
            for _, ps in ipairs(sels) do
              if q:find("&", 1, true) then keep[#keep + 1] = (q:gsub("&", (ps:gsub("%%", "%%%%")))) else keep[#keep + 1] = ps .. " " .. q end
            end
          else keep[#keep + 1] = q end
        end
        local good = {}
        for _, q in ipairs(keep) do if once(bk, "sel", q, compile, bk.used) then good[#good + 1] = q end end
        if #good > 0 then block(bk, s:sub(p + 1, e - 1), good, layer) end
      end
    end
  end
end
function addRules(bk, sels, decls, layer)
  for _, q in ipairs(sels) do
    local sel = once(bk, "sel", q, compile, bk.used)
    -- the page's rules win over those the shadow puts on the host and on its children
    local layer = bk.sk and (sel.slotted or sel[1].host) and layer - 10 or layer
    bk.order = bk.order + 1
    bk.count = bk.count + 1
    -- classes/ids/tags that some ancestor must have (discards the rule without walking the tree)
    local need
    for k = 1, #sel - 1 do
      local comb, a = sel[k].comb, sel[k + 1]
      if comb == " " or comb == ">" then
        need = need or {}
        if a.cls then for _, w in ipairs(a.cls) do need[#need + 1] = 1 need[#need + 1] = w end end
        if a.id then need[#need + 1] = 2 need[#need + 1] = a.id end
        if a.tag then need[#need + 1] = 3 need[#need + 1] = a.tag end
      end
    end
    local r = {sel = sel, d = decls, cq = bk.cq, l = layer, k = layer * 1e12 + sel.spec * 1e5 + bk.order, need = need, hot = watch(bk, sel), sk = bk.sk}
    deps(bk.dep, sel)
    local c = sel[1]
    local to, t = bk, nil
    if sel.pseudo then
      to = bk.pe[sel.pseudo] or {byClass = {}, byId = {}, byTag = {}, byAttr = {}, any = {}}
      bk.pe[sel.pseudo] = to
    end
    if c.id then t = to.byId[c.id] or {} to.byId[c.id] = t
    elseif c.cls then t = to.byClass[c.cls[1]] or {} to.byClass[c.cls[1]] = t
    elseif c.tag then t = to.byTag[c.tag] or {} to.byTag[c.tag] = t
    elseif c.at then local a = c.at[1][1] t = to.byAttr[a] or {} to.byAttr[a] = t -- [data-color-mode] etc.
    else t = to.any end
    t[#t + 1] = r
  end
end
-- sk: the sheet is from a shadow tree, and it only applies to elements with the same sheets
function M.add(bk, css, ua, sk)
  if css:find("/*", 1, true) then css = css:gsub("/%*.-%*/", "") end
  if css:find("<!--", 1, true) or css:find("-->", 1, true) then css = css:gsub("<!%-%-", ""):gsub("%-%->", "") end
  bk.sk = sk
  block(bk, css, nil, ua and 0 or 90) -- 0 = browser default; 90 = outside @layer
  bk.sk = nil
end

-- ===== shadow tree =====
-- the children that show on screen: the shadow in place of the children, and at the <slot> what was slotted
function M.flat(n)
  if n.shadow then return n.shadow.children end
  if n.tag ~= "slot" then return n.children end
  local p = n.parent
  while p and not p.host do p = p.parent end
  if not p then return n.children end
  local name, out = n.attrs.name or "", {}
  for _, c in ipairs(p.host.children) do
    if (c.tag or c.text and (name ~= "" or c.text:find("%S"))) and (c.attrs and c.attrs.slot or "") == name then out[#out + 1] = c end
  end
  return #out > 0 and out or n.children
end
local function treeScope(n)
  local p = n.parent
  while p do
    if p.host then return p.sk end
    p = p.parent
  end
end
-- does rule r reach n, which is in the scope tree sc?
local function reaches(r, n, sc)
  if r.l == 0 then return true end
  if not r.sk then return not sc end
  if r.sel.slotted then
    local host = n.parent and n.parent.shadow
    return host ~= nil and host.sk == r.sk
  end
  return r.sk == sc or r.sel[1].host ~= nil and n.shadow ~= nil and n.shadow.sk == r.sk
end

-- ===== values =====
local function subst(v, vars, depth)
  if not v:find("var(", 1, true) then return v end
  if depth > 24 then return nil end
  local out, i = {}, 1
  while true do
    local a = v:find("var(", i, true)
    if not a then out[#out + 1] = v:sub(i) break end
    out[#out + 1] = v:sub(i, a - 1)
    local _, e = v:find("^%b()", a + 3)
    if not e then return nil end
    local name, k = v:match("^%s*(%-%-[^%s,%)]+)%s*()", a + 4)
    if not name then return nil end
    local r = vars[name]
    if r then r = subst(r, vars, depth + 1) end
    if not r then
      if v:sub(k, k) ~= "," then return nil end
      r = subst(v:sub(k + 1, e - 1), vars, depth + 1)
      if not r then return nil end
    end
    out[#out + 1] = r
    i = e + 1
  end
  return table.concat(out)
end

local SIDES = {"top", "right", "bottom", "left"}
local STYLES = words("none hidden solid dashed dotted double groove ridge inset outset")
local WIDTHS = {thin = "1px", medium = "3px", thick = "5px"}
local function four(d, v, a, b)
  local t = split(v, " ")
  local x = {t[1], t[2] or t[1], t[3] or t[1], t[4] or t[2] or t[1]}
  for k = 1, 4 do d[a .. SIDES[k] .. b] = x[k] end
end
local function two(d, v, a, b)
  local t = split(v, " ")
  d[a], d[b] = t[1], t[2] or t[1]
end
local function borderSide(d, v, sides)
  local w, st, c = "3px", "none", "currentcolor"
  for _, t in ipairs(split(v, " ")) do
    if STYLES[t] then st = t elseif WIDTHS[t] then w = WIDTHS[t]
    elseif t:find("^[%d%.]") or t:find("^calc") or t:find("^max%(") then w = t else c = t end
  end
  for _, s in ipairs(sides) do
    d["border-" .. s .. "-width"], d["border-" .. s .. "-style"], d["border-" .. s .. "-color"] = w, st, c
  end
end
local X, Y = {"left", "right"}, {"top", "bottom"}
local EXP = {
  margin = function(d, v) four(d, v, "margin-", "") end,
  padding = function(d, v) four(d, v, "padding-", "") end,
  inset = function(d, v) four(d, v, "", "") end,
  ["margin-inline"] = function(d, v) two(d, v, "margin-left", "margin-right") end,
  ["margin-block"] = function(d, v) two(d, v, "margin-top", "margin-bottom") end,
  ["padding-inline"] = function(d, v) two(d, v, "padding-left", "padding-right") end,
  ["padding-block"] = function(d, v) two(d, v, "padding-top", "padding-bottom") end,
  ["inset-inline"] = function(d, v) two(d, v, "left", "right") end,
  ["inset-block"] = function(d, v) two(d, v, "top", "bottom") end,
  border = function(d, v) borderSide(d, v, SIDES) end,
  ["border-inline"] = function(d, v) borderSide(d, v, X) end,
  ["border-block"] = function(d, v) borderSide(d, v, Y) end,
  ["border-width"] = function(d, v) four(d, v, "border-", "-width") end,
  ["border-style"] = function(d, v) four(d, v, "border-", "-style") end,
  ["border-color"] = function(d, v) four(d, v, "border-", "-color") end,
  background = function(d, v)
    d["background-image"], d["background-color"] = v, "transparent"
    for _, lay in ipairs(split(v, ",")) do
      for _, t in ipairs(split(trim(lay), " ")) do if V.color(t) then d["background-color"] = t end end
    end
    -- position / size of the layer that has the image
    d["background-size"], d["background-position"] = nil, nil
    for _, lay in ipairs(split(v, ",")) do
      if lay:find("url(", 1, true) then
        local pos, size = {}, nil
        for _, t in ipairs(split(trim(lay:gsub("url%b()", " "):gsub("/", " / ")), " ")) do
          if t == "/" then size = {}
          elseif t:find("^[%-%.%d]") or t == "center" or t == "left" or t == "right" or t == "top" or t == "bottom" or t == "cover" or t == "contain" or t == "auto" then
            local l = size and #size < 2 and size or pos
            l[#l + 1] = t
          end
        end
        d["background-position"] = pos[1] and table.concat(pos, " ")
        d["background-size"] = size and size[1] and table.concat(size, " ")
        break
      end
    end
  end,
  flex = function(d, v)
    if v == "none" then v = "0 0 auto" elseif v == "auto" then v = "1 1 auto" elseif v == "initial" then v = "0 1 auto" end
    local t = split(v, " ")
    local g, s, b = nil, nil, nil
    for _, x in ipairs(t) do
      if tonumber(x) and not (g and s) then if g then s = x else g = x end else b = x end
    end
    d["flex-grow"], d["flex-shrink"], d["flex-basis"] = g or "1", s or "1", b or (g and "0%" or "auto")
  end,
  ["flex-flow"] = function(d, v) for _, t in ipairs(split(v, " ")) do d[t:find("wrap") and "flex-wrap" or "flex-direction"] = t end end,
  gap = function(d, v) two(d, v, "row-gap", "column-gap") end,
  ["place-items"] = function(d, v) two(d, v, "align-items", "justify-items") end,
  ["place-content"] = function(d, v) two(d, v, "align-content", "justify-content") end,
  ["place-self"] = function(d, v) two(d, v, "align-self", "justify-self") end,
  ["grid-column"] = function(d, v) local a, b = v:match("^(.-)%s*/%s*(.+)$") d["grid-column-start"], d["grid-column-end"] = a or v, b or not v:find("^[%-%d]") and not v:find("^span") and v or "auto" end,
  ["grid-row"] = function(d, v) local a, b = v:match("^(.-)%s*/%s*(.+)$") d["grid-row-start"], d["grid-row-end"] = a or v, b or not v:find("^[%-%d]") and not v:find("^span") and v or "auto" end,
  ["grid-template"] = function(d, v)
    local rows, cols = v:match("^(.-)%s*/%s*([^\"']+)$")
    if not rows then rows = v end
    if rows:find("[\"']") then
      local areas, sizes = {}, {}
      for q, rest in rows:gmatch("[\"']([^\"']*)[\"']([^\"']*)") do
        areas[#areas + 1] = '"' .. q .. '"'
        rest = trim((rest:gsub("%[[^%]]*%]", "")))
        sizes[#sizes + 1] = rest ~= "" and rest or "auto"
      end
      d["grid-template-areas"], rows = table.concat(areas, " "), table.concat(sizes, " ")
    end
    d["grid-template-rows"], d["grid-template-columns"] = rows, cols
  end,
  ["grid-area"] = function(d, v)
    local t = split(v, "/")
    for k = 1, #t do t[k] = trim(t[k]) end
    local name = t[1] and not t[1]:find("^[%-%d]") and t[1] ~= "auto" and t[1]
    d["grid-row-start"], d["grid-column-start"] = t[1], t[2] or name or "auto"
    d["grid-row-end"], d["grid-column-end"] = t[3] or name or "auto", t[4] or t[2] or name or "auto"
  end,
  columns = function(d, v)
    for _, t in ipairs(split(v, " ")) do
      if t:find("^%d+$") then d["column-count"] = t elseif t ~= "auto" then d["column-width"] = t end
    end
  end,
  ["list-style"] = function(d, v) for _, t in ipairs(split(v, " ")) do if t ~= "inside" and t ~= "outside" then d["list-style-type"] = t end end end,
  overflow = function(d, v) two(d, v, "overflow-x", "overflow-y") end,
  outline = function(d, v)
    d["outline-color"], d["outline-style"] = nil, "solid"
    for _, t in ipairs(split(v, " ")) do
      if t == "none" or t == "0" or t == "0px" then d["outline-style"] = "none"
      elseif V.color(t) then d["outline-color"] = t end
    end
  end,
  font = function(d, v) for _, t in ipairs(split(v, " ")) do local s, lh = t:match("^([%d%.]+[%a%%]+)/?(.*)$") if s then d["font-size"], d["line-height"] = s, lh ~= "" and lh or "normal" break end end end,
}
for _, p in ipairs({"width", "style", "color"}) do
  EXP["border-inline-" .. p] = function(d, v) two(d, v, "border-left-" .. p, "border-right-" .. p) end
  EXP["border-block-" .. p] = function(d, v) two(d, v, "border-top-" .. p, "border-bottom-" .. p) end
end
for _, s in ipairs(SIDES) do EXP["border-" .. s] = function(d, v) borderSide(d, v, {s}) end end

-- ===== cascade =====
local FS = {["xx-small"] = 9, ["x-small"] = 10, small = 13, medium = 16, large = 18, ["x-large"] = 24, ["xx-large"] = 32}
local function byKey(a, b) return a.k < b.k end
local function count(bk, n, d)
  local C = bk.anc
  if n.cls then local t = C[1] for c in pairs(n.cls) do t[c] = (t[c] or 0) + d end end
  local id = n.attrs.id
  if id then C[2][id] = (C[2][id] or 0) + d end
  if n.tag then C[3][n.tag] = (C[3][n.tag] or 0) + d end
end
-- leaves in bk.anc exactly the ancestors that start at p
local function sync(bk, p)
  local st, on = bk.stack, bk.on
  local q, chain = p, nil
  while q and q.attrs and not on[q] do chain = chain or {} chain[#chain + 1] = q q = q.parent end
  local keep = q and on[q] or 0
  while #st > keep do local x = table.remove(st) on[x] = nil count(bk, x, -1) end
  if chain then for i = #chain, 1, -1 do local x = chain[i] st[#st + 1] = x on[x] = #st count(bk, x, 1) end end
end
local function inlineDecls(bk, text)
  local ds = bk.inline[text]
  if ds then return ds end
  ds = {}
  local i = 1
  while true do
    local p = nextStop(text, i)
    decl(ds, text:sub(i, (p or 0) - 1))
    if not p then break end
    i = p + 1
  end
  -- entry animations start at opacity:0 and only JavaScript reveals them
  for j = #ds, 1, -1 do if ds[j][1] == "opacity" and tonumber(ds[j][2]) == 0 or ds[j][1] == "transform" then table.remove(ds, j) end end
  bk.inline[text] = ds
  return ds
end
-- container width: the one declared on the nearest ancestor; without it, the window's
local function contains(n, q)
  loose = true
  local w, p = V.vw, n.parent
  while p do
    if p.box then
      local x = V.len(p.box.width or p.box["max-width"] or "", p.box.fs)
      if type(x) == "number" then w = x end
      break
    end
    p = p.parent
  end
  local vw = V.vw
  V.vw = w
  local ok = media1(q)
  V.vw = vw
  return ok
end

-- what the selectors can see in the class list, or in the value of an attribute, as a short text
local function seen(name, v)
  local memo = SEEN[name]
  if not memo then memo = {} SEEN[name] = memo end
  local k = memo[v]
  if k then return k end
  k = name
  if name == "class" then
    local l = {}
    for c in v:gmatch("%S+") do if NAMED.class[c] then l[#l + 1] = c end end
    table.sort(l)
    k = table.concat(l, " ")
  end
  for _, a in ipairs(NAMED.at[name] or {}) do if a[2] then k = k .. (holds(v, a) and "+" or "-") end end
  memo[v] = k
  return k
end
-- elements that look the same to every selector, from the root down, get the same number:
-- the rules that look only up from the element answer the same for all of them
local function kin(bk, n)
  local id = bk.kin[n]
  if id then return id end
  local up, a = n.parent, n.attrs
  local of = bk.kins[up and up.attrs and kin(bk, up) or 0]
  local key = n.tag
  if a.class then key = key .. "\1" .. seen("class", a.class) end
  if a.id and NAMED.id[a.id] then key = key .. "\2" .. a.id end
  for name, v in pairs(a) do
    if name ~= "class" and NAMED.at[name] then key = key .. "\1" .. seen(name, v) end
  end
  id = of[key]
  if not id then
    id = #bk.kins + 1
    of[key], bk.kins[id] = id, {}
  end
  bk.kin[n] = id
  return id
end
-- while one drawing is laid out nothing changes: the rules found for an element serve its kin
function M.begin(bk) bk.kin, bk.kins, bk.found = {}, {[0] = {}}, {} end
function M.finish(bk) bk.kin, bk.kins, bk.found = nil, nil, nil end

-- returns d (final properties as text) and vars; elements with the same rules and the same
-- parent get the SAME tables (nobody changes them later)
function M.compute(bk, n, pd, pvars, pseudo)
  local book = bk
  if pseudo then
    book = bk.pe[pseudo]
    if not book then return nil end
  end
  local kept, id = bk.found and not bk.scoped, nil
  if kept then
    id = kin(bk, n)
    kept = bk.found[pseudo or 1]
    if not kept then kept = {} bk.found[pseudo or 1] = kept end
  end
  local found, nf = nil, 0
  if kept then found = kept[id] end
  if found == false then return nil end
  if found then nf = #found
  else
  sync(bk, n.parent)
  local anc = bk.anc
  local sc = bk.scoped and treeScope(n)
  found, loose = {}, false
  local function look(t)
    if t then for j = 1, #t do
      local r = t[j]
      local need, ok = r.need, not r.hot or bk.hot[r.hot] or false
      if ok and need then
        for q = 1, #need, 2 do
          local c = anc[need[q]][need[q + 1]]
          if not c or c == 0 then ok = false break end
        end
      end
      if ok and bk.scoped then ok, scope = reaches(r, n, sc), r.sk end
      if ok and match(n, r.sel, 1) and (not r.cq or contains(n, r.cq)) then
        local i = nf
        while i > 0 and found[i].k > r.k do found[i + 1] = found[i] i = i - 1 end
        found[i + 1] = r
        nf = nf + 1
      end
    end end
  end
  look(book.any)
  look(book.byTag[n.tag])
  if n.cls then for c in pairs(n.cls) do look(book.byClass[c]) end end
  if n.attrs.id then look(book.byId[n.attrs.id]) end
  for a in pairs(n.attrs) do look(book.byAttr[a]) end
  if kept and not loose then kept[id] = found end
  if pseudo then
    -- without "content" there is no box
    local any = false
    for j = 1, nf do for _, d in ipairs(found[j].d) do if d[1] == "content" then any = true end end end
    if not any then
      if kept and not loose then kept[id] = false end
      return nil
    end
  end
  end
  local node = bk.share[pd]
  if not node then node = {} bk.share[pd] = node end
  for j = 1, nf do
    local r = found[j]
    local x = node[r]
    if not x then x = {} node[r] = x end
    node = x
  end
  local style = not pseudo and n.attrs.style
  if style then
    local x = node[style]
    if not x then x = {} node[style] = x end
    node = x
  end
  -- old attribute align="center": applies if the CSS says nothing else
  local al = not pseudo and n.attrs.align
  if al and n.tag ~= "img" and n.tag ~= "table" then
    al = al:lower()
    local x = node[al]
    if not x then x = {} node[al] = x end
    node = x
  else al = nil end
  if node.d then
    if not pseudo and (node.d["container-type"] or node.d.container) then n.box = node.d end
    return node.d, node.vars
  end
  if style then
    local own = {}
    for j = 1, nf do own[j] = found[j] end
    found = own
    found[nf + 1] = {d = inlineDecls(bk, style), l = 95}
  end
  local vars, own, imps = pvars, false, nil
  local function setVar(d)
    if not own then
      own = true
      local base = pvars
      vars = setmetatable({}, {__index = function(_, k)
        if bk.noInherit[k] then return bk.initial[k] end
        local v = base[k]
        if v == nil then return bk.initial[k] end
        return v
      end})
    end
    local v = d[2]
    if v == "initial" then v = false elseif v == "inherit" then v = pvars[d[1]] or false end
    rawset(vars, d[1], v)
  end
  if next(bk.noInherit) and rawequal(vars, pvars) then
    -- a child cannot see the parent's variables with inherits:false
    own = false
  end
  for j = 1, #found do
    for _, d in ipairs(found[j].d) do
      if d[3] then imps = imps or {} imps[#imps + 1] = {k = -found[j].l * 1e4 + #imps, d = d}
      elseif d[4] then setVar(d) end
    end
  end
  if imps then
    table.sort(imps, byKey)
    for _, q in ipairs(imps) do if q.d[4] then setVar(q.d) end end
  end
  local look2 = vars
  if not own and next(bk.noInherit) then
    look2 = setmetatable({}, {__index = function(_, k)
      if bk.noInherit[k] then return bk.initial[k] end
      local v = pvars[k]
      if v == nil then return bk.initial[k] end
      return v
    end})
  end
  local d = {}
  local function put(q)
    local p, v = q[1], subst(q[2], look2, 0)
    if not v then d[p] = nil return end
    if v:find("^%s") or v:find("%s$") then v = trim(v) end
    if v == "" then return end
    if v == "inherit" then v = pd[p]
    elseif v == "initial" or v == "unset" or v == "revert" or v == "revert-layer" then
      if v == "revert-layer" then return end
      v = nil
      if p == "color" and q[2] ~= "unset" then v = "#000" end
    end
    local e = EXP[p]
    if e then if v then e(d, v) end else d[p] = v end
  end
  for j = 1, #found do
    for _, q in ipairs(found[j].d) do if not q[3] and not q[4] then put(q) end end
  end
  if imps then for _, q in ipairs(imps) do if not q.d[4] then put(q.d) end end end
  if al and not d["text-align"] then d["text-align"] = al == "center" and "-webkit-center" or al end
  for _, p in ipairs(INHERIT) do if d[p] == nil then d[p] = pd[p] end end
  if d.color == "currentcolor" or d.color == "currentColor" then d.color = pd.color end
  if d.color and not V.color(d.color) then d.color = pd.color end
  -- "em" base: font size in px (only used as the base for "em")
  local pf, f = pd.fs or 16, d["font-size"]
  local r = pf
  if f then
    local v = V.len(f, pf)
    if type(v) == "function" then v = v(pf) end
    r = type(v) == "number" and v or FS[f] or f == "smaller" and pf * 0.83 or f == "larger" and pf * 1.2 or pf
  end
  d.fs = r
  node.d, node.vars = d, vars
  if not pseudo and (d["container-type"] or d.container) then n.box = d end
  return d, vars
end
return M
end
