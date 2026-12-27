-- sitedata: one jar of cookies (RFC 6265bis, the part that matters) and localStorage.
-- What has an expiry goes to a file on the computer; whoever uses the computer can read it.
local file = ...
local DIR = NEXUS_DIR or "/nexus"
local t = assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR).t
local D = {}
local MAX_FILE, MAX_ORIGIN = 49152, 16384 -- on disk: total, and localStorage of each origin
local PER_DOMAIN, TOTAL, MAX_COOKIE, MAX_AGE = 50, 300, 4096, 400 * 86400

local function now() return math.floor(os.epoch("utc") / 1000) end

-- ===== addresses =====
local function split(u)
  local scheme, auth, path = tostring(u):match("^(%a+)://([^/?#]*)([^?#]*)")
  if not scheme then return "", "", "/" end
  auth = auth:gsub("^.*@", ""):lower()
  return scheme:lower(), auth, path == "" and "/" or path
end
local function hostOf(u) local _, auth = split(u) return (auth:gsub(":%d*$", "")) end
D.host = hostOf
-- the game network: a .local name may change owner, so what a site keeps is filed under the name AND the
-- computer that owns it ("zap.local~4"); pages, Origin and Referer keep the real name
local function unscoped(host) return (host:gsub("~%d+$", "")) end
function D.scope(url, computer)
  if not computer then return url end
  return (url:gsub("^(%a+://[^/?#:]+%.[lL][oO][cC][aA][lL])%f[%z/?#:]", "%1~" .. computer))
end
function D.origin(u)
  local scheme, auth = split(u)
  if auth == "" then return nil end
  auth = auth:gsub(scheme == "https" and ":443$" or ":80$", "")
  return scheme .. "://" .. auth
end
function D.referer(from, to)
  local a = D.origin(from)
  if not a or from:find("^https:") and to:find("^http:") then return nil end
  return a == D.origin(to) and (from:gsub("#.*", "")) or a .. "/"
end
-- response headers in lowercase; the CC may send the same name in two spellings
function D.lower(headers)
  local out = {}
  for k, v in pairs(headers or {}) do
    k = k:lower()
    out[k] = out[k] and out[k] .. "," .. v or v
  end
  return out
end

