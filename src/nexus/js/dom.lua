-- dom.js: the DOM as scripts see it. Wraps the nodes of engine/dom.lua (one object per node, no copy).
-- return function(R, o) with o = {root, title, url, changed(), navigate(url), parse(html)->root, css,
--   http(url, method, body, headers, cb(status, text, type, url)), resolve(u), status(s), size() -> w,h,
--   load(node): a <script> or <link> the page inserted}
return function(R, o)
local NULL, unpack = R.NULL, table.unpack or unpack
local C = o.css
local X = o.dom -- engine/dom.lua: HTML/SVG reader and writer
local root = o.root
local D = {}
local wrap, dispatch

-- prototypes per node type, for instanceof, Element.prototype and customElements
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
local custom = setmetatable({}, {__mode = "k"}) -- node -> prototype of the registered class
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
local hooks -- {born, connect, changed}: set by customElements after its script runs
function D.custom(name, n, ...)
  if not (hooks and n.tag and n.tag:find("-", 1, true)) then return end
  local ok, e = pcall(R.call, R.G(hooks, name), nil, D.wrap(n), ...)
  if not ok then R.log("error", e) end
end

-- ===== tree =====
local nodes = setmetatable({}, {__mode = "k"}) -- JS object -> node
local objs = setmetatable({}, {__mode = "k"})  -- node -> JS object
local function node(x) return x and nodes[x] end
local function index(n)
  local p = n.parent
  if not p then return end
  for i, c in ipairs(p.children) do if c == n then return i, p end end
end
-- something changed inside an <svg>: its text is rebuilt before the next draw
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
  -- the same value draws the same page (typing may have moved these two away from their attribute)
  if old ~= v or k == "value" or k == "checked" then changed() end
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
-- nodes to insert: a fragment yields its children; text becomes a node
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
    D.deep(c, function(e)
      if not D.connected(e) then return end
      D.custom("connect", e)
      -- only what a script created loads; what comes from innerHTML stays inert
      if e.created and o.load then e.created = nil o.load(e) end
    end)
  end
  changed()
