-- dom.js: o DOM visto pelo script. Embrulha os nos de engine/dom.lua (um objeto por no, sem copia).
-- return function(R, o) com o = {root, title, url, changed(), navigate(url), parse(html)->raiz, css,
--   http(url, metodo, corpo, cabecalhos, cb(status, texto, tipo, url)), resolve(u), status(s), size() -> w,h}
return function(R, o)
local NULL, unpack = R.NULL, table.unpack or unpack
local C = o.css
local X = o.dom -- engine/dom.lua: leitor e escritor de HTML/SVG
local root = o.root
local D = {}
local wrap, dispatch

-- prototipos por tipo de no, para instanceof, Element.prototype e customElements
local protos = {}
do
  local function make(name, parent) protos[name] = R.newobj(protos[parent] or R.ObjectProto) end
  make("EventTarget") make("Node", "EventTarget") make("Element", "Node") make("HTMLElement", "Element")
  make("SVGElement", "Element") make("CharacterData", "Node") make("Text", "CharacterData") make("Comment", "CharacterData")
  make("Document", "Node") make("DocumentFragment", "Node") make("Event") make("CustomEvent", "Event") make("MouseEvent", "Event")
  make("KeyboardEvent", "Event") make("InputEvent", "Event") make("FocusEvent", "Event")
  for name, tag in pairs{Input = "input", TextArea = "textarea", Select = "select", Anchor = "a", Form = "form", Button = "button",
    Option = "option", Div = "div", IFrame = "iframe", Image = "img", Label = "label", Template = "template", Script = "script"} do
    make("HTML" .. name .. "Element", "HTMLElement")
    protos[tag] = protos["HTML" .. name .. "Element"]
  end
end
local custom = setmetatable({}, {__mode = "k"}) -- no -> prototipo da classe registrada
local function protoFor(n, doc)
  if doc then return protos.Document end
  if n.text then return protos.Text end
  if n.comment then return protos.Comment end
  if n.tag == "#fragment" then return protos.DocumentFragment end
  return custom[n] or (n.svg or n.ns) and protos.SVGElement or protos[n.tag] or protos.HTMLElement
end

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
local function changed() o.changed() if D.onchange then D.onchange() end end -- webapi.lua: MutationObserver
local hooks -- {born, connect, changed} do customElements, depois que o script dele roda
function D.custom(name, n, ...)
  if not (hooks and n.tag and n.tag:find("-", 1, true)) then return end
  local ok, e = pcall(R.call, R.G(hooks, name), nil, D.wrap(n), ...)
  if not ok then R.log("error", e) end
end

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
-- mudou algo dentro de um <svg>: o texto dele sera refeito antes do proximo desenho
local function touch(n)
  while n do
    if n.tag == "svg" and n.ns then n.stale = true end
    n = n.parent
  end