-- ===== domains =====
-- minimal list of public suffixes: nobody stores a cookie that would be valid for all their sites
local SECOND = {com = true, net = true, org = true, gov = true, edu = true, co = true, ac = true}
local SUFFIX = {}
for s in ([[github.io gitlab.io pages.dev workers.dev r2.dev vercel.app netlify.app herokuapp.com web.app firebaseapp.com
appspot.com blogspot.com cloudfront.net amazonaws.com azurewebsites.net onrender.com fly.dev ngrok.io ngrok-free.app
trycloudflare.com]]):gmatch("%S+") do SUFFIX[s] = true end
local function public(d)
  local a, b = d:match("^([^.]+)%.([^.]+)$")
  return not d:find(".", 1, true) or SUFFIX[d] == true or (a ~= nil and #b == 2 and SECOND[a] == true)
end
local function isIP(h) return h:match("^%d+%.%d+%.%d+%.%d+$") ~= nil or h:sub(1, 1) == "[" end
local function siteOf(h)
  if isIP(h) then return h end
  while true do
    local parent = h:match("^[^.]+%.(.+)$")
    if not parent or public(parent) then return h end
    h = parent
  end
end
local function under(host, domain) return host == domain or host:sub(-#domain - 1) == "." .. domain end
local function site(url) return siteOf(unscoped(hostOf(url))) end
local function cross(from, url) return from ~= nil and site(from) ~= site(url) end

-- ===== the jar =====
local jar = {} -- domain -> "name\0path" -> cookie
local stores = {} -- origin -> {local = {}, session = {}}
local seq, total, last = 0, 0, ""
-- called when there is something to write (the browser groups and writes later)
D.changed = function() end

local MONTH = {jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8, sep = 9, oct = 10, nov = 11, dec = 12}
local function date(s)
  local d, m, y, H, M, S = s:match("(%d%d?)[%s%-](%a%a%a)%a*[%s%-](%d+)%s+(%d%d?):(%d%d):(%d%d)")
  m = m and MONTH[m:lower()]
  if not m then return nil end
  y = tonumber(y)
  if y < 100 then y = y + (y < 70 and 2000 or 1900) end
  -- days since 1970, without depending on the timezone of os.time
  if m <= 2 then y = y - 1 end
  local yoe = y % 400
  local doy = math.floor((153 * (m > 2 and m - 3 or m + 9) + 2) / 5) + d - 1
  local days = math.floor(y / 400) * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy - 719468
  return days * 86400 + H * 3600 + M * 60 + S
end

local function drop(domain, id)
  if jar[domain] and jar[domain][id] then
    jar[domain][id] = nil
    total = total - 1
    if not next(jar[domain]) then jar[domain] = nil end
  end
end
local function oldest(domain)
  local at, id, age, n = nil, nil, math.huge, 0
  for d, list in pairs(domain and {[domain] = jar[domain]} or jar) do
    for k, c in pairs(list) do
      n = n + 1
      if c.created < age then at, id, age = d, k, c.created end
    end
  end
  return at, id, n
end
local function put(c)
  local id = c.name .. "\0" .. c.path
  local old = jar[c.domain] and jar[c.domain][id]
  if old then c.created = old.created drop(c.domain, id) else seq = seq + 1 c.created = seq end
  if c.expires and c.expires <= now() then return end
  jar[c.domain] = jar[c.domain] or {}
  jar[c.domain][id] = c
  total = total + 1
  local d, k, n = oldest(c.domain)
  if n > PER_DOMAIN then drop(d, k) end
  if total > TOTAL then drop(oldest()) end
end

-- a Set-Cookie (or an assignment to document.cookie)
local function keep(url, line, script, foreign)
  local scheme, _, path = split(url)
  local host, secure = hostOf(url), scheme == "https"
  local name, value = line:match("^%s*([^=;]-)%s*=%s*([^;]*)")
  if not name or name == "" or host == "" then return end
  value = value:gsub("%s+$", "")
  if #name + #value > MAX_COOKIE or (name .. value):find("\0", 1, true) or (name .. value):find("[\1-\8\10-\31\127]") then return end
  local c = {name = name, value = value, domain = host, hostonly = true, samesite = "lax"}
  local domain, maxage, expires
  for k, v in line:gmatch(";%s*([^=;]+)=?([^;]*)") do
    k, v = k:lower():gsub("%s+$", ""), v:gsub("^%s+", ""):gsub("%s+$", "")
    if k == "domain" then domain = v:lower():gsub("^%.", "")
    elseif k == "path" then c.path = v:sub(1, 1) == "/" and v or nil
    elseif k == "max-age" then maxage = v:match("^%-?%d+$") and tonumber(v) or maxage
    elseif k == "expires" then expires = date(v) or expires
    elseif k == "secure" then c.secure = true
    elseif k == "httponly" then c.httponly = true
    elseif k == "samesite" then v = v:lower() c.samesite = (v == "strict" or v == "none") and v or "lax" end
  end
  if domain == host:match("^(.+)~%d+$") then domain = nil end -- a .local naming itself: as if absent
  if domain and domain ~= "" then
    if isIP(host) or public(domain) then
      if domain ~= host then return end
    elseif under(host, domain) then c.domain, c.hostonly = domain, false
    else return end
  end
  local asked = c.path
  c.path = asked or path:match("^(.+)/") or "/"
  if maxage then expires = maxage <= 0 and 0 or now() + maxage end
  c.expires = expires and math.min(expires, now() + MAX_AGE)
  if c.secure and not secure then return end
  if c.samesite == "none" and not c.secure then return end
  if foreign and c.samesite ~= "none" then return end
  local prefix = name:lower()
  if prefix:find("^__secure%-") and not (c.secure and secure) then return end
  if prefix:find("^__host%-") and not (c.secure and secure and c.hostonly and not domain and asked == "/") then return end
  if script and c.httponly then return end
  local old = jar[c.domain] and jar[c.domain][name .. "\0" .. c.path]
  if old and script and old.httponly then return end
  -- a page without https does not touch a Secure cookie
  if not secure then
    for d, list in pairs(jar) do
      for _, o in pairs(list) do
        if o.secure and o.name == name and (under(d, c.domain) or under(c.domain, d)) then return end
      end
    end
  end
  put(c)
  D.changed()
end
-- from: the page that made the request (nil = the user); top: top-level navigation
function D.set(url, header, from, top)
  local foreign = not top and cross(from, url)
  -- several Set-Cookie headers arrive together, separated by commas (the Expires date has one too)
  for one in header:gsub(",%s*([^;,=%s]+=)", "\n%1"):gmatch("[^\n]+") do keep(url, one, false, foreign) end
end
function D.write(url, line) keep(url, line, true) end

local function matching(url, keepIf)
  local scheme, _, path = split(url)
  local host, t, out = hostOf(url), now(), {}
  for domain, list in pairs(jar) do
    if under(host, domain) then
      for id, c in pairs(list) do
        if c.expires and c.expires <= t then drop(domain, id)
        elseif (not c.hostonly or host == domain) and (scheme == "https" or not c.secure)
          and (path == c.path or path:sub(1, #c.path) == c.path and (c.path:sub(-1) == "/" or path:sub(#c.path + 1, #c.path + 1) == "/"))
          and keepIf(c) then out[#out + 1] = c end
      end
    end
  end
  table.sort(out, function(a, b) if #a.path ~= #b.path then return #a.path > #b.path end return a.created < b.created end)
  for i, c in ipairs(out) do out[i] = c.name .. "=" .. c.value end
  return table.concat(out, "; ")
end
-- Cookie header of the request; o = {from, top, method}
function D.header(url, o)
  o = o or {}
  local foreign = cross(o.from, url)
  local safe = o.top and (o.method or "GET") == "GET"
  local s = matching(url, function(c) return not foreign or c.samesite == "none" or c.samesite == "lax" and safe end)
  return s ~= "" and s or nil
end
function D.script(url) return matching(url, function(c) return not c.httponly end) end

function D.store(origin)
  stores[origin] = stores[origin] or {["local"] = {}, session = {}}
  return stores[origin]
end

-- ===== file =====
local function esc(s) return (s:gsub("[%%\t\r\n]", function(c) return ("%%%02X"):format(c:byte()) end)) end
local function unesc(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function serialize()
  local out, size = {}, 0
  local function add(...)
    local t = {...}
    for i, v in ipairs(t) do t[i] = esc(v) end
    local line = table.concat(t, "\t")
    if size + #line + 1 > MAX_FILE then return false end
    out[#out + 1], size = line, size + #line + 1
    return true
  end
  -- cookies first, newest first: if space runs out, the old ones go
  local list, t = {}, now()
  for _, l in pairs(jar) do
    for _, c in pairs(l) do if c.expires and c.expires > t then list[#list + 1] = c end end
  end
  table.sort(list, function(a, b) return a.created > b.created end)
  for _, c in ipairs(list) do
    add("c", c.domain, c.hostonly and "1" or "0", c.path, c.name, c.value, tostring(c.expires),
      (c.secure and "s" or "") .. (c.httponly and "h" or ""), c.samesite)
  end
  for i = 1, math.floor(#out / 2) do out[i], out[#out - i + 1] = out[#out - i + 1], out[i] end
  local origins = {}
  for o in pairs(stores) do origins[#origins + 1] = o end
  table.sort(origins)
  for _, o in ipairs(origins) do
    local t2, keys, used = stores[o]["local"], {}, 0
    for k in pairs(t2) do keys[#keys + 1] = k end
    -- the small ones (session, theme) before the caches
    table.sort(keys, function(a, b) local x, y = #a + #t2[a], #b + #t2[b] if x ~= y then return x < y end return a < b end)
    for _, k in ipairs(keys) do
      used = used + #k + #t2[k]
      if used > MAX_ORIGIN or not add("s", o, k, t2[k]) then break end
    end
  end
  return out[1] and table.concat(out, "\n") .. "\n" or ""
end
-- writes only if it changed; a full disk breaks nothing and the old file stays
function D.save()
  if not file then return end
  local text = serialize()
  if text == last then return end
  local tmp = file .. ".tmp"
  local ok = pcall(function()
    local f = fs.open(tmp, "wb")
    f.write(text)
    f.close()
    fs.delete(file)
    fs.move(tmp, file)
  end)
  if ok then last = text else pcall(fs.delete, tmp) end
end
local function load_()
  local f = fs.open(file, "rb") or fs.open(file .. ".tmp", "rb")
  if not f then return end
  last = f.readAll() or ""
  f.close()
  for line in last:gmatch("[^\n]+") do
    local t = {}
    for v in (line .. "\t"):gmatch("([^\t]*)\t") do t[#t + 1] = unesc(v) end
    if t[1] == "c" and #t == 9 and tonumber(t[7]) then
      put({domain = t[2], hostonly = t[3] == "1", path = t[4], name = t[5], value = t[6], expires = tonumber(t[7]),
        secure = t[8]:find("s") ~= nil, httponly = t[8]:find("h") ~= nil, samesite = t[9]})
    elseif t[1] == "s" and #t == 4 then
      D.store(t[2])["local"][t[3]] = t[4]
    end
  end
end
if file then pcall(load_) end

-- ===== site data =====
function D.sites()
  local by = {}
  local function at(host)
    local s = siteOf(host)
    by[s] = by[s] or {site = s, cookies = 0, bytes = 0}
    return by[s]
  end
  for domain, list in pairs(jar) do
    for _ in pairs(list) do at(domain).cookies = at(domain).cookies + 1 end
  end
  for o, st in pairs(stores) do
    for _, t in pairs(st) do
      for k, v in pairs(t) do at(hostOf(o)).bytes = at(hostOf(o)).bytes + #k + #v end
    end
  end
  local out = {}
  for _, s in pairs(by) do out[#out + 1] = s end
  table.sort(out, function(a, b) return a.site < b.site end)
  return out
end
-- no site: clears everything
function D.clear(site)
  for domain, list in pairs(jar) do
    if not site or siteOf(domain) == site then
      for _ in pairs(list) do total = total - 1 end
      jar[domain] = nil
    end
  end
  for o, st in pairs(stores) do
    if not site or siteOf(hostOf(o)) == site then
      -- the same table may be in use by a page that is open
      for _, t in pairs(st) do for k in pairs(t) do t[k] = nil end end
      stores[o] = nil
    end
  end
  D.changed()
end
local function html(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub('"', "&quot;")) end
function D.page()
  local out = {"<title>" .. t("sitedata.title") .. "</title><style>body{margin:0;background:#1c1917;color:#fafaf9}h3{color:#ff9233;margin:8px 16px}" ..
    "p{margin:0 16px 12px}a{background:#44403c;color:#fafaf9;padding:0 8px;text-decoration:none}.s{color:#a8a29e}</style><h3>" .. t("sitedata.title") .. "</h3>"}
  local sites = D.sites()
  for _, s in ipairs(sites) do
    local name = html(s.site)
    out[#out + 1] = ("<p><b>%s</b> <a href=\"browser:dados:%s\">%s</a><br><span class=s>%s</span>")
      :format((name:gsub("~(%d+)$", " (pc%1)")), name, t("sitedata.delete"), t("sitedata.usage", {n = s.cookies, bytes = s.bytes}))
  end
  out[#out + 1] = sites[1] and '<p><a href="browser:dados:*">' .. t("sitedata.delete_all") .. "</a>" or "<p>" .. t("sitedata.empty")
  out[#out + 1] = "<p class=s>" .. t("sitedata.privacy_note")
  return table.concat(out)
end
return D
