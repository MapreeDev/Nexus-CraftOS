-- Intl for pt and en, loaded on first use (init.lua). Strings in Latin-1
return function(R)
local floor, format, abs, byte, char, sub = math.floor, string.format, math.abs, string.byte, string.char, string.sub
local G, TOS, TN, NULL, fn, hidden, unpack = R.G, R.TOS, R.TN, R.NULL, R.FN, R.hidden, table.unpack or unpack
local function words(s) local r = {} for w in s:gmatch("[^|]+") do r[#r + 1] = w end return r end
local function obj(...)
  local o = R.OBJ()
  for i = 1, select("#", ...), 2 do local k, v = select(i, ...) R.S(o, k, v) end
  return o
end
local function list(t) return R.newarr(t, #t) end
local function opt(o, k) if o == nil then return nil end return G(o, k) end
local function str(o, k, d) local v = opt(o, k) if v == nil then return d end return TOS(v) end
local function num(o, k, d) local v = opt(o, k) if v == nil then return d end return TN(v) end

local function tags(l)
  if l == nil or l == NULL then return {} end
  if type(l) ~= "table" then return {TOS(l)} end
  local t = {}
  if rawget(l, "length") then for i = 0, l.length - 1 do t[#t + 1] = TOS(l[i]) end else t[1] = TOS(l) end
  return t
end
local function canon(tag)
  local lang, rest = tag:match("^(%a%a%a?)(.*)$")
  if not lang or rest ~= "" and not rest:find("^[-_][%w_-]+$") then R.throw("RangeError", "Invalid language tag: " .. tag) end
  return lang:lower() .. rest:gsub("_", "-"):gsub("%-(%a%a)%f[^%a]", function(r) return "-" .. r:upper() end)
end
local function supports(tag) return tag:find("^[pe][tn]%f[^%a]") ~= nil end
-- "en-US" or "pt-BR", and whether it is English
local function resolve(l)
  local t = tags(l)
  local nav = rawget(R.global, "navigator")
  t[#t + 1] = nav and TOS(nav.language) or "en-US"
  for _, tag in ipairs(t) do
    tag = canon(tag)
    if supports(tag) then local en = tag:sub(1, 2) == "en" return en and "en-US" or "pt-BR", en end
  end
  return "en-US", true
end

local Intl = R.OBJ()
hidden(Intl, R.symToStringTag, "Intl")
hidden(Intl, "getCanonicalLocales", fn(function(_, l) local t = tags(l) for i = 1, #t do t[i] = canon(t[i]) end return list(t) end, "getCanonicalLocales", 1))
-- constructor with or without new; make(o, locale, en, opcoes) attaches the methods to the object
local function service(name, make)
  local proto = R.OBJ()
  local ctor
  ctor = fn(function(this, l, o)
    if type(this) ~= "table" or this == R.global or this == Intl then this = R.newobj(proto) end
    local locale, en = resolve(l)
    if o == NULL then R.typeError("Cannot convert null to object") end
    make(this, locale, en, o)
    return this
  end, name, 0)
  hidden(ctor, "prototype", proto)
  hidden(proto, "constructor", ctor)
  hidden(ctor, "supportedLocalesOf", fn(function(_, l)
    local r = {}
    for _, t in ipairs(tags(l)) do if supports(canon(t)) then r[#r + 1] = canon(t) end end
    return list(r)
  end, "supportedLocalesOf", 1))
  hidden(Intl, name, ctor)
end
local function methods(o, t) for k, f in pairs(t) do hidden(o, k, fn(f, k, 1)) end end
local function join(parts) local t = {} for i = 1, #parts do t[i] = parts[i][2] end return table.concat(t) end
local function toParts(parts) local t = {} for i = 1, #parts do t[i] = obj("type", parts[i][1], "value", parts[i][2]) end return list(t) end
local function formatter(o, parts, resolved, extra)
  local t = {format = function(_, v) return join(parts(v)) end, formatToParts = function(_, v) return toParts(parts(v)) end, resolvedOptions = function() return obj(unpack(resolved)) end}
  for k, f in pairs(extra or {}) do t[k] = f end
  methods(o, t)
end

---------------------------------------------------------------- numbers
-- shortest decimal digits that read back as the same number, and the position of the point
local function digits(v)
  if v == 0 then return "0", 1 end
  local s
  for p = 14, 16 do s = format("%." .. p .. "e", v) if tonumber(s) == v then break end end
  local a, b, e = s:match("^(%d)%.(%d+)e([-+]%d+)$")
  return (a .. b):gsub("0+$", ""), tonumber(e) + 1
end
-- rounds (half up, as ICU does) to n significant digits
local function round(d, point, n)
  if n >= #d then return d, point end
  if n < 0 then return "0", 1 end
  local up, t = byte(d, n + 1) >= 53, {byte(d, 1, n)}
  local i = n
  while up and i > 0 do
    if t[i] == 57 then t[i] = 48 i = i - 1 else t[i] = t[i] + 1 up = false end
  end
  d = n > 0 and char(unpack(t)) or ""
  if up then d, point = "1" .. d, point + 1 end
  if d == "" then return "0", 1 end
  return (d:gsub("0+$", "")), point
end
local SYMBOL = {en = {USD = "$", BRL = "R$", EUR = "\128", GBP = "\163", JPY = "\165", CNY = "CN\165"}, pt = {USD = "US$", BRL = "R$", EUR = "\128", GBP = "\163", JPY = "JP\165", CNY = "CN\165"}}
local COMPACT = {en = {short = words("K|M|B|T"), long = words(" thousand| million| billion| trillion")},
  pt = {short = words("\160mil|\160mi|\160bi|\160tri"), long = words(" mil| milh\227o| bilh\227o| trilh\227o"), many = words(" mil| milh\245es| bilh\245es| trilh\245es")}}
local function numberParts(en, o)
  local style, currency = str(o, "style", "decimal"), str(o, "currency")
  if style == "currency" then
    if not currency then R.typeError("Currency code is required with currency style.") end
    currency = currency:upper()
  end
  local compact = str(o, "notation") == "compact" and str(o, "compactDisplay", "short")
  local digit = style == "currency" and (currency == "JPY" and 0 or 2)
  local minf = num(o, "minimumFractionDigits", digit or 0)
  local maxf = num(o, "maximumFractionDigits", digit or (style == "percent" and 0 or 3))
  if maxf < minf then
    if opt(o, "maximumFractionDigits") ~= nil and opt(o, "minimumFractionDigits") ~= nil then R.throw("RangeError", "maximumFractionDigits value is out of range.") end
    if opt(o, "maximumFractionDigits") ~= nil then minf = maxf else maxf = minf end
  end
  local mins, maxs = num(o, "minimumSignificantDigits"), num(o, "maximumSignificantDigits")
  if mins or maxs then mins, maxs = mins or 1, maxs or 21 end
  local mini, sign, group = num(o, "minimumIntegerDigits", 1), str(o, "signDisplay", "auto"), opt(o, "useGrouping")
  local lang = en and "en" or "pt"
  local resolved = {"locale", en and "en-US" or "pt-BR", "numberingSystem", "latn", "style", style, "currency", currency,
    "minimumIntegerDigits", mini, "minimumFractionDigits", minf, "maximumFractionDigits", maxf}
  return function(v)
    local big = R.isbig and R.isbig(v)
    local n = big and tonumber(big) or TN(v)
    local p = {}
    local function put(t, s) p[#p + 1] = {t, s} end
    local neg = n < 0 or (n == 0 and 1 / n < 0)
    local x = abs(n)
    if style == "percent" then x = x * 100 end
    local d, point, scale, level = nil, nil, 1, 0
    if x == x and x ~= math.huge then
      if big then local s = big:gsub("%-", "") d, point = s, #s else d, point = digits(x) end
      if compact then
        -- two significant digits below 100 on the scale; rounding can move the scale up
        while point - 3 * level > 3 and level < 4 do level = level + 1 end
        d, point = round(d, point, math.max(point - 3 * level, 2))
        if point - 3 * level > 3 and level < 4 then level = level + 1 end
        point = point - 3 * level
      elseif maxs then d, point = round(d, point, maxs)
      else d, point = round(d, point, point + maxf) end
    end
    local minus = neg and (not d or d ~= "0" or sign == "always" or sign == "auto")
    if sign == "never" then minus = false end
    if minus then put("minusSign", "-")
    elseif sign == "always" or (sign == "exceptZero" and d and d ~= "0") then put("plusSign", "+") end
    local symbol = currency and (str(o, "currencyDisplay") == "code" and currency or SYMBOL[lang][currency] or currency)
    if symbol then
      put("currency", symbol)
      if not en or symbol == currency then put("literal", "\160") end
    end
    local whole, frac = 0, ""
    if n ~= n then put("nan", "NaN")
    elseif not d then put("infinity", "?")
    else
      local int = point > 0 and (sub(d, 1, point) .. ("0"):rep(point - #d)) or "0"
      frac = point > 0 and sub(d, point + 1) or ("0"):rep(-point) .. d
      if d == "0" then frac = "" end
      local lo = compact and 0 or mins and mins - (d == "0" and 1 or #int) or minf
      if #frac < lo then frac = frac .. ("0"):rep(lo - #frac) end
      int = ("0"):rep(mini - #int) .. int
      whole = tonumber(int)
      local sep = en and "," or "."
      if group == false or compact and #int < 5 then put("integer", int)
      else
        local head = (#int - 1) % 3 + 1
        put("integer", sub(int, 1, head))
        for i = head + 1, #int, 3 do put("group", sep) put("integer", sub(int, i, i + 2)) end
      end
      if frac ~= "" then put("decimal", en and "." or ",") put("fraction", frac) end
    end
    local one = whole == 1 and frac == "" or not en and whole == 0
    if level > 0 then
      local c = COMPACT[lang]
      local suffix = c[compact][level]
      if compact == "long" and not en and level > 1 and not one then suffix = c.many[level] end
      put("compact", suffix)
    end
    if style == "percent" then put("percentSign", "%") end
    return p
  end, resolved
end
service("NumberFormat", function(this, _, en, o)
  local parts, resolved = numberParts(en, o)
  formatter(this, parts, resolved)
end)

---------------------------------------------------------------- dates
local MONTHS = {en = words("January|February|March|April|May|June|July|August|September|October|November|December"),
  pt = words("janeiro|fevereiro|mar\231o|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro")}
local DAYS = {en = words("Sunday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday"),
  pt = words("domingo|segunda-feira|ter\231a-feira|quarta-feira|quinta-feira|sexta-feira|s\225bado")}
local STYLES = {full = {weekday = "long", year = "numeric", month = "long", day = "numeric"}, long = {year = "numeric", month = "long", day = "numeric"},
  medium = {year = "numeric", month = "short", day = "numeric"}}
local TSTYLES = {full = {timeZoneName = "long"}, long = {timeZoneName = "short"}, medium = {}, short = {}}
local DATE_KEYS, TIME_KEYS = {"weekday", "year", "month", "day"}, {"hour", "minute", "second"}
-- offset in minutes (no daylight saving: UTC, Brasilia, +hh:mm; the rest is local)
local function zone(name)
  if not name then
    local m = R.tz
    name = m == -180 and "America/Sao_Paulo" or m == 0 and "UTC" or format("Etc/GMT%+d", -m / 60)
    return m, name
  end
  if name:find("^[Uu][Tt][Cc]$") or name == "GMT" or name == "Etc/UTC" then return 0, "UTC" end
  if name == "America/Sao_Paulo" then return -180, name end
  local s, h, m = name:match("^([-+])(%d%d):?(%d%d)$")
  if s then return (s == "-" and -1 or 1) * (h * 60 + m), name end
  if not name:find("^%a+/[%w_+/-]+$") then R.throw("RangeError", "Invalid time zone specified: " .. name) end
  return R.tz, name
end
local function zoneName(en, off, long)
  if off == 0 then return long and (en and "Coordinated Universal Time" or "Tempo Universal Coordenado") or "UTC" end
  if off == -180 then
    if long then return en and "Brasilia Standard Time" or "Hor\225rio Padr\227o de Bras\237lia" end
    if not en then return "BRT" end
  end
  local m = abs(off) % 60
  return "GMT" .. (off < 0 and "-" or "+") .. floor(abs(off) / 60) .. (m > 0 and format(":%02d", m) or "")
end
local function dateParts(en, o, need)
  local f, lang = {}, en and "en" or "pt"
  local ds, ts = str(o, "dateStyle"), str(o, "timeStyle")
  local off, zname = zone(str(o, "timeZone"))
  local h12 = opt(o, "hour12")
  if h12 == nil then h12 = en else h12 = R.T(h12) end
  for _, k in ipairs{"weekday", "year", "month", "day", "hour", "minute", "second", "timeZoneName"} do f[k] = str(o, k) end
  if ds or ts then
    if ds == "short" then f = en and {year = "2-digit", month = "numeric", day = "numeric"} or {year = "numeric", month = "2-digit", day = "2-digit"}
    elseif ds then for k, v in pairs(STYLES[ds]) do f[k] = v end end
    if ts then
      f.hour, f.minute, f.second = "numeric", "2-digit", ts ~= "short" and "2-digit" or nil
      f.timeZoneName = TSTYLES[ts].timeZoneName
    end
  else
    -- need: what toLocaleDateString/TimeString fill in when the options say nothing
    local date = f.weekday or f.year or f.month or f.day
    local time = f.hour or f.minute or f.second
    if need == "date" and not date or need == "any" and not date and not time or need == "all" and not date and not time then f.year, f.month, f.day = "numeric", "numeric", "numeric" end
    if (need == "time" or need == "all" and not date) and not time then f.hour, f.minute, f.second = "numeric", "2-digit", "2-digit" end
  end
  local resolved = {"locale", en and "en-US" or "pt-BR", "calendar", "gregory", "numberingSystem", "latn", "timeZone", zname}
  for _, k in ipairs(DATE_KEYS) do if f[k] then resolved[#resolved + 1] = k resolved[#resolved + 1] = f[k] end end
  for _, k in ipairs(TIME_KEYS) do if f[k] then resolved[#resolved + 1] = k resolved[#resolved + 1] = f[k] end end
  local textual = f.month == "long" or f.month == "short" or f.month == "narrow"
  return function(v)
    local t
    if v == nil then t = R.now() else t = TN(v) end
    if t ~= t or abs(t) > 8.64e15 then R.throw("RangeError", "Invalid time value") end
    local c, wd = R.splitTime(floor(t) + off * 60000)
    local p = {}
    local function put(k, s) p[#p + 1] = {k, s} end
    local function lit(s) p[#p + 1] = {"literal", s} end
    local function two(n) return format("%02d", n) end
    local day = f.day and (f.day == "2-digit" and two(c[3]) or tostring(c[3]))
    local year = f.year and (f.year == "2-digit" and two(c[1] % 100) or tostring(c[1]))
    local month = f.month and (textual and MONTHS[lang][c[2] + 1] or f.month == "2-digit" and two(c[2] + 1) or tostring(c[2] + 1))
    if textual and f.month ~= "long" then month = sub(month, 1, f.month == "narrow" and 1 or 3) .. ((en or f.month == "narrow") and "" or ".") end
    if f.month == "narrow" then month = month:upper() end
    local weekday = f.weekday and DAYS[lang][wd + 1]
    if weekday and f.weekday ~= "long" then weekday = sub(weekday, 1, f.weekday == "narrow" and 1 or 3) .. ((en or f.weekday == "narrow") and "" or ".") end
    if weekday then
      put("weekday", weekday)
      if day or month or year then lit(", ") end
    end
    if textual then
      if en then
        put("month", month)
        if day then lit(" ") put("day", day) end
        if year then lit(day and ", " or " ") put("year", year) end
      else
        if day then put("day", day) lit(" de ") end
        put("month", month)
        if year then lit(" de ") put("year", year) end
      end
    else
      if not en and month and (day or year) then month = two(c[2] + 1) if day then day = two(c[3]) end end
      local seq = en and {{"month", month}, {"day", day}, {"year", year}} or {{"day", day}, {"month", month}, {"year", year}}
      local first = true
      for i = 1, 3 do
        if seq[i][2] then
          if not first then lit("/") end
          first = false
          put(seq[i][1], seq[i][2])
        end
      end
    end
    local hasDate = #p > 0
    if f.hour or f.minute or f.second then
      if hasDate then lit((ds == "full" or ds == "long" or f.month == "long") and (en and " at " or " \224s ") or ", ") end
      local h = c[4]
      if f.hour then
        if h12 then h = (h + 11) % 12 + 1 end
        put("hour", (f.hour == "2-digit" or not h12 and (not en or f.minute)) and two(h) or tostring(h))
      end
      if f.minute then if f.hour then lit(":") end put("minute", (f.hour or f.second) and two(c[5]) or tostring(c[5])) end
      if f.second then if f.hour or f.minute then lit(":") end put("second", (f.hour or f.minute) and two(c[6]) or tostring(c[6])) end
      if f.hour and h12 then lit(" ") put("dayPeriod", c[4] < 12 and "AM" or "PM") end
    end
    if f.timeZoneName then
      if #p > 0 then lit((f.hour or f.minute) and " " or ", ") end
      put("timeZoneName", zoneName(en, off, f.timeZoneName == "long"))
    end
    return p
  end, resolved
end
service("DateTimeFormat", function(this, _, en, o)
  local parts, resolved = dateParts(en, o, "any")
  formatter(this, parts, resolved, {
    formatRange = function(_, a, b) local x, y = join(parts(a)), join(parts(b)) return x == y and x or x .. " - " .. y end})
end)

---------------------------------------------------------------- plural, relative time, lists
local function plural(en, v, ordinal)
  local n = abs(v)
  if ordinal then
    if not en then return "other" end
    local a, b = n % 10, n % 100
    return a == 1 and b ~= 11 and "one" or a == 2 and b ~= 12 and "two" or a == 3 and b ~= 13 and "few" or "other"
  end
  if en then return n == 1 and "one" or "other" end
  if n < 2 then return "one" end
  return n % 1000000 == 0 and "many" or "other"
end
service("PluralRules", function(this, locale, en, o)
  local kind = str(o, "type", "cardinal")
  methods(this, {
    select = function(_, v) local n = TN(v) if n ~= n or abs(n) == math.huge then return "other" end return plural(en, n, kind == "ordinal") end,
    resolvedOptions = function() return obj("locale", locale, "type", kind, "pluralCategories", list(kind == "ordinal" and en and {"few", "one", "two", "other"} or en and {"one", "other"} or kind == "ordinal" and {"other"} or {"one", "many", "other"})) end})
end)

local REL = {}
for line in ([[second|seconds|sec.|sec.|segundo|segundos|seg.|seg.
minute|minutes|min.|min.|minuto|minutos|min.|min.
hour|hours|hr.|hr.|hora|horas|h|h
day|days|day|days|dia|dias|dia|dias
week|weeks|wk.|wk.|semana|semanas|sem.|sem.
month|months|mo.|mo.|m\234s|meses|m\234s|meses
quarter|quarters|qtr.|qtrs.|trimestre|trimestres|trim.|trim.
year|years|yr.|yr.|ano|anos|ano|anos]]):gsub("\\(%d%d%d)", function(c) return char(tonumber(c)) end):gmatch("[^\n]+") do
  local w = words(line) REL[w[1]] = w
end
-- numeric: "auto": the words for -1, 0 and 1 (and for -2/2 days in Portuguese)
local function auto(en, unit, n)
  if unit == "second" then return n == 0 and (en and "now" or "agora") or nil end
  if unit == "minute" or unit == "hour" then
    if n ~= 0 then return nil end
    if en then return "this " .. unit end
    return unit == "minute" and "este minuto" or "esta hora"
  end
  if unit == "day" then
    if en then return ({[-1] = "yesterday", [0] = "today", [1] = "tomorrow"})[n] end
    return ({[-2] = "anteontem", [-1] = "ontem", [0] = "hoje", [1] = "amanh\227", [2] = "depois de amanh\227"})[n]
  end
  if n ~= 0 and n ~= 1 and n ~= -1 then return nil end
  if en then return (n == 0 and "this " or n == 1 and "next " or "last ") .. unit end
  local fem, name = unit == "week", REL[unit][5]
  if n == 0 then return (fem and "esta " or "este ") .. name end
  if n == 1 then return (fem and "pr\243xima " or "pr\243ximo ") .. name end
  if fem then return "semana passada" end
  if unit == "quarter" then return "\250ltimo trimestre" end
  return name .. " passado"
end
service("RelativeTimeFormat", function(this, locale, en, o)
  local style, numeric = str(o, "style", "long"), str(o, "numeric", "always")
  local count = numberParts(en, nil)
  local function parts(v, unit)
    local n, u = TN(v), TOS(unit):gsub("s$", "")
    local w = REL[u]
    if not w then R.throw("RangeError", "Invalid unit argument for format() '" .. TOS(unit) .. "'") end
    if n ~= n or abs(n) == math.huge then R.throw("RangeError", "Invalid time value") end
    local word = numeric == "auto" and auto(en, u, n)
    if word then return {{"literal", word}} end
    local past = n < 0 or (n == 0 and 1 / n < 0)
    local i = (en and 0 or 4) + (style == "long" and 0 or 2) + (abs(n) == 1 and 1 or 2)
    if not en and abs(n) == 0 then i = i - 1 end
    local p = count(abs(n))
    local tail = " " .. w[i] .. (past and en and " ago" or "")
    if not past then table.insert(p, 1, {"literal", en and "in " or "em "}) elseif not en then table.insert(p, 1, {"literal", "h\225 "}) end
    p[#p + 1] = {"literal", tail}
    return p
  end
  methods(this, {
    format = function(_, v, u) return join(parts(v, u)) end,
    formatToParts = function(_, v, u) return toParts(parts(v, u)) end,
    resolvedOptions = function() return obj("locale", locale, "style", style, "numeric", numeric, "numberingSystem", "latn") end})
end)

service("ListFormat", function(this, locale, en, o)
  local kind, style = str(o, "type", "conjunction"), str(o, "style", "long")
  local mid, last = ", ", nil
  if kind == "disjunction" then last = en and " or " or " ou "
  elseif kind == "unit" then
    if style == "narrow" then mid, last = " ", " " elseif en then last = ", " else last = " e " end
  elseif style == "narrow" then last = ", "
  elseif en then last = style == "short" and " & " or " and "
  else last = " e " end
  local function parts(items)
    local t = {}
    if items ~= nil then for _, v in R.ITER(items) do
      if type(v) ~= "string" then R.typeError("Iterable yielded " .. TOS(v) .. " which is not a string") end
      t[#t + 1] = v
    end end
    local p = {}
    for i, v in ipairs(t) do
      if i > 1 then
        local sep = mid
        if i == #t then
          sep = last
          -- English uses a comma before "and" when there are three or more
          if en and #t > 2 and kind ~= "unit" and style ~= "narrow" or en and #t > 2 and kind == "disjunction" then sep = "," .. last end
          if en and kind == "unit" and #t == 2 and style ~= "narrow" then sep = ", " end
          if not en and kind == "unit" and style == "narrow" then sep = " " end
        end
        p[#p + 1] = {"literal", sep}
      end
      p[#p + 1] = {"element", v}
    end
    return p
  end
  formatter(this, parts, {"locale", locale, "type", kind, "style", style})
end)

---------------------------------------------------------------- collation
-- primary weight: punctuation < digits < letters (no accents or case), as ICU does
local PRIMARY, ACCENT, UPPER = {}, {}, {}
do
  local order = " \t\n\160_-,;:!\161?\191.\183'\"\171\187()[]{}\167\182@*/\\&#%`\180^\175\168\184\176+\177\247\215<=>\172|\166~\164\162$\163\165\128"
  for i = 1, #order do PRIMARY[byte(order, i)] = i end
  local w = #order + 1
  for i = 48, 57 do PRIMARY[i] = w w = w + 1 end
  for i = 97, 122 do PRIMARY[i] = w w = w + 2 end
  -- accented lowercase Latin-1: base letter, then the accent's order
  local base = "aaaaaa?ceeeeiiii?nooooo??uuuuy?y"
  local rank = {[224] = 3, [225] = 2, [226] = 4, [227] = 7, [228] = 6, [229] = 5, [231] = 8, [232] = 3, [233] = 2, [234] = 4, [235] = 6, [236] = 3, [237] = 2, [238] = 4, [239] = 6,
    [241] = 7, [242] = 3, [243] = 2, [244] = 4, [245] = 7, [246] = 6, [249] = 3, [250] = 2, [251] = 4, [252] = 6, [253] = 2, [255] = 6}
  for c = 224, 255 do
    local b = byte(base, c - 223)
    if b ~= 63 then PRIMARY[c], ACCENT[c] = PRIMARY[b], rank[c] end
  end
  PRIMARY[170], PRIMARY[186], PRIMARY[223], PRIMARY[230], PRIMARY[240], PRIMARY[248], PRIMARY[254] = PRIMARY[97], PRIMARY[111], PRIMARY[115] + 1, PRIMARY[97] + 1, PRIMARY[100] + 1, PRIMARY[111] + 1, PRIMARY[122] + 1
  for c = 65, 222 do
    if (c <= 90 or c >= 192) and c ~= 215 then PRIMARY[c], ACCENT[c], UPPER[c] = PRIMARY[c + 32], ACCENT[c + 32], true end
  end
end
local function keys(s, numeric)
  local p, a, u = {}, {}, {}
  local i, n = 1, #s
  while i <= n do
    local c = byte(s, i)
    if numeric and c >= 48 and c <= 57 then
      local run = s:match("^%d+", i)
      local d = run:gsub("^0+", "")
      p[#p + 1] = char(PRIMARY[48], #d % 256) .. d
      i = i + #run
    else
      p[#p + 1] = char(PRIMARY[c] or 200)
      a[#a + 1] = char(ACCENT[c] or 1)
      u[#u + 1] = UPPER[c] and "1" or "0"
      i = i + 1
    end
  end
  return table.concat(p), table.concat(a), table.concat(u)
end
local function compare(x, y, numeric, sensitivity)
  local p1, a1, u1 = keys(x, numeric)
  local p2, a2, u2 = keys(y, numeric)
  if p1 ~= p2 then return p1 < p2 and -1 or 1 end
  if a1 ~= a2 and sensitivity ~= "base" and sensitivity ~= "case" then return a1 < a2 and -1 or 1 end
  if u1 ~= u2 and (sensitivity == "variant" or sensitivity == "case") then return u1 < u2 and -1 or 1 end
  return 0
end
service("Collator", function(this, locale, _, o)
  local numeric = R.T(opt(o, "numeric"))
  local sensitivity = str(o, "sensitivity", "variant")
  methods(this, {
    compare = function(_, a, b) return compare(TOS(a), TOS(b), numeric, sensitivity) end,
    resolvedOptions = function() return obj("locale", locale, "usage", str(o, "usage", "sort"), "sensitivity", sensitivity, "numeric", numeric) end})
end)

service("Locale", function(this, _, _, _) end)
do
  local ctor = G(Intl, "Locale")
  local plain = rawget(ctor, true)
  rawset(ctor, true, function(this, tag, o)
    this = plain(this, "en", o)
    tag = canon(TOS(tag))
    local region = tag:match("%-(%u%u)%f[^%a]")
    local base = tag:match("^[^%-]+") .. (region and "-" .. region or "")
    for k, v in pairs{language = tag:match("^%a+"), region = region, baseName = base} do R.S(this, k, v) end
    methods(this, {toString = function() return tag end, maximize = function() return this end, minimize = function() return this end})
    return this
  end)
end

-- used by toLocaleString and localeCompare
local function locnum(v, l, o) local _, en = resolve(l) return join((numberParts(en, o))(v)) end
local function locdate(t, l, o, need) local _, en = resolve(l) return join((dateParts(en, o, need))(t)) end
local function loccompare(a, b, l, o)
  if l ~= nil then resolve(l) end
  return compare(a, b, R.T(opt(o, "numeric")), str(o, "sensitivity", "variant"))
end
return {Intl = Intl, number = locnum, date = locdate, compare = loccompare}
end
