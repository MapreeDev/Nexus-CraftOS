-- webnet: baixa paginas e resolve enderecos; texto vira Latin-1
local M = {}
local UA = "Mozilla/5.0 (compatible; CCTextBrowser/1.0)"
local MAX_BYTES, MAX_WORDS = 1500000, 12000

-- ===== texto =====
local ENT = {amp="&",lt="<",gt=">",quot='"',apos="'",nbsp=" ",copy="\169",reg="\174",laquo="\171",raquo="\187",
  middot="\183",times="\215",deg="\176",mdash="-",ndash="-",hellip="...",lsquo="'",rsquo="'",ldquo='"',rdquo='"',bull="\7",
  rarr="->",larr="<-",euro="EUR",trade="(TM)",
  agrave="\224",aacute="\225",acirc="\226",atilde="\227",auml="\228",ccedil="\231",egrave="\232",eacute="\233",ecirc="\234",
  iacute="\237",ntilde="\241",oacute="\243",ocirc="\244",otilde="\245",ouml="\246",uacute="\250",uuml="\252",
  Aacute="\193",Acirc="\194",Atilde="\195",Agrave="\192",Ccedil="\199",Eacute="\201",Ecirc="\202",Iacute="\205",
  Oacute="\211",Ocirc="\212",Otilde="\213",Uacute="\218"}
local UNI = {[0x2013]="-",[0x2014]="-",[0x2018]="'",[0x2019]="'",[0x201C]='"',[0x201D]='"',[0x2022]="\7",[0x2026]="...",
  [0x2192]="->",[0x2190]="<-",[0x2212]="-",[0x20AC]="EUR",[0x2009]=" ",[0x202F]=" ",[0x200B]="",[0x200E]="",[0xFEFF]="",[0xA0]=" ",[0xAD]=""}
local function cp(n)
  if UNI[n] then return UNI[n] end
  if n < 256 then return string.char(n) end
  return "?"
end
-- UTF-8 -> tabela de caracteres do CraftOS (Latin-1)
local function decode(s)
  s = s:gsub("[\240-\247][\128-\191][\128-\191][\128-\191]", "?")
  s = s:gsub("([\224-\239])([\128-\191])([\128-\191])", function(a, b, c)
    return cp((a:byte() - 224) * 4096 + (b:byte() - 128) * 64 + c:byte() - 128)
  end)
  return (s:gsub("([\194-\223])([\128-\191])", function(a, b) return cp((a:byte() - 192) * 64 + b:byte() - 128) end))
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
  return (s:gsub("[^%w%-_%.~]", function(c)
    local b = c:byte()
    if b >= 128 then return ("%%%02X%%%02X"):format(192 + math.floor(b / 64), 128 + b % 64) end
    return c == " " and "+" or ("%%%02X"):format(b)
  end))
end
local function urldecode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

-- ===== enderecos =====
local function resolve(base, href)
  href = entities(href):gsub("^%s+", ""):gsub("%s+$", "")
  local ddg = href:match("[?&]uddg=([^&]+)")
  if ddg then return urldecode(ddg) end
  href = href:gsub("#.*$", ""):gsub(" ", "%%20")
  if href == "" or href:match("^javascript:") or href:match("^mailto:") or href:match("^tel:") or href:match("^data:") then return nil end
  if href:match("^https?://") or href:match("^about:") then return href end
  local proto, host, path = base:match("^(https?:)//([^/?]+)([^?]*)")
  if not proto then return nil end
  if href:sub(1, 2) == "//" then return proto .. href end
  if href:sub(1, 1) == "?" then return proto .. "//" .. host .. path .. href end
  local file, query = href:match("^([^?]*)(.*)$")
  if file:sub(1, 1) ~= "/" then file = (path:match("^(.*/)") or "/") .. file end
  local parts = {}
  for p in file:gmatch("[^/]+") do
    if p == ".." then table.remove(parts) elseif p ~= "." then parts[#parts + 1] = p end
  end
  return proto .. "//" .. host .. "/" .. table.concat(parts, "/") .. ((#parts > 0 and file:sub(-1) == "/") and "/" or "") .. query
end
-- texto da barra de endereco -> endereco que o navegador entende
function M.normalize(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or s == "home" then return "local/home" end
  if s:match("^https?://") or s:match("^local/") or s:match("^ee:") then return s end
  local w = s:match("^[wW] (.+)")
  if w then return "https://pt.wikipedia.org/w/index.php?search=" .. urlencode(w) end
  if not s:find(" ") and s:match("^[%w%-]+%.[%w%.%-]+") then return "https://" .. s end
  return "https://html.duckduckgo.com/html/?q=" .. urlencode(s)
end

-- ===== rede =====
local function yield() os.queueEvent("webnet_tick") os.pullEvent("webnet_tick") end
function M.get(url)
  local valid, why = http.checkURL(url)
  if not valid then return nil, tostring(why) end
  local r, err, bad
  for try = 1, 3 do
    r, err, bad = http.get({url = url, binary = true, timeout = 15, headers = {
      ["User-Agent"] = UA, ["Accept-Language"] = "pt-BR,pt;q=0.9,en;q=0.8"}})
    r = r or bad
    if r and r.getResponseCode() < 500 then break end
    if try < 3 then if r then r.close() r = nil end sleep(try) end
  end
  if not r then return nil, tostring(err) end
  local kind = ""
  for k, v in pairs(r.getResponseHeaders()) do if k:lower() == "content-type" then kind = v:lower() end end
  local code, body = r.getResponseCode(), r.readAll() or ""
  r.close()
  if kind ~= "" and not (kind:find("text") or kind:find("html") or kind:find("json") or kind:find("xml")) then
    return nil, "nao e pagina de texto (" .. kind .. ")"
  end
  body = body:sub(1, MAX_BYTES)
  if not kind:find("8859") and not kind:find("1252") then body = decode(body) end
  return body, kind, code
end

M.decode, M.entities, M.resolve, M.urlencode = decode, entities, resolve, urlencode
return M