end
local function detach(n)
  touch(n.parent)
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
  touch(n)
  local old = n.attrs[k]
  n.attrs[k] = v
  if k == "class" then classes(n)
  elseif k == "value" then n.val, n.cur = nil, nil
  elseif k == "checked" then n.on = nil end
  if D.onattr then D.onattr(n) end -- webapi.lua: el.attributes
  D.custom("changed", n, k, old)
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
  if n.code and not n.ghost then out[#out + 1] = n.code end
  for _, c in ipairs(n.children or {}) do textOf(c, out) end
end
local function text(n) local out = {} textOf(n, out) return table.concat(out) end
local function clone(n, deep)
  if n.text then return {text = n.text} end
  if n.comment then return {comment = n.comment} end
  local c = element(n.tag)
  c.ns, c.ghost = n.ns, n.ghost
  for k, v in pairs(n.attrs) do c.attrs[k] = v end
  c.code, c.svg, c.val, c.on, c.sel, c.tpl = n.code, n.svg, n.val, n.on, n.sel, n.tpl
  classes(c)
  if deep then for i, k in ipairs(n.children) do local d = clone(k, true) d.parent = c c.children[i] = d end
  elseif c.svg then c.svg, c.stale = "", true end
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
  touch(p)
  for _, c in ipairs(list) do
    D.deep(c, function(e) if D.connected(e) then D.custom("connect", e) end end)
  end
  changed()
end
local function fromHtml(s, ctx)
  -- aspa sobrando depois de um valor (class="x"") faz o leitor de HTML engolir o resto
  s = s:gsub('(="[^"<>]*")"+([%s/>])', "%1%2")
  if ctx and ctx.ns then return X.xml(s, o.entities, {tag = "#fragment", attrs = {}, children = {}}).children end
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
local html = X.serialize
local function inner(n) if n.code then return n.code end local out = {} for _, c in ipairs(n.children) do html(c, out) end return table.concat(out) end -- script e style: o texto fica em code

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
local function report(e) if type(e) == "table" and type(e.v) == "table" then e = tostring(e.v.name) .. ": " .. tostring(e.v.message) .. "\n" .. tostring(e.v.stack) end R.log("error", tostring(e)) end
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
  local ev = R.newobj(protos.Event)
  for k, v in pairs(init or {}) do R.S(ev, k, v) end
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
  -- fora de uma arvore de sombra, o alvo e o hospedeiro dela
  local path, seen = {t}, {t}
  if t ~= WIN then
    local n, target = t, t
    while n.parent or n.host do
      if n.host then target = n.host end
      n = n.parent or n.host
      path[#path + 1], seen[#seen + 1] = n, target
    end
    if path[#path] == root and type_ ~= "load" then path[#path + 1], seen[#seen + 1] = WIN, target end
  end
  local function at(n) return n == WIN and R.global or wrap(n) end
  R.S(ev, "target", at(t))
  local function run(i, cap)
    local n = path[i]
    local this = at(n)
    R.S(ev, "target", at(seen[i]))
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
  for i = #path, 2, -1 do if truthy(R.G(ev, "__stop")) then break end run(i, true) end
  if not truthy(R.G(ev, "__stop")) then run(1, true) run(1, false) end
  if truthy(R.G(ev, "bubbles")) then
    for i = 2, #path do if truthy(R.G(ev, "__stop")) then break end run(i, false) end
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

-- display efetivo (folhas da pagina + atributo style): show/hide de bibliotecas dependem dele
local BLOCK = {}
for w in ("html body div p section article header footer main nav aside ul ol form h1 h2 h3 h4 h5 h6 table pre blockquote figure fieldset"):gmatch("%w+") do BLOCK[w] = "block" end
BLOCK.li = "list-item"
local book
local BASE = {display = "block", fs = 16} -- pai de quem esta no topo
local function display(n)
  if not book then
    book = C.book({classes = ANY, ids = ANY, tags = ANY}, nil, {})
    for _, s in ipairs(o.sheets or {}) do if C.media(s.media) then C.add(book, s.css) end end
  end
  siblings(n)
  local function style(x)
    local pd, vars = BASE, nil
    if x.parent and x.parent ~= root then pd, vars = style(x.parent) end
    return C.compute(book, x, pd, vars)
  end
  local ok, d = pcall(style, n)
  return ok and d and d.display or BLOCK[n.tag] or "inline"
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
      return mt.proto[k]
    end,
    __newindex = function(_, k, v) if not set(k, v) then expando[k] = v end end,
    getown = function(x, k) local v = get(k) if v == nil then v = expando[k] end return v ~= nil, v, nil, true end,
    has = function(x, k) return get(k) ~= nil or expando[k] ~= nil or mt.proto[k] ~= nil end,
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
method("createElement", 1, function(_, t)
  local n = element(str(t):lower())
  local x = wrap(n)
  D.custom("born", n)
  return x
end)
method("assignedNodes", 0, function(n) return list(C.flat(n)) end)
method("assignedElements", 0, function(n) local out = {} for _, c in ipairs(C.flat(n)) do if c.tag then out[#out + 1] = c end end return list(out) end)
method("createElementNS", 2, function(_, ns, t)
  local n = element(str(t):lower())
  if str(ns):find("svg", 1, true) then
    n.ns = "svg"
    if n.tag == "svg" then n.svg, n.stale = "", true end
  end
  return wrap(n)
end)
method("createTextNode", 1, function(_, s) return wrap({text = str(s)}) end)
method("createComment", 1, function(_, s) return wrap({comment = str(s)}) end)
method("createDocumentFragment", 0, function() return wrap(element("#fragment")) end)
method("getAttribute", 1, function(n, k) return n.attrs[str(k):lower()] or NULL end)
method("setAttributeNS", 3, function(n, _, k, v) setAttr(n, str(k):lower(), str(v)) end)
method("removeAttributeNS", 2, function(n, _, k) setAttr(n, str(k):lower(), nil) end)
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
local function equal(a, b)
  if a == b then return true end
  if a.tag ~= b.tag or a.text ~= b.text or a.comment ~= b.comment or a.code ~= b.code then return false end
  if not a.attrs then return true end
  for k, v in pairs(a.attrs) do if b.attrs[k] ~= v then return false end end
  for k in pairs(b.attrs) do if a.attrs[k] == nil then return false end end
  local x, y = a.children, b.children
  if #x ~= #y then return false end
  for i = 1, #x do if not equal(x[i], y[i]) then return false end end
  return true
end
method("isEqualNode", 1, function(n, o) local x = node(o) return x ~= nil and equal(n, x) end)
method("isSameNode", 1, function(n, o) return node(o) == n end)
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
  if o.rect then x, y, w, h = o.rect(n) y = y - (o.scrollPos and o.scrollPos() or 0) end
  return obj{x = x, y = y, left = x, top = y, width = w, height = h, right = x + w, bottom = y + h}
end)
method("focus", 0, function(n) if o.focus then o.focus(n) end end)
method("blur", 0, function() if o.focus then o.focus() end end)
method("scrollIntoView", 0, function(n) if o.scroll then o.scroll(n) end end)
method("click", 0, function(n) D.click(n) end)
method("submit", 0, function(n) if o.submit then o.submit(n) end end)
method("requestSubmit", 0, function(n) if dispatch(n, makeEvent("submit", {bubbles = true, cancelable = true})) and o.submit then o.submit(n) end end)
method("reset", 0, function(n) walk(n, function(c) c.val, c.on, c.sel, c.cur = nil, nil, nil, nil end) changed() end)

local REFLECT = {id = "id", className = "class", name = "name", placeholder = "placeholder", title = "title", alt = "alt", htmlFor = "for", rel = "rel"}
local URLS = {href = "href", src = "src", action = "action"}
local BOOL = {disabled = "disabled", hidden = "hidden", required = "required", readOnly = "readonly", multiple = "multiple", open = "open"}
local NODE_GET = {
  nodeType = function(n) return n.text and 3 or n.comment and 8 or n == root and 9 or n.tag == "#fragment" and 11 or 1 end,
  nodeName = function(n) return n.text and "#text" or n.comment and "#comment" or n == root and "#document" or n.ns and (X.CASE[n.tag] or n.tag) or n.tag:upper() end,
  namespaceURI = function(n) if n.text or n.comment then return nil end return n.ns and "http://www.w3.org/2000/svg" or "http://www.w3.org/1999/xhtml" end,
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
  textContent = function(n) return n.comment or text(n) end,
  nodeValue = function(n) return n.text or n.comment or NULL end,
  data = function(n) return n.text or n.comment end,
  isConnected = function(n) return D.connected(n) end,
  ownerDocument = function() return wrap(root) end,
}
local EL_GET = {
  tagName = function(n) return n.ns and (X.CASE[n.tag] or n.tag) or n.tag:upper() end, localName = function(n) return n.tag end,
  innerText = text, innerHTML = inner,
  outerHTML = function(n) local out = {} html(n, out) return table.concat(out) end,
  style = styleObj, classList = classList, dataset = dataset,
  -- so "prefetch": quem espera o onload de um preload ficaria parado
  relList = function() return obj{supports = fn("supports", 1, function(_, rel) return str(rel) == "prefetch" end)} end,
  value = value,
  checked = function(n) if n.on == nil then return n.attrs.checked ~= nil end return n.on end,
  selectedIndex = function(n) return (selected(n)) - 1 end,
  options = function(n) return list(options(n)) end,
  elements = function(n) return list(query(n, "input,select,textarea,button", true)) end,
  form = function(n) while n and n.tag ~= "form" do n = n.parent end return opt(n) end,
  type = function(n) return n.attrs.type or (n.tag == "input" and "text") or (n.tag == "button" and "submit") or "" end,
  -- <template>: o conteudo so e lido quando o script pede
  content = function(n)
    if n.tag == "meta" then return n.attrs.content or "" end
    if not n.frag then
      local f = element("#fragment")
      local list = n.tpl and fromHtml(n.tpl) or n.children
      n.frag, n.tpl, n.children = f, nil, {}
      for _, c in ipairs(list) do c.parent = f f.children[#f.children + 1] = c end
    end
    return wrap(n.frag)
  end,
  shadowRoot = function(n)
    local s = n.shadow
    if not s or s.mode ~= "open" then return NULL end
    local x = wrap(s)
    R.S(x, "host", wrap(n)) R.S(x, "mode", s.mode)
    return x
  end,
  assignedSlot = function(n)
    local s = n.parent and n.parent.shadow
    local found = s and walk(s, function(c) return c.tag == "slot" and (c.attrs.name or "") == (n.attrs and n.attrs.slot or "") end)
    return opt(found)
  end,
}
for _, k in ipairs{"offsetWidth", "clientWidth", "scrollWidth"} do EL_GET[k] = function(n) if o.rect then local _, _, w = o.rect(n) return w end return 0 end end
for _, k in ipairs{"offsetHeight", "clientHeight", "scrollHeight"} do EL_GET[k] = function(n) if o.rect then local _, _, _, h = o.rect(n) return h end return 0 end end
EL_GET.offsetLeft = function(n) if o.rect then return (o.rect(n)) end return 0 end
EL_GET.offsetTop = function(n) if o.rect then local _, y = o.rect(n) return y end return 0 end
EL_GET.scrollLeft = function() return 0 end
EL_GET.scrollTop = function(n) return (n.tag == "html" or n.tag == "body") and o.scrollPos and o.scrollPos() or 0 end

-- document.write na carga: o texto entra logo depois do script, na ordem; depois da carga nao faz nada
local wrote, tail
local function writer(name, ending)
  local f = fn(name, 1, function(_, ...)
    local s, cur = {}, D.current
    if not cur or not cur.parent then return end
    for i = 1, select("#", ...) do s[i] = str((select(i, ...))) end
    if wrote ~= cur then wrote, tail = cur, cur end
    local i, p = index(tail)
    local new = fromHtml(table.concat(s) .. ending, p)
    insert(p, new, p.children[i + 1])
    tail = new[#new] or tail
  end)
  return function() return f end
end
local DOC_GET = {
  write = writer("write", ""), writeln = writer("writeln", "\n"),
  documentElement = function() return opt(walk(root, function(c) return c.tag == "html" end)) end,
  body = function() return opt(walk(root, function(c) return c.tag == "body" end)) end,
  head = function() return opt(walk(root, function(c) return c.tag == "head" end)) end,
  title = function() return D.title or o.title or "" end,
  cookie = function() local out = {} for k, v in pairs(D.cookies) do if type(k) == "string" then out[#out + 1] = k .. "=" .. v end end return table.concat(out, "; ") end,
  readyState = function() return D.ready or "loading" end,
  defaultView = function() return R.global end,
  location = function() return R.G(R.global, "location") end,
  activeElement = function() return opt(o.active and o.active()) end,
  -- o Turbopack acha o proprio pedaco por aqui
  currentScript = function() if D.current then return opt(D.current) end return R.NULL end,
  nodeType = function() return 9 end,
}
D.cookies = o.cookies or {}
-- <base href> diz a partir de onde vale um endereco relativo
local plain = o.resolve
local function baseHref(n)
  for _, c in ipairs(n.children or {}) do
    if c.tag == "base" and c.attrs.href then return c.attrs.href end
    local h = (c.tag == "html" or c.tag == "head") and baseHref(c)
    if h then return h end
  end
end
o.resolve = function(u)
  local b = baseHref(o.root)
  return plain(u, b and plain(b) or nil)
end
D.cookies[1] = D.cookies[1] or {}

-- canvas.width/height, which libraries read before they ever ask for a context
local CANVAS = {width = 300, height = 150}
local function setter(n, k, v)
  if n.tag == "canvas" and CANVAS[k] then
    local size = tostring(math.max(0, math.floor(tonumber(str(v)) or 0)))
    if n.attrs[k] ~= size then setAttr(n, k, size) end
    return true
  end
  if n.text or n.comment then
    if k == "textContent" or k == "data" or k == "nodeValue" then
      if n.comment then n.comment = str(v) else n.text = str(v) end
      touch(n.parent) changed() return true
    end
    return
  end
  if k == "textContent" or k == "innerText" then
    for i = #n.children, 1, -1 do detach(n.children[i]) end
    n.val = nil
    local s = v == NULL and "" or str(v)
    if n.code then n.code = s elseif s ~= "" then insert(n, {{text = s}}) else touch(n) changed() end
  elseif k == "innerHTML" then
    for i = #n.children, 1, -1 do detach(n.children[i]) end
    n.frag, n.tpl = nil, nil
    insert(n, fromHtml(str(v), n))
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
  elseif k == "type" then setAttr(n, "type", str(v)) changed()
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
    local e = D.ext and D.ext[k] if e then local v = e(n, doc) if v ~= nil then return v end end -- webapi.lua
    if M[k] then return M[k] end
    if n.tag == "canvas" and CANVAS[k] then return tonumber((n.attrs[k] or ""):match("^%d+")) or CANVAS[k] end
    if doc and DOC_GET[k] then return DOC_GET[k]() end
    if NODE_GET[k] then return NODE_GET[k](n) end
    if n.text or n.comment then return end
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
  getmetatable(x).proto = protoFor(n, doc)
  -- "onclick" lido sem valor devolve null, mas a atribuicao precisa vencer
  if not doc and not n.text and not n.comment then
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
  local t = n.tag == "input" and n.attrs.type
  if t ~= "checkbox" and t ~= "radio" then return D.fire(n, "click") end
  -- como no navegador, "click" ja ve a caixa marcada; quem marca de fato e o formulario
  local old = n.on
  if old == nil then old = n.attrs.checked ~= nil end
  n.on = t == "radio" or not old
  local go_on = D.fire(n, "click", {})
  n.on = old
  return go_on
end
-- voltar, avancar ou #ancora na mesma pagina; state: o que history.pushState guardou
function D.pop(u, state, hash)
  D.url = u
  if state == nil then state = NULL end
  R.S(R.P(R.global, "history"), "state", state)
  dispatch(WIN, makeEvent("popstate", {state = state}))
  if hash then dispatch(WIN, makeEvent("hashchange", {})) end
end
function D.scrolled()
  dispatch(root, makeEvent("scroll", {bubbles = true}))
end
D.sight = o.sight
function D.loaded()
  D.ready = "interactive"
  D.fire(root, "DOMContentLoaded")
  D.ready = "complete"
  dispatch(WIN, makeEvent("load", {}))
end

-- ===== globais =====
local G = R.global
local function global(k, v) R.S(G, k, v) end
for name, p in pairs(M) do R.hidden(protos.Node, name, p) end
do
  local t = obj{}
  for name, p in pairs(protos) do if name:find("^%u") then R.S(t, name, p) end end
  global("__protos", t)
end
global("__upgrade", fn("upgrade", 2, function(_, el, proto)
  local n = node(el)
  if n then custom[n] = proto getmetatable(el).proto = proto end
  return el
end))
function D.connected(n)
  while n.parent or n.host do n = n.parent or n.host end
  return n == root
end
-- todo elemento da subarvore, contando as arvores de sombra
function D.deep(n, f)
  if n.tag then f(n) end
  if n.shadow then D.deep(n.shadow, f) end
  for _, c in ipairs(n.children or {}) do D.deep(c, f) end
end
D.wrap = wrap
global("__shadow", fn("shadow", 2, function(_, el, mode)
  local n = node(el)
  if n.shadow and not n.shadow.declared then return NULL end
  local s = element("#fragment")
  s.host, s.mode, n.shadow, root.scoped = n, str(mode), s, true
  local x = wrap(s)
  R.S(x, "host", el) R.S(x, "mode", s.mode)
  changed()
  return x
end))
global("__tagged", fn("tagged", 1, function(_, tag)
  tag = str(tag)
  local out = {}
  D.deep(root, function(n) if n.tag == tag then out[#out + 1] = n end end)
  return list(out)
end))
global("__random", fn("random", 1, function() return math.random(0, 255) end))
global("document", wrap(root))
for _, k in ipairs{"window", "self", "globalThis", "top", "parent"} do global(k, G) end
for _, k in ipairs{"addEventListener", "removeEventListener", "dispatchEvent"} do global(k, M[k]) end
local W, H = o.size()
global("innerWidth", W) global("innerHeight", H) global("devicePixelRatio", 1)
global("onhashchange", NULL) global("onpopstate", NULL) -- bibliotecas testam se existem
global("navigator", obj{userAgent = "Mozilla/5.0 (compatible; Nexus; CC: Tweaked)", platform = "Linux x86_64", vendor = "", maxTouchPoints = 1, hardwareConcurrency = 1, cookieEnabled = true, language = "pt-BR", languages = array{"pt-BR", "pt", "en"}, onLine = true})
global("alert", fn("alert", 1, function(_, s) o.status(s == nil and "" or str(s)) end))
global("confirm", fn("confirm", 1, function(_, s) o.status(str(s)) return false end))
global("prompt", fn("prompt", 1, function(_, s) o.status(str(s)) return NULL end))
do
  local function pos() return o.scrollPos and o.scrollPos() or 0 end
  local function to(add) return function(_, x, y)
    if type(x) == "table" then y = x.top end
    y = tonumber(y)
    if y and o.scroll then o.scroll(nil, math.max(0, y + (add and pos() or 0))) end
  end end
  for _, k in ipairs{"scrollTo", "scroll"} do global(k, fn(k, 2, to(false))) end
  global("scrollBy", fn("scrollBy", 2, to(true)))
  global("__pos", fn("pos", 0, pos))
end
global("getComputedStyle", fn("getComputedStyle", 1, function(_, el)
  local n = node(el)
  if not n then return obj{} end
  local st = styleObj(n)
  return host(function(k)
    if k == "display" then return display(n) end
    if k == "getPropertyValue" then return fn("getPropertyValue", 1, function(_, p) p = str(p) if p == "display" then return display(n) end local _, m = styles(n) return m[p] or "" end) end
    return R.G(st, k)
  end, function() return true end)
end))
global("matchMedia", fn("matchMedia", 1, function(_, q)
  q = str(q)
  local nop = fn("nop", 0, function() end)
  return obj{matches = C.media(q) and true or false, media = q, addEventListener = nop, removeEventListener = nop, addListener = nop, removeListener = nop}
end))
global("__resolve", fn("resolve", 1, function(_, u) return o.resolve(str(u)) or str(u) end))
global("__go", fn("go", 1, function(_, u) local t = o.resolve(str(u)) if t then o.navigate(t) end end))
global("__push", fn("push", 2, function(_, u, old)
  local t = o.resolve(str(u))
  if t then D.url = t if o.address then o.address(t, true, old) end end
end))
global("__hist", fn("hist", 1, function(_, n) if o.history then o.history(tonumber(n) or 0) end end))
global("__url", fn("url", 1, function(_, u)
  local t = u ~= nil and u ~= NULL and o.resolve(str(u)) -- about: e afins nao mudam o endereco
  if t then D.url = t if o.address then o.address(t) end end
  return D.url or o.url
end))
-- cabecalhos que o script nao pode mandar
local FORBIDDEN = {}
for w in ("accept-charset accept-encoding access-control-request-headers access-control-request-method connection content-length cookie cookie2 " ..
  "date dnt expect host keep-alive origin referer set-cookie te trailer transfer-encoding upgrade via"):gmatch("%S+") do FORBIDDEN[w] = true end
local function origin(u) return (u or ""):lower():match("^https?://[^/?#]+") end
-- cookies: D.cookies o que document.cookie ve, D.cookies[1] os HttpOnly. O CC junta varios Set-Cookie com virgula
local function keep(value)
  for line in value:gsub(",%s*([^=;,%s]+=)", "\n%1"):gmatch("[^\n]+") do
    local name, v = line:match("^%s*([^=;]+)=([^;]*)")
    if name then
      local at = line:lower()
      D.cookies[name], D.cookies[1][name] = nil, nil
      if not (at:find("max%-age=0") or at:find("max%-age=%-") or at:find("expires=[^;]*1970")) then
        (at:find(";%s*httponly") and D.cookies[1] or D.cookies)[name] = v
      end
    end
  end
end
global("__http", fn("http", 6, function(_, u, method_, body, headers, cb, credentials)
  local url = o.resolve(str(u)) or str(u)
  local h, typed = {}, false
  if type(headers) == "table" then
    for _, k in ipairs(R.ownKeys(headers)) do
      local n = k:lower()
      if not (FORBIDDEN[n] or n:find("^sec%-") or n:find("^proxy%-")) then h[k], typed = str(R.G(headers, k)), typed or n == "content-type" end
    end
  end
  body = (body ~= nil and body ~= NULL) and str(body) or nil
  -- sem isto o CC manda todo corpo como formulario
  if body and not typed then h["Content-Type"] = "text/plain;charset=UTF-8" end
  -- so o pote da origem da pagina existe: cookie nunca vai para outra
  local own = credentials ~= "omit" and origin(url) == origin(D.url or o.url)
  if own then
    local c = {}
    for _, jar in ipairs{D.cookies, D.cookies[1]} do for k, v in pairs(jar) do if type(k) == "string" then c[#c + 1] = k .. "=" .. v end end end
    if c[1] then h.Cookie = table.concat(c, "; ") end
  end
  o.http(url, str(method_):upper(), body, h, function(status, text_, type_, final, got)
    local seen = {}
    for k, v in pairs(got or {}) do
      if k:lower() ~= "set-cookie" then seen[k:lower()] = tostring(v) elseif own then keep(tostring(v)) end
    end
    local ok, e = pcall(R.call, cb, nil, status, text_ or "", type_ or "", final or "", obj(seen))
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
var http = g.__http, go = g.__go, url = g.__url, resolve = g.__resolve, push = g.__push, hist = g.__hist;
function parts(u){ var m = /^(\w+:)\/\/([^\/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/.exec(u) || [];
  var host = m[2] || "", p = host.split(":");
  return {href: u, protocol: m[1] || "", host: host, hostname: p[0] || "", port: p[1] || "", pathname: m[3] || "/", search: m[4] || "", hash: m[5] || "", origin: (m[1] || "") + "//" + host} }
var location = {assign: function(u){ go(u) }, replace: function(u){ go(u) }, reload: function(){ go(url()) }, toString: function(){ return url() }};
["href","protocol","host","hostname","port","pathname","search","hash","origin"].forEach(function(k){
  Object.defineProperty(location, k, {get: function(){ return parts(url())[k] }, set: function(v){
    if (k === "href") return go(v);
    if (k !== "hash") return;
    var h = String(v); if (h[0] !== "#") h = "#" + h;
    if (h === parts(url()).hash) return;
    url(url().replace(/#.*/, "") + h);
    setTimeout(function(){ g.dispatchEvent(new g.Event("hashchange")) }, 0) }, enumerable: true}) });
Object.defineProperty(g, "location", {get: function(){ return location }, set: function(v){ go(v) }});
var history = {state: null, length: 1,
  pushState: function(s, t, u){ var old = this.state; this.state = s; push(u == null ? url() : u, old) },
  replaceState: function(s, t, u){ this.state = s; if (u != null) url(u) },
  back: function(){ hist(-1) }, forward: function(){ hist(1) }, go: function(n){ hist(n || 0) }};
var pos = g.__pos;
["scrollY", "pageYOffset"].forEach(function(k){ Object.defineProperty(g, k, {get: function(){ return pos() }, configurable: true}) });
g.scrollX = g.pageXOffset = 0;
g.history = history;
function XHR(){ this.readyState = 0; this.status = 0; this.responseText = ""; this.response = ""; this.h = {}; this.l = {}; this.type = "" }
XHR.prototype.open = function(m, u){ this.m = m; this.u = u; this.readyState = 1 };
XHR.prototype.setRequestHeader = function(k, v){ this.h[k] = v };
XHR.prototype.getResponseHeader = function(k){ var v = this.got && this.got[String(k).toLowerCase()]; return v === undefined ? null : v };
XHR.prototype.getAllResponseHeaders = function(){ var h = this.got || {}; return Object.keys(h).sort().map(function(k){ return k + ": " + h[k] + "\r\n" }).join("") };
XHR.prototype.addEventListener = function(t, f){ (this.l[t] = this.l[t] || []).push(f) };
XHR.prototype.abort = function(){ this.dead = true };
XHR.prototype.emit = function(t){ var e = {type: t, target: this}; if (this["on" + t]) this["on" + t](e); var self = this; (this.l[t] || []).forEach(function(f){ f.call(self, e) }) };
XHR.prototype.send = function(body){ var x = this;
  if (body instanceof g.URLSearchParams) x.h["Content-Type"] = "application/x-www-form-urlencoded;charset=UTF-8";
  http(x.u, x.m, body, x.h, function(status, text, type, final, got){
  if (x.dead) return;
  x.got = got; x.status = status; x.type = type; x.responseText = text; x.readyState = 4;
  x.response = x.responseType === "json" ? JSON.parse(text) : text;
  x.emit("readystatechange"); x.emit(status ? "load" : "error"); x.emit("loadend") }, x.withCredentials ? "include" : "same-origin") };
g.XMLHttpRequest = XHR;
function Observer(){}
Observer.prototype.observe = function(){}; Observer.prototype.unobserve = function(){}; Observer.prototype.disconnect = function(){}; Observer.prototype.takeRecords = function(){ return [] };
g.MutationObserver = g.IntersectionObserver = g.ResizeObserver = g.PerformanceObserver = Observer;
if (!g.requestAnimationFrame) { g.requestAnimationFrame = function(f){ return setTimeout(function(){ f(Date.now()) }, 50) }; g.cancelAnimationFrame = function(i){ clearTimeout(i) } }
} }).run(window);
]==]

-- APIs web que os frameworks esperam encontrar
local WEBAPI = [==[
(class { static run(g){
var P = g.__protos, upgrade = g.__upgrade, tagged = g.__tagged, random = g.__random, doc = g.document;
function illegal(name){ var f = function(){ throw new TypeError("Illegal constructor") }; f.prototype = P[name]; P[name].constructor = f; g[name] = f; return f }
for (var name in P) if (name !== "HTMLElement" && !/Event$/.test(name)) illegal(name);
illegal("EventTarget");
g.NodeList = function(){}; g.HTMLCollection = function(){}; g.NodeList.prototype = g.HTMLCollection.prototype = Array.prototype;
var constants = {ELEMENT_NODE: 1, TEXT_NODE: 3, COMMENT_NODE: 8, DOCUMENT_NODE: 9, DOCUMENT_FRAGMENT_NODE: 11};
for (var c in constants) g.Node[c] = constants[c];

// eventos
function Event(t, i){ i = i || {}; for (var k in i) this[k] = i[k]; this.type = String(t); this.bubbles = !!i.bubbles; this.cancelable = !!i.cancelable; this.defaultPrevented = false;
  var self = this; this.preventDefault = function(){ self.defaultPrevented = true }; this.stopPropagation = function(){ self.__stop = true };
  this.stopImmediatePropagation = function(){ self.__stop = self.__now = true }; this.timeStamp = Date.now() }
Event.prototype = P.Event; P.Event.constructor = Event; g.Event = Event;
["CustomEvent","MouseEvent","KeyboardEvent","InputEvent","FocusEvent"].forEach(function(n){
  var f = function(t, i){ Event.call(this, t, i); if (n === "CustomEvent" && this.detail === undefined) this.detail = null };
  f.prototype = P[n]; P[n].constructor = f; g[n] = f });

// customElements e new HTMLElement
var registry = new Map(), names = new Map(), waiting = new Map(), upgrading = [];
// classe, e nao funcao: o motor so passa o new.target pelo super() assim
class HTMLElement { constructor(){
  var el = upgrading.pop();
  if (!el) { var tag = names.get(new.target); if (!tag) throw new TypeError("Illegal constructor"); el = doc.createElement(tag) }
  return upgrade(el, new.target.prototype);
} }
HTMLElement.prototype = P.HTMLElement; P.HTMLElement.constructor = HTMLElement; g.HTMLElement = HTMLElement;
function changed(el, name, old){
  var cls = registry.get(el.localName);
  if (el.attributeChangedCallback && cls && el instanceof cls && (cls.observedAttributes || []).indexOf(name) >= 0)
    el.attributeChangedCallback(name, old === undefined ? null : old, el.getAttribute(name), null) }
function born(el){
  var cls = registry.get(el.localName);
  if (!cls || el instanceof cls) return;
  upgrading.push(el);
  try { new cls(); (cls.observedAttributes || []).forEach(function(n){ if (el.hasAttribute(n)) changed(el, n) }) }
  finally { upgrading.length = 0 } }
function connect(el){
  try { born(el); var cls = registry.get(el.localName); if (cls && el.connectedCallback) el.connectedCallback() } catch (e) { console.error(e) } }
g.__custom = {born: born, connect: connect, changed: changed};
g.customElements = {
  define: function(tag, cls){
    registry.set(tag, cls); names.set(cls, tag);
    tagged(tag).forEach(connect);
    var w = waiting.get(tag); if (w) { w.ok(cls); waiting.delete(tag) }
  },
  get: function(tag){ return registry.get(tag) },
  whenDefined: function(tag){
    if (registry.has(tag)) return Promise.resolve(registry.get(tag));
    var w = waiting.get(tag);
    if (!w) { w = {}; w.p = new Promise(function(ok){ w.ok = ok }); waiting.set(tag, w) }
    return w.p }
};

// URL e URLSearchParams
function enc(s){ return encodeURIComponent(s).replace(/%20/g, "+") }
function dec(s){ try { return decodeURIComponent(s.replace(/\+/g, " ")) } catch (e) { return s } }
class URLSearchParams {
  constructor(init){
    var l = this.l = [];
    if (typeof init === "string") init.replace(/^\?/, "").split("&").forEach(function(p){
      if (!p) return; var i = p.indexOf("="); l.push(i < 0 ? [dec(p), ""] : [dec(p.slice(0, i)), dec(p.slice(i + 1))]) });
    else if (Array.isArray(init)) init.forEach(function(p){ l.push([String(p[0]), String(p[1])]) });
    else if (init instanceof URLSearchParams) init.l.forEach(function(p){ l.push([p[0], p[1]]) });
    else for (var k in init) l.push([k, String(init[k])]);
  }
  append(k, v){ this.l.push([String(k), String(v)]); this.up() }
  delete(k){ this.l = this.l.filter(function(p){ return p[0] !== k }); this.up() }
  get(k){ var p = this.l.find(function(p){ return p[0] === k }); return p ? p[1] : null }
  getAll(k){ return this.l.filter(function(p){ return p[0] === k }).map(function(p){ return p[1] }) }
  has(k){ return this.get(k) !== null }
  set(k, v){ var done = false; this.l = this.l.filter(function(p){ if (p[0] !== k) return true; if (done) return false; done = true; p[1] = String(v); return true });
    if (!done) this.l.push([String(k), String(v)]); this.up() }
  sort(){ this.l.sort(function(a, b){ return a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0 }); this.up() }
  forEach(f, t){ this.l.forEach(function(p){ f.call(t, p[1], p[0], this) }, this) }
  entries(){ return this.l.map(function(p){ return [p[0], p[1]] })[Symbol.iterator]() }
  keys(){ return this.l.map(function(p){ return p[0] })[Symbol.iterator]() }
  values(){ return this.l.map(function(p){ return p[1] })[Symbol.iterator]() }
  get size(){ return this.l.length }
  toString(){ return this.l.map(function(p){ return enc(p[0]) + "=" + enc(p[1]) }).join("&") }
  up(){ if (this.url) { var s = this.toString(); this.url.s = s ? "?" + s : "" } }
}
URLSearchParams.prototype[Symbol.iterator] = URLSearchParams.prototype.entries;
function dots(path){ var out = []; path.split("/").forEach(function(p, i, all){
  if (p === "..") { if (out.length > 1) out.pop() } else if (p !== ".") { out.push(p); return }
  if (i === all.length - 1) out.push("") }); return out.join("/") || "/" }
class URL {
  constructor(u, base){
    u = String(u).trim();
    if (!/^[a-zA-Z][\w+.-]*:/.test(u)) {
      if (base === undefined) throw new TypeError("Failed to construct 'URL': Invalid URL");
      var b = new URL(base);
      if (u.startsWith("//")) u = b.protocol + u;
      else if (u.startsWith("/")) u = b.protocol + "//" + b.host + u;
      else if (u.startsWith("?")) u = b.protocol + "//" + b.host + b.pathname + u;
      else if (u.startsWith("#") || u === "") u = b.protocol + "//" + b.host + b.pathname + b.search + u;
      else u = b.protocol + "//" + b.host + b.pathname.replace(/[^\/]*$/, "") + u;
    }
    var m = /^([\w+.-]+:)(\/\/(?:([^\/?#@]*)@)?([^\/?#]*))?([^?#]*)(\?[^#]*)?(#.*)?$/.exec(u);
    if (!m || (/^https?:/i.test(m[1]) && !m[4])) throw new TypeError("Failed to construct 'URL': Invalid URL");
    this.protocol = m[1].toLowerCase(); var auth = (m[3] || "").split(":"); this.username = auth[0] || ""; this.password = auth[1] || "";
    var h = (m[4] || "").toLowerCase().split(":"); this.hostname = h[0]; this.port = h[1] || ""; this.hasHost = !!m[2];
    this.pathname = m[2] ? dots(m[5] || "/") : m[5]; this.s = m[6] === "?" ? "" : m[6] || ""; this.hash = m[7] === "#" ? "" : m[7] || "";
  }
  get host(){ return this.hostname + (this.port ? ":" + this.port : "") }
  get origin(){ return /^https?:/.test(this.protocol) ? this.protocol + "//" + this.host : "null" }
  get search(){ return this.s }
  set search(v){ v = String(v).replace(/^\?/, ""); this.s = v ? "?" + v : ""; this.p = undefined }
  get searchParams(){ if (!this.p) { this.p = new URLSearchParams(this.s); this.p.url = this } return this.p }
  get href(){ return this.protocol + (this.hasHost ? "//" + this.host : "") + this.pathname + this.s + this.hash }
  set href(v){ var u = new URL(v); for (var k in u) this[k] = u[k] }
  toString(){ return this.href }
  toJSON(){ return this.href }
}
URL.createObjectURL = function(){ return "blob:" + crypto.randomUUID() };
URL.revokeObjectURL = function(){};
URL.canParse = function(u, b){ try { new URL(u, b); return true } catch (e) { return false } };
g.URL = URL; g.URLSearchParams = URLSearchParams;

class Headers {
  constructor(h){ var m = this.map = {};
    if (h instanceof Headers) h = h.map;
    if (Array.isArray(h)) h.forEach(function(p){ m[String(p[0]).toLowerCase()] = String(p[1]) });
    else for (var k in h) m[k.toLowerCase()] = String(h[k]) }
  get(k){ var v = this.map[String(k).toLowerCase()]; return v === undefined ? null : v }
  has(k){ return this.get(k) !== null }
  set(k, v){ this.map[String(k).toLowerCase()] = String(v) }
  append(k, v){ var o = this.get(k); this.set(k, o === null ? v : o + ", " + v) }
  delete(k){ delete this.map[String(k).toLowerCase()] }
  forEach(f, t){ for (var k in this.map) f.call(t, this.map[k], k, this) }
  entries(){ return Object.entries(this.map)[Symbol.iterator]() }
  keys(){ return Object.keys(this.map)[Symbol.iterator]() }
  values(){ return Object.values(this.map)[Symbol.iterator]() }
}
Headers.prototype[Symbol.iterator] = Headers.prototype.entries;
g.Headers = Headers;
g.Request = class Request { constructor(u, i){ i = i || {}; var from = typeof u === "object" && u.url ? u : {url: g.__resolve(String(u))};
  this.url = from.url; this.method = (i.method || from.method || "GET").toUpperCase(); this.headers = new Headers(i.headers || from.headers);
  this.body = i.body !== undefined ? i.body : from.body; this.signal = i.signal || from.signal; this.credentials = i.credentials || "same-origin" }
  clone(){ return new Request(this) } };
class AbortSignal {
  constructor(){ this.aborted = false; this.reason = undefined; this.l = [] }
  addEventListener(t, f){ if (t === "abort") this.l.push(f) }
  removeEventListener(t, f){ this.l = this.l.filter(function(x){ return x !== f }) }
  throwIfAborted(){ if (this.aborted) throw this.reason }
  static timeout(ms){ var c = new AbortController(); setTimeout(function(){ c.abort() }, ms); return c.signal }
}
class AbortController {
  constructor(){ this.signal = new AbortSignal() }
  abort(reason){ var s = this.signal; if (s.aborted) return; s.aborted = true;
    s.reason = reason !== undefined ? reason : Object.assign(new Error("This operation was aborted"), {name: "AbortError"});
    var e = new Event("abort"); e.target = s; if (s.onabort) s.onabort(e); s.l.forEach(function(f){ f.call(s, e) }) }
}
g.AbortController = AbortController; g.AbortSignal = AbortSignal;

g.structuredClone = function(value){
  var seen = new Map();
  function copy(v){
    if (typeof v === "function" || typeof v === "symbol") throw new Error("DataCloneError");
    if (v === null || typeof v !== "object") return v;
    if (seen.has(v)) return seen.get(v);
    var r = Array.isArray(v) ? [] : v instanceof Date ? new Date(v.getTime()) : v instanceof Map ? new Map() : v instanceof Set ? new Set() : {};
    seen.set(v, r);
    if (v instanceof Map) v.forEach(function(x, k){ r.set(copy(k), copy(x)) });
    else if (v instanceof Set) v.forEach(function(x){ r.add(copy(x)) });
    else Object.keys(v).forEach(function(k){ r[k] = copy(v[k]) });
    return r }
  return copy(value) };
var crypto = {
  getRandomValues: function(a){ var size = a.BYTES_PER_ELEMENT || 1; for (var i = 0; i < a.length; i++) { var n = 0; for (var j = 0; j < size; j++) n = n * 256 + random(); a[i] = n } return a },
  randomUUID: function(){ return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c){ var r = random() % 16; return (c === "x" ? r : r % 4 + 8).toString(16) }) }
};
g.crypto = crypto;
g.MessageChannel = function(){
  function port(){ return {onmessage: null, postMessage: function(data){ var to = this.other; setTimeout(function(){ if (to.onmessage) to.onmessage({data: data, target: to}) }, 0) },
    addEventListener: function(t, f){ if (t === "message") this.onmessage = f }, start: function(){}, close: function(){} } }
  this.port1 = port(); this.port2 = port(); this.port1.other = this.port2; this.port2.other = this.port1 };
g.requestIdleCallback = function(f){ var t = Date.now(); return setTimeout(function(){ f({didTimeout: false, timeRemaining: function(){ return Math.max(0, 50 - (Date.now() - t)) }}) }, 1) };
g.cancelIdleCallback = function(i){ clearTimeout(i) };
doc.implementation = {createHTMLDocument: function(){ return new g.DOMParser().parseFromString("") }};
g.DOMParser = function(){ this.parseFromString = function(s){
  var root = doc.createElement("html"), body = doc.createElement("body"); body.innerHTML = String(s); root.appendChild(body);
  return {documentElement: root, body: body, head: doc.createElement("head"), querySelector: function(q){ return root.querySelector(q) },
    querySelectorAll: function(q){ return root.querySelectorAll(q) }, getElementById: function(i){ return root.getElementById(i) },
    createElement: function(t){ return doc.createElement(t) }} } };
g.CSS = {supports: function(a, b){ return b !== undefined || /:/.test(a) }, escape: function(s){ return String(s).replace(/[^\w-]/g, "\\$&") }};

// Intl minimo: pt-BR e en-US
var MONTHS = {pt: ["janeiro","fevereiro","mar\xe7o","abril","maio","junho","julho","agosto","setembro","outubro","novembro","dezembro"],
  en: ["January","February","March","April","May","June","July","August","September","October","November","December"]};
var DAYS = {pt: ["domingo","segunda-feira","ter\xe7a-feira","quarta-feira","quinta-feira","sexta-feira","s\xe1bado"],
  en: ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]};
function lang(l){ return String(Array.isArray(l) ? l[0] : l || "pt").startsWith("en") ? "en" : "pt" }
function pad(n){ return (n < 10 ? "0" : "") + n }
function NumberFormat(locale, o){
  if (!(this instanceof NumberFormat)) return new NumberFormat(locale, o);
  o = o || {}; var en = lang(locale) === "en", money = o.style === "currency", percent = o.style === "percent";
  var min = o.minimumFractionDigits !== undefined ? o.minimumFractionDigits : money ? 2 : 0;
  var max = Math.max(min, o.maximumFractionDigits !== undefined ? o.maximumFractionDigits : money ? 2 : percent ? 0 : 3);
  this.format = function(n){
    n = Number(n); if (percent) n *= 100;
    var p = Math.abs(n).toFixed(max).split("."), f = p[1] || "";
    while (f.length > min && f.endsWith("0")) f = f.slice(0, -1);
    var i = o.useGrouping === false ? p[0] : p[0].replace(/\B(?=(\d{3})+$)/g, en ? "," : ".");
    var s = i + (f ? (en ? "." : ",") + f : "");
    if (money) { var sym = {BRL: "R$", USD: en ? "$" : "US$", EUR: "\x80", GBP: "\xa3"}[o.currency] || o.currency; s = sym + (en ? "" : "\xa0") + s }
    return (n < 0 && /[1-9]/.test(s) ? "-" : "") + s + (percent ? "%" : "") };
  this.resolvedOptions = function(){ return {locale: en ? "en-US" : "pt-BR"} };
}
function DateTimeFormat(locale, o){
  if (!(this instanceof DateTimeFormat)) return new DateTimeFormat(locale, o);
  o = o || {}; var l = lang(locale), en = l === "en";
  var st = o.dateStyle, time = o.hour || o.minute || o.timeStyle;
  var day = o.day, month = o.month || (st === "long" || st === "full" ? "long" : st === "medium" ? "short" : undefined), year = o.year, week = o.weekday || (st === "full" ? "long" : undefined);
  if (st) { day = "numeric"; year = "numeric"; month = month || "2-digit" }
  if (!day && !month && !year && !week && !time) { day = month = year = "numeric" }
  this.format = function(d){
    d = d === undefined ? new Date() : new Date(d);
    var utc = o.timeZone === "UTC", get = function(k){ return d[(utc ? "getUTC" : "get") + k]() };
    var out = [];
    if (day || month || year) {
      var m = get("Month"), dd = get("Date"), y = get("FullYear");
      if (month === "long" || month === "short") {
        var name = MONTHS[l][m]; if (month === "short") name = name.slice(0, 3) + (en ? "" : ".");
        out.push(en ? name + (day ? " " + dd : "") + (year ? (day ? ", " : " ") + y : "") : (day ? dd + " de " : "") + name + (year ? " de " + y : ""));
      } else {
        var dm = [day && pad(dd), month && pad(m + 1)]; if (en) dm.reverse();
        out.push(dm.concat(year ? [y] : []).filter(Boolean).join("/")) }
    }
    if (week) { var w = DAYS[l][get("Day")]; out.unshift(week === "long" ? w : w.slice(0, 3)) }
    var s = out.join(", ");
    if (time) { var h = get("Hours"), mi = pad(get("Minutes")), sec = o.second ? ":" + pad(get("Seconds")) : "";
      var t = en ? ((h + 11) % 12 + 1) + ":" + mi + sec + (h < 12 ? " AM" : " PM") : pad(h) + ":" + mi + sec;
      s = s ? s + (en ? ", " : " ") + t : t }
    return s };
  this.resolvedOptions = function(){ return {locale: en ? "en-US" : "pt-BR", timeZone: o.timeZone || "America/Sao_Paulo"} };
}
g.Intl = {NumberFormat: NumberFormat, DateTimeFormat: DateTimeFormat};
} }).run(window);
]==]
for i, src in ipairs{PRELUDE, WEBAPI} do
  local ok, err = R.run(src, "dom" .. i)
  if not ok then report(err) end
end
hooks = R.G(G, "__custom")
return D
end
