-- webnet: downloads pages and resolves addresses; text becomes Latin-1
local given, data = ...
local t = assert(loadfile((NEXUS_DIR or "/nexus") .. "/i18n.lua", nil, _ENV))((NEXUS_DIR or "/nexus")).t
-- the browser passes its own http, which also reaches the game computers; without it the global one at request time is used
local http = type(given) == "table" and given or setmetatable({}, {__index = function(_, k) return http[k] end})
local M = {}
local UA = "Mozilla/5.0 (compatible; CCTextBrowser/1.0)"
local MAX_BYTES = 1500000

-- ===== text =====
local ENT = {amp="&",lt="<",gt=">",quot='"',apos="'",nbsp="\160",copy="\169",reg="\174",laquo="\171",raquo="\187",
  middot="\183",deg="\176",mdash="\151",ndash="\150",hellip="\133",lsquo="'",rsquo="'",ldquo='"',rdquo='"',bull="\7",
  rarr="\26",larr="\27",uarr="\24",darr="\25",check="\251",hearts="\3",times="\215",euro="\128",trade="\153",
  agrave="\224",aacute="\225",acirc="\226",atilde="\227",auml="\228",ccedil="\231",egrave="\232",eacute="\233",ecirc="\234",
  iacute="\237",ntilde="\241",oacute="\243",ocirc="\244",otilde="\245",ouml="\246",uacute="\250",uuml="\252",
  Aacute="\193",Acirc="\194",Atilde="\195",Agrave="\192",Ccedil="\199",Eacute="\201",Ecirc="\202",Iacute="\205",
  Oacute="\211",Ocirc="\212",Otilde="\213",Uacute="\218"}
-- signs the font lacks stay as Windows-1252 codes (curly quotes, dashes, ellipsis...) until paint time (V.show):
-- turning them into " ' < > here would break attributes, JSON and scripts
local UNI = {[0x2013]="\150",[0x2014]="\151",[0x2018]="\145",[0x2019]="\146",[0x201C]="\147",[0x201D]="\148",[0x2026]="\133",
  [0x2212]="-",[0x20AC]="\128",[0x2009]=" ",[0x202F]=" ",[0x200B]="",[0x200E]="",[0xFEFF]="",[0xA0]="\160",[0xAD]="",
  -- drawings the game font has
  [0x2190]="\27",[0x2191]="\24",[0x2192]="\26",[0x2193]="\25",[0x2194]="\29",[0x2195]="\18",[0x21B5]="\27",[0x2197]="\26",[0x2261]="=",[0x2630]="=",
  [0x25B2]="\30",[0x25B4]="\30",[0x25BC]="\31",[0x25BE]="\31",[0x25B6]="\16",[0x25B8]="\16",[0x25BA]="\16",[0x25C0]="\17",[0x25C2]="\17",[0x25C4]="\17",
  [0x2039]="\139",[0x203A]="\155",[0x276E]="\139",[0x276F]="\155",[0x25CF]="\7",[0x25CB]="o",[0x25E6]="o",[0x25AA]="\7",[0x25A0]="\7",[0x2219]="\7",[0x22C5]="\183",
  [0x2605]="*",[0x2606]="*",[0x2B50]="*",[0x2713]="\251",[0x2714]="\251",[0x2705]="\251",[0x2715]="\215",[0x2716]="\215",[0x2717]="\215",[0x274C]="\215",
  [0x2665]="\3",[0x2764]="\3",[0x2666]="\4",[0x2663]="\5",[0x2660]="\6",[0x266A]="\14",[0x266B]="\14",[0x2010]="-",[0x2011]="-",[0x2015]="-",[0x2032]="\146",[0x2033]="\148",
  [0x201A]=",",[0x201E]="\148",[0x2044]="/",[0x2122]="\153",[0x2248]="~",[0x2260]="!=",[0x2264]="<=",[0x2265]=">=",[0x2022]="\7",[0x200C]="",[0x200D]="",[0x2060]="",[0xFFFC]=""}
