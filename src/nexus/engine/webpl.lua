-- webpl: WebP sem perda (VP8L) -> w, h, {0xAARRGGBB...}
local floor, byte = math.floor, string.byte
local P2 = {} for i = 0, 40 do P2[i] = 2 ^ i end
local ORD = {17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}
-- distancias curtas: linha * 16 + (8 - coluna)
local PLANE = {24,7,23,25,40,6,39,41,22,26,38,42,56,5,55,57,21,27,54,58,37,43,72,4,71,73,20,28,53,59,
  70,74,36,44,88,69,75,52,60,3,87,89,19,29,86,90,35,45,68,76,85,91,51,61,104,2,103,105,18,30,102,106,34,46,
  84,92,67,77,101,107,50,62,120,1,119,121,83,93,17,31,100,108,66,78,118,122,33,47,117,123,49,63,99,109,82,94,
  0,116,124,65,79,16,32,98,110,48,115,125,81,95,64,114,126,97,111,80,113,127,96,112}

local function broken() error("WebP quebrado", 0) end

-- tabela de Huffman: 9 bits direto, o resto por tamanho (bits lidos do menor)
local function codes(len, n)
  local cnt, nxt, used, last = {}, {}, 0, 0
  for i = 0, 15 do cnt[i] = 0 end
  for i = 0, n - 1 do
    local l = len[i] or 0
    if l > 0 then cnt[l] = cnt[l] + 1 used = used + 1 last = i end
  end
  local lut, long = {}, {}
  if used <= 1 then -- um simbolo so: nao gasta bits
    for q = 0, 511 do lut[q] = last * 16 end
    return {lut = lut, long = long}
  end
  local c = 0
  for i = 1, 15 do c = (c + cnt[i - 1]) * 2 nxt[i] = c end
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

-- ===== contas por canal em 0xAARRGGBB =====
local function add(x, y)
  local x1, x2, x3 = x % 256, x % 65536, x % 16777216
  local y1, y2, y3 = y % 256, y % 65536, y % 16777216
  return (x1 + y1) % 256 + (x2 - x1 + y2 - y1) % 65536 + (x3 - x2 + y3 - y2) % 16777216
    + (x - x3 + y - y3) % 4294967296
end
local function avg(x, y)
  local a, b = x % 256, y % 256
  local r = floor((a + b) / 2)
  x, y = (x - a) / 256, (y - b) / 256
  a, b = x % 256, y % 256
  r = r + floor((a + b) / 2) * 256
  x, y = (x - a) / 256, (y - b) / 256
  a, b = x % 256, y % 256
  return r + floor((a + b) / 2) * 65536 + floor(((x - a) / 256 + (y - b) / 256) / 2) * 16777216
end
local function channels(f, x, y, z)
  local r, m = 0, 1
  for _ = 1, 4 do
    local a, b, c = x % 256, y % 256, z % 256
    local v = f(a, b, c)
    r = r + (v < 0 and 0 or v > 255 and 255 or v) * m
    x, y, z, m = (x - a) / 256, (y - b) / 256, (z - c) / 256, m * 256
  end
  return r
end
local function full(a, b, c) return a + b - c end
local function half(a, b) local d = (a - b) / 2 return a + (d < 0 and -floor(-d) or floor(d)) end
local function dist(x, y)
  local s = 0
  for _ = 1, 4 do
    local a, b = x % 256, y % 256
    s = s + (a > b and a - b or b - a)
    x, y = (x - a) / 256, (y - b) / 256
  end
  return s
end
-- L, T, TL, TR
local PRED = {
  [0] = function() return 4278190080 end,
  function(l) return l end,
  function(_, t) return t end,
  function(_, _, _, tr) return tr end,
  function(_, _, tl) return tl end,
  function(l, t, _, tr) return avg(avg(l, tr), t) end,
  function(l, _, tl) return avg(l, tl) end,
  function(l, t) return avg(l, t) end,
  function(_, t, tl) return avg(tl, t) end,
  function(_, t, _, tr) return avg(t, tr) end,
  function(l, t, tl, tr) return avg(avg(l, tl), avg(t, tr)) end,
  function(l, t, tl) return dist(t, tl) < dist(l, tl) and l or t end,
  function(l, t, tl) return channels(full, l, t, tl) end,
  function(l, t, tl) local a = avg(l, t) return channels(half, a, tl, 0) end,
}

local function int8(v) return v < 128 and v or v - 256 end

