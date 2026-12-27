-- dom.js: o DOM visto pelo script. Embrulha os nos de engine/dom.lua (um objeto por no, sem copia).
-- return function(R, o) com o = {root, title, url, changed(), navigate(url), parse(html)->raiz, css,
--   http(url, metodo, corpo, cabecalhos, cb(status, texto, tipo, url)), resolve(u), status(s), size() -> w,h}
return function(R, o)
local NULL, unpack = R.NULL, table.unpack or unpack
local C = o.css
local root = o.root
local D = {}
local wrap, dispatch

local function str(v) if v == nil then return "undefined" elseif v == NULL then return "null" end return R.TOS and R.TOS(v) or tostring(v) end
local function truthy(v) return v ~= nil and v ~= false and v ~= 0 and v ~= "" and v ~= NULL and v == v end
local function fn(name, n, impl) return R.fn(name, n, impl) end
local function array(list)
  local a = setmetatable({}, R.arrmt(R.ArrayProto))
  for i = 1, #list do rawset(a, i - 1, list[i]) end
  rawset(a, "length", #list)
  return a
end
local function obj(t)
  local x = R.newobj(R.ObjectProto)
  for k, v in pairs(t or {}) do R.S(x, k, v) end
  return x
end
local function changed() o.changed() end

-- ===== arvore =====
local nodes = setmetatable({}, {__mode = "k"}) -- objeto JS -> no
local objs = setmetatable({}, {__mode = "k"})  -- no -> objeto JS
local function node(x) return x and nodes[x] end
local function isText(n) return n.text ~= nil end
local function index(n)
  local p = n.parent
  if not p then return end
  for i, c in ipairs(p.children) do if c == n then return i, p end end
end
local function detach(n)
  local i, p = index(n)
  if i then table.remove(p.children, i) end
  n.parent, n.sib, n.idx = nil, nil, nil
end
local function classes(n)
  local v = n.attrs.class
  if v then
    local c = {}
    for w in v:gmatch("%S+") do c[w] = true end
    n.cls = c
  else n.cls = nil end
end
local function setAttr(n, k, v)
  n.attrs[k] = v
  if k == "class" then classes(n)
  elseif k == "value" then n.val, n.cur = nil, nil
  elseif k == "checked" then n.on = nil end
  changed()
end
local function elements(n)
  local out = {}
  for _, c in ipairs(n.children or {}) do if c.tag then out[#out + 1] = c end end
  return out
end
local function walk(n, f)
  for _, c in ipairs(n.children or {}) do
    if c.tag then
      if f(c) then return c end
      local r = walk(c, f)
      if r then return r end
    end
  end
end
local function element(tag) return {tag = tag, attrs = {}, children = {}} end
local function textOf(n, out)
  if n.text then out[#out + 1] = n.text return end
  if n.code then out[#out + 1] = n.code end
  for _, c in ipairs(n.children or {}) do textOf(c, out) end
end
local function text(n) local out = {} textOf(n, out) return table.concat(out) end
local function clone(n, deep)
  if n.text then return {text = n.text} end
  local c = element(n.tag)
  for k, v in pairs(n.attrs) do c.attrs[k] = v end
  c.code, c.svg, c.val, c.on, c.sel = n.code, n.svg, n.val, n.on, n.sel
  classes(c)
  if deep then for i, k in ipairs(n.children) do local d = clone(k, true) d.parent = c c.children[i] = d end end
  return c
end
-- nos a inserir: fragmento entrega os filhos; texto vira no
local function incoming(x)
  local n = node(x)
  if not n then return {{text = str(x)}} end
  if n.tag == "#fragment" then
    local out = n.children
    n.children = {}
    return out
  end
  return {n}
end
local function insert(p, list, before)
  for _, c in ipairs(list) do
    local q = p
    while q do if q == c then R.throw("Error", "HierarchyRequestError") end q = q.parent end
    detach(c)
    local at = #p.children + 1
    if before then for i, k in ipairs(p.children) do if k == before then at = i break end end end
    table.insert(p.children, at, c)
    c.parent = p
  end
  changed()
end
local function fromHtml(s)
  local r = o.parse(s)
  local out = {}
  local function body(n)
    for _, c in ipairs(n.children) do
      if c.tag == "html" or c.tag == "body" or c.tag == "head" then body(c) else out[#out + 1] = c end
    end
  end
  body(r)
  return out
end
local VOID = {area = 1, base = 1, br = 1, col = 1, embed = 1, hr = 1, img = 1, input = 1, link = 1, meta = 1, source = 1, track = 1, wbr = 1}
local function esc(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
local function html(n, out)
  if n.text then out[#out + 1] = esc(n.text) return end
  if n.svg then out[#out + 1] = n.svg return end
  out[#out + 1] = "<" .. n.tag
  for k, v in pairs(n.attrs) do out[#out + 1] = " " .. k .. '="' .. esc(v):gsub('"', "&quot;") .. '"' end
  out[#out + 1] = ">"
  if VOID[n.tag] then return end
  if n.code then out[#out + 1] = n.code end
  for _, c in ipairs(n.children) do html(c, out) end
  out[#out + 1] = "</" .. n.tag .. ">"
end
local function inner(n) local out = {} for _, c in ipairs(n.children) do html(c, out) end return table.concat(out) end

-- ===== seletores (o casador do css.lua) =====
local compiled = {}
-- o casador descarta seletores que a folha nunca usaria; aqui tudo pode existir
local ANY = setmetatable({}, {__index = function() return true end})
local function selectors(s)
  local l = compiled[s]
  if not l then
    l = {}
    for _, p in ipairs(C.splitSel(s)) do
      local c = C.compile((p:gsub("^%s+", ""):gsub("%s+$", "")), {classes = ANY, ids = ANY, tags = ANY})
      if c then l[#l + 1] = c end
    end
    compiled[s] = l
  end
  return l
end
local function siblings(n)
  while n and n.attrs do
    local p = n.parent
    if p then
      local s = elements(p)
      for i, c in ipairs(s) do c.sib, c.idx = s, i end
    end
    n = p
  end
end
local function matches(n, sel)
  siblings(n)
  for _, c in ipairs(selectors(sel)) do if C.match(n, c, 1) then return true end end
  return false
end
local function query(n, sel, all)
  local out = {}
  walk(n, function(c)
    if matches(c, sel) then out[#out + 1] = c if not all then return true end end
  end)
  return out
end

-- ===== eventos =====
local listeners = setmetatable({}, {__mode = "k"}) -- alvo -> tipo -> lista
local WIN = {}
local function capture(opt)
  if type(opt) == "table" then return truthy(R.G(opt, "capture")), truthy(R.G(opt, "once")) end
  return truthy(opt), false
end
local function listen(t, type_, f, opt)
  if type(f) ~= "table" then return end
  local cap, once = capture(opt)
  listeners[t] = listeners[t] or {}
  local l = listeners[t][type_] or {}
  listeners[t][type_] = l
  for _, e in ipairs(l) do if e.f == f and e.cap == cap then return end end
  l[#l + 1] = {f = f, cap = cap, once = once}
end
local function unlisten(t, type_, f, opt)
  local cap = capture(opt)
  local l = listeners[t] and listeners[t][type_]
  for i, e in ipairs(l or {}) do if e.f == f and e.cap == cap then e.gone = true table.remove(l, i) return end end
end
local function report(e) R.log("error", tostring(e)) end
local function invoke(f, this, ev)
  local i = type(f) == "table" and rawget(f, true)
  local h
  if not i and type(f) == "table" then h = R.G(f, "handleEvent") i, this = h and rawget(h, true), f end
  if not i then return end
  local ok, r = pcall(i, this, ev)
  if not ok then report(r) return end
  return r
end
local inline = setmetatable({}, {__mode = "k"})
local function handler(t, type_)
  local x = t == WIN and R.global or wrap(t)
  local f = R.G(x, "on" .. type_)
  if type(f) == "table" and rawget(f, true) then return f, x end
  local code = t ~= WIN and t.attrs and t.attrs["on" .. type_]
  if code then
    local c = inline[t] or {}
    inline[t] = c
    if c[code] == nil then
      R.global.__h = nil
      local ok, err = R.run("__h = function(event) {\n" .. code .. "\n}", "on" .. type_)
      if not ok then report(err) end
      c[code] = R.G(R.global, "__h") or false
    end
    if c[code] then return c[code], x end
  end
end
local function makeEvent(type_, init)
  local ev = obj(init)
  R.S(ev, "type", type_)
  if R.G(ev, "bubbles") == nil then R.S(ev, "bubbles", false) end
  R.S(ev, "defaultPrevented", false)
  R.S(ev, "preventDefault", fn("preventDefault", 0, function() R.S(ev, "defaultPrevented", true) end))
  R.S(ev, "stopPropagation", fn("stopPropagation", 0, function() R.S(ev, "__stop", true) end))
  R.S(ev, "stopImmediatePropagation", fn("stopImmediatePropagation", 0, function() R.S(ev, "__stop", true) R.S(ev, "__now", true) end))
  return ev
end
-- t: no, ou WIN; devolve false se houve preventDefault
function dispatch(t, ev)
  local type_ = str(R.G(ev, "type"))
  local path = {t}
  if t ~= WIN then
    local n = t.parent
    while n do path[#path + 1] = n n = n.parent end
    if path[#path] == root and type_ ~= "load" then path[#path + 1] = WIN end
  end
  local function at(n) return n == WIN and R.global or wrap(n) end
  R.S(ev, "target", at(t))
  local function run(n, cap)
    local this = at(n)
    R.S(ev, "currentTarget", this)
    local l = listeners[n] and listeners[n][type_]
    local copy = {}
    for i, e in ipairs(l or {}) do copy[i] = e end
    for _, e in ipairs(copy) do
      if e.cap == cap and not e.gone and not truthy(R.G(ev, "__now")) then
        if e.once then unlisten(n, type_, e.f, e.cap) end
        invoke(e.f, this, ev)
      end
    end
    if not cap then
      local f = handler(n, type_)
      if f and invoke(f, this, ev) == false then R.S(ev, "defaultPrevented", true) end
    end
  end
  for i = #path, 2, -1 do if truthy(R.G(ev, "__stop")) then break end run(path[i], true) end
  if not truthy(R.G(ev, "__stop")) then run(t, true) run(t, false) end
  if truthy(R.G(ev, "bubbles")) then
    for i = 2, #path do if truthy(R.G(ev, "__stop")) then break end run(path[i], false) end
  end
  R.jobs()
  return not truthy(R.G(ev, "defaultPrevented"))
end

-- ===== formularios: o mesmo estado que o forms.lua usa =====
local function options(n) return query(n, "option", true) end
local function optionValue(c) return c.attrs.value or text(c):gsub("%s+", " "):match("^ ?(.-) ?$") end
local function selected(n)
  local l = options(n)
  if n.sel then return n.sel, l end
  for i, c in ipairs(l) do if c.attrs.selected then return i, l end end
  return 1, l
end
local function value(n)
  if n.tag == "select" then local i, l = selected(n) return l[i] and optionValue(l[i]) or "" end
  if n.val then return n.val end
  if n.tag == "textarea" then return text(n) end
  if n.tag == "option" then return optionValue(n) end
  local t = (n.attrs.type or ""):lower()
  return n.attrs.value or ((t == "checkbox" or t == "radio") and "on" or "")
end

-- ===== style, classList, dataset =====
local function kebab(k) return k:sub(1, 2) == "--" and k or (k:gsub("%u", function(c) return "-" .. c:lower() end):gsub("^webkit%-", "-webkit-"):gsub("^css%-float$", "float")) end
local function styles(n)
  local keys, map = {}, {}
  for d in (n.attrs.style or ""):gmatch("[^;]+") do
    local k, v = d:match("^%s*([^:%s]+)%s*:%s*(.-)%s*$")
    if k then if map[k] == nil then keys[#keys + 1] = k end map[k] = v end
  end
  return keys, map
end
local function setStyle(n, k, v)
  local keys, map = styles(n)
  if map[k] == nil then keys[#keys + 1] = k end
  map[k] = v
  local out = {}
  for _, key in ipairs(keys) do if map[key] and map[key] ~= "" then out[#out + 1] = key .. ": " .. map[key] end end
  n.attrs.style = table.concat(out, "; ")
  changed()
end

-- objeto "hospedeiro": get(k)/set(k, v) em Lua
local function host(get, set, ownkeys)
  local expando = {}
  local mt
  mt = {proxy = true, proto = R.ObjectProto,
    __index = function(x, k)
      if k == false or k == true then return nil end
      local v = get(k)
      if v ~= nil then return v end
      v = expando[k]
      if v ~= nil then return v end
      return R.ObjectProto[k]
    end,
    __newindex = function(_, k, v) if not set(k, v) then expando[k] = v end end,
    getown = function(x, k) local v = get(k) if v == nil then v = expando[k] end return v ~= nil, v, nil, true end,
    has = function(x, k) return get(k) ~= nil or expando[k] ~= nil or R.ObjectProto[k] ~= nil end,
    keys = function() local out = ownkeys and ownkeys() or {} for k in pairs(expando) do out[#out + 1] = k end return out end,
    del = function(_, k) expando[k] = nil return true end,
    define = function(_, k, d) expando[k] = d.value return true end}
  return setmetatable({}, mt)
end

local function styleObj(n)
  local methods = {
    setProperty = fn("setProperty", 2, function(_, k, v) setStyle(n, str(k), v == nil and "" or str(v)) end),
    getPropertyValue = fn("getPropertyValue", 1, function(_, k) local _, m = styles(n) return m[str(k)] or "" end),
    removeProperty = fn("removeProperty", 1, function(_, k) setStyle(n, str(k), "") end),
  }
  return host(function(k)
    if methods[k] then return methods[k] end
    if type(k) ~= "string" then return end
    if k == "cssText" then return n.attrs.style or "" end
    local _, m = styles(n)
    return m[kebab(k)] or ""
  end, function(k, v)
    if type(k) ~= "string" then return end
    if k == "cssText" then setAttr(n, "style", str(v)) else setStyle(n, kebab(k), (v == NULL or v == nil) and "" or str(v)) end
    return true
  end)
end
local function classList(n)
  local function get() local l = {} for w in (n.attrs.class or ""):gmatch("%S+") do l[#l + 1] = w end return l end
  local function has(l, w) for i, x in ipairs(l) do if x == w then return i end end end
  local function save(l) setAttr(n, "class", table.concat(l, " ")) end
  local function edit(on, ...)
    local l = get()
    for i = 1, select("#", ...) do
      local w = str((select(i, ...)))
      local at = has(l, w)
      if on and not at then l[#l + 1] = w elseif not on and at then table.remove(l, at) end
    end
    save(l)
  end
  local methods = {
    add = fn("add", 1, function(_, ...) edit(true, ...) end),
    remove = fn("remove", 1, function(_, ...) edit(false, ...) end),
    contains = fn("contains", 1, function(_, w) return has(get(), str(w)) ~= nil end),
    toggle = fn("toggle", 1, function(_, w, force)
      local on
      if force == nil then on = not has(get(), str(w)) else on = truthy(force) end
      edit(on, w) return on
    end),
    replace = fn("replace", 2, function(_, a, b) local l = get() local i = has(l, str(a)) if not i then return false end l[i] = str(b) save(l) return true end),
    item = fn("item", 1, function(_, i) return get()[i + 1] or NULL end),
    forEach = fn("forEach", 1, function(_, f) for i, w in ipairs(get()) do R.call(f, nil, w, i - 1) end end),
  }
  return host(function(k)
    if methods[k] then return methods[k] end
    if k == "length" then return #get() end
    if k == "value" then return n.attrs.class or "" end
    if type(k) == "string" and k:find("^%d+$") then return get()[tonumber(k) + 1] end
  end, function() end)
end
local function dataset(n)
  local function name(k) return "data-" .. kebab(k) end
  return host(function(k) if type(k) == "string" then return n.attrs[name(k)] end end,
    function(k, v) if type(k) == "string" then setAttr(n, name(k), str(v)) return true end end,
    function()
      local out = {}
      for k in pairs(n.attrs) do if k:sub(1, 5) == "data-" then out[#out + 1] = k:sub(6):gsub("%-(%l)", string.upper) end end
      return out
    end)
end

-- ===== o objeto de cada no =====
local function list(l) local out = {} for i, n in ipairs(l) do out[i] = wrap(n) end return array(out) end
local function opt(n) return n and wrap(n) or NULL end
local function sibling(n, d, el)
  local i, p = index(n)
  while i do
    i = i + d
    local c = p.children[i]
    if not c then break end
    if not el or c.tag then return wrap(c) end
  end
  return NULL
end
local function many(...) local out = {} for i = 1, select("#", ...) do for _, c in ipairs(incoming((select(i, ...)))) do out[#out + 1] = c end end return out end
local function find(n, id) return walk(n, function(c) return c.attrs.id == id end) end

local M = {} -- metodos (this -> no)
local function method(name, n, f)
  M[name] = fn(name, n, function(this, ...)
    local x = node(this)
    if not x then if this == R.global or this == nil then x = WIN else R.throw("TypeError", "Illegal invocation") end end
    return f(x, ...)
  end)
end
method("addEventListener", 2, function(n, t, f, op) listen(n, str(t), f, op) end)
method("removeEventListener", 2, function(n, t, f, op) unlisten(n, str(t), f, op) end)
method("dispatchEvent", 1, function(n, ev) return dispatch(n, ev) end)
method("getElementById", 1, function(n, id) return opt(find(n, str(id))) end)
method("querySelector", 1, function(n, s) return opt(query(n, str(s))[1]) end)
method("querySelectorAll", 1, function(n, s) return list(query(n, str(s), true)) end)
method("getElementsByTagName", 1, function(n, s) return list(query(n, str(s), true)) end)
method("getElementsByClassName", 1, function(n, s) return list(query(n, (" " .. str(s)):gsub("%s+(%S+)", ".%1"), true)) end)
method("getElementsByName", 1, function(n, s) return list(query(n, '[name="' .. str(s) .. '"]', true)) end)
method("createElement", 1, function(_, t) return wrap(element(str(t):lower())) end)
method("createElementNS", 2, function(_, _, t) return wrap(element(str(t):lower())) end)
method("createTextNode", 1, function(_, s) return wrap({text = str(s)}) end)
method("createComment", 1, function() return wrap({text = ""}) end)
method("createDocumentFragment", 0, function() return wrap(element("#fragment")) end)
method("getAttribute", 1, function(n, k) return n.attrs[str(k):lower()] or NULL end)
method("setAttribute", 2, function(n, k, v) setAttr(n, str(k):lower(), str(v)) end)
method("removeAttribute", 1, function(n, k) setAttr(n, str(k):lower(), nil) end)
method("hasAttribute", 1, function(n, k) return n.attrs[str(k):lower()] ~= nil end)
method("toggleAttribute", 1, function(n, k, f)
  k = str(k):lower()
  local on
  if f == nil then on = n.attrs[k] == nil else on = truthy(f) end
  setAttr(n, k, on and (n.attrs[k] or "") or nil)
  return on
end)
method("append", 1, function(n, ...) insert(n, many(...)) end)
method("prepend", 1, function(n, ...) insert(n, many(...), n.children[1]) end)
method("appendChild", 1, function(n, c) insert(n, incoming(c)) return c end)
method("insertBefore", 2, function(n, c, ref) insert(n, incoming(c), node(ref)) return c end)
method("removeChild", 1, function(n, c) local x = node(c) if x and x.parent == n then detach(x) changed() end return c end)
method("replaceChild", 2, function(n, new, old) local x = node(old) if x and x.parent == n then insert(n, incoming(new), x) detach(x) end return old end)
method("replaceChildren", 0, function(n, ...) local l = many(...) for i = #n.children, 1, -1 do detach(n.children[i]) end insert(n, l) end)
method("remove", 0, function(n) detach(n) changed() end)
method("replaceWith", 1, function(n, ...) local p = n.parent if p then insert(p, many(...), n) detach(n) end end)
method("before", 1, function(n, ...) local p = n.parent if p then insert(p, many(...), n) end end)
method("after", 1, function(n, ...) local i, p = index(n) if i then insert(p, many(...), p.children[i + 1]) end end)
method("cloneNode", 0, function(n, deep) return wrap(clone(n, truthy(deep))) end)
method("contains", 1, function(n, c) local x = node(c) while x do if x == n then return true end x = x.parent end return false end)
method("hasChildNodes", 0, function(n) return #(n.children or {}) > 0 end)
method("matches", 1, function(n, s) return matches(n, str(s)) end)
method("closest", 1, function(n, s)
  s = str(s)
  while n and n.parent do if matches(n, s) then return wrap(n) end n = n.parent end
  return NULL
end)
local function adjacent(n, where, l)
  where = str(where):lower()
  local i, p = index(n)
  if where == "beforeend" then insert(n, l)
  elseif where == "afterbegin" then insert(n, l, n.children[1])
  elseif where == "beforebegin" and p then insert(p, l, n)
  elseif where == "afterend" and p then insert(p, l, p.children[i + 1]) end
end
method("insertAdjacentHTML", 2, function(n, w, s) adjacent(n, w, fromHtml(str(s))) end)
method("insertAdjacentElement", 2, function(n, w, c) adjacent(n, w, incoming(c)) return c end)
method("insertAdjacentText", 2, function(n, w, s) adjacent(n, w, {{text = str(s)}}) end)
method("getBoundingClientRect", 0, function(n)
  local x, y, w, h = 0, 0, 0, 0
  if o.rect then x, y, w, h = o.rect(n) end
  return obj{x = x, y = y, left = x, top = y, width = w, height = h, right = x + w, bottom = y + h}
end)
method("focus", 0, function(n) if o.focus then o.focus(n) end end)
method("blur", 0, function() if o.focus then o.focus() end end)
method("scrollIntoView", 0, function(n) if o.focus then o.focus(n, true) end end)
method("click", 0, function(n) D.click(n) end)
method("submit", 0, function(n) if o.submit then o.submit(n) end end)
method("requestSubmit", 0, function(n) if dispatch(n, makeEvent("submit", {bubbles = true, cancelable = true})) and o.submit then o.submit(n) end end)
method("reset", 0, function(n) walk(n, function(c) c.val, c.on, c.sel, c.cur = nil, nil, nil, nil end) changed() end)

local REFLECT = {id = "id", className = "class", name = "name", placeholder = "placeholder", title = "title", alt = "alt", htmlFor = "for", rel = "rel"}
local URLS = {href = "href", src = "src", action = "action"}
local BOOL = {disabled = "disabled", hidden = "hidden", required = "required", readOnly = "readonly", multiple = "multiple", open = "open"}
local NODE_GET = {
  nodeType = function(n) return n.text and 3 or n == root and 9 or n.tag == "#fragment" and 11 or 1 end,
  nodeName = function(n) return n.text and "#text" or n == root and "#document" or n.tag:upper() end,
  parentNode = function(n) return opt(n.parent) end,
  parentElement = function(n) return n.parent and n.parent ~= root and wrap(n.parent) or NULL end,
  childNodes = function(n) local out = {} for i, c in ipairs(n.children or {}) do out[i] = c end return list(out) end,
  children = function(n) return list(elements(n)) end,
  childElementCount = function(n) return #elements(n) end,
  firstChild = function(n) return opt(n.children and n.children[1]) end,
  lastChild = function(n) return opt(n.children and n.children[#n.children]) end,
  firstElementChild = function(n) return opt(elements(n)[1]) end,
  lastElementChild = function(n) local l = elements(n) return opt(l[#l]) end,
  nextSibling = function(n) return sibling(n, 1) end,
  previousSibling = function(n) return sibling(n, -1) end,
  nextElementSibling = function(n) return sibling(n, 1, true) end,
  previousElementSibling = function(n) return sibling(n, -1, true) end,
  textContent = text,
  nodeValue = function(n) return n.text or NULL end,
  data = function(n) return n.text end,
  isConnected = function(n) while n.parent do n = n.parent end return n == root end,
  ownerDocument = function() return wrap(root) end,
}
local EL_GET = {
  tagName = function(n) return n.tag:upper() end, localName = function(n) return n.tag end,
  innerText = text, innerHTML = inner,
  outerHTML = function(n) local out = {} html(n, out) return table.concat(out) end,
  style = styleObj, classList = classList, dataset = dataset,
  value = value,
  checked = function(n) if n.on == nil then return n.attrs.checked ~= nil end return n.on end,
  selectedIndex = function(n) return (selected(n)) - 1 end,
  options = function(n) return list(options(n)) end,
  elements = function(n) return list(query(n, "input,select,textarea,button", true)) end,
  form = function(n) while n and n.tag ~= "form" do n = n.parent end return opt(n) end,
  type = function(n) return n.attrs.type or (n.tag == "input" and "text") or (n.tag == "button" and "submit") or "" end,
  content = function(n) return n.tag == "meta" and (n.attrs.content or "") or wrap(n) end,
}
for _, k in ipairs{"offsetWidth", "clientWidth", "scrollWidth"} do EL_GET[k] = function(n) if o.rect then local _, _, w = o.rect(n) return w end return 0 end end
for _, k in ipairs{"offsetHeight", "clientHeight", "scrollHeight"} do EL_GET[k] = function(n) if o.rect then local _, _, _, h = o.rect(n) return h end return 0 end end
for _, k in ipairs{"offsetTop", "offsetLeft", "scrollTop", "scrollLeft"} do EL_GET[k] = function() return 0 end end

local DOC_GET = {
  documentElement = function() return opt(walk(root, function(c) return c.tag == "html" end)) end,
  body = function() return opt(walk(root, function(c) return c.tag == "body" end)) end,
  head = function() return opt(walk(root, function(c) return c.tag == "head" end)) end,
  title = function() return D.title or o.title or "" end,
  cookie = function() local out = {} for k, v in pairs(D.cookies) do out[#out + 1] = k .. "=" .. v end return table.concat(out, "; ") end,
  readyState = function() return D.ready or "loading" end,
  defaultView = function() return R.global end,
  location = function() return R.G(R.global, "location") end,
  activeElement = function() return opt(o.active and o.active()) end,
  nodeType = function() return 9 end,
}
D.cookies = o.cookies or {}

local function setter(n, k, v)
  if n.text then
    if k == "textContent" or k == "data" or k == "nodeValue" then n.text = str(v) changed() return true end
    return
  end
  if k == "textContent" or k == "innerText" then
    for i = #n.children, 1, -1 do detach(n.children[i]) end
    n.val = nil
    local s = v == NULL and "" or str(v)
    if n.code then n.code = s elseif s ~= "" then insert(n, {{text = s}}) else changed() end
  elseif k == "innerHTML" then
    for i = #n.children, 1, -1 do detach(n.children[i]) end
    insert(n, fromHtml(str(v)))
  elseif k == "outerHTML" then local p = n.parent if p then insert(p, fromHtml(str(v)), n) detach(n) end
  elseif REFLECT[k] then setAttr(n, REFLECT[k], str(v))
  elseif URLS[k] then setAttr(n, URLS[k], str(v))
  elseif BOOL[k] then setAttr(n, BOOL[k], truthy(v) and "" or nil)
  elseif k == "value" then
    local s = v == NULL and "" or str(v)
    if n.tag == "select" then for i, c in ipairs(options(n)) do if optionValue(c) == s then n.sel = i end end
    else n.val, n.cur = s, #s end
    changed()
  elseif k == "checked" then n.on = truthy(v) changed()
  elseif k == "selectedIndex" then n.sel = v + 1 changed()
  elseif k == "style" then setAttr(n, "style", str(v))
  else return end
  return true
end

local cache = setmetatable({}, {__mode = "k"}) -- style/classList/dataset por no
local CACHED = {style = true, classList = true, dataset = true}
function wrap(n)
  local x = objs[n]
  if x then return x end
  local doc = n == root
  x = host(function(k)
    if type(k) ~= "string" then return end
    if M[k] then return M[k] end
    if doc and DOC_GET[k] then return DOC_GET[k]() end
    if NODE_GET[k] then return NODE_GET[k](n) end
    if n.text then return end
    if CACHED[k] then
      cache[n] = cache[n] or {}
      cache[n][k] = cache[n][k] or EL_GET[k](n)
      return cache[n][k]
    end
    if EL_GET[k] then return EL_GET[k](n) end
    if REFLECT[k] then return n.attrs[REFLECT[k]] or "" end
    if URLS[k] then local v = n.attrs[URLS[k]] return v and (o.resolve(v) or v) or "" end
    if BOOL[k] then return n.attrs[BOOL[k]] ~= nil end
    if k:sub(1, 2) == "on" then return NULL end
  end, function(k, v)
    if type(k) ~= "string" then return end
    if doc then
      if k == "title" then D.title = str(v) changed() return true end
      if k == "cookie" then local a, b = str(v):match("^%s*([^=;]+)=([^;]*)") if a then D.cookies[a] = b end return true end
      return
    end
    return setter(n, k, v)
  end)
  -- "onclick" lido sem valor devolve null, mas a atribuicao precisa vencer
  if not doc and not n.text then
    local mt = getmetatable(x)
    local idx, new, own = mt.__index, mt.__newindex, {}
    mt.__index = function(t, k) if own[k] ~= nil then return own[k] end return idx(t, k) end
    mt.__newindex = function(t, k, v) if type(k) == "string" and k:sub(1, 2) == "on" then own[k] = v else new(t, k, v) end end
  end
  objs[n], nodes[x] = x, n
  return x
end
D.wrap, D.node = wrap, node

-- ===== eventos vindos da tela =====
function D.fire(n, type_, init)
  init = init or {}
  if init.bubbles == nil then init.bubbles = true end
  return dispatch(n or WIN, makeEvent(type_, init))
end
function D.click(n)
  D.fire(n, "mousedown")
  D.fire(n, "mouseup")
  local box = n.tag == "input" and (n.attrs.type == "checkbox" or n.attrs.type == "radio")
  return D.fire(n, "click", box and {} or nil)
end
function D.loaded()
  D.ready = "interactive"
  D.fire(root, "DOMContentLoaded")
  D.ready = "complete"
  dispatch(WIN, makeEvent("load", {}))
end

-- ===== globais =====
local G = R.global
local function global(k, v) R.S(G, k, v) end
global("document", wrap(root))
for _, k in ipairs{"window", "self", "globalThis", "top", "parent"} do global(k, G) end
for _, k in ipairs{"addEventListener", "removeEventListener", "dispatchEvent"} do global(k, M[k]) end
local W, H = o.size()
global("innerWidth", W) global("innerHeight", H) global("devicePixelRatio", 1)
global("scrollX", 0) global("scrollY", 0)
global("navigator", obj{userAgent = "Mozilla/5.0 (compatible; Nexus; CC: Tweaked)", language = "pt-BR", languages = array{"pt-BR", "pt", "en"}, onLine = true})
global("alert", fn("alert", 1, function(_, s) o.status(s == nil and "" or str(s)) end))
global("confirm", fn("confirm", 1, function(_, s) o.status(str(s)) return false end))
global("prompt", fn("prompt", 1, function(_, s) o.status(str(s)) return NULL end))
global("scrollTo", fn("scrollTo", 2, function() end))
global("getComputedStyle", fn("getComputedStyle", 1, function(_, el)
  local n = node(el)
  return n and styleObj(n) or obj{}
end))
global("matchMedia", fn("matchMedia", 1, function(_, q)
  q = str(q)
  local nop = fn("nop", 0, function() end)
  return obj{matches = C.media(q) and true or false, media = q, addEventListener = nop, removeEventListener = nop, addListener = nop, removeListener = nop}
end))
global("__resolve", fn("resolve", 1, function(_, u) return o.resolve(str(u)) or str(u) end))
global("__go", fn("go", 1, function(_, u) local t = o.resolve(str(u)) if t then o.navigate(t) end end))
global("__url", fn("url", 1, function(_, u)
  if u ~= nil and u ~= NULL then D.url = o.resolve(str(u)) or D.url if o.address then o.address(D.url) end end
  return D.url or o.url
end))
global("__http", fn("http", 5, function(_, u, method_, body, headers, cb)
  local h = {}
  if type(headers) == "table" then for _, k in ipairs(R.ownKeys(headers)) do h[k] = str(R.G(headers, k)) end end
  o.http(str(u), str(method_):upper(), (body ~= nil and body ~= NULL) and str(body) or nil, h, function(status, text_, type_, final)
    local ok, e = pcall(R.call, cb, nil, status, text_ or "", type_ or "", final or "")
    if not ok then report(e) end
    R.jobs()
  end)
end))
local store = o.storage or {}
local function storage(kind)
  store[kind] = store[kind] or {}
  local t = store[kind]
  local methods = {
    getItem = fn("getItem", 1, function(_, k) return t[str(k)] or NULL end),
    setItem = fn("setItem", 2, function(_, k, v) t[str(k)] = str(v) end),
    removeItem = fn("removeItem", 1, function(_, k) t[str(k)] = nil end),
    clear = fn("clear", 0, function() for k in pairs(t) do t[k] = nil end end),
  }
  return host(function(k) return methods[k] or t[k] end, function(k, v) t[k] = str(v) return true end)
end
global("localStorage", storage("local"))
global("sessionStorage", storage("session"))

local PRELUDE = [==[
// dentro de classe o motor analisa tudo de uma vez (sem corpo preguicoso)
(class { static run(g){
var http = g.__http, go = g.__go, url = g.__url, resolve = g.__resolve;
function parts(u){ var m = /^(\w+:)\/\/([^\/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/.exec(u) || [];
  var host = m[2] || "", p = host.split(":");
  return {href: u, protocol: m[1] || "", host: host, hostname: p[0] || "", port: p[1] || "", pathname: m[3] || "/", search: m[4] || "", hash: m[5] || "", origin: (m[1] || "") + "//" + host} }
var location = {assign: function(u){ go(u) }, replace: function(u){ go(u) }, reload: function(){ go(url()) }, toString: function(){ return url() }};
["href","protocol","host","hostname","port","pathname","search","hash","origin"].forEach(function(k){
  Object.defineProperty(location, k, {get: function(){ return parts(url())[k] }, set: function(v){ if (k === "href") go(v) }, enumerable: true}) });
Object.defineProperty(g, "location", {get: function(){ return location }, set: function(v){ go(v) }});
var history = {state: null, length: 1,
  pushState: function(s, t, u){ this.state = s; if (u != null) url(u) },
  replaceState: function(s, t, u){ this.state = s; if (u != null) url(u) },
  back: function(){}, forward: function(){}, go: function(){}};
g.history = history;
function Headers(h){ var m = {}; for (var k in h) m[k.toLowerCase()] = h[k]; this.map = m }
Headers.prototype.get = function(k){ var v = this.map[String(k).toLowerCase()]; return v === undefined ? null : v };
Headers.prototype.has = function(k){ return this.get(k) !== null };
g.fetch = function(input, init){
  var opt = init || {};
  return new Promise(function(ok, fail){
    var u = typeof input === "string" ? input : (input.url || String(input));
    http(u, opt.method || "GET", opt.body, opt.headers || {}, function(status, text, type, final){
      if (!status) return fail(new TypeError("Failed to fetch"));
      var r = {status: status, ok: status >= 200 && status < 300, url: final, statusText: "", headers: new Headers({"content-type": type}),
        text: function(){ return Promise.resolve(text) },
        json: function(){ return new Promise(function(a){ a(JSON.parse(text)) }) },
        clone: function(){ return r }};
      ok(r) }) }) };
function XHR(){ this.readyState = 0; this.status = 0; this.responseText = ""; this.response = ""; this.h = {}; this.l = {}; this.type = "" }
XHR.prototype.open = function(m, u){ this.m = m; this.u = u; this.readyState = 1 };
XHR.prototype.setRequestHeader = function(k, v){ this.h[k] = v };
XHR.prototype.getResponseHeader = function(k){ return k.toLowerCase() === "content-type" ? this.type : null };
XHR.prototype.getAllResponseHeaders = function(){ return "content-type: " + this.type };
XHR.prototype.addEventListener = function(t, f){ (this.l[t] = this.l[t] || []).push(f) };
XHR.prototype.abort = function(){ this.dead = true };
XHR.prototype.emit = function(t){ var e = {type: t, target: this}; if (this["on" + t]) this["on" + t](e); var self = this; (this.l[t] || []).forEach(function(f){ f.call(self, e) }) };
XHR.prototype.send = function(body){ var x = this; http(x.u, x.m, body, x.h, function(status, text, type){
  if (x.dead) return;
  x.status = status; x.type = type; x.responseText = text; x.readyState = 4;
  x.response = x.responseType === "json" ? JSON.parse(text) : text;
  x.emit("readystatechange"); x.emit(status ? "load" : "error"); x.emit("loadend") }) };
g.XMLHttpRequest = XHR;
function Observer(){}
Observer.prototype.observe = function(){}; Observer.prototype.unobserve = function(){}; Observer.prototype.disconnect = function(){}; Observer.prototype.takeRecords = function(){ return [] };
g.MutationObserver = g.IntersectionObserver = g.ResizeObserver = g.PerformanceObserver = Observer;
function Event(t, i){ i = i || {}; this.type = t; this.bubbles = !!i.bubbles; this.cancelable = !!i.cancelable; this.detail = i.detail; this.defaultPrevented = false;
  var self = this; this.preventDefault = function(){ self.defaultPrevented = true }; this.stopPropagation = function(){ self.__stop = true } }
g.Event = g.CustomEvent = g.MouseEvent = g.KeyboardEvent = Event;
if (!g.requestAnimationFrame) { g.requestAnimationFrame = function(f){ return setTimeout(function(){ f(Date.now()) }, 50) }; g.cancelAnimationFrame = function(i){ clearTimeout(i) } }
} }).run(window);
]==]
local ok, err = R.run(PRELUDE, "dom")
if not ok then report(err) end
return D
end
