-- engine: HTML + CSS -> page ready to blit
-- render{html=, cols=, rows=, entities=fn, load=fn(href)->css|nil, tick=fn, status=fn}
local dir = ...
local t = assert(loadfile((NEXUS_DIR or "/nexus") .. "/i18n.lua", nil, _ENV))(NEXUS_DIR or "/nexus").t
local function use(name, ...)
  local f = assert(loadfile(dir .. "/" .. name .. ".lua", nil, _ENV or getfenv()))
  return f(...)
end
local V = use("value")
local D = use("dom")
local C = use("css")(V)
local L = use("layout")(V, C)
local P = use("paint")(V)
local UA = use("ua")
local M = {V = V, C = C, D = D, scroll = L.scroll, into = L.into}
-- window and letter size in CSS px; zoom divides both (164 letters at 150% = 875 px)
function M.viewport(cols, rows, zoom)
  V.zoom, V.cw, V.ch = zoom, 8 / zoom, 12 / zoom
  V.vw, V.vh = math.floor(cols * V.cw + 0.5), math.floor(rows * V.ch + 0.5)
  L.scale()
  P.scale()
end
M.viewport(51, 19, 1)
-- the tick yields the turn, and another screen may change the zoom during the build
local ticker -- silent build (no tick) inherits the last one, as layout already did
local function held(tick, cols, rows, zoom)
  ticker = tick or ticker
  local t = ticker
  return t and function(k) t(k) if V.zoom ~= zoom then M.viewport(cols, rows, zoom) end end
end
local snapshot