local function decode(s, pos, len, tick, raw, W, H)
  local last, acc, nb = pos + len - 1, 0, 0
  if last > #s then broken() end
  local function get(k)
    while nb < k do
      acc = acc + (pos <= last and byte(s, pos) or 0) * P2[nb]
      pos, nb = pos + 1, nb + 8
    end
    local v = acc % P2[k]
    acc = (acc - v) / P2[k]
    nb = nb - k
    return v
  end
  local function sym(t)
    while nb < 15 do
      acc = acc + (pos <= last and byte(s, pos) or 0) * P2[nb]
      pos, nb = pos + 1, nb + 8
    end
    local v = t.lut[acc % 512]
    if v then
      local l = v % 16
      acc = floor(acc / P2[l])
      nb = nb - l
      return (v - l) / 16
    end
    for l = 10, 15 do
      local x = t.long[l]
      v = x and x[acc % P2[l]]
      if v then acc = floor(acc / P2[l]) nb = nb - l return v end
    end
    broken()
  end

  local function huffman(n)
    local lens = {}
    if get(1) == 1 then
      local two = get(1) == 1
      lens[get(get(1) == 1 and 8 or 1)] = 1
      if two then lens[get(8)] = 1 end
    else
      local cl = {}
      for i = 1, get(4) + 4 do cl[ORD[i]] = get(3) end
      local ct = codes(cl, 19)
      local max = n
      if get(1) == 1 then max = 2 + get(2 + 2 * get(3)) end
      local i, prev = 0, 8
      while i < n and max > 0 do
        max = max - 1
        local v = sym(ct)
        if v < 16 then
          lens[i] = v
          i = i + 1
          if v > 0 then prev = v end
        else
          local x, r = 0, 0
          if v == 16 then x, r = prev, 3 + get(2) elseif v == 17 then r = 3 + get(3) else r = 11 + get(7) end
          if i + r > n then broken() end
          for _ = 1, r do lens[i] = x i = i + 1 end
        end
      end
    end
    return codes(lens, n)
  end

  local function size(bits, v) return floor((v + P2[bits] - 1) / P2[bits]) end

  -- imagem codificada: a principal (main) pode trocar de codigos por blocos
  local function image(w, h, main)
    local cbits, csize, cache = 0, 0, {}
    if get(1) == 1 then
      cbits = get(4)
      if cbits < 1 or cbits > 11 then broken() end
      csize = P2[cbits]
      for i = 0, csize - 1 do cache[i] = 0 end
    end
    local mbits, meta, mw, ngroups = 0, nil, 0, 1
    if main and get(1) == 1 then
      mbits = get(3) + 2
      mw = size(mbits, w)
      meta = image(mw, size(mbits, h))
      for i = 1, #meta do
        local g = floor(meta[i] / 256) % 65536
        meta[i] = g
        if g >= ngroups then ngroups = g + 1 end
        -- cada grupo custa ~40 KB; o arquivo quebrado pede ate 65536
        if g >= 1000 then broken() end
      end
    end
    local groups = {}
    for i = 0, ngroups - 1 do
      groups[i] = {huffman(280 + csize), huffman(256), huffman(256), huffman(256), huffman(40)}
    end
    local function prefix(c)
      if c < 4 then return c + 1 end
      local extra = floor((c - 2) / 2)
      return (2 + c % 2) * P2[extra] + get(extra) + 1
    end
    -- multiplica em duas partes para nao passar da precisao do double
    local shift = P2[32 - cbits]
    local function remember(p)
      local lo = p % 65536
      local k = (lo * 506832829 + ((p - lo) / 65536 * 506832829 % 65536) * 65536) % 4294967296
      cache[floor(k / shift)] = p
    end
    local px, n, total = {}, 0, w * h
    local g, x, y, step = groups[0], 0, 0, 0
    local block = P2[mbits]
    while n < total do
      if meta and (x % block == 0 or step == 0) then g = groups[meta[floor(y / block) * mw + floor(x / block) + 1]] end
      step = step + 1
      if tick and step % 1024 == 1 then tick() end
      local v = sym(g[1])
      local count = 1
      if v < 256 then
        local r = sym(g[2])
        local b = sym(g[3])
        local p = sym(g[4]) * 16777216 + r * 65536 + v * 256 + b
        n = n + 1
        px[n] = p
        if csize > 0 then remember(p) end
      elseif v < 280 then
        count = prefix(v - 256)
        local d = prefix(sym(g[5]))
        if d > 120 then d = d - 120
        else
          local c = PLANE[d]
          d = floor(c / 16) * w + 8 - c % 16
          if d < 1 then d = 1 end
        end
        if d > n or n + count > total then broken() end
        for i = n + 1, n + count do
          local p = px[i - d]
          px[i] = p
          if csize > 0 then remember(p) end
        end
        n = n + count
        -- a copia pode parar no meio de outro bloco
        step = 0
      else
        local p = cache[v - 280]
        n = n + 1
        px[n] = p
        remember(p)
      end
      x = x + count
      while x >= w do x, y = x - w, y + 1 end
    end
    return px
  end

  local w, h = W, H
  if not raw then
    if get(8) ~= 47 then broken() end
    w, h = get(14) + 1, get(14) + 1
    get(1)
    if get(3) ~= 0 then broken() end
  end
  -- sem cabecalho e o alfa de um VP8: vale o limite do VP8
  if w * h > (raw and 2500000 or 1000000) then error("WebP grande demais", 0) end

  local todo, seen, xs = {}, {}, w
  while get(1) == 1 do
    local t = {type = get(2), w = xs}
    if seen[t.type] then broken() end
    seen[t.type] = true
    if t.type < 2 then
      t.bits = get(3) + 2
      t.bw = size(t.bits, xs)
      t.data = image(t.bw, size(t.bits, h))
    elseif t.type == 3 then
      local n = get(8) + 1
      local pal = image(n, 1)
      for i = 2, n do pal[i] = add(pal[i], pal[i - 1]) end
      t.pal, t.bits = pal, n <= 2 and 3 or n <= 4 and 2 or n <= 16 and 1 or 0
      xs = size(t.bits, xs)
    end
    todo[#todo + 1] = t
  end
  local px = image(xs, h, true)
  if (pos - 1) * 8 - nb > last * 8 then broken() end

  -- desfaz as transformadas na ordem inversa
  for k = #todo, 1, -1 do
    local t = todo[k]
    local tw, bits, data = t.w, t.bits, t.data
    if t.type == 3 then
      local out, pal = {}, t.pal
      local per, bpp = P2[bits], 8 / P2[bits]
      local mod, pw = P2[bpp], size(bits, tw)
      for y = 0, h - 1 do
        if tick and y % 16 == 0 then tick() end
        for x = 0, tw - 1 do
          local g = floor(px[y * pw + floor(x / per) + 1] / 256) % 256
          out[y * tw + x + 1] = pal[floor(g / P2[x % per * bpp]) % mod + 1] or 0
        end
      end
      px = out
    elseif t.type == 2 then -- soma o verde no vermelho e no azul
      for i = 1, tw * h do
        if tick and i % 4096 == 1 then tick() end
        local p = px[i]
        local b = p % 256
        local g = (p % 65536 - b) / 256
        local r = (p % 16777216 - g * 256 - b) / 65536
        px[i] = p - r * 65536 - b + (r + g) % 256 * 65536 + (b + g) % 256
      end
    else
      local block = P2[bits]
      for y = 0, h - 1 do
        if tick and y % 8 == 0 then tick() end
        local row, brow = y * tw, floor(y / block) * t.bw
        for x = 0, tw - 1 do
          local i = row + x + 1
          local c = data[brow + floor(x / block) + 1]
          local p = px[i]
          if t.type == 0 then
            local q
            if y == 0 then q = x == 0 and 4278190080 or px[i - 1]
            elseif x == 0 then q = px[i - tw]
            else
              local f = PRED[floor(c / 256) % 16] or PRED[0]
              q = f(px[i - 1], px[i - tw], px[i - tw - 1], px[i - tw + 1])
            end
            px[i] = add(p, q)
          else
            local b = p % 256
            local g = (p % 65536 - b) / 256
            local r = (p % 16777216 - g * 256 - b) / 65536
            local sg = int8(g)
            local nr = (r + floor(int8(c % 256) * sg / 32)) % 256
            local nbl = (b + floor(int8(floor(c / 256) % 256) * sg / 32)
              + floor(int8(floor(c / 65536) % 256) * int8(nr) / 32)) % 256
            px[i] = p - r * 65536 - b + nr * 65536 + nbl
          end
        end
      end
    end
  end
  return w, h, px
end

return function(bytes, pos, len, tick, semCabecalho, w, h)
  local ok, a, b, c = pcall(decode, bytes, pos, len, tick, semCabecalho, w, h)
  if ok then return a, b, c end
  return nil, tostring(a)
end
