-- paint: fragmentos -> letras e cores; depois reduz para as 16 cores do monitor
return function(V)
local M = {}
local CW, CH = 8, 12
local floor, max, min = math.floor, math.max, math.min
local function rnd(x) return floor(x + 0.5) end
local function pack(r, g, b) return rnd(r * 255) * 65536 + rnd(g * 255) * 256 + rnd(b * 255) end
local function mix(c, a, under)
  if a >= 0.995 then return pack(c[1], c[2], c[3]) end
  local ur, ug, ub = floor(under / 65536) / 255, floor(under / 256) % 256 / 255, under % 256 / 255
  return pack(c[1] * a + ur * (1 - a), c[2] * a + ug * (1 - a), c[3] * a + ub * (1 - a))
end
local function lum(c) return 0.3 * floor(c / 65536) + 0.59 * (floor(c / 256) % 256) + 0.11 * (c % 256) end
-- cor que quase some sobre a foto: puxa para o branco ou o preto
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
-- guarda em cada fragmento ate onde ele desenha (para pular o que esta fora da tela)
function M.measure(f)
  local a, b = 0, f.h
  local clip = f.b.s.clip
  for _, k in ipairs(f.kids) do
    if not k.f.e0 then M.measure(k.f) end
    if not clip then a, b = min(a, k.y + k.f.e0 + CH), max(b, k.y + k.f.e1 - CH) end
  end
  for _, r in ipairs(f.runs) do local e = r.y + (r.big and 2 or 1) * CH if e > b and not clip then b = e end end
  local _, dy = shift(f.b.s, f)
  f.e0, f.e1 = min(a, a + dy) - CH, max(b, b + dy) + CH
  return max(1, min(4000, math.ceil((f.e1 - CH) / CH)))
end
local BAYER = {[0] = -7, 5, -4, 8, 3, -1, 7, -3, -5, 6, -6, 4, 5, -2, 2, -4}

-- reduz a foto para o tamanho exato na tela (uma vez so)
function M.resample(im, tw, th, fit, tick)
  if im.exact then return im end
  local iw, ih, px, al = im.w, im.h, im.px, im.a
  local sx, sy, ox, oy = iw / tw, ih / th, 0, 0
  if fit == "cover" or fit == "contain" then
    local kx, ky = tw * 4 / iw, th * 4 / ih -- ponto = 4 x 4 px
    local k = fit == "cover" and max(kx, ky) or min(kx, ky)
    sx, sy = 4 / k, 4 / k
    ox, oy = (iw - tw * sx) / 2, (ih - th * sy) / 2
  end
  local nx, ny = max(1, min(4, floor(sx + 0.5))), max(1, min(4, floor(sy + 0.5)))
  local n = nx * ny
  local P, A, any = {}, {}, false
  for y = 0, th - 1 do
    if tick and y % 8 == 0 then tick() end
    for x = 0, tw - 1 do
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
  return {w = tw, h = th, px = P, a = any and A or nil, dith = true}
end

