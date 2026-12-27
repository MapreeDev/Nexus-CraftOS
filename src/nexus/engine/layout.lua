-- layout: styles -> box tree -> fragments with position in px (1 letter = 8x12 px)
return function(V, C)
local t = assert(loadfile((NEXUS_DIR or "/nexus") .. "/i18n.lua", nil, _ENV))(NEXUS_DIR or "/nexus").t
local M = {}
local CW, CH = 8, 12 -- CSS px per letter; they change with zoom
-- heading in blocks (2 or 3 rows): the size on screen counts; plain text never does, not even with zoom
-- from 24px up only a heading counts: 24px body text (TodoMVC items) stays plain.
-- false, never nil: with nil the text runs took about a fifth more memory
local function level(s)
  local px = s.fs >= 20 and s.fs * V.zoom or 0
  return px >= 40 and 3 or (px >= 28 or s.title and px >= 24) and 2 or false
end
local max, min, floor, ceil = math.max, math.min, math.floor, math.ceil
local split, trim = V.split, V.trim
local tick = function() end
local INF = 1e7

-- ===== style with types =====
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
-- line-height in px; a bare number (or a calc without units) is a multiple of the letter
local function lineHeight(v, fs)
  if not v or v == "normal" then return nil end
  local pc = v:match("^([%d%.]+)%%$")
  local n = pc and pc / 100 or V.len(v, fs)
  if type(n) ~= "number" then return nil end
  return n < 5 and n * fs or n
