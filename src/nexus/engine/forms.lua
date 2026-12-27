-- forms: form fields. The engine paints the box; here go the content, the focus and the submit.
-- The state lives in the HTML node itself, so it survives scrolling, redrawing and going back.
-- env: views(), redraw(v), bars(), status(s), url(), go(url, post), enter(address bar text)
local W, env = ...
local t = assert(loadfile((NEXUS_DIR or "/nexus") .. "/i18n.lua", nil, _ENV))(NEXUS_DIR or "/nexus").t
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local HEX, ACCENT, GREY, PANEL = "0123456789abcdef", 0xFF9233, 0x808080, 0x383838
local BOX = {checkbox = true, radio = true}
local PUSH = {submit = true, image = true, button = true, reset = true}
local NOTEXT = {checkbox = true, radio = true, submit = true, image = true, button = true, reset = true,
  select = true, range = true, file = true, hidden = true, a = true}

local F = {}
local root, list, ids = nil, {}, {}
local focus, open, hi          -- field with focus; open select and the chosen option
local shift, ctrl, warned = false, false, false
local bar                      -- address bar open: a field like the others, outside the page
local keyed = false            -- focus came from the keyboard (:focus-visible)

-- ===== what each field is worth =====
local function kind(n)
  if n.tag == "input" then return (n.attrs.type or "text"):lower() end
  if n.tag == "button" then
    local t = (n.attrs.type or ""):lower()
    return (t == "reset" or t == "button") and t or "submit"
  end
  return n.tag
end
local SEND = {submit = true, image = true}
local function isText(n) return not NOTEXT[kind(n)] end
local function num(n, a, d) return tonumber(n.attrs[a]) or d end
local function value(n)
  if n.val then return n.val end
  local k = kind(n)
  if k == "textarea" then return ((n.children[1] and n.children[1].text or ""):gsub("\r\n?", "\n"):gsub("^\n", "")) end
  if BOX[k] then return n.attrs.value or "on" end
  if k == "range" then return n.attrs.value or tostring((num(n, "min", 0) + num(n, "max", 100)) / 2) end
  local v = n.attrs.value or ""
  return k == "hidden" and v or (v:gsub("[\r\n]", ""))
end
local function checked(n)
  if n.on == nil then return n.attrs.checked ~= nil end
  return n.on