function M.parse(o)
  local st = o.status or function() end
  st(t("engine.reading_html"))
  local p = {}
  p.root, p.sheets, p.title, p.classes, p.ids = D.parse(o.html, o.entities, o.tick, o.js)
  p.tags = {html = true, body = true}
  local function walk(n) for _, c in ipairs(n.children) do if c.tag then p.tags[c.tag] = true if c.tag ~= "svg" then walk(c) end if c.shadow then walk(c.shadow) end end end end
  walk(p.root)
  local want = {}
  for _, s in ipairs(p.sheets) do if s.href then want[#want + 1] = s.href end end
  if #want > 0 then
    st(t("engine.downloading_css"))
    local got = o.load(want)
    for _, s in ipairs(p.sheets) do if s.href then s.css = got[s.href] or "" end end
  end
  return p
end
-- loose HTML (innerHTML), with the on* attributes
function M.fragment(html, ent) return (D.parse(html, ent, nil, true)) end
-- the style sheets of each shadow tree, once per different text
local NONE = {}
local function shadowSheets(bk, root, g)
  bk.shadows = bk.shadows or {}
  local added = bk.shadows
  local function sheet(n, out)
    if n.text then out[#out + 1] = n.text end
    if n.code then out[#out + 1] = n.code end
    for _, c in ipairs(n.children or {}) do sheet(c, out) end
  end
  local function walk(n, out)
    for _, c in ipairs(n.children) do
      if c.tag == "style" and out then sheet(c, out)
      elseif c.tag and c.tag ~= "svg" then
        if c.shadow then
          local css = {}
          walk(c.shadow, css)
          local sk = table.concat(css, "\n")
          if c.shadow.sk ~= sk then c.shadow.sk, c.shadow.av, c.sh = sk, g, g end
          if not added[sk] then added[sk] = true C.add(bk, sk, false, sk) end
        end
        walk(c, out)
      end
    end
  end
  walk(root)
end
-- the cascade already read stays valid while the sheets and everything the rules use are still there
-- (rebuilding after a script does not reread megabytes of CSS; the window is part of the key)
local function fresh(c, p)
  if not c or #c.css ~= #p.sheets then return false end
  for i, s in ipairs(p.sheets) do if c.css[i] ~= s.css then return false end end
  -- a new name only forces a reread if some rule was discarded for lack of it
  for _, k in ipairs{"classes", "ids", "tags"} do
    local used = c.bk.used
    for w in pairs(p[k]) do if not used[k][w] and used.miss and used.miss[w] then return false end end
  end
  return true
end
local function book(p, key, tick, st)
  local c = p.books and p.books[key]
  if fresh(c, p) then
    local bk = c.bk
    bk.scoped = p.root.scoped
    if bk.scoped then shadowSheets(bk, p.root, p.dep.gen) end
    bk.tick, bk.stack, bk.on, bk.anc = tick or function() end, {}, {}, {{}, {}, {}}
    return bk
  end
  st(t("engine.reading_css"))
  local used = {} -- copy: the names that appear later are compared with those of this reading
  for _, k in ipairs{"classes", "ids", "tags"} do used[k] = {} for w in pairs(p[k]) do used[k][w] = true end end
  local bk = C.book(used, tick, p.hot)
  p.dep = p.dep or {up = {}, side = {}, upside = {}, gen = 0} -- gen: the same, for the copies of p
  bk.dep = p.dep
  C.add(bk, UA, true)
  local css = {}
  -- a sheet that comes again further on adds nothing here: the last copy wins (@layer counts the first)
  local last = {}
  for i, s in ipairs(p.sheets) do css[i] = s.css if C.media(s.media) then last[s.css] = i end end
  for i, s in ipairs(p.sheets) do
    if C.media(s.media) and (last[s.css] == i or s.css:find("@layer", 1, true)) then C.add(bk, s.css) end
  end
  bk.scoped = p.root.scoped
  if bk.scoped then shadowSheets(bk, p.root, p.dep.gen) end -- the shadow sheets live in the tree
  -- computer and monitor: two windows; with more (another zoom), it starts over
  if not p.books or p.nbooks >= 2 then p.books, p.nbooks = {}, 0 end
  if not p.books[key] then p.nbooks = p.nbooks + 1 end
  p.books[key] = {bk = bk, css = css}
  return bk
end
-- ===== what changed since the last build =====
-- Compares the DOM with a snapshot (valid for any path that changes it) and notes on each element
-- the generation in which it changed: tv in the subtree, kv in the children that are elements, sh in its own style,
-- av in the descendants, sd/sdd in the next siblings. Also collects the names the rules use and
-- rebuilds the text of the <svg> that the script changed
function M.rescan(p)
  p.dep = p.dep or {up = {}, side = {}, upside = {}, gen = 0}
  local dep = p.dep
  dep.gen = dep.gen + 1
  local g = dep.gen
  local up, side, upside = dep.up, dep.side, dep.upside
  local function note(c, x)
    if up[x] then c.av = g end
    if side[x] then c.sd = g end
    if upside[x] then c.sdd = g end
  end
  local function classes(c, a, b) -- the ones only one side has
    local other = " " .. (b or ""):gsub("%s+", " ") .. " "
    for w in (a or ""):gmatch("%S+") do if not other:find(" " .. w .. " ", 1, true) then note(c, "." .. w) end end
  end
  local function attr(c, k, a, b)
    note(c, "[" .. k)
    if k == "class" then classes(c, a, b) classes(c, b, a)
    elseif k == "id" then if a then note(c, "#" .. a) end if b then note(c, "#" .. b) end end
  end
  local tags = p.tags
  -- element never seen: only the snapshot, without comparing (this is the whole page load)
  local function first(c)
    local now, t, n = c.attrs, NONE, 0
    for k, v in pairs(now) do
      if n == 0 then t = {} end
      t[k], n = v, n + 1
    end
    c.sa, c.sn, c.sh, c.tv = t, n, g, g
    if n > 0 then
      if now.id then p.ids[now.id] = true end
      if c.cls then for w in pairs(c.cls) do p.classes[w] = true end end
    end
    local tag = c.tag
    if c.stale then D.redraw(c) end
    if tag == "input" or tag == "textarea" or tag == "option" then c.so = (C.checkedNow(c) and 1 or 0) + (C.emptyNow(c) and 2 or 0) + (c.off and 4 or 0) end
    if tag == "svg" then c.sv = c.svg return end
    if c.shadow then c.shadow.up = c first(c.shadow) end
    local kids, list = c.children, NONE
    if kids[1] then
      list = {}
      for i = 1, #kids do
        local q = kids[i]
        if q.tag then
          list[i], q.up = q, c
          tags[q.tag] = true
          if q.sa then q.av = g end -- already had a snapshot: it came from elsewhere
          first(q)
        else list[i] = q.text or false end
      end
    end
    c.snap, c.kv = list, g
  end
  local function look(c)
    local changed, now, was, n = false, c.attrs, c.sa, 0
    local shadow, inside = c.shadow, false
    if shadow then
      if shadow.sa then inside = look(shadow) else shadow.up, inside = c, true first(shadow) end
    end
    local diff = not was
    if was then
      for k, v in pairs(now) do n = n + 1 if was[k] ~= v then attr(c, k, was[k], v) diff = true end end
      if diff or n ~= c.sn then
        for k, v in pairs(was) do if now[k] == nil then attr(c, k, v) diff = true end end
      end
    end
    if diff then
      local t, m = {}, 0
      for k, v in pairs(now) do t[k], m = v, m + 1 end
      c.sa, c.sn, c.sh, changed = t, m, g, true
      if now.id then p.ids[now.id] = true end
      for w in pairs(c.cls or {}) do p.classes[w] = true end
    end
    local tag = c.tag
    if c.stale then D.redraw(c) end
    if tag == "input" or tag == "textarea" or tag == "option" then
      local so = (C.checkedNow(c) and 1 or 0) + (C.emptyNow(c) and 2 or 0) + (c.off and 4 or 0)
      if c.so ~= so then
        if c.so then for _, x in ipairs{":checked", ":placeholder-shown", ":invalid", ":disabled"} do note(c, x) end c.sh = g end
        c.so, changed = so, true
      end
    end
    if tag == "svg" then
      if c.sv ~= c.svg then c.sv, changed = c.svg, true end
    else
      local old, i, edit, els = c.snap, 0, false, false
      for _, q in ipairs(c.children) do
        local e = q.text or false
        if q.tag then
          e = q
          if not q.sa then
            q.up, changed = c, true
            tags[q.tag] = true
            first(q)
          else
            if q.up ~= c then q.av, q.tv, q.up, changed = g, g, c, true end -- came from another parent: other ancestors
            if look(q) then changed = true end
          end
        end
        i = i + 1
        if old and old[i] ~= e then edit = true if type(e) == "table" or type(old[i]) == "table" then els = true end end
      end
      if not old or edit or #old ~= i then
        if not old or #old ~= i then els = true end
        local t = {}
        for j, q in ipairs(c.children) do t[j] = q.tag and q or q.text or false end
        c.snap, changed = t, true
        if els then
          c.kv = g
          if dep.struct and dep.anySib then c.sd = g if dep.sibUp then c.sdd = g end end -- :empty + x
        end
      end
    end
    -- what the host holds shows in a <slot> further down, and :host rules look at the host
    if changed and shadow then shadow.av = g end
    if inside then changed = true end
    if changed then c.tv = g end
    return changed
  end
  p.root.attrs = p.root.attrs or {}
  if not p.root.sa then first(p.root)
  elseif look(p.root) and dep.hasAll then dep.all = g end
  p.scanned = true
end
-- boxes and fragments, reusing from the previous build what did not change
local function build(p, bk, width, tick)
  bk.stack, bk.on, bk.anc = {}, {}, {{}, {}, {}}
  -- the first build of a page saves nothing (free load): only after the first snapshot
  local inc = p.root.sa and {map = bk.map or setmetatable({}, {__mode = "v"}), g = p.dep.gen, all = p.dep.all or 0}
  bk.map = inc and inc.map or nil
  C.begin(bk)
  local boxes = L.build(p.root, bk, tick, inc or nil)
  C.finish(bk)
  local fr = L.run(boxes, width, tick)
  return boxes, fr
end
function M.render(p, o)
  local st = o.status or function() end
  local zoom = o.zoom or 1
  M.viewport(o.cols, o.rows, zoom)
  V.top = o.top or 0 -- how far down the screen the fixed boxes are, in CSS px
  local tick = held(o.tick, o.cols, o.rows, zoom)
  V.reset()
  -- whoever changed the DOM without calling rescan() also sees the change
  if p.root.sa and not p.scanned then M.rescan(p) end
  p.scanned = false
  p.hot = p.hot or {}
  local bk = book(p, o.cols .. "|" .. o.rows .. "|" .. zoom, tick, st)
  st(t("engine.building_boxes"))
  if bk.dyn then
    if bk.dyn.checked or bk.dyn["placeholder-shown"] or bk.dyn.invalid then snapshot(p) end -- before building
    if p.fragment and not p.target then -- the #id of the address becomes :target
      local function find(n)
        for _, c in ipairs(n.children) do
          if c.tag then
            if c.attrs.id == p.fragment then return c end
            local r = find(c)
            if r then return r end
          end
        end
      end
      p.target = find(p.root)
      if p.target then M.state(p, {}, {target = p.target}) end
    end
  end
  local boxes, fr = build(p, bk, o.cols * V.cw, tick)
  local pg = {fr = fr, w = o.cols, zoom = zoom, rows = o.rows, h = P.measure(fr), title = p.title, rules = bk.count, seen = bk.seen, top = V.top}
  -- the already painted strip of the previous page: strip() redoes only what changed in it
  if bk.map then pg.strip, bk.pg = bk.pg and bk.pg.strip, pg end
  if bk.dyn then
    pg.bk, pg.boxes, pg.p = bk, boxes, p
  end
  return pg
end

-- ===== states =====
function snapshot(p)
  local out = {}
  local function walk(n)
    for _, c in ipairs(n.children) do
      if c.tag then
        if c.tag == "input" or c.tag == "textarea" or c.tag == "option" then
          out[#out + 1], c.uck, c.uev = c, C.checkedNow(c), C.emptyNow(c)
        end
        if c.tag ~= "svg" then walk(c) end
      end
    end
  end
  walk(p.root)
  p.controls = out
end
local function flags(p, want)
  local set = {}
  local function mark(n, name, up)
    while n and n.attrs and n ~= p.root do
      set[n] = set[n] or {}
      set[n][name] = true
      if not up then return end
      n = n.parent
    end
  end
  mark(want.hover, "hover", true)
  mark(want.active, "active", true)
  mark(want.focus, "focus")
  mark(want.focus, "focus-within", true)
  if want.visible then mark(want.focus, "focus-visible") end
  mark(want.target, "target")
  return set
end
-- what changed since the last drawing: {no, state}
local function changes(p, set)
  local out, old = {}, p.marked or {}
  for n, t in pairs(old) do for s in pairs(t) do if not (set[n] and set[n][s]) then out[#out + 1] = {n, s} end end end
  for n, t in pairs(set) do for s in pairs(t) do if not (old[n] and old[n][s]) then out[#out + 1] = {n, s} end end end
  for _, n in ipairs(p.controls or {}) do
    if n.uck ~= C.checkedNow(n) then out[#out + 1] = {n, "checked"} out[#out + 1] = {n, "invalid"} end
    if n.uev ~= C.emptyNow(n) then out[#out + 1] = {n, "placeholder-shown"} out[#out + 1] = {n, "invalid"} end
  end
  return out
end
local function apply(p, set)
  for n in pairs(p.marked or {}) do n.ust = nil end
  for k in pairs(p.hot) do p.hot[k] = nil end
  for n, t in pairs(set) do n.ust = t for s in pairs(t) do p.hot[s] = true end end
  p.marked = set
  for _, n in ipairs(p.controls or {}) do n.uck, n.uev = C.checkedNow(n), C.emptyNow(n) end
end
local function number(n)
  local sib = {}
  for _, c in ipairs(n.children) do if c.tag then sib[#sib + 1] = c c.sib, c.idx, c.parent = sib, #sib, n end end
  return sib
end
-- style (and of ::before/::after) of each element under the roots
local function styles(pg, roots)
  local bk, top, out = pg.bk, pg.p.root, {}
  C.finish(bk) -- a build that failed halfway leaves it open
  bk.stack, bk.on, bk.anc = {}, {}, {{}, {}, {}}
  M.viewport(pg.w, pg.rows, pg.zoom)
  local function above(n)
    if n.host then return above(n.host) end
    if n == top or not n.parent then return bk.base, {} end
    number(n.parent)
    return C.compute(bk, n, above(n.parent))
  end
  local function walk(n, pd, pv)
    local d, v = C.compute(bk, n, pd, pv)
    out[n] = {d, bk.pe.before and C.compute(bk, n, d, v, "before") or false, bk.pe.after and C.compute(bk, n, d, v, "after") or false}
    if d.display ~= "none" and n.tag ~= "svg" then
      for _, c in ipairs(number(n)) do walk(c, d, v) end
      if n.shadow then for _, c in ipairs(number(n.shadow)) do walk(c, d, v) end end
    end
  end
  local function covered(r)
    local n = r.parent
    while n do if roots[n] then return true end n = n.parent end
  end
  for r in pairs(roots) do
    if covered(r) then -- an ancestor already walks through it
    elseif r == top or not r.parent then for _, c in ipairs(number(r)) do walk(c, bk.base, {}) end
    else number(r.parent) walk(r, above(r.parent)) end
  end
  return out
end
-- these only change the ink; everything else changes a size or a place
local PAINT = {color = true, visibility = true, ["background-color"] = true, ["-webkit-text-fill-color"] = true,
  ["border-top-color"] = true, ["border-right-color"] = true, ["border-bottom-color"] = true, ["border-left-color"] = true,
  ["text-decoration-line"] = true}
local TINT = {"color", "bg", "grad", "bc1", "bc2", "bc3", "bc4", "hid", "deco"}
local function compare(a, b)
  local tint, size = false, false
  if a == b then return tint, size end
  local function key(k)
    if a[k] == b[k] then return end
    if PAINT[k] or k == "background-image" and not tostring(a[k]):find("url(", 1, true) and not tostring(b[k]):find("url(", 1, true) then tint = true
    else size = true end
  end
  for k in pairs(a) do key(k) end
  for k in pairs(b) do if a[k] == nil then key(k) end end
  return tint, size
end
-- the background of a table row or of an inline is laid into fragments and text styles
local function laid(a, b)
  local d = b.display
  return (not d or d == "inline" or d:find("^table%-row") ~= nil)
    and (a["background-color"] ~= b["background-color"] or a["background-image"] ~= b["background-image"])
end
local function hidden(d) return d.display == "none" and 1 or d.visibility == "hidden" and 2 or tonumber(d.opacity) == 0 and 3 end
-- swaps the ink of the boxes without rebuilding them (a style may be shared: copies first)
local function repaint(boxes, tints)
  local function tint(b, d)
    local old, t = b.s, L.typed(d)
    local function inked(s)
      local new = {}
      for k, v in pairs(s) do new[k] = v end
      for _, k in ipairs(TINT) do new[k] = t[k] end
      return new
    end
    local new = inked(old)
    b.s = new
    -- the texts follow, also inside anonymous boxes and behind the wrappers of inline ancestors. Their
    -- style is not always the box's: a block found inside an inline gave the box a copy
    local function follow(kids)
      for _, k in ipairs(kids or {}) do
        if k.text then
          local q, wrapper = k.s, nil
          while getmetatable(q) do wrapper, q = q, getmetatable(q).__index end
          q = q == old and new or inked(q)
          if wrapper then setmetatable(wrapper, {__index = q}) else k.s = q end
        elseif not k.n and not k.pe then follow(k.kids) end
      end
    end
    follow(b.kids)
  end
  local function walk(b)
    local d = b.n and tints[b.n]
    if d then
      tint(b, d[1])
      -- the ::before/::after boxes of the same element
      for _, k in ipairs(b.kids or {}) do if k.pe and d[k.pe == "before" and 2 or 3] then tint(k, d[k.pe == "before" and 2 or 3]) end end
    end
    for _, k in ipairs(b.kids or {}) do if k.kids then walk(k) end end
  end
  walk(boxes)
end
-- applies want = {hover=, active=, focus=, visible=, target=} to page p and its builds pgs
-- returns the builds that changed, whether something hidden appeared, and whether the focus got the site's style
function M.state(p, pgs, want, tick)
  local dirty, revealed, styled = {}, false, false
  if not p.hot then return dirty, revealed, styled end
  local set = flags(p, want)
  local list = changes(p, set)
  if #list == 0 then return dirty, revealed, styled end
  local todo = {}
  for _, pg in ipairs(pgs) do
    local roots = {}
    for _, c in ipairs(pg.bk and list or {}) do
      local n = c[1]
      for _, e in ipairs(pg.bk.dyn[c[2]] or {}) do
        -- already in range: does not even compare
        if (e.has or e.sib or not roots[n]) and M.C.hits(n, e) then
          if e.has then roots[p.root] = true
          elseif e.sib and n.parent then
            local sib = number(n.parent) -- the element and the siblings after it
            for i = n.idx, #sib do roots[sib[i]] = true end
          else roots[n] = true end
        end
      end
    end
    if next(roots) then todo[#todo + 1] = {pg = pg, roots = roots, old = styles(pg, roots)} end
  end
  apply(p, set)
  local g = p.dep.gen + 1
  p.dep.gen = g
  local function touch(n, key)
    if key then n[key] = g end
    while n do n.tv, n = g, n.parent or n.up end
  end
  -- the focus outline changes the box and the ink even without changing the style
  local focused = false
  for _, c in ipairs(list) do if c[2]:find("^focus") then touch(c[1]) focused = true end end
  for _, q in ipairs(todo) do
    local pg, tints, tint, size = q.pg, {}, false, false
    for n, b in pairs(styles(pg, q.roots)) do
      local a = q.old[n]
      if a then
        for k = 1, 3 do
          if a[k] ~= b[k] then
            local t, s = compare(a[k] or {}, b[k] or {})
            -- contents has no box; a ::before that appears or goes changes the size
            if k == 1 and a[1].display == "contents" or k > 1 and not (a[k] and b[k]) then s = s or t
            elseif t then s = s or laid(a[k], b[k]) end
            if t then tint, tints[n] = true, b end
            size = size or s
          end
        end
        if hidden(a[1]) and not hidden(b[1]) then revealed = true end
      end
    end
    if tint or size then
      -- the next build must not reuse what changed here
      for r in pairs(q.roots) do touch(r, "av") end
      if size then
        -- the snapshot costs memory: taken only once a state change has to rebuild
        if not p.root.sa then M.rescan(p) p.scanned = false end
        M.viewport(pg.w, pg.rows, pg.zoom)
        V.reset()
        V.top = pg.top
        pg.boxes, pg.fr = build(p, pg.bk, pg.w * V.cw, held(tick, pg.w, pg.rows, pg.zoom))
        pg.bk.pg = pg
        pg.h = P.measure(pg.fr)
      else repaint(pg.boxes, tints) end
      -- ink swapped in place leaves nothing to compare the old strip with
      if focused or not size then pg.strip = nil end
      dirty[#dirty + 1] = pg
      styled = true
    end
  end
  return dirty, revealed, styled
end
-- draws lines a..b of the page
function M.strip(pg, a, b, getimg, va, vb)
  M.viewport(pg.w, pg.rows, pg.zoom)
  local st, raw, painted = pg.strip, nil, nil
  -- the previous strip covers what shows: redoes only the lines where the fragments changed
  if st and st.raw and st.fr ~= pg.fr and st.h == pg.h and st.a <= (va or a) and st.b >= (vb or b) then
    local set, n = P.damage(st.fr, pg.fr, st.a, st.b), 0
    for _ in pairs(set or {}) do n = n + 1 end
    if set and n <= (st.b - st.a + 1) * 0.6 then raw, painted = P.patch(st.raw, pg.fr, set, getimg) end
  elseif st and st.raw and st.fr == pg.fr and st.a <= b and st.b >= a then -- scrolled: only the rows that came in
    local set = {}
    for y = a, b do if y < st.a or y > st.b then set[y] = true end end
    raw, painted = P.extend(st.raw, pg.fr, set, getimg, a, b)
  end
  raw = raw or P.paint(pg.fr, pg.w, a, b, getimg)
  local out = P.quantize(raw, va, vb)
  out.raw, out.fr, out.h, out.repainted = raw, pg.fr, pg.h, painted
  return out
end
M.I = use("image")
M.resample, M.show = P.resample, V.show
M.S = use("svg", V, D)
-- bytes -> image at the requested size
function M.decode(s, w, h, tw, th, color, tick)
  local k = M.I.kind(s)
  if k == "svg" then
    local im, err = M.S.draw(s, w, h, tw, th, color, tick)
    -- the SVG's own size counts as that of a photo
    local root = im and s:match("<svg[^>]*>")
    local nw, nh = (root or ""):match('%swidth="([%d%.]+)"'), (root or ""):match('%sheight="([%d%.]+)"')
    if nw and nh then im.nw, im.nh = math.floor(nw + 0.5), math.floor(nh + 0.5) end
    return im, err
  end
  if not k then return nil, "formato" end
  if k == "webp" then -- on demand: need("webp") downloads it and says why if it fails (get.lua)
    if not M.W then
      M.noW = M.noW or M.need and M.need("webp")
      if M.noW then return nil, M.noW end
      M.W = use("webp", dir)
    end
    return M.W(s, tick, tw)
  end
  return M.I[k](s, tick, tw)
end
return M
