-- value: comprimentos, calc() e cores
local M = {vw = 288, vh = 288, root = 16}
local floor, max, min = math.floor, math.max, math.min

-- separa no nivel de cima (fora de parenteses e aspas)
function M.split(s, sep)
  local out, i, st, n = {}, 1, 1, #s
  local pat = sep == " " and "[%s%(\"']" or "[" .. sep .. "%(\"']"
  while true do
    local a = s:find(pat, i)
    if not a then break end
    local c = s:sub(a, a)
    if c == "(" then
      local _, b = s:find("^%b()", a)
      i = (b or n) + 1
    elseif c == '"' or c == "'" then
      i = (s:find(c, a + 1, true) or n) + 1
    else
      if sep ~= " " or a > st then out[#out + 1] = s:sub(st, a - 1) end
      i, st = a + 1, a + 1
    end
  end
  if st <= n then out[#out + 1] = s:sub(st) end
  return out
end
local split = M.split
local function trim(s) return (s:match("^%s*(.-)%s*$")) end
M.trim = trim

-- comprimento -> numero | funcao(base) | "auto" | nil
local UNIT = {px = 1, pt = 4 / 3, pc = 16, ["in"] = 96, cm = 37.8, mm = 3.78, ch = 8, ex = 8, q = 0.945, deg = 1, s = 1, ms = 0.001, turn = 360, rad = 57.2958}
local parseExpr
local function atom(s, i, fs)
  i = s:find("%S", i)
  if not i then return nil end
  local c = s:sub(i, i)
  if c == "(" then
    local b = s:match("^%b()", i)
    if not b then return nil end
    return parseExpr(b:sub(2, -2), fs), i + #b
  end
  local num, u, e = s:match("^([%+%-]?[%d%.]+[eE]?[%+%-]?%d*)([%a%%]*)()", i)
  if num and not tonumber(num) then num, u, e = s:match("^([%+%-]?[%d%.]+)([%a%%]*)()", i) end
  if num and tonumber(num) then
    local n = tonumber(num)
    u = u:lower()
    if u == "" then return n, e
    elseif u == "%" then return function(b) return n * (b or 0) / 100 end, e
    elseif u == "rem" then return n * M.root, e
    elseif u == "em" then return n * (fs or 16), e
    elseif u == "vw" or u == "svw" or u == "dvw" or u == "lvw" or u == "vi" or u == "cqw" or u == "cqi" then return n * M.vw / 100, e
    elseif u == "vh" or u == "svh" or u == "dvh" or u == "lvh" or u == "vb" then return n * M.vh / 100, e
    elseif u == "vmin" then return n * min(M.vw, M.vh) / 100, e
    elseif u == "vmax" then return n * max(M.vw, M.vh) / 100, e
    elseif u == "lh" or u == "rlh" then return n * 12, e
    elseif UNIT[u] then return n * UNIT[u], e end
    return nil
  end
  local fn, p = s:match("^([%a%-]+)()%(", i)
  if fn then
    local b = s:match("^%b()", p)
    if not b then return nil end
    local e2 = p + #b
    fn = fn:lower()
    if fn == "env" then return 0, e2 end
    local a = split(b:sub(2, -2), ",")
    local v = {}
    for k = 1, #a do v[k] = parseExpr(a[k], fs) if v[k] == nil then return nil end end
    if fn == "calc" or fn == "-webkit-calc" then return v[1], e2 end
    local f
    if fn == "min" then f = min elseif fn == "max" then f = max
    elseif fn == "clamp" then f = function(x, y, z) return max(x, min(y, z)) end
    elseif fn == "abs" then f = math.abs elseif fn == "round" then f = function(x) return x end
    else return nil end
    local dyn = false
    for k = 1, #v do if type(v[k]) == "function" then dyn = true end end
    if not dyn then return f((table.unpack or unpack)(v)), e2 end
    return function(base)
      local r = {}
      for k = 1, #v do r[k] = type(v[k]) == "function" and v[k](base) or v[k] end
      return f((table.unpack or unpack)(r))
    end, e2
  end
  local w, e3 = s:match("^([%-]?%a+)()", i)
  if w == "infinity" then return 1e6, e3 elseif w == "-infinity" then return -1e6, e3 elseif w == "pi" then return math.pi, e3 end
  return nil
end
local function op(o, a, b)
  local function ap(x, y)
    if o == "+" then return x + y elseif o == "-" then return x - y elseif o == "*" then return x * y
    else return y ~= 0 and x / y or 0 end
  end
  if type(a) == "number" and type(b) == "number" then return ap(a, b) end
  return function(base)
    return ap(type(a) == "function" and a(base) or a, type(b) == "function" and b(base) or b)
  end
end
function parseExpr(s, fs)
  local a, i = atom(s, 1, fs)
  if a == nil then return nil end
  local terms, ops = {a}, {}
  while true do
    local o, j = s:match("^%s*([%+%-%*/])()", i)
    if not o then break end
    local b
    b, i = atom(s, j, fs)
    if b == nil then return nil end
    if o == "*" or o == "/" then terms[#terms] = op(o, terms[#terms], b)
    else ops[#ops + 1] = o terms[#terms + 1] = b end
  end
  local r = terms[1]
  for k = 1, #ops do r = op(ops[k], r, terms[k + 1]) end
  return r
end
local lenCache = {}
function M.len(s, fs)
  if s == "auto" then return "auto" end
  if s == "0" then return 0 end
  local n = s:match("^(%-?[%d%.]+)px$")
  if n then return tonumber(n) end
  local em = s:find("em", 1, true) or s:find("(", 1, true)
  local key = em and (s .. "|" .. (fs or 16)) or s
  local c = lenCache[key]
  if c ~= nil then return c or nil end
  if s:find("^[%d%.%+%-]") or s:find("(", 1, true) then c = parseExpr(s, fs) end
  lenCache[key] = c or false
  return c
end
function M.reset() lenCache = {} end

-- ===== cores: {r,g,b,a} de 0 a 1 =====
local NAMED = {}
for n, h in ([[black000000 white ffffff red ff0000 green 008000 blue 0000ff yellow ffff00 orange ffa500 gray 808080 grey 808080
silver c0c0c0 maroon 800000 purple 800080 fuchsia ff00ff magenta ff00ff lime 00ff00 olive 808000 navy 000080 teal 008080 aqua 00ffff
cyan 00ffff pink ffc0cb brown a52a2a gold ffd700 indigo 4b0082 violet ee82ee tomato ff6347 salmon fa8072 coral ff7f50 crimson dc143c
darkred 8b0000 darkgreen 006400 darkblue 00008b darkgray a9a9a9 darkgrey a9a9a9 lightgray d3d3d3 lightgrey d3d3d3 dimgray 696969
dimgrey 696969 whitesmoke f5f5f5 gainsboro dcdcdc ivory fffff0 beige f5f5dc linen faf0e6 snow fffafa ghostwhite f8f8ff
aliceblue f0f8ff lavender e6e6fa steelblue 4682b4 skyblue 87ceeb lightblue add8e6 royalblue 4169e1 dodgerblue 1e90ff
deepskyblue 00bfff cornflowerblue 6495ed slategray 708090 slategrey 708090 darkslategray 2f4f4f forestgreen 228b22
seagreen 2e8b57 limegreen 32cd32 lightgreen 90ee90 darkorange ff8c00 orangered ff4500 firebrick b22222 chocolate d2691e
tan d2b48c khaki f0e68c wheat f5deb3 turquoise 40e0d0 orchid da70d6 plum dda0dd rebeccapurple 663399 hotpink ff69b4
deeppink ff1493 midnightblue 191970 slateblue 6a5acd]]):gsub("black000000", "black 000000"):gmatch("(%a+) (%x%x%x%x%x%x)") do NAMED[n] = h end
local function clamp(x) return x < 0 and 0 or x > 1 and 1 or x end
local function gamma(x) x = clamp(x) return x <= 0.0031308 and 12.92 * x or 1.055 * x ^ (1 / 2.4) - 0.055 end
local function linear(x) return x <= 0.04045 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4 end
local function oklab(L, a, b, al)
  local l, m, s = (L + 0.3963377774 * a + 0.2158037573 * b) ^ 3, (L - 0.1055613458 * a - 0.0638541728 * b) ^ 3, (L - 0.0894841775 * a - 1.291485548 * b) ^ 3
  return {gamma(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), gamma(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    gamma(-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s), al}
end
local function toOklab(c)
  local r, g, b = linear(c[1]), linear(c[2]), linear(c[3])
  local l, m, s = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ^ (1 / 3), (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ^ (1 / 3),
    (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ^ (1 / 3)
  return 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
end
local function lab(L, a, b, al)
  local fy = (L + 16) / 116
  local fx, fz = fy + a / 500, fy - b / 200
  local function f(t) return t ^ 3 > 0.008856 and t ^ 3 or (116 * t - 16) / 903.3 end
  local X, Y, Z = f(fx) * 0.9643, L > 8 and fy ^ 3 or L / 903.3, f(fz) * 0.8251
  -- D50 -> sRGB
  return {gamma(3.1341359 * X - 1.6173863 * Y - 0.4906619 * Z), gamma(-0.9787955 * X + 1.9162543 * Y + 0.0334427 * Z),
    gamma(0.0719554 * X - 0.2289768 * Y + 1.4053860 * Z), al}
end
local function hsl(h, s, l, al)
  h = (h % 360) / 360
  local q = l < 0.5 and l * (1 + s) or l + s - l * s
  local p = 2 * l - q
  local function f(t)
    t = t % 1
    if t < 1 / 6 then return p + (q - p) * 6 * t elseif t < 1 / 2 then return q
    elseif t < 2 / 3 then return p + (q - p) * (2 / 3 - t) * 6 end
    return p
  end
  return {f(h + 1 / 3), f(h), f(h - 1 / 3), al}
end
local function num(s, scale)
  if s == nil or s == "none" then return 0 end
  local p = s:match("^([%+%-]?[%d%.]+[eE]?%-?%d*)%%$")
  if p then return tonumber(p) / 100 * scale, true end
  local n = tonumber(s) or tonumber((s:match("^[%+%-]?[%d%.]+")))
  if n then return n end
  local v = M.len(s)
  return type(v) == "number" and v or 0
end
local colorCache = {}
local parseColor
local function mix(body)
  local a = split(body, ",")
  if #a < 3 then return nil end
  local function part(s)
    s = trim(s)
    local c, p = s:match("^(.-)%s+([%d%.]+)%%$")
    if not c then p, c = s:match("^([%d%.]+)%%%s+(.+)$") end
    return parseColor(c or s), p and tonumber(p) / 100
  end
  local c1, p1 = part(a[2])
  local c2, p2 = part(a[3])
  if not c1 or not c2 or c1 == "current" or c2 == "current" then return c1 end
  if not p1 then p1 = p2 and 1 - p2 or 0.5 end
  if not p2 then p2 = 1 - p1 end
  local sum = p1 + p2
  if sum == 0 then return nil end
  local k = p1 / sum
  local al = c1[4] * k + c2[4] * (1 - k)
  if al == 0 then return {0, 0, 0, 0} end
  local w1, w2 = c1[4] * k / al, c2[4] * (1 - k) / al
  local r
  if a[1]:find("srgb") then
    r = {c1[1] * w1 + c2[1] * w2, c1[2] * w1 + c2[2] * w2, c1[3] * w1 + c2[3] * w2, al}
  else
    local L1, a1, b1 = toOklab(c1)
    local L2, a2, b2 = toOklab(c2)
    r = oklab(L1 * w1 + L2 * w2, a1 * w1 + a2 * w2, b1 * w1 + b2 * w2, al)
  end
  r[4] = al * min(1, sum)
  return r
end
local function parseRaw(s)
  if s == "transparent" then return {0, 0, 0, 0} end
  if s == "currentcolor" then return "current" end
  local h = NAMED[s]
  if h then s = "#" .. h end
  h = s:match("^#(%x+)$")
  if h then
    if #h == 3 or #h == 4 then h = h:gsub("%x", "%0%0") end
    if #h ~= 6 and #h ~= 8 then return nil end
    local v = tonumber(h:sub(1, 6), 16)
    return {floor(v / 65536) / 255, floor(v / 256) % 256 / 255, v % 256 / 255, #h == 8 and tonumber(h:sub(7, 8), 16) / 255 or 1}
  end
  local fn, body = s:match("^([%a%-]+)(%b())$")
  if not fn then return nil end
  body = trim(body:sub(2, -2))
  if fn == "color-mix" then return mix(body) end
  if fn == "light-dark" then return parseColor(trim(split(body, ",")[1])) end
  if body:find("^from ") then return nil end
  local t = {}
  for _, w in ipairs(split((body:gsub("[,/]", " ")), " ")) do t[#t + 1] = w end
  if fn == "color" then table.remove(t, 1) end
  local al = t[4] and num(t[4], 1) or 1
  if fn == "rgb" or fn == "rgba" then return {clamp(num(t[1], 255) / 255), clamp(num(t[2], 255) / 255), clamp(num(t[3], 255) / 255), al}
  elseif fn == "hsl" or fn == "hsla" then
    local function pc(x) local v, isp = num(x, 1) return clamp(isp and v or v / 100) end
    return hsl(num(t[1], 360), pc(t[2]), pc(t[3]), al)
  elseif fn == "oklab" then return oklab(num(t[1], 1), num(t[2], 0.4), num(t[3], 0.4), al)
  elseif fn == "oklch" then
    local C, H = num(t[2], 0.4), math.rad(num(t[3], 360))
    return oklab(num(t[1], 1), C * math.cos(H), C * math.sin(H), al)
  elseif fn == "lab" then return lab(num(t[1], 100), num(t[2], 125), num(t[3], 125), al)
  elseif fn == "lch" then
    local C, H = num(t[2], 150), math.rad(num(t[3], 360))
    return lab(num(t[1], 100), C * math.cos(H), C * math.sin(H), al)
  elseif fn == "color" then return {clamp(num(t[1], 1)), clamp(num(t[2], 1)), clamp(num(t[3], 1)), al} end
  return nil
end
function parseColor(s)
  s = s:lower()
  local c = colorCache[s]
  if c == nil then
    c = parseRaw(s) or false
    colorCache[s] = c
  end
  return c or nil
end
M.color = parseColor

-- gradiente linear -> {ang=, stops={{cor,pos}..}} ; demais imagens -> nil
function M.gradient(s)
  local fn, body = s:match("^%-?[%a%-]-(l?i?n?e?a?r?%-gradient)(%b())")
  if not s:find("linear-gradient", 1, true) then return nil end
  body = s:match("linear%-gradient(%b())")
  if not body then return nil end
  local a = split(body:sub(2, -2), ",")
  local ang, first = 180, 1
  local d = trim(a[1] or "")
  if d:find("^to ") then
    first = 2
    local x = d:find("right") and 1 or d:find("left") and -1 or 0
    local y = d:find("bottom") and 1 or d:find("top") and -1 or 0
    ang = x == 0 and (y < 0 and 0 or 180) or y == 0 and (x > 0 and 90 or 270) or (x > 0 and (y > 0 and 135 or 45) or (y > 0 and 225 or 315))
  elseif d:find("^[%-%d%.]+%a+") and not parseColor(d) then
    first = 2
    ang = tonumber(d:match("^[%-%d%.]+")) or 180
    if d:find("turn") then ang = ang * 360 end
  elseif d:find("^in ") then first = 2 end
  local stops = {}
  for k = first, #a do
    local p = split(trim(a[k]), " ")
    local c = p[1] and parseColor(p[1])
    if c and c ~= "current" then
      local pos = p[2] and p[2]:match("^([%-%d%.]+)%%$")
      stops[#stops + 1] = {c, pos and tonumber(pos) / 100}
    end
  end
  if #stops == 0 then return nil end
  stops[1][2] = stops[1][2] or 0
  stops[#stops][2] = stops[#stops][2] or 1
  for k = 2, #stops - 1 do if not stops[k][2] then stops[k][2] = (k - 1) / (#stops - 1) end end
  return {ang = ang, stops = stops}
end
-- ===== fonte dos titulos grandes (propria): 5 linhas por letra, 1 digito base 32 por linha =====
local GLYPH = {A = "25755", B = "65656", C = "34443", D = "65556", E = "74647", F = "74644", G = "34553", H = "55755",
  I = "72227", J = "11152", K = "55655", L = "44447", M = "hrlhh", N = "hpljh", O = "25552", P = "65644", Q = "25563",
  R = "65655", S = "34216", T = "72222", U = "55557", V = "55552", W = "hhlla", X = "55255", Y = "55222", Z = "71247",
  ["0"] = "75557", ["1"] = "26227", ["2"] = "71747", ["3"] = "71717", ["4"] = "55711", ["5"] = "74717", ["6"] = "74757",
  ["7"] = "71122", ["8"] = "75757", ["9"] = "75717", ["."] = "00001", [","] = "00011", ["!"] = "11101", [":"] = "01010",
  [";"] = "01011", ["'"] = "11000", ["\""] = "55000", ["-"] = "00700", ["_"] = "00007", ["+"] = "02720", ["="] = "07070",
  ["?"] = "61202", ["("] = "24442", [")"] = "21112", ["/"] = "11244", ["$"] = "36236", ["%"] = "51245", ["&"] = "25256",
  ["#"] = "57575", ["\199"] = "34432"}
local NARROW = {["."] = true, [","] = true, ["!"] = true, [":"] = true, [";"] = true, ["'"] = true}
-- acentos (latin1 maiusculo -> letra e linha de cima)
local ACC = {}
for base, list in pairs({A = "\192\4\193\1\194\2\195\7", E = "\201\1\202\2", I = "\205\1", O = "\211\1\212\2\213\7", U = "\218\1\220\5"}) do
  for c, top in list:gmatch("(.)(.)") do ACC[c] = {base, top:byte()} end
end
-- devolve linhas, linha do acento e largura em letras da tela
function M.glyph(c)
  local b = c:byte()
  if b >= 97 and b <= 122 or b >= 224 and b <= 254 then c = string.char(b - 32) end
  local a, top = ACC[c], 0
  if a then c, top = a[1], a[2] end
  local g = GLYPH[c]
  if not g then return nil end
  return g, top, NARROW[c] and 1 or (c == "M" or c == "W" or c == "N") and 3 or 2
end
function M.bigWidth(s)
  local n = 0
  for i = 1, #s do
    local g, _, w = M.glyph(s:sub(i, i))
    if not g then return nil end
    n = n + w
  end
  return n
end
return M
