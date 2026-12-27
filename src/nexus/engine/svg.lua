-- svg: desenho vetorial -> pontos, ja no tamanho da tela
local V, D = ...
local M = {}
local floor, max, min, abs, cos, sin, rad = math.floor, math.max, math.min, math.abs, math.cos, math.sin, math.rad
local function mul(a, b) -- a depois de b
  return {a[1] * b[1] + a[3] * b[2], a[2] * b[1] + a[4] * b[2], a[1] * b[3] + a[3] * b[4], a[2] * b[3] + a[4] * b[4],
    a[1] * b[5] + a[3] * b[6] + a[5], a[2] * b[5] + a[4] * b[6] + a[6]}
end
local function nums(s) local t = {} for n in s:gmatch("[%+%-]?[%d%.]+[eE]?%-?%d*") do t[#t + 1] = tonumber(n) or 0 end return t end
local function transform(s)
  local m = {1, 0, 0, 1, 0, 0}
  for f, a in s:gmatch("(%a+)%s*%(([^%)]*)%)") do
    local n = nums(a)
    local t
    if f == "matrix" then t = #n == 6 and n
    elseif f == "translate" then t = {1, 0, 0, 1, n[1] or 0, n[2] or 0}
    elseif f == "scale" then t = {n[1] or 1, 0, 0, n[2] or n[1] or 1, 0, 0}
    elseif f == "rotate" then
      local c, q = cos(rad(n[1] or 0)), sin(rad(n[1] or 0))
      t = {c, q, -q, c, 0, 0}
      if n[2] then t = mul(mul({1, 0, 0, 1, n[2], n[3] or 0}, t), {1, 0, 0, 1, -n[2], -(n[3] or 0)}) end
    end
    if t then m = mul(m, t) end
  end
  return m
end
local ARG = {M = 2, L = 2, H = 1, V = 1, C = 6, S = 4, Q = 4, T = 2, A = 7, Z = 0}
-- d -> lista de poligonos {x1,y1,x2,y2,..., closed=} em unidades do desenho
local function flatten(d, step)
  local polys, cur = {}, nil
  local x, y, sx, sy, cx, cy = 0, 0, 0, 0, nil, nil
  local pos, n = 1, #d
  local function num(flag)
    local a, b = d:find("^[%s,]*", pos)
    pos = b + 1
    if flag then local c = d:sub(pos, pos) pos = pos + 1 return c == "1" and 1 or 0 end
    local s, e = d:match("^([%+%-]?%d*%.?%d*)()", pos)
    if s == "" then return nil end
    local ex, e2 = d:match("^([eE][%+%-]?%d+)()", e)
    pos = e2 or e
    return tonumber(s .. (ex or ""))
  end
  local function to(a, b) if not cur then cur = {x, y} polys[#polys + 1] = cur end cur[#cur + 1] = a cur[#cur + 1] = b x, y = a, b end
  local function cubic(x1, y1, x2, y2, x3, y3)
    local x0, y0 = x, y
    local len = abs(x1 - x0) + abs(y1 - y0) + abs(x2 - x1) + abs(y2 - y1) + abs(x3 - x2) + abs(y3 - y2)
    local k = max(1, min(12, math.ceil(math.sqrt(len / step))))
    for i = 1, k do
      local t = i / k
      local u = 1 - t
      local a, b, c, e = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
      to(a * x0 + b * x1 + c * x2 + e * x3, a * y0 + b * y1 + c * y2 + e * y3)
    end
  end
  local cmd
  while pos <= n do
    local a, b = d:find("^[%s,]*", pos)
    pos = b + 1
    local c = d:match("^%a", pos)
    if c then cmd = c pos = pos + 1 elseif pos > n then break end
    if not cmd then break end
    local U = cmd:upper()
    local cnt = ARG[U]
    if not cnt then break end
    local rel = cmd ~= U
    local v = {}
    for i = 1, cnt do
      v[i] = num(U == "A" and (i == 4 or i == 5))
      if not v[i] then return polys end
    end
    local ox, oy = rel and x or 0, rel and y or 0
    if U == "M" then
      x, y = v[1] + ox, v[2] + oy
      sx, sy = x, y
      cur = {x, y}
      polys[#polys + 1] = cur
      cmd = rel and "l" or "L"
    elseif U == "L" then to(v[1] + ox, v[2] + oy)
    elseif U == "H" then to(v[1] + ox, y)
    elseif U == "V" then to(x, v[1] + oy)
    elseif U == "Z" then if cur then cur.closed = true end x, y = sx, sy cur = nil cmd = nil
    elseif U == "C" then cx, cy = v[3] + ox, v[4] + oy cubic(v[1] + ox, v[2] + oy, cx, cy, v[5] + ox, v[6] + oy)
    elseif U == "S" then
      local x1, y1 = x, y
      if cx then x1, y1 = 2 * x - cx, 2 * y - cy end
      cx, cy = v[1] + ox, v[2] + oy
      cubic(x1, y1, cx, cy, v[3] + ox, v[4] + oy)
    elseif U == "Q" or U == "T" then
      if U == "Q" then cx, cy = v[1] + ox, v[2] + oy v[1], v[2] = v[3], v[4]
      elseif cx then cx, cy = 2 * x - cx, 2 * y - cy else cx, cy = x, y end
      local ex, ey = v[1] + ox, v[2] + oy
      cubic(x + (cx - x) * 2 / 3, y + (cy - y) * 2 / 3, ex + (cx - ex) * 2 / 3, ey + (cy - ey) * 2 / 3, ex, ey)
    elseif U == "A" then
      local rx, ry, ph, fa, fs, ex, ey = abs(v[1]), abs(v[2]), rad(v[3]), v[4], v[5], v[6] + ox, v[7] + oy
      if rx == 0 or ry == 0 or (ex == x and ey == y) then to(ex, ey) else
        local c1, s1 = cos(ph), sin(ph)
        local dx, dy = (x - ex) / 2, (y - ey) / 2
        local px, py = c1 * dx + s1 * dy, -s1 * dx + c1 * dy
        local l = px * px / rx / rx + py * py / ry / ry
        if l > 1 then rx, ry = rx * math.sqrt(l), ry * math.sqrt(l) end
        local q = (rx * rx * ry * ry - rx * rx * py * py - ry * ry * px * px) / (rx * rx * py * py + ry * ry * px * px)
        q = math.sqrt(max(0, q)) * (fa == fs and -1 or 1)
        local qx, qy = q * rx * py / ry, -q * ry * px / rx
        local mx, my = c1 * qx - s1 * qy + (x + ex) / 2, s1 * qx + c1 * qy + (y + ey) / 2
        local at = math.atan2 or math.atan
        local t1 = at((py - qy) / ry, (px - qx) / rx)
        local dt = at((-py - qy) / ry, (-px - qx) / rx) - t1
        if fs == 0 and dt > 0 then dt = dt - 2 * math.pi elseif fs == 1 and dt < 0 then dt = dt + 2 * math.pi end
        local k = max(2, min(20, math.ceil(math.sqrt(abs(dt) * max(rx, ry) / step) * 1.5)))
        for i = 1, k do
          local t = t1 + dt * i / k
          local a1, b1 = rx * cos(t), ry * sin(t)
          to(mx + c1 * a1 - s1 * b1, my + s1 * a1 + c1 * b1)
        end
      end
    end
    if not U:find("[CSQT]") then cx, cy = nil, nil end
  end
  return polys
end
local SKIP = {defs = true, clippath = true, mask = true, symbol = true, lineargradient = true, radialgradient = true, pattern = true, filter = true, style = true, title = true, desc = true, metadata = true, marker = true, text = true}
local PROPS = {"fill", "stroke", "stroke-width", "fill-rule", "opacity", "fill-opacity", "stroke-opacity", "display"}

-- s: texto do svg; cw,ch: tamanho em px; tw,th: tamanho em pontos; color: cor atual
function M.draw(s, cw, ch, tw, th, color, tick)
  tick = tick or function() end
  if #s > 400000 or tw < 1 or th < 1 then return nil, "SVG grande demais" end
  s = s:gsub("<!%-%-.-%-%->", "")
  local head = s:match("<svg([^>]*)>") or ""
  local at0 = D.attributes("<" .. head, function(x) return x end)
  local vb = nums(at0.viewbox or "")
  if #vb < 4 then vb = {0, 0, tonumber((at0.width or ""):match("^[%d%.]+")) or cw, tonumber((at0.height or ""):match("^[%d%.]+")) or ch} end
  if vb[3] <= 0 or vb[4] <= 0 then return nil, "SVG vazio" end
  local kx, ky = cw / vb[3], ch / vb[4]
  local ox, oy = 0, 0
  if at0.preserveaspectratio ~= "none" then
    local k = min(kx, ky)
    ox, oy = (cw - vb[3] * k) / 2, (ch - vb[4] * k) / 2
    kx, ky = k, k
  end
  local SS = th <= 60 and 4 or 2 -- linhas por ponto
  local fx, fy = tw / cw, th / ch
  local base = {kx * fx, 0, 0, ky * fy * SS, (ox - vb[1] * kx) * fx, (oy - vb[2] * ky) * fy * SS}
  local R, G, B, A = {}, {}, {}, {}
  for i = 1, tw * th do R[i], G[i], B[i], A[i] = 0, 0, 0, 0 end
  -- cores de degrade: media das paradas
  local grads, cls, href = {}, {}, {}
  for ty, a, body in s:gmatch("<(%a+Gradient)([^>]*)>(.-)</%1>") do
    local id = a:match('id="([^"]+)"')
    local r, g, b, o, n = 0, 0, 0, 0, 0
    for st in body:gmatch("<stop([^>]*)>") do
      local c = V.color(st:match('stop%-color="([^"]+)"') or st:match("stop%-color:%s*([^;\"]+)") or "#000")
      if c and c ~= "current" then
        local so = tonumber(st:match('stop%-opacity="([^"]+)"') or st:match("stop%-opacity:%s*([%d%.]+)")) or 1
        r, g, b, o, n = r + c[1], g + c[2], b + c[3], o + c[4] * so, n + 1
      end
    end
    if id and n > 0 then grads[id] = {r / n, g / n, b / n, o / n} end
  end
  for a in s:gmatch("<%a+Gradient([^>]*)/>") do local id, h = a:match('id="([^"]+)"'), a:match('href="#([^"]+)"') if id and h then grads[id] = grads[h] end end
  for css in s:gmatch("<style[^>]*>(.-)</style>") do
    for sel, body in css:gmatch("([^{}]+){([^}]*)}") do
      for c in sel:gmatch("%.([%w_%-]+)") do cls[c] = (cls[c] or "") .. ";" .. body end
    end
  end
  local function paintOf(v, op)
    if not v or v == "none" or v == "transparent" then return nil end
    local id = v:match("url%(['\"]?#([^)'\"]+)")
    local c
    if id then c = grads[id] else c = V.color(v) end
    if c == "current" then c = color end
    if not c or c[4] * op <= 0.01 then return nil end
    return c, c[4] * op
  end
  -- preenche arestas {x1,y1,x2,y2 (y1<y2), dir}
  local function fill(edges, c, op, evenodd)
    if #edges == 0 then return end
    local y0, y1 = 1e9, -1e9
    for _, e in ipairs(edges) do if e[2] < y0 then y0 = e[2] end if e[4] > y1 then y1 = e[4] end end
    y0, y1 = max(0, floor(y0)), min(th * SS - 1, floor(y1))
    local bucket = {}
    for _, e in ipairs(edges) do
      local a, b = max(y0, math.ceil(e[2] - 0.5)), min(y1, math.ceil(e[4] - 0.5) - 1)
      if a <= b then
        local k = (e[3] - e[1]) / (e[4] - e[2])
        for y = a, b do
          local t = bucket[y]
          if not t then t = {} bucket[y] = t end
          t[#t + 1] = {e[1] + (y + 0.5 - e[2]) * k, e[5]}
        end
      end
    end
    local r, g, b = c[1], c[2], c[3]
    for row = floor(y0 / SS), floor(y1 / SS) do
      local cov, any = {}, false
      for sub = row * SS, row * SS + SS - 1 do
        local t = bucket[sub]
        if t then
          table.sort(t, function(p, q) return p[1] < q[1] end)
          local w = 0
          for i = 1, #t - 1 do
            w = w + t[i][2]
            if evenodd and i % 2 == 1 or not evenodd and w ~= 0 then
              local a, z = max(0, t[i][1]), min(tw, t[i + 1][1])
              if z > a then
                any = true
                local ia, iz = floor(a), floor(z)
                if ia == iz then cov[ia] = (cov[ia] or 0) + z - a
                else
                  cov[ia] = (cov[ia] or 0) + ia + 1 - a
                  for x = ia + 1, iz - 1 do cov[x] = (cov[x] or 0) + 1 end
                  if z > iz then cov[iz] = (cov[iz] or 0) + z - iz end
                end
              end
            end
          end
        end
      end
      if any then
        for x, v in pairs(cov) do
          if x < tw then
            local q = row * tw + x + 1
            local a = min(1, v / SS) * op
            local u = 1 - a
            R[q], G[q], B[q], A[q] = R[q] * u + r * a, G[q] * u + g * a, B[q] * u + b * a, A[q] * u + a
          end
        end
      end
    end
  end
  local function shape(polys, st)
    local m = st.m
    local fc, fo = paintOf(st.fill, st.op * st.fo)
    local sc, so = paintOf(st.stroke, st.op * st.so)
    local thin
    if not fc and not sc then return end
    local pts = {}
    for i, p in ipairs(polys) do
      local t = {closed = p.closed}
      for k = 1, #p - 1, 2 do t[k], t[k + 1] = m[1] * p[k] + m[3] * p[k + 1] + m[5], m[2] * p[k] + m[4] * p[k + 1] + m[6] end
      pts[i] = t
    end
    if fc then
      local e = {}
      for _, p in ipairs(pts) do
        local n = #p
        local px, py = p[n - 1], p[n]
        for k = 1, n - 1, 2 do
          local x, y = p[k], p[k + 1]
          if y > py then e[#e + 1] = {px, py, x, y, 1} elseif y < py then e[#e + 1] = {x, y, px, py, -1} end
          px, py = x, y
        end
      end
      fill(e, fc, fo, st.rule == "evenodd")
      -- marca minuscula de traco fino (o "certo" de uma caixa): sem engrossar, nenhum ponto passa da metade
      if not sc and tw <= 12 and th <= 12 then
        local x1, x2, y1, y2, area = 1e9, -1e9, 1e9, -1e9, 0
        for _, p in ipairs(pts) do
          local n = #p
          local px, py = p[n - 1], p[n]
          for k = 1, n - 1, 2 do
            local x, y = p[k], p[k + 1]
            x1, x2, y1, y2, area = min(x1, x), max(x2, x), min(y1, y), max(y2, y), area + px * y - x * py
            px, py = x, y
          end
        end
        local w, h = x2 - x1, (y2 - y1) / SS
        if w > 2 and h > 2 and w <= 6 and h <= 6 and abs(area) / 2 / SS < w * h * 0.3 then sc, so, thin = fc, fo, 0.25 end
      end
    end
    if sc then
      local k = math.sqrt(abs(m[1] * m[4] / SS - m[2] * m[3] / SS))
      local hw = thin or max(st.sw * k, 0.9) / 2
      local e = {}
      local function side(x1, y1, x2, y2) if y2 > y1 then e[#e + 1] = {x1, y1, x2, y2, 1} elseif y2 < y1 then e[#e + 1] = {x2, y2, x1, y1, -1} end end
      for _, p in ipairs(pts) do
        local n = #p
        for q = p.closed and 1 or 3, n - 1, 2 do
          local x1, y1 = p[q - 2] or p[n - 1], p[q - 1] or p[n]
          local x2, y2 = p[q], p[q + 1]
          local dx, dy = x2 - x1, (y2 - y1) / SS
          local l = math.sqrt(dx * dx + dy * dy)
          if l > 0.01 then
            local nx, ny = -dy / l * hw, dx / l * hw * SS
            local tx, ty = dx / l * hw * 0.5, dy / l * hw * 0.5 * SS
            x1, y1, x2, y2 = x1 - tx, y1 - ty, x2 + tx, y2 + ty
            side(x1 + nx, y1 + ny, x2 + nx, y2 + ny) side(x2 + nx, y2 + ny, x2 - nx, y2 - ny)
            side(x2 - nx, y2 - ny, x1 - nx, y1 - ny) side(x1 - nx, y1 - ny, x1 + nx, y1 + ny)
          end
        end
      end
      fill(e, sc, so, false)
    end
  end
  local top = {m = base, fill = "#000", stroke = "none", sw = 1, op = 1, fo = 1, so = 1}
  local stack, skip, count = {top}, 0, 0
  local function state(p, at)
    local st = {}
    for k, v in pairs(p) do st[k] = v end
    local css = at.style or ""
    if at.class then for c in at.class:gmatch("%S+") do if cls[c] then css = cls[c] .. ";" .. css end end end
    local function prop(n)
      if css ~= "" then
        local v = (";" .. css):match("[;%s]" .. n:gsub("%-", "%%-") .. "%s*:%s*([^;]+)")
        if v then return V.trim(v) end
      end
      return at[n]
    end
    for _, n in ipairs(PROPS) do
      local v = prop(n)
      if v and v ~= "inherit" then
        if n == "fill" or n == "stroke" then st[n] = v
        elseif n == "stroke-width" then st.sw = tonumber(v:match("^[%d%.]+")) or st.sw
        elseif n == "fill-rule" then st.rule = v
        elseif n == "display" then if v == "none" then st.op = 0 end
        else
          local o = tonumber(v:match("^[%d%.]+")) or 1
          if v:find("%%") then o = o / 100 end
          if n == "opacity" then st.op = st.op * o elseif n == "fill-opacity" then st.fo = o else st.so = o end
        end
      end
    end
    if at.transform then st.m = mul(p.m, transform(at.transform)) end
    return st
  end
  local step = max(vb[3] / tw, vb[4] / th) * 1.5
  for close, name, raw in s:gmatch("<(/?)([%a][%w:]*)([^>]*)>") do
    name = name:lower()
    local self = raw:sub(-1) == "/"
    if SKIP[name] then
      if close == "/" then skip = max(0, skip - 1) elseif not self then skip = skip + 1 end
    elseif skip == 0 then
      if close == "/" then if (name == "g" or name == "svg" or name == "a") and #stack > 1 then stack[#stack] = nil end
      else
        count = count + 1
        if count % 4 == 0 then tick() end
        local at = D.attributes(raw, function(x) return x end)
        local st = state(stack[#stack], at)
        local function N(k, d) local v = at[k] return v and tonumber(v:match("^[%+%-]?[%d%.]+")) or d or 0 end
        if name == "g" or name == "svg" or name == "a" then if not self then stack[#stack + 1] = st end
        elseif st.op > 0 then
          local p
          if name == "path" then p = flatten(at.d or "", step)
          elseif name == "rect" then
            local x, y, w, h = N("x"), N("y"), N("width"), N("height")
            if at.width == "100%" then w, h = vb[3], vb[4] end
            local r = min(N("rx", N("ry")), w / 2, h / 2)
            if r > 0 then p = flatten(("M%f %fh%fa%f %f 0 0 1 %f %fv%fa%f %f 0 0 1 %f %fh%fa%f %f 0 0 1 %f %fv%fa%f %f 0 0 1 %f %fz"):format(
              x + r, y, w - 2 * r, r, r, r, r, h - 2 * r, r, r, -r, r, 2 * r - w, r, r, -r, -r, 2 * r - h, r, r, r, -r), step)
            else p = {{x, y, x + w, y, x + w, y + h, x, y + h, closed = true}} end
          elseif name == "circle" or name == "ellipse" then
            local x, y, rx, ry = N("cx"), N("cy"), N("rx", N("r")), N("ry", N("r"))
            local m = st.m
            local dx, dy = rx * m[1], ry * m[4] / SS -- raios em pontos
            if (st.fill == "none" or st.fill == "transparent") and m[2] == 0 and m[3] == 0 and dx > 1 and dy > 1 and max(dx, dy) < 12 then
              -- anel pequeno: encaixa na grade de pontos, senao um lado sai fino e o outro borrado
              local hw = max(st.sw * math.sqrt(m[1] * m[4] / SS), 0.9) / 2
              local function fit(c, r)
                local d = max(2, floor(2 * (r + hw) + 0.5))
                return floor(c - d / 2 + 0.5) + d / 2, d / 2 - hw
              end
              local a, b = fit(x * m[1] + m[5], dx)
              local c, d = fit((y * m[4] + m[6]) / SS, dy)
              x, rx, y, ry = (a - m[5]) / m[1], b / m[1], (c * SS - m[6]) / m[4], d * SS / m[4]
            end
            local t, k = {closed = true}, 16
            for i = 0, k - 1 do t[#t + 1] = x + rx * cos(i * 2 * math.pi / k) t[#t + 1] = y + ry * sin(i * 2 * math.pi / k) end
            p = {t}
          elseif name == "polygon" or name == "polyline" then p = {nums(at.points or "")} p[1].closed = name == "polygon"
          elseif name == "line" then p = {{N("x1"), N("y1"), N("x2"), N("y2")}} end
          if p and #p > 0 then shape(p, st) end
        end
      end
    end
  end
  local px, any = {}, false
  for i = 1, tw * th do
    local a = A[i]
    if a > 0.01 then
      any = true
      px[i] = floor(min(1, R[i] / a) * 255 + 0.5) * 65536 + floor(min(1, G[i] / a) * 255 + 0.5) * 256 + floor(min(1, B[i] / a) * 255 + 0.5)
    else px[i] = 0 end
  end
  if not any then return nil, "SVG sem desenho" end
  return {w = tw, h = th, px = px, a = A, exact = true, words = s:find("<text[ >]") ~= nil}
end
return M