end
local function fromHtml(s, ctx)
  -- a stray quote after a value (class="x"") makes the HTML reader swallow the rest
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
local function inner(n) if n.code then return n.code end local out = {} for _, c in ipairs(n.children) do html(c, out) end return table.concat(out) end -- script and style: the text is kept in code

-- ===== selectors (the matcher from css.lua) =====
local compiled = {}
-- the matcher drops selectors the sheet would never use; here anything may exist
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
-- the matcher reads sib/idx of the node and of its ancestors
local function number(p)
  local s = elements(p)
  for i, c in ipairs(s) do c.sib, c.idx = s, i end
  return s
end
local function siblings(n)
  while n and n.attrs do
    local p = n.parent
    if p then number(p) end
    n = p
  end
end
local function test(n, list)
  for _, c in ipairs(list) do if C.match(n, c, 1) then return true end end
  return false
end
local function matches(n, sel)
  siblings(n)
  return test(n, selectors(sel))
end
-- numbers each parent once: numbering per candidate is quadratic on long lists
local function query(n, sel, all)
  local out, list = {}, selectors(sel)
  siblings(n)
  local function visit(p)
    for _, c in ipairs(number(p)) do
      if test(c, list) then out[#out + 1] = c if not all then return true end end
      if visit(c) then return true end
    end
  end
  visit(n)
  return out
end

-- ===== events =====
local listeners = setmetatable({}, {__mode = "k"}) -- target -> type -> list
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
-- t: node, or WIN; returns false if preventDefault was called
function dispatch(t, ev)
  local type_ = str(R.G(ev, "type"))
  -- outside a shadow tree, the target is its host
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

-- ===== forms: the same state forms.lua uses =====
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
  if (map[k] or "") == v then return end
  if map[k] == nil then keys[#keys + 1] = k end
  map[k] = v
  local out = {}
  for _, key in ipairs(keys) do if map[key] and map[key] ~= "" then out[#out + 1] = key .. ": " .. map[key] end end
  n.attrs.style = table.concat(out, "; ")
  changed()
end

-- effective display (page sheets + style attribute): libraries' show/hide depends on it
local BLOCK = {}
for w in ("html body div p section article header footer main nav aside ul ol form h1 h2 h3 h4 h5 h6 table pre blockquote figure fieldset"):gmatch("%w+") do BLOCK[w] = "block" end
BLOCK.li = "list-item"
local book
local BASE = {display = "block", fs = 16} -- parent of the top-level nodes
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

-- "host" object: get(k)/set(k, v) in Lua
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

-- ===== the object of each node =====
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

local M = {} -- methods (this -> node)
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
  n.created = n.tag == "script" or n.tag == "link" or nil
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
local function box(n)
  local x, y, w, h = 0, 0, 0, 0
  if o.rect then x, y, w, h = o.rect(n) y = y - (o.scrollPos and o.scrollPos() or 0) end
  return obj{x = x, y = y, left = x, top = y, width = w, height = h, right = x + w, bottom = y + h}, w > 0 or h > 0
end
method("getBoundingClientRect", 0, function(n) return (box(n)) end)
-- one box per element (inline fragments are not split); none when it is not drawn
method("getClientRects", 0, function(n)
  local r, drawn = box(n)
  local l = array(drawn and {r} or {})
  rawset(l, "item", fn("item", 1, function(_, i) return rawget(l, i) or NULL end))
  return l
end)
method("focus", 0, function(n, opts) if o.focus then o.focus(n, type(opts) == "table" and truthy(R.G(opts, "preventScroll"))) end end)
method("blur", 0, function() if o.focus then o.focus() end end)
method("scrollIntoView", 0, function(n) if o.scroll then o.scroll(n) end end)
-- scrolling an element that has its own scroll; top or left alone, or an options object
for k, add in pairs{scrollTo = false, scroll = false, scrollBy = true} do
  method(k, 2, function(n, x, y)
    if type(x) == "table" then y = R.G(x, "top") end
    y = tonumber(y)
    if y and o.scrollBox then o.scrollBox(n, y + (add and o.scrolled and select(2, o.scrolled(n)) or 0)) end
  end)
end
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
  -- only "prefetch": whoever waits for a preload's onload would stall
  relList = function() return obj{supports = fn("supports", 1, function(_, rel) return str(rel) == "prefetch" end)} end,
  value = value,
  checked = function(n) if n.on == nil then return n.attrs.checked ~= nil end return n.on end,
  selectedIndex = function(n) return (selected(n)) - 1 end,
  options = function(n) return list(options(n)) end,
  elements = function(n)
    local all = query(n, "input,select,textarea,button", true)
    local a = list(all)
    for _, c in ipairs(all) do
      for _, key in ipairs{"name", "id"} do
        local name = c.attrs[key]
        if name and name ~= "length" and rawget(a, name) == nil then rawset(a, name, wrap(c)) end
      end
    end
    rawset(a, "namedItem", fn("namedItem", 1, function(_, name) return rawget(a, str(name)) or NULL end))
    return a
  end,
  form = function(n) while n and n.tag ~= "form" do n = n.parent end return opt(n) end,
  type = function(n) return n.attrs.type or (n.tag == "input" and "text") or (n.tag == "button" and "submit") or "" end,
  -- <template>: its content is read only when a script asks for it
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
local function paged(n) return n.tag == "html" or n.tag == "body" end
-- content height and offset of an element that scrolls on its own
local function inner(n) if o.scrolled and not paged(n) then return o.scrolled(n) end end
EL_GET.scrollTop = function(n)
  if paged(n) then return o.scrollPos and o.scrollPos() or 0 end
  return select(2, inner(n)) or 0
end
local boxHeight = EL_GET.scrollHeight
EL_GET.scrollHeight = function(n) return inner(n) or boxHeight(n) end

-- document.write during load: the text goes right after the script, in order; after load it does nothing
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
  cookie = function() return o.jar and o.jar.script(D.url or o.url) or "" end,
  readyState = function() return D.ready or "loading" end,
  defaultView = function() return R.global end,
  location = function() return R.G(R.global, "location") end,
  activeElement = function() return opt(o.active and o.active()) end,
  -- Turbopack finds its own chunk through here
  currentScript = function() if D.current then return opt(D.current) end return R.NULL end,
  nodeType = function() return 9 end,
}
-- <base href> sets where relative addresses start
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
  elseif k == "scrollTop" and o.scrollBox and n.tag ~= "html" and n.tag ~= "body" then o.scrollBox(n, tonumber(v) or 0)
  else return end
  return true
end

local cache = setmetatable({}, {__mode = "k"}) -- style/classList/dataset per node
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
    -- form.email: fields by name
    if n.tag == "form" then
      local c = walk(n, function(c) return c ~= n and c.attrs and (c.attrs.name == k or c.attrs.id == k) and (c.tag == "input" or c.tag == "select" or c.tag == "textarea" or c.tag == "button") end)
      if c then return wrap(c) end
    end
  end, function(k, v)
    if type(k) ~= "string" then return end
    if doc then
      if k == "title" then D.title = str(v) changed() return true end
      if k == "cookie" then if o.jar then o.jar.write(D.url or o.url, str(v)) end return true end
      return
    end
    return setter(n, k, v)
  end)
  getmetatable(x).proto = protoFor(n, doc)
  -- reading "onclick" without a value returns null, but an assignment must win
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
-- the style sheets changed
function D.restyle() book = nil changed() end

-- ===== events coming from the screen =====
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
  -- as in the browser, "click" already sees the box checked; the form is what really checks it
  local old = n.on
  if old == nil then old = n.attrs.checked ~= nil end
  n.on = t == "radio" or not old
  local go_on = D.fire(n, "click", {})
  n.on = old
  return go_on
end
-- back, forward or #anchor on the same page; state: what history.pushState stored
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

-- ===== globals =====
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
-- every element of the subtree, counting shadow trees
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
global("onhashchange", NULL) global("onpopstate", NULL) -- libraries test whether these exist
local pt = settings and settings.get("nexus.lang") == "pt" -- the language of the browser
global("navigator", obj{userAgent = "Mozilla/5.0 (compatible; Nexus; CC: Tweaked)", platform = "Linux x86_64", vendor = "", maxTouchPoints = 1, hardwareConcurrency = 1, cookieEnabled = true, language = pt and "pt-BR" or "en-US", languages = array(pt and {"pt-BR", "pt", "en"} or {"en-US", "en"}), onLine = true})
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
  local t = u ~= nil and u ~= NULL and o.resolve(str(u)) -- about: and the like do not change the address
  if t then D.url = t if o.address then o.address(t) end end
  return D.url or o.url
end))
-- headers the script is not allowed to send
local FORBIDDEN = {}
for w in ("accept-charset accept-encoding access-control-request-headers access-control-request-method connection content-length cookie cookie2 " ..
  "date dnt expect host keep-alive origin referer set-cookie te trailer transfer-encoding upgrade via"):gmatch("%S+") do FORBIDDEN[w] = true end
