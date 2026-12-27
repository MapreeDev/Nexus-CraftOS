-- image: JPEG and PNG (WebP in webp.lua) -> {w=, h=, px={0xRRGGBB...}, a={0..1}|nil}
-- JPEG comes out at 1/4 the size, using only the first 4 frequencies of each block:
-- 1 point of the image = 1 point of the monitor (4 px), without doing the whole transform
local M = {}
local floor, byte, max, min = math.floor, string.byte, math.max, math.min
local P2 = {} for i = 0, 48 do P2[i] = 2 ^ i end

-- ===== JPEG =====
local function huff(s, i)
  local counts, total = {}, 0
  for k = 1, 16 do counts[k] = byte(s, i + k - 1) total = total + counts[k] end
  local lut, long, code, p = {}, {}, 0, i + 16
  for len = 1, 16 do
    for _ = 1, counts[len] do
      local v = byte(s, p) p = p + 1
      if len <= 9 then
        local a = code * P2[9 - len]
        for q = a, a + P2[9 - len] - 1 do lut[q] = v * 16 + len end
      else
        local t = long[len] or {} long[len] = t
        t[code] = v
      end
      code = code + 1
    end
    code = code * 2
  end
  return {lut = lut, long = long}, i + 16 + total
end
function M.jpeg(s, tick)
  local n, i = #s, 3
  local qt, hdc, hac, comps, W, H = {}, {}, {}, nil, nil, nil
  local prog, ri, mx, my, hm, vm = false, 0, 0, 0, 1, 1
  local seen = 0
  while i < n do
    if byte(s, i) ~= 255 then i = i + 1 else
      local m = byte(s, i + 1)
      if m == 255 then i = i + 1
      elseif m == 0xD9 then break
      elseif m == 1 or (m >= 0xD0 and m <= 0xD8) or m == 0 then i = i + 2
      else
        local len = byte(s, i + 2) * 256 + byte(s, i + 3)
        local p, e = i + 4, i + 2 + len
        if m == 0xDB then
          while p < e do
            local b = byte(s, p) p = p + 1
            local wide = b >= 16
            local t = {}
            for k = 0, 63 do if wide then t[k] = byte(s, p) * 256 + byte(s, p + 1) p = p + 2 else t[k] = byte(s, p) p = p + 1 end end
            qt[b % 16] = t
          end
        elseif m == 0xC4 then
          while p < e do
            local b = byte(s, p)
            local t
            t, p = huff(s, p + 1)
            if b >= 16 then hac[b % 16] = t else hdc[b] = t end
          end
        elseif m == 0xDD then ri = byte(s, p) * 256 + byte(s, p + 1)
        elseif m == 0xC0 or m == 0xC1 or m == 0xC2 then
          prog = m == 0xC2
          H, W = byte(s, p + 1) * 256 + byte(s, p + 2), byte(s, p + 3) * 256 + byte(s, p + 4)
          local nc = byte(s, p + 5)
          if nc ~= 1 and nc ~= 3 then return nil, "cores" end
          comps = {}
          for k = 1, nc do
            local q = p + 6 + (k - 1) * 3
            local hv = byte(s, q + 1)
            comps[k] = {id = byte(s, q), h = floor(hv / 16), v = hv % 16, tq = byte(s, q + 2)}
            hm, vm = max(hm, comps[k].h), max(vm, comps[k].v)
          end
          if nc == 1 then comps[1].h, comps[1].v, hm, vm = 1, 1, 1, 1 end
          mx, my = math.ceil(W / 8 / hm), math.ceil(H / 8 / vm)
          if mx * my > 40000 then return nil, "too big" end
          for _, c in ipairs(comps) do
            c.bw, c.bh = mx * c.h, my * c.v
            c.rw, c.rh = math.ceil(math.ceil(W * c.h / hm) / 8), math.ceil(math.ceil(H * c.v / vm) / 8)
            c.dc, c.f1, c.f2, c.f4 = {}, {}, {}, {}
          end
        elseif m >= 0xC3 and m <= 0xCF and m ~= 0xC8 and m ~= 0xCC then return nil, "unsupported JPEG type"
        elseif m == 0xDA then
          if not comps then return nil, "broken JPEG" end
          local ns = byte(s, p)
          local scan = {}
          for k = 1, ns do
            local id, t = byte(s, p + k * 2 - 1), byte(s, p + k * 2)
            for _, c in ipairs(comps) do if c.id == id then scan[#scan + 1] = c c.td, c.ta = floor(t / 16), t % 16 end end
          end
          local ss, se, ah = byte(s, p + 1 + ns * 2), byte(s, p + 2 + ns * 2), byte(s, p + 3 + ns * 2)
          local al = P2[ah % 16]
          ah = floor(ah / 16)
          -- finds the end of the data and the restart points
          local segs, st, q = {}, e, e
          while true do
            local a = s:find("\255", q, true)
            local c = a and byte(s, a + 1)
            if not a or not c then segs[#segs + 1] = s:sub(st, a and a - 1 or n) q = n break end
            if c == 0 then q = a + 2
            elseif c >= 0xD0 and c <= 0xD7 then segs[#segs + 1] = s:sub(st, a - 1) st = a + 2 q = st
            elseif c == 255 then q = a + 1
            else segs[#segs + 1] = s:sub(st, a - 1) q = a break end
          end
          e = q
          local wanted = not prog or (ah == 0 and (ss == 0 or ss <= 4 and scan[1] == comps[1]))
          if wanted then
            local data, pos, acc, nb = "", 1, 0, 0
            local function fill(k)
              while nb < k do
                local b = byte(data, pos)
                pos = pos + 1
                if b == 255 then pos = pos + 1 end -- skips the 00 after FF
                acc = acc * 256 + (b or 0)
                nb = nb + 8
              end
            end
            local function sym(t)
              if nb < 16 then fill(16) end
              local v = t.lut[floor(acc / P2[nb - 9])]
              if v then
                local l = v % 16
                nb = nb - l
                acc = acc % P2[nb]
                return floor(v / 16)
              end
              for l = 10, 16 do
                local x = t.long[l]
                v = x and x[floor(acc / P2[nb - l])]
                if v then nb = nb - l acc = acc % P2[nb] return v end
              end
              nb, acc = 0, 0
              return 0
            end
            local function bitsOf(k)
              if nb < k then fill(k) end
              nb = nb - k
              local v = floor(acc / P2[nb])
              acc = acc % P2[nb]
              return v
            end
            local function signed(k)
              if k == 0 then return 0 end
              local v = bitsOf(k)
              if v < P2[k - 1] then v = v - P2[k] + 1 end
              return v
            end
            local eob = 0
            local function block(c, x)
              if ss == 0 then
                local t = sym(hdc[c.td])
                if t > 0 then c.pred = c.pred + signed(t) end
                c.dc[x] = c.pred * al
                if prog then return end
              end
              local ac = hac[c.ta]
              if prog then
                if eob > 0 then eob = eob - 1 return end
                local k = ss
                while k <= se do
                  local rs = sym(ac)
                  local r, z = floor(rs / 16), rs % 16
                  if z == 0 then
                    if r < 15 then eob = P2[r] - 1 if r > 0 then eob = eob + bitsOf(r) end return end
                    k = k + 16
                  else
                    k = k + r
                    local v = signed(z)
                    if k == 1 then c.f1[x] = v * al elseif k == 2 then c.f2[x] = v * al elseif k == 4 then c.f4[x] = v * al end
                    k = k + 1
                  end
                end
                return
              end
              local k = 1
              while k < 64 do
                local rs = sym(ac)
                local z = rs % 16
                if z == 0 then
                  if rs ~= 240 then return end
                  k = k + 16
                else
                  k = k + floor(rs / 16)
                  if k <= 4 then
                    local v = signed(z)
                    if k == 1 then c.f1[x] = v elseif k == 2 then c.f2[x] = v elseif k == 4 then c.f4[x] = v end
                  else
                    if nb < z then fill(z) end
                    nb = nb - z
                    acc = acc % P2[nb]
                  end
                  k = k + 1
                end
              end
            end
            local single = #scan == 1 and scan[1]
            local total = single and single.rw * single.rh or mx * my
            local seg = 0
            for u = 0, total - 1 do
              if u == 0 or (ri > 0 and u % ri == 0) then
                seg = seg + 1
                data, pos, acc, nb, eob = segs[seg], 1, 0, 0, 0
                if not data then break end
                for _, c in ipairs(scan) do c.pred = 0 end
              end
              if tick and u % 64 == 0 then tick() end
              if single then block(single, floor(u / single.rw) * single.bw + u % single.rw)
              else
                local x0, y0 = u % mx, floor(u / mx)
                for _, c in ipairs(scan) do
                  for v = 0, c.v - 1 do for h = 0, c.h - 1 do block(c, (y0 * c.v + v) * c.bw + x0 * c.h + h) end end
                end
              end
            end
            seen = seen + 1
            -- progressive: average colour of everything plus the brightness detail is enough
            if prog and ss > 0 and se >= 2 then break end
          end
        end
        i = e
      end
    end
  end
  if not comps or seen == 0 then return nil, "JPEG without data" end
  local w, h = max(1, floor(W / 4 + 0.5)), max(1, floor(H / 4 + 0.5))
  local px, Y, Cb, Cr = {}, comps[1], comps[2], comps[3]
  local qy = qt[Y.tq]
  local q0, q1, q2, q4 = qy[0] / 8, qy[1] * 0.11327, qy[2] * 0.11327, qy[4] * 0.10262
  local cb0, cr0 = Cb and qt[Cb.tq][0] / 8, Cr and qt[Cr.tq][0] / 8
  -- points per block: brightness without subsampling = 2x2 per 8x8 block
  local ydc, y1, y2, y4 = Y.dc, Y.f1, Y.f2, Y.f4
  local n2 = 0
  for y = 0, h - 1 do
    if tick and y % 8 == 0 then tick() end
    local by = floor(y / 2 * Y.v / vm)
    local sy = Y.v == vm and (y % 2 == 0 and 1 or -1) or 0
    local cy = Cb and floor(y / 2 * Cb.v / vm)
    for x = 0, w - 1 do
      local b = by * Y.bw + floor(x / 2 * Y.h / hm)
      local sx = Y.h == hm and (x % 2 == 0 and 1 or -1) or 0
      local l = (ydc[b] or 0) * q0 + 128
      local v = y1[b] if v then l = l + v * q1 * sx end
      v = y2[b] if v then l = l + v * q2 * sy end
      v = y4[b] if v then l = l + v * q4 * sx * sy end
      local r, g, u = l, l, l
      if Cb then
        local cc = cy * Cb.bw + floor(x / 2 * Cb.h / hm)
        local cb, cr = (Cb.dc[cc] or 0) * cb0, (Cr.dc[cc] or 0) * cr0
        r, g, u = l + 1.402 * cr, l - 0.344 * cb - 0.714 * cr, l + 1.772 * cb
      end
      r = r < 0 and 0 or r > 255 and 255 or floor(r)
      g = g < 0 and 0 or g > 255 and 255 or floor(g)
      u = u < 0 and 0 or u > 255 and 255 or floor(u)
      n2 = n2 + 1
      px[n2] = r * 65536 + g * 256 + u
    end
  end
  return {w = w, h = h, px = px, nw = W, nh = H}
end

-- ===== PNG =====
local LB, LE, DB, DE = {}, {}, {}, {}
do
  local b = 3
  for i = 0, 28 do local e = i < 8 and 0 or i == 28 and 0 or floor((i - 4) / 4) LB[i], LE[i] = b, e b = b + P2[e] end
  LB[28] = 258
  b = 1
  for i = 0, 29 do local e = i < 4 and 0 or floor((i - 2) / 2) DB[i], DE[i] = b, e b = b + P2[e] end
end
local function codes(len, n)
  -- inverted table (deflate reads from the lowest bit) of 9 bits + the rest
  local cnt, nxt = {}, {}
  for i = 0, 15 do cnt[i] = 0 end
  for i = 0, n - 1 do cnt[len[i] or 0] = cnt[len[i] or 0] + 1 end
  cnt[0] = 0
  local c = 0
  for i = 1, 15 do c = (c + cnt[i - 1]) * 2 nxt[i] = c end
  local lut, long = {}, {}
  for i = 0, n - 1 do
    local l = len[i] or 0
    if l > 0 then
      local v, r = nxt[l], 0
      nxt[l] = v + 1
      for _ = 1, l do r = r * 2 + v % 2 v = floor(v / 2) end
      if l <= 9 then for q = r, 511, P2[l] do lut[q] = i * 16 + l end
      else local t = long[l] or {} long[l] = t t[r] = i end
    end
  end
  return {lut = lut, long = long}
end
local FL, FD
-- returns a list of pieces (byte tables joined in out)
local function inflate(s, tick, limit)
  local pos, acc, nb = 3, 0, 0
  local out, o = {}, 0
  local function need(k)
    while nb < k do acc = acc + (byte(s, pos) or 0) * P2[nb] pos = pos + 1 nb = nb + 8 end
  end
  local function get(k)
    if k == 0 then return 0 end
    if nb < k then need(k) end
    local v = acc % P2[k]
    acc = floor(acc / P2[k])
    nb = nb - k
    return v
  end
  local function sym(t)
    if nb < 15 then need(15) end
    local v = t.lut[acc % 512]
    if v then
      local l = v % 16
      acc = floor(acc / P2[l])
      nb = nb - l
      return floor(v / 16)
    end
    for l = 10, 15 do
      local x = t.long[l]
      v = x and x[acc % P2[l]]
      if v then acc = floor(acc / P2[l]) nb = nb - l return v end
    end
    error("broken PNG", 0)
  end
  local ORD = {16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15}
  repeat
    local final, ty = get(1), get(2)
    if ty == 0 then
      get(nb % 8)
      local len = get(16) get(16)
      for _ = 1, len do o = o + 1 out[o] = get(8) end
    elseif ty == 3 then error("broken PNG", 0)
    else
      local lt, dt
      if ty == 1 then
        if not FL then
          local a, b = {}, {}
          for i = 0, 287 do a[i] = i < 144 and 8 or i < 256 and 9 or i < 280 and 7 or 8 end
          for i = 0, 29 do b[i] = 5 end
          FL, FD = codes(a, 288), codes(b, 30)
        end
        lt, dt = FL, FD
      else
        local nl, nd, nc = get(5) + 257, get(5) + 1, get(4) + 4
        local cl = {}
        for i = 1, nc do cl[ORD[i]] = get(3) end
        local ct = codes(cl, 19)
        local a, i = {}, 0
        while i < nl + nd do
          local v = sym(ct)
          if v < 16 then a[i] = v i = i + 1
          else
            local r, x = 0, 0
            if v == 16 then x = a[i - 1] or 0 r = 3 + get(2) elseif v == 17 then r = 3 + get(3) else r = 11 + get(7) end
            for _ = 1, r do a[i] = x i = i + 1 end
          end
        end
        local b = {}
        for k = 0, nd - 1 do b[k] = a[nl + k] end
        for k = nl, nl + nd do a[k] = nil end
        lt, dt = codes(a, nl), codes(b, nd)
      end
      local c = 0
      while true do
        c = c + 1
        if c % 512 == 0 then if tick then tick() end if o > limit then return out end end
        local v = sym(lt)
        if v < 256 then o = o + 1 out[o] = v
        elseif v == 256 then break
        else
          v = v - 257
          local len = LB[v] + get(LE[v])
          local d = sym(dt)
          local from = o - (DB[d] + get(DE[d]))
          for k = 1, len do out[o + k] = out[from + k] end
          o = o + len
        end
      end
    end
  until final == 1 or pos > #s + 8
  return out
end
function M.png(s, tick, maxw)
  local function u32(i) local a, b, c, d = byte(s, i, i + 3) return a * 16777216 + b * 65536 + c * 256 + d end
  local W, H, depth, ct, il = u32(17), u32(21), byte(s, 25), byte(s, 26), byte(s, 29)
  if il ~= 0 then return nil, "interlaced PNG" end
  local ch = ({[0] = 1, [2] = 3, [3] = 1, [4] = 2, [6] = 4})[ct]
  if not ch or W * H * ch > 2500000 then return nil, "PNG too big" end
  local pal, tr, parts, i = nil, nil, {}, 34
  while i < #s do
    local len, ty = u32(i), s:sub(i + 4, i + 7)
    if ty == "PLTE" then pal = {byte(s, i + 8, i + 7 + min(len, 768))}
    elseif ty == "tRNS" then tr = {byte(s, i + 8, i + 7 + min(len, 256))}
    elseif ty == "IDAT" then parts[#parts + 1] = s:sub(i + 8, i + 7 + len)
    elseif ty == "IEND" then break end
    i = i + 12 + len
  end
  local bpp = max(1, ch * depth / 8)
  local row = math.ceil(W * ch * depth / 8)
  local raw = inflate(table.concat(parts), tick, (row + 1) * H)
  -- reduces already at read time: sum of k x k squares
  local k = max(1, floor(W / (maxw or W)))
  local w, h = floor(W / k), max(1, floor(H / k))
  if w < 1 then w = 1 end
  local R, G, B, A = {}, {}, {}, {}
  for q = 1, w * h do R[q], G[q], B[q], A[q] = 0, 0, 0, 0 end
  local prev = {}
  for q = 1, row do prev[q] = 0 end
  local p, div = 0, P2[depth] - 1
  for y = 0, H - 1 do
    if tick and y % 4 == 0 then tick() end
    local ft = raw[p + 1]
    if not ft then break end
    local cur = {}
    if ft == 0 then for q = 1, row do cur[q] = raw[p + 1 + q] or 0 end
    elseif ft == 1 then for q = 1, row do cur[q] = ((raw[p + 1 + q] or 0) + (cur[q - bpp] or 0)) % 256 end
    elseif ft == 2 then for q = 1, row do cur[q] = ((raw[p + 1 + q] or 0) + prev[q]) % 256 end
    elseif ft == 3 then for q = 1, row do cur[q] = ((raw[p + 1 + q] or 0) + floor(((cur[q - bpp] or 0) + prev[q]) / 2)) % 256 end
    else
      for q = 1, row do
        local a, b, c = cur[q - bpp] or 0, prev[q], prev[q - bpp] or 0
        local pa, pb, pc = b - c, a - c, a + b - 2 * c
        if pa < 0 then pa = -pa end
        if pb < 0 then pb = -pb end
        if pc < 0 then pc = -pc end
        local pr = (pa <= pb and pa <= pc) and a or pb <= pc and b or c
        cur[q] = ((raw[p + 1 + q] or 0) + pr) % 256
      end
    end
    p = p + row + 1
    prev = cur
    local oy = floor(y / k)
    if oy < h then
      local base = oy * w + 1
      for x = 0, w * k - 1 do
        local r, g, b, a
        if ct == 3 then
          local v
          if depth == 8 then v = cur[x + 1]
          else local per = 8 / depth v = floor(cur[floor(x / per) + 1] / P2[8 - depth - (x % per) * depth]) % P2[depth] end
          r, g, b, a = pal[v * 3 + 1] or 0, pal[v * 3 + 2] or 0, pal[v * 3 + 3] or 0, tr and tr[v + 1] or 255
        elseif depth < 8 then
          local per = 8 / depth
          r = floor(cur[floor(x / per) + 1] / P2[8 - depth - (x % per) * depth]) % P2[depth] * 255 / div
          g, b, a = r, r, 255
        else
          local st = depth / 8
          local q = x * ch * st + 1
          r = cur[q]
          if ch >= 3 then g, b, a = cur[q + st], cur[q + 2 * st], ch == 4 and cur[q + 3 * st] or 255
          else g, b, a = r, r, ch == 2 and cur[q + st] or 255 end
        end
        if a > 0 then
          local o = base + floor(x / k)
          R[o], G[o], B[o], A[o] = R[o] + r * a, G[o] + g * a, B[o] + b * a, A[o] + a
        end
      end
    end
  end
  local px, al, any = {}, {}, false
  for q = 1, w * h do
    local a = A[q]
    if a > 0 then px[q] = floor(R[q] / a) * 65536 + floor(G[q] / a) * 256 + floor(B[q] / a) else px[q] = 0 end
    al[q] = a / 255 / k / k
    if al[q] < 0.99 then any = true end
  end
  return {w = w, h = h, px = px, a = any and al or nil, nw = W, nh = H}
end
function M.kind(s)
  if s:sub(1, 2) == "\255\216" then return "jpeg" end
  if s:sub(2, 4) == "PNG" then return "png" end
  if s:sub(1, 4) == "RIFF" and s:sub(9, 12) == "WEBP" then return "webp" end
  if s:sub(1, 1000):find("<svg", 1, true) or s:sub(1, 300):find("<?xml", 1, true) then return "svg" end
end
return M
