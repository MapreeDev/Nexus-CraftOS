-- cookies and localStorage in one jar: RFC 6265bis rules, persistence and limits
dofile("test/env.lua")
local real = os.time()
local now = real
os.epoch = function() return now * 1000 end
local disk, writes, full = {}, 0, false
fs = {
  open = function(p, mode)
    if mode == "rb" then
      if not disk[p] then return nil end
      return {readAll = function() return disk[p] end, close = function() end}
    end
    local out = {}
    return {write = function(s) if full then error(p .. ": Out of space", 0) end out[#out + 1] = s end,
      close = function() disk[p] = table.concat(out) writes = writes + 1 end}
  end,
  delete = function(p) disk[p] = nil end,
  move = function(a, b) assert(disk[a] and not disk[b]) disk[b], disk[a] = disk[a], nil end,
}
local function new() return assert(loadfile("src/nexus/sitedata.lua"))("/.nexus-dados") end
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end

local D = new()
local A = "https://www.loja.com.br/conta/entrar"
-- several Set-Cookie together; the Expires date has a comma
D.set(A, "s=1; Path=/, lembra=2; Expires=Wed, 21 Oct 2099 07:28:00 GMT; Path=/,h=3; HttpOnly; path=/")
eq(D.header(A), "s=1; lembra=2; h=3", "three cookies in creation order")
eq(D.script(A), "s=1; lembra=2", "HttpOnly hidden from script")
eq(D.header("https://loja.com.br/"), nil, "without Domain applies only to its own host")
-- Domain
D.set(A, "d=4; Domain=.loja.com.br; Path=/")
eq(D.header("https://api.loja.com.br/"), "d=4", "Domain applies to subdomains")
for _, bad in ipairs{"com.br", "br", "outra.com.br", "www.loja.com.br.evil.com"} do
  D.set(A, "mau=1; Domain=" .. bad .. "; Path=/")
end
D.set("https://a.github.io/", "mau=1; Domain=github.io")
D.set("https://x.co.uk/", "mau=1; Domain=co.uk")
eq((D.header(A) or ""):find("mau"), nil, "public or foreign domain is refused")
eq(D.header("https://b.github.io/"), nil, "github.io belongs to no one")
D.set("https://github.io/", "so=1; Domain=github.io")
eq(D.header("https://github.io/"), "so=1", "the public host itself stays only on it")
eq(D.header("https://a.github.io/"), nil, "and does not leak to subdomains")
-- Path: default is the request's directory; the longest comes first
D = new()
D.set(A, "a=1")
D.set(A, "a=0; Path=/")
eq(D.header("https://www.loja.com.br/conta/x"), "a=1; a=0", "longest path first")
eq(D.header("https://www.loja.com.br/contas"), "a=0", "/conta does not match /contas")
eq(D.header("https://www.loja.com.br/conta"), "a=1; a=0", "the directory itself matches")
-- expiry
D = new()
D.set(A, "a=1; Max-Age=60; Path=/, b=2; Expires=Thu, 01 Jan 1970 00:00:00 GMT; Path=/, c=3; Path=/")
eq(D.header(A), "a=1; c=3", "expired does not get in")
now = now + 61
eq(D.header(A), "c=3", "Max-Age expires with time")
D.set(A, "c=; Max-Age=0; Path=/")
eq(D.header(A), nil, "Max-Age=0 deletes")
D.set(A, "e=1; Expires=Wed, 21-Oct-37 07:28:00 GMT; Path=/")
eq(D.header(A), "e=1", "old date with dashes and a two-digit year")
D.set(A, "e=1; Max-Age=-1; Path=/")
eq(D.header(A), nil, "negative Max-Age deletes")
-- Secure and prefixes
D = new()
D.set("http://t.test/", "a=1; Secure")
D.set("http://t.test/", "__Secure-a=1; Secure")
eq(D.header("https://t.test/"), nil, "http does not write Secure")
D.set("https://t.test/", "a=1; Secure; Path=/")
eq(D.header("http://t.test/"), nil, "Secure does not go over http")
D.set("http://t.test/", "a=2; Path=/")
eq(D.header("https://t.test/"), "a=1", "http does not overwrite a Secure")
D = new()
local H = "https://t.test/"
D.set(H, "__Secure-s=1; Path=/")
D.set(H, "__Host-a=1; Secure; Path=/x")
D.set(H, "__Host-b=1; Secure; Path=/; Domain=t.test")
D.set(H, "__Host-c=1; Path=/")
eq(D.header("https://t.test/x"), nil, "prefix without its requirements is refused")
D.set(H, "__Host-ok=1; Secure; Path=/, __Secure-ok=2; Secure; Path=/")
eq(D.header(H), "__Host-ok=1; __Secure-ok=2", "correct prefixes get in")
-- SameSite
D = new()
D.set(H, "l=1; Path=/, s=2; SameSite=Strict; Path=/, n=3; SameSite=None; Secure; Path=/, ruim=4; SameSite=None; Path=/")
eq(D.header(H), "l=1; s=2; n=3", "None without Secure is refused")
eq(D.header(H, {from = "https://sub.t.test/"}), "l=1; s=2; n=3", "same site")
local cross = "https://outro.test/"
eq(D.header(H, {from = cross}), "n=3", "other site, script request: only None")
eq(D.header(H, {from = cross, top = true, method = "GET"}), "l=1; n=3", "other site, GET navigation: Lax goes")
eq(D.header(H, {from = cross, top = true, method = "POST"}), "n=3", "other site, POST: Lax does not go")
D = new()
D.set(H, "a=1; Path=/, b=2; SameSite=None; Secure; Path=/", cross)
eq(D.header(H), "b=2", "response to another site's request only writes None")
D.set(H, "c=3; Path=/", cross, true)
eq(D.header(H), "b=2; c=3", "navigation from another site writes normally")
-- document.cookie
D = new()
D.set(H, "h=1; HttpOnly; Path=/")
D.write(H, "h=2; path=/")
D.write(H, "j=a,b=c; path=/")
D.write(H, "k=1; HttpOnly")
eq(D.header(H), "h=1; j=a,b=c", "script does not replace HttpOnly, does not create HttpOnly and does not split on the comma")
D.write(H, "j=; max-age=0; path=/")
eq(D.script(H), "", "script deletes its own")
-- per-domain limits
D = new()
for i = 1, 60 do D.set(H, "c" .. i .. "=1; Path=/") end
local n = 0 for _ in D.header(H):gmatch("=1") do n = n + 1 end
eq(n, 50, "50 per domain")
eq(D.header(H):find("c1=", 1, true), nil, "the oldest are removed")
D.set(H, "grande=" .. ("x"):rep(5000))
eq(D.header(H):find("grande"), nil, "cookie over 4 KB is refused")

-- persistence: only what has an expiry; the rest stays in memory
disk, writes = {}, 0
D = new()
D.save()
eq(writes, 0, "with nothing, nothing is written")
D.set(H, "sessao=1; Path=/")
D.set(H, "fica=a%b\tc; Max-Age=3600; Path=/; HttpOnly; Secure; SameSite=Strict")
local st = D.store("https://t.test")
st["local"]["tok\nen"] = "v\t1"
st.session.x = "some"
D.save()
eq(writes, 1, "writes")
D.save()
eq(writes, 1, "no change, no rewrite")
eq(disk["/.nexus-dados"]:find("sessao", 1, true), nil, "session cookie off disk")
eq(disk["/.nexus-dados"]:find("some", 1, true), nil, "sessionStorage off disk")
local E = new()
eq(E.header(H), "fica=a%b\tc", "read back")
eq(E.script(H), "", "HttpOnly still holds")
eq(E.header("http://t.test/"), nil, "Secure still holds")
eq(E.header(H, {from = cross, top = true, method = "GET"}), nil, "Strict still holds")
eq(E.store("https://t.test")["local"]["tok\nen"], "v\t1", "localStorage back")
now = now + 3601
eq(new().header(H), nil, "expired on disk does not come back")
now = real
-- full disk neither crashes nor spoils what was already there
local before = disk["/.nexus-dados"]
D.set(H, "outro=1; Max-Age=3600; Path=/")
full = true
eq(pcall(D.save), true, "full disk does not overflow")
eq(disk["/.nexus-dados"], before, "the old file stays")
eq(disk["/.nexus-dados.tmp"], nil, "no leftover")
full = false
D.save()
eq(new().header(H):find("outro=1", 1, true) ~= nil, true, "writes afterwards")
-- powered off between deleting the old file and renaming the new one
disk["/.nexus-dados.tmp"], disk["/.nexus-dados"] = disk["/.nexus-dados"], nil
eq(new().header(H):find("outro=1", 1, true) ~= nil, true, "reads what was left in .tmp")
disk["/.nexus-dados.tmp"] = nil
D.set(H, "nul=a\0b; Path=/")
eq(D.header(H):find("nul="), nil, "control character is refused")
disk["/.nexus-dados"] = "lixo\n\1\2\nc\tx"
eq(new().header(H), nil, "corrupt file is ignored")
-- size: per-origin cap on disk and for the whole file
disk = {}
D = new()
D.store("https://t.test")["local"].grande = ("x"):rep(20000)
D.store("https://t.test")["local"].tok = "abc"
D.save()
E = new()
eq(E.store("https://t.test")["local"].tok, "abc", "the small one stays")
eq(E.store("https://t.test")["local"].grande, nil, "what exceeds the origin cap stays only in memory")
for i = 1, 10 do D.store("https://s" .. i .. ".test")["local"].v = ("y"):rep(8000) end
D.set(H, "fica=1; Max-Age=60; Path=/")
D.save()
eq(#disk["/.nexus-dados"] <= 49152, true, "file has a cap")
eq(new().header(H), "fica=1", "cookies have priority")

-- list and delete per site
D = new()
disk = {}
D = new()
D.set("https://a.loja.com.br/", "x=1; Path=/")
D.set("https://loja.com.br/", "y=1; Path=/; Max-Age=60")
D.set("https://u.github.io/", "z=1; Path=/")
D.store("https://b.loja.com.br")["local"].k = "v"
local names = {}
for _, s in ipairs(D.sites()) do names[#names + 1] = s.site .. ":" .. s.cookies end
eq(table.concat(names, " "), "loja.com.br:2 u.github.io:1", "sites with cookie counts")
local page = D.page()
eq(page:find("loja.com.br", 1, true) ~= nil and page:find('href="browser:dados:loja.com.br"', 1, true) ~= nil, true, "page lists and deletes")
eq(page:find("=1", 1, true), nil, "the page shows no values")
D.clear("loja.com.br")
eq(D.header("https://loja.com.br/"), nil, "deleted the cookies")
eq(D.store("https://b.loja.com.br")["local"].k, nil, "deleted localStorage")
eq(D.header("https://u.github.io/"), "z=1", "the other site stays")
D.clear()
eq(#D.sites(), 0, "deletes everything")

-- origin and Referer as in browsers
eq(D.origin("https://U@Ex.test:443/a"), "https://ex.test", "origin without default port")
eq(D.origin("http://ex.test:8080/a"), "http://ex.test:8080", "origin with port")
eq(D.referer("https://a.test/p?q#f", "https://a.test/x"), "https://a.test/p?q", "same origin: whole page")
eq(D.referer("https://a.test/p?q", "https://b.test/"), "https://a.test/", "other origin: only the origin")
eq(D.referer("https://a.test/p", "http://a.test/"), nil, "never from https to http")
-- a .local name is stored together with the computer that owns it
D = new()
eq(D.scope("http://zap.local/a?b", 4), "http://zap.local~4/a?b", "scoped by computer")
eq(D.scope("http://zap.local:81/", 4), "http://zap.local~4:81/", "scoped with port")
eq(D.scope("http://pc4/", 4), "http://pc4/", "pcN needs no scope")
eq(D.scope("https://example.local.test/", 4), "https://example.local.test/", "only .local")
local four, nine = D.scope("http://zap.local/", 4), D.scope("http://zap.local/", 9)
D.set(four, "tok=1; Max-Age=60", "http://zap.local/", false)
D.set(four, "dom=2; Domain=zap.local", "http://zap.local/", false)
eq(D.header(four, {from = "http://zap.local/"}), "tok=1; dom=2", "the owner gets its cookies, same site as the page")
eq(D.header(nine, {from = "http://zap.local/"}), nil, "a new owner of the name gets none")
D.store(D.origin(four))["local"].tok = "secret"
eq(D.store(D.origin(nine))["local"].tok, nil, "nor the localStorage")
D.save()
D = new()
eq(D.header(four), "tok=1", "kept on disk")
eq(D.store(D.origin(four))["local"].tok, "secret", "localStorage kept on disk")
eq(D.page():find("zap.local (pc4)", 1, true) ~= nil, true, "the data page says which computer")
assert(fails == 0, "failures " .. fails)
print("SITEDATA OK")