-- cookies, redirects and CORS belong to whoever makes the request (o.http)
global("__http", fn("http", 6, function(_, u, method_, body, headers, cb, credentials)
  local url = o.resolve(str(u)) or str(u)
  local h, typed = {}, false
  if type(headers) == "table" then
    for _, k in ipairs(R.ownKeys(headers)) do
      local n = k:lower()
      if not (FORBIDDEN[n] or n:find("^sec%-") or n:find("^proxy%-")) then h[k], typed = str(R.G(headers, k)), typed or n == "content-type" end
    end
  end
  -- the engine's strings are not UTF-8; the server expects UTF-8
  body = (body ~= nil and body ~= NULL) and R.bytes.utf8(str(body)) or nil
  -- without this, the CC sends every body as a form
  if body and not typed then h["Content-Type"] = "text/plain;charset=UTF-8" end
  o.http(url, str(method_):upper(), body, h, function(status, text_, type_, final, got)
    local seen = {}
    for k, v in pairs(got or {}) do seen[k:lower()] = tostring(v) end
    local ok, e = pcall(R.call, cb, nil, status, text_ or "", type_ or "", final or "", obj(seen))
    if not ok then report(e) end
    R.jobs()
  end, credentials == "omit" and "omit" or credentials == "include" and "include" or "same-origin")
end))
local store = o.storage or {}
local STORAGE_MAX = 262144 -- per origin, in memory (on disk the cap is smaller: sitedata)
local function storage(kind)
  store[kind] = store[kind] or {}
  local t = store[kind]
  local function stored() if kind == "local" and o.stored then o.stored() end end
  local function set(k, v)
    k, v = str(k), str(v)
    local used = #k + #v
    for key, x in pairs(t) do if key ~= k then used = used + #key + #x end end
    if used > STORAGE_MAX then
      R.THROW(R.NEW(R.G(R.global, "DOMException"), "o armazenamento deste site esta cheio", "QuotaExceededError"))
    end
    t[k] = v
    stored()
  end
  local methods = {
    getItem = fn("getItem", 1, function(_, k) return t[str(k)] or NULL end),
    setItem = fn("setItem", 2, function(_, k, v) set(k, v) end),
    removeItem = fn("removeItem", 1, function(_, k) t[str(k)] = nil stored() end),
    clear = fn("clear", 0, function() for k in pairs(t) do t[k] = nil end stored() end),
  }
  return host(function(k) return methods[k] or t[k] end, function(k, v) set(k, v) return true end)
