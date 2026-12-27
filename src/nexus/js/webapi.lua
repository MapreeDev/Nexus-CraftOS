-- web APIs that real sites expect, on top of js/dom.lua. return function(R, D)
-- Heavy parts written in JS are compiled only when their name is first read.
return function(R, D)
local NULL, G, S, FN, call, newobj, hidden = R.NULL, R.G, R.S, R.FN, R.call, R.newobj, R.hidden
local global = R.global
local P = G(global, "__protos")
local node, wrap = D.node, D.wrap

local function method(o, name, n, f) hidden(o, name, FN(f, name, n)) end
local function fn(name, n, f) hidden(global, name, FN(f, name, n)) end
local function obj(t) local o = newobj(R.ObjectProto) for k, v in pairs(t or {}) do S(o, k, v) end return o end
local function arr(t) return R.newarr(t, #t) end
local function nop() end
local function str(v) return R.TOS(v) end
local function here() return str(call(G(global, "__url"), nil)) end

-- ===== on demand =====
-- the global becomes an accessor; the first access runs the source, which returns an object {name: value}
local function lazy(names, src)
  local old = {}
  for _, k in ipairs(names) do old[k] = G(global, k) end
  local done
  local function put(k, v) R.DEL(global, k) hidden(global, k, v) end
  local function load()
    if done then return end
    done = true
    for _, k in ipairs(names) do put(k, old[k]) end
    -- R.compile, not R.run: the access can come in the middle of a script, and R.run runs the microtasks
    R.compile("globalThis.__lazy = (function(g){\n" .. src .. "\n})(window)", "webapi")()
    local made = G(global, "__lazy")
    R.DEL(global, "__lazy")
    for _, k in ipairs(names) do local v = G(made, k) if v ~= nil then put(k, v) end end
  end
  for _, k in ipairs(names) do
    R.DEL(global, k)
    R.define(global, k, {get = FN(function() load() return G(global, k) end, k, 0),
      set = FN(function(_, v) put(k, v) end, k, 1), configurable = true, enumerable = false})
  end
end

-- ===== node properties (D.ext[name](node, doc); nil lets dom.lua answer) =====
local ext = {}
D.ext = ext
local function url(n)
  local v = n.attrs.href
  if not v then return {protocol = ":", pathname = ""} end
  v = str(call(G(global, "__resolve"), nil, v))
  local proto, rest = v:match("^([%a][%w+.-]*:)(.*)$")
  if not proto then return {protocol = ":", pathname = ""} end
  local auth, tail = rest:match("^//([^/?#]*)(.*)$")
  local host = auth and auth:gsub("^.*@", ""):lower() or ""
  tail = tail or rest
  local before, hash = tail:match("^([^#]*)(.*)$")
  local path, search = before:match("^([^?]*)(.*)$")
  local name, port = host:match("^(.-):(%d*)$")
  return {protocol = proto:lower(), host = host, hostname = name or host, port = port or "",
    pathname = auth and path == "" and "/" or path, search = search == "?" and "" or search,
    hash = hash == "#" and "" or hash, origin = (proto == "http:" or proto == "https:") and proto .. "//" .. host or "null"}
end
for _, k in ipairs{"protocol", "host", "hostname", "port", "pathname", "search", "hash", "origin"} do
  ext[k] = function(n) if n.tag == "a" or n.tag == "area" then return url(n)[k] end end
end
local function docProp(name, f) ext[name] = function(n, doc) if doc then return f(n) end end end
docProp("visibilityState", function() return "visible" end)
docProp("hidden", function() return false end)
docProp("referrer", function() return "" end)
docProp("domain", function() return here():match("^%a+://([^/?#:]*)") or "" end)
docProp("URL", here)
docProp("documentURI", here)
docProp("characterSet", function() return "UTF-8" end)
docProp("compatMode", function() return "CSS1Compat" end)
docProp("scrollingElement", function() return G(wrap(D.root), "documentElement") end)

ext.namespaceURI = function(n, doc)
  if n.text or doc or n.tag == "#fragment" then return NULL end
  local p = n
  while p do if p.tag == "svg" or p.svg then return "http://www.w3.org/2000/svg" end p = p.parent end
  return "http://www.w3.org/1999/xhtml"
end
local function attrNode(n, k)
  local v = n.attrs[k]
  if v == nil then return NULL end
  return obj{name = k, localName = k, nodeName = k, value = v, nodeValue = v, specified = true, nodeType = 2, ownerElement = wrap(n)}
end
-- the list is live: whoever kept it sees every change (React empties <html> and <body> this way)
local lists = setmetatable({}, {__mode = "k"})
local function refill(n)
  local a, keys = lists[n], {}
  for k in pairs(n.attrs) do keys[#keys + 1] = k end
  table.sort(keys)
  S(a, "length", 0)
  for i, k in ipairs(keys) do S(a, i - 1, attrNode(n, k)) end
end
D.onattr = function(n) if lists[n] then refill(n) end end
ext.attributes = function(n)
  if n.text or not n.attrs then return NULL end
  local a = lists[n]
  if not a then
    a = arr{}
    lists[n] = a
    method(a, "getNamedItem", 1, function(_, k) return attrNode(n, str(k):lower()) end)
    method(a, "item", 1, function(_, i) local v = G(a, i) if v == nil then return NULL end return v end)
    refill(n)
  end
  return a
end
method(P.Element, "getAttributeNode", 1, function(this, k) return attrNode(node(this), str(k):lower()) end)
method(P.Element, "removeAttributeNode", 1, function(this, a) call(G(this, "removeAttribute"), this, G(a, "name")) return a end)
method(P.Element, "setAttributeNode", 1, function(this, a)
  local old = attrNode(node(this), str(G(a, "name")):lower())
  call(G(this, "setAttribute"), this, G(a, "name"), G(a, "value"))
  return old
end)
method(P.Document, "createAttribute", 1, function(_, k) k = str(k):lower() return obj{name = k, localName = k, nodeName = k, value = "", nodeType = 2} end)
-- ===== measuring an SVG stroke =====
local function trace(n, at)
  local len, last = 0, nil
  for _, p in ipairs(D.flatten(n.attrs.d or "", 1)) do
    local k = #p
    if p.closed then p[k + 1], p[k + 2] = p[1], p[2] end
    last = last or {p[1], p[2]}
    for i = 3, #p, 2 do
      local dx, dy = p[i] - p[i - 2], p[i + 1] - p[i - 1]
      local l = math.sqrt(dx * dx + dy * dy)
      if at and len + l >= at then local t = l > 0 and (at - len) / l or 0 return len, {p[i - 2] + dx * t, p[i - 1] + dy * t} end
      len, last = len + l, {p[i], p[i + 1]}
    end
  end
  return len, last or {0, 0}
end
method(P.Element, "getTotalLength", 0, function(this) return (trace(node(this))) end)
method(P.Element, "getPointAtLength", 1, function(this, at)
  local _, q = trace(node(this), math.max(0, R.TN(at)))
  return obj{x = q[1], y = q[2]}
end)
method(P.Element, "getAttributeNames", 0, function(this)
  local keys = {}
  for k in pairs(node(this).attrs) do keys[#keys + 1] = k end
  table.sort(keys)
  return arr(keys)
end)
method(P.Node, "getRootNode", 0, function(this)
  local n = node(this)
  while n.parent do n = n.parent end
  return wrap(n)
end)

-- ===== window and document =====
method(P.Document, "hasFocus", 0, function() return true end)
-- empty: there is no selection, print or load to interrupt, and no better fallback (scrolling: js/dom.lua)
for _, k in ipairs{"print", "stop", "focus", "blur"} do fn(k, 0, nop) end
local selection
local function getSelection()
  if not selection then
    selection = obj{rangeCount = 0, isCollapsed = true, type = "None", anchorNode = NULL, focusNode = NULL, anchorOffset = 0, focusOffset = 0}
    for _, k in ipairs{"removeAllRanges", "addRange", "collapse", "empty"} do method(selection, k, 0, nop) end
    method(selection, "toString", 0, function() return "" end)
  end
  return selection
end
fn("getSelection", 0, getSelection)
method(P.Document, "getSelection", 0, getSelection)
-- opens in the same page; returns null, like a blocked popup
fn("open", 3, function(_, u)
  if u ~= nil and u ~= NULL and str(u) ~= "" and str(u) ~= "about:blank" then call(G(global, "__go"), nil, str(u)) end
  return NULL
end)

-- ===== MutationObserver: compares the observed tree with a snapshot, only while an observer exists =====
local live, pending = {}, false
local function copy(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
local function record(out, type_, n, t)
  local r = {type = type_, target = wrap(n), addedNodes = arr{}, removedNodes = arr{}, previousSibling = NULL,
    nextSibling = NULL, attributeName = NULL, attributeNamespace = NULL, oldValue = NULL}
  for k, v in pairs(t) do r[k] = v end
  out[#out + 1] = obj(r)
end
local function sameList(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do if a[i] ~= b[i] then return false end end
  return true
end
-- one walk per delivery: compares each node with its snapshot, reports what changed (out, nil on the
-- first one) and fills the next snapshot; an unchanged node keeps its entry, so nothing is allocated for it
local function visit(n, op, old, snap, out)
  local was = old[n]
  local attrs = op.attributes and n.attrs
  local kids = op.childList and n.children
  local text = n.text
  local keptAttrs, keptKids = was and was.attrs, was and was.kids
  if was and keptAttrs then
    local function changedAttr(k)
      attrs = n.attrs
      keptAttrs = nil
      if op.filter and not op.filter[k] then return end
      record(out, "attributes", n, {attributeName = k, oldValue = op.attributeOldValue and was.attrs[k] or NULL})
    end
    for k, v in pairs(n.attrs) do if was.attrs[k] ~= v then changedAttr(k) end end
    for k in pairs(was.attrs) do if n.attrs[k] == nil then changedAttr(k) end end
  end
  if was and op.characterData and text and text ~= was.text then
    record(out, "characterData", n, {oldValue = op.characterDataOldValue and was.text or NULL})
  end
  if was and keptKids and not sameList(keptKids, n.children) then
    local before, now, added, removed = {}, {}, {}, {}
    for _, c in ipairs(was.kids) do before[c] = true end
    for _, c in ipairs(n.children) do now[c] = true if not before[c] then added[#added + 1] = wrap(c) end end
    for _, c in ipairs(was.kids) do if not now[c] then removed[#removed + 1] = wrap(c) end end
    if #added + #removed > 0 then record(out, "childList", n, {addedNodes = arr(added), removedNodes = arr(removed)}) end
    keptKids = nil
  end
  if was and was.text == text and keptAttrs == was.attrs and keptKids == was.kids
    and (keptAttrs ~= nil) == (attrs ~= nil and attrs ~= false) and (keptKids ~= nil) == (kids ~= nil and kids ~= false) then
    snap[n] = was
  else
    snap[n] = {kids = kids and (keptKids or copy(kids)), attrs = attrs and (keptAttrs or copy(attrs)), text = text}
  end
  if op.subtree then for _, c in ipairs(n.children or {}) do visit(c, op, old, snap, out) end end
end
local function collect(mo)
  for _, t in ipairs(mo.targets) do
    local snap = {}
    visit(t.n, t.op, t.snap, snap, mo.records)
    t.snap = snap
  end
end
local function take(mo) local r = mo.records mo.records = {} return arr(r) end
local deliver = FN(function()
  pending = false
  for _, mo in ipairs(copy(live)) do
    collect(mo)
    if #mo.records > 0 then
      local ok, e = pcall(call, mo.cb, mo.self, take(mo), mo.self)
      if not ok then
        if not R.catchable(e) then error(e, 0) end
        R.log("error", str(R.CATCH(e)))
      end
    end
  end
end, "mutations", 0)
local function schedule() if not pending then pending = true R.then_(R.resolve(nil), deliver) end end
local function disconnect(mo)
  for i = #live, 1, -1 do if live[i] == mo then table.remove(live, i) end end
  mo.targets, mo.records = {}, {}
  if #live == 0 then D.onchange = nil end
end
local MOProto = newobj(R.ObjectProto)
local MO = FN(function() R.typeError("Constructor MutationObserver requires 'new'") end, "MutationObserver", 1)
rawset(MO, R.CT, function(nt, cb)
  if not R.isfn(cb) then R.typeError("MutationObserver callback is not a function") end
  local self = newobj(nt.prototype)
  local mo = {cb = cb, self = self, targets = {}, records = {}}
  method(self, "observe", 1, function(_, target, o)
    local n = node(target)
    if not n then R.typeError("observe: parameter 1 is not a Node") end
    local function has(k) return o ~= nil and R.T(G(o, k)) and true or false end
    local op = {subtree = has("subtree"), childList = has("childList"), attributeOldValue = has("attributeOldValue"),
      characterDataOldValue = has("characterDataOldValue")}
    local filter = o and G(o, "attributeFilter")
    if filter then
      op.filter = {}
      for i = 0, G(filter, "length") - 1 do op.filter[str(G(filter, i))] = true end
    end
    op.attributes = has("attributes") or filter ~= nil or op.attributeOldValue
    op.characterData = has("characterData") or op.characterDataOldValue
    if not (op.childList or op.attributes or op.characterData) then R.typeError("observe: nothing to observe") end
    local t = {n = n, op = op, snap = {}}
    visit(n, op, {}, t.snap)
    for i = #mo.targets, 1, -1 do if mo.targets[i].n == n then table.remove(mo.targets, i) end end
    if #mo.targets == 0 then live[#live + 1] = mo end
    mo.targets[#mo.targets + 1] = t
    D.onchange = schedule
  end)
  method(self, "disconnect", 0, function() disconnect(mo) end)
  method(self, "takeRecords", 0, function() collect(mo) return take(mo) end)
  return self
end)
hidden(MO, "prototype", MOProto)
hidden(MOProto, "constructor", MO)
R.DEL(global, "MutationObserver")
hidden(global, "MutationObserver", MO)

-- ===== performance =====
lazy({"performance"}, [==[
var p = g.performance, list = [], origin = Date.now() - p.now();
p.timeOrigin = origin;
p.timing = {};
["navigationStart","fetchStart","domainLookupStart","domainLookupEnd","connectStart","connectEnd","requestStart","responseStart","responseEnd","domLoading","domInteractive","domContentLoadedEventStart","domContentLoadedEventEnd","domComplete","loadEventStart","loadEventEnd"].forEach(function(k){ p.timing[k] = Math.floor(origin) });
p.navigation = {type: 0, redirectCount: 0};
function by(f){ return list.filter(f).sort(function(a, b){ return a.startTime - b.startTime }) }
function add(name, type, start, duration, detail){ var e = {name: name, entryType: type, startTime: start, duration: duration, detail: detail === undefined ? null : detail}; list.push(e); if (list.length > 500) list.shift(); return e }
function at(x){
  if (typeof x === "number") return x;
  for (var i = list.length - 1; i >= 0; i--) if (list[i].name === x && list[i].entryType === "mark") return list[i].startTime;
  if (x in p.timing) return p.timing[x] - p.timing.navigationStart;
  throw new g.DOMException("The mark '" + x + "' does not exist.", "SyntaxError") }
p.mark = function(name, o){ return add(String(name), "mark", o && o.startTime !== undefined ? o.startTime : p.now(), 0, o && o.detail) };
p.measure = function(name, a, b){
  var o = a !== null && typeof a === "object" ? a : {start: a, end: b};
  var start = o.start === undefined ? 0 : at(o.start), end = o.end === undefined ? p.now() : at(o.end);
  if (o.duration !== undefined) { if (o.start === undefined) start = end - o.duration; else end = start + o.duration }
  return add(String(name), "measure", start, end - start, o.detail) };
p.getEntries = function(){ return by(function(){ return true }) };
p.getEntriesByName = function(n, t){ return by(function(e){ return e.name === n && (t === undefined || e.entryType === t) }) };
p.getEntriesByType = function(t){ return by(function(e){ return e.entryType === t }) };
p.clearMarks = function(n){ list = list.filter(function(e){ return e.entryType !== "mark" || n !== undefined && e.name !== n }) };
p.clearMeasures = function(n){ list = list.filter(function(e){ return e.entryType !== "measure" || n !== undefined && e.name !== n }) };
p.clearResourceTimings = p.setResourceTimingBufferSize = function(){};
return {performance: p}
]==])

-- ===== errors and image =====
-- AudioContext only with what plays notes; the host makes the sound (__tone and __audible, from sound.lua)
lazy({"AudioContext", "webkitAudioContext"}, [==[
var born = Date.now();
class AudioContext {
  constructor(){ this.destination = {}; this._closed = false }
  get currentTime(){ return (Date.now() - born) / 1000 }
  get state(){ return this._closed ? 'closed' : g.__audible() ? 'running' : 'suspended' }
  resume(){ return Promise.resolve() }
  close(){ this._closed = true; return Promise.resolve() }
  createOscillator(){
    var ctx = this, to = null, timer;
    var frequency = {value: 440, setValueAtTime: function(v){ this.value = v; return this }};
    return {type: 'sine', frequency: frequency,
      connect: function(d){ to = d; return d }, disconnect: function(){ to = null },
      start: function(when){
        var osc = this, wait = (when || 0) - ctx.currentTime;
        function play(){ if (to === ctx.destination && !ctx._closed) g.__tone(+frequency.value, String(osc.type)) }
        if (wait > 0) timer = setTimeout(play, wait * 1000); else play() },
      stop: function(when){ if (!(when > ctx.currentTime)) clearTimeout(timer) }};
  }
}
return {AudioContext: AudioContext, webkitAudioContext: AudioContext}
]==])
lazy({"nexus"}, [==[
var ask = g.__ticket;
return !ask ? {} : {nexus: {ticket: function(challenge){
  return new Promise(function(ok, fail){
    ask(challenge, function(why, ticket){ if (why === null) ok(ticket); else fail(new Error(why)) }) }) }}}
]==])
lazy({"DOMException", "reportError", "Image"}, [==[
var codes = {IndexSizeError: 1, HierarchyRequestError: 3, WrongDocumentError: 4, InvalidCharacterError: 5, NoModificationAllowedError: 7, NotFoundError: 8, NotSupportedError: 9, InvalidStateError: 11, SyntaxError: 12, InvalidModificationError: 13, NamespaceError: 14, InvalidAccessError: 15, TypeMismatchError: 17, SecurityError: 18, NetworkError: 19, AbortError: 20, URLMismatchError: 21, QuotaExceededError: 22, TimeoutError: 23, InvalidNodeTypeError: 24, DataCloneError: 25};
class DOMException extends Error {
  constructor(message, name){ super(message === undefined ? "" : String(message)); Object.defineProperty(this, "name", {value: name === undefined ? "Error" : String(name), writable: true, configurable: true}) }
  get code(){ return codes[this.name] || 0 }
}
for (var n in codes) DOMException[n.replace(/Error$/, "").replace(/([a-z])([A-Z])/g, "$1_$2").toUpperCase() + "_ERR"] = codes[n];
function Image(w, h){ var i = g.document.createElement("img"); if (w !== undefined) i.setAttribute("width", w); if (h !== undefined) i.setAttribute("height", h); return i }
Image.prototype = g.__protos.HTMLImageElement;
return {DOMException: DOMException, Image: Image, reportError: function(e){ console.error(e) }}
]==])

-- ===== streams =====
lazy({"ReadableStream", "WritableStream", "TransformStream", "TextDecoderStream", "TextEncoderStream"}, [==[
function done(){ return {value: undefined, done: true} }
class Reader {
  constructor(s){ if (s.locked) throw new TypeError("ReadableStream is locked"); this.s = s; s.r = this;
    var self = this; this.closed = new Promise(function(a, b){ self.ok = a; self.no = b }); this.closed.catch(function(){});
    if (s.state === "closed" && !s.q.length) this.ok(); else if (s.state === "errored") this.no(s.err) }
  read(){ var s = this.s; return s ? s.read() : Promise.reject(new TypeError("reader released")) }
  cancel(x){ return this.s ? this.s.stop(x) : Promise.reject(new TypeError("reader released")) }
  releaseLock(){ if (this.s) { this.s.r = null; this.s = null } }
}
class ReadableStream {
  constructor(source){
    var s = this; source = source || {};
    this.q = []; this.w = []; this.state = "readable"; this.r = null; this.src = source; this.started = false; this.busy = false; this.again = false;
    this.c = {
      enqueue: function(v){ if (s.state !== "readable" || s.ending) throw new TypeError("stream is not readable"); if (s.w.length) s.w.shift().ok({value: v, done: false}); else s.q.push(v); s.again = true; s.fill() },
      close: function(){ if (s.state !== "readable" || s.ending) throw new TypeError("stream is not readable"); s.ending = true; if (!s.q.length) s.finish() },
      error: function(e){ s.fail(e) },
      get desiredSize(){ return s.state === "errored" ? null : s.state === "closed" ? 0 : 1 - s.q.length } };
    var first = source.start ? source.start(this.c) : undefined;
    Promise.resolve(first).then(function(){ s.started = true; s.fill() }, function(e){ s.fail(e) })
  }
  get locked(){ return !!this.r }
  fill(){
    var s = this;
    if (!s.src.pull || !s.started || s.busy || s.ending || s.state !== "readable" || !s.w.length) return;
    s.busy = true; s.again = false;
    var p; try { p = Promise.resolve(s.src.pull(s.c)) } catch (e) { p = Promise.reject(e) }
    p.then(function(){ s.busy = false; if (s.again) s.fill() }, function(e){ s.fail(e) })
  }
  read(){
    var s = this;
    if (s.q.length) { var v = s.q.shift(); if (s.ending && !s.q.length) s.finish(); return Promise.resolve({value: v, done: false}) }
    if (s.state === "closed") return Promise.resolve(done());
    if (s.state === "errored") return Promise.reject(s.err);
    return new Promise(function(ok, no){ s.w.push({ok: ok, no: no}); s.fill() })
  }
  finish(){ if (this.state !== "readable") return; this.state = "closed"; this.w.splice(0).forEach(function(p){ p.ok(done()) }); if (this.r) this.r.ok() }
  fail(e){ if (this.state !== "readable") return; this.state = "errored"; this.err = e; this.q = []; this.w.splice(0).forEach(function(p){ p.no(e) }); if (this.r) this.r.no(e) }
  stop(x){ if (this.state === "errored") return Promise.reject(this.err); this.q = []; this.finish(); return Promise.resolve(this.src.cancel && this.src.cancel(x)).then(function(){}) }
  cancel(x){ return this.locked ? Promise.reject(new TypeError("ReadableStream is locked")) : this.stop(x) }
  getReader(){ return new Reader(this) }
  tee(){
    var reader = this.getReader(), reading = false, cs = [], dead = [];
    function pull(){ if (reading) return; reading = true; return reader.read().then(function(r){
      reading = false;
      cs.forEach(function(c, i){ if (dead[i]) return; if (r.done) c.close(); else c.enqueue(r.value) }) }, function(e){ cs.forEach(function(c){ c.error(e) }) }) }
    return [0, 1].map(function(i){ return new ReadableStream({start: function(c){ cs[i] = c }, pull: pull,
      cancel: function(x){ dead[i] = true; if (dead[0] && dead[1]) return reader.cancel(x) }}) })
  }
  pipeTo(dest, o){
    var reader = this.getReader(), writer = dest.getWriter();
    function step(){ return reader.read().then(function(r){
      if (r.done) return o && o.preventClose ? undefined : writer.close();
      return writer.write(r.value).then(step) }) }
    return step().then(function(){ reader.releaseLock(); writer.releaseLock() }, function(e){ reader.cancel(e).catch(function(){}); writer.abort(e); throw e })
  }
  pipeThrough(t, o){ this.pipeTo(t.writable, o).catch(function(){}); return t.readable }
  values(){
    var reader = this.getReader();
    var it = { next: function(){ return reader.read().then(function(r){ if (r.done) reader.releaseLock(); return r }) },
      return: function(v){ var p = reader.cancel(v); reader.releaseLock(); return p.then(done) } };
    it[Symbol.asyncIterator] = function(){ return it };
    return it
  }
}
ReadableStream.prototype[Symbol.asyncIterator] = ReadableStream.prototype.values;
class WritableStream {
  constructor(sink){
    this.sink = sink || {}; this.w = null; var s = this;
    this.c = {error: function(e){ s.err = e }, signal: {aborted: false}};
    this.tail = Promise.resolve(this.sink.start && this.sink.start(this.c))
  }
  get locked(){ return !!this.w }
  run(f){ var s = this; var p = this.tail.then(function(){ if (s.err) throw s.err; return f() }); this.tail = p.catch(function(e){ s.err = s.err || e }); return p }
  close(){ var s = this; return this.run(function(){ return s.sink.close && s.sink.close() }) }
  abort(e){ this.err = this.err || e || new TypeError("aborted"); return Promise.resolve(this.sink.abort && this.sink.abort(e)) }
  getWriter(){
    if (this.locked) throw new TypeError("WritableStream is locked");
    var s = this;
    var w = { write: function(v){ return s.run(function(){ return s.sink.write && s.sink.write(v, s.c) }) },
      close: function(){ return s.close() }, abort: function(e){ return s.abort(e) }, releaseLock: function(){ s.w = null },
      desiredSize: 1, ready: Promise.resolve(), closed: Promise.resolve() };
    this.w = w; return w
  }
}
class TransformStream {
  constructor(t){
    t = t || {}; var out;
    this.readable = new ReadableStream({start: function(c){ out = c }});
    var ctl = {enqueue: function(v){ out.enqueue(v) }, error: function(e){ out.error(e) }, terminate: function(){ out.close() }};
    this.writable = new WritableStream({
      start: function(){ return t.start && t.start(ctl) },
      write: function(v){ if (!t.transform) return out.enqueue(v); return Promise.resolve(t.transform(v, ctl)).catch(function(e){ out.error(e); throw e }) },
      close: function(){ return Promise.resolve(t.flush && t.flush(ctl)).then(function(){ out.close() }) },
      abort: function(e){ out.error(e) } })
  }
}
class TextDecoderStream extends TransformStream {
  constructor(){ var d = new TextDecoder(); super({transform: function(v, c){ var s = d.decode(v); if (s) c.enqueue(s) }}); this.encoding = "utf-8" }
}
class TextEncoderStream extends TransformStream {
  constructor(){ var e = new TextEncoder(); super({transform: function(v, c){ c.enqueue(e.encode(v)) }}); this.encoding = "utf-8" }
}
return {ReadableStream: ReadableStream, WritableStream: WritableStream, TransformStream: TransformStream, TextDecoderStream: TextDecoderStream, TextEncoderStream: TextEncoderStream}
]==])

do
  local b = obj()
  for k, f in pairs(R.bytes) do hidden(b, k, FN(function(_, v) return f(v) end, k, 1)) end
  hidden(global, "__bytes", b)
end
-- ===== data: Blob, File, FileReader, FormData, Response, fetch =====
lazy({"Blob", "File", "FileReader", "FormData", "Response", "fetch"}, [==[
// Blob and Response keep bytes (UTF-8) in a string
var http = g.__http, resolve = g.__resolve, raw = g.__bytes.raw, utf8 = g.__bytes.utf8, text = g.__bytes.text, pour = g.__bytes.pour;
function bytes(p){
  if (p instanceof Blob) return p.b;
  if (p instanceof ArrayBuffer || ArrayBuffer.isView(p)) return raw(p);
  return utf8(String(p)) }
function buffer(b){ return pour(b).buffer }
class Blob {
  constructor(parts, o){ this.b = Array.from(parts || []).map(bytes).join(""); this.type = String(o && o.type || "").toLowerCase() }
  get size(){ return this.b.length }
  slice(a, z, type){ var r = new Blob([], {type: type}); r.b = this.b.slice(a, z); return r }
  text(){ return Promise.resolve(text(this.b)) }
  arrayBuffer(){ return Promise.resolve(buffer(this.b)) }
}
class File extends Blob { constructor(parts, name, o){ super(parts, o); this.name = String(name); this.lastModified = o && o.lastModified || Date.now() } }
function FileReader(){ this.readyState = 0; this.result = null; this.error = null; this.l = {} }
FileReader.prototype.addEventListener = function(t, f){ (this.l[t] = this.l[t] || []).push(f) };
FileReader.prototype.removeEventListener = function(t, f){ this.l[t] = (this.l[t] || []).filter(function(x){ return x !== f }) };
FileReader.prototype.abort = function(){ this.dead = true; this.readyState = 2 };
function read(r, make){ r.readyState = 1; r.dead = false; setTimeout(function(){
  if (r.dead) return;
  r.result = make(); r.readyState = 2;
  ["load","loadend"].forEach(function(t){ var e = {type: t, target: r}; if (r["on" + t]) r["on" + t](e); (r.l[t] || []).forEach(function(f){ f.call(r, e) }) }) }, 0) }
FileReader.prototype.readAsText = function(b){ read(this, function(){ return text(b.b) }) };
FileReader.prototype.readAsArrayBuffer = function(b){ read(this, function(){ return buffer(b.b) }) };
FileReader.prototype.readAsBinaryString = function(b){ read(this, function(){ return b.b }) };
FileReader.prototype.readAsDataURL = function(b){ read(this, function(){ return "data:" + (b.type || "application/octet-stream") + ";base64," + btoa(b.b) }) };
function value(v, name){ return v instanceof Blob && !(v instanceof File) ? new File([v], name === undefined ? "blob" : name, {type: v.type}) : v instanceof Blob ? v : String(v) }
class FormData {
  constructor(form){
    var l = this.l = [];
    if (form === undefined) return;
    Array.from(form.elements).forEach(function(e){
      var name = e.name, type = e.type;
      if (!name || e.disabled || e.tagName === "BUTTON" || /^(submit|button|reset|image|file)$/.test(type)) return;
      if ((type === "checkbox" || type === "radio") && !e.checked) return;
      l.push([name, String(e.value)]) })
  }
  append(k, v, n){ this.l.push([String(k), value(v, n)]) }
  // how the body goes over the network (fetch and XHR): multipart
  __encode(){
    var b = "----nexus" + Math.random().toString(36).slice(2);
    var q = function(s){ return s.replace(/"/g, "%22").replace(/\r/g, "%0D").replace(/\n/g, "%0A") };
    return [this.l.map(function(p){ var file = p[1] instanceof Blob;
      return "--" + b + "\r\nContent-Disposition: form-data; name=\"" + q(p[0]) + "\"" +
        (file ? "; filename=\"" + q(p[1].name) + "\"\r\nContent-Type: " + (p[1].type || "application/octet-stream") : "") +
        "\r\n\r\n" + (file ? text(p[1].b) : p[1]) + "\r\n" }).join("") + "--" + b + "--\r\n", "multipart/form-data; boundary=" + b] }
  delete(k){ this.l = this.l.filter(function(p){ return p[0] !== k }) }
  get(k){ var p = this.l.find(function(p){ return p[0] === k }); return p ? p[1] : null }
  getAll(k){ return this.l.filter(function(p){ return p[0] === k }).map(function(p){ return p[1] }) }
  has(k){ return this.get(k) !== null }
  set(k, v, n){ var i = this.l.findIndex(function(p){ return p[0] === k }); if (i < 0) return this.append(k, v, n);
    this.l = this.l.filter(function(p, j){ return j <= i || p[0] !== k }); this.l[i] = [String(k), value(v, n)] }
  forEach(f, t){ this.l.forEach(function(p){ f.call(t, p[1], p[0], this) }, this) }
  entries(){ return this.l.map(function(p){ return [p[0], p[1]] })[Symbol.iterator]() }
  keys(){ return this.l.map(function(p){ return p[0] })[Symbol.iterator]() }
  values(){ return this.l.map(function(p){ return p[1] })[Symbol.iterator]() }
}
FormData.prototype[Symbol.iterator] = FormData.prototype.entries;
function drain(stream){
  var reader = stream.getReader(), parts = [];
  function step(){ return reader.read().then(function(r){ if (r.done) return parts.join(""); parts.push(bytes(r.value)); return step() }) }
  return step() }
function chunks(b){
  var at = 0;
  return new g.ReadableStream({pull: function(c){
    if (at < b.length) { c.enqueue(pour(b.slice(at, at + 16384))); at += 16384 }
    if (at >= b.length) c.close() }}) }
function hide(o, k, v){ Object.defineProperty(o, k, {value: v, writable: true}) }
class Response {
  constructor(body, o){
    o = o || {};
    this.status = o.status === undefined ? 200 : o.status; this.statusText = o.statusText || ""; this.ok = this.status >= 200 && this.status < 300;
    this.headers = new g.Headers(o.headers); this.url = ""; this.redirected = false; this.type = "default";
    var stream = body !== null && typeof body === "object" && typeof body.getReader === "function";
    var type = body instanceof Blob ? body.type : typeof body === "string" ? "text/plain;charset=UTF-8" : "";
    if (type && !this.headers.has("content-type")) this.headers.set("content-type", type);
    var none = body === undefined || body === null;
    hide(this, "b", none || stream ? "" : bytes(body)); hide(this, "st", stream ? body : none ? null : undefined); hide(this, "used", false)
  }
  get body(){ if (this.st === undefined) this.st = chunks(this.b); return this.st }
  get bodyUsed(){ return this.used || !!this.st && this.st.locked }
  text(){ return this.all().then(text) }
  all(){
    if (this.bodyUsed) return Promise.reject(new TypeError("body stream already read"));
    this.used = this.st !== null;
    return this.st ? drain(this.st) : Promise.resolve(this.b) }
  json(){ return this.text().then(JSON.parse) }
  arrayBuffer(){ return this.all().then(buffer) }
  blob(){ var type = this.headers.get("content-type"); return this.all().then(function(b){ var r = new Blob([], {type: type}); r.b = b; return r }) }
  clone(){
    var r = new Response(null, this); r.url = this.url; r.redirected = this.redirected; r.type = this.type; r.b = this.b; r.st = this.st;
    if (this.st) { var two = this.st.tee(); this.st = two[0]; r.st = two[1] }
    return r }
  static json(data, o){ var r = new Response(JSON.stringify(data), o); r.headers.set("content-type", "application/json"); return r }
}
function fetch(input, init){
  var opt = init || {}, from = input !== null && typeof input === "object" && input.url ? input : {};
  var u = String(from.url || input), signal = opt.signal || from.signal;
  var headers = opt.headers || from.headers, body = opt.body !== undefined ? opt.body : from.body;
  return new Promise(function(ok, fail){
    if (signal && signal.aborted) return fail(signal.reason);
    headers = new g.Headers(headers);
    if (body instanceof FormData) { var m = body.__encode(); body = m[0]; headers.set("content-type", m[1]) }
    else if (body !== undefined && body !== null) {
      var kind = body instanceof g.URLSearchParams ? "application/x-www-form-urlencoded;charset=UTF-8" : body instanceof Blob && body.type;
      if (kind && !headers.has("content-type")) headers.set("content-type", kind);
      body = typeof body === "string" ? body : text(bytes(body)) }
    if (signal && signal.addEventListener) signal.addEventListener("abort", function(){ fail(signal.reason) });
    http(u, opt.method || from.method || "GET", body, headers.map, function(status, text, type, final, got){
      if (signal && signal.aborted) return fail(signal.reason);
      if (!status) return fail(new TypeError("Failed to fetch"));
      var r = new Response(text, {status: status, headers: got});
      var asked = resolve(u).split("#")[0];
      r.url = final || asked; r.redirected = !!final && final.split("#")[0] !== asked; r.type = "basic";
      ok(r) }, opt.credentials || from.credentials || "same-origin") }) }
return {Blob: Blob, File: File, FileReader: FileReader, FormData: FormData, Response: Response, fetch: fetch}
]==])

-- ===== legacy events =====
local init = [==[
(function(g){
var E = g.__protos.Event;
E.initEvent = function(t, b, c){ this.type = String(t); this.bubbles = !!b; this.cancelable = !!c; this.defaultPrevented = false };
E.initCustomEvent = function(t, b, c, d){ this.initEvent(t, b, c); this.detail = d };
E.initUIEvent = E.initMouseEvent = E.initKeyboardEvent = function(t, b, c){ this.initEvent(t, b, c) };
g.__protos.Document.createEvent = function(kind){
  var k = String(kind).replace(/s$/, "");
  if (k === "HTMLEvent" || k === "SVGEvent" || k === "UIEvent") k = "Event";
  var f = g[k];
  if (!/Event$/.test(k) || !f) throw new g.DOMException("The provided event type is invalid", "NotSupportedError");
  return new f("") };
g.__protos.Element.attachShadow = function(o){
  var r = g.__shadow(this, o.mode);
  if (!r) throw new g.DOMException("Shadow root cannot be created on a host which already hosts a shadow tree", "NotSupportedError");
  return r };
var X = g.XMLHttpRequest;
["UNSENT","OPENED","HEADERS_RECEIVED","LOADING","DONE"].forEach(function(k, i){ X[k] = X.prototype[k] = i });
g.PerformanceObserver.supportedEntryTypes = [];
// tree traversal
var NodeFilter = g.NodeFilter = {FILTER_ACCEPT: 1, FILTER_REJECT: 2, FILTER_SKIP: 3, SHOW_ALL: 4294967295, SHOW_ELEMENT: 1, SHOW_TEXT: 4, SHOW_COMMENT: 128, SHOW_DOCUMENT: 256, SHOW_DOCUMENT_FRAGMENT: 1024};
function walker(root, show, filter){
  function test(n){
    if (!(show === undefined ? true : show & (1 << (n.nodeType - 1)))) return 3;
    if (!filter) return 1;
    return typeof filter === "function" ? filter(n) : filter.acceptNode(n) }
  function after(n, skip){
    if (!skip && n.firstChild) return n.firstChild;
    while (n && n !== root) { if (n.nextSibling) return n.nextSibling; n = n.parentNode }
    return null }
  function before(n){
    if (n === root) return null;
    var p = n.previousSibling;
    if (!p) return n.parentNode;
    while (p.lastChild && test(p) !== 2) p = p.lastChild;
    return p }
  var w = {root: root, whatToShow: show === undefined ? 4294967295 : show, filter: filter || null, currentNode: root};
  w.nextNode = function(){
    var n = after(w.currentNode, false);
    while (n) { var r = test(n); if (r === 1) return w.currentNode = n; n = after(n, r === 2) }
    return null };
  w.previousNode = function(){
    var n = before(w.currentNode);
    while (n) { if (test(n) === 1) return w.currentNode = n; n = before(n) }
    return null };
  function child(first){
    function go(n){ while (n) { var r = test(n); if (r === 1) return n; if (r === 3) { var d = go(first ? n.firstChild : n.lastChild); if (d) return d } n = first ? n.nextSibling : n.previousSibling } return null }
    var n = go(first ? w.currentNode.firstChild : w.currentNode.lastChild);
    if (n) w.currentNode = n; return n }
  w.firstChild = function(){ return child(true) };
  w.lastChild = function(){ return child(false) };
  function sibling(next){
    var n = w.currentNode;
    while (n && n !== root) {
      var s = next ? n.nextSibling : n.previousSibling;
      while (s) { var r = test(s); if (r === 1) return w.currentNode = s; var d = r === 3 && (next ? s.firstChild : s.lastChild); s = d || (next ? s.nextSibling : s.previousSibling) }
      n = n.parentNode; if (!n || n === root || test(n) === 1) return null }
    return null }
  w.nextSibling = function(){ return sibling(true) };
  w.previousSibling = function(){ return sibling(false) };
  w.parentNode = function(){ var n = w.currentNode; while (n && n !== root) { n = n.parentNode; if (n && test(n) === 1) return w.currentNode = n } return null };
  return {w: w, test: test, after: after, before: before} }
g.__protos.Document.createTreeWalker = function(root, show, filter){ return walker(root, show, filter).w };
g.__protos.Document.createNodeIterator = function(root, show, filter){
  var x = walker(root, show, filter), ref = root, ahead = true;
  return {root: root, get referenceNode(){ return ref }, detach: function(){},
    nextNode: function(){ var n = ahead ? ref : x.after(ref, false); ahead = false; while (n) { ref = n; if (x.test(n) === 1) return n; n = x.after(n, false) } return null },
    previousNode: function(){ var n = ahead ? x.before(ref) : ref; ahead = true; while (n) { ref = n; if (x.test(n) === 1) return n; n = x.before(n) } return null }} };
// screen observers: they look when the page is laid out again or scrolls (D.view)
var live = [];
function observer(measure, entry){
  return function(cb, options){
    if (typeof cb !== "function") throw new TypeError("callback is not a function");
    var self = this, targets = [], last = [], queue = [];
    this.root = options && options.root || null; this.rootMargin = options && options.rootMargin || "0px";
    this.thresholds = [].concat(options && options.threshold !== undefined ? options.threshold : 0);
    function look(){
      for (var i = 0; i < targets.length; i++) { var m = measure(targets[i], self); if (m.key !== last[i]) { last[i] = m.key; queue.push(entry(targets[i], m)) } }
      if (queue.length) { var q = queue; queue = []; cb.call(self, q, self) } }
    function drop(){ if (!targets.length) live = live.filter(function(f){ return f !== look }) }
    this.observe = function(el){ if (targets.indexOf(el) >= 0) return; if (!targets.length) live.push(look); targets.push(el); last.push(null); setTimeout(look, 0) };
    this.unobserve = function(el){ var i = targets.indexOf(el); if (i >= 0) { targets.splice(i, 1); last.splice(i, 1); drop() } };
    this.disconnect = function(){ targets = []; last = []; queue = []; drop() };
    this.takeRecords = function(){ var q = queue; queue = []; return q } } }
g.__view = function(){ live.slice().forEach(function(f){ f() }) };
function px(v){ return parseFloat(v) * (/%$/.test(v) ? innerHeight / 100 : 1) || 0 }
g.IntersectionObserver = observer(function(el, o){
  var m = o.rootMargin.trim().split(/\s+/), r = g.__sight(el, px(m[0]), px(m.length > 2 ? m[2] : m[0]));
  return {ratio: r, key: r < 0 ? -1 : o.thresholds.filter(function(t){ return r >= t }).length}
}, function(el, m){
  var r = el.getBoundingClientRect();
  return {target: el, isIntersecting: m.key > 0, intersectionRatio: Math.max(0, m.ratio), boundingClientRect: r, intersectionRect: r, rootBounds: null, time: performance.now()} });
g.ResizeObserver = observer(function(el){ var r = el.getBoundingClientRect(); return {r: r, key: r.width + "x" + r.height} }, function(el, m){
  var r = m.r, box = [{inlineSize: r.width, blockSize: r.height}];
  return {target: el, contentRect: {x: 0, y: 0, top: 0, left: 0, width: r.width, height: r.height, right: r.width, bottom: r.height}, borderBoxSize: box, contentBoxSize: box, devicePixelContentBoxSize: box} });
})(window)
]==]
hidden(global, "__sight", FN(function(_, el, up, down) return D.sight and D.sight(node(el), up, down) or -1 end, "sight", 3))
local ok, err = R.run(init, "webapi")
D.view = function(moved)
  if moved then D.scrolled() end
  call(G(global, "__view"), nil)
end
if not ok then R.log("error", err) end
end