end
local function options(n)
  local out = {}
  local function walk(m)
    for _, c in ipairs(m.children) do
      if c.tag == "option" then
        local t = (c.children[1] and c.children[1].text or ""):gsub("%s+", " "):match("^ ?(.-) ?$")
        out[#out + 1] = {text = env.show(c.attrs.label or t), value = c.attrs.value or t, sel = c.attrs.selected ~= nil, off = c.attrs.disabled ~= nil}
      elseif c.tag then walk(c) end
    end
  end
  walk(n)
  return out
end
-- options of the select, the marked position and the marked option
local function chosen(n)
  local opts, i = options(n), n.sel
  if not i then
    for j, o in ipairs(opts) do if o.sel then i = j end end
    i = i or not n.attrs.multiple and opts[1] and 1 or nil
  end
  return opts, i, opts[i or 0]
end
local function span(n) return num(n, "min", 0), num(n, "max", 100), num(n, "step", 1) end

-- again: the script changed the tree; reads the fields again without losing the focus
function F.page(r, again)
  if r == root and not again then return end
  if r ~= root then focus, open = nil, nil end
  root, list, ids = r, {}, {}
  local function walk(n, form, off)
    for _, c in ipairs(n.children) do
      if c.tag then
        if c.attrs.id then ids[c.attrs.id] = ids[c.attrs.id] or c end
        local tag = c.tag
        if tag == "input" or tag == "select" or tag == "textarea" or tag == "button" or tag == "a" and c.attrs.href or c.attrs.tabindex then
          c.ff, c.off = form, off or c.attrs.disabled ~= nil
          list[#list + 1] = c
        end
        if tag ~= "svg" then walk(c, tag == "form" and c or form, off or tag == "fieldset" and c.attrs.disabled ~= nil) end
        if c.shadow then walk(c.shadow, form, off) end
      end
    end
  end
  walk(r)
  for _, n in ipairs(list) do if n.attrs.form then n.ff = ids[n.attrs.form] end end
end

-- ===== drawing =====
local function lum(c) return 0.3 * floor(c / 65536) + 0.59 * (floor(c / 256) % 256) + 0.11 * (c % 256) end
local function rgb(c) return c and floor(c[1] * 255 + 0.5) * 65536 + floor(c[2] * 255 + 0.5) * 256 + floor(c[3] * 255 + 0.5) end
-- palette colour closest to c; with "on", still readable over it
local function near(pal, c, on)
  local best, bd = 1, nil
  for i, p in ipairs(pal) do
    local r, g, b = floor(c / 65536) - floor(p / 65536), floor(c / 256) % 256 - floor(p / 256) % 256, c % 256 - p % 256
    local d = 3 * r * r + 6 * g * g + b * b
    if on and abs(lum(p) - lum(on)) < 50 then d = 1e9 - abs(lum(p) - lum(on)) * 1e6 end
    if not bd or d < bd then best, bd = i, d end
  end
  return HEX:sub(best, best), pal[best]
end
local function pad(s, n) s = s:sub(1, max(0, n)) return s .. (" "):rep(n - #s) end
-- breaks the text into lines of up to w letters: {from = letters before, len = size}
local function wrap(v, w)
  local out, from = {}, 0
  for part in (v .. "\n"):gmatch("([^\n]*)\n") do
    local i = 1
    while #part - i + 1 > w do
      local cut = part:sub(i, i + w - 1):match("^.* ()")
      local len = cut and cut - 1 or w
      out[#out + 1] = {from = from + i - 1, len = len}
      i = i + len
    end
    out[#out + 1] = {from = from + i - 1, len = #part - i + 1}
    from = from + #part + 1
  end
  return out
end
local function lineOf(lines, cur)
  for i = #lines, 1, -1 do if cur >= lines[i].from then return i end end
  return 1
end

-- how far the text moves so the cursor shows in w letters
local function scrolled(n, cur, w) return max(cur - w + 1, min(n.hs or 0, cur)) end
-- {text, fg, bg} lines that cover box c; also returns where the cursor is
local function cells(c, pal)
  local n, s = c.n, c.s
  local k, w, h = kind(n), c.x2 - c.x1 + 1, c.y2 - c.y1 + 1
  local bg, back = near(pal, c.under)
  local on = focus == n
  local ours = on and not n.own -- the site does not style :focus: our colour goes
  if ours and (BOX[k] or k == "range") then bg, back = near(pal, ACCENT) end
  local function ink(col) return (near(pal, col, back)) end
  local fg = ink(n.off and GREY or rgb(s.color))
  local edge = w >= 3 and not BOX[k] and k ~= "range" and (ours and ink(ACCENT) or (s.b4 > 0 or s.b1 > 0) and near(pal, rgb(s.bc4 or s.bc1)))
  local inner, left = edge and w - 2 or w, edge and 1 or 0
  local ring = edge and h >= 3 and (ours or s.b1 > 0) -- room for the top and bottom border
  -- the site's indent (padding-left), if there is room left for the text
  local gap = isText(n) and type(s.p4) == "number" and max(0, floor(s.p4 * c.zoom / 8) - left) or 0
  if inner - gap < 10 then gap = 0 end
  inner, left = inner - gap, left + gap
  local mid = floor((h - 1) / 2)
  local text, caret = {}, nil
  if isText(n) then
    local v = value(n)
    local shown = k == "password" and ("*"):rep(#v) or v
    local cur = min(n.cur or #v, #v)
    if v == "" then shown, fg = n.attrs.placeholder or "", ink(GREY) end
    shown = env.show(shown)
    n.iw, n.left = inner, left
    if k == "textarea" then
      local lines = wrap(shown, max(1, inner - 1))
      local at = v == "" and 1 or lineOf(lines, cur)
      n.top = ring and h >= 4 and 1 or 0
      local room = h - 2 * n.top
      n.vs = on and max(at - room, min(n.vs or 0, at - 1)) or 0
      for r = 1, room do
        local q = lines[n.vs + r]
        text[r - 1 + n.top] = q and shown:sub(q.from + 1, q.from + q.len) or ""
      end
      if on then caret = {left + (v == "" and 0 or cur - lines[at].from), at - 1 - n.vs + n.top} end
    else
      n.hs = on and v ~= "" and scrolled(n, cur, inner) or 0
      text[mid] = shown:sub(n.hs + 1)
      if on then caret = {left + (v == "" and 0 or cur - n.hs), mid} end
    end
  elseif k == "checkbox" then text[mid] = checked(n) and "[x]" or "[ ]"
  elseif k == "radio" then text[mid] = checked(n) and "(\7)" or "( )"
  elseif k == "select" then
    local _, _, o = chosen(n)
    text[mid] = pad(o and o.text or "", inner - 1) .. "\31"
  elseif k == "range" then
    local lo, up = span(n)
    local p = floor((tonumber(value(n)) - lo) / max(1e-9, up - lo) * (w - 1) + 0.5)
    p = max(0, min(w - 1, p))
    text[mid] = ("\140"):rep(p) .. "\7" .. ("\140"):rep(w - 1 - p)
  elseif k == "file" then text[mid], fg = t("forms.file_button"), ink(GREY) end
  local rows = {}
  for r = 0, h - 1 do
    local t, f, b = (" "):rep(gap) .. pad(text[r] or "", inner), fg:rep(inner + gap), bg:rep(inner + gap)
    -- \149 is the left half of the letter: thin bar on both sides
    if ring and not text[r] and (r == 0 or r == h - 1) then
      if r == 0 then t, f, b = "\151" .. ("\131"):rep(w - 2) .. "\148", edge:rep(w - 1) .. bg, bg:rep(w - 1) .. edge
      else t, f, b = "\138" .. ("\143"):rep(w - 2) .. "\133", bg:rep(w), edge:rep(w) end
    elseif edge then t, f, b = "\149" .. t .. "\149", edge .. f .. bg, bg .. b .. edge end
    rows[r] = {t, f, b}
  end
  return rows, caret
end
-- the button comes already painted; the colour changes only with focus or when disabled
local function pushed(c, st, pal)
  local rows = {}
  for r = 0, c.y2 - c.y1 do
    local y = c.y1 + r
    if st.text[y] then
      local t, f, b = st.text[y]:sub(c.x1, c.x2), st.fg[y]:sub(c.x1, c.x2), st.bg[y]:sub(c.x1, c.x2)
      if focus == c.n and keyed and not c.n.own then
        local bg, back = near(pal, ACCENT)
        t = t:gsub("[\128-\159]", " ")
        f, b = near(pal, 0x111111, back):rep(#t), bg:rep(#t)
      elseif c.n.off then f = near(pal, GREY):rep(#t) end
      rows[r] = {t, f, b}
    end
  end
  return rows
end
local function sideOf(v) return max(0, floor((v.w - v.page.w) / 2)) end
local function one(v, st, c)
  if c.ghost then return end -- opacity:0: the site draws its own, the touch still counts
  local rows, caret
  if PUSH[kind(c.n)] then rows = pushed(c, st, st.pal) else rows, caret = cells(c, st.pal) end
  local side = sideOf(v)
  for py = c.b, c.d do
    local y, r = py - v.scroll + 1, rows[py - c.y1]
    if r and y >= 2 and y <= v.h - 1 then
      local a, z = c.a - c.x1 + 1, min(c.c - c.x1 + 1, v.w - side - c.x1 + 1)
      if z >= a then
        v.t.setCursorPos(side + c.a, y)
        v.t.blit(r[1]:sub(a, z), r[2]:sub(a, z), r[3]:sub(a, z))
      end
    end
  end
  if focus == c.n then
    local x, y = caret and side + c.x1 + caret[1], caret and c.y1 + caret[2] - v.scroll + 1
    v.caret = caret and y >= 2 and y <= v.h - 1 and x <= v.w and {x, y, HEX:find(near(st.pal, ACCENT), 1, true)} or nil
  end
end
local function popup(v, st)
  local c
  for _, q in ipairs(st.ctls) do if q.n == open then c = q end end
  if not c then return end
  local top, bottom = c.y1 - v.scroll + 1, c.y2 - v.scroll + 1
  if bottom < 2 or top > v.h - 1 then return end
  local opts = options(open)
  local rows, wide = min(#opts, v.h - 2), c.x2 - c.x1 + 1
  for _, o in ipairs(opts) do wide = max(wide, #o.text + 2) end
  wide = min(wide, v.w)
  local first = max(1, min(hi - floor(rows / 2), #opts - rows + 1))
  local x = max(1, min(sideOf(v) + c.x1, v.w - wide + 1))
  local y = bottom + 1
  if y + rows > v.h then y = top - rows >= 2 and top - rows or v.h - rows end
  local panel, back = near(st.pal, PANEL)
  local mark, mback = near(st.pal, ACCENT)
  local fg, mfg = near(st.pal, 0xFFFFFF, back), near(st.pal, 0x111111, mback)
  for r = 0, rows - 1 do
    local i = first + r
    local o, sel = opts[i], i == hi
    v.t.setCursorPos(x, y + r)
    v.t.blit(pad(" " .. o.text, wide), (sel and mfg or o.off and near(st.pal, GREY, back) or fg):rep(wide), (sel and mark or panel):rep(wide))
  end
  v.pop = {x = x, y = y, w = wide, h = rows, first = first}
end
function F.caret(v)
  local c = v.caret
  if bar then c = v.barCaret end
  if c then v.t.setTextColor(2 ^ (c[3] - 1)) v.t.setCursorPos(c[1], c[2]) end
  v.t.setCursorBlink(c ~= nil)
end
function F.draw(v)
  v.caret, v.pop = nil, nil
  local st = v.page and v.strip
  if st then
    for _, c in ipairs(st.ctls) do one(v, st, c) end
    -- link focused by the keyboard without :focus on the site: our colour
    local n = focus
    if n and n.tag == "a" and keyed and not n.own then
      local side = sideOf(v)
      local bg, back = near(st.pal, ACCENT)
      for py = v.scroll + 1, v.scroll + v.h - 2 do
        for _, l in ipairs(st.links[py] or {}) do
          if l[3] == n.attrs.href then
            local t = st.text[py]:sub(l[1], l[2]):gsub("[\128-\159]", " ")
            v.t.setCursorPos(side + l[1], py - v.scroll + 1)
            v.t.blit(t, near(st.pal, 0x111111, back):rep(#t), bg:rep(#t))
          end
        end
      end
    end
    if open then popup(v, st) end
  end
  F.caret(v)
end
local function redraw() for _, v in ipairs(env.views()) do pcall(env.redraw, v) end end
-- redraws only the field (and whatever is over it)
local function update(n)
  if n == bar then return env.bars() end
  if env.state and env.state() then return redraw() end
  for _, v in ipairs(env.views()) do
    local st = v.page and v.strip
    if st then
      local own
      for _, c in ipairs(st.ctls) do
        if c.n == n then own = c one(v, st, c)
        elseif own and c.a <= own.c and c.c >= own.a and c.b <= own.d and c.d >= own.b then one(v, st, c) end
      end
      F.caret(v)
    end
  end
end

-- ===== focus =====
local function locate(fr, n, y, seen)
  for _, k in ipairs(fr.kids) do
    local b = k.f.b
    local ctl = b.ctl or b.n
    if ctl and seen then seen[ctl] = true end
    if n and ctl == n then return y + k.y, k.f.h end
    if seen then for _, r in ipairs(k.f.runs or {}) do if r.b.link then seen[r.b.link] = true end end end
    local a, h = locate(k.f, n, y + k.y, seen)
    if a then return a, h end
  end
end
local function reveal(n)
  for _, v in ipairs(env.views()) do
    if v.page then
      local y, h, moved = env.into(v.page.fr, n)
      if moved then v.page.at, v.page.strip, v.strip = nil, nil, nil end
      if y then
        local ch = 12 / v.page.zoom
        local a = floor(y / ch + 0.5) + 1
        local z = max(a, floor((y + h) / ch + 0.5))
        local to = a <= v.scroll and a - 2 or z > v.scroll + v.h - 2 and z - v.h + 2
        if to then
          local lo, hi = env.limits(v)
          v.scroll = max(lo, min(hi, to))
        end
      end
    end
  end
end
local function emit(n, type, init) return not env.emit or env.emit(n, type, init) end
local function setFocus(n, byKey, stay)
  if focus and focus ~= n and focus.dirty then focus.dirty = nil emit(focus, "change") end
  if warned then warned = false env.status("") end
  if focus == n and not open then return end
  focus, open = n, nil
  keyed = n ~= nil and (byKey or isText(n))
  if n then
    n.own = nil
    if isText(n) then n.cur = min(n.cur or #value(n), #value(n)) end
  end
  if env.state then
    local _, _, styled = env.state()
    if n then n.own = styled end
  end
  if n and not stay then reveal(n) end
  redraw()
end
function F.blur() if focus or open then setFocus(nil) end end
local function warn(msg) env.status(msg) warned = true end
local function move(dir)
  local v = env.views()[1]
  if not v.page then return end
  local seen, order, at = {}, {}, nil
  locate(v.page.fr, nil, 0, seen)
  for _, n in ipairs(list) do
    if (seen[n] or n.tag == "a" and seen[n.attrs.href]) and not n.off and n.attrs.tabindex ~= "-1" then
      order[#order + 1] = n
      if n == focus then at = #order end
    end
  end
  if #order == 0 then return end
  setFocus(order[at and (at - 1 + dir) % #order + 1 or dir > 0 and 1 or #order], true)
  return true
end

-- ===== submit =====
local function utf8(s) return (s:gsub("[\128-\255]", function(c) local b = c:byte() return string.char(192 + floor(b / 64), 128 + b % 64) end)) end
-- body of the submit; multipart returns {body, type} (without file content)
local function payload(form, button, multipart)
  local out = {}
  local boundary = multipart and "----nexus" .. os.epoch("utc") .. math.random(1, 1e9)
  local function add(k, v, file)
    v = v:gsub("\r?\n", "\r\n")
    if not boundary then out[#out + 1] = W.urlencode(k) .. "=" .. W.urlencode(v) return end
    out[#out + 1] = "--" .. boundary .. "\r\nContent-Disposition: form-data; name=\"" .. utf8((k:gsub('"', "%%22"))) .. "\""
      .. (file and '; filename=""\r\nContent-Type: application/octet-stream' or "") .. "\r\n\r\n" .. utf8(v) .. "\r\n"
  end
  for _, n in ipairs(list) do
    local k, name = kind(n), n.attrs.name
    if n.ff == form and not n.off then
      if PUSH[k] then
        if n == button and k == "image" then
          local p = name and name .. "." or ""
          add(p .. "x", "0") add(p .. "y", "0")
        elseif n == button and name and name ~= "" then add(name, n.attrs.value or "") end
      elseif name and name ~= "" then
        if BOX[k] then if checked(n) then add(name, value(n)) end
        elseif k == "select" then
          local _, _, o = chosen(n)
          if o and not o.off then add(name, o.value) end
        elseif k == "file" then add(name, "", true)
        else add(name, value(n)) end
      end
    end
  end
  if not boundary then return table.concat(out, "&") end
  return {body = table.concat(out) .. "--" .. boundary .. "--\r\n", type = "multipart/form-data; boundary=" .. boundary}
end
local function missing(form)
  local group = {}
  for _, n in ipairs(list) do
    if n.ff == form and kind(n) == "radio" and checked(n) and n.attrs.name then group[n.attrs.name] = true end
  end
  for _, n in ipairs(list) do
    if n.ff == form and not n.off and n.attrs.required then
      local k, empty = kind(n), false
      if k == "checkbox" then empty = not checked(n)
      elseif k == "radio" then empty = not group[n.attrs.name or ""]
      elseif k == "select" then
        local _, _, o = chosen(n)
        empty = not o or o.value == ""
      elseif not PUSH[k] then empty = value(n) == "" end
      if empty then return n end
    end
  end
end
-- scripted: form.submit()/requestSubmit() from the script: the event already went (or does not exist), without validating or a button
local function submit(n, scripted)
  local form = n.ff
  if form and not scripted and not emit(form, "submit") then return end
  if not form then if env.scripted and env.scripted() then return end return warn(t("forms.field_needs_js")) end
  local button = SEND[kind(n)] and n
  if not button and not scripted then
    for _, q in ipairs(list) do if q.ff == form and SEND[kind(q)] then button = q break end end
  end
  if button and button.off then return end
  if not (scripted or form.attrs.novalidate or button and button.attrs.formnovalidate) then
    local bad = missing(form)
    if bad then
      setFocus(bad)
      return warn(t("forms.fill_field", {name = bad.attrs.placeholder or bad.attrs["aria-label"] or bad.attrs.name or ""}))
    end
  end
  local a = button or {attrs = {}}
  local action = a.attrs.formaction or form.attrs.action or ""
  local method = (a.attrs.formmethod or form.attrs.method or "get"):lower()
  if method == "dialog" then return end
  local u = action:match("^%s*$") and env.url():gsub("#.*", "") or W.resolve(env.base(), action)
  if not u or not u:match("^https?://") then return warn(t("forms.form_needs_js")) end
  local data = payload(form, button, method == "post" and (a.attrs.formenctype or form.attrs.enctype or ""):lower() == "multipart/form-data")
  setFocus(nil)
  if method == "post" then env.go(u, data) else env.go(u:gsub("%?.*$", "") .. "?" .. data) end
end

-- ===== use =====
local function check(n)
  if kind(n) == "radio" then
    for _, q in ipairs(list) do
      if q.ff == n.ff and kind(q) == "radio" and q.attrs.name == n.attrs.name then q.on = false end
    end
    n.on = true
  else n.on = not checked(n) end
  update(n)
  if kind(n) == "radio" then redraw() end
  emit(n, "input") emit(n, "change")
end
local function openSelect(n)
  local opts, i = chosen(n)
  if #opts == 0 then return end
  open, hi = n, i or 1
  redraw()
end
-- col, row, w: touch inside the box and its width (without them: label or keyboard)
local function activate(n, col, row, w)
  if n.off then return end
  local k, had = kind(n), focus == n
  if SEND[k] then submit(n)
  elseif k == "reset" then
    for _, q in ipairs(list) do if q.ff == n.ff then q.val, q.on, q.sel, q.cur = nil, nil, nil, nil end end
    setFocus(nil) redraw()
  elseif k == "file" then warn(t("forms.no_file_upload"))
  elseif BOX[k] then setFocus(n) check(n)
  elseif k == "select" then setFocus(n) openSelect(n)
  else
    local hs, vs = had and n.hs or 0, had and n.vs or 0
    setFocus(n)
    if k == "range" and col then
      local lo, up, st = span(n)
      n.val = tostring(min(up, lo + floor((up - lo) * col / max(1, w - 1) / st + 0.5) * st))
    elseif isText(n) and col and value(n) ~= "" then
      local x = max(0, col - (n.left or 0))
      if k == "textarea" then
        local lines = wrap(value(n), max(1, (n.iw or 2) - 1))
        local q = lines[max(1, min(#lines, vs + row + 1 - (n.top or 0)))]
        n.cur = q.from + min(x, q.len)
      else n.cur = min(#value(n), hs + x) end
    end
    update(n)
  end
end
-- touch on the page (x, y on screen); true = the form used it
function F.click(v, x, y, drawn)
  if open then
    local p, n = v.pop, open
    if p and x >= p.x and x < p.x + p.w and y >= p.y and y < p.y + p.h then
      local i = p.first + y - p.y
      if not options(n)[i].off then n.sel = i end
    end
    open = nil
    redraw()
    return true
  end
  local st = drawn or v.strip
  if not st then return end
  local px, py = x - sideOf(v), y - 1 + v.scroll
  for i = #st.ctls, 1, -1 do
    local c = st.ctls[i]
    if px >= c.a and px <= c.c and py >= c.b and py <= c.d then
      activate(c.n, px - c.x1, py - c.y1, c.x2 - c.x1 + 1)
      return true
    end
  end
  local hit
  for _, l in ipairs(st.links[py] or {}) do if px >= l[1] and px <= l[2] then hit = l[3] end end
  if type(hit) == "table" then
    local n = ids[hit.attrs["for"] or ""]
    if not hit.attrs["for"] then
      for _, q in ipairs(list) do
        local p = q.parent
        while p and p ~= hit do p = p.parent end
        if p then n = q break end
      end
    end
    if n and n.off ~= nil then activate(n) end
    return true
  end
  F.blur()
end
local function insert(n, s)
  if n.attrs.readonly then return end
  local k = kind(n)
  s = k == "textarea" and s:gsub("\r\n?", "\n") or s:gsub("[\r\n]+", " ")
  if k == "number" then s = s:gsub("[^%d%.,%-%+eE]", "") end
  local v = value(n)
  s = s:sub(1, max(0, num(n, "maxlength", 1e5) - #v))
  local c = min(n.cur or #v, #v)
  n.val, n.cur = v:sub(1, c) .. s .. v:sub(c + 1), c + #s
  update(n)
  if n ~= bar then n.dirty = true emit(n, "input") end
end
local function edit(n, key)
  local v = value(n)
  local c = min(n.cur or #v, #v)
  local area = kind(n) == "textarea"
  local ro = n.attrs.readonly
  if key == keys.left then c = max(0, c - 1)
  elseif key == keys.right then c = min(#v, c + 1)
  elseif key == keys.backspace and not ro then
    if c > 0 then n.val, c = v:sub(1, c - 1) .. v:sub(c + 1), c - 1 end
  elseif key == keys.delete and not ro then n.val = v:sub(1, c) .. v:sub(c + 2)
  elseif key == keys.u and ctrl and not ro then n.val, c = "", 0
  elseif key == keys.home or key == keys["end"] or area and (key == keys.up or key == keys.down) then
    local lines = area and wrap(v, max(1, (n.iw or 2) - 1)) or {{from = 0, len = #v}}
    local i = lineOf(lines, c)
    local q = lines[i]
    if key == keys.home then c = q.from
    elseif key == keys["end"] then c = q.from + q.len
    else
      local to = lines[i + (key == keys.up and -1 or 1)]
      if to then c = to.from + min(c - q.from, to.len) end
    end
  elseif key ~= keys.up and key ~= keys.down then return false end
  n.cur = c
  update(n)
  if n ~= bar and value(n) ~= v then n.dirty = true emit(n, "input") end
  return true
end
-- bar: when opened with the address, it comes selected (typing replaces, arrow keeps)
function F.open(text, all)
  setFocus(nil)
  bar = {tag = "input", attrs = {}, val = text, cur = #text, all = all and text ~= ""}
  env.bars()
end
function F.close() if bar then bar = nil env.bars() end end
-- writes the bar text over line 1, from column x
function F.drawBar(v, x, w, fg, bg)
  if not bar then return end
  local hs = bar.all and 0 or scrolled(bar, bar.cur, w)
  bar.hs, v.barHs, v.barX = hs, hs, x
  local t = bar.val:sub(hs + 1, hs + w)
  local f, b = fg:rep(w), bg:rep(w)
  if bar.all then f, b = bg:rep(#t) .. fg:rep(w - #t), fg:rep(#t) .. bg:rep(w - #t) end
  v.t.setCursorPos(x, 1)
  v.t.blit(pad(t, w), f, b)
  v.barCaret = {x + min(bar.cur - hs, w - 1), 1, HEX:find(fg, 1, true)}
end
-- touch on the bar: opens with the current address or places the cursor
function F.clickBar(v, x, address)
  if not bar then return F.open(address, true) end
  bar.cur, bar.all = max(0, min(#bar.val, v.barHs + x - v.barX)), false
  env.bars()
end
local function barKey(key)
  if key == keys.enter or key == keys.numPadEnter then
    local t = bar.val
    F.close()
    if t:find("%S") then env.enter(t) end
  elseif key == keys.tab or keys.escape and key == keys.escape then F.close()
  elseif bar.all and (key == keys.backspace or key == keys.delete) then
    bar.val, bar.cur, bar.all = "", 0, false
    env.bars()
  elseif bar.all and (key == keys.left or key == keys.right) then
    bar.cur, bar.all = key == keys.left and 0 or #bar.val, false
    env.bars()
  else
    if key == keys.home or key == keys["end"] or ctrl and key == keys.u then bar.all = false end
    edit(bar, key)
  end
end
local function press(key)
  local n, k = focus, kind(focus)
  if key == keys.tab then move(shift and -1 or 1) return true end
  if keys.escape and key == keys.escape then
    if emit(n, "keydown", {key = "Escape", keyCode = 27}) then setFocus(nil) end
    return true
  end
  local enter = key == keys.enter or key == keys.numPadEnter
  if not emit(n, "keydown", {key = enter and "Enter" or key == keys.backspace and "Backspace" or "", keyCode = enter and 13 or 0}) then return true end
  local d = (key == keys.up or key == keys.left) and -1 or (key == keys.down or key == keys.right) and 1
  if open then
    local last = #options(open)
    if d then hi = max(1, min(last, hi + d))
    elseif key == keys.home then hi = 1
    elseif key == keys["end"] then hi = last
    elseif enter then
      if not options(open)[hi].off then open.sel = hi end
      open = nil
    else return true end
    redraw()
    return true
  end
  if enter then
    if k == "textarea" then insert(n, "\n")
    elseif k == "select" then openSelect(n)
    elseif PUSH[k] then activate(n)
    elseif k == "a" then env.follow(n.attrs.href)
    else submit(n) end
    return true
  end
  if isText(n) then return edit(n, key) end
  if d and k == "select" then
    local opts, i = chosen(n)
    n.sel = max(1, min(#opts, (i or 1) + d))
    update(n)
    return true
  end
  if d and k == "range" then
    local lo, up, st = span(n)
    n.val = tostring(max(lo, min(up, tonumber(value(n)) + d * st)))
    update(n)
    return true
  end
  -- with focus, going back from the page by mistake would lose what was typed
  return key == keys.left or key == keys.right or key == keys.backspace
end
-- keyboard events (and the wheel over the open list); true = the form used it
function F.event(e)
  local k, a = e[1], e[2]
  if k == "key" or k == "key_up" then
    if a == keys.leftShift or a == keys.rightShift then shift = k == "key" return true end
    if a == keys.leftCtrl or a == keys.rightCtrl then ctrl = k == "key" return true end
    if k == "key_up" then return false end
    if bar then barKey(a) return true end
    if focus then return press(a) end
    return a == keys.tab and move(shift and -1 or 1) or false
  end
  if bar and (k == "char" or k == "paste") then
    if not ctrl then
      if bar.all then bar.val, bar.cur, bar.all = "", 0, false end
      insert(bar, a)
    end
    return true
  end
  if k == "mouse_scroll" and open then
    hi = max(1, min(#options(open), hi + a))
    redraw()
    return true
  end
  if not focus or k ~= "char" and k ~= "paste" then return false end
  if open or ctrl then return true end
  if isText(focus) and not env.views()[1].caret then reveal(focus) redraw() end
  if isText(focus) then insert(focus, a)
  elseif a == " " then
    local t = kind(focus)
    if BOX[t] then check(focus) elseif t == "select" then openSelect(focus) else activate(focus) end
  end
  return true
end
F.focus = setFocus
function F.visible() return keyed end
F.send = submit
function F.active() return focus end
return F