end
global("localStorage", storage("local"))
global("sessionStorage", storage("session"))

local PRELUDE = [==[
// inside a class the engine parses everything at once (no lazy bodies)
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
  else if (g.FormData && body instanceof g.FormData) { var m = body.__encode(); body = m[0]; x.h["Content-Type"] = m[1] }
  http(x.u, x.m, body, x.h, function(status, text, type, final, got){
  if (x.dead) return;
  x.got = got; x.status = status; x.responseURL = final; x.type = type; x.responseText = text; x.readyState = 4;
  x.response = x.responseType === "json" ? JSON.parse(text) : text;
  x.emit("readystatechange"); x.emit(status ? "load" : "error"); x.emit("loadend") }, x.withCredentials ? "include" : "same-origin") };
g.XMLHttpRequest = XHR;
function Observer(){}
Observer.prototype.observe = function(){}; Observer.prototype.unobserve = function(){}; Observer.prototype.disconnect = function(){}; Observer.prototype.takeRecords = function(){ return [] };
g.MutationObserver = g.IntersectionObserver = g.ResizeObserver = g.PerformanceObserver = Observer;
if (!g.requestAnimationFrame) { g.requestAnimationFrame = function(f){ return setTimeout(function(){ f(Date.now()) }, 50) }; g.cancelAnimationFrame = function(i){ clearTimeout(i) } }
} }).run(window);
]==]

-- web APIs that frameworks expect to find
local WEBAPI = [==[
(class { static run(g){
var P = g.__protos, upgrade = g.__upgrade, tagged = g.__tagged, random = g.__random, doc = g.document;
function illegal(name){ var f = function(){ throw new TypeError("Illegal constructor") }; f.prototype = P[name]; P[name].constructor = f; g[name] = f; return f }
for (var name in P) if (name !== "HTMLElement" && !/Event$/.test(name)) illegal(name);
illegal("EventTarget");
g.NodeList = function(){}; g.HTMLCollection = function(){}; g.NodeList.prototype = g.HTMLCollection.prototype = Array.prototype;
var constants = {ELEMENT_NODE: 1, TEXT_NODE: 3, COMMENT_NODE: 8, DOCUMENT_NODE: 9, DOCUMENT_FRAGMENT_NODE: 11};
for (var c in constants) g.Node[c] = constants[c];

// events
function Event(t, i){ i = i || {}; for (var k in i) this[k] = i[k]; this.type = String(t); this.bubbles = !!i.bubbles; this.cancelable = !!i.cancelable; this.defaultPrevented = false;
  var self = this; this.preventDefault = function(){ self.defaultPrevented = true }; this.stopPropagation = function(){ self.__stop = true };
  this.stopImmediatePropagation = function(){ self.__stop = self.__now = true }; this.timeStamp = Date.now() }
Event.prototype = P.Event; P.Event.constructor = Event; g.Event = Event;
["CustomEvent","MouseEvent","KeyboardEvent","InputEvent","FocusEvent"].forEach(function(n){
  var f = function(t, i){ Event.call(this, t, i); if (n === "CustomEvent" && this.detail === undefined) this.detail = null };
  f.prototype = P[n]; P[n].constructor = f; g[n] = f });

// customElements and new HTMLElement
var registry = new Map(), names = new Map(), waiting = new Map(), upgrading = [];
// a class, not a function: only then does the engine pass new.target through super()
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

// URL and URLSearchParams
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

} }).run(window);
]==]
for i, src in ipairs{PRELUDE, WEBAPI} do
  local ok, err = R.run(src, "dom" .. i)
  if not ok then report(err) end
end
hooks = R.G(G, "__custom")
return D
end