end
-- colour of the focus outline: outline, or a box-shadow that draws only around it
local function ring(d, ink)
  local o = d["outline-style"]
  if o and o ~= "none" then
    local c = d["outline-color"] and V.color(d["outline-color"])
    return type(c) == "table" and c or ink
  end
  for _, layer in ipairs(d["box-shadow"] and split(d["box-shadow"], ",") or {}) do
    local c, len, inset = ink, {}, false
    for _, t in ipairs(split(trim(layer), " ")) do
      if t == "inset" then inset = true
      elseif t:find("^[%-%.%d]") or t:find("^calc%(") then len[#len + 1] = num(V.len(t, d.fs), 0) or 0
      else c = V.color(t) or c end
    end
    local x, y, blur, spread = len[1], len[2], len[3] or 0, len[4] or 0
    if not inset and x == 0 and y == 0 and blur + spread > 0 and type(c) == "table" and c[4] > 0 then return c end
  end
end
local function typed(d)
  local fs = d.fs
  local function L(p) local v = d[p] return v and V.len(v, fs) or nil end
  local disp = d.display or "inline"
  local pos = d.position or "static"
  local sticky = pos == "sticky"
  if sticky then pos = "relative" end
  local s = {disp = disp, pos = pos, fl = d.float, clear = d.clear, w = L("width"), h = L("height"), fs = fs,
    minw = L("min-width"), maxw = L("max-width"), minh = L("min-height"), maxh = L("max-height"),
    lh = lineHeight(d["line-height"], fs), border = d["box-sizing"] == "border-box", ws = d["white-space"] or "normal", ta = d["text-align"], tt = d["text-transform"],
    lst = d["list-style-type"], top = L("top"), right = L("right"), bottom = L("bottom"), left = L("left"), z = tonumber(d["z-index"]),
    dir = d["flex-direction"] or "row", wrap = d["flex-wrap"], jc = d["justify-content"], ai = d["align-items"], as = d["align-self"],
    ji = d["justify-items"], js = d["justify-self"], grow = tonumber(d["flex-grow"]) or 0, shrink = tonumber(d["flex-shrink"]) or 1,
    basis = L("flex-basis"), order = tonumber(d.order) or 0, gr = L("row-gap") or 0, gc = L("column-gap") or 0,
    gt = d["grid-template-columns"], c1 = d["grid-column-start"], c2 = d["grid-column-end"], r1 = d["grid-row-start"], r2 = d["grid-row-end"],
    flow = d["grid-auto-flow"], fit = d["object-fit"], va = d["vertical-align"], op = tonumber(d.opacity) or (d.opacity and num(V.len(d.opacity), 1)) or 1,
    hid = d.visibility == "hidden" or d.visibility == "collapse", clamp = tonumber(d["-webkit-line-clamp"]), cfix = d["-ee-clearfix"]}
  if s.gt == "none" then s.gt = nil end
  -- sticky stays in place: the offsets only apply when scrolling
  if sticky then s.top, s.right, s.bottom, s.left = nil, nil, nil, nil end
  s.wk = d.width and d.width:match("(%a+)%-content")
  s.rtl = d.direction == "rtl"
  if s.rtl and (not s.ta or s.ta == "start") then s.ta = "right" end
  s.areas, s.gt_r, s.gar, s.ac = d["grid-template-areas"], d["grid-template-rows"], d["grid-auto-rows"], d["align-content"]
  if s.gt_r == "none" then s.gt_r = nil end
  if s.areas == "none" then s.areas = nil end
  local cc, cwd = tonumber(d["column-count"]), L("column-width")
  if cc or cwd then s.ncol, s.colw, s.colgap = cc, cwd, d["column-gap"] and L("column-gap") or fs end
  s.fixed = d["table-layout"] == "fixed"
  if d["border-collapse"] == "collapse" then s.collapse = true
  elseif d["border-spacing"] then
    local t = split(d["border-spacing"], " ")
    s.sx = num(V.len(t[1], fs), 0) or 0
    s.sy = t[2] and num(V.len(t[2], fs), 0) or s.sx
  end
  if pos == "absolute" or pos == "fixed" then s.fl = nil end
  if s.fl == "none" then s.fl = nil end
  if s.fl == "inline-start" then s.fl = "left" elseif s.fl == "inline-end" then s.fl = "right" end
  s.inner = INNER[disp] or disp
  s.out = disp == "inline" and "inline" or ATOM[disp] and "atom" or "block"
  if s.fl or pos == "absolute" or pos == "fixed" then s.out = "block" end
  local ox, oy = d["overflow-x"], d["overflow-y"]
  s.clip = (ox and ox ~= "visible") or (oy and oy ~= "visible") or false
  s.scroll = oy == "auto" or oy == "scroll"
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
  s.ring, s.deco = ring(d, s.color), (d["text-decoration-line"] or ""):find("underline", 1, true) ~= nil
  local bg = d["background-color"] and V.color(d["background-color"])
  if bg == "current" then bg = s.color end
  if bg and bg[4] > 0 then s.bg = bg end
  local bi = d["background-image"]
  if bi and bi ~= "none" then
    s.grad = V.gradient(bi)
    local u = bi:match('url%(%s*"(.-)"%s*%)') or bi:match("url%(%s*'(.-)'%s*%)") or bi:match("url%(%s*(.-)%s*%)")
    if u and u ~= "" then
      -- fake box that the image loader takes for a photo
      local im = {src = u, n = {attrs = {width = "1", nxratio = 1}}, alt = "", s = {color = s.color, fit = "contain"}}
      if u:sub(1, 5) == "data:" then im.src, im.svg = nil, V.dataSvg(u) end
      local size = split(trim(d["background-size"] or "auto"), " ")
      if size[1] == "cover" then im.s.fit = "cover"
      elseif size[1] ~= "contain" and size[1] ~= "auto" then
        im.bw = V.len(size[1], fs)
        im.bh = size[2] and size[2] ~= "auto" and V.len(size[2], fs) or nil
      elseif size[1] == "auto" then im.natural = true end
      -- position as a fraction of the leftover space, plus an offset in px
      im.pos = {0, 0, 0, 0}
      local axis = 1
      for _, t in ipairs(split(trim(d["background-position"] or "0% 0%"), " ")) do
        local k = ({left = 0, top = 0, right = 1, bottom = 1, center = 0.5})[t]
        if k then
          local at = (t == "top" or t == "bottom") and 2 or (t == "left" or t == "right") and 1 or axis
          im.pos[at], axis = k, at == 1 and 2 or at + 1
          if t == "center" and at == 1 then im.pos[2] = 0.5 end
        elseif axis <= 2 then
          local pc = t:match("^(-?[%d%.]+)%%$")
          if pc then im.pos[axis] = tonumber(pc) / 100 else im.pos[axis + 2] = tonumber((t:match("^-?[%d%.]+"))) or 0 im.pos[axis] = 0 end
          axis = axis + 1
        end
      end
      if #split(trim(d["background-position"] or "0 0"), " ") == 1 and not ({top = 1, bottom = 1})[d["background-position"]] then im.pos[2], im.pos[4] = 0.5, 0 end
      if im.svg and im.natural then -- the SVG itself says its size
        local tag = im.svg:match("<svg[^>]*>") or ""
        im.bw, im.bh = tonumber(tag:match("%swidth=[\"']([%d%.]+)")), tonumber(tag:match("%sheight=[\"']([%d%.]+)"))
      end
      if im.src or im.svg then s.bgimg = im end
    end
  end
  -- we cannot cut by the mask: better nothing than a solid block
  local mk = d["mask-image"]
  if mk and mk:find("url(", 1, true) then s.masked, s.bg, s.grad, s.bgimg = true, nil, nil, nil end
  local rad = d["border-radius"]
  if rad then s.radius = rad:find("infinity") and 999 or V.len(split(rad, " ")[1] or "0", fs) end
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
  local sc = d.scale
  if sc and sc ~= "none" then
    local base = tonumber(sc:match("^tan%(%s*atan2%(%s*100cqw%s*,%s*([%d%.]+)px%s*%)%s*%)$"))
    s.sc = base and base > 0 and function(w) return w / base end or sc:match("^[%d%.]+%%$") and tonumber(sc:sub(1, -2)) / 100 or tonumber(sc)
    local o = {}
    for i, t in ipairs(split(d["transform-origin"] or "50% 50%", " ")) do o[i] = ({left = 0, top = 0, center = 0.5, right = 1, bottom = 1})[t] or (tonumber(t:match("^([%d%.]+)%%$")) or t == "0" and 0 or 50) / 100 end
    s.so = {o[1] or 0.5, o[2] or 0.5}
  end
  local ar = d["aspect-ratio"]
  if ar then
    local a, b = ar:match("([%d%.]+)%s*/%s*([%d%.]+)")
    a = tonumber(a or ar:match("[%d%.]+"))
    b = tonumber(b or 1)
    if a and b and a > 0 and b > 0 then s.ratio = a / b end
  end
  return s
end

M.typed = typed

-- ===== box tree =====
local function up(s) return (s:upper():gsub("[\224-\246\248-\254]", function(c) return string.char(c:byte() - 32) end)) end
local function low(s) return (s:lower():gsub("[\192-\214\216-\222]", function(c) return string.char(c:byte() + 32) end)) end
local REPL = {img = true, svg = true, video = true, canvas = true, iframe = true}
local function anon(p, kids)
  local s = {}
  for k, v in pairs(typed({fs = p.s.fs})) do s[k] = v end
  s.disp, s.inner, s.out = "block", "block", "block"
  s.color, s.ta, s.ws, s.hid = p.s.color, p.s.ta, p.s.ws, p.s.hid
  return {s = s, kids = kids, link = p.link, ord = kids[1] and kids[1].ord or 0, anon = true}
end
local function copy(s) local t = {} for k, v in pairs(s) do t[k] = v end return t end
-- table rows and cells
local ROW = {["table-row"] = 1, ["table-cell"] = 2, ["table-row-group"] = 1, ["table-header-group"] = 1, ["table-footer-group"] = 1}
-- inc: {map = node -> box already built (or only the style), g = current generation, all = generation in which everything
-- changed}. init.lua marks on each element the generation in which it changed; the record counts if it is newer
function M.build(root, bk, tk, inc)
  tick = tk or tick
  local ord = 0
  local masks = 0 -- masked boxes already built: with none new, it does not even look at the link
  local styles = bk.typed
  -- a style typed per cascade style; whoever changes it calls copy() first
  local function styleOf(d)
    local s = styles[d]
    if not s then s = typed(d) styles[d] = s end
    return s
  end
  -- numbers the siblings for the selectors (nth-child, +, ~)
  local function siblings(n)
    local sib = {}
    for _, c in ipairs(n.children) do if c.tag then sib[#sib + 1] = c c.sib = sib c.idx = #sib end end
  end
  -- the element's text without what is display:none (hidden text counts only visually)
  local function textOf(n, d, vars)
    siblings(n)
    if n.shadow then siblings(n.shadow) end
    local t = {}
    for _, k in ipairs(C.flat(n)) do
      if k.text then t[#t + 1] = k.text
      elseif k.tag and not k.ghost and k.tag ~= "svg" then
        local kd, kv = C.compute(bk, k, d, vars)
        if kd.display ~= "none" then t[#t + 1] = textOf(k, kd, kv) end
      end
    end
    return table.concat(t)
  end
  -- true: there is a masked icon and nothing else visible; false: there is content; nil: empty
  local function icons(b)
    local found = b.s.masked
    for _, k in ipairs(b.kids) do
      if k.repl or k.text and k.text:find("%S") then return false end
      if k.kids then
        local r = icons(k)
        if r == false then return false end
        found = found or r
      end
    end
    return found
  end
  -- the outline (outline, box-shadow) is drawn only on the focused element
  local function focused(n) return n.ust and (n.ust.focus or n.ust["focus-visible"] or n.ust["focus-within"]) end
  -- the text of the boxes, to measure an inline
  local function plain(kids, out)
    local t = out or {}
    for _, k in ipairs(kids) do
      if k.text then t[#t + 1] = k.text elseif k.kids then plain(k.kids, t) end
    end
    return not out and table.concat(t)
  end
  local kidsOf
  -- box reused from the previous build: only the order numbers may change
  local function keep(b)
    ord = ord + 1
    if b.ord == ord and b.span then ord = ord + b.span return end
    b.ord = ord
    if ord % 60 == 0 then tick() end
    for _, k in ipairs(b.kids or {}) do keep(k) end
    for _, k in ipairs(b.items or {}) do if k.anon then k.ord = k.kids[1].ord end end
    b.span = ord - b.ord
  end
  -- ::before/::after become a box with the text of "content"
  local function pseudo(n, d, vars, which, link, out)
    local pd = C.compute(bk, n, d, vars, which)
    if not pd or pd.display == "none" then return end
    local c = pd.content
    if not c or c == "none" or c == "normal" then return end
    local txt = {}
    for _, body in c:gmatch("([\"'])(.-)%1") do
      body = body:gsub("\\(%x%x?%x?%x?%x?%x?) ?", function(h) local v = tonumber(h, 16) return v < 256 and string.char(v) or "" end)
      txt[#txt + 1] = (body:gsub("\\(.)", "%1"))
    end
    txt = table.concat(txt)
    local a = c:match("^attr%(%s*([%w%-]+)%s*%)$")
    if a then txt = n.attrs[a] or "" end
    local cs = styleOf(pd)
    if cs.op == 0 or cs.gone then return end
    -- an absolute decoration with no text is usually a film over the content; thin and coloured is a stroke (active tab)
    local rule = cs.bg and type(cs.h) == "number" and cs.h <= 3
    if txt == "" and (cs.pos == "absolute" or cs.pos == "fixed") and not rule then return end
    ord = ord + 1
    if cs.masked then masks = masks + 1 end
    local b = {s = cs, ord = ord, link = link, kids = {}, pe = which}
    if txt ~= "" then b.kids[1] = {text = txt, s = cs, ord = ord, link = link} end
    out[#out + 1] = b
  end
  -- deep: newest generation of a change that reaches the whole subtree
  function kidsOf(n, d, vars, s, link, out, deep)
    siblings(n) -- the selectors look at the siblings in the DOM, not the ones on screen
    if n.shadow then
      siblings(n.shadow)
      deep = max(deep or 0, n.shadow.av or 0)
    end
    local item = 0
    -- what changed in the siblings reaches these? shal: its own style; deep: the subtree
    local dep, shal = bk.dep, 0
    if inc then
      if dep.struct or dep.anySib then shal = n.kv or 0 end
      if dep.structUp or dep.sibUp then deep = max(deep, n.kv or 0) end
    end
    for _, c in ipairs(C.flat(n)) do
      ord = ord + 1
      if ord % 60 == 0 then tick() end
      if c.comment or c.ghost or c.text and s.fs == 0 then
      elseif c.text then
        local t = c.text
        if s.tt == "uppercase" then t = up(t) elseif s.tt == "lowercase" then t = low(t)
        elseif s.tt == "capitalize" then t = t:gsub("%f[%w\192-\255][%w\192-\255]", up) end
        out[#out + 1] = {text = t, s = s, link = link, ord = ord, by = c.parent or n}
      elseif c.tag == "br" then out[#out + 1] = {br = true, s = s, ord = ord}
      else
        local old, down, reuse, cd, cv = inc and inc.map[c], deep, false, nil, nil
        if inc then
          down = max(deep, c.av or 0)
          if old then
            local g = old.g
            if max(down, shal, c.sh or 0, dep.struct and c.kv or 0, dep.hasSelf and c.tv or 0) <= g and old.pd == d then cd, cv = old.d, old.v end
            reuse = old.kids and down <= g and (c.tv or 0) <= g
          end
          -- following siblings, even if this one has no box (hidden checkbox with ~)
          shal, deep = max(shal, c.sd or 0), max(deep, c.sdd or 0)
        end
        if not cd then cd, cv = C.compute(bk, c, d, vars) end
        local dp = cd.display
        -- the same box: nothing changed inside it, the style is the same and the link from outside too
        if reuse and old.d == cd and old.lk == link then
          out[#out + 1], masks = old, masks + old.nmask
          keep(old)
          if old.s.disp == "list-item" and old.s.lst and old.s.lst ~= "none" then
            item = item + 1
            local mk = old.s.lst == "decimal" and (item .. ".") or (old.s.lst == "circle" and "o" or "\7")
            if mk ~= old.mark then old.mark, old.cache = mk, nil end
          end
        elseif dp == "contents" then
          if inc then inc.map[c] = {pd = d, d = cd, v = cv, g = inc.g} end
          kidsOf(c, cd, cv, styleOf(cd), link, out, down)
        elseif dp == "none" then
          if inc then inc.map[c] = {pd = d, d = cd, v = cv, g = inc.g} end
        else
          local cs = styleOf(cd)
          local at = c.attrs
          if s.title or c.tag == "h1" or c.tag == "h2" or c.tag == "h3" then cs = copy(cs) cs.title = true end
          if REPL[c.tag] or c.tag == "input" or c.tag == "select" or c.tag == "textarea" then cs = copy(cs) end
          if at.bgcolor or at.width and (c.tag == "table" or c.tag == "td" or c.tag == "th") then
            cs = copy(cs)
            cs.bg = at.bgcolor and V.color(at.bgcolor) or cs.bg
            if c.tag ~= "body" then cs.w = cs.w or at.width and V.len(at.width, cs.fs) end
          end
          if not (cs.op == 0 and c.tag ~= "input" or cs.gone) then
            local b = {n = c, s = cs, ord = ord, link = link, kids = {}}
            local before, outer = masks, link
            if cs.masked then masks = masks + 1 end
            if c.tag == "a" and c.attrs.href then b.link = c.attrs.href end
            if c.tag == "label" then b.link = c end -- the touch on the label goes to the field
            if c.tag == "button" then
              b.ctl = c
              if cs.disp == "inline" then b.s = copy(cs) cs = b.s cs.disp, cs.out = "inline-block", "atom" end
            end
            if REPL[c.tag] then
              b.repl = c.tag
              local src = at["data-src"] or at.src
              if c.tag == "img" and (not src or src:sub(1, 5) == "data:") then
                local set = at["data-srcset"]
                src = set and set:match("^[%s,]*([^%s,]+)") or at.srcset
              end
              b.src = c.tag == "img" and src or c.tag == "video" and at.poster or nil
              if b.src and b.src:sub(1, 5) == "data:" then b.src = nil end
              b.svg = c.svg
              b.aw, b.ah = tonumber((at.width or ""):match("^%d+")), tonumber((at.height or ""):match("^%d+"))
              if (at.width or ""):find("%%%s*$") then b.aw, cs.w = nil, cs.w or V.len(at.width, cs.fs) end
              if at.nxratio then cs.ratio = cs.ratio or at.nxratio end -- real proportion, measured by the browser
              if c.tag == "svg" and not b.aw then
                local x, y = (at.viewbox or ""):match("([%d%.]+)[%s,]+([%d%.]+)%s*$")
                if tonumber(y) and tonumber(y) > 0 then b.ratio = x / y end
              end
              if c.tag == "video" or c.tag == "canvas" or c.tag == "iframe" then b.aw, b.ah = b.aw or 300, b.ah or 150 end
              b.alt = trim(at.alt or at["aria-label"] or c.tag == "svg" and #n.children == 1 and (n.attrs["aria-label"] or ""):match("^[^,]*") or "")
              b.alt = V.show(b.alt)
              if cs.disp == "inline" then cs.disp, cs.out, cs.inner = "inline-block", "atom", "block" end
            elseif c.tag == "input" or c.tag == "select" or c.tag == "textarea" then
              -- here only the size and the text of the buttons; the content of fields belongs to forms.lua
              local ty = c.tag == "input" and (at.type or "text"):lower() or c.tag
              local txt, w, hint = "\160", 160, false
              if ty == "checkbox" or ty == "radio" then
                txt = cs.op ~= 0 and "\160\160\160" or "" -- invisible does not erase the drawing the site put underneath
                if cs.op ~= 0 then cs.w, cs.h = 3 * CW, nil end -- invisible: the size the site gave applies
                for k = 1, 4 do cs["b" .. k], cs["p" .. k] = 0, 0 end
              elseif ty == "submit" or ty == "button" or ty == "reset" or ty == "image" then
                txt, w = at.value or at.alt or ty == "reset" and t("layout.reset_button") or ty ~= "button" and t("layout.submit_button") or "", nil
              elseif ty == "select" then
                local n = 0
                local function widest(m) for _, o in ipairs(m.children) do
                  if o.tag == "option" then n = max(n, #trim(o.attrs.label or o.children[1] and o.children[1].text or ""))
                  elseif o.tag then widest(o) end
                end end
                widest(c)
                w = (min(n, 26) + 4) * CW
              elseif ty == "range" then w = 128
              elseif ty == "file" then w = 96
              else
                local n = tonumber(ty == "textarea" and at.cols or at.size)
                if n then w = min(n + 2, 40) * CW end
                b.field, cs.clip = true, true
                -- the example also shows on the painted page; forms.lua draws over it
                if (at.value or "") == "" and at.placeholder and not (ty == "textarea" and c.children[1]) then
                  txt, hint = at.placeholder, true
                end
                if ty == "textarea" then cs.h = cs.h or min(tonumber(at.rows) or 2, 12) * CH + 2 end
              end
              cs.w = cs.w or w
              b.ctl, cs.ws = c, "nowrap"
              if cs.disp == "inline" then cs.disp, cs.out = "inline-block", "atom" end
              local ks = cs
              if hint then ks = copy(cs) ks.color = {0.5, 0.5, 0.5, 1} end -- the typed text uses the field's colour
              b.kids[1] = {text = txt, s = ks, ord = ord, link = b.link}
            else
              if bk.pe.before then pseudo(c, cd, cv, "before", b.link, b.kids) end
              kidsOf(c, cd, cv, cs, b.link, b.kids, down)
              if bk.pe.after then pseudo(c, cd, cv, "after", b.link, b.kids) end
            end
            if cs.masked and #b.kids == 0 and at["aria-label"] then b.kids[1] = {text = at["aria-label"], s = cs, ord = ord, link = b.link} end
            -- control that has only icons: shows its accessible name
            if masks > before and (c.tag == "a" and at.href or c.tag == "button") and icons(b) then
              local t = at["aria-label"] or trim((textOf(c, cd, cv):gsub("%s+", " ")))
              if t == "" then t = at.title end
              if t then b.kids = {{text = t, s = b.s, ord = ord, link = b.link}} end
            end
            -- background image inline (icon next to the link): short, becomes a box like an inline-block
            if (cs.bgimg or cs.ring and focused(c)) and cs.out == "inline" and #plain(b.kids) <= 40 then
              b.s = copy(cs) cs = b.s
              b.deco = plain(b.kids):find("%S") ~= nil -- decoration behind the text, not an icon
              cs.out, cs.inner, cs.w, cs.h = "atom", "block", nil, not b.deco and CH or nil -- empty: the line height
              cs.p1, cs.p3, cs.m1, cs.m3 = nil, nil, nil, nil
            end
            if cs.disp == "list-item" and cs.lst and cs.lst ~= "none" then
              item = item + 1
              local mk = cs.lst == "decimal" and (item .. ".") or (cs.lst == "circle" and "o" or "\7")
              b.mark = mk
            end
            if cs.disp == "inline" and c.tag == "a" and at.name and #b.kids == 0 then b = nil end
            out[#out + 1] = b
            if inc and b then
              -- table parts are changed by the table that builds them, and the svg depends on its parent
              if ROW[cd.display] or c.tag == "svg" then inc.map[c] = {pd = d, d = cd, v = cv, g = inc.g}
              else
                b.pd, b.d, b.v, b.g, b.lk, b.nmask, b.span = d, cd, cv, inc.g, outer, masks - before, ord - b.ord
                inc.map[c] = b
              end
            end
          end
        end
      end
    end
  end
  -- rows and cells outside a table (table{display:block}) get an anonymous one
  local function tables(b)
    if b.tabled then return end
    local d, inner = b.s.disp, b.s.inner
    if inner ~= "table" and not ROW[d] then
      local out, run, found = {}, nil, false
      for _, k in ipairs(b.kids) do
        if k.kids and ROW[k.s.disp] then
          if not run then
            run, found = anon(b, {}), true
            run.s.disp, run.s.inner = "table", "table"
            out[#out + 1] = run
          end
          run.kids[#run.kids + 1] = k
        elseif not (run and k.text and not k.text:find("%S")) then out[#out + 1] = k run = nil end
      end
      if found then
        -- loose cells form a row
        for _, t in ipairs(out) do
          if t.anon and t.s.inner == "table" and t.kids[1].s.disp == "table-cell" then
            local row = anon(b, t.kids)
            row.s.disp = "table-row"
            t.kids = {row}
          end
        end
        b.kids = out
      end
    end
    for _, k in ipairs(b.kids) do if k.kids then tables(k) end end
    b.tabled = true
  end
  local base = bk.base or {fs = 16, color = "#000"} -- the same on rebuilds: reuses the cascade
  bk.base = base
  local rs = typed({display = "block", fs = 16})
  local rb = {s = rs, kids = {}, ord = 0, root = true}
  kidsOf(root, base, {}, rs, nil, rb.kids, inc and inc.all or 0)
  -- block inside inline becomes block
  -- reused boxes already went through fix and tables (which together do not repeat the same way)
  local function fix(b)
    if b.kids and not b.fixed then
      for _, k in ipairs(b.kids) do fix(k) end
      if b.s.out == "inline" and not b.repl then
        for _, k in ipairs(b.kids) do
          if k.kids and k.s.out == "block" and not k.s.fl and k.s.pos ~= "absolute" and k.s.pos ~= "fixed" then b.s = copy(b.s) b.s.out = "block" b.s.inner = "block" break end
        end
      end
      b.fixed = true
    end
  end
  fix(rb)
  tables(rb)
  return rb
end

-- ===== text in lines =====
local function isAbs(b) return b.s.pos == "absolute" or b.s.pos == "fixed" end
local function flatten(kids, out)
  for _, k in ipairs(kids) do
    local s = k.s
    if k.br then out[#out + 1] = {br = true}
    elseif k.text then
      local t, ws = V.show(k.text), s.ws
      if level(s) then t = t:gsub("\160", " ") end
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
          local big = level(s)
          out[#out + 1] = {w = w, b = k, nw = nw, c = big and V.bigWidth(w, 2) or nil, c3 = big == 3 and V.bigWidth(w, 3) or nil}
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
        -- only once: the reused box goes through here again
        for _, q in ipairs(k.kids) do if q.text and q.wr ~= k then q.s, q.wr = setmetatable({}, {__index = q.s}), k q.s.tbg = s.bg or q.s.tbg end end
      end
      if l >= 4 then out[#out + 1] = {pad = floor(l / CW + 0.5) * CW, b = k} end
      flatten(k.kids, out)
      if r >= 4 then out[#out + 1] = {pad = floor(r / CW + 0.5) * CW, b = k} end
    else out[#out + 1] = {atom = k} end
  end
  return out
end

local layout, minmax

-- ===== natural widths =====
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
      if cur > 0 then pend = level(t.b.s) == 3 and 2 * CW or CW end
      if not t.nw then mn = max(mn, word) word = 0 elseif word > 0 then word = word + CW end
    elseif t.w then
      local big = t.c3 or t.c
      local n = big or #t.w
      cur = cur + pend + n * CW
      pend = 0
      -- unbroken text can still take small letters: they are what it needs at least
      if t.nw then word = word + #t.w * CW else word = word + (big or min(n, 24)) * CW end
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
  -- splits children into groups: blocks and lines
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
-- children of flex/grid: loose text becomes an anonymous box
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
  -- photo not yet arrived: an icon and a square; the rest keeps the place of a 3x2
  if w and not h then h = ratio and w / ratio or b.ah or (b.repl == "svg" and w or b.repl == "img" and (w <= 64 and w or w * 2 / 3) or 32)
  elseif h and not w then w = ratio and h * ratio or b.aw or h end
  local mw = num(s.maxw, aw)
  if mw and w > mw then if not num(s.h, ch) then h = h * mw / w end w = mw end
  local mh = num(s.maxh, ch)
  if mh and h > mh then h = mh end
  return max(w, num(s.minw, aw) or 0), max(h, num(s.minh, ch) or 0)
end
local tracks, gridMM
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
    mn, mx = gridMM(b)
  elseif s.inner == "table" then
    local cols = M.columns(b)
    for _, c in ipairs(cols) do
      local w = c.px or 0
      mn, mx = mn + max(c.mn, w), mx + max(c.mx, w)
    end
    local first = b.rows[1] and b.rows[1].cells[1]
    local q = s.collapse and (first and first.s.b4 or 0) or (s.sx or 0) * (#cols + 1)
    mn, mx = mn + q, mx + q
    -- caption and other children outside the lines also ask for width
    for _, c in ipairs(b.extra) do
      local a, z = minmax(c)
      mn = max(mn, a)
      if #cols == 0 then mx = max(mx, z) end
    end
    mx = max(mx, mn)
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

-- smallest content width, ignoring the element's own width (flex automatic minimum)
local function contentMin(k)
  local t = {}
  for a, v in pairs(k) do t[a] = v end
  t.s = copy(k.s)
  t.s.w, t.mn, t.mx = nil, nil, nil
  return (minmax(t))
end

-- ===== floats =====
local function band(fc, y, h, x1, x2)
  local nxt
  for _, f in ipairs(fc) do
    if f.y < y + h and f.y + f.h > y + 1e-6 then -- the slack stops the same float from repeating through rounding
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

-- ===== lines =====
local function inline(fr, its, x0, y0, cw, s, fc, fx, fy, ch)
  local y, i, n = y0, 1, #its
  local ta = s.ta
  local runs = fr.runs
  local count = 0
  -- big title only when every word has letters in the font: they fit and do not become a wall
  local lv, key = false, nil
  for l = 3, 2, -1 do
    local k, ok, total, nw = l == 3 and "c3" or "c", true, 0, false
    for _, t in ipairs(its) do
      if t.w and level(t.b.s) then
        local c = t[k]
        if not c or c * CW > cw then ok = false break end
        total, nw = total + (c + l - 1) * CW, nw or t.nw
      end
    end
    -- unbroken: the whole title has to fit its line
    if ok and total > 0 and total <= (nw and cw + (l - 1) * CW + 0.5 or 3 * cw) then lv, key = l, k break end
  end
  -- a title too wide even in small letters wraps rather than run over its neighbours
  local loose = false
  if not lv then
    local total = 0
    for _, t in ipairs(its) do if t.w and t.nw and level(t.b.s) then total = total + (#t.w + 1) * CW end end
    loose = total > cw + CW + 0.5
  end
  local tail -- rest of a cut word, for the next line
  while i <= n do
    local x1, x2 = x0, x0 + cw
    if #fc > 0 then
      while true do
        local a, z, nxt = band(fc, fy + y, CH, fx + x0, fx + x0 + cw)
        x1, x2 = a - fx, z - fx
        if x2 - x1 >= 6 * CW or not nxt then break end
        y = nxt - fy
      end
    end
    local wmax = x2 - x1 + 0.5
    local line, w, sp, lh, real, forced, below, photos = {}, 0, nil, 0, false, false, {}, 0
    local open -- text of the box that wrote last: its next word joins it
    while i <= n do
      local t = tail or its[i]
      tail = nil
      local word = t.w
      if t.sp then if real then sp = t end i = i + 1
      elseif not word and t.br then i = i + 1 forced = true lh = max(lh, CH) break
      elseif not word and t.abs then fr.abs[#fr.abs + 1] = {b = t.abs, x = x1 + w, y = y} i = i + 1
      elseif not word and t.fl then
        i = i + 1
        local m = (num(t.fl.s.m2, cw) or 0) + (num(t.fl.s.m4, cw) or 0)
        if real and w + m + layout(t.fl, cw, nil, nil, nil).w > wmax then
          below[#below + 1] = t.fl -- does not fit beside what is already on the line: goes down
        else
          placeFloat(fr, t.fl, fc, fx, fy, x0, x0 + cw, y)
          local a, z = band(fc, fy + y, CH, fx + x0, fx + x0 + cw)
          x1, x2 = a - fx, z - fx
          wmax = x2 - x1 + 0.5
        end
      else
        local tw, f
        local isBig
        if t.w then
          isBig = lv and t[key]
          tw = (isBig or #t.w) * CW
          -- word stuck to another ("foo<b>bar</b>,") breaks together
          if loose or not t.nw then
            local j, tot = i + 1, tw
            while its[j] and its[j].w and not its[j].keep do tot = tot + (lv and its[j][key] or #its[j].w) * CW j = j + 1 end
            if tot <= wmax and w + (sp and CW or 0) + tot > wmax and real and (sp or not (its[i - 1] and its[i - 1].w)) then break end
          end
        elseif t.pad then tw = t.pad
        else
          local mt, mr, mb, ml = margins(t.atom.s, cw)
          f = layout(t.atom, cw, nil, nil, ch)
          tw = f.w + ml + mr
          f = {f = f, ml = ml, mt = mt, h = f.h + mt + mb}
        end
        local bsp = lv == 3 and sp and level(sp.b.s)
        local lead = sp and (bsp and 2 or 1) * CW or 0
        if real and w + lead + tw > wmax and not (t.w and t.nw and not loose and (sp == nil or sp.nw)) then
          if t.keep then i = i + 1 end
          break
        end
        if sp and open and open.b == sp.b and not lv then open.w = open.w .. " " w = w + lead sp = nil
        elseif sp then line[#line + 1] = {x = w, w = bsp and "  " or " ", b = sp.b, big = level(sp.b.s) and lv} w = w + lead sp = nil end
        if t.w and tw > wmax and not t.nw and not real then
          -- word bigger than the line: cuts it
          local c = max(1, floor((wmax - w) / CW))
          line[#line + 1] = {x = w, w = t.w:sub(1, c), b = t.b}
          tail = {w = t.w:sub(c + 1), b = t.b} -- the list belongs to the box and applies to another width
          t.cut = true
          w = w + c * CW
          lh = max(lh, CH)
          real = true
          break
        end
        if word and open and open.b == t.b and not lv then open.w = open.w .. word
        else
          open = {x = w, w = word, b = t.b, f = f, pad = t.pad, big = isBig and lv or false}
          line[#line + 1] = open
          if not word then open = nil end
        end
        w = w + tw
        photos = photos and (t.atom and t.atom.repl == "img" and photos + 1 or not t.atom and not t.w and photos)
        -- title: the site's line height, in whole rows so that its lines stay evenly apart
        lh = max(lh, f and f.h or isBig and CH * max(lv, floor((t.b.s.lh or 0) / CH + 0.5)) or CH)
        real = true
        i = i + 1
      end
    end
    if real or forced then
      -- a row of photos only (README badges): closes on whole letters, otherwise the rows come out uneven
      if photos and photos > 1 and lh > 1.5 * CH and lh <= 4 * CH then lh = floor(lh / CH + 0.5) * CH end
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
              prev = {x = px, y = y + (lh - (p.big or 1) * CH) / 2, t = p.w, b = p.b, big = p.big}
              runs[#runs + 1] = prev
            end
          elseif p.pad and p.b.s.bg then runs[#runs + 1] = {x = px, y = y + (lh - CH) / 2, t = (" "):rep(floor(p.pad / CW + 0.5)), b = {s = setmetatable({tbg = p.b.s.bg}, {__index = p.b.s}), link = p.b.link}} prev = nil end
        end
        y = y + lh
      end
    end
    for _, k in ipairs(below) do placeFloat(fr, k, fc, fx, fy, x0, x0 + cw, y) end
  end
  return y
end

-- ===== block =====
local function bfc(s) return s.clip or s.cfix or s.inner ~= "block" or s.disp == "flow-root" or s.disp == "inline-block" or s.fl or s.pos == "absolute" or s.pos == "fixed" end
local function blockFlow(fr, b, x0, y0, cw, ch, fc, fx, fy, top, bot)
  local cy, pm, first = y0, 0, true
  for _, k in ipairs(flowKids(b)) do
    tick(1)
    if k.inline then
      local y = cy + pm
      local e = inline(fr, k.items, x0, y, cw, b.s, fc, fx, fy, ch)
      if e > y then cy, pm, first = e, 0, false end
    elseif isAbs(k) then fr.abs[#fr.abs + 1] = {b = k, x = x0, y = cy + pm}
    elseif k.s.fl then placeFloat(fr, k, fc, fx, fy, x0, x0 + cw, cy + pm)
    else
      local s = k.s
      local mt, mr, mb, ml = margins(s, cw)
      local y = cy + max(pm, mt)
      if mt < 0 then y = cy + pm + mt end
      local cleared = false
      if s.clear and s.clear ~= "none" and #fc > 0 then
        local q = clearY(fc, fy + y, s.clear) - fy
        if q > y then y, cleared = q, true end
      end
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
      -- margin of the first child rises to the parent
      local lt = f.leakT or 0
      if lt > max(pm, mt) then y = y + lt - max(pm, mt) end
      if first and top and pm == 0 and mt >= 0 and not cleared then fr.leakT = max(mt, lt) y = y0 end
      if f.w + ml + mr < aw - 0.5 or s.m4 == "auto" then
        local free = aw - f.w - ml - mr
        if s.m4 == "auto" and s.m2 == "auto" then ml = max(0, free / 2)
        elseif s.m4 == "auto" then ml = max(0, free)
        elseif b.s.ta == "-webkit-center" then ml = ml + max(0, free / 2)
        elseif b.s.rtl then ml = ml + max(0, free) end
      end
      put(fr, f, x + ml, y)
      if f.h > 0 then
        cy, pm, first = y + f.h, max(mb, f.leakB or 0), false
        if mb < 0 then cy, pm = cy + mb, 0 end
      else
        if cleared then cy, first = y, false end
        pm = max(pm, mt, mb)
      end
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
  local rev = (s.dir == "row-reverse") ~= s.rtl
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
    if lo then lo = lo + (ks.border and 0 or e) elseif ks.clip then lo = e
    else
      lo = mn
      if type(ks.w) == "number" and not k.repl then lo = min(contentMin(k), mn) end
    end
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
  -- align-content: several lines in a container with a set height
  local lead, between, extra = 0, 0, 0
  if #lines > 1 and ch then
    local tot = gr * (#lines - 1)
    for _, line in ipairs(lines) do
      local c = 0
      for _, it in ipairs(line) do c = max(c, layout(it.k, cw, it.w, nil, hdef and ch or nil).h + it.mt + it.mb) end
      tot = tot + c
    end
    local free = ch - tot
    if not s.ac or s.ac == "normal" or s.ac == "stretch" then extra = max(0, free) / #lines
    else lead, between = spread(s.ac, free, #lines) end
  end
  y = y + lead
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
    cross = cross + extra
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
        yy = it.mt + (ks.m1 == "auto" and max(0, ks.m3 == "auto" and fr2 / 2 or fr2) or 0)
      elseif al == "center" then yy = (cross - f.h - it.mt - it.mb) / 2 + it.mt
      elseif al == "flex-end" or al == "end" then yy = cross - f.h - it.mb
      elseif (al == "stretch" or al == "normal") and not num(ks.h, ch) and not it.k.repl then f = stretch(it.k, f, cw, it.w, cross - it.mt - it.mb, ch) end
      x = x + (ks.m4 == "auto" and am or 0) + it.ml
      put(fr, f, x, y + yy)
      x = x + it.w + it.mr + (ks.m2 == "auto" and am or 0) + gc + bt
    end
    y = y + cross + (li < #lines and gr + between or 0)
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
    -- how far it may shrink: min-height, or zero when it scrolls; otherwise the content's height
    local lo = num(ks.minh, ch) or ks.clip and 0 or f.h
    L[i] = {k = k, f = f, w = w, mt = mt, mb = mb, ml = ml, mr = mr, al = al, lo = lo}
    tot = tot + f.h + mt + mb + (i > 1 and gr or 0)
    grow = grow + ks.grow
    if ks.m1 == "auto" then autos = autos + 1 end
    if ks.m3 == "auto" then autos = autos + 1 end
  end
  local free = ch and ch - tot or 0
  if free < 0 and hdef then
    local sum = 0
    for _, it in ipairs(L) do if it.f.h > it.lo then sum = sum + it.k.s.shrink * (it.f.h - it.lo) end end
    if sum > 0 then
      for _, it in ipairs(L) do
        local cut = min(it.f.h - it.lo, -free * it.k.s.shrink * max(0, it.f.h - it.lo) / sum)
        if cut > 0.5 then
          local g = {}
          for a, v in pairs(layout(it.k, cw, it.w, it.f.h - cut, ch)) do g[a] = v end
          g.h = it.f.h - cut
          it.f = g
        end
      end
    end
    free = 0
  end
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
function tracks(t, cw, gap, names)
  -- [name] becomes "@name": the line number is that of the next track
  t = t:gsub("%[([^%]]*)%]", function(x) return " @" .. trim(x):gsub("%s+", ",") .. " " end)
  local out = {}
  local function one(x)
    local a, z = x:match("^minmax%((.+),%s*([^,]+)%)$")
    if a then
      local fr = z:match("^([%d%.]+)fr$")
      if fr then return {fr = tonumber(fr), mn = num(V.len(trim(a)), cw)} end
      local m, w = num(V.len(trim(a)), cw), num(V.len(trim(z)), cw)
      return {mn = m or 0, w = w and max(w, m or 0), auto = not w, cap = w ~= nil}
    end
    local fr = x:match("^([%d%.]+)fr$")
    if fr then return {fr = tonumber(fr), content = true} end
    local w = num(V.len(x), cw)
    if w then return {w = w} end
    return {auto = true, fit = x ~= "auto", small = x == "min-content"}
  end
  for _, x in ipairs(split(t, " ")) do
    x = trim(x)
    local n, r = x:match("^repeat%(%s*([^,]+),%s*(.+)%)$")
    if x:sub(1, 1) == "@" then
      if names then for q in x:sub(2):gmatch("[^,]+") do names[q] = names[q] or #out + 1 end end
    elseif n then
      local u = {}
      for _, q in ipairs(split(r, " ")) do if q:sub(1, 1) ~= "@" then u[#u + 1] = q end end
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
-- "grid-template-areas" becomes named lines <area>-start / <area>-end
local function areaNames(areas, rn, cn)
  local y, width = 0, 0
  for q in areas:gmatch("[\"']([^\"']*)[\"']") do
    y = y + 1
    local x = 0
    for name in q:gmatch("%S+") do
      x = x + 1
      if not name:find("^%.") then
        rn[name .. "-start"] = rn[name .. "-start"] or y
        rn[name .. "-end"] = y + 1
        cn[name .. "-start"] = min(cn[name .. "-start"] or x, x)
        cn[name .. "-end"] = max(cn[name .. "-end"] or 0, x + 1)
      end
    end
    width = max(width, x)
  end
  return y, width
end
local function lineNo(v, n, names, suffix)
  if not v or v == "auto" then return nil end
  local named = names[v .. suffix] or names[v]
  if named then return named end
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
  local rn, cn = {}, {}
  local arows, acols = 0, 0
  if s.areas then arows, acols = areaNames(s.areas, rn, cn) end
  if s.gt and s.gt:find("^subgrid") and b.subcols then
    tr = {}
    for i, w in ipairs(b.subcols) do tr[i] = {w = w} end
    gc = b.subgap
  elseif s.gt then tr = tracks(s.gt, cw, gc, cn)
  elseif flowCol then tr = {} for i = 1, max(1, #its) do tr[i] = {auto = true} end
  else tr = {} for i = 1, max(1, acols) do tr[i] = {fr = 1, content = true} end end
  local rowt = s.gt_r and tracks(s.gt_r, ch, gr, rn) or {}
  local autot = s.gar and tracks(s.gar, ch, gr) or {}
  local dense = s.flow and s.flow:find("dense")
  -- placements
  local n, occ, cells, rmax = #tr, {}, {}, max(#rowt, arows)
  local cr, cc = 1, 1
  for _, k in ipairs(its) do
    local ks = k.s
    if dense then cr, cc = 1, 1 end
    local a, sa = lineNo(ks.c1, n, cn, "-start")
    local z, sz = lineNo(ks.c2, n, cn, "-end")
    local span = sa or sz or (a and z and max(1, z - a)) or 1
    if z and not a then a = max(1, z - span) end
    local nr = max(#rowt, arows, 1)
    local r, ra = lineNo(ks.r1, nr, rn, "-start")
    local r2, rb = lineNo(ks.r2, nr, rn, "-end")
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
  -- auto-fit: empty columns disappear
  local usedN = 0
  for _, c in ipairs(cells) do usedN = max(usedN, c.c + c.cs - 1) end
  if tr[1].fit0 and usedN > 0 and usedN < n then n = usedN end
  -- widths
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
          if c.k.s.clip or c.k.s.minw == 0 then a = 0 end
          mn, mx = max(mn, a + m), max(mx, z + m)
        end
      end
      t.lo, t.hi = max(mn, t.mn or 0), max(mx, t.mn or 0)
    end
    if t.fr then frs = frs + t.fr t.lo = max(t.lo or 0, t.mn or 0)
    elseif t.auto then autoN = autoN + (t.fit and 0 or 1) t.size = t.small and t.lo or t.hi end
    if t.cap then t.lo, t.hi = t.mn, t.size end
    left = left - t.size
  end
  if left < 0 then
    -- shrinks the automatic ones down to the minimum
    local room = 0
    for i = 1, n do if (tr[i].auto or tr[i].cap) and not tr[i].fr and not tr[i].small then room = room + tr[i].hi - tr[i].lo end end
    local k = room > 0 and min(1, -left / room) or 0
    for i = 1, n do local t = tr[i] if (t.auto or t.cap) and not t.fr and not t.small then local d = (t.hi - t.lo) * k t.size = t.size - d left = left + d end end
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
    for i = 1, n do local t = tr[i] if t.auto and not t.fit then t.size = t.size + left / autoN end end
    left = 0
  end
  local st, bt = 0, 0
  if frs == 0 and left > 0 then st, bt = spread(s.jc, left, n) end
  local cx, x = {}, x0 + st
  for i = 1, n do cx[i] = x x = x + tr[i].size + gc + bt end
  -- heights
  local rh, rfix = {}, {}
  for i = 1, rmax do
    local t = rowt[i] or autot[1 + (i - #rowt - 1) % max(1, #autot)]
    rfix[i] = t and t.w
    rh[i] = rfix[i] or t and t.mn or 0
  end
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
    local rows_h = 0
    for i = c.r, c.r + c.rs - 1 do rows_h = rows_h and rfix[i] and rows_h + rfix[i] end
    if ks.gt and ks.gt:find("^subgrid") then
      c.k.subcols, c.k.subgap, c.k.cache = {}, gc, nil
      for i = c.c, c.c + c.cs - 1 do c.k.subcols[#c.k.subcols + 1] = tr[i].size end
    end
    c.f = layout(c.k, w, iw, nil, rows_h and rows_h + gr * (c.rs - 1))
    if c.rs == 1 and not rfix[c.r] then rh[c.r] = max(rh[c.r], c.f.h + mt + mb) end
  end
  for _, c in ipairs(cells) do
    if c.rs > 1 then
      local h = gr * (c.rs - 1)
      for i = c.r, c.r + c.rs - 1 do h = h + rh[i] end
      local d = c.f.h + c.mt + c.mb - h
      local free = 0
      for i = c.r, c.r + c.rs - 1 do if not rfix[i] then free = free + 1 end end
      if d > 0 then for i = c.r, c.r + c.rs - 1 do if not rfix[i] then rh[i] = rh[i] + d / free end end end
    end
  end
  local tot = gr * max(0, rmax - 1)
  for i = 1, rmax do tot = tot + rh[i] end
  -- lines in fr take the leftover; with none, the automatic ones share it
  if ch and ch > tot and rmax > 0 then
    local frs, autos = 0, 0
    for i = 1, rmax do
      local t = rowt[i]
      if t and t.fr then frs = frs + t.fr elseif not rfix[i] then autos = autos + 1 end
    end
    for i = 1, rmax do
      local t = rowt[i]
      if frs > 0 then if t and t.fr then rh[i] = rh[i] + (ch - tot) * t.fr / frs end
      elseif not rfix[i] then rh[i] = rh[i] + (ch - tot) / autos end
    end
  end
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

function gridMM(b)
  local s = b.s
  local rn, cn = {}, {}
  if s.areas then areaNames(s.areas, rn, cn) end
  local tr = s.gt and tracks(s.gt, 288, 0, cn) or {}
  local n = max(1, #tr)
  for _, v in pairs(cn) do n = max(n, v - 1) end
  local mn, mx, nxt = {}, {}, 0
  for _, k in ipairs(items(b)) do
    local c = lineNo(k.s.c1, n, cn, "-start")
    if not c or c > n then c = nxt % n + 1 end
    nxt = c
    local a, z = minmax(k)
    local m = (num(k.s.m2, 0) or 0) + (num(k.s.m4, 0) or 0)
    local e, span = lineNo(k.s.c2, n, cn, "-end")
    span = span or e and e - c or 1
    if span <= 1 then mn[c], mx[c] = max(mn[c] or 0, a + m), max(mx[c] or 0, z + m) end
  end
  local a, z, frMin, frMax, frs = 0, 0, 0, 0, 0
  for i = 1, n do
    local t = tr[i] or {}
    if t.w then a, z = a + (t.cap and t.mn or t.w), z + t.w
    elseif t.fr then frs, frMin, frMax = frs + 1, max(frMin, not t.content and tr[i] and 0 or mn[i] or 0, t.mn or 0), max(frMax, mx[i] or 0, t.mn or 0)
    else a, z = a + max(mn[i] or 0, t.mn or 0), z + max(mx[i] or 0, t.mn or 0) end
  end
  local g = (n - 1) * (num(s.gc, 0) or 0)
  return a + frMin * frs + g, z + frMax * frs + g
end

-- ===== table =====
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
  -- columns of each cell, with colspan and rowspan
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
  if b.s.collapse then
    -- collapsed borders: each cell keeps half, the other half is the neighbour's
    for _, row in ipairs(r) do for _, c in ipairs(row.cells) do
      c.s = copy(c.s)
      for k = 1, 4 do c.s["b" .. k] = c.s["b" .. k] / 2 end
      c.mn, c.cache = nil, nil
    end end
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
        if type(c.s.w) == "function" then q.pc = c.s.w elseif c.s.w then q.px = max(q.px or 0, c.s.w) end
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
-- splits cw among the columns: first the ones with a requested width, the rest by content
local function colWidths(cols, cw, fixed, first)
  local mn, mx, left, free = 0, 0, cw, 0
  if fixed then
    for i, c in ipairs(cols) do
      c.w = first[i] and first[i].s.w and num(first[i].s.w, cw)
      if c.w then left = left - c.w else free = free + 1 end
    end
    for _, c in ipairs(cols) do c.w = c.w or max(0, left) / free end
    return
  end
  for _, c in ipairs(cols) do
    c.w = c.pc and num(c.pc, cw) or c.px and max(c.px, c.mn)
    if c.w then left = left - c.w else mn, mx, free = mn + c.mn, mx + c.mx, free + 1 end
  end
  if free == 0 then
    -- all requested: the proportion between them fills the table
    local sum = 0
    for _, c in ipairs(cols) do sum = sum + c.w end
    for _, c in ipairs(cols) do c.w = c.w * cw / max(sum, 1) end
    return
  end
  left = max(left, mn)
  for _, c in ipairs(cols) do
    if c.w then
    elseif mx <= left then c.w = c.mx + (left - mx) * (mx > 0 and c.mx / mx or 1 / free)
    else c.w = c.mn + (left - mn) * (mx > mn and (c.mx - c.mn) / (mx - mn) or 0) end
  end
end
local function tableFlow(fr, b, x0, y0, cw)
  local r, extra = rows(b)
  local bs = b.s
  local sx, sy, out = bs.sx or 0, bs.sy or 0, 0
  if bs.collapse then
    for _, row in ipairs(r) do for _, c in ipairs(row.cells) do out = max(out, c.s.b4) end end
    sx, sy = 0, 0
    x0, y0, cw = x0 + out, y0 + out, cw - 2 * out
  end
  local y = y0
  for _, c in ipairs(extra) do
    local f = layout(c, cw)
    put(fr, f, x0, y)
    y = y + f.h
  end
  local cols = M.columns(b)
  local n = #cols
  if n == 0 then return y end
  colWidths(cols, cw - sx * (n + 1), bs.fixed and bs.w, r[1] and r[1].cells or {})
  -- aligns to the letters so the columns do not overlap
  local cx, x = {}, x0
  for i, c in ipairs(cols) do cx[i] = x + sx x = x + sx + c.w end
  cx[n + 1] = x + sx
  local ry, rh = {}, {}
  for i = 1, #r do rh[i] = 0 end
  for i, row in ipairs(r) do
    for _, c in ipairs(row.cells) do
      local w = cx[min(n, c.col + c.cs - 1) + 1] - cx[min(n, c.col)] - sx
      c.f = layout(c, w, w)
      if c.rs == 1 then rh[i] = max(rh[i], c.f.h) end
    end
  end
  for i, row in ipairs(r) do for _, c in ipairs(row.cells) do if c.rs > 1 then
    local h = 0
    for q = i, i + c.rs - 1 do h = h + rh[q] end
    if c.f.h > h then rh[i + c.rs - 1] = rh[i + c.rs - 1] + c.f.h - h end
  end end end
  -- each row falls on the letter grid: without this, uneven empty rows are left over
  -- a little more (icon, padding) is not worth a whole row, unless the text gets there
  local function lines(f, y)
    local n = f.b.repl and floor((y + f.h) / CH + 0.5) or 0
    for _, q in ipairs(f.runs) do n = max(n, floor((y + q.y) / CH + 0.5) + (q.big or 1)) end
    for _, k in ipairs(f.kids) do n = max(n, lines(k.f, y + k.y)) end
    return n
  end
  for i, row in ipairs(r) do
    local h = max(rh[i], num(row.b.s.h) or 0)
    local n = h > 0 and max(1, floor(h / CH + 0.2)) or 0
    local text = 0
    for _, c in ipairs(row.cells) do if c.rs == 1 then text = max(text, lines(c.f, 0)) end end
    -- row with no text or image stays the size requested
    rh[i] = (text > 0 or h < CH) and max(n, text) * CH or h
  end
  for i, row in ipairs(r) do
    y = y + sy
    ry[i] = y
    -- row background
    if row.b.s.bg or row.b.s.b3 > 0 or row.b.s.b1 > 0 then put(fr, {b = row.b, w = x - x0, h = rh[i], kids = {}, runs = {}, abs = {}}, x0, y) end
    y = y + rh[i]
  end
  ry[#r + 1] = y + sy
  for i, row in ipairs(r) do for _, c in ipairs(row.cells) do
    local h = ry[i + c.rs] - ry[i] - sy
    local f = c.f
    if f.h ~= h then
      local g = {}
      for a, v in pairs(f) do g[a] = v end
      local va = c.s.va or c.n and c.n.attrs.valign or "middle"
      local d = va == "middle" and floor((h - f.h) / 2 / CH) * CH or va == "bottom" and h - f.h or 0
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
  return y + sy + out
end

-- ===== positioned =====
local function resolveAbs(fr, root)
  local list = {}
  -- layer: z of the outermost stacking context around a fixed box, which it cannot leave
  local function walk(f, x, y, inside, layer)
    for _, a in ipairs(f.abs) do
      local fixed = a.b.s.pos == "fixed"
      if fixed == (root and fixed or false) and (fixed or not inside) then
        list[#list + 1] = {b = a.b, x = x + a.x, y = y + a.y, z = fixed and layer or nil}
      end
    end
    for _, k in ipairs(f.kids) do
      local s = k.f.b.s
      if k.f.hasAbs and (root or s.pos == "static") then
        walk(k.f, x + k.x, y + k.y, inside or s.pos ~= "static", layer or k.z or (s.pos ~= "static" and s.z) or (s.op < 1 and 0) or nil)
      end
    end
  end
  walk(fr, 0, 0, false)
  local s = fr.b.s
  local chips = {}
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
    if T and B and ks.m1 == "auto" and ks.m3 == "auto" then y = T + max(0, (ch - T - B - f.h) / 2)
    elseif T then y = T + mt elseif B then y = ch - B - f.h - mb else y = a.y - s.b1 + mt end
    if ks.pos == "fixed" and (T or B) then y = y + V.top end
    put(fr, f, x + s.b4, y + s.b1)
    fr.kids[#fr.kids].z = a.z
    -- labels stuck to the left and right on the same line: the fixed letter is wider than the site's,
    -- so the left one backs off instead of disappearing under it
    if f.h <= 2 * CH and f.w < fr.w / 2 then
      local me = fr.kids[#fr.kids]
      if R and not L then
        for _, q in ipairs(chips) do
          if floor(q.y / CH + 0.5) == floor(me.y / CH + 0.5) and q.x < me.x + me.f.w and q.x + q.f.w + CW > me.x then
            q.x = max(0, me.x - q.f.w - CW)
          end
        end
      elseif L then chips[#chips + 1] = me end
    end
  end
end

-- ===== input =====
-- aw: width of the parent block; fw/fh: imposed size (border included); ch: the parent's set height
function layout(b, aw, fw, fh, ch, fc, fx, fy)
  tick(1)
  local own = not fc
  local key
  if own or #fc == 0 then
    key = (own and "o" or "") .. floor(aw * 8) .. "|" .. (fw and floor(fw * 8) or "") .. "|" .. (fh and floor(fh * 8) or "") .. "|" .. (ch and floor(ch) or "")
    local c = b.cache and b.cache[key]
    if c and (own or not c.floats) then
      if c.sh then M.scroll(c, b.n and b.n.scrolly or 0) end
      return c
    end
    -- a reused box at widths that always change must not join fragments endlessly
    if b.cache then
      b.ncache = (b.ncache or 0) + 1
      if b.ncache > 12 then b.cache, b.ncache = nil, 0 end
    end
  end
  local s = b.s
  local pt, pr, pb, pl = edges(s, aw)
  local ex, ey = pl + pr, pt + pb
  local w, h = fw, fh
  if b.repl then
    -- photo with a width in % and unknown real size: guesses 16:9 and crops instead of squashing
    if b.repl == "img" and type(s.w) == "function" and not (s.h or s.ratio or b.ah) then
      s.ratio, s.fit = 16 / 9, s.fit or "cover"
    end
    local rw, rh = replSize(b, aw, ch)
    w, h = w or rw, h or rh
    if fw and not fh and not num(s.h, ch) and rw > 0 then h = rh * min(1, w / rw) if s.ratio then h = w / s.ratio end end
  end
  if not w then
    w = num(s.w, aw)
    if w then w = w + (s.border and 0 or ex)
    elseif s.wk then
      local mn, mx = minmax(b)
      w = s.wk == "max" and mx or s.wk == "min" and mn or min(mx, max(mn, aw))
    elseif s.ratio and num(s.h, ch) and not b.repl then w = num(s.h, ch) * s.ratio
    elseif s.out == "atom" or s.fl or s.pos == "absolute" or s.pos == "fixed" or s.inner == "table" or s.w == nil and s.fitw then
      local mn, mx = minmax(b)
      w = min(mx, max(mn, aw - (num(s.m2, aw) or 0) - (num(s.m4, aw) or 0)))
    else w = aw - (num(s.m2, aw) or 0) - (num(s.m4, aw) or 0) end
    w = clampW(s, w, aw, ex)
  end
  w = max(w, 0)
  if not h then
    h = num(s.h, ch)
    if h then h = s.border and max(h, ey) or h + ey elseif s.ratio then h = w / s.ratio b.softh = true end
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
  local ih = h and max(0, h - ey) or nil        -- set inner height
  local soft = ih or (mnh and max(0, mnh - ey)) -- applies to growing and centring
  local y = pt
  if not b.repl then
    if s.inner == "flex" then
      if s.dir:sub(1, 3) == "row" then y = flexRow(fr, b, pl, pt, cw, soft, ih ~= nil) else y = flexCol(fr, b, pl, pt, cw, soft, ih ~= nil) end
    elseif s.inner == "grid" then y = grid(fr, b, pl, pt, cw, soft, ih ~= nil)
    elseif s.inner == "table" then y = tableFlow(fr, b, pl, pt, cw)
    else
      local ncol, colw
      if s.ncol or s.colw then
        local g = num(s.colgap, cw) or 0
        ncol = s.ncol or max(1, floor((cw + g) / (num(s.colw, cw) + g)))
        colw = (cw - g * (ncol - 1)) / ncol
      end
      local isB = own or bfc(s) or ncol
      local f2, ox, oy = fc, fx, fy
      if isB then f2, ox, oy = {}, 0, 0 end
      local n0 = #f2
      y = blockFlow(fr, b, pl, pt, colw or cw, ih, f2, ox, oy, not isB and pt == 0, not isB and pb == 0 and not h)
      if isB then for _, f in ipairs(f2) do y = max(y, f.y + f.h) end elseif #f2 > n0 then fr.floats = true end
      if ncol and ncol > 1 then
        -- splits what did not fit into a single column: each block or line goes to the column of its middle
        local top, H = pt, max((y - pt) / ncol, CH)
        local step, bottom = colw + (num(s.colgap, cw) or 0), pt
        local first, all = {}, {}
        for _, k in ipairs(fr.kids) do all[#all + 1] = {k, k.f.h} end
        for _, q in ipairs(fr.runs) do all[#all + 1] = {q, CH} end
        table.sort(all, function(a, b) return a[1].y < b[1].y end)
        for _, a in ipairs(all) do
          local q, hh = a[1], a[2]
          local c = min(ncol - 1, floor((q.y - top + hh / 2) / H))
          first[c] = first[c] or q.y
          q.x, q.y = q.x + c * step, q.y - first[c] + top
          bottom = max(bottom, q.y + hh)
        end
        y = bottom
      end
    end
    if b.items then for _, a in ipairs(b.abs) do fr.abs[#fr.abs + 1] = {b = a, x = pl, y = pt} end end
  end
  -- relative in %: the base is the parent block, which is only known here (paint applies the rest)
  for _, k in ipairs(fr.kids) do
    local ks = k.f.b.s
    if ks.pos == "relative" then
      local l, r, t = ks.left, ks.left == nil and ks.right, ks.top
      if type(l) == "function" then k.x = k.x + l(cw) - l(0) end
      if type(r) == "function" then k.x = k.x - r(cw) + r(0) end
      if type(t) == "function" and ih then k.y = k.y + t(ih) - t(0) end
    end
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
  -- content taller than a box that scrolls: what is inside moves, the box does not
  if s.scroll and b.n and not b.root then
    local sh = natural
    for _, k in ipairs(fr.kids) do sh = max(sh, k.y + k.f.h + pb) end
    if sh >= fr.h + CH / 2 then
      fr.sh = sh
      M.scroll(fr, b.n.scrolly or 0)
    end
  end
  if key then b.cache = b.cache or {} b.cache[key] = fr end
  return fr
end
-- scrolls a fragment with content to spare to y px; true if it moved
function M.scroll(f, y)
  y = max(0, min(y, f.sh - f.h))
  local d = y - (f.sy or 0)
  if d == 0 then return false end
  f.sy = y
  for _, k in ipairs(f.kids) do k.y = k.y - d end
  for _, r in ipairs(f.runs) do r.y = r.y - d end
  return true
end
-- scrolls the boxes around node n so that it shows; returns its y and height in f, and whether any moved
function M.into(f, n)
  for _, k in ipairs(f.kids) do
    local y, h, moved
    if (k.f.b.ctl or k.f.b.n) == n then y, h = 0, k.f.h
    else y, h, moved = M.into(k.f, n) end
    if y then
      y = y + k.y
      if f.sh then
        local was = f.sy or 0
        local to = y < 0 and was + y or y + h > f.h and was + min(y, y + h - f.h) or was
        if M.scroll(f, to) then y, moved, f.b.n.scrolly = y - (f.sy - was), true, f.sy end
      end
      return y, h, moved
    end
  end
end
function M.scale() CW, CH = V.cw, V.ch end
function M.run(rb, w, tk)
  tick = tk or tick
  rb.cache = nil
  local fr = layout(rb, w, w, nil, V.vh)
  -- scale: only in a frame without text, because the game's letter does not shrink
  local function words(f) if f.runs[1] or f.b.ctl then return true end for _, k in ipairs(f.kids) do if words(k.f) then return true end end return false end
  local function copy(f, kids)
    local c = {}
    for k, v in pairs(f) do c[k] = v end
    c.kids, c.e0 = kids, nil -- not measured yet
    return c
  end
  local function shrink(f, q)
    local kids = {}
    for i, k in ipairs(f.kids) do kids[i] = {x = k.x * q, y = k.y * q, f = shrink(k.f, q)} end
    local c = copy(f, kids)
    c.w, c.h = f.w * q, f.h * q
    return c
  end
  -- the next build may reuse a fragment, so the scaled ones are copies, kept while it lasts
  local function fit(f)
    if f.fitOf == f then return f.fit or f end -- stretch() copies fragments with every field
    local kids
    for i, k in ipairs(f.kids) do
      local g, x, y = k.f, k.x, k.y
      local sc = g.b.s.sc
      if sc and not words(g) then
        local q, o = type(sc) == "function" and sc(f.w) or sc, g.b.s.so
        x, y = x + g.w * (1 - q) * o[1], y + g.h * (1 - q) * o[2]
        g = shrink(g, q)
      end
      g = fit(g)
      if g ~= k.f then
        kids = kids or {(table.unpack or unpack)(f.kids)}
        kids[i] = {x = x, y = y, f = g}
      end
    end
    f.fitOf, f.fit = f, kids and copy(f, kids)
    return f.fit or f
  end
  return fit(fr)
end
return M
end
