-- layout: estilos -> arvore de caixas -> fragmentos com posicao em px (1 letra = 8x12 px)
return function(V, C)
local M = {}
local CW, CH = 8, 12
local max, min, floor, ceil = math.max, math.min, math.floor, math.ceil
local split, trim = V.split, V.trim
local tick = function() end
local INF = 1e7

-- ===== estilo com tipos =====
local function num(v, base)
  if type(v) == "function" then
    if not base then return nil end
    v = v(base)
  end
  if type(v) == "number" then return v end
  return nil
end
local INNER = {["inline-block"] = "block", ["inline-flex"] = "flex", ["inline-grid"] = "grid", ["inline-table"] = "table",
  ["flow-root"] = "block", ["list-item"] = "block", ["-webkit-box"] = "block", ["-webkit-inline-box"] = "block", inline = "block"}
local ATOM = {["inline-block"] = true, ["inline-flex"] = true, ["inline-grid"] = true, ["inline-table"] = true}
local SIDE = {"top", "right", "bottom", "left"}
local function typed(d)
  local fs = d.fs
  local function L(p) local v = d[p] return v and V.len(v, fs) or nil end
  local disp = d.display or "inline"
  local pos = d.position or "static"
  if pos == "sticky" then pos = "relative" end
  local s = {disp = disp, pos = pos, fl = d.float, clear = d.clear, w = L("width"), h = L("height"), fs = fs,
    minw = L("min-width"), maxw = L("max-width"), minh = L("min-height"), maxh = L("max-height"),
    border = d["box-sizing"] == "border-box", ws = d["white-space"] or "normal", ta = d["text-align"], tt = d["text-transform"],
    lst = d["list-style-type"], top = L("top"), right = L("right"), bottom = L("bottom"), left = L("left"), z = tonumber(d["z-index"]),
    dir = d["flex-direction"] or "row", wrap = d["flex-wrap"], jc = d["justify-content"], ai = d["align-items"], as = d["align-self"],
    ji = d["justify-items"], js = d["justify-self"], grow = tonumber(d["flex-grow"]) or 0, shrink = tonumber(d["flex-shrink"]) or 1,
    basis = L("flex-basis"), order = tonumber(d.order) or 0, gr = L("row-gap") or 0, gc = L("column-gap") or 0,
    gt = d["grid-template-columns"], c1 = d["grid-column-start"], c2 = d["grid-column-end"], r1 = d["grid-row-start"], r2 = d["grid-row-end"],
    flow = d["grid-auto-flow"], fit = d["object-fit"], va = d["vertical-align"], op = tonumber(d.opacity) or (d.opacity and num(V.len(d.opacity), 1)) or 1,
    hid = d.visibility == "hidden" or d.visibility == "collapse", clamp = tonumber(d["-webkit-line-clamp"]), cfix = d["-ee-clearfix"]}
  if s.gt == "none" then s.gt = nil end
  if pos == "absolute" or pos == "fixed" then s.fl = nil end
  if s.fl == "none" then s.fl = nil end
  if s.fl == "inline-start" then s.fl = "left" elseif s.fl == "inline-end" then s.fl = "right" end
  s.inner = INNER[disp] or disp
  s.out = disp == "inline" and "inline" or ATOM[disp] and "atom" or "block"
  if s.fl or pos == "absolute" or pos == "fixed" then s.out = "block" end
  local ox, oy = d["overflow-x"], d["overflow-y"]
  s.clip = (ox and ox ~= "visible") or (oy and oy ~= "visible") or false
  local cl = d["clip-path"]
  if cl and cl:find("inset%(50%%") or d.clip and d.clip:find("rect") then s.gone = true end
  for k = 1, 4 do
    local e = SIDE[k]
    s["m" .. k] = L("margin-" .. e) or 0
    s["p" .. k] = L("padding-" .. e) or 0
    local st = d["border-" .. e .. "-style"]
    local bw = st and st ~= "none" and st ~= "hidden" and num(L("border-" .. e .. "-width"), 0) or 0
    s["b" .. k] = bw
    if bw > 0 then
      local c = V.color(d["border-" .. e .. "-color"] or "currentcolor")
      if c == "current" or not c then c = V.color(d.color or "#000") end
      s["bc" .. k] = c
    end
  end
  s.color = V.color(d.color or "#000") or {0, 0, 0, 1}
  local bg = d["background-color"] and V.color(d["background-color"])
  if bg == "current" then bg = s.color end
  if bg and bg[4] > 0 then s.bg = bg end
  local bi = d["background-image"]
  if bi and bi ~= "none" then s.grad = V.gradient(bi) end
  local fill = d["-webkit-text-fill-color"]
  if d["background-clip"] == "text" then
    if s.grad then s.color = s.grad.stops[ceil(#s.grad.stops / 2)][1] elseif s.bg then s.color = s.bg end
    s.grad, s.bg = nil, nil
  elseif fill then
    local c = V.color(fill)
    if c and c ~= "current" then s.color = c end
  end
  local tr = d.translate
  if tr and tr ~= "none" then
    local t = split(tr, " ")
    s.tx, s.ty = V.len(t[1], fs), t[2] and V.len(t[2], fs)
  end
  local tf = d.transform
  if tf and tf ~= "none" then
    local a = tf:match("translate%d?d?(%b())")
    if a then local t = split(a:sub(2, -2), ",") s.tx, s.ty = V.len(trim(t[1]), fs), t[2] and V.len(trim(t[2]), fs) end
    a = tf:match("translateX(%b())") if a then s.tx = V.len(trim(a:sub(2, -2)), fs) end
    a = tf:match("translateY(%b())") if a then s.ty = V.len(trim(a:sub(2, -2)), fs) end
  end
  if (s.tx or s.ty) and pos == "static" then s.pos = "relative" s.left, s.right, s.top, s.bottom = nil, nil, nil, nil end
  local ar = d["aspect-ratio"]
  if ar then
    local a, b = ar:match("([%d%.]+)%s*/%s*([%d%.]+)")
    a = tonumber(a or ar:match("[%d%.]+"))
    b = tonumber(b or 1)
    if a and b and a > 0 and b > 0 then s.ratio = a / b end
  end
  return s
end

-- ===== arvore de caixas =====
local function up(s) return (s:upper():gsub("[\224-\246\248-\254]", function(c) return string.char(c:byte() - 32) end)) end
local function low(s) return (s:lower():gsub("[\192-\214\216-\222]", function(c) return string.char(c:byte() + 32) end)) end
local REPL = {img = true, svg = true, video = true, canvas = true, iframe = true}
local ANON = {disp = "block", pos = "static", ws = "normal"}
local function anon(p, kids)
  local s = {}
  for k, v in pairs(typed({fs = p.s.fs})) do s[k] = v end
  s.disp, s.inner, s.out = "block", "block", "block"
  s.color, s.ta, s.ws, s.hid = p.s.color, p.s.ta, p.s.ws, p.s.hid
  return {s = s, kids = kids, link = p.link, ord = kids[1] and kids[1].ord or 0, anon = true}
end
local function copy(s) local t = {} for k, v in pairs(s) do t[k] = v end return t end
function M.build(root, bk, tk)
  tick = tk or tick
  local ord = 0
  local styles = {}
  -- um estilo tipado por estilo da cascata; quem for alterar faz copy() antes
  local function styleOf(d)
    local s = styles[d]
    if not s then s = typed(d) styles[d] = s end
    return s
  end
  local function kidsOf(n, d, vars, s, link, out)
    local sib = {}
    for _, c in ipairs(n.children) do if c.tag then sib[#sib + 1] = c c.sib = sib c.idx = #sib end end
    local item = 0
    for _, c in ipairs(n.children) do
      ord = ord + 1
      if ord % 60 == 0 then tick() end
      if c.text then
        local t = c.text
        if s.tt == "uppercase" then t = up(t) elseif s.tt == "lowercase" then t = low(t)
        elseif s.tt == "capitalize" then t = t:gsub("%f[%w\192-\255][%w\192-\255]", up) end
        out[#out + 1] = {text = t, s = s, link = link, ord = ord}
      elseif c.tag == "br" then out[#out + 1] = {br = true, s = s, ord = ord}
      else
        local cd, cv = C.compute(bk, c, d, vars)
        local dp = cd.display
        if dp == "contents" then kidsOf(c, cd, cv, styleOf(cd), link, out)
        elseif dp ~= "none" then
          local cs = styleOf(cd)
          if REPL[c.tag] or c.tag == "input" or c.tag == "select" then cs = copy(cs) end
          if not (cs.op == 0 or cs.gone) then
            local b = {n = c, s = cs, ord = ord, link = link, kids = {}}
            if c.tag == "a" and c.attrs.href then b.link = c.attrs.href end
            local at = c.attrs
            if REPL[c.tag] then
              b.repl = c.tag
              b.src = c.tag == "img" and (at["data-src"] or at.src) or c.tag == "video" and at.poster or nil
              if b.src and b.src:sub(1, 5) == "data:" then b.src = nil end
              b.svg = c.svg
              b.aw, b.ah = tonumber((at.width or ""):match("^%d+")), tonumber((at.height or ""):match("^%d+"))
              if c.tag == "svg" and not b.aw then
                local x, y = (at.viewbox or ""):match("([%d%.]+)[%s,]+([%d%.]+)%s*$")
                if tonumber(y) and tonumber(y) > 0 then b.ratio = x / y end
              end
              if c.tag == "video" or c.tag == "canvas" or c.tag == "iframe" then b.aw, b.ah = b.aw or 300, b.ah or 150 end
              b.alt = trim(at.alt or at["aria-label"] or c.tag == "svg" and #n.children == 1 and (n.attrs["aria-label"] or ""):match("^[^,]*") or "")
              if cs.disp == "inline" then cs.disp, cs.out, cs.inner = "inline-block", "atom", "block" end
            elseif c.tag == "input" or c.tag == "select" then
              local ty = at.type or "text"
              local txt
              if ty == "checkbox" or ty == "radio" then txt = at.checked and "x" or " "
              elseif ty == "submit" or ty == "button" or ty == "reset" then txt = at.value or "OK"
              elseif c.tag == "select" then
                for _, o in ipairs(c.children) do if o.tag == "option" and (not txt or o.attrs.selected) then txt = o.children[1] and o.children[1].text end end
                txt = trim(txt or "") .. " v"
              else txt = (at.value and at.value ~= "" and at.value) or at.placeholder or "" if not cs.w then cs.w = 160 end end
              cs.ws = "nowrap"
              if cs.disp == "inline" then cs.disp, cs.out = "inline-block", "atom" end
              b.kids[1] = {text = txt, s = cs, ord = ord, link = b.link}
            else kidsOf(c, cd, cv, cs, b.link, b.kids) end
            if cs.disp == "list-item" and cs.lst and cs.lst ~= "none" then
              item = item + 1
              local mk = cs.lst == "decimal" and (item .. ".") or (cs.lst == "circle" and "o" or "\7")
              b.mark = mk
            end
            if cs.disp == "inline" and c.tag == "a" and at.name and #b.kids == 0 then b = nil end
            out[#out + 1] = b
          end
        end
      end
    end
  end
  local base = {fs = 16, color = "#000"}
  local rs = typed({display = "block", fs = 16})
  local rb = {s = rs, kids = {}, ord = 0, root = true}
  kidsOf(root, base, {}, rs, nil, rb.kids)
  -- bloco dentro de inline vira bloco
  local function fix(b)
    if b.kids then
      for _, k in ipairs(b.kids) do fix(k) end
      if b.s.out == "inline" and not b.repl then
        for _, k in ipairs(b.kids) do
          if k.kids and k.s.out == "block" and not k.s.fl and k.s.pos ~= "absolute" and k.s.pos ~= "fixed" then b.s = copy(b.s) b.s.out = "block" b.s.inner = "block" break end
        end
      end
    end
  end
  fix(rb)
  return rb
end

-- ===== texto em linhas =====
local function isAbs(b) return b.s.pos == "absolute" or b.s.pos == "fixed" end
local function flatten(kids, out)
  for _, k in ipairs(kids) do
    local s = k.s
    if k.br then out[#out + 1] = {br = true}
    elseif k.text then
      local t, ws = k.text, s.ws
      if ws == "pre" or ws == "pre-wrap" or ws == "pre-line" or ws == "break-spaces" then
        local first = true
        for ln in (t:gsub("\r", ""):gsub("\t", "    ") .. "\n"):gmatch("(.-)\n") do
          if not first then out[#out + 1] = {br = true} end
          first = false
          if ws == "pre-line" then ln = ln:gsub("%s+", " ") end
          if ws == "pre" then if ln ~= "" then out[#out + 1] = {w = ln, b = k, nw = true} end
          else for sp, w in ln:gmatch("(%s*)(%S*)") do
            if sp ~= "" then out[#out + 1] = {w = sp, b = k, keep = true} end
            if w ~= "" then out[#out + 1] = {w = w, b = k} end
          end end
        end
      else
        local nw, p = ws == "nowrap", 1
        while true do
          local a, b = t:find("[^ \t\r\n\f]+", p)
          if (a or #t + 1) > p then out[#out + 1] = {sp = true, b = k, nw = nw} end
          if not a then break end
          local w = t:sub(a, b)
          out[#out + 1] = {w = w, b = k, nw = nw, c = s.fs >= 28 and V.bigWidth(w) or nil}
          p = b + 1
          if p > #t then break end
        end
      end
    elseif isAbs(k) then out[#out + 1] = {abs = k}
    elseif s.fl then out[#out + 1] = {fl = k}
    elseif s.out == "atom" then out[#out + 1] = {atom = k, nw = false}
    elseif s.out == "inline" then
      local l = (num(s.m4, 0) or 0) + (num(s.p4, 0) or 0)
      local r = (num(s.m2, 0) or 0) + (num(s.p2, 0) or 0)
      if s.pos == "relative" or s.bg then
        for _, q in ipairs(k.kids) do if q.text then q.s = setmetatable({}, {__index = q.s}) q.s.tbg = s.bg or q.s.tbg end end
      end
      if l >= 4 then out[#out + 1] = {pad = floor(l / CW + 0.5) * CW, b = k} end
      flatten(k.kids, out)
      if r >= 4 then out[#out + 1] = {pad = floor(r / CW + 0.5) * CW, b = k} end
    else out[#out + 1] = {atom = k} end
  end
  return out
end

local layout, minmax

-- ===== larguras naturais =====
local function edges(s, aw)
  local pt, pr, pb, pl = num(s.p1, aw) or 0, num(s.p2, aw) or 0, num(s.p3, aw) or 0, num(s.p4, aw) or 0
  return pt + s.b1, pr + s.b2, pb + s.b3, pl + s.b4
end
local function inlineMM(items)
  local mn, mx, cur, word = 0, 0, 0, 0
  local pend = 0
  for _, t in ipairs(items) do
    if t.br then mx = max(mx, cur) mn = max(mn, word) cur, word, pend = 0, 0, 0
    elseif t.sp then
      if cur > 0 then pend = CW end
      if not t.nw then mn = max(mn, word) word = 0 elseif word > 0 then word = word + CW end
    elseif t.w then
      local n = t.c or #t.w
      cur = cur + pend + n * CW
      pend = 0
      if t.nw then word = word + n * CW else word = word + (t.c or min(n, 24)) * CW end
    elseif t.pad then cur = cur + pend + t.pad pend = 0 word = word + t.pad
    elseif t.atom or t.fl then
      local b = t.atom or t.fl
      local a, z = minmax(b)
      local m = (num(b.s.m2, 0) or 0) + (num(b.s.m4, 0) or 0)
      cur = cur + pend + z + m
      pend = 0
      mn = max(mn, word, a + m)
      word = 0
    end
  end
  return max(mn, word), max(mx, cur)
end
local function flowKids(b)
  -- separa filhos em grupos: blocos e linhas
  if b.groups then return b.groups end
  local g, run = {}, nil
  for _, k in ipairs(b.kids) do
    if k.s.out == "block" and not k.text and not k.br and not (run and (k.s.fl or isAbs(k))) then
      run = nil
      g[#g + 1] = k
    else
      if not run then run = {inline = true, kids = {}} g[#g + 1] = run end
      run.kids[#run.kids + 1] = k
    end
  end
  for i = #g, 1, -1 do
    if g[i].inline then
      local blank = true
      for _, k in ipairs(g[i].kids) do
        if not (k.text and k.s.ws ~= "pre" and k.s.ws ~= "pre-wrap" and not k.text:find("[^ \t\r\n\f]")) then blank = false break end
      end
      if blank then table.remove(g, i) else g[i].items = flatten(g[i].kids, {}) end
    end
  end
  b.groups = g
  return g
end
-- filhos de flex/grid: texto solto vira caixa anonima
local function items(b)
  if b.items then return b.items end
  local t, run = {}, nil
  for _, k in ipairs(b.kids) do
    if k.text or k.br then
      if k.text and k.text:find("[^ \t\r\n\f]") or run then
        if not run then run = {} end
        run[#run + 1] = k
      end
    else
      if run then t[#t + 1] = anon(b, run) run = nil end
      t[#t + 1] = k
    end
  end
  if run then t[#t + 1] = anon(b, run) end
  b.abs = {}
  for i = #t, 1, -1 do if isAbs(t[i]) then table.insert(b.abs, 1, table.remove(t, i)) end end
  local sorted = false
  for i, k in ipairs(t) do k.pos0 = i if k.s.order ~= 0 then sorted = true end end
  if sorted then table.sort(t, function(x, y) if x.s.order ~= y.s.order then return x.s.order < y.s.order end return x.pos0 < y.pos0 end) end
  b.items = t
  return t
end
local function replSize(b, aw, ch)
  local s = b.s
  local ratio = s.ratio or (b.aw and b.ah and b.ah > 0 and b.aw / b.ah) or b.ratio
  local w, h = num(s.w, aw), num(s.h, ch)
  if not w and not h then
    w = b.aw or (b.repl == "svg" and 24) or min(#(b.alt or "") * CW + 16, 160)
    h = b.ah
  end
  if w and not h then h = ratio and w / ratio or b.ah or (b.repl == "svg" and w or 32)
  elseif h and not w then w = ratio and h * ratio or b.aw or h end
  local mw = num(s.maxw, aw)
  if mw and w > mw then if not num(s.h, ch) then h = h * mw / w end w = mw end
  local mh = num(s.maxh, ch)
  if mh and h > mh then h = mh end
  return max(w, num(s.minw, aw) or 0), max(h, num(s.minh, ch) or 0)
end
local tracks
function minmax(b)
  if b.mn then return b.mn, b.mx end
  local s = b.s
  local pt, pr, pb, pl = edges(s, 0)
  local e = pl + pr
  local mn, mx = 0, 0
  if b.repl then
    mn, mx = replSize(b, INF, nil)
    if type(s.w) == "function" or type(s.maxw) == "function" then mx = min(b.aw or 24, 288) mn = 0 end
    mx = max(mx, mn)
  elseif s.inner == "flex" then
    local its = items(b)
    local row = s.dir:sub(1, 3) == "row"
    for i, k in ipairs(its) do
      local a, z = minmax(k)
      local m = (num(k.s.m2, 0) or 0) + (num(k.s.m4, 0) or 0)
      a, z = a + m, z + m
      if row then
        local g = i > 1 and (num(s.gc, 0) or 0) or 0
        mx = mx + z + g
        if s.wrap and s.wrap ~= "nowrap" then mn = max(mn, a) else mn = mn + a + g end
      else mn, mx = max(mn, a), max(mx, z) end
    end
  elseif s.inner == "grid" then
    local t = s.gt and tracks(s.gt, 288, 0) or {{}}
    local a, z = 0, 0
    for _, k in ipairs(items(b)) do local x, y = minmax(k) a, z = max(a, x), max(z, y) end
    local g = (#t - 1) * (num(s.gc, 0) or 0)
    mn, mx = a * #t + g, z * #t + g
  elseif s.inner == "table" then
    local cols = M.columns(b)
    for _, c in ipairs(cols) do mn, mx = mn + c.mn, mx + c.mx end
  else
    for _, g in ipairs(flowKids(b)) do
      local a, z
      if g.inline then a, z = inlineMM(g.items)
      elseif isAbs(g) then a, z = 0, 0
      else
        a, z = minmax(g)
        local m = max(0, num(g.s.m2, 0) or 0) + max(0, num(g.s.m4, 0) or 0)
        a, z = a + m, z + m
      end
      mn, mx = max(mn, a), max(mx, z)
    end
  end
  if not b.repl then
    if type(s.w) == "number" then mn = s.border and s.w - e or s.w mx = mn end
    mn, mx = mn + e, max(mn, mx) + e
  end
  if type(s.maxw) == "number" then local q = s.maxw + (s.border and 0 or e) mn, mx = min(mn, q), min(mx, q) end
  if type(s.minw) == "number" then local q = s.minw + (s.border and 0 or e) mn, mx = max(mn, q), max(mx, q) end
  b.mn, b.mx = mn, mx
  return mn, mx
end

-- ===== floats =====
local function band(fc, y, h, x1, x2)
  local nxt
  for _, f in ipairs(fc) do
    if f.y < y + h and f.y + f.h > y then
      if f.left then x1 = max(x1, f.x + f.w) else x2 = min(x2, f.x) end
      if not nxt or f.y + f.h < nxt then nxt = f.y + f.h end
    end
  end
  return x1, x2, nxt
end
local function clearY(fc, y, side)
  for _, f in ipairs(fc) do
    if side == "both" or (side == "left") == f.left then y = max(y, f.y + f.h) end
  end
  return y
end
local function put(fr, f, x, y) fr.kids[#fr.kids + 1] = {f = f, x = x, y = y} end
local function margins(s, aw) return num(s.m1, aw) or 0, num(s.m2, aw) or 0, num(s.m3, aw) or 0, num(s.m4, aw) or 0 end
local function placeFloat(fr, k, fc, fx, fy, x1, x2, y)
  local mt, mr, mb, ml = margins(k.s, x2 - x1)
  local f = layout(k, x2 - x1, nil, nil, nil)
  local w, h = f.w + ml + mr, f.h + mt + mb
  local a, b, nxt
  while true do
    a, b, nxt = band(fc, fy + y, max(h, 1), fx + x1, fx + x2)
    if b - a >= w or not nxt then break end
    y = nxt - fy
  end
  local left = k.s.fl == "left"
  local x = left and a or b - w
  fc[#fc + 1] = {x = x, y = fy + y, w = w, h = h, left = left}
  put(fr, f, x - fx + ml, y + mt)
end

-- ===== linhas =====
local function inline(fr, its, x0, y0, cw, s, fc, fx, fy, b)
  local y, i, n = y0, 1, #its
  local ta = s.ta
  local runs = fr.runs
  local count = 0
  -- titulo grande so quando todas as palavras tem letra na fonte, cabem e nao viram um paredao
  local big, total = true, 0
  for _, t in ipairs(its) do
    if t.w and t.b.s.fs >= 28 then
      if not t.c or t.c * CW > cw then big = false break end
      total = total + (t.c + 1) * CW
    end
  end
  if total > 3 * cw then big = false end
  while i <= n do
    local x1, x2 = x0, x0 + cw
    if #fc > 0 then
      while true do
        local a, z, nxt = band(fc, fy + y, CH, fx + x0, fx + x0 + cw)
        x1, x2 = a - fx, z - fx
        if x2 - x1 >= 48 or not nxt then break end
        y = nxt - fy
      end
    end
    local wmax = x2 - x1 + 0.5
    local line, w, sp, lh, real, forced = {}, 0, nil, 0, false, false
    while i <= n do
      local t = its[i]
      if t.br then i = i + 1 forced = true lh = max(lh, CH) break
      elseif t.abs then fr.abs[#fr.abs + 1] = {b = t.abs, x = x1 + w, y = y} i = i + 1
      elseif t.fl then
        placeFloat(fr, t.fl, fc, fx, fy, x0, x0 + cw, y)
        i = i + 1
        local a, z = band(fc, fy + y, CH, fx + x0, fx + x0 + cw)
        x1, x2 = a - fx, z - fx
        wmax = x2 - x1 + 0.5
      elseif t.sp then if real then sp = t end i = i + 1
      else
        local tw, f
        local isBig
        if t.w then
          isBig = big and t.c
          tw = (isBig or #t.w) * CW
          -- palavra colada em outra ("foo<b>bar</b>,") quebra junto
          if not t.nw then
            local j, tot = i + 1, tw
            while its[j] and its[j].w and not its[j].keep do tot = tot + (big and its[j].c or #its[j].w) * CW j = j + 1 end
            if tot <= wmax and w + (sp and CW or 0) + tot > wmax and real and (sp or not (its[i - 1] and its[i - 1].w)) then break end
          end
        elseif t.pad then tw = t.pad
        else
          local mt, mr, mb, ml = margins(t.atom.s, cw)
          f = layout(t.atom, cw, nil, nil, nil)
          tw = f.w + ml + mr
          f = {f = f, ml = ml, mt = mt, h = f.h + mt + mb}
        end
        local lead = sp and CW or 0
        if real and w + lead + tw > wmax and not (t.w and t.nw and (sp == nil or sp.nw)) then
          if t.keep then i = i + 1 end
          break
        end
        if sp then line[#line + 1] = {x = w, w = " ", b = sp.b, big = big and sp.b.s.fs >= 28} w = w + CW sp = nil end
        if t.w and tw > wmax and not t.nw and not real then
          -- palavra maior que a linha: corta
          local c = max(1, floor((wmax - w) / CW))
          line[#line + 1] = {x = w, w = t.w:sub(1, c), b = t.b}
          its[i] = {w = t.w:sub(c + 1), b = t.b}
          t.cut = true
          w = w + c * CW
          lh = max(lh, CH)
          real = true
          break
        end
        line[#line + 1] = {x = w, w = t.w, b = t.b, f = f, pad = t.pad, big = isBig and true or false}
        w = w + tw
        lh = max(lh, f and f.h or isBig and 2 * CH or CH)
        real = true
        i = i + 1
      end
    end
    if real or forced then
      count = count + 1
      if not (s.clamp and count > s.clamp) then
        local off = 0
        if ta == "center" or ta == "-webkit-center" then off = max(0, (x2 - x1 - w) / 2)
        elseif ta == "right" or ta == "end" then off = max(0, x2 - x1 - w) end
        local prev
        for _, p in ipairs(line) do
          local px = x1 + off + p.x
          if p.f then put(fr, p.f.f, px + p.f.ml, y + p.f.mt + (lh - p.f.h) / 2) prev = nil
          elseif p.w then
            if prev and prev.b.s == p.b.s and prev.b.link == p.b.link and prev.big == p.big then prev.t = prev.t .. p.w
            else
              prev = {x = px, y = y + (lh - (p.big and 2 or 1) * CH) / 2, t = p.w, b = p.b, big = p.big}
              runs[#runs + 1] = prev
            end
          elseif p.pad and p.b.s.bg then runs[#runs + 1] = {x = px, y = y + (lh - CH) / 2, t = (" "):rep(p.pad / CW), b = {s = setmetatable({tbg = p.b.s.bg}, {__index = p.b.s}), link = p.b.link}} prev = nil end
        end
        y = y + lh
      end
    end
  end
  return y
end

-- ===== bloco =====
local function bfc(s) return s.clip or s.cfix or s.inner ~= "block" or s.disp == "flow-root" or s.disp == "inline-block" or s.fl or s.pos == "absolute" or s.pos == "fixed" end
local function blockFlow(fr, b, x0, y0, cw, ch, fc, fx, fy, top, bot)
  local cy, pm, first = y0, 0, true
  for _, k in ipairs(flowKids(b)) do
    tick(1)
    if k.inline then
      local y = cy + pm
      local e = inline(fr, k.items, x0, y, cw, b.s, fc, fx, fy, b)
      if e > y then cy, pm, first = e, 0, false end
    elseif isAbs(k) then fr.abs[#fr.abs + 1] = {b = k, x = x0, y = cy + pm}
    elseif k.s.fl then placeFloat(fr, k, fc, fx, fy, x0, x0 + cw, cy + pm)
    else
      local s = k.s
      local mt, mr, mb, ml = margins(s, cw)
      local y = cy + max(pm, mt)
      if mt < 0 then y = cy + pm + mt end
      if s.clear and s.clear ~= "none" and #fc > 0 then y = max(y, clearY(fc, fy + y, s.clear) - fy) end
      local f
      local x, aw = x0, cw
      if bfc(s) or k.repl then
        if #fc > 0 then
          local a, z, nxt = band(fc, fy + y, CH, fx + x0, fx + x0 + cw)
          local need = min(minmax(k), cw)
          while nxt and z - a < need do y = nxt - fy a, z, nxt = band(fc, fy + y, CH, fx + x0, fx + x0 + cw) end
          x, aw = a - fx, z - a
        end
        f = layout(k, aw, nil, nil, ch)
      else f = layout(k, cw, nil, nil, ch, fc, fx + x0 + ml, fy + y) end
      -- margem do primeiro filho sobe para o pai
      local lt = f.leakT or 0
      if lt > max(pm, mt) then y = y + lt - max(pm, mt) end
      if first and top and pm == 0 and mt >= 0 then fr.leakT = max(mt, lt) y = y0 end
      if f.w + ml + mr < aw - 0.5 or s.m4 == "auto" then
        local free = aw - f.w - ml - mr
        if s.m4 == "auto" and s.m2 == "auto" then ml = max(0, free / 2)
        elseif s.m4 == "auto" then ml = max(0, free)
        elseif b.s.ta == "-webkit-center" then ml = ml + max(0, free / 2) end
      end
      put(fr, f, x + ml, y)
      if f.h > 0 then
        cy, pm, first = y + f.h, max(mb, f.leakB or 0), false
        if mb < 0 then cy, pm = cy + mb, 0 end
      else pm = max(pm, mt, mb) end
    end
  end
  if bot then fr.leakB = pm else cy = cy + pm end
  return cy
end

-- ===== flex =====
local function clampW(s, w, aw, e)
  local mx, mn = num(s.maxw, aw), num(s.minw, aw)
  if mx then w = min(w, mx + (s.border and 0 or e)) end
  if mn then w = max(w, mn + (s.border and 0 or e)) end
  return w
end
local function spread(jc, free, n)
  if free <= 0 or not jc then
    if free < 0 and jc == "center" then return free / 2, 0 end
    return 0, 0
  end
  if jc == "center" or jc == "safe center" then return free / 2, 0
  elseif jc == "flex-end" or jc == "end" or jc == "right" then return free, 0
  elseif jc == "space-between" then return 0, n > 1 and free / (n - 1) or 0
  elseif jc == "space-around" then return free / n / 2, free / n
  elseif jc == "space-evenly" then return free / (n + 1), free / (n + 1) end
  return 0, 0
end
local function stretch(k, f, aw, w, h, ch)
  if f.h >= h - 0.5 then return f end
  if k.s.inner == "flex" or k.s.inner == "grid" or f.hasAbs then return layout(k, aw, w, h, ch) end
  local g = {}
  for a, v in pairs(f) do g[a] = v end
  g.h = h
  return g
end
local function flexRow(fr, b, x0, y0, cw, ch, hdef)
  local s = b.s
  local its = items(b)
  local gc, gr = num(s.gc, cw) or 0, num(s.gr, ch or 0) or 0
  local rev = s.dir == "row-reverse"
  local lines, cur, sum = {}, nil, 0
  for _, k in ipairs(its) do
    local ks = k.s
    local pt, pr, pb, pl = edges(ks, cw)
    local e = pl + pr
    local mt, mr, mb, ml = margins(ks, cw)
    local mn, mx = minmax(k)
    local base = ks.basis ~= "auto" and num(ks.basis, cw) or nil
    if base then base = base + (ks.border and 0 or e) base = max(base, e)
    else
      base = num(ks.w, cw)
      if base then base = base + (ks.border and 0 or e) elseif k.repl then base = replSize(k, cw, ch) else base = mx end
    end
    local lo = num(ks.minw, cw)
    if lo then lo = lo + (ks.border and 0 or e) elseif ks.clip then lo = e else lo = mn if type(ks.w) == "number" then lo = min(lo, base) end end
    local hi = num(ks.maxw, cw)
    hi = hi and hi + (ks.border and 0 or e) or INF
    lo = min(lo, hi)
    local it = {k = k, base = base, lo = lo, hi = max(hi, lo), m = ml + mr, ml = ml, mt = mt, mb = mb, mr = mr}
    it.w = max(it.lo, min(it.hi, base))
    local need = it.w + it.m
    if cur and s.wrap and s.wrap ~= "nowrap" and sum + gc + need > cw + 0.5 then cur = nil end
    if not cur then cur = {} lines[#lines + 1] = cur sum = need else sum = sum + gc + need end
    cur[#cur + 1] = it
  end
  local y = y0
  for li, line in ipairs(lines) do
    local n = #line
    local gaps = gc * (n - 1)
    local tot = gaps
    for _, it in ipairs(line) do tot = tot + it.w + it.m end
    local growing = tot < cw
    for _, it in ipairs(line) do
      local f = growing and it.k.s.grow or it.k.s.shrink
      it.fz = f == 0 or (growing and it.base > it.w) or (not growing and it.base < it.w)
    end
    for _ = 1, n + 1 do
      local used, fsum = gaps, 0
      for _, it in ipairs(line) do
        used = used + it.m + (it.fz and it.w or it.base)
        if not it.fz then fsum = fsum + (growing and it.k.s.grow or it.k.s.shrink * it.base) end
      end
      if fsum == 0 then break end
      local free = cw - used
      if growing and fsum < 1 then free = free * fsum end
      local vio, any = 0, false
      for _, it in ipairs(line) do
        if not it.fz then
          local t = it.base + free * (growing and it.k.s.grow or it.k.s.shrink * it.base) / fsum
          local c = max(it.lo, min(it.hi, t))
          it.w, it.v = c, c - t
          vio = vio + it.v
          any = true
        end
      end
      if not any then break end
      local done = true
      for _, it in ipairs(line) do
        if not it.fz then
          if math.abs(vio) < 0.01 or (vio > 0 and it.v > 0) or (vio < 0 and it.v < 0) then it.fz = true else done = false end
        end
      end
      if done then break end
    end
    local cross, used, autos = 0, gaps, 0
    for _, it in ipairs(line) do
      it.f = layout(it.k, cw, it.w, nil, hdef and ch or nil)
      cross = max(cross, it.f.h + it.mt + it.mb)
      used = used + it.w + it.m
      if it.k.s.m4 == "auto" then autos = autos + 1 end
      if it.k.s.m2 == "auto" then autos = autos + 1 end
    end
    if #lines == 1 and ch then cross = hdef and ch or max(cross, ch) end
    local free = cw - used
    local st, bt = spread(rev and (s.jc == "flex-end" and "flex-start" or s.jc or "flex-end") or s.jc, free, n)
    if rev and (not s.jc or s.jc == "flex-start" or s.jc == "normal") then st, bt = max(0, free), 0 end
    local am = autos > 0 and free > 0 and free / autos or 0
    if am > 0 then st, bt = 0, 0 end
    local x = x0 + st
    for q = 1, n do
      local it = line[rev and n - q + 1 or q]
      local ks = it.k.s
      local al = ks.as and ks.as ~= "auto" and ks.as or s.ai or "stretch"
      local f, yy = it.f, it.mt
      if ks.m1 == "auto" or ks.m3 == "auto" then
        local fr2 = cross - f.h - it.mt - it.mb
        yy = it.mt + (ks.m1 == "auto" and (ks.m3 == "auto" and fr2 / 2 or fr2) or 0)
      elseif al == "center" then yy = (cross - f.h - it.mt - it.mb) / 2 + it.mt
      elseif al == "flex-end" or al == "end" then yy = cross - f.h - it.mb
      elseif (al == "stretch" or al == "normal") and not num(ks.h, ch) and not it.k.repl then f = stretch(it.k, f, cw, it.w, cross - it.mt - it.mb, ch) end
      x = x + (ks.m4 == "auto" and am or 0) + it.ml
      put(fr, f, x, y + yy)
      x = x + it.w + it.mr + (ks.m2 == "auto" and am or 0) + gc + bt
    end
    y = y + cross + (li < #lines and gr or 0)
  end
  return y
end
local function flexCol(fr, b, x0, y0, cw, ch, hdef)
  local s = b.s
  local its = items(b)
  local gr = num(s.gr, ch or 0) or 0
  local tot, grow, autos, L = 0, 0, 0, {}
  for i, k in ipairs(its) do
    local ks = k.s
    local mt, mr, mb, ml = margins(ks, cw)
    local pt, pr, pb, pl = edges(ks, cw)
    local al = ks.as and ks.as ~= "auto" and ks.as or s.ai or "stretch"
    local w = num(ks.w, cw)
    if w then w = w + (ks.border and 0 or pl + pr)
    elseif k.repl then w = replSize(k, cw, ch)
    elseif (al == "stretch" or al == "normal") and ks.m4 ~= "auto" and ks.m2 ~= "auto" then w = cw - ml - mr
    else local mn, mx = minmax(k) w = min(mx, max(mn, cw - ml - mr)) w = min(w, max(cw - ml - mr, 8)) end
    w = clampW(ks, w, cw, pl + pr)
    local f = layout(k, cw, w, nil, hdef and ch or nil)
    local bs = ks.basis ~= "auto" and num(ks.basis, ch)
    if bs and bs > f.h then f = stretch(k, f, cw, w, bs, ch) end
    L[i] = {k = k, f = f, w = w, mt = mt, mb = mb, ml = ml, mr = mr, al = al}
    tot = tot + f.h + mt + mb + (i > 1 and gr or 0)
    grow = grow + ks.grow
    if ks.m1 == "auto" then autos = autos + 1 end
    if ks.m3 == "auto" then autos = autos + 1 end
  end
  local free = ch and ch - tot or 0
  if free > 0 and grow > 0 then
    for _, it in ipairs(L) do
      if it.k.s.grow > 0 then it.f = stretch(it.k, it.f, cw, it.w, it.f.h + free * it.k.s.grow / max(1, grow), ch) end
    end
    free = grow < 1 and free * (1 - grow) or 0
  end
  local am = autos > 0 and free > 0 and free / autos or 0
  local st, bt = 0, 0
  if am == 0 and free > 0 then st, bt = spread(s.jc, free, #L) end
  local y = y0 + st
  local rev = s.dir == "column-reverse"
  for q = 1, #L do
    local it = L[rev and #L - q + 1 or q]
    local ks = it.k.s
    local fx = cw - it.f.w - it.ml - it.mr
    local x = it.ml
    if ks.m4 == "auto" then x = ks.m2 == "auto" and max(0, fx / 2) or max(0, fx) - it.mr
    elseif it.al == "center" then x = fx / 2 + it.ml
    elseif it.al == "flex-end" or it.al == "end" then x = fx + it.ml end
    y = y + it.mt + (ks.m1 == "auto" and am or 0)
    put(fr, it.f, x0 + x, y)
    y = y + it.f.h + it.mb + (ks.m3 == "auto" and am or 0) + (q < #L and gr + bt or 0)
  end
  return y
end

-- ===== grid =====
function tracks(t, cw, gap)
  t = t:gsub("%[[^%]]*%]", " ")
  local out = {}
  local function one(x)
    local a, z = x:match("^minmax%((.+),%s*([^,]+)%)$")
    if a then
      local fr = z:match("^([%d%.]+)fr$")
      if fr then return {fr = tonumber(fr), mn = num(V.len(trim(a)), cw)} end
      local m, w = num(V.len(trim(a)), cw), num(V.len(trim(z)), cw)
      return {mn = m or 0, w = w and max(w, m or 0), auto = not w}
    end
    local fr = x:match("^([%d%.]+)fr$")
    if fr then return {fr = tonumber(fr), content = true} end
    local w = num(V.len(x), cw)
    if w then return {w = w} end
    return {auto = true, fit = x ~= "auto"}
  end
  for _, x in ipairs(split(t, " ")) do
    x = trim(x)
    local n, r = x:match("^repeat%(%s*([^,]+),%s*(.+)%)$")
    if n then
      local u = split(r, " ")
      if tonumber(n) then for _ = 1, min(tonumber(n), 60) do for _, q in ipairs(u) do out[#out + 1] = one(q) end end
      else
        local q = one(u[1])
        local m = max(q.w or q.mn or 100, 8)
        for _ = 1, max(1, floor((cw + gap) / (m + gap))) do
          local c = {}
          for a, v in pairs(q) do c[a] = v end
          c.fit0 = n:find("fit") and true
          out[#out + 1] = c
        end
      end
    elseif x ~= "" and x ~= "subgrid" then out[#out + 1] = one(x) end
  end
  if #out == 0 then out[1] = {fr = 1} end
  return out
end
local function lineNo(v, n)
  if not v or v == "auto" then return nil end
  local sp = v:match("^span%s+(%d+)")
  if sp then return nil, tonumber(sp) end
  local k = tonumber(v)
  if k and k < 0 then k = n + 2 + k end
  return k and max(1, k)
end
local function grid(fr, b, x0, y0, cw, ch, hdef)
  local s = b.s
  local gc, gr = num(s.gc, cw) or 0, num(s.gr, ch or 0) or 0
  local its = items(b)
  local flowCol = s.flow and s.flow:find("column")
  local tr
  if s.gt then tr = tracks(s.gt, cw, gc)
  elseif flowCol then tr = {} for i = 1, max(1, #its) do tr[i] = {auto = true} end
  else tr = {{fr = 1}} end
  -- lugares
  local n, occ, cells, rmax = #tr, {}, {}, 0
  local cr, cc = 1, 1
  for _, k in ipairs(its) do
    local ks = k.s
    local a, sa = lineNo(ks.c1, n)
    local z, sz = lineNo(ks.c2, n)
    local span = sa or sz or (a and z and max(1, z - a)) or 1
    if z and not a then a = max(1, z - span) end
    local r, ra = lineNo(ks.r1, 1)
    local r2, rb = lineNo(ks.r2, 1)
    local rs = ra or rb or (r and r2 and max(1, r2 - r)) or 1
    if a and a + span - 1 > n then
      while n < min(a + span - 1, 24) do n = n + 1 tr[n] = {auto = true} end
    end
    span = min(span, n)
    local function free(rr, c)
      if c + span - 1 > n then return false end
      for y = rr, rr + rs - 1 do for x = c, c + span - 1 do if occ[y * 64 + x] then return false end end end
      return true
    end
    local R, Cc
    if r and a then R, Cc = r, min(a, n)
    elseif r then R = r Cc = 1 while Cc <= n and not free(R, Cc) do Cc = Cc + 1 end if Cc > n then Cc = 1 end
    elseif a then
      R = cr
      if a < cc then R = R + 1 end
      while not free(R, a) and R < 5000 do R = R + 1 end
      Cc = a
      cr, cc = R, a + span
    else
      R, Cc = cr, cc
      while not free(R, Cc) and R < 5000 do Cc = Cc + 1 if Cc + span - 1 > n then R = R + 1 Cc = 1 end end
      cr, cc = R, Cc + span
    end
    for y = R, R + rs - 1 do for x = Cc, Cc + span - 1 do occ[y * 64 + x] = true end end
    cells[#cells + 1] = {k = k, r = R, c = Cc, cs = span, rs = rs}
    rmax = max(rmax, R + rs - 1)
  end
  -- auto-fit: colunas vazias somem
  local usedN = 0
  for _, c in ipairs(cells) do usedN = max(usedN, c.c + c.cs - 1) end
  if tr[1].fit0 and usedN > 0 and usedN < n then n = usedN end
  -- larguras
  local left, frs = cw - gc * (n - 1), 0
  local autoN = 0
  for i = 1, n do
    local t = tr[i]
    t.size = t.w or 0
    if t.auto or (t.fr and t.content) then
      local mn, mx = 0, 0
      for _, c in ipairs(cells) do
        if c.c == i and c.cs == 1 then
          local a, z = minmax(c.k)
          local m = (num(c.k.s.m2, 0) or 0) + (num(c.k.s.m4, 0) or 0)
          if c.k.s.clip then a = 0 end
          mn, mx = max(mn, a + m), max(mx, z + m)
        end
      end
      t.lo, t.hi = max(mn, t.mn or 0), max(mx, t.mn or 0)
    end
    if t.fr then frs = frs + t.fr t.lo = max(t.lo or 0, t.mn or 0)
    elseif t.auto then autoN = autoN + 1 t.size = t.hi end
    left = left - t.size
  end
  if autoN > 0 and left < 0 then
    -- encolhe as automaticas ate o minimo
    local room = 0
    for i = 1, n do if tr[i].auto and not tr[i].fr then room = room + tr[i].hi - tr[i].lo end end
    local k = room > 0 and min(1, -left / room) or 0
    for i = 1, n do local t = tr[i] if t.auto and not t.fr then local d = (t.hi - t.lo) * k t.size = t.size - d left = left + d end end
  end
  if frs > 0 then
    local space, f2 = max(0, left), frs
    for _ = 1, n do
      local again = false
      for i = 1, n do
        local t = tr[i]
        if t.fr and not t.fx and t.lo > space * t.fr / max(f2, 1) then t.fx = true t.size = t.lo space = max(0, space - t.lo) f2 = f2 - t.fr again = true end
      end
      if not again then break end
    end
    for i = 1, n do local t = tr[i] if t.fr and not t.fx then t.size = space * t.fr / max(f2, 1) end end
  elseif autoN > 0 and left > 0 and (not s.jc or s.jc == "normal" or s.jc == "stretch") then
    for i = 1, n do if tr[i].auto then tr[i].size = tr[i].size + left / autoN end end
    left = 0
  end
  local st, bt = 0, 0
  if frs == 0 and left > 0 then st, bt = spread(s.jc, left, n) end
  local cx, x = {}, x0 + st
  for i = 1, n do cx[i] = x x = x + tr[i].size + gc + bt end
  -- alturas
  local rh = {}
  for i = 1, rmax do rh[i] = 0 end
  for _, c in ipairs(cells) do
    c.c = min(c.c, n)
    c.cs = min(c.cs, n - c.c + 1)
    local w = cx[c.c + c.cs - 1] + tr[c.c + c.cs - 1].size - cx[c.c]
    local ks = c.k.s
    local mt, mr, mb, ml = margins(ks, w)
    local pt, pr, pb, pl = edges(ks, w)
    local js = ks.js and ks.js ~= "auto" and ks.js or s.ji or "stretch"
    local iw = num(ks.w, w)
    local auto = ks.m4 == "auto" or ks.m2 == "auto"
    if iw then iw = iw + (ks.border and 0 or pl + pr)
    elseif c.k.repl then iw = replSize(c.k, w, nil)
    elseif (js == "stretch" or js == "normal") and not auto then iw = w - ml - mr
    else local mn, mx = minmax(c.k) iw = min(mx, max(mn, w - ml - mr)) end
    iw = clampW(ks, iw, w, pl + pr)
    c.w, c.iw, c.mt, c.mb, c.ml = w, iw, mt, mb, ml
    local fw = w - iw - ml - mr
    if auto then c.ml = ks.m4 == "auto" and (ks.m2 == "auto" and max(0, fw / 2) or max(0, fw)) or ml
    elseif js == "center" then c.ml = ml + fw / 2 elseif js == "end" or js == "flex-end" then c.ml = ml + fw end
    c.f = layout(c.k, w, iw, nil, nil)
    if c.rs == 1 then rh[c.r] = max(rh[c.r], c.f.h + mt + mb) end
  end
  for _, c in ipairs(cells) do
    if c.rs > 1 then
      local h = gr * (c.rs - 1)
      for i = c.r, c.r + c.rs - 1 do h = h + rh[i] end
      local d = c.f.h + c.mt + c.mb - h
      if d > 0 then for i = c.r, c.r + c.rs - 1 do rh[i] = rh[i] + d / c.rs end end
    end
  end
  local tot = gr * max(0, rmax - 1)
  for i = 1, rmax do tot = tot + rh[i] end
  if ch and ch > tot and rmax > 0 then for i = 1, rmax do rh[i] = rh[i] + (ch - tot) / rmax end end
  local ry, y = {}, y0
  for i = 1, rmax do ry[i] = y y = y + rh[i] + gr end
  for _, c in ipairs(cells) do
    local h = ry[c.r + c.rs - 1] + rh[c.r + c.rs - 1] - ry[c.r]
    local ks = c.k.s
    local al = ks.as and ks.as ~= "auto" and ks.as or s.ai or "stretch"
    local f, yy = c.f, c.mt
    if al == "center" then yy = (h - f.h - c.mt - c.mb) / 2 + c.mt
    elseif al == "end" or al == "flex-end" then yy = h - f.h - c.mb
    elseif (al == "stretch" or al == "normal") and not num(ks.h) and not c.k.repl then f = stretch(c.k, f, c.w, c.iw, h - c.mt - c.mb, nil) end
    put(fr, f, cx[c.c] + c.ml, ry[c.r] + yy)
  end
  return rmax > 0 and y - gr or y0
end

-- ===== tabela =====
local function rows(b)
  if b.rows then return b.rows, b.extra end
  local r, extra = {}, {}
  local function scan(k)
    for _, c in ipairs(k.kids) do
      if c.kids then
        local d = c.s.disp
        if d == "table-row" then
          local cells = {}
          for _, q in ipairs(c.kids) do if q.kids and not isAbs(q) then cells[#cells + 1] = q end end
          r[#r + 1] = {b = c, cells = cells}
        elseif d == "table-row-group" or d == "table-header-group" or d == "table-footer-group" then scan(c)
        else extra[#extra + 1] = c end
      end
    end
  end
  scan(b)
  -- colunas de cada celula, com colspan e rowspan
  local occ = {}
  for y, row in ipairs(r) do
    local x = 1
    for _, c in ipairs(row.cells) do
      while occ[y * 1000 + x] do x = x + 1 end
      local at = c.n and c.n.attrs or {}
      c.col, c.cs, c.rs = x, max(1, min(100, tonumber(at.colspan) or 1)), max(1, min(#r - y + 1, tonumber(at.rowspan) or 1))
      for yy = y, y + c.rs - 1 do for xx = x, x + c.cs - 1 do occ[yy * 1000 + xx] = true end end
      x = x + c.cs
    end
  end
  b.rows, b.extra = r, extra
  return r, extra
end
function M.columns(b)
  local cols = {}
  local r = rows(b)
  local function col(i) if not cols[i] then cols[i] = {mn = 0, mx = 0} end return cols[i] end
  for pass = 1, 2 do
    for _, row in ipairs(r) do for _, c in ipairs(row.cells) do
      local mn, mx = minmax(c)
      if pass == 1 and c.cs == 1 then
        local q = col(c.col)
        q.mn, q.mx = max(q.mn, mn), max(q.mx, mx)
        if type(c.s.w) == "function" then q.pc = c.s.w end
      elseif pass == 2 and c.cs > 1 then
        local a, z = 0, 0
        for i = c.col, c.col + c.cs - 1 do a, z = a + col(i).mn, z + col(i).mx end
        for i = c.col, c.col + c.cs - 1 do cols[i].mn = cols[i].mn + max(0, mn - a) / c.cs cols[i].mx = max(cols[i].mn, cols[i].mx + max(0, mx - z) / c.cs) end
      end
    end end
  end
  for i = 1, #cols do cols[i] = col(i) end
  return cols
end
local function tableFlow(fr, b, x0, y0, cw)
  local r, extra = rows(b)
  local y = y0
  for _, c in ipairs(extra) do
    local f = layout(c, cw)
    put(fr, f, x0, y)
    y = y + f.h
  end
  local cols = M.columns(b)
  local n = #cols
  if n == 0 then return y end
  local mn, mx = 0, 0
  for _, c in ipairs(cols) do mn, mx = mn + c.mn, mx + c.mx end
  for _, c in ipairs(cols) do
    if mx <= cw then c.w = c.mx + (cw - mx) * (mx > 0 and c.mx / mx or 1 / n)
    elseif mn <= cw then c.w = c.mn + (cw - mn) * (mx > mn and (c.mx - c.mn) / (mx - mn) or 0)
    else c.w = c.mn end
  end
  -- alinha nas letras para as colunas nao encavalarem
  local cx, x = {}, x0
  for i, c in ipairs(cols) do cx[i] = x x = x + c.w end
  cx[n + 1] = x
  local ry, rh = {}, {}
  for i = 1, #r do rh[i] = 0 end
  for i, row in ipairs(r) do
    for _, c in ipairs(row.cells) do
      local w = cx[min(n, c.col + c.cs - 1) + 1] - cx[min(n, c.col)]
      c.f = layout(c, w, w)
      if c.rs == 1 then rh[i] = max(rh[i], c.f.h) end
    end
  end
  for i, row in ipairs(r) do for _, c in ipairs(row.cells) do if c.rs > 1 then
    local h = 0
    for q = i, i + c.rs - 1 do h = h + rh[q] end
    if c.f.h > h then rh[i + c.rs - 1] = rh[i + c.rs - 1] + c.f.h - h end
  end end end
  for i, row in ipairs(r) do
    ry[i] = y
    -- fundo da linha
    if row.b.s.bg or row.b.s.b3 > 0 or row.b.s.b1 > 0 then put(fr, {b = row.b, w = x - x0, h = rh[i], kids = {}, runs = {}, abs = {}}, x0, y) end
    y = y + rh[i]
  end
  ry[#r + 1] = y
  for i, row in ipairs(r) do for _, c in ipairs(row.cells) do
    local h = ry[i + c.rs] - ry[i]
    local f = c.f
    if f.h < h then
      local g = {}
      for a, v in pairs(f) do g[a] = v end
      local va = c.s.va or c.n and c.n.attrs.valign or "middle"
      local d = va == "middle" and (h - f.h) / 2 or va == "bottom" and h - f.h or 0
      if d > 0 then
        g.kids, g.runs = {}, {}
        for q, k in ipairs(f.kids) do g.kids[q] = {f = k.f, x = k.x, y = k.y + d} end
        for q, k in ipairs(f.runs) do g.runs[q] = {x = k.x, y = k.y + d, t = k.t, b = k.b, big = k.big} end
      end
      g.h = h
      f = g
    end
    put(fr, f, cx[min(n, c.col)], ry[i])
  end end
  return y
end

-- ===== posicionados =====
local function resolveAbs(fr, root)
  local list = {}
  local function walk(f, x, y, inside)
    for _, a in ipairs(f.abs) do
      local fixed = a.b.s.pos == "fixed"
      if fixed == (root and fixed or false) and (fixed or not inside) then
        list[#list + 1] = {b = a.b, x = x + a.x, y = y + a.y}
      end
    end
    for _, k in ipairs(f.kids) do
      if k.f.hasAbs and (root or k.f.b.s.pos == "static") then walk(k.f, x + k.x, y + k.y, inside or k.f.b.s.pos ~= "static") end
    end
  end
  walk(fr, 0, 0, false)
  local s = fr.b.s
  for _, a in ipairs(list) do
    local ks = a.b.s
    local cw, ch = fr.w - s.b2 - s.b4, fr.h - s.b1 - s.b3
    if ks.pos == "fixed" then cw, ch = V.vw, V.vh end
    local mt, mr, mb, ml = margins(ks, cw)
    local pt, pr, pb, pl = edges(ks, cw)
    local L, R, T, B = num(ks.left, cw), num(ks.right, cw), num(ks.top, ch), num(ks.bottom, ch)
    local w = num(ks.w, cw)
    if w then w = w + (ks.border and 0 or pl + pr)
    elseif a.b.repl then w = replSize(a.b, cw, ch)
    elseif L and R then w = cw - L - R - ml - mr
    else local mn, mx = minmax(a.b) w = min(mx, max(mn, cw - (L or R or 0) - ml - mr)) end
    w = clampW(ks, max(w, 0), cw, pl + pr)
    local h
    if not num(ks.h, ch) and T and B and not a.b.repl then h = max(0, ch - T - B - mt - mb) end
    local f = layout(a.b, cw, w, h, ch)
    local x, y
    if L then
      x = L + ml
      if R and ks.m4 == "auto" and ks.m2 == "auto" then x = L + max(0, (cw - L - R - f.w) / 2) end
    elseif R then x = cw - R - f.w - mr else x = a.x - s.b4 + ml end
    if T then y = T + mt elseif B then y = ch - B - f.h - mb else y = a.y - s.b1 + mt end
    put(fr, f, x + s.b4, y + s.b1)
  end
end

-- ===== entrada =====
-- aw: largura do bloco pai; fw/fh: tamanho imposto (borda inclusa); ch: altura definida do pai
function layout(b, aw, fw, fh, ch, fc, fx, fy)
  tick(1)
  local own = not fc
  local key
  if own or #fc == 0 then
    key = floor(aw * 8) .. "|" .. (fw and floor(fw * 8) or "") .. "|" .. (fh and floor(fh * 8) or "") .. "|" .. (ch and floor(ch) or "")
    local c = b.cache and b.cache[key]
    if c and (own or not c.floats) then return c end
  end
  local s = b.s
  local pt, pr, pb, pl = edges(s, aw)
  local ex, ey = pl + pr, pt + pb
  local w, h = fw, fh
  if b.repl then
    local rw, rh = replSize(b, aw, ch)
    w, h = w or rw, h or rh
    if fw and not fh and not num(s.h, ch) and rw > 0 then h = rh * min(1, w / rw) if s.ratio then h = w / s.ratio end end
  end
  if not w then
    w = num(s.w, aw)
    if w then w = w + (s.border and 0 or ex)
    elseif s.out == "atom" or s.fl or s.pos == "absolute" or s.pos == "fixed" or s.inner == "table" or s.w == nil and s.fitw then
      local mn, mx = minmax(b)
      w = min(mx, max(mn, aw - (num(s.m2, aw) or 0) - (num(s.m4, aw) or 0)))
    else w = aw - (num(s.m2, aw) or 0) - (num(s.m4, aw) or 0) end
    w = clampW(s, w, aw, ex)
  end
  w = max(w, 0)
  if not h then
    h = num(s.h, ch)
    if h then h = h + (s.border and 0 or ey) elseif s.ratio then h = w / s.ratio b.softh = true end
  end
  local mnh, mxh = num(s.minh, ch), num(s.maxh, ch)
  if mnh then mnh = mnh + (s.border and 0 or ey) end
  if mxh then mxh = mxh + (s.border and 0 or ey) end
  if h then
    if mxh then h = min(h, mxh) end
    if mnh then h = max(h, mnh) end
  end
  local fr = {b = b, w = w, kids = {}, runs = {}, abs = {}}
  local cw = max(0, w - ex)
  local ih = h and max(0, h - ey) or nil        -- altura interna definida
  local soft = ih or (mnh and max(0, mnh - ey)) -- vale para crescer/centralizar
  local y = pt
  if not b.repl then
    if s.inner == "flex" then
      if s.dir:sub(1, 3) == "row" then y = flexRow(fr, b, pl, pt, cw, soft, ih ~= nil) else y = flexCol(fr, b, pl, pt, cw, soft, ih ~= nil) end
    elseif s.inner == "grid" then y = grid(fr, b, pl, pt, cw, soft, ih ~= nil)
    elseif s.inner == "table" then y = tableFlow(fr, b, pl, pt, cw)
    else
      local isB = own or bfc(s)
      local f2, ox, oy = fc, fx, fy
      if isB then f2, ox, oy = {}, 0, 0 end
      local n0 = #f2
      y = blockFlow(fr, b, pl, pt, cw, ih, f2, ox, oy, not isB and pt == 0, not isB and pb == 0 and not h)
      if isB then for _, f in ipairs(f2) do y = max(y, f.y + f.h) end elseif #f2 > n0 then fr.floats = true end
    end
    if b.items then for _, a in ipairs(b.abs) do fr.abs[#fr.abs + 1] = {b = a, x = pl, y = pt} end end
  end
  local natural = y + pb
  if not h or (b.softh and not fh and natural > h) then h = natural if mxh then h = min(h, mxh) end if mnh then h = max(h, mnh) end end
  if s.clip and fr.leakB then fr.leakB = nil end
  fr.h = max(0, h)
  if b.mark then fr.mark = b.mark fr.runs[#fr.runs + 1] = {x = pl - (#b.mark + 1) * CW, y = fr.runs[1] and fr.runs[1].y or pt, t = b.mark, b = b} end
  fr.hasAbs = #fr.abs > 0
  if not fr.hasAbs then for _, k in ipairs(fr.kids) do if k.f.hasAbs then fr.hasAbs = true break end end end
  if fr.hasAbs and (s.pos ~= "static" or b.root) then
    resolveAbs(fr, b.root)
  end
  if key then b.cache = b.cache or {} b.cache[key] = fr end
  return fr
end
function M.run(rb, w, tk)
  tick = tk or tick
  rb.cache = nil
  return layout(rb, w, w, nil, V.vh)
end
return M
end
