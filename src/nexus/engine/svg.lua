-- svg: vector drawing -> points, already at screen size
local V, D = ...
local M = {}
local floor, max, min, abs, cos, sin, rad = math.floor, math.max, math.min, math.abs, math.cos, math.sin, math.rad
local function mul(a, b) -- a after b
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
-- d -> list of polygons {x1,y1,x2,y2,..., closed=} in drawing units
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
-- icons every site uses: recognised by their geometry (outline near the model's lines, and the whole model covered),
-- and drawn point by point. Lines in 0..1 of the drawing's box.
local function ringAt(c, r) local t = {} for i = 0, 16 do t[#t + 1] = c + r * cos(i * math.pi / 8) t[#t + 1] = c + r * sin(i * math.pi / 8) end return t end
-- brings the lines to its own 0..1 box
local function unit(lines)
  local x1, x2, y1, y2 = 1e9, -1e9, 1e9, -1e9
  for _, l in ipairs(lines) do for i = 1, #l, 2 do x1, x2, y1, y2 = min(x1, l[i]), max(x2, l[i]), min(y1, l[i + 1]), max(y2, l[i + 1]) end end
  for _, l in ipairs(lines) do for i = 1, #l, 2 do l[i], l[i + 1] = (l[i] - x1) / (x2 - x1), (l[i + 1] - y1) / (y2 - y1) end end
  return lines
end
-- the same for the outline of a path
local function outline(d)
  local lines = flatten(d, 2)
  for _, p in ipairs(lines) do if p.closed then p[#p + 1], p[#p + 2] = p[1], p[2] end end
  return unit(lines)
end
-- the three orbits and the nucleus of the atom
local function atom()
  local lines = {}
  for k = 0, 3 do
    local rx, ry, c, q = k == 3 and 2 or 11, k == 3 and 2 or 4.2, cos(k * math.pi / 3), sin(k * math.pi / 3)
    local l = {}
    for i = 0, 24 do
      local a, b = rx * cos(i * math.pi / 12), ry * sin(i * math.pi / 12)
      l[#l + 1], l[#l + 2] = a * c - b * q, a * q + b * c
    end
    lines[#lines + 1] = l
  end
  return unit(lines)
end
local ICONS = {
  {"x", {{0, 0, 1, 1}, {1, 0, 0, 1}}, {"#.#/.#./#.#", "#...#/.#.#./..#../.#.#./#...#"}},
  {"plus", {{.5, 0, .5, 1}, {0, .5, 1, .5}}, {".#./###/.#.", "..#../..#../#####/..#../..#.."}},
  {"check", {{0, .55, .33, 1, 1, 0}}, {"..#/#.#/.#.", "...#/#.#./.#..", "....#/...#./#.#../.#..."}, 1.3},
  {"down", {{0, 0, .5, 1, 1, 0}}, {"#.#/.#.", "#..#/.##.", "#...#/.#.#./..#..", "#.....#/.#...#./..#.#../...#..."}, 2},
  {"up", {{0, 1, .5, 0, 1, 1}}, {".#./#.#", ".##./#..#", "..#../.#.#./#...#", "...#.../..#.#../.#...#./#.....#"}, 2},
  {"right", {{0, 0, 1, .5, 0, 1}}, {"#./.#/#.", "#../.#./..#/.#./#..", "#.../.#../..#./...#/..#./.#../#..."}, .5},
  {"left", {{1, 0, 0, .5, 1, 1}}, {".#/#./.#", "..#/.#./#../.#./..#", "...#/..#./.#../#.../.#../..#./...#"}, .5},
  {"menu", {{0, 0, 1, 0}, {0, .5, 1, .5}, {0, 1, 1, 1}}, {"###/.../###", "####/..../####", "####/..../####/..../####", "#####/...../#####/...../#####"}, 1.3},
  {"arrow-right", {{0, .5, 1, .5}, {.5, 0, 1, .5, .5, 1}}, {"..#./####/..#.", "..#../...#./#####/...#./..#.."}},
  {"arrow-left", {{0, .5, 1, .5}, {.5, 0, 0, .5, .5, 1}}, {".#../####/.#..", "..#../.#.../#####/.#.../..#.."}},
  {"arrow-down", {{.5, 0, .5, 1}, {0, .5, .5, 1, 1, .5}}, {".#./.#./###/.#.", "..#../..#../#.#.#/.###./..#.."}},
  {"arrow-up", {{.5, 0, .5, 1}, {0, .5, .5, 0, 1, .5}}, {".#./###/.#./.#.", "..#../.###./#.#.#/..#../..#.."}},
  {"arrow-up-right", {{0, 1, 1, 0}, {0, 0, 1, 0, 1, 1}}, {"####/..##/.#.#/#...", "#####/...##/..#.#/.#..#/#...."}},
  {"search", {ringAt(.43, .43), {.74, .74, 1, 1}}, {"###./#.#./###./...#", ".##../#..#./#..#./.##../....#", ".###../#...#./#...#./#...#./.###../.....#"}},
  -- detail finer than a point: without its own drawing they become a block
  {"instagram", {{0, 0, 1, 0, 1, 1, 0, 1, 0, 0}, ringAt(.5, .22), {.775, .225, .785, .225}}, {"###/#.#/###", "####/#.##/#..#/####", "#####/#..##/#.#.#/#...#/#####",
    "######/#...##/#.##.#/#.##.#/#....#/######", ".######./#....#.#/#..##..#/#.#..#.#/#.#..#.#/#..##..#/#......#/.######."}},
  {"moon", outline("M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"), {"##./#../###", ".##./##../##.#/.##.", ".##../##.../##.../###.#/.###.",
    "..##../.##.../###.../###..#/.#####/..###."}},
  {"gear", {outline("M12.2 2h-.4a2 2 0 0 0-2 2v.2a2 2 0 0 1-1 1.7l-.4.3a2 2 0 0 1-2 0l-.2-.1a2 2 0 0 0-2.7.7l-.2.4a2 2 0 0 0 .7 2.7l.2.1a2 2 0 0 1 1 1.7v.5a2 2 0 0 1-1 1.8l-.2.1a2 2 0 0 0-.7 2.7l.2.4a2 2 0 0 0 2.7.7l.2-.1a2 2 0 0 1 2 0l.4.3a2 2 0 0 1 1 1.7v.2a2 2 0 0 0 2 2h.4a2 2 0 0 0 2-2v-.2a2 2 0 0 1 1-1.7l.4-.3a2 2 0 0 1 2 0l.2.1a2 2 0 0 0 2.7-.7l.2-.4a2 2 0 0 0-.7-2.7l-.2-.1a2 2 0 0 1-1-1.8v-.5a2 2 0 0 1 1-1.7l.2-.1a2 2 0 0 0 .7-2.7l-.2-.4a2 2 0 0 0-2.7-.7l-.2.1a2 2 0 0 1-2 0l-.4-.3a2 2 0 0 1-1-1.7V4a2 2 0 0 0-2-2z")[1], ringAt(.5, .15)},
    {".#./#.#/.#.", ".##./#..#/#..#/.##.", "#.#.#/.###./##.##/.###./#.#.#", "..##../#.##.#/.#..#./.#..#./#.##.#/..##..",
    "...##.../.#.##.#./..####../###..###/###..###/..####../.#.##.#./...##..."}},
  {"atom", atom(), {"#.#/.#./#.#", "#..#/.##./.##./#..#", "#.#.#/.###./#####/.###./#.#.#", ".#..#./..##../##..##/##..##/..##../.#..#.",
    "..#..#../..####../##.##.##/#..##..#/##.##.##/..####../..#..#..", "...#..#.../...####.../.########./#..#..#..#/#...##...#/#..#..#..#/.########./...####.../...#..#..."}},
}
local function near(x, y, segs, tol)
  for i = 1, #segs, 4 do
    local ax, ay, bx, by = segs[i], segs[i + 1], segs[i + 2], segs[i + 3]
    local dx, dy = bx - ax, by - ay
    local l = dx * dx + dy * dy
    local t = l > 0 and max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / l)) or 0
    local ex, ey = x - ax - t * dx, y - ay - t * dy
    if ex * ex + ey * ey <= tol then return true end
  end
  return false
end
local function sample(segs, step, out)
  for i = 1, #segs, 4 do
    local ax, ay, dx, dy = segs[i], segs[i + 1], segs[i + 2] - segs[i], segs[i + 3] - segs[i + 1]
    local k = math.ceil(math.sqrt(dx * dx + dy * dy) / step)
    for j = 0, k do local t = k > 0 and j / k or 0 out[#out + 1] = ax + dx * t out[#out + 1] = ay + dy * t end
  end
  return out
end
-- segs: outline in points, {x1,y1,x2,y2,...}; returns its own drawing and its box, or nil
local function known(segs, tw, th)
  local x1, x2, y1, y2 = 1e9, -1e9, 1e9, -1e9
  for i = 1, #segs, 2 do x1, x2, y1, y2 = min(x1, segs[i]), max(x2, segs[i]), min(y1, segs[i + 1]), max(y2, segs[i + 1]) end
  local w, h = x2 - x1, y2 - y1
  local m = max(w, h)
  if m < 1.5 or h < 0.5 then return nil end
  local ink = sample(segs, m / 20, {})
  if #ink > 1600 then return nil end -- drawing full of detail: not a simple icon
  for _, ic in ipairs(ICONS) do
    local r = w / h
    if not ic[4] and r > 0.7 and r < 1.45 or ic[4] and r > ic[4] * 0.6 and r < ic[4] * 1.6 then
      local t = {}
      for _, l in ipairs(ic[2]) do
        for k = 1, #l - 3, 2 do t[#t + 1] = x1 + l[k] * w t[#t + 1] = y1 + l[k + 1] * h t[#t + 1] = x1 + l[k + 2] * w t[#t + 1] = y1 + l[k + 3] * h end
      end
      local tol, ok = (m * 0.12) ^ 2, true
      for i = 1, #ink, 2 do if not near(ink[i], ink[i + 1], t, tol) then ok = false break end end
      if ok then
        local model = sample(t, m / 12, {})
        for i = 1, #model, 2 do if not near(model[i], model[i + 1], segs, tol * 1.2) then ok = false break end end
      end
      if ok then
        local pick
        for _, v in ipairs(ic[3]) do
          local gw, gh = v:find("/") - 1, select(2, v:gsub("/", "")) + 1
          -- the three strokes need 5 points: in a box of 4 one is left over, a drawing taller than it
          local fits = gh <= th or ic[1] == "menu" and th == 4 and gh == 5
          -- in a bigger drawing, a smaller own drawing would shrink the icon
          local big = tw > 8 or th > 8
          if gw <= tw and fits and (not big or gw >= w - 0.5) and (not pick or gw <= w + 2.1 and gh <= h + 3) then pick = {v, gw, gh} end
        end
        if pick then return pick[1], pick[2], pick[3], (x1 + x2) / 2, (y1 + y2) / 2 end
        return nil
      end
    end
  end
end
-- the element with that id: name, attributes and content
local function find(s, id)
  local at = s:find("%sid=[\"']" .. id:gsub("%p", "%%%0") .. "[\"']")
  if not at then return nil end
  local a = at
  while a > 1 and s:sub(a, a) ~= "<" do a = a - 1 end
  local tag, attrs, z = s:match("^<([%a][%w:]*)([^>]*)>()", a)
  if not tag then return nil end
  if attrs:sub(-1) == "/" then return tag, attrs:sub(1, -2), "" end
  local depth, p = 1, z
  while true do
    local i, j, close, rest = s:find("<(/?)" .. tag .. "([^>]*)>", p)
    if not i then return nil end
    if close == "/" then depth = depth - 1 elseif rest:sub(-1) ~= "/" then depth = depth + 1 end
    if depth == 0 then return tag, attrs, s:sub(z, i - 1) end
    p = j + 1
  end
end
-- <use href="#id"> of the drawing itself becomes what it points to (symbol with viewBox: scales to the use size)
local function expand(s)
  if not s:find("<use", 1, true) then return s end
  local n = 0
  return (s:gsub("<use([^>]-)/?>", function(raw)
    n = n + 1
    local id = raw:match("href%s*=%s*[\"']#([^\"']+)[\"']")
    if not id or n > 40 then return "" end
    local tag, attrs, body = find(s, id)
    if not tag then return "" end
    local function num(a, k) return tonumber((a:match("%s" .. k .. "%s*=%s*[\"']([%+%-]?[%d%.]+)[\"']"))) end
    local move = ("translate(%s %s)"):format(num(raw, "x") or 0, num(raw, "y") or 0)
    if tag == "symbol" then
      local vb = nums(attrs:match("viewBox%s*=%s*[\"']([^\"']*)") or "")
      local head = s:match("<svg[^>]*>") or ""
      local outer = nums(head:match("viewBox%s*=%s*[\"']([^\"']*)") or "")
      local w, h = num(raw, "width") or outer[3] or num(head, "width") or vb[3], num(raw, "height") or outer[4] or num(head, "height") or vb[4]
      if #vb == 4 and vb[3] > 0 and vb[4] > 0 then
        local k = min(w / vb[3], h / vb[4])
        move = move .. (" translate(%f %f) scale(%f) translate(%f %f)"):format((w - vb[3] * k) / 2, (h - vb[4] * k) / 2, k, -vb[1], -vb[2])
      end
    else body = "<" .. tag .. attrs .. ">" .. body .. "</" .. tag .. ">" end
    local keep = raw:gsub("%s[%w:]*href%s*=%s*[\"'][^\"']*[\"']", ""):gsub("%stransform%s*=%s*[\"'][^\"']*[\"']", "")
    local own = raw:match("%stransform%s*=%s*[\"']([^\"']*)[\"']") or ""
    local inner = tag == "symbol" and "<g" .. attrs .. ">" .. body .. "</g>" or body
    return "<g" .. keep .. ' transform="' .. own .. " " .. move .. '">' .. inner .. "</g>"
  end))
end
-- the file that a <use href="sprite.svg#id"> cites, if the drawing depends on another
local EXTERNAL = "href%s*=%s*[\"']([^\"'#]+)#([^\"']+)[\"']"
function M.external(s)
  for attrs in s:gmatch("<use([^>]*)>") do
    local file = attrs:match(EXTERNAL)
    if file then return file end
  end
end
-- puts into the drawing itself what it uses from the sheet (and its gradients)
function M.sprite(s, sheet)
  local want, defs = M.external(s), {}
  s = s:gsub("<use([^>]*)>", function(attrs)
    local file, id = attrs:match(EXTERNAL)
    if file ~= want then return nil end
    local tag, a, body = find(sheet, id)
    if tag then defs[#defs + 1] = "<" .. tag .. a .. ">" .. body .. "</" .. tag .. ">" end
    return "<use" .. attrs:gsub(EXTERNAL, function() return 'href="#' .. id .. '"' end) .. ">"
  end)
  if #defs == 0 then return s end
  for g in sheet:gmatch("<linearGradient.-</linearGradient>") do defs[#defs + 1] = g end
  for g in sheet:gmatch("<radialGradient.-</radialGradient>") do defs[#defs + 1] = g end
  return (s:gsub("<svg[^>]*>", function(head) return head .. "<defs>" .. table.concat(defs) .. "</defs>" end, 1))
end
local SKIP = {defs = true, clippath = true, mask = true, symbol = true, lineargradient = true, radialgradient = true, pattern = true, filter = true, style = true, title = true, desc = true, metadata = true, marker = true, text = true}
local PROPS = {"fill", "stroke", "stroke-width", "fill-rule", "opacity", "fill-opacity", "stroke-opacity", "display", "stroke-dasharray", "stroke-dashoffset"}

-- cuts the broken lines into the dashes of the dash pattern (dash and off in points; y comes in rows, SS per point)
local function dashed(pts, dash, off, SS)
  local total = 0
  for _, d in ipairs(dash) do total = total + d end
  local out = {}
  for _, p in ipairs(pts) do
    local n, i, left, on = #p, 1, dash[1], true
    local skip = off % total
    while skip >= left and skip > 0 do skip = skip - left i = i % #dash + 1 left, on = dash[i], not on end
    left = left - skip
    local run
    for q = p.closed and 1 or 3, n - 1, 2 do
      local x1, y1 = p[q - 2] or p[n - 1], p[q - 1] or p[n]
      local x2, y2 = p[q], p[q + 1]
      local len = math.sqrt((x2 - x1) ^ 2 + ((y2 - y1) / SS) ^ 2)
      local at = 0
      while at < len do
        local take = min(left, len - at)
        if on and take > 0 then
          local a, b = at / len, (at + take) / len
          if not run then run = {x1 + (x2 - x1) * a, y1 + (y2 - y1) * a} out[#out + 1] = run end
          run[#run + 1], run[#run + 2] = x1 + (x2 - x1) * b, y1 + (y2 - y1) * b
        end
        at, left = at + take, left - take
        if left <= 1e-9 then i = i % #dash + 1 left, on, run = dash[i], not on, nil end
      end
    end
  end
  return out
end

-- hinting: moves the edges of a flat low drawing (a wordmark) onto whole points, so that equal stems
-- stay equal and gaps stay open. vals: {from, to} knots sorted by from; returns the moved value
local function along(knots, v)
  local a = knots[1]
  for i = 2, #knots do
    local b = knots[i]
    if v <= b[1] then return b[1] > a[1] and a[2] + (v - a[1]) * (b[2] - a[2]) / (b[1] - a[1]) or b[2] end
    a = b
  end
  return a[2] + v - a[1]
end
-- where each edge goes between from and to; a stroke at either end keeps its rounded width
local function fit(edges, from, to)
  table.sort(edges)
  local k, n = {edges[1]}, 1
  for i = 2, #edges do if edges[i] - k[n] > 0.5 then n = n + 1 k[n] = edges[i] end end
  k[max(n, 2)] = edges[#edges]
  n = #k
  local knots, scale = {}, (to - from) / max(k[n] - k[1], 0.01)
  local function stroke(w) return w <= 2.5 and max(1, floor(w + 0.501)) end
  for i = 1, n do
    local at = from + floor((k[i] - k[1]) * scale + 0.501)
    local w = i == 2 and i < n and stroke(k[2] - k[1])
    if w then at = from + w end
    w = i == n - 1 and i > 1 and stroke(k[n] - k[i])
    if w then at = to - w end
    if i == n then at = to end
    knots[i] = {k[i], max(at, i > 1 and knots[i - 1][2] or at)}
  end
  return knots
end
-- polys: the subpaths of the drawing, in points across and SS lines per point down
local function hint(polys, SS, width)
  local boxes, ys = {}, {}
  for _, p in ipairs(polys) do
    local n = #p
    local b = {1e9, -1e9, 1e9, -1e9, p = p}
    for k = 1, n - 1, 2 do
      local x, y = p[k], p[k + 1] / SS
      b[1], b[2], b[3], b[4] = min(b[1], x), max(b[2], x), min(b[3], y), max(b[4], y)
      local u, v = p[k + 2] or p[1], (p[k + 3] or p[2]) / SS
      if abs(y - v) < 0.05 and abs(x - u) > 0.5 then ys[#ys + 1] = y end
      if abs(x - u) < 0.05 and abs(y - v) > 0.5 then b[#b + 1] = x end
    end
    b[#b + 1], b[#b + 2] = b[1], b[2]
    ys[#ys + 1], ys[#ys + 2] = b[3], b[4]
    boxes[#boxes + 1] = b
  end
  table.sort(boxes, function(a, b) return a[1] < b[1] end)
  -- heights that nearly coincide (baseline, x-height with overshoot) are one line
  table.sort(ys)
  local down, i = {}, 1
  while i <= #ys do
    local j, sum = i, ys[i]
    while ys[j + 1] and ys[j + 1] - ys[j] <= 0.3 do j = j + 1 sum = sum + ys[j] end
    local to = floor(sum / (j - i + 1) + 0.5)
    for k = i, j do down[k] = {ys[k], to} end
    i = j + 1
  end
  -- subpaths that share columns (a letter and its hole) move together
  local i, right = 1, -1e9
  while i <= #boxes do
    local j, last = i, boxes[i][2]
    while boxes[j + 1] and boxes[j + 1][1] <= last + 0.25 do j = j + 1 last = max(last, boxes[j][2]) end
    local xs = {}
    for k = i, j do for e = 5, #boxes[k] do xs[#xs + 1] = boxes[k][e] end end
    table.sort(xs)
    -- width rounded down, the same wherever the letter falls, so that the gaps fit; a lone stem keeps its stroke
    local from, w = max(floor(xs[1] + 0.5), right + 1), last - xs[1]
    w = w <= 2.5 and max(1, floor(w + 0.501)) or floor(w + 0.25)
    local knots = fit(xs, from, min(width, from + w))
    for k = i, j do
      local p = boxes[k].p
      for q = 1, #p - 1, 2 do p[q], p[q + 1] = along(knots, p[q]), along(down, p[q + 1] / SS) * SS end
    end
    right, i = knots[#knots][2], j + 1
  end
end

-- s: svg text; cw,ch: size in px; tw,th: size in points; color: current colour
function M.draw(s, cw, ch, tw, th, color, tick)
  tick = tick or function() end
  if #s > 400000 or tw < 1 or th < 1 then return nil, "SVG too big" end
  s = expand((s:gsub("<!%-%-.-%-%->", "")))
  local head = s:match("<svg([^>]*)>") or ""
  local at0 = D.attributes("<" .. head, function(x) return x end)
  local vb = nums(at0.viewbox or "")
  if #vb < 4 then vb = {0, 0, tonumber((at0.width or ""):match("^[%d%.]+")) or cw, tonumber((at0.height or ""):match("^[%d%.]+")) or ch} end
  if vb[3] <= 0 or vb[4] <= 0 then return nil, "empty SVG" end
  local kx, ky = cw / vb[3], ch / vb[4]
  local ox, oy = 0, 0
  if at0.preserveaspectratio ~= "none" then
    local k = min(kx, ky)
    ox, oy = (cw - vb[3] * k) / 2, (ch - vb[4] * k) / 2
    kx, ky = k, k
  end
  local SS = th <= 60 and 4 or 2 -- lines per point
  local fx, fy = tw / cw, th / ch
  local base = {kx * fx, 0, 0, ky * fy * SS, (ox - vb[1] * kx) * fx, (oy - vb[2] * ky) * fy * SS}
  local R, G, B, A = {}, {}, {}, {}
  for i = 1, tw * th do R[i], G[i], B[i], A[i] = 0, 0, 0, 0 end
  -- gradient colours: average of the stops
  local grads, cls, href = {}, {}, {}
  local function same(x) return x end
  local heirs = {}
  for ty, a, z in s:gmatch("<(%a+Gradient)([^>]*)>()") do
    local at = D.attributes(a, same)
    local r, g, b, o, n = 0, 0, 0, 0, 0
    local last = a:sub(-1) ~= "/" and s:find("</" .. ty, z, true)
    for st in (last and s:sub(z, last - 1) or ""):gmatch("<stop([^>]*)>") do
      local p = D.attributes(st, same)
      local css = p.style or ""
      local c = V.color(p["stop-color"] or css:match("stop%-color:%s*([^;]+)") or "#000")
      if c and c ~= "current" then
        local so = tonumber(p["stop-opacity"] or css:match("stop%-opacity:%s*([%d%.]+)")) or 1
        r, g, b, o, n = r + c[1], g + c[2], b + c[3], o + c[4] * so, n + 1
      end
    end
    local from = (at.href or at["xlink:href"] or ""):match("^#(.+)")
    if at.id and n > 0 then grads[at.id] = {r / n, g / n, b / n, o / n}
    elseif at.id and from then heirs[at.id] = from end
  end
  for id, from in pairs(heirs) do grads[id] = grads[from] end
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
  -- fills edges {x1,y1,x2,y2 (y1<y2), dir}
  local function fill(edges, c, op, evenodd, cut)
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
            local a = min(1, v / SS) * op * (cut and cut[q] or 1)
            local u = 1 - a
            R[q], G[q], B[q], A[q] = R[q] * u + r * a, G[q] * u + g * a, B[q] * u + b * a, A[q] * u + a
          end
        end
      end
    end
  end
  local small = tw <= 12 and th <= 12
  local low = tw > 12 and th <= 16
  local list = {} -- shapes already in points, painted after the whole drawing was seen
  local cx, cy -- middle of the axes that have a line right in the centre of an even grid
  local function shape(sh)
    local pts, st = sh.pts, sh.st
    local m = st.m
    local fc, fo = paintOf(st.fill, st.op * st.fo)
    local sc, so = paintOf(st.stroke, st.op * st.so)
    local thin
    if not fc and not sc then return end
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
      fill(e, fc, fo, st.rule == "evenodd", st.cut)
      -- small mark of a thin stroke (the 'right' of a box): without thickening, no point goes past half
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
      local hw = thin or sh.one and 0.5 or max(st.sw * k, 0.9) / 2
      local e = {}
      local lines, dash = pts, st["stroke-dasharray"] and nums(st["stroke-dasharray"])
      if dash and #dash > 0 then
        if #dash % 2 == 1 then for i = 1, #dash do dash[#dash + 1] = dash[i] end end
        local total = 0
        for i = 1, #dash do dash[i] = abs(dash[i]) * k total = total + dash[i] end
        -- a repetition smaller than two points is not seen: the solid stroke stays
        if total >= 2 then lines = dashed(pts, dash, (tonumber((st["stroke-dashoffset"] or ""):match("^%-?[%d%.]+")) or 0) * k, SS) end
      end
      local function side(x1, y1, x2, y2) if y2 > y1 then e[#e + 1] = {x1, y1, x2, y2, 1} elseif y2 < y1 then e[#e + 1] = {x2, y2, x1, y1, -1} end end
      for _, p in ipairs(lines) do
        local n = #p
        for q = p.closed and 1 or 3, n - 1, 2 do
          local x1, y1 = p[q - 2] or p[n - 1], p[q - 1] or p[n]
          local x2, y2 = p[q], p[q + 1]
          local dx, dy = x2 - x1, (y2 - y1) / SS
          local l = math.sqrt(dx * dx + dy * dy)
          if l > 0.01 then
            local nx, ny = -dy / l * hw, dx / l * hw * SS
            local ext = lines == pts and 0.5 or 0 -- joins the corners; the dash has a straight end
            local tx, ty = dx / l * hw * ext, dy / l * hw * ext * SS
            x1, y1, x2, y2 = x1 - tx, y1 - ty, x2 + tx, y2 + ty
            side(x1 + nx, y1 + ny, x2 + nx, y2 + ny) side(x2 + nx, y2 + ny, x2 - nx, y2 - ny)
            side(x2 - nx, y2 - ny, x1 - nx, y1 - ny) side(x1 - nx, y1 - ny, x1 + nx, y1 + ny)
          end
        end
      end
      fill(e, sc, so, false, st.cut)
    end
  end
  local masking -- building a clip: paints it right away, in the draft
  local function add(polys, st, round)
    local m, pts = st.m, {}
    for i, p in ipairs(polys) do
      local t = {closed = p.closed}
      for k = 1, #p - 1, 2 do t[k], t[k + 1] = m[1] * p[k] + m[3] * p[k + 1] + m[5], m[2] * p[k] + m[4] * p[k + 1] + m[6] end
      pts[i] = t
    end
    local one = small and not round and paintOf(st.stroke, 1) and st.sw * math.sqrt(abs(m[1] * m[4] / SS - m[2] * m[3] / SS)) < 1.5
    local sh = {pts = pts, st = st, one = one}
    if (small or low) and not masking then list[#list + 1] = sh else shape(sh) end -- big: paints right away (between one tick and the next)
  end
  -- each straight segment: fn(polygon, start index, end index)
  local function segments(sh, fn)
    for _, p in ipairs(sh.pts) do
      local n = #p
      for q = 3, n - 1, 2 do fn(p, q - 2, q) end
      if p.closed and n > 4 then fn(p, n - 1, 1) end
    end
  end
  -- thin stroke on a small drawing: one point wide, with the lines in the middle of the points (mirrored around the centre)
  local function snap()
    local any
    for _, sh in ipairs(list) do
      if sh.one then
        any = true
        segments(sh, function(p, a, b)
          local x, y, u, v = p[a], p[a + 1] / SS, p[b], p[b + 1] / SS
          if abs(y - v) < 0.05 and abs(u - x) > 1 and th % 2 == 0 and abs(y - th / 2) < 0.3 then cy = th / 2 - 0.5 end
          if abs(x - u) < 0.05 and abs(v - y) > 1 and tw % 2 == 0 and abs(x - tw / 2) < 0.3 then cx = tw / 2 - 0.5 end
        end)
      end
    end
    if not any then return end
    for _, sh in ipairs(list) do
      for _, p in ipairs(sh.pts) do
        for k = 1, #p - 1, 2 do
          if cx then p[k] = cx + (p[k] - tw / 2) * (tw - 1) / tw end
          if cy then p[k + 1] = (cy + (p[k + 1] / SS - th / 2) * (th - 1) / th) * SS end
        end
      end
    end
    local function fit(v, c)
      local off = c % 1 == 0 and 0.5 or 0
      local d = v - c
      return c + (d < 0 and -1 or 1) * (floor(abs(d) - off + 0.5 + 1e-6) + off)
    end
    for _, sh in ipairs(list) do
      if sh.one then
        local sx, sy = {}, {}
        segments(sh, function(p, a, b)
          local x, y, u, v = p[a], p[a + 1] / SS, p[b], p[b + 1] / SS
          if abs(y - v) < 0.05 and abs(u - x) > 1 then local n = fit(y, cy or th / 2) * SS sy[#sy + 1] = {p, a + 1, n} sy[#sy + 1] = {p, b + 1, n} end
          if abs(x - u) < 0.05 and abs(v - y) > 1 then local n = fit(x, cx or tw / 2) sx[#sx + 1] = {p, a, n} sx[#sx + 1] = {p, b, n} end
        end)
        for _, t in ipairs{sx, sy} do for _, e in ipairs(t) do e[1][e[2]] = e[3] end end
      end
    end
  end
  -- the whole drawing is a known icon of one colour only: returns the ready image
  local function icon()
    if tw > 10 or th > 10 or tw < 3 or th < 3 or #list == 0 or #list > 8 then return nil end
    local segs, c, a = {}, nil, nil
    for _, sh in ipairs(list) do
      local st = sh.st
      local fc, fo = paintOf(st.fill, st.op * st.fo)
      local sc, so = paintOf(st.stroke, st.op * st.so)
      local col = sc or fc
      if st.cut then return nil end
      if col then
        if c and abs(c[1] - col[1]) + abs(c[2] - col[2]) + abs(c[3] - col[3]) > 0.1 then return nil end
        c, a = col, so or fo
        segments(sh, function(p, i, j)
          local n = #segs
          segs[n + 1], segs[n + 2], segs[n + 3], segs[n + 4] = p[i], p[i + 1] / SS, p[j], p[j + 1] / SS
        end)
        if not sc then -- an open fill closes itself
          for _, p in ipairs(sh.pts) do
            local n, k = #p, #segs
            if not p.closed and n > 4 then segs[k + 1], segs[k + 2], segs[k + 3], segs[k + 4] = p[n - 1], p[n] / SS, p[1], p[2] / SS end
          end
        end
      end
    end
    if not c or #segs == 0 or #segs > 800 then return nil end
    local bits, gw, gh, mx, my = known(segs, tw, th)
    if not bits then return nil end
    local x0, y0 = max(0, min(tw - gw, floor(mx - gw / 2 + 0.5))), max(0, min(th - gh, floor(my - gh / 2 + 0.5)))
    local rgb = floor(c[1] * 255 + 0.5) * 65536 + floor(c[2] * 255 + 0.5) * 256 + floor(c[3] * 255 + 0.5)
    local px, al, rows = {}, {}, max(th, gh)
    for i = 1, tw * rows do px[i], al[i] = 0, 0 end
    local y = y0
    for row in bits:gmatch("[^/]+") do
      for x = 1, #row do if row:sub(x, x) == "#" then px[y * tw + x0 + x], al[y * tw + x0 + x] = rgb, a end end
      y = y + 1
    end
    return {w = tw, h = rows, px = px, a = al, exact = true, words = false}
  end
  local top = {m = base, fill = "#000", stroke = "none", sw = 1, op = 1, fo = 1, so = 1}
  local count = 0
  local walk
  local regions = {} -- the same clip in the same place is painted once
  -- clipPath and mask: the content is painted in a draft and becomes how much each point shows
  local function region(ref, st, light)
    local id = ref:match("url%(['\"]?#([^)'\"]+)")
    if not id or masking then return st.cut end -- a clip inside a clip does not count
    local key = id .. table.concat(st.m, " ") .. tostring(st.cut) .. tostring(light)
    if regions[key] ~= nil then return regions[key] or st.cut end
    regions[key] = false
    local tag, attrs, body = find(s, id)
    if not tag or attrs:find("objectBoundingBox", 1, true) and not attrs:find('[Uu]nits=.userSpaceOnUse') then return st.cut end
    local keep = {R, G, B, A, masking}
    R, G, B, A, masking = {}, {}, {}, {}, true
    for i = 1, tw * th do R[i], G[i], B[i], A[i] = 0, 0, 0, 0 end
    walk(body, {{m = st.m, fill = light and "#fff" or "#000", stroke = "none", sw = 1, op = 1, fo = 1, so = 1}})
    local out, whole, none = {}, true, true
    for i = 1, tw * th do
      local v = A[i]
      if light and v > 0 then v = min(1, (0.21 * R[i] + 0.72 * G[i] + 0.07 * B[i])) end -- already multiplied by the coverage
      out[i] = v * (st.cut and st.cut[i] or 1)
      whole, none = whole and out[i] > 0.99, none and out[i] < 0.01
    end
    R, G, B, A, masking = keep[1], keep[2], keep[3], keep[4], keep[5]
    -- a clip that changes nothing (the frame Figma adds) or that would hide everything: ignored
    if whole or none then return st.cut end
    regions[key] = out
    return out
  end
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
        if n == "fill" or n == "stroke" or n:find("dash") then st[n] = v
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
    local clip, mask = prop("clip-path"), prop("mask")
    if clip then st.cut = region(clip, st) end
    if mask then st.cut = region(mask, st, true) end
    return st
  end
  local step = max(vb[3] / tw, vb[4] / th) * 1.5
  function walk(text, stack)
  local skip = 0
  for close, name, raw in text:gmatch("<(/?)([%a][%w:]*)([^>]*)>") do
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
            local dx, dy = rx * m[1], ry * m[4] / SS -- radii in points
            if (st.fill == "none" or st.fill == "transparent") and m[2] == 0 and m[3] == 0 and dx > 1 and dy > 1 and max(dx, dy) < 12 then
              -- small ring: fits the grid of points, otherwise one side comes out thin and the other blurred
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
          if p and #p > 0 then add(p, st, name == "circle" or name == "ellipse") end
        end
      end
    end
  end
  end
  walk(s, {top})
  if not s:find("<text[ >]") then
    local im = icon()
    if im then return im end
  end
  -- only fills of one colour: the edges can be moved onto the points
  local function wordmark()
    local polys, c = {}, nil
    for _, sh in ipairs(list) do
      local st = sh.st
      local fc, fo = paintOf(st.fill, st.op * st.fo)
      if paintOf(st.stroke, st.op * st.so) or st.cut or fc and (fo < 0.99 or c and (fc[1] ~= c[1] or fc[2] ~= c[2] or fc[3] ~= c[3])) then return false end
      if fc then
        c = fc
        for _, p in ipairs(sh.pts) do if #p > 4 then polys[#polys + 1] = p end end
      end
    end
    if #polys == 0 or #polys > 64 then return false end
    hint(polys, SS, tw)
    return true
  end
  local hinted = low and not small and wordmark()
  if small then snap() end
  for _, sh in ipairs(list) do shape(sh) end
  if hinted then for i = 1, tw * th do A[i], R[i], G[i], B[i] = A[i] >= 0.45 and 1 or 0, A[i] > 0 and R[i] / A[i] or 0, A[i] > 0 and G[i] / A[i] or 0, A[i] > 0 and B[i] / A[i] or 0 end end
  local px, any = {}, false
  for i = 1, tw * th do
    local a = A[i]
    if a > 0.01 then
      any = true
      px[i] = floor(min(1, R[i] / a) * 255 + 0.5) * 65536 + floor(min(1, G[i] / a) * 255 + 0.5) * 256 + floor(min(1, B[i] / a) * 255 + 0.5)
    else px[i] = 0 end
  end
  if not any then return nil, "SVG without drawing" end
  return {w = tw, h = th, px = px, a = A, exact = true, words = s:find("<text[ >]") ~= nil}
end
M.flatten = flatten
return M
