-- the two language files say the same things, and the code only asks for keys that exist
_ENV = _ENV or _G
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local en, pt = dofile("src/nexus/lang/en.lua"), dofile("src/nexus/lang/pt.lua")
local function marks(s)
  local t = {}
  for m in s:gmatch("{(%w+)}") do t[#t + 1] = m end
  table.sort(t)
  return table.concat(t, ",")
end
local groups = {}
for _, pair in ipairs{{en, pt, "pt"}, {pt, en, "en"}} do
  for key, text in pairs(pair[1]) do
    assert(pair[2][key], "failed: " .. key .. " is missing in " .. pair[3])
    assert(marks(text) == marks(pair[2][key]), "failed: placeholders differ: " .. key)
    groups[key:match("^(%w+)%.") or error("failed: key without a group: " .. key)] = true
  end
end
-- every literal key in the sources exists: t("...") and any "group.name" string of a known group
local sources = {"install.lua"}
for name in read("src/files.txt"):gmatch("[^\n]+") do
  if name:find("%.lua$") and not name:find("^nexus/lang/") then sources[#sources + 1] = "src/" .. name end
end
local used, named = 0, {}
for _, path in ipairs(sources) do
  local code = read(path)
  for key in code:gmatch('"(%w+%.[%w_]+)"') do named[key] = true end
  for key in code:gmatch('%f[%w_]t%("([%w_%.]+)"[,%)]') do
    assert(en[key], "failed: " .. path .. " asks for " .. key)
    used = used + 1
  end
  for group, name in code:gmatch('"(%w+)%.([%w_]+)"') do
    if groups[group] and name ~= "lua" and name ~= "txt" then
      assert(en[group .. "." .. name], "failed: " .. path .. " names " .. group .. "." .. name)
    end
  end
end
assert(used > 20, "failed: the scan found only " .. used .. " keys")
-- relay.<code> goes with Msg.of("code", ...) of the relay, both ways
local codes = {}
for path in io.popen("find relay/src -name '*.java'"):lines() do
  for code in read(path):gmatch('Msg%.of%("([%w_]+)"') do
    codes[code] = true
    assert(en["relay." .. code], "failed: " .. path .. " sends the code " .. code .. " without a text")
  end
end
for key in pairs(en) do
  if key:find("^relay%.") then
    assert(codes[key:sub(7)], "failed: the relay never sends " .. key)
  else
    assert(named[key], "failed: nobody uses " .. key)
  end
end

-- t(): the language of the setting, only that file in memory, English when a key is missing
local lang, loads = nil, {}
settings = {get = function(name, default) assert(name == "nexus.lang") return lang or default end}
local tables = {en = {["a.hi"] = "Hi {name}, {n} times", ["a.only"] = "only English"}, pt = {["a.hi"] = "Oi {name}, {n} vezes"}}
loadfile = function(path)
  local l = path:match("^dir/lang/(%a+)%.lua$")
  loads[#loads + 1] = l
  return tables[l] and function() return tables[l] end
end
local I = assert(load(read("src/nexus/i18n.lua"), "@i18n.lua", "t", _ENV))("dir")
assert(I.t("a.hi", {name = "Ana", n = 2}) == "Hi Ana, 2 times", "failed: default is English")
assert(table.concat(loads, " ") == "en", "failed: loaded " .. table.concat(loads, " "))
lang = "pt"
assert(I.t("a.hi", {name = "Ana", n = 2}) == "Oi Ana, 2 vezes", "failed: portuguese")
I.t("a.hi", {name = "Ana", n = 2})
assert(table.concat(loads, " ") == "en pt", "failed: reloaded " .. table.concat(loads, " "))
assert(I.t("a.only") == "only English", "failed: English reserve")
assert(I.t("a.nothing") == "a.nothing", "failed: unknown key")
tables.en, lang, loads = nil, "pt", {}
I = assert(load(read("src/nexus/i18n.lua"), "@i18n.lua", "t", _ENV))("dir")
assert(I.t("a.only") == "a.only", "failed: no English file on disk")
lang = "de"
assert(I.lang() == "en", "failed: unknown language")
-- messages of the relay
tables = {en = {["relay.no_site"] = "No site {host}"}, pt = {["relay.no_site"] = "Sem o site {host}"}}
lang = "pt"
I = assert(load(read("src/nexus/i18n.lua"), "@i18n.lua", "t", _ENV))("dir")
assert(I.relay("[no_site host=a%20b%5D%25] No site a b]%") == "Sem o site a b]%", "failed: relay message")
assert(I.relay("[new_code x=1] Something new") == "Something new", "failed: unknown relay code")
assert(I.relay("plain [text] here") == "plain [text] here", "failed: message without a code")
-- a message inside another is translated too
tables = {en = {}, pt = {["relay.failed"] = "Falhou: {why}", ["relay.busy"] = "Ocupado", ["relay.find"] = "Buscar"}}
I = assert(load(read("src/nexus/i18n.lua"), "@i18n.lua", "t", _ENV))("dir")
assert(I.relay("[failed why=%5Bbusy%5D%20Busy] Failed: Busy") == "Falhou: Ocupado", "failed: nested message")
-- pages the relay builds: only text nodes with a known code change, and a title in brackets stays
assert(I.page("<a>[find] Search</a><p>[MV] Song</p><p>[failed why=%3Cb%3E] x</p>") == "<a>Buscar</a><p>[MV] Song</p><p>Falhou: &lt;b></p>", "failed: relay page")
print("I18N OK")