-- extended Latin letters (0x100-0x17F) without the mark
local LATIN = "AaAaAaCcCcCcCcDdDdEeEeEeEeEeGgGgGgGgHhHhIiIiIiIiIiIiJjKkkLlLlLlLlLlNnNnNnnNnOoOoOoOoRrRrRrSsSsSsSsTtTtTtUuUuUuUuUuUuWwYyYZzZzZzs"
local function cp(n)
  if UNI[n] then return UNI[n] end
  if n < 256 then return string.char(n) end
  if n < 0x180 then return LATIN:sub(n - 255, n - 255) end
  if n >= 0x1F600 and n < 0x1F650 then return "\1" end -- smileys
  if n >= 0x1F3FB and n <= 0x1F3FF or n >= 0xE000 and n < 0xF900 or n >= 0xFE00 and n < 0xFE10 or n >= 0x0300 and n < 0x0370 or n >= 0x2000 and n < 0x2010 or n >= 0xE0000 then return "" end
  if n >= 0x1F000 or n >= 0x2300 and n < 0x2C00 then return "\4" end -- emoji and other drawings
  return "?"
end
-- UTF-8 -> CraftOS character table (Latin-1)
local glyphs = setmetatable({}, {__index = function(t, all)
    local a, rest = all:sub(1, 1), all:sub(2)
    local v = a:byte()
    local n = v >= 240 and 3 or v >= 224 and 2 or 1
    if #rest < n then t[all] = false return false end
    v = v % (n == 3 and 8 or n == 2 and 16 or 32)
    for i = 1, n do v = v * 64 + rest:byte(i) - 128 end
    v = cp(v) .. rest:sub(n + 1)
    t[all] = v
    return v
end})
local function decode(s)
  -- a single pass only: each gsub over megabytes of CSS is costly in the game; the same characters
  -- repeat all over a page, so each is worked out once
  return (s:gsub("[\194-\247][\128-\191]+", glyphs))
end
local function entities(s)
  return (s:gsub("&(#?%w+);", function(e)
    local n = e:match("^#(%d+)$")
    n = n and tonumber(n) or (e:match("^#[xX](%x+)$") and tonumber(e:sub(3), 16))
    if n then return cp(n) end
    return ENT[e]
  end))
end
local function urlencode(s)
  return (s:gsub("[^A-Za-z0-9%-_%.~]", function(c)
    local b = c:byte()
    if b >= 128 then return ("%%%02X%%%02X"):format(192 + math.floor(b / 64), 128 + b % 64) end
    return c == " " and "+" or ("%%%02X"):format(b)
  end))
end
local function urldecode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

