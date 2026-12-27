-- paint: fragments -> letters and colours; then reduces to the 16 colours of the monitor
return function(V)
local M = {}
local CW, CH = 8, 12 -- CSS px per letter; they change with zoom
local Z = 1 -- screen px per CSS px
function M.scale() CW, CH, Z = V.cw, V.ch, V.zoom end
local floor, max, min = math.floor, math.max, math.min
local function rnd(x) return floor(x + 0.5) end
local function pack(r, g, b) return rnd(r * 255) * 65536 + rnd(g * 255) * 256 + rnd(b * 255) end
local function mix(c, a, under)
  if a >= 0.995 then return pack(c[1], c[2], c[3]) end
  local low, ub, k, z = under % 65536, under % 256, a * 255, 1 - a
  return floor(c[1] * k + (under - low) / 65536 * z + 0.5) * 65536 + floor(c[2] * k + (low - ub) / 256 * z + 0.5) * 256
    + floor(c[3] * k + ub * z + 0.5)
end
local function lum(c) return 0.3 * floor(c / 65536) + 0.59 * (floor(c / 256) % 256) + 0.11 * (c % 256) end
-- a colour that nearly vanishes over the photo: pulls it to white or black
local function readable(c, under)
  local l = lum(under)
  if math.abs(lum(c) - l) >= 70 then return c end
  return l < 140 and 0xF8F8F8 or 0x101010
end

local function shift(s, f)
  local dx, dy = 0, 0
  local function val(v, b) if type(v) == "function" then return v(b) end return type(v) == "number" and v or 0 end
  if s.tx then dx = val(s.tx, f.w) end
  if s.ty then dy = val(s.ty, f.h) end
  if s.pos == "relative" then
    if s.left and s.left ~= "auto" then dx = dx + val(s.left, 0) elseif s.right and s.right ~= "auto" then dx = dx - val(s.right, 0) end
    if s.top and s.top ~= "auto" then dy = dy + val(s.top, 0) elseif s.bottom and s.bottom ~= "auto" then dy = dy - val(s.bottom, 0) end
  end
  return dx, dy
end
-- keeps in each fragment how far it draws (to skip what is off screen)
function M.measure(f)
  local a, b = 0, f.h
  local art = f.b.repl or f.b.ctl or f.b.s.bgimg -- photo or field here or inside
  local clip = f.b.s.clip
  for _, k in ipairs(f.kids) do
    if not k.f.e0 then M.measure(k.f) end
    art = art or k.f.art
    if not clip then a, b = min(a, k.y + k.f.e0 + CH), max(b, k.y + k.f.e1 - CH) end
  end
  for _, r in ipairs(f.runs) do local e = r.y + (r.big or 1) * CH if e > b and not clip then b = e end end
  local _, dy = shift(f.b.s, f)
  f.e0, f.e1 = min(a, a + dy) - CH, max(b, b + dy) + CH
  f.art = art
  return max(1, min(4000, math.ceil((f.e1 - CH) / CH)))
end
local flatArt
local BAYER = {[0] = -4, 2, -2, 4, 1, -1, 3, -2, -3, 3, -3, 2, 2, -1, 1, -2}