-- pinta as linhas T0..T1; getimg(caixa, larguraPx, alturaPx, pontosX, pontosY) -> imagem ou nil
function M.paint(root, cols, T0, T1, getimg)
  local tick = function() end
  local h = T1
  local ch, fg, bg, bits, bc, links, sub = {}, {}, {}, {}, {}, {}, {}
  for y = T0, T1 do
    local a, b, c = {}, {}, {}
    for x = 1, cols do a[x], b[x], c[x] = " ", 0, 0xFFFFFF end
    ch[y], fg[y], bg[y], bits[y], bc[y], links[y], sub[y] = a, b, c, {}, {}, {}, {}
  end
  local function fill(x1, y1, x2, y2, clip, fn, solid, opaque)
    x1, x2 = max(x1, clip[1]), min(x2, clip[3])
    y1, y2 = max(y1, clip[2]), min(y2, clip[4])
    for y = max(T0, y1 + 1), min(T1, y2) do
      local r, c, b, sb = bg[y], ch[y], bits[y], sub[y]
      for x = max(1, x1 + 1), min(cols, x2) do
        r[x] = fn(r[x], x, y)
        local q = sb[x]
        if q then if opaque then sb[x] = nil else for i = 1, 6 do q[i] = fn(q[i], x, y) end end end
        if solid then c[x] = " " b[x] = nil end
      end
    end
  end
  -- imagem ja reduzida: 2x3 pontos por letra
  local function picture(im, x1, y1, x2, y2, clip, op, icon)
    local iw, px, al, dith = im.w, im.px, im.a, im.dith
    local X1, X2, Y1, Y2 = max(x1, clip[1], 0), min(x2, clip[3], cols), max(y1, clip[2], T0 - 1), min(y2, clip[4], T1)
    -- icone/logo com o mesmo brilho do fundo some: clareia ou escurece o desenho inteiro
    local tint
    if icon then
      local mine, n, theirs, m = 0, 0, 0, 0
      for o = 1, iw * im.h do if px[o] and (al and al[o] or 1) > 0.5 then mine, n = mine + lum(px[o]), n + 1 end end
      for y = Y1 + 1, Y2 do for x = X1 + 1, X2 do theirs, m = theirs + lum(bg[y][x]), m + 1 end end
      if n > 0 and m > 0 and math.abs(mine / n - theirs / m) < 60 then tint = theirs / m < 140 and 255 or 0 end
    end
    for y = Y1 + 1, Y2 do
      local B, S, C, bt = bg[y], sub[y], ch[y], bits[y]
      local cy = (y - 1 - y1) * 3
      for x = X1 + 1, X2 do
        local q, under, base = {}, S[x], B[x]
        local R, G, U, hit = 0, 0, 0, false
        local cx = (x - 1 - x1) * 2
        for i = 0, 5 do
          local xx, yy = cx + i % 2, cy + floor(i / 2)
          local o = yy * iw + xx + 1
          local a = (al and al[o] or 1) * op
          local u = under and under[i + 1] or base
          local r, g, b = floor(u / 65536), floor(u / 256) % 256, u % 256
          if a > 0.01 and px[o] then
            hit = true
            local v = px[o]
            local vr, vg, vb = floor(v / 65536), floor(v / 256) % 256, v % 256
            if tint then vr, vg, vb = vr * 0.2 + tint * 0.8, vg * 0.2 + tint * 0.8, vb * 0.2 + tint * 0.8 end
            if a < 0.99 then local z = 1 - a vr, vg, vb = vr * a + r * z, vg * a + g * z, vb * a + b * z end
            if dith then
              local d = BAYER[xx % 4 + yy % 4 * 4]
              vr, vg, vb = max(0, min(255, vr + d)), max(0, min(255, vg + d)), max(0, min(255, vb + d))
              vr, vg, vb = vr - vr % 6, vg - vg % 6, vb - vb % 6
            end
            r, g, b = floor(vr), floor(vg), floor(vb)
            u = r * 65536 + g * 256 + b
          end
          q[i + 1] = u
          R, G, U = R + r, G + g, U + b
        end
        if hit then
          S[x] = q
          B[x] = floor(R / 6) * 65536 + floor(G / 6) * 256 + floor(U / 6)
          C[x] = " "
          bt[x] = nil
        end
      end
    end
  end
  local function flat(c, op)
    local a, memo = c[4] * op, {}
    return function(u) local v = memo[u] if not v then v = mix(c, a, u) memo[u] = v end return v end, a > 0.5, a >= 0.995
  end
  local function gradient(g, x1, y1, w, hh, op)
    local rad = math.rad(g.ang)
    local dx, dy = math.sin(rad), -math.cos(rad)
    local W, Hh = w * CW, hh * CH
    local len = math.abs(W * dx) + math.abs(Hh * dy)
    local st, memo = g.stops, {}
    return function(u, x, y)
      local px, py = (x - 0.5 - x1) * CW - W / 2, (y - 0.5 - y1) * CH - Hh / 2
      local t = len > 0 and (px * dx + py * dy) / len + 0.5 or 0
      t = floor(max(0, min(1, t)) * 12 + 0.5) / 12
      local k = u * 16 + rnd(t * 12)
      local v = memo[k]
      if v then return v end
      local a, b = st[1], st[#st]
      for i = 1, #st - 1 do if t >= st[i][2] and t <= st[i + 1][2] then a, b = st[i], st[i + 1] break end end
      if t <= st[1][2] then b = st[1] a = b elseif t >= st[#st][2] then a = st[#st] b = a end
      local q = b[2] > a[2] and (t - a[2]) / (b[2] - a[2]) or 0
      local c1, c2 = a[1], b[1]
      local al = c1[4] + (c2[4] - c1[4]) * q
      local c = {}
      for i = 1, 3 do c[i] = al > 0 and (c1[i] * c1[4] * (1 - q) + c2[i] * c2[4] * q) / al or 0 end
      v = mix(c, al * op, u)
      memo[k] = v
      return v
    end
  end
  -- titulo: cada letra ocupa 1 a 3 colunas e 2 linhas de pontos 2x3
  local function bigText(x, y, t, s, link, clip, op)
    local top, p = rnd(y / CH) + 1, rnd(x / CW)
    local c, a = s.color, s.color[4] * op
    local x1, x2 = max(p, clip[1], 0) + 1, p
    for i = 1, #t do
      local g, mark, w = V.glyph(t:sub(i, i))
      if t:sub(i, i) == " " then w = 1 end
      for cx = 0, (w or 1) - 1 do
        p = p + 1
        if p > clip[1] and p <= clip[3] and p >= 1 and p <= cols then
          x2 = p
          for cy = 0, 1 do
            local r = top + cy
            if r >= T0 and r <= T1 and r > clip[2] and r <= clip[4] then
              if s.tbg then bg[r][p] = mix(s.tbg, s.tbg[4] * op, bg[r][p]) end
              local q, v = sub[r][p], 0
              local col = g and mix(c, a, bg[r][p])
              if q then col = col and readable(col, bg[r][p]) end
              -- sobre foto: fundo liso na letra, senao os tons da foto comem o desenho
              local flatbg = q and bg[r][p]
              for d = 0, g and 5 or -1 do
                local px, py = cx * 2 + d % 2, cy * 3 + floor(d / 2)
                local row = py == 0 and mark or tonumber(g:sub(py, py), 32)
                local wide = #g > 0 and (w == 3 and 5 or w == 1 and 1 or 3)
                local lit = px < wide and floor(row / 2 ^ (wide - 1 - px)) % 2 == 1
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
      for r = max(T0, top), min(T1, top + 1) do links[r][#links[r] + 1] = {x1, x2, link} end
    end
  end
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
        if g ~= " " then C[p], F[p], b2[p] = g, mix(c, a, B[p]), nil if sub[r][p] then F[p] = readable(F[p], B[p]) end end
        x1 = x1 or p
        x2 = p
      end
    end
    if link and x1 then links[r][#links[r] + 1] = {x1, x2, link} end
  end
  local TOP, BOT, LEFT, RIGHT = {1, 2}, {16, 32}, {1, 4, 16}, {2, 8, 32}
  local function edge(x, y, set, col, clip, op)
    if x < 1 or x > cols or y < T0 or y > T1 or x <= clip[1] or x > clip[3] or y <= clip[2] or y > clip[4] or ch[y][x] ~= " " then return end
    local v = bits[y][x] or 0
    for _, q in ipairs(set) do if floor(v / q) % 2 == 0 then v = v + q end end
    bits[y][x], bc[y][x] = v, mix(col, col[4] * op, bg[y][x])
  end
  local context
  local function one(f, x, y, clip, op, list)
    if y + f.e1 < (T0 - 1) * CH or y + f.e0 > T1 * CH then return end
    local s = f.b.s
    local x1, y1, x2, y2 = rnd(x / CW), rnd(y / CH), rnd((x + f.w) / CW), rnd((y + f.h) / CH)
    if x2 == x1 and f.w >= 3 then x2 = x1 + 1 end
    if y2 == y1 and f.h >= 6 then y2 = y1 + 1 end
    if not s.hid then
      if s.bg and x2 > x1 then
        if y2 == y1 and f.h > 0 and s.bg[4] * op > 0.05 then
          for p = max(x1 + 1, 1), min(x2, cols) do edge(p, y1 + 1, TOP, s.bg, clip, op) end -- linha fina feita com fundo
        else
          local fn, solid, opq = flat(s.bg, op)
          fill(x1, y1, x2, y2, clip, fn, solid, opq)
        end
      end
      if s.grad then fill(x1, y1, x2, y2, clip, gradient(s.grad, x1, y1, x2 - x1, y2 - y1, op), s.grad.stops[1][1][4] > 0.5) end
      if f.b.repl then
        local rp, small = f.b.repl, f.w <= 40 or f.h <= 24
        local bx2, by2 = max(x2, x1 + 1), max(y2, y1 + 1)
        local im = (f.b.src or f.b.svg) and getimg and f.w >= 6 and f.h >= 6 and getimg(f.b, f.w, f.h, (bx2 - x1) * 2, (by2 - y1) * 3)
        if im then
          picture(im, x1, y1, bx2, by2, clip, op, f.h <= 64 and (rp == "svg" or (f.b.src or ""):find("%.svg")))
          if f.b.link then for r = max(T0, y1 + 1), min(T1, by2) do links[r][#links[r] + 1] = {x1 + 1, bx2, f.b.link} end end
        elseif rp == "svg" then
          if f.w <= 40 and f.w >= 8 then text(x + max(0, (f.w - CW) / 2), y + max(0, (f.h - CH) / 2), "\7", s, f.b.link, clip, op)
          elseif f.b.alt ~= "" then text(x, y + max(0, (f.h - CH) / 2), f.b.alt:sub(1, max(0, x2 - x1)), s, f.b.link, clip, op) end
        elseif x2 > x1 and y2 > y1 then
          local fn = flat({0.5, 0.55, 0.62, s.pos == "static" and 0.35 or 0.12}, op)
          fill(x1, y1, x2, y2, clip, fn, s.pos ~= "static")
          if f.b.alt ~= "" and s.pos == "static" and not (small and #f.b.alt > x2 - x1) then
            local t = f.b.alt:sub(1, max(0, x2 - x1))
            text(x1 * CW + floor((x2 - x1 - #t) / 2) * CW, (y1 + floor((y2 - y1 - 1) / 2)) * CH, t, {color = {0.1, 0.12, 0.16, 1}}, f.b.link, clip, op)
          end
          if f.b.link then for r = max(T0, y1 + 1), min(T1, y2) do links[r][#links[r] + 1] = {x1 + 1, x2, f.b.link} end end
        end
      end
      if s.b1 > 0 then for p = max(x1 + 1, 1), min(x2, cols) do edge(p, y1 + 1, TOP, s.bc1, clip, op) end end
      if s.b3 > 0 then
        local yb = max(y2, y1 + 1)
        for p = max(x1 + 1, 1), min(x2, cols) do edge(p, yb, y2 == y1 and TOP or BOT, s.bc3, clip, op) end
      end
      if s.b4 > 0 then for p = max(y1 + 1, T0), min(y2, T1) do edge(x1 + 1, p, LEFT, s.bc4, clip, op) end end
      if s.b2 > 0 then for p = max(y1 + 1, T0), min(y2, T1) do edge(x2, p, RIGHT, s.bc2, clip, op) end end
    end
    if s.clip then clip = {max(clip[1], x1), max(clip[2], y1), min(clip[3], x2), min(clip[4], y2)} end
    if clip[1] >= clip[3] or clip[2] >= clip[4] then return end
    for _, k in ipairs(f.kids) do
      if k.f.b.s.z and k.f.b.s.z < 0 then context(k.f, x + k.x, y + k.y, clip, op) end
    end
    for i, k in ipairs(f.kids) do
      local ks = k.f.b.s
      if ks.z and ks.z < 0 then
      elseif ks.pos ~= "static" or ks.tx or ks.op < 1 or (ks.z and (s.inner == "flex" or s.inner == "grid")) then
        list[#list + 1] = {f = k.f, x = x + k.x, y = y + k.y, clip = clip, op = op, z = ks.z or 0, o = k.f.b.ord * 1000 + #list % 1000}
      else one(k.f, x + k.x, y + k.y, clip, op, list) end
    end
    for _, r in ipairs(f.runs) do
      if not r.b.s.hid then (r.big and bigText or text)(x + r.x, y + r.y, r.t, r.b.s, r.b.link, clip, op * (r.b.s.out == "inline" and r.b.s.op or 1)) end
    end
  end
  function context(f, x, y, clip, op)
    if y + f.e1 < (T0 - 1) * CH or y + f.e0 > T1 * CH then return end
    local list = {}
    local s = f.b.s
    local dx, dy = shift(s, f)
    one(f, x + dx, y + dy, clip, op * s.op, list)
    table.sort(list, function(a, b) if a.z ~= b.z then return a.z < b.z end return a.o < b.o end)
    for _, k in ipairs(list) do context(k.f, k.x, k.y, k.clip, k.op) end
  end
  -- fundo do body/html cobre a tela toda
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
  -- bordas viram letras de blocos (2x3 pontos por letra)
  for y = T0, T1 do
    for x, v in pairs(bits[y]) do
      if ch[y][x] == " " and not sub[y][x] then
        if v >= 32 then ch[y][x] = string.char(128 + 63 - v) fg[y][x], bg[y][x] = bg[y][x], bc[y][x]
        else ch[y][x] = string.char(128 + v) fg[y][x] = bc[y][x] end
      end
    end
  end
  return {w = cols, a = T0, b = T1, ch = ch, fg = fg, bg = bg, links = links, sub = sub}
end

-- 16 cores: escolhe as mais usadas e distantes, depois troca cada cor pela mais proxima
local HEX = "0123456789abcdef"
local function dist(a, b)
  local r, g, u = floor(a / 65536) - floor(b / 65536), floor(a / 256) % 256 - floor(b / 256) % 256, a % 256 - b % 256
  return 3 * r * r + 6 * g * g + u * u
end
function M.quantize(pg, va, vb)
  local tick
  local cnt, list, pho = {}, {}, {}
  for y = max(pg.a, va or 1), min(pg.b, vb or pg.b) do
    local f, b, c, S = pg.fg[y], pg.bg[y], pg.ch[y], pg.sub[y]
    for x = 1, pg.w do
      local q = S[x]
      if q and c[x] == " " then for i = 1, 6 do
        -- foto: agrupa tons parecidos
        local v = q[i]
        local k = floor(v / 1048576) * 256 + floor(v / 4096) % 16 * 16 + floor(v / 16) % 16
        local e = pho[k]
        if not e then e = {0, 0, 0, 0} pho[k] = e end
        e[1], e[2], e[3], e[4] = e[1] + 1, e[2] + floor(v / 65536), e[3] + floor(v / 256) % 256, e[4] + v % 256
      end
      else cnt[b[x]] = (cnt[b[x]] or 0) + 1 end
      if c[x] ~= " " then cnt[f[x]] = (cnt[f[x]] or 0) + 3 end
    end
    if tick and y % 20 == 0 then tick(1) end
  end
  for _, e in pairs(pho) do
    local n = e[1]
    local c = floor(e[2] / n) * 65536 + floor(e[3] / n) * 256 + floor(e[4] / n)
    -- cor viva vale mais que cinza: e o que o olho nota
    local r, g, u = floor(c / 65536), floor(c / 256) % 256, c % 256
    cnt[c] = (cnt[c] or 0) + n / 6 * (1 + 4 * (max(r, g, u) - min(r, g, u)) / 255)
  end
  for c, n in pairs(cnt) do list[#list + 1] = {c = c, n = n, d = 1e9} end
  table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.c < b.c end)
  while #list > 400 do list[#list] = nil end
  local pal = {}
  while #pal < 16 do
    local best, bs
    for _, e in ipairs(list) do
      local sc = #pal == 0 and e.n or e.n ^ 0.5 * e.d
      if e.d > 60 and (not bs or sc > bs) then best, bs = e, sc end
    end
    if not best then break end
    pal[#pal + 1] = best.c
    for _, e in ipairs(list) do e.d = min(e.d, dist(e.c, best.c)) end
    if tick then tick(1) end
  end
  -- ajuste fino: cada cor vai para o centro das que ela representa
  for _ = 1, #list > #pal and 2 or 0 do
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
      -- cor chapada (fundo, texto) fica exata
      if q[1] > 0 then pal[i] = q[5] > q[1] * 0.35 and q[6] or floor(q[2] / q[1]) * 65536 + floor(q[3] / q[1]) * 256 + floor(q[4] / q[1]) end
    end
  end
  local memo = {}
  local function near(c)
    local v = memo[c]
    if v then return v end
    local bd
    for i = 1, #pal do local d = dist(c, pal[i]) if not bd or d < bd then v, bd = i, d end end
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
      -- texto sumiria no fundo: pega a cor mais proxima que ainda se le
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
  for y = pg.a, pg.b do
    local f, b, c, S = pg.fg[y], pg.bg[y], pg.ch[y], pg.sub[y]
    local ft, bt = {}, {}
    for x = 1, pg.w do
      local fi, bi
      local q = S[x]
      if q and c[x] == " " then
        -- 6 pontos, 2 cores por letra: as duas mais frequentes
        local n1, n2, n3, n4, n5, n6 = near(q[1]), near(q[2]), near(q[3]), near(q[4]), near(q[5]), near(q[6])
        if n1 == n2 and n1 == n3 and n1 == n4 and n1 == n5 and n1 == n6 then fi, bi = n1, n1
        else
          local N = {n1, n2, n3, n4, n5, n6}
          local C, a, z = {}, nil, nil
          for i = 1, 6 do C[N[i]] = (C[N[i]] or 0) + 1 end
          for k, v in pairs(C) do if not a or v > C[a] or v == C[a] and k < a then a = k end end
          for k, v in pairs(C) do if k ~= a and (not z or v > C[z] or v == C[z] and dist(pal[k], pal[a]) > dist(pal[z], pal[a])) then z = k end end
          local v = 0
          for i = 1, 6 do
            local n = N[i]
            if n == z or n ~= a and dist(q[i], pal[z]) < dist(q[i], pal[a]) then v = v + 2 ^ (i - 1) end
          end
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
    if tick and y % 10 == 0 then tick(1) end
  end
  return {w = pg.w, a = pg.a, b = pg.b, text = T, fg = F, bg = B, pal = pal, links = pg.links}
end
return M
end