-- ===== addresses =====
-- a site address always has a path: https://a.test is https://a.test/
local function rooted(u) return (u:gsub("^(https?://[^/?#]+)%f[?#%z]", "%1/")) end
function M.resolve(base, href)
  href = entities(href):gsub("^%s+", ""):gsub("%s+$", "")
  local ddg = href:match("[?&]uddg=([^&]+)")
  if ddg then return urldecode(ddg) end
  href = href:gsub("#.*$", ""):gsub(" ", "%%20")
  if href == "" or href:match("^javascript:") or href:match("^mailto:") or href:match("^tel:") or href:match("^data:") then return nil end
  if href:match("^https?://") or href:match("^about:") then return rooted(href) end
  local proto, host, path = base:match("^(https?:)//([^/?]+)([^?]*)")
  if not proto then return nil end
  if href:sub(1, 2) == "//" then return rooted(proto .. href) end
  if href:sub(1, 1) == "?" then return proto .. "//" .. host .. path .. href end
  local file, query = href:match("^([^?]*)(.*)$")
  if file:sub(1, 1) ~= "/" then file = (path:match("^(.*/)") or "/") .. file end
  local parts = {}
  for p in file:gmatch("[^/]+") do
    if p == ".." then table.remove(parts) elseif p ~= "." then parts[#parts + 1] = p end
  end
  return proto .. "//" .. host .. "/" .. table.concat(parts, "/") .. ((#parts > 0 and file:sub(-1) == "/") and "/" or "") .. query
end
-- address bar text -> address the browser understands
function M.normalize(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or s == "home" then return "local/home" end
  if s:match("^https?://") then return rooted(s) end
  if s:match("^local/") or s:match("^ee:") then return s end
  local w = s:match("^[wW] (.+)")
  if w then return t("home.wikipedia_url") .. "/w/index.php?search=" .. urlencode(w) end
  if not s:find(" ") and s:match("^[%w%-]+%.[%w%.%-]+") then return rooted("https://" .. s) end
  return "https://html.duckduckgo.com/html/?q=" .. urlencode(s)
end

-- ===== network =====
-- one trip to the server, without following redirects; returns the reply and headers, or nil and the error
local function fetch(url, post, referer, origin)
  local method = post and "POST" or "GET"
  local cookies = {from = referer, top = true, method = method}
  -- a .local cookie belongs to the computer too, known only once the name is resolved
  local prepare = data.host(url):find("%.local$") and function(computer, h)
    h.Cookie = data.header(data.scope(url, computer), cookies)
  end or nil
  local headers = {["User-Agent"] = UA, ["Accept-Language"] = "pt-BR,pt;q=0.9,en;q=0.8",
    Cookie = data.header(url, cookies), Referer = referer and data.referer(referer, url), Origin = origin}
  local body, kind = post, "application/x-www-form-urlencoded"
  if type(post) == "table" then body, kind = post.body, post.type end
  if post then headers["Content-Type"] = kind end
  local send = post and http.post or http.get
  local r, err, bad
  for try = 1, post and 1 or 3 do -- a POST is never retried on its own
    r, err, bad = send({url = url, body = body, binary = true, timeout = 15, headers = headers, redirect = false, prepare = prepare})
    r = r or bad
    if r and r.getResponseCode() < 500 then break end
    if try < 3 and not post then if r then r.close() r = nil end sleep(try) end
  end
  if not r then return nil, tostring(err) end
  local h = data.lower(r.getResponseHeaders())
  if h["set-cookie"] then data.set(data.scope(url, r.getComputer and r.getComputer()), h["set-cookie"], referer, true) end
  return r, h
end
-- direct address of a video: the browser does not download it, the relay plays it
local FILES = {mp4 = true, m4v = true, webm = true, m3u8 = true, mov = true, mkv = true, mpd = true}
function M.isMedia(url)
  local ext = (url or ""):match("^https?://[^/?#]+/[^?#]*%.(%w+)")
  return ext ~= nil and FILES[ext:lower()] == true and (url:match("^[^?#]*"):sub(-#ext) == ext)
end
-- page made for an address that is media: <img> or <video>
local function wrap(tag, url)
  local src = url:gsub("&", "&amp;"):gsub('"', "&quot;"):gsub("<", "&lt;")
  return '<style>body{margin:0;background:#111}img,video{display:block;margin:0 auto;max-width:100%}video{width:100%}</style><title>' .. (src:match("([^/?]+)[^/]*$") or t("webnet.media_title"))
    .. '</title><' .. tag .. ' src="' .. src .. '"></' .. tag .. '>'
end
-- body, type, code, final address and, on the game network, the computer and whether the reply came verified; with
-- "post" (body already encoded, or {body, type}) does a POST.
-- referer is the page that asked for the navigation (nil = typed, reloaded)
function M.get(url, post, referer)
  local r, h, code
  -- forms require Origin against CSRF; after a jump between other origins it becomes "null"
  local origin = post and referer and data.origin(referer)
  for _ = 1, 8 do
    local valid, why = http.checkURL(url)
    if not valid then return nil, tostring(why) end
    if not post and M.isMedia(url) then return wrap("video", url), "text/html", 200, url end
    r, h = fetch(url, post, referer, post and origin or nil)
    if not r then return nil, h end
    code = r.getResponseCode()
    local to = code >= 300 and code < 400 and h.location and M.resolve(url, h.location)
    if not to then break end
    r.close()
    if post and data.origin(to) ~= data.origin(url) and data.origin(url) ~= origin then origin = "null" end
    url = to
    if code ~= 307 and code ~= 308 then post = nil end
  end
  local kind = (h["content-type"] or ""):lower()
  if kind:find("^video/") or kind:find("mpegurl") then
    r.close()
    return wrap("video", url), "text/html", code, url
  end
  local body = r.readAll() or ""
  local computer = r.getComputer and r.getComputer() -- game network: which computer the page came from
  local verified = r.getVerified and r.getVerified()
  r.close()
  local pic = kind:match("^image/([%w%-%.]+)")
  if pic then
    if not (pic == "png" or pic == "jpeg" or pic == "jpg" or pic == "svg" or pic == "webp") then return nil, t("webnet.unsupported_image", {ext = pic}) end
    return wrap("img", url), "text/html", code, url
  end
  if kind ~= "" and not (kind:find("text") or kind:find("html") or kind:find("json") or kind:find("xml")) then
    return nil, t("webnet.not_text_page", {kind = kind})
  end
  body = body:sub(1, MAX_BYTES)
  if not kind:find("8859") and not kind:find("1252") then body = decode(body) end
  return body, kind, code, url, computer, verified
end

M.cp, M.urldecode = cp, urldecode
M.decode, M.entities, M.urlencode = decode, entities, urlencode
return M