-- logo or flat drawing: a few colours answer for almost everything (sample of up to ~600 points)
function flatArt(im)
  local px, al, cnt, top, all = im.px, im.a, {}, {}, 0
  for o = 1, im.w * im.h, max(1, floor(im.w * im.h / 600)) do
    local v = px[o]
    if v and (not al or al[o] > 0.5) then
      local k = floor(v / 1048576) * 256 + floor(v / 4096) % 16 * 16 + floor(v / 16) % 16
      cnt[k], all = (cnt[k] or 0) + 1, all + 1
    end
  end
  for _, n in pairs(cnt) do top[#top + 1] = n end
  table.sort(top, function(a, b) return a > b end)
  local sum = 0
  for i = 1, min(6, #top) do sum = sum + top[i] end
  return sum >= all * 0.85
end
-- shrinks the photo to the exact size on screen (only once)
function M.resample(im, tw, th, fit, tick)
  if im.exact then return im end
  local iw, ih, px, al = im.w, im.h, im.px, im.a
  local sx, sy, ox, oy = iw / tw, ih / th, 0, 0
  if fit == "cover" or fit == "contain" then
    local kx, ky = tw * 4 / iw, th * 4 / ih -- point = 4 x 4 px
    local k = fit == "cover" and max(kx, ky) or min(kx, ky)
    sx, sy = 4 / k, 4 / k
    ox, oy = (iw - tw * sx) / 2, (ih - th * sy) / 2
  end
  local nx, ny = max(1, min(4, floor(sx + 0.5))), max(1, min(4, floor(sy + 0.5)))
  local n = nx * ny
  local P, A, any = {}, {}, false
  -- the columns each point looks at: the same on every row
  local cols, whole = {}, not al
  for x = 0, tw - 1 do for xx = 0, nx - 1 do
    local ix = floor(ox + x * sx + (xx + 0.5) * sx / nx)
    cols[#cols + 1] = ix + 1
    if ix < 0 or ix >= iw then whole = false end
  end end
  for y = 0, th - 1 do
    if tick and y % 8 == 0 then tick() end
    local rows = whole and {}
    for yy = 0, whole and ny - 1 or -1 do
      local iy = floor(oy + y * sy + (yy + 0.5) * sy / ny)
      if iy < 0 or iy >= ih then rows = nil break end
      rows[yy + 1] = iy * iw
    end
    if rows then -- opaque and all inside: sums the three channels without taking the colours apart
      local at, o = 0, y * tw
      for x = 1, tw do
        local all, low, blue, got = 0, 0, 0, 0
        for i = 1, ny do
          local from = rows[i]
          for j = at + 1, at + nx do
            local v = px[from + cols[j]]
            if v then all, low, blue, got = all + v, low + v % 65536, blue + v % 256, got + 1 end
          end
        end
        at = at + nx
        local r, g = (all - low) / 65536, (low - blue) / 256
        if got > 0 then P[o + x] = (r - r % got) / got * 65536 + (g - g % got) / got * 256 + (blue - blue % got) / got
        else P[o + x] = 0 end
        A[o + x] = got / n
        if got < n then any = true end
      end
    end
    for x = 0, rows and -1 or tw - 1 do
      local r, g, b, a = 0, 0, 0, 0
      for yy = 0, ny - 1 do
        local iy = floor(oy + y * sy + (yy + 0.5) * sy / ny)
        if iy >= 0 and iy < ih then
          for xx = 0, nx - 1 do
            local ix = floor(ox + x * sx + (xx + 0.5) * sx / nx)
            if ix >= 0 and ix < iw then
              local o = iy * iw + ix + 1
              local v, w = px[o], al and al[o] or 1
              if v and w > 0 then r, g, b, a = r + floor(v / 65536) * w, g + floor(v / 256) % 256 * w, b + v % 256 * w, a + w end
            end
          end
        end
      end
      local o = y * tw + x + 1
      P[o] = a > 0 and floor(r / a) * 65536 + floor(g / a) * 256 + floor(b / a) or 0
      A[o] = a / n
      if a < n * 0.99 then any = true end
    end
  end
  return {w = tw, h = th, px = P, a = any and A or nil, dith = not flatArt(im)}
end

-- where the image falls, in points (4x4 px), inside letters x1..x2 / y1..y2 of the box; what spills past by rounding goes to the next letter (never flattened)
local function place(px, py, w, h, x1, y1, x2, y2)
  local dw, dh = CW / 2, CH / 3 -- one point
  local tw, th = max(1, rnd(w / dw)), max(1, rnd(h / dh))
  local gx, gy = rnd(px / dw), rnd(py / dh)
  -- an icon stays inside its letters (next to the text); a big drawing goes at the right point
  if w <= 6 * CW then gx = max(x1 * 2, min(x2 * 2 - tw, gx)) end
  if h <= 4 * CH then gy = max(y1 * 3, min(y2 * 3 - th, gy)) end
  return gx, gy, tw, th
end

-- small one-colour icon: coverage threshold (the largest that still keeps the stroke's ink)
local function hard(im)
  local px, al = im.px, im.a
  if not al or im.h > 10 then return nil end
  local lo, hi, ink, list = {255, 255, 255}, {0, 0, 0}, 0, {}
  for o = 1, im.w * im.h do
    local a, v = al[o], px[o]
    if v and a > 0.1 then
      for i, c in ipairs{floor(v / 65536), floor(v / 256) % 256, v % 256} do lo[i], hi[i] = min(lo[i], c), max(hi[i], c) end
      ink, list[#list + 1] = ink + a, a
    end
  end
  local tiny = im.w <= 6 and im.h <= 6 -- so small that the colour matters less than the shape
  for i = 1, 3 do if not tiny and hi[i] - lo[i] > 48 then return nil end end
  for _, t in ipairs{0.45, 0.35, 0.28} do
    local n = 0
    for _, a in ipairs(list) do if a >= t then n = n + 1 end end
    if n >= ink then return t end
  end
  return 0.22
end

-- paints the lines T0..T1; getimg(box, widthPx, heightPx, pointsX, pointsY) -> image or nil
function M.paint(root, cols, T0, T1, getimg)
  local tick = function() end
  local h = T1
  local ch, fg, bg, bits, bc, links, sub, corner = {}, {}, {}, {}, {}, {}, {}, {}
  local ico = {} -- background of the letters that have only a small icon: the text goes in front
  local ctls, want = {}, {} -- fields (for forms.lua) and their colours
  for y = T0, T1 do
    local a, b, c = {}, {}, {}
    for x = 1, cols do a[x], b[x], c[x] = " ", 0, 0xFFFFFF end
    ch[y], fg[y], bg[y], bits[y], bc[y], links[y], sub[y], corner[y], ico[y] = a, b, c, {}, {}, {}, {}, {}, {}
  end
  -- fn(colour below, x, y); over = the same as a table when it depends only on the colour below
  local function fill(x1, y1, x2, y2, clip, fn, solid, opaque, over)
    x1, x2 = max(x1, clip[1]), min(x2, clip[3])
    y1, y2 = max(y1, clip[2]), min(y2, clip[4])
    for y = max(T0, y1 + 1), min(T1, y2) do
      local r, c, b, sb = bg[y], ch[y], bits[y], sub[y]
      local co, ic = corner[y], ico[y]
      local stale = solid and (next(co) or next(ic)) -- most rows have neither
      if over then for x = max(1, x1 + 1), min(cols, x2) do
        local v, q = over[r[x]], sb[x]
        r[x] = v
        if q then
          if opaque then sb[x] = nil
          else q[1], q[2], q[3], q[4], q[5], q[6] = over[q[1]], over[q[2]], over[q[3]], over[q[4]], over[q[5]], over[q[6]] end
        end
        if solid then c[x] = " " b[x] = nil end
        if stale then co[x], ic[x] = nil end
      end
      else for x = max(1, x1 + 1), min(cols, x2) do
        r[x] = fn(r[x], x, y)
        local q = sb[x]
        if q then if opaque then sb[x] = nil else for i = 1, 6 do q[i] = fn(q[i], x, y) end end end
        if solid then c[x] = " " b[x] = nil end
        if stale then co[x], ic[x] = nil end
      end end
    end
  end
  local function linked(x1, y1, x2, y2, clip, link)
    x1, x2 = max(x1, clip[1]), min(x2, clip[3])
    for r = max(T0, y1 + 1, clip[2] + 1), x2 > x1 and min(T1, y2, clip[4]) or 0 do links[r][#links[r] + 1] = {x1 + 1, x2, link} end
  end
  -- image already shrunk: 2x3 points per letter
  local function picture(im, gx, gy, clip, op, sharp, icon, round, deco)
    local iw, ih, px, al, dith = im.w, im.h, im.px, im.a, im.dith
    local X1, X2 = max(floor(gx / 2), clip[1], 0), min(math.ceil((gx + iw) / 2), clip[3], cols)
    local Y1, Y2 = max(floor(gy / 3), clip[2], T0 - 1), min(math.ceil((gy + ih) / 3), clip[4], T1)
    -- icon/logo with the same brightness as the background disappears: lightens or darkens the whole drawing
    local tint, keep
    if icon then
      local mine, n, theirs, m = 0, 0, 0, 0
      local lo, hi = 255, 0
      for o = 1, iw * im.h do
        if px[o] and (al and al[o] or 1) > 0.5 then
          local l = lum(px[o])
          mine, n, lo, hi = mine + l, n + 1, min(lo, l), max(hi, l)
        end
      end
      for y = Y1 + 1, Y2 do for x = X1 + 1, X2 do theirs, m = theirs + lum(bg[y][x]), m + 1 end end
      if n > 0 and m > 0 and hi - lo < 90 and math.abs(mine / n - theirs / m) < 60 then tint, keep = theirs / m < 140 and 255 or 0, hi - lo < 16 and 0 or 0.2 end -- a single shade becomes it exactly
    end
    local thr, small = hard(im), iw <= 10 and ih <= 10
    if not thr and sharp then thr = 0.3 end
    local plain = not al and op == 1 and not round and not tint
    if plain and dith then -- the pattern follows the image, not the screen: applied once
      for o = 1, iw * ih do
        local v = px[o]
        if v then
          local d = BAYER[(o - 1) % iw % 4 + floor((o - 1) / iw) % 4 * 4]
          local r, g, b = max(0, min(255, floor(v / 65536) + d)), max(0, min(255, floor(v / 256) % 256 + d)), max(0, min(255, v % 256 + d))
          px[o] = floor(min(255, r - r % 6 + 3)) * 65536 + floor(min(255, g - g % 6 + 3)) * 256 + floor(min(255, b - b % 6 + 3))
        end
      end
      im.dith, dith = nil, nil
    end
    -- letters whose 6 points are all opaque or all empty need no blending
    local solid = op == 1 and not round and not tint and not dith
    -- the mean colour of each letter, kept with the image while it falls on the same points
    local at = (gx % 2) + (gy % 3) * 2
    if im.at ~= at then im.at, im.mean = at, {} end
    local mean = im.mean
    local quick = plain or al
    for y = Y1 + 1, Y2 do
      local B, S, C, bt = bg[y], sub[y], ch[y], bits[y]
      local cy = (y - 1) * 3 - gy
      for x = X1 + 1, X2 do
        local q, under, base = nil, S[x], B[x]
        local line = not under and bt[x] -- edge stroke that was already there stays underneath
        local R, G, U, hit, avg = 0, 0, 0, false, nil
        local cx = (x - 1) * 2 - gx
        local inside, o = quick and cx >= 0 and cx + 1 < iw and cy >= 0 and cy + 2 < ih, cy * iw + cx + 1
        local hole = false
        if inside and al then
          local a1, a2, a3, a4, a5, a6 = al[o], al[o + 1], al[o + iw], al[o + iw + 1], al[o + 2 * iw], al[o + 2 * iw + 1]
          inside = solid and a1 >= 0.99 and a2 >= 0.99 and a3 >= 0.99 and a4 >= 0.99 and a5 >= 0.99 and a6 >= 0.99
          hole = a1 <= 0.01 and a2 <= 0.01 and a3 <= 0.01 and a4 <= 0.01 and a5 <= 0.01 and a6 <= 0.01
        end
        if inside and not hole then
          local p1, p2, p3, p4, p5, p6 = px[o], px[o + 1], px[o + iw], px[o + iw + 1], px[o + 2 * iw], px[o + 2 * iw + 1]
          inside = p1 and p2 and p3 and p4 and p5 and p6
          if inside then
            hit, q = true, {p1, p2, p3, p4, p5, p6}
            avg = mean[o]
            if not avg then -- the three channels summed without taking the colours apart
              local low = p1 % 65536 + p2 % 65536 + p3 % 65536 + p4 % 65536 + p5 % 65536 + p6 % 65536
              U = p1 % 256 + p2 % 256 + p3 % 256 + p4 % 256 + p5 % 256 + p6 % 256
              R, G = (p1 + p2 + p3 + p4 + p5 + p6 - low) / 65536, (low - U) / 256
              avg = (R - R % 6) / 6 * 65536 + (G - G % 6) / 6 * 256 + (U - U % 6) / 6
              mean[o] = avg
            end
          end
        end
        if not inside then q = {} end
        for i = 0, (inside or hole) and -1 or 5 do
          local xx, yy = cx + i % 2, cy + floor(i / 2)
          local o = yy * iw + xx + 1
          local a = al and al[o] or 1
          if xx < 0 or xx >= iw or yy < 0 or yy >= ih then a = 0 end
          if thr then a = a >= thr and 1 or 0 end
          a = a * op
          if round then
            -- round photo: points outside the ellipse keep the colour below
            local ex, ey = (xx + 0.5) * round[1] - 1, (yy + 0.5) * round[2] - 1
            if ex * ex + ey * ey > 1 then a = 0 end
          end
          local u = under and under[i + 1] or line and floor(line / 2 ^ i) % 2 == 1 and bc[y][x] or base
          local r, g, b = floor(u / 65536), floor(u / 256) % 256, u % 256
          if a > 0.01 and px[o] then
            hit = true
            local v = px[o]
            local vr, vg, vb = floor(v / 65536), floor(v / 256) % 256, v % 256
            if tint then local t = tint * (1 - keep) vr, vg, vb = vr * keep + t, vg * keep + t, vb * keep + t end
            if a < 0.99 then local z = 1 - a vr, vg, vb = vr * a + r * z, vg * a + g * z, vb * a + b * z end
            if dith then
              local d = BAYER[xx % 4 + yy % 4 * 4]
              vr, vg, vb = max(0, min(255, vr + d)), max(0, min(255, vg + d)), max(0, min(255, vb + d))
              vr, vg, vb = min(255, vr - vr % 6 + 3), min(255, vg - vg % 6 + 3), min(255, vb - vb % 6 + 3)
            end
            r, g, b = floor(vr), floor(vg), floor(vb)
            u = r * 65536 + g * 256 + b
          end
          q[i + 1] = u
          R, G, U = R + r, G + g, U + b
        end
        if hit and not ((small or deco) and C[x] ~= " ") and not (deco and bt[x]) then
          if small then ico[y][x] = ico[y][x] or base end
          S[x] = q
          B[x] = avg or floor(R / 6) * 65536 + floor(G / 6) * 256 + floor(U / 6)
          C[x] = " "
          bt[x] = nil
        end
      end
    end
  end
  local function flat(c, op)
    local a = c[4] * op
    local over = setmetatable({}, {__index = function(t, u) local v = mix(c, a, u) t[u] = v return v end})
    return function(u) return over[u] end, a > 0.5, a >= 0.995, over
  end
  local function gradient(g, x1, y1, w, hh, op)
    local rad = math.rad(g.ang)
    local dx, dy = math.sin(rad), -math.cos(rad)
    local W, Hh = w * CW, hh * CH
    local len = math.abs(W * dx) + math.abs(Hh * dy)
    local st, memo, last = {}, {}, 0
    for i, s in ipairs(g.stops) do -- position as a fraction; never before the previous stop
      local p = s[2]
      if type(p) == "function" then p = p(len) end
      p = len > 0 and p / len or 0
      last = i == 1 and p or max(last, p)
      st[i] = {s[1], last}
    end
    return function(u, x, y)
      local px, py = (x - 0.5 - x1) * CW - W / 2, (y - 0.5 - y1) * CH - Hh / 2
      local t = len > 0 and (px * dx + py * dy) / len + 0.5 or 0
      t = max(0, min(1, t))
      local i, n = 0, #st
      while i < n and t > st[i + 1][2] do i = i + 1 end -- stretch by the exact t: a hard cut stays in place
      t = floor(t * 12 + 0.5) / 12
      local k = u * 4096 + i * 16 + rnd(t * 12)
      local v = memo[k]
      if v then return v end
      local a, b = st[max(i, 1)], st[min(i + 1, n)]
      local q = b[2] > a[2] and max(0, min(1, (t - a[2]) / (b[2] - a[2]))) or 0
      local c1, c2 = a[1], b[1]
      local al = c1[4] + (c2[4] - c1[4]) * q
      local c = {}
      for i = 1, 3 do c[i] = al > 0 and (c1[i] * c1[4] * (1 - q) + c2[i] * c2[4] * q) / al or 0 end
      v = mix(c, al * op, u)
      memo[k] = v
      return v
    end
  end
  -- title: each letter takes 1 to 3 columns and lv (2 or 3) rows of 2x3 points
  local function bigText(x, y, t, s, link, clip, op, lv)
    local top, p = rnd(y / CH) + 1, rnd(x / CW)
    local c, a = s.color, s.color[4] * op
    local x1, x2 = max(p, clip[1], 0) + 1, p
    for i = 1, #t do
      local ch1 = t:sub(i, i)
      local g, wide, w = V.glyph(ch1, lv)
      if ch1 == " " then w = 1 end
      for cx = 0, (w or 1) - 1 do
        p = p + 1
        if p > clip[1] and p <= clip[3] and p >= 1 and p <= cols then
          x2 = p
          for cy = 0, lv - 1 do
            local r = top + cy
            if r >= T0 and r <= T1 and r > clip[2] and r <= clip[4] then
              if s.tbg then bg[r][p] = mix(s.tbg, s.tbg[4] * op, bg[r][p]) end
              local q, v = sub[r][p], 0
              local col = g and mix(c, a, bg[r][p])
              if q then col = col and readable(col, bg[r][p]) end
              -- over a photo: flat background in the letter, otherwise the photo's tones eat the drawing
              local flatbg = q and bg[r][p]
              for d = 0, g and 5 or -1 do
                local px, py = cx * 2 + d % 2, cy * 3 + floor(d / 2)
                local lit = px < wide and floor(g[py + 1] / 2 ^ (wide - 1 - px)) % 2 == 1
                if q then q[d + 1] = lit and col or flatbg elseif lit then v = v + 2 ^ d end
              end
              ch[r][p] = " "
              if v > 0 then bits[r][p], bc[r][p] = v, col else bits[r][p] = nil end
            end
          end
        end
      end
    end
    if link and x2 >= x1 then
      for r = max(T0, top), min(T1, top + lv - 1) do links[r][#links[r] + 1] = {x1, x2, link} end
    end
  end
  local unders = {} -- underlines: only at the end is it known whether the bottom line stayed free
  local function text(x, y, t, s, link, clip, op)
    local r = rnd(y / CH) + 1
    if r < T0 or r > T1 or r <= clip[2] or r > clip[4] then return end
    local c0 = rnd(x / CW)
    local C, F, B, b2 = ch[r], fg[r], bg[r], bits[r]
    local c, a = s.color, s.color[4] * op
    local x1, x2
    for i = 1, #t do
      local p = c0 + i
      if p > clip[1] and p <= clip[3] and p >= 1 and p <= cols then
        if s.tbg then B[p] = mix(s.tbg, s.tbg[4] * op, B[p]) end
        local g = t:sub(i, i)
        if corner[r][p] then B[p], corner[r][p], b2[p] = corner[r][p], nil, nil end
        if g ~= " " and ico[r][p] then B[p], sub[r][p] = ico[r][p], nil end
        if g ~= " " then C[p], F[p], b2[p] = g, mix(c, a, B[p]), nil if sub[r][p] then F[p] = readable(F[p], B[p]) end end
        x1 = x1 or p
        x2 = p
      end
    end
    if link and x1 then links[r][#links[r] + 1] = {x1, x2, link} end
    if s.deco and x1 then unders[#unders + 1] = {r + 1, x1, x2, s.color, clip, op} end
  end
  local TOP, BOT, LEFT, RIGHT = {1, 2}, {16, 32}, {1, 4, 16}, {2, 8, 32}
  local function edge(x, y, set, col, clip, op, w)
    if x < 1 or x > cols or y < T0 or y > T1 or x <= clip[1] or x > clip[3] or y <= clip[2] or y > clip[4] or ch[y][x] ~= " " then return end
    local dots = sub[y][x]
    if dots then -- over a photo: paints its points
      for _, q in ipairs(set) do local _, i = math.frexp(q) dots[i] = mix(col, col[4] * op, dots[i]) end
      return
    end
    local v = bits[y][x] or 0
    for _, q in ipairs(set) do if floor(v / q) % 2 == 0 then v = v + q end end
    local c = mix(col, col[4] * op, bg[y][x])
    if w and w <= 1.5 and math.abs(lum(c) - lum(bg[y][x])) < 80 then c = mix(col, col[4] * op * 0.65, bg[y][x]) end
    bits[y][x], bc[y][x] = v, c
  end
  -- rounded corner: removes the points outside, which keep the colour below
  local TRIM = {{1, 7}, {2, 11}, {16, 52}, {32, 56}}
  local function roundBox(x1, y1, x2, y2, clip, size, paintBox)
    local cs, keep, photo = {{x1 + 1, y1 + 1}, {x2, y1 + 1}, {x1 + 1, y2}, {x2, y2}}, {}, {}
    for i, p in ipairs(cs) do
      local x, y = p[1], p[2]
      if x >= 1 and x <= cols and y >= T0 and y <= T1 and x > clip[1] and x <= clip[3] and y > clip[2] and y <= clip[4] then
        local q = sub[y][x]
        if q then photo[i] = {q[1], q[2], q[3], q[4], q[5], q[6]} else keep[i] = bg[y][x] end
      end
    end
    paintBox()
    local done = {}
    for i, p in ipairs(cs) do
      local x, y, under = p[1], p[2], keep[i]
      if under and not sub[y][x] and ch[y][x] == " " and bg[y][x] ~= under then
        local k = y * 1024 + x
        local d = done[k] or {x, y, under, bg[y][x], 63}
        done[k] = d
        d[5] = d[5] - TRIM[i][size]
      end
    end
    for i, old in pairs(photo) do -- over a photo: returns the points outside the corner
      local x, y = cs[i][1], cs[i][2]
      if ch[y][x] == " " then
        local b, q = bg[y][x], sub[y][x]
        if not q then q = {b, b, b, b, b, b} sub[y][x] = q end
        for k = 1, 6 do if floor(TRIM[i][size] / 2 ^ (k - 1)) % 2 == 1 then q[k] = old[k] end end
      end
    end
    for _, d in pairs(done) do
      local x, y = d[1], d[2]
      bg[y][x], bits[y][x], bc[y][x], corner[y][x] = d[3], d[5], d[4], d[4]
    end
  end
  -- small boxes drawn by points (a disc, the bars of a menu button) take an odd number of points
  -- around the point of their centre, so that shapes with the same centre stay concentric
  local function odd(px, unit) return 2 * floor(px / unit / 2) + 1 end
  local function disc(x, y, w, h, col, clip, op)
    local dw, dh = CW / 2, CH / 3
    local nx, ny = odd(w, dw), odd(h, dh)
    local cx, cy = floor((x + w / 2) / dw), floor((y + h / 2) / dh)
    for r = floor((cy - (ny - 1) / 2) / 3) + 1, floor((cy + (ny - 1) / 2) / 3) + 1 do
      for p = floor((cx - (nx - 1) / 2) / 2) + 1, floor((cx + (nx - 1) / 2) / 2) + 1 do
        local set = {}
        for i = 0, 5 do
          local ex, ey = ((p - 1) * 2 + i % 2 - cx) / nx, ((r - 1) * 3 + floor(i / 2) - cy) / ny
          if ex * ex + ey * ey <= 0.25 then set[#set + 1] = 2 ^ i end
        end
        if #set == 6 then fill(p - 1, r - 1, p, r, clip, (flat(col, op)))
        elseif #set > 0 and r >= T0 and r <= T1 and p >= 1 and p <= cols then
          local b = bg[r][p]
          if ch[r][p] == " " and not sub[r][p] then sub[r][p] = {b, b, b, b, b, b} end
          edge(p, r, set, col, clip, op)
        end
      end
    end
  end
  local function isBar(f)
    if f.h * Z > 3 then return false end
    local s = f.b.s
    return s.bg and not s.hid and f.w * Z >= 6 and f.w * Z <= 32 and #f.kids == 0 and #f.runs == 0
  end
  -- equal bars one above the other get the same whole number of points between them, centred as a group:
  -- dy = from the top of the bar to where it is drawn
  local function stack(f)
    local list
    for _, k in ipairs(f.kids) do if isBar(k.f) then list = list or {} k.f.dy, list[#list + 1] = nil, k end end
    if not list then return end
    local dh = CH / 3
    table.sort(list, function(a, b) if a.x ~= b.x then return a.x < b.x end return a.y < b.y end)
    local i = 1
    while i <= #list do
      local a, j = list[i], i
      while list[j + 1] and list[j + 1].x == a.x and list[j + 1].f.w == a.f.w do j = j + 1 end
      local n, z = j - i, list[j]
      local pitch = n > 0 and max(2, rnd((z.y - a.y) / n / dh)) * dh or 0
      local top = (a.y + z.y + z.f.h) / 2 - n * pitch / 2
      for q = i, n > 0 and j or 0 do list[q].f.dy = top + (q - i) * pitch - list[q].y end -- a lone bar stays a line of the letter
      i = j + 1
    end
  end
  local function bar(f, x, y, col, clip, op)
    local dw, n = CW / 2, odd(f.w, CW / 2)
    local c0, r = floor((x + f.w / 2) / dw) - (n - 1) / 2, floor((y + f.dy) / (CH / 3))
    for c = c0, c0 + n - 1 do edge(floor(c / 2) + 1, floor(r / 3) + 1, {2 ^ (c % 2 + r % 3 * 2)}, col, clip, op) end
  end
  local function textless(f)
    if #f.runs > 0 then return false end
    for _, k in ipairs(f.kids) do if not textless(k.f) then return false end end
    return true
  end
  -- small box with text in the middle (button, badge, field): the text does not leave the line (its neighbours are on it); the background fits around it
  local function centre(f, y, y1, y2)
    local first, last, top, bot, seen = nil, nil, 1e9, -1e9, 0
    local function scan(g, gy)
      if g.b.repl then if g.h > 2 * CH then seen = 99 end return end
      for _, r in ipairs(g.runs) do
        if r.big then seen = 99 return end
        local row = rnd((gy + r.y) / CH)
        first, last = min(first or row, row), max(last or row, row)
        top, bot = min(top, r.y + gy - y), max(bot, r.y + gy - y + CH)
      end
      for _, k in ipairs(g.kids) do
        seen = seen + 1
        if seen > 8 then return end
        scan(k.f, gy + k.y)
      end
    end
    scan(f, y)
    if seen > 8 or not first then return y1, y2 end
    -- 2-line frame with text on one of them: the border would run through the text
    if y2 - y1 == 2 and first == last and f.b.s.b1 > 0 and f.b.s.b3 > 0 then return first, last + 1, true end
    if math.abs(top - (f.h - bot)) > CW then return y1, y2 end
    local spare = y2 - y1 - (last - first + 1)
    if spare < 0 or spare == 1 and y2 - y1 > 2 and first >= y1 and last < y2 then return y1, y2 end
    local around = floor(spare / 2)
    return first - around, last + 1 + around
  end
  local context
  local function one(f, x, y, clip, op, list)
    if y + f.e1 < (T0 - 1) * CH or y + f.e0 > T1 * CH then return end
    local s = f.b.s
    local x1, y1, x2, y2 = rnd(x / CW), rnd(y / CH), rnd((x + f.w) / CW), rnd((y + f.h) / CH)
    if x2 == x1 and f.w * Z >= 3 then x2 = x1 + 1 end
    if y2 == y1 and f.h * Z >= 6 then y2 = y1 + 1 end
    if f.h * Z <= 3 then y2 = y1 end -- stroke (tab underline, separator): never a band of a whole line
    if f.b.repl and f.h * Z >= 6 and f.h * Z <= 20 then y1 = floor((y + f.h / 2) / CH) y2 = y1 + 1 end -- on its middle line
    local field, texted = false, false
    if not s.hid then
      local boxed = s.bg or s.grad or s.b1 > 0 and s.b3 > 0
      if boxed and not f.b.root and y2 - y1 >= 2 and y2 - y1 <= 6 then y1, y2, texted = centre(f, y, y1, y2) end
      -- on a single line, a top and bottom border would strike through the text: it becomes background
      field = y2 - y1 == 1 and (f.b.field or s.out == "atom" and s.b1 > 0 and s.b3 > 0)
      local bgc = s.bg or field and s.bc1 and {s.bc1[1], s.bc1[2], s.bc1[3], s.bc1[4] * 0.3}
      local function back()
        if bgc and x2 > x1 then
          if y2 == y1 and f.h > 0 and bgc[4] * op > 0.05 then
            local row, set = y1 + 1, TOP
            if row > clip[4] then row, set = y1, BOT end -- at the foot of a box that is cut
            for p = max(x1 + 1, 1), min(x2, cols) do edge(p, row, set, bgc, clip, op) end -- thin line made with a background
          else
            local fn, solid, opq, over = flat(bgc, op)
            -- one-line field with the page colour: darkens so it shows
            if field and bgc[4] > 0.05 then
              local page = fn
              over = nil
              fn = function(u) local v = page(u) if math.abs(lum(v) - lum(u)) < 20 then v = mix({0.5, 0.5, 0.55}, 0.25, u) end return v end
            end
            fill(x1, y1, x2, y2, clip, fn, solid, opq, over)
          end
        end
        if s.grad then fill(x1, y1, x2, y2, clip, gradient(s.grad, x1, y1, x2 - x1, y2 - y1, op), s.grad.stops[1][1][4] > 0.5) end
      end
      local rad = s.radius and (type(s.radius) == "function" and s.radius(min(f.w, f.h)) or s.radius) or 0
      if f.dy and isBar(f) then bar(f, x, y, s.bg, clip, op)
      elseif s.bg and rad >= min(f.w, f.h) * 0.45 and math.abs(f.w - f.h) <= 2 and f.h * Z >= 20 and f.w * Z <= 48 and textless(f) then
        disc(x, y, f.w, f.h, s.bg, clip, op)
      elseif rad * Z >= 6 and (s.bg or s.grad) and x2 - x1 >= 2 and y2 - y1 >= 2 then
        roundBox(x1, y1, x2, y2, clip, rad * Z >= 14 and y2 - y1 >= 2 and 2 or 1, back)
      else back() end
      local bi = s.bgimg
      if bi and getimg and f.w * Z >= 6 and f.h * Z >= 6 and x2 > x1 and y2 > y1 then
        local function size(v, all) if type(v) == "function" then return v(all) end return v end
        local w, h = size(bi.bw, f.w) or f.w, size(bi.bh, f.h)
        if not h then h = bi.bw and w < f.w and min(f.h, w) or f.h end
        local im, X, Y, X9, Y9, GX, GY, pad
        local function ask()
          -- 1px of slack: 100% of the box occupies the same cells as it does
          X = w >= f.w - 1 and x1 or floor((x + (f.w - w) * bi.pos[1] + bi.pos[3]) / CW + 0.5)
          Y = h >= f.h - 1 and y1 or floor((y + (f.h - h) * bi.pos[2] + bi.pos[4]) / CH + 0.5)
          X9 = w >= f.w - 1 and x2 or X + max(1, floor(w / CW + 0.5))
          Y9 = h >= f.h - 1 and y2 or Y + max(1, floor(h / CH + 0.5))
          local tw, th
          if w <= f.w + 1 and h <= f.h + 1 and not (bi.s.fit == "cover") then -- fits the box: exact point
            pad = 1
            GX, GY, tw, th = place(x + (f.w - w) * bi.pos[1] + bi.pos[3], y + (f.h - h) * bi.pos[2] + bi.pos[4], w, h, x1, y1, x2, y2)
          else pad, GX, GY, tw, th = 0, X * 2, Y * 3, (X9 - X) * 2, (Y9 - Y) * 3 end
          im = getimg(bi, w, h, tw, th)
        end
        ask()
        -- without background-size the image's size applies; much bigger than the box: a sheet of icons, or a cover if the box is big
        if im and bi.natural and im.nw then
          if im.nw > f.w * 1.2 or im.nh > f.h * 1.2 then
            if f.w >= 200 and f.h >= 100 then bi.s.fit, bi.natural = "cover", nil ask() else im = nil end
          elseif im.nw < f.w * 0.9 or im.nh < f.h * 0.9 then w, h = min(f.w, im.nw), min(f.h, im.nh) ask() end
        end
        if im then picture(im, GX, GY, {max(clip[1], x1 - pad), max(clip[2], y1 - pad), min(clip[3], x2 + pad), min(clip[4], y2 + pad)}, op, false, f.h * Z <= 64 and not f.b.deco) end
      end
      if f.b.repl then
        local rp, small = f.b.repl, f.w * Z <= 40 or f.h * Z <= 24
        local bx2, by2 = max(x2, x1 + 1), max(y2, y1 + 1)
        local gx, gy, tw, th = place(x, y, f.w, f.h, x1, y1, bx2, by2)
        local im = (f.b.src or f.b.svg) and getimg and f.w * Z >= 6 and f.h * Z >= 6 and getimg(f.b, f.w, f.h, tw, th)
        local alt, sharp = f.b.alt or ""
        if im and im.words and f.h * Z <= 32 and alt ~= "" then
          local c = im.px[floor(im.h / 5) * im.w + floor(im.w * 0.93) + 1] or 0x555555
          local col = {floor(c / 65536) / 255, floor(c / 256) % 256 / 255, c % 256 / 255, 1}
          local t = alt:gsub(":", ""):sub(1, bx2 - x1)
          local row = y1 + floor((by2 - y1 - 1) / 2)
          fill(x1, row, bx2, row + 1, clip, flat(col, op), true)
          text(x1 * CW + floor((bx2 - x1 - #t) / 2) * CW, row * CH, t, {color = lum(c) > 150 and {0.1, 0.1, 0.1, 1} or {1, 1, 1, 1}}, f.b.link, clip, op)
          if f.b.link and links[row + 1] then links[row + 1][#links[row + 1] + 1] = {x1 + 1, bx2, f.b.link} end
          im = false
        elseif im and im.exact and im.a and im.h <= 12 then
          -- strokes thinner than a point turn into blur: uses the name, or thickens the drawing
          local soft, all = 0, 0
          for o = 1, im.w * im.h do local v = im.a[o] if v > 0.1 then all = all + 1 if v < 0.75 then soft = soft + 1 end end end
          if soft > all * 0.8 and alt ~= "" and #alt <= bx2 - x1 then
            text(x1 * CW + floor((bx2 - x1 - #alt) / 2) * CW, (y1 + floor((by2 - y1 - 1) / 2)) * CH, alt, s.color[4] > 0.3 and s or {color = {0.25, 0.25, 0.28, 1}}, f.b.link, clip, op)
            im = false
          elseif soft > all * 0.8 and alt == "" and f.w >= 3 * f.h then im = false
          end
        end
        if im then
          -- loose stroke behind a title: keeps its colour and does not erase the text already there
          local deco = alt == "" and s.pos == "absolute" and f.h * Z <= 64 and f.w > 4 * f.h
          picture(im, gx, gy, clip, op, sharp, not deco and f.h * Z <= 64 and (rp == "svg" or (f.b.src or ""):find("%.svg")),
            rad >= min(f.w, f.h) * 0.45 and f.h > 3 * CH and {2 / im.w, 2 / im.h}, deco)
          if f.b.link then linked(x1, y1, bx2, by2, clip, f.b.link) end
        elseif im == false then
        elseif rp == "svg" then
          if f.w * Z <= 40 and f.w * Z >= 8 then text(x + max(0, (f.w - CW) / 2), y + max(0, (f.h - CH) / 2), "\7", s, f.b.link, clip, op)
          elseif alt ~= "" then text(x, y + max(0, (f.h - CH) / 2), alt:sub(1, max(0, x2 - x1)), s, f.b.link, clip, op) end
        elseif x2 > x1 and y2 > y1 then
          local fn = flat({0.5, 0.55, 0.62, s.pos == "static" and 0.35 or 0.12}, op)
          fill(x1, y1, x2, y2, clip, fn, s.pos ~= "static")
          if alt ~= "" and s.pos == "static" and not (small and #alt > x2 - x1) then
            local t = alt:sub(1, max(0, x2 - x1))
            text(x1 * CW + floor((x2 - x1 - #t) / 2) * CW, (y1 + floor((y2 - y1 - 1) / 2)) * CH, t, {color = {0.1, 0.12, 0.16, 1}}, f.b.link, clip, op)
          end
          if f.b.link then linked(x1, y1, x2, y2, clip, f.b.link) end
        end
      end
      -- on a single line with text, a top or bottom stroke would cross the letters
      local struck = y2 - y1 == 1 and (texted or f.runs[1] or f.kids[1] and f.kids[1].f.runs[1])
      -- round photo: the straight edge would become a square frame
      local frameless = field or f.b.repl and rad >= min(f.w, f.h) * 0.45 and f.h > 3 * CH
      if s.b1 > 0 and not frameless and not struck then for p = max(x1 + 1, 1), min(x2, cols) do edge(p, y1 + 1, TOP, s.bc1, clip, op, s.b1) end end
      if s.b3 > 0 and not frameless and not struck then
        local yb = max(y2, y1 + 1)
        for p = max(x1 + 1, 1), min(x2, cols) do edge(p, yb, y2 == y1 and TOP or BOT, s.bc3, clip, op, s.b3) end
      end
      if s.b4 > 0 and not frameless then for p = max(y1 + 1, T0), min(y2, T1) do edge(x1 + 1, p, LEFT, s.bc4, clip, op, s.b4) end end
      if s.b2 > 0 and not frameless then for p = max(y1 + 1, T0), min(y2, T1) do edge(x2, p, RIGHT, s.bc2, clip, op, s.b2) end end
      if f.b.ctl then
        local c = {n = f.b.ctl, s = s, zoom = Z, ghost = op <= 0 or nil, x1 = x1 + 1, y1 = y1 + 1, x2 = max(x2, x1 + 1), y2 = max(y2, y1 + 1)}
        c.a, c.b = max(c.x1, clip[1] + 1), max(c.y1, clip[2] + 1)
        c.c, c.d = min(c.x2, clip[3], cols), min(c.y2, clip[4])
        if c.a <= c.c and c.b <= c.d and c.b <= T1 and c.d >= T0 then
          c.under = bg[max(c.b, T0)][c.a]
          ctls[#ctls + 1] = c
          -- colours the field will need: background, text, border, example, focus and open list
          want[c.under], want[pack(s.color[1], s.color[2], s.color[3])] = true, true
          if s.b4 > 0 then want[pack(s.bc4[1], s.bc4[2], s.bc4[3])] = true end
          want[0x808080], want[0xFF9233], want[0x383838], want[0xFFFFFF] = true, true, true, true
        end
      end
    end
    if s.clip then clip = {max(clip[1], x1), max(clip[2], y1), min(clip[3], x2), min(clip[4], y2)} end
    if clip[1] >= clip[3] or clip[2] >= clip[4] then return end
    stack(f)
    for _, k in ipairs(f.kids) do
      if k.f.b.s.z and k.f.b.s.z < 0 then context(k.f, x + k.x, y + k.y, clip, op, list) end
    end
    for i, k in ipairs(f.kids) do
      local ks = k.f.b.s
      if ks.z and ks.z < 0 then
      elseif ks.pos ~= "static" or ks.tx or ks.op < 1 or (ks.z and (s.inner == "flex" or s.inner == "grid")) then
        list[#list + 1] = {f = k.f, x = x + k.x, y = y + k.y, clip = clip, op = op, z = k.z or ks.z or 0, o = k.f.b.ord * 1000 + #list % 1000}
      else one(k.f, x + k.x, y + k.y, clip, op, list) end
      -- grid with 1 to 3 px gaps over the parent's background: the gap disappears in rounding and becomes a stroke
      if s.bg and s.inner == "grid" and not s.hid and ks.pos == "static" and ks.bg then
        local gc, gr = type(s.gc) == "number" and s.gc or 0, type(s.gr) == "number" and s.gr or 0
        if gc > 0 and gc < 4 or gr > 0 and gr < 4 then
          local a, b = rnd((x + k.x) / CW), rnd((y + k.y) / CH)
          local c, d = rnd((x + k.x + k.f.w) / CW), rnd((y + k.y + k.f.h) / CH)
          if k.y > CH / 2 and gr > 0 or s.b1 > 0 then for p = max(a + 1, 1), min(c, cols) do edge(p, b + 1, TOP, s.bg, clip, op) end end
          if k.x > CW / 2 and gc > 0 or s.b4 > 0 then for p = max(b + 1, T0), min(d, T1) do edge(a + 1, p, LEFT, s.bg, clip, op) end end
          if s.b2 > 0 and k.x + k.f.w > f.w - CW / 2 then for p = max(b + 1, T0), min(d, T1) do edge(c, p, RIGHT, s.bg, clip, op) end end
          if s.b3 > 0 and k.y + k.f.h > f.h - CH / 2 then for p = max(a + 1, 1), min(c, cols) do edge(p, d, BOT, s.bg, clip, op) end end
        end
      end
    end
    -- focus outline: around the box, without touching what is inside it
    local at = s.ring and not s.hid and f.b.n and f.b.n.ust
    if at and (at.focus or at["focus-visible"] or at["focus-within"]) then
      local y9 = max(y2, y1 + 1)
      for p = max(x1 + 1, 1), min(x2, cols) do edge(p, y1, BOT, s.ring, clip, op) edge(p, y9 + 1, TOP, s.ring, clip, op) end
      for p = max(y1 + 1, T0), min(y9, T1) do edge(x1, p, RIGHT, s.ring, clip, op) edge(x2 + 1, p, LEFT, s.ring, clip, op) end
    end
    for _, r in ipairs(f.runs) do
      if not r.b.s.hid then (r.big and bigText or text)(x + r.x, y + r.y, r.t, r.b.s, r.b.link, clip, op * (r.b.s.out == "inline" and r.b.s.op or 1), r.big) end
    end
  end
  local function above(a, b) if a.z ~= b.z then return a.z > b.z end return a.o > b.o end
  -- outer: the list of the stacking context around f
  function context(f, x, y, clip, op, outer)
    if y + f.e1 < (T0 - 1) * CH or y + f.e0 > T1 * CH then return end
    local list = {}
    local s = f.b.s
    local dx, dy = shift(s, f)
    one(f, x + dx, y + dy, clip, op * s.op, list)
    table.sort(list, function(a, b) return above(b, a) end)
    -- z-index auto makes no stacking context: what it raises is ordered among the outer ones
    local own = not outer or s.z or s.pos == "fixed" or s.op < 1 or s.tx or s.ty
    while not own and list[1] and list[#list].z > 0 do
      local k, i = table.remove(list), #outer + 1
      while i > 1 and above(outer[i - 1], k) do i = i - 1 end
      table.insert(outer, i, k)
    end
    local i = 1
    while list[i] do -- it grows while being drawn
      local k = list[i]
      context(k.f, k.x, k.y, k.clip, k.op, own and list or outer)
      i = i + 1
    end
  end
  -- body/html background covers the whole screen
  local function canvasBg(f)
    for _, k in ipairs(f.kids) do
      local t = k.f.b.n and k.f.b.n.tag
      if t == "html" or t == "body" then
        if k.f.b.s.bg then return k.f.b.s.bg end
        return canvasBg(k.f)
      end
    end
  end
  local full = {0, T0 - 1, cols, T1}
  local cb = canvasBg(root)
  if cb then fill(0, T0 - 1, cols, T1, full, (flat(cb, 1)), true) end
  context(root, 0, 0, full, 1)
  -- underline on the bottom line, only where there is no text or touching it
  for _, u in ipairs(unders) do
    local r, x1, x2 = u[1], u[2], u[3]
    local free = r >= T0 and r <= T1
    for p = max(1, x1 - 1), free and min(cols, x2 + 1) or 0 do
      if ch[r][p] ~= " " or sub[r][p] then free = false break end
    end
    if free then for p = x1, x2 do edge(p, r, TOP, u[4], u[5], u[6]) end end
  end
  -- borders become block letters (2x3 points per letter)
  for y = T0, T1 do
    for x, v in pairs(bits[y]) do
      if ch[y][x] == " " and not sub[y][x] then
        if v >= 32 then ch[y][x] = string.char(128 + 63 - v) fg[y][x], bg[y][x] = bg[y][x], bc[y][x]
        else ch[y][x] = string.char(128 + v) fg[y][x] = bc[y][x] end
      end
    end
  end
  return {w = cols, a = T0, b = T1, ch = ch, fg = fg, bg = bg, links = links, sub = sub, ctls = ctls, want = want, tones = {}}
end

-- ===== what changed from one drawing to the next =====
local function same(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  local m, n = getmetatable(a), getmetatable(b)
  if m or n then return m ~= nil and n ~= nil and rawget(a, "tbg") == rawget(b, "tbg") and same(m.__index, n.__index) end
  for k, v in pairs(a) do if v ~= b[k] and not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local BOX = {"n", "pe", "ctl", "repl", "src", "svg", "alt", "link", "deco", "field", "root", "aw", "ah", "ratio", "words"}
local function canvasBg(f)
  for _, k in ipairs(f.kids) do
    local t = k.f.b.n and k.f.b.n.tag
    if t == "html" or t == "body" then
      if k.f.b.s.bg then return k.f.b.s.bg end
      return canvasBg(k.f)
    end
  end
end
-- rows T0..T1 where the new fragment may paint differently from the old: {[row] = true};
-- nil when the whole-screen background changes
function M.damage(old, new, T0, T1)
  local a, b = canvasBg(old), canvasBg(new)
  if not (a == b or a and b and same(a, b)) then return nil end
  local set = {}
  local function span(y1, y2)
    for r = max(T0, floor(y1 / CH) - 1), min(T1, floor(y2 / CH) + 3) do set[r] = true end
  end
  local function all(f, y, g, z) span(y + f.e0, y + f.e1) span(z + g.e0, z + g.e1) end
  local function equal(f, g)
    local p, q = f.b, g.b
    if f.w ~= g.w or f.h ~= g.h or #f.kids ~= #g.kids or #f.runs ~= #g.runs then return false end
    if p ~= q then
      for _, k in ipairs(BOX) do if p[k] ~= q[k] then return false end end
      if p.bgimg ~= q.bgimg or not same(p.s, q.s) then return false end
    end
    for i, r in ipairs(f.runs) do
      local t = g.runs[i]
      if r.x ~= t.x or r.y ~= t.y or r.t ~= t.t or r.big ~= t.big or r.b.link ~= t.b.link or not same(r.b.s, t.b.s) then return false end
    end
    for i, k in ipairs(f.kids) do if k.x ~= g.kids[i].x or k.y ~= g.kids[i].y then return false end end
    return true
  end
  local function walk(f, g, y)
    if f == g then return true end
    if not equal(f, g) then all(f, y, g, y) return false end
    local ok = true
    for i, k in ipairs(f.kids) do
      local s = k.f.b.s
      local dy = 0
      if s.pos ~= "static" or s.tx or s.ty then local _, d = shift(s, k.f) dy = d end
      ok = walk(k.f, g.kids[i].f, y + k.y + dy) and ok
    end
    -- low box: its background and border depend on where the text inside fell
    if not ok and g.h <= 8 * CH then all(f, y, g, y) end
    return ok
  end
  walk(old, new, 0)
  return set
end
-- icons (their colour depends on what is behind all of them) and fields are painted whole: the redone band
-- must not cut them in half. Each row of a photo stands alone
local function whole(f, y, set, T0, T1)
  if not f.art then return false end
  local s = f.b.s
  if s.pos ~= "static" or s.tx or s.ty then local _, d = shift(s, f) y = y + d end
  local grown = false
  if f.b.ctl or (f.b.repl or s.bgimg) and f.h * Z <= 64 then
    local a, b = max(T0, floor((y + f.e0) / CH) - 1), min(T1, floor((y + f.e1) / CH) + 3)
    local hit = false
    for r = a, b do if set[r] then hit = true break end end
    for r = a, hit and b or a - 1 do if not set[r] then set[r], grown = true, true end end
  end
  for _, k in ipairs(f.kids) do grown = whole(k.f, y + k.y, set, T0, T1) or grown end
  return grown
end
-- redoes in the ready band only the lines of set; returns the new band and how many lines it painted
function M.patch(pg, fr, set, getimg)
  while whole(fr, 0, set, pg.a, pg.b) do end
  return M.extend(pg, fr, set, getimg, pg.a, pg.b)
end
-- the band a..b: the lines of set painted now, the others taken from pg
function M.extend(pg, fr, set, getimg, a, b)
  local out, painted = {w = pg.w, a = a, b = b, ctls = {}, want = {}}, 0
  local KEYS = {"ch", "fg", "bg", "links", "sub", "tones"}
  out.last = pg.out and {ch = pg.ch, out = pg.out}
  for _, k in ipairs(KEYS) do out[k] = {} for y = a, b do out[k][y] = pg[k][y] end end
  local function control(c)
    out.ctls[#out.ctls + 1] = c
    local w, s = out.want, c.s
    w[c.under], w[pack(s.color[1], s.color[2], s.color[3])] = true, true
    if s.b4 > 0 then w[pack(s.bc4[1], s.bc4[2], s.bc4[3])] = true end
    w[0x808080], w[0xFF9233], w[0x383838], w[0xFFFFFF] = true, true, true, true
  end
  local function touched(c) for y = max(c.b, a), min(c.d, b) do if set[y] then return true end end end
  for _, c in ipairs(pg.ctls) do if not touched(c) then control(c) end end
  local y = a
  while y <= b do
    if set[y] then
      local z = y
      while set[z + 1] and z < b do z = z + 1 end
      -- slack: border, underline and outline come from the neighbouring lines
      local new = M.paint(fr, pg.w, max(a, y - 3), min(b, z + 3), getimg)
      for _, k in ipairs(KEYS) do for r = y, z do out[k][r] = new[k][r] end end
      for _, c in ipairs(new.ctls) do if touched(c) then
        local seen = false
        for _, q in ipairs(out.ctls) do if q.n == c.n then seen = true end end
        if not seen then control(c) end
      end end
      painted, y = painted + z - y + 1, z + 1
    else y = y + 1 end
  end
  return out, painted
end

-- 16 colours: picks the most used and most distant, then swaps each colour for the nearest
local HEX = "0123456789abcdef"
local function dist(a, b)
  local r, g, u = floor(a / 65536) - floor(b / 65536), floor(a / 256) % 256 - floor(b / 256) % 256, a % 256 - b % 256
  return 3 * r * r + 6 * g * g + u * u
end
-- the colours of one row; kept with it while it is not repainted
local function tones(pg, y)
  local cnt, pho = {}, {}
  local f, b, c, S = pg.fg[y], pg.bg[y], pg.ch[y], pg.sub[y]
  for x = 1, pg.w do
    local q = S[x]
    if q and c[x] == " " then for i = 1, 6 do
      -- photo: groups similar tones
      local v = q[i]
      local low, u = v % 65536, v % 256
      local k = v - v % 1048576 + low - low % 4096 + u - u % 16
      local e = pho[k]
      if e then e[1], e[2], e[3], e[4] = e[1] + 1, e[2] + v, e[3] + low, e[4] + u -- sums of all, green + blue, blue
      else pho[k] = {1, v, low, u} end
    end
    else cnt[b[x]] = (cnt[b[x]] or 0) + 1 end
    if c[x] ~= " " then cnt[f[x]] = (cnt[f[x]] or 0) + 3 end
  end
  return {cnt, pho}
end
-- do the colours chosen for the last drawing still serve? no new flat colour, and under a tenth of the photo changed
function M.keeps(out, cnt, pho)
  if not out.solid then return false end
  for c, n in pairs(cnt) do
    if n >= 3 and not out.solid[c] then
      local exact = false
      for _, v in ipairs(out.pal) do if v == c then exact = true break end end
      if not exact then return false end
    end
  end
  local all, moved = 0, 0
  for k, e in pairs(pho) do local o = out.pho[k] all, moved = all + e[1], moved + math.abs(e[1] - (o and o[1] or 0)) end
  for k, o in pairs(out.pho) do if not pho[k] then moved = moved + o[1] end end
  return moved <= all / 10
end
function M.quantize(pg, va, vb)
  local tick
  local cnt, list, pho, flats = {}, {}, {}, {}
  for y = max(pg.a, va or 1), min(pg.b, vb or pg.b) do
    local t = pg.tones[y]
    if not t then t = tones(pg, y) pg.tones[y] = t end
    for c, n in pairs(t[1]) do cnt[c] = (cnt[c] or 0) + n flats[c] = true end
    for k, q in pairs(t[2]) do
      local e = pho[k]
      if e then e[1], e[2], e[3], e[4] = e[1] + q[1], e[2] + q[2], e[3] + q[3], e[4] + q[4]
      else pho[k] = {q[1], q[2], q[3], q[4]} end
    end
  end
  for c in pairs(pg.want or {}) do cnt[c] = (cnt[c] or 0) + 3 flats[c] = true end
  local last = pg.last
  pg.last = nil
  -- over a photo a small change keeps the 16 colours: the photo does not shimmer and its letters stay
  local kept = last and next(pho) and M.keeps(last.out, cnt, pho)
  if not kept then for _, e in pairs(pho) do
    local n = e[1]
    local c = floor((e[2] - e[3]) / 65536 / n) * 65536 + floor((e[3] - e[4]) / 256 / n) * 256 + floor(e[4] / n)
    -- a vivid colour is worth more than grey: it is what the eye notices
    local r, g, u = floor(c / 65536), floor(c / 256) % 256, c % 256
    cnt[c] = (cnt[c] or 0) + n / 6 * (1 + 4 * (max(r, g, u) - min(r, g, u)) / 255)
  end end
  local solid = nil
  if not kept and next(pho) then solid = {} for c in pairs(flats) do solid[c] = true end end
  for c, n in pairs(kept and {} or cnt) do list[#list + 1] = {c = c, n = n, d = 1e9} end
  table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.c < b.c end)
  while #list > 400 do list[#list] = nil end
  local pal = kept and last.out.pal or {}
  -- text, background and button take the exact colour (up to 11 when there is a photo); photos keep the rest
  local function choose(limit, only, far)
    while #pal < limit do
      local best, bs
      for _, e in ipairs(list) do
        if not only or flats[e.c] and e.n >= 3 then
          local sc = #pal == 0 and e.n or e.n ^ 0.5 * e.d
          if e.d > far and (not bs or sc > bs) then best, bs = e, sc end
        end
      end
      if not best then break end
      pal[#pal + 1] = best.c
      for _, e in ipairs(list) do e.d = min(e.d, dist(e.c, best.c)) end
      if tick then tick(1) end
    end
  end
  if not kept then choose(next(pho) and 11 or 16, true, 600) end
  local fixed = #pal
  if not kept then choose(16, false, 60) end
  -- fine tuning: each colour moves to the centre of the ones it represents
  for _ = 1, not kept and #list > #pal and 2 or 0 do
    local acc = {}
    for i = 1, #pal do acc[i] = {0, 0, 0, 0, 0, 0} end
    for _, e in ipairs(list) do
      local b, bd = 1, nil
      for i = 1, #pal do local d = dist(e.c, pal[i]) if not bd or d < bd then b, bd = i, d end end
      local q, n, c = acc[b], e.n, e.c
      q[1], q[2], q[3], q[4] = q[1] + n, q[2] + n * floor(c / 65536), q[3] + n * (floor(c / 256) % 256), q[4] + n * (c % 256)
      if n > q[5] then q[5], q[6] = n, c end
    end
    for i, q in ipairs(acc) do
      -- flat colour (background, text) stays exact
      if i > fixed and q[1] > 0 then pal[i] = q[5] > q[1] * 0.35 and q[6] or floor(q[2] / q[1]) * 65536 + floor(q[3] / q[1]) * 256 + floor(q[4] / q[1]) end
    end
  end
  local memo, PR, PG, PU = {}, {}, {}, {}
  for i = 1, #pal do local v = pal[i] PR[i], PG[i], PU[i] = floor(v / 65536), floor(v / 256) % 256, v % 256 end
  local function near(c)
    local v = memo[c]
    if v then return v end
    -- dist() without a call: a photo has tens of thousands of different colours
    local r, g, u, bd = floor(c / 65536), floor(c / 256) % 256, c % 256, nil
    for i = 1, #pal do
      local x, y, z = r - PR[i], g - PG[i], u - PU[i]
      local d = 3 * x * x + 6 * y * y + z * z
      if not bd or d < bd then v, bd = i, d end
    end
    memo[c] = v
    return v
  end
  local pair = {}
  local function legible(f, b)
    local k = f * 16777216 + b
    local v = pair[k]
    if v then return v end
    local fi, bi = near(f), near(b)
    if math.abs(lum(pal[fi]) - lum(pal[bi])) < 28 and math.abs(lum(f) - lum(b)) >= 6 or fi == bi and f ~= b then
      -- text would vanish into the background: takes the nearest colour that still reads
      local bd
      for i = 1, #pal do
        if math.abs(lum(pal[i]) - lum(pal[bi])) >= 50 then local d = dist(f, pal[i]) if not bd or d < bd then fi, bd = i, d end end
      end
    end
    v = {fi, bi}
    pair[k] = v
    return v
  end
  local T, F, B = {}, {}, {}
  -- with the same 16 colours, the rows that were not repainted keep their letters
  if last and #last.out.pal == #pal then
    local was = last.out
    for i = 1, #pal do if pal[i] ~= was.pal[i] then was = nil break end end
    for y = pg.a, was and pg.b or 0 do
      if pg.ch[y] == last.ch[y] then T[y], F[y], B[y] = rawget(was.text, y), rawget(was.fg, y), rawget(was.bg, y) end
    end
  end
  -- reused for each photo letter: creating tables here was the biggest cost
  local N, K, R, G, U, E = {}, {}, {}, {}, {}, {{}, {}, {}, {}}
  local C, BIT = {}, {1, 2, 4, 8, 16, 32}
  for i = 1, 16 do C[i] = 0 end
  local function row(y)
    local f, b, c, S = pg.fg[y], pg.bg[y], pg.ch[y], pg.sub[y]
    local ft, bt = {}, {}
    -- photo letters become blocks in a copy: the band is reused in the next drawing
    if next(S) then local q = c c = {} for x = 1, pg.w do c[x] = q[x] end end
    for x = 1, pg.w do
      local fi, bi
      local q = S[x]
      if q and c[x] == " " then
        -- 6 points, 2 colours per letter: the two most frequent
        local n1, n2, n3, n4, n5, n6 = near(q[1]), near(q[2]), near(q[3]), near(q[4]), near(q[5]), near(q[6])
        if n1 == n2 and n1 == n3 and n1 == n4 and n1 == n5 and n1 == n6 then fi, bi = n1, n1
        else
          -- among the 4 most present colours, the pair that errs least across the 6 points
          N[1], N[2], N[3], N[4], N[5], N[6] = n1, n2, n3, n4, n5, n6
          local m = 0
          for i = 1, 6 do
            local n = N[i]
            if C[n] == 0 then m = m + 1 K[m] = n end
            C[n] = C[n] + 1
          end
          for i = 2, m do -- most present first; tie: lower index
            local k, j = K[i], i - 1
            while j > 0 and (C[K[j]] < C[k] or C[K[j]] == C[k] and K[j] > k) do K[j + 1] = K[j] j = j - 1 end
            K[j + 1] = k
          end
          for i = 1, m do C[K[i]] = 0 end
          m = min(m, 4)
          for i = 1, 6 do local v = q[i] R[i], G[i], U[i] = floor(v / 65536), floor(v / 256) % 256, v % 256 end
          for k = 1, m do
            local e, v = E[k], K[k]
            local pr, pg_, pu = PR[v], PG[v], PU[v]
            for i = 1, 6 do local r, g, u = R[i] - pr, G[i] - pg_, U[i] - pu e[i] = 3 * r * r + 6 * g * g + u * u end
          end
          local a, z, best = 1, 2, nil
          for k = 1, m - 1 do
            for j = k + 1, m do
              local u, w, sum = E[k], E[j], 0
              for i = 1, 6 do local s, t = u[i], w[i] sum = sum + (s < t and s or t) end
              if not best or sum < best then a, z, best = k, j, sum end
            end
          end
          local v, u, w = 0, E[a], E[z]
          for i = 1, 6 do if w[i] < u[i] then v = v + BIT[i] end end
          a, z = K[a], K[z]
          if v >= 32 then v = 63 - v a, z = z, a end
          fi, bi = z, a
          c[x] = string.char(128 + v)
        end
      elseif c[x] == " " then bi = near(b[x]) fi = bi
      elseif c[x]:byte() >= 128 and c[x]:byte() < 160 then fi, bi = near(f[x]), near(b[x])
      else local p = legible(f[x], b[x]) fi, bi = p[1], p[2] end
      ft[x], bt[x] = HEX:sub(fi, fi), HEX:sub(bi, bi)
    end
    T[y], F[y], B[y] = table.concat(c), table.concat(ft), table.concat(bt)
  end
  -- a row gets its letters when it is first looked at: most of the margin never shows
  local late = {__index = function(t, y)
    if y < pg.a or y > pg.b then return end
    row(y)
    return rawget(t, y)
  end}
  for _, t in ipairs{T, F, B} do setmetatable(t, late) end
  pg.out = {w = pg.w, a = pg.a, b = pg.b, text = T, fg = F, bg = B, pal = pal, links = pg.links, ctls = pg.ctls,
    -- what the colours were chosen for
    solid = kept and last.out.solid or solid, pho = kept and last.out.pho or pho}
  return pg.out
end
return M
end
