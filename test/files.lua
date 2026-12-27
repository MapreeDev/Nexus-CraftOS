-- file explorer (no browser): lists, opens, shows and plays from disk
dofile("test/env.lua")
local W = dofile("src/nexus/webnet.lua")
local disk = {["a.txt"] = "linha <1>\n", ["z"] = {}, ["disk"] = {["foto.png"] = "\137PNG", ["som.dfpwm"] = string.rep("x", 15000),
  ["ani.bimg"] = [==[{
  {
    {
      "AB",
      "00",
      "ee",
    },
  },
  {
    { 'C\32', "\049 ", " f", },
  },
  version = "1.0.0",
  animated = true,
  secondsPerFrame = 0.5,
  palette = {
    [ 14 ] = {
      1193046,
    },
  },
  [ "nota" ] = [[
texto "longo" }]], n = { -1.5e2, 0x10, false, nil, {}, }, s = "a\
b\"c\\", -- comment
}]==], ["desenho.nfp"] = "e e\n 1\n", ["pag.html"] = "<title>Oi</title>", ["f.mp4"] = "mp4", ["mau.bimg"] = "{{{1,'0','f'}}}", ["bin"] = "a\0b", ["a b&c.lua"] = "return 1"}}
local function node(p)
  local n = disk
  for part in p:gmatch("[^/]+") do if type(n) ~= "table" then return nil end n = n[part] end
  return n
end
fs = {
  list = function(p) local out = {} for k in pairs(node(p)) do out[#out + 1] = k end return out end,
  isDir = function(p) return type(node(p)) == "table" end,
  exists = function(p) return node(p) ~= nil end,
  getSize = function(p) local n = node(p) return type(n) == "string" and #n or 0 end,
  open = function(p, m)
    assert(m == "rb", "the explorer only reads: " .. tostring(m))
    local s = node(p)
    return {readAll = function() return s end, close = function() end}
  end,
}
textutils = {unserialize = function() error("failed: the file cannot go through load") end}
local queued = {}
os.queueEvent = function(...) queued[#queued + 1] = {...} end
-- the relay (tv.lua) for the disk video: no mod, no nexus.tv and no default address, so there is none
local lang = "pt"
settings = {get = function(name) if name == "nexus.lang" then return lang end end}
http = {get = function() return nil end}
local lf = loadfile
loadfile = function(p, ...) return lf((p:gsub("^/nexus", "src/nexus")), ...) end
local I = assert(lf("src/nexus/i18n.lua"))("src/nexus")
local F = assert(lf("src/nexus/files.lua"))(W, I.t)
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FAILED " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local function has(s, x, m) eq(s:find(x, 1, true) ~= nil, true, m .. ": missing " .. x .. " in " .. s) end

local root = F.page("local/arquivos")
has(root, "<title>Arquivos</title>", "title")
has(root, 'href="browser:file:disk"', "folder")
has(root, 'href="browser:file:a.txt"', "file")
has(root, "10 B", "size")
eq(root:find('file:disk"') < root:find('file:a.txt"'), true, "folders first")
local d = F.page("local/arquivos/disk")
lang = "en"
has(F.page("local/arquivos"), "<title>Files</title>", "title in English")
has(F.page("local/arquivos/disk"), "image</small>", "kind in English")
lang = "pt"
has(d, 'href="browser:file:">', "back to root")
has(d, 'href="browser:file:disk%2Fa%20b%26c.lua">a b&amp;c.lua', "name escaped")
has(d, "imagem", "type")
has(d, "14.6 KB", "size in KB")

-- what a touch does
eq(F.open("disk"), "local/arquivos/disk", "folder")
eq(F.open(""), "local/arquivos", "root")
eq(F.open("disk%2Fpag.html"), "local/arquivo/disk%2Fpag.html", "page")
eq(F.open("a.txt"), "local/arquivo/a.txt", "text")
local url, play = F.open("disk%2Fsom.dfpwm")
eq(url, nil, "audio plays")
eq(type(play), "table", "audio source")

has(F.page("local/arquivo/a.txt"), "<pre>linha &lt;1>", "text")
eq(F.page("local/arquivo/disk%2Fpag.html"), "<title>Oi</title>", "html opens as page")
local html, images = F.page("local/arquivo/disk%2Ffoto.png")
local src = html:match('<img src="([^"]+)"')
eq(src and images[src], "\137PNG", "image comes along")
has(F.page("local/arquivo/disk%2Ff.mp4"), "nexus-relay.jar", "video without relay warns")
eq(F.open("disk%2Ff.mp4"), "local/arquivo/disk%2Ff.mp4", "video without relay opens the page")
has(F.page("local/arquivo/disk%2Fbin"), "bin\225rio", "binary")
has(F.page("local/arquivo/nada"), "n\227o existe", "gone")

-- playing from disk: the same requests as the relay, no network
local function ask(source, path)
  source.request(path)
  local e = table.remove(queued, 1)
  local p, status, body = source.read(e)
  eq(p, path, "response path")
  return status, body
end
local function chunk(body)
  local nl = body:find("\n")
  local n = {}
  for x in body:sub(1, nl - 1):gmatch("%d+") do n[#n + 1] = tonumber(x) end
  return {n = n[1], fps = n[2], grp = n[3], al = n[4], size = n[5], data = body:sub(nl + 1)}
end
local _, open = ask(play, "/open?u=&s=4x2&t=0")
eq(open:match("^(%x+) (%d+) (%d+)\n"), "0", "session")
eq(select(2, open:match("^(%x+) (%d+) (%d+)\n")), "3", "15000 bytes = 2.5 s")
local _, b = ask(play, "/c/0/0")
local c = chunk(b)
eq(c.al, 12000, "2 s of sound")
eq(c.n, 2 * c.fps, "frames")
eq(#c.data, c.al + c.size, "chunk size")
eq(c.size, math.ceil(c.n / c.grp) * 48 + c.n * 4 * 2 * 3, "blocks")
local _, b2 = ask(play, "/c/0/1")
eq(chunk(b2).al, 3000, "rest of the sound")
eq(chunk(b2).n < 2 * chunk(b2).fps, true, "last chunk short")
eq((ask(play, "/c/0/2")), 410, "end")
ask(play, "/open?u=&s=4x2&t=2")
eq(chunk(select(2, ask(play, "/c/0/0"))).al, 3000, "from 2 s")

local _, anim = F.open("disk%2Fani.bimg")
local _, o = ask(anim, "/open?u=&s=4x3&t=0")
eq(select(2, o:match("^(%x+) (%d+) (%d+)\n")), "1", "2 frames of half a second")
c = chunk(select(2, ask(anim, "/c/0/0")))
eq(c.fps .. " " .. c.n .. " " .. c.al, "2 2 0", "animation")
local function frame(c, j) local p = math.floor(j / c.grp) * (48 + c.grp * 36) + 48 + (j % c.grp) * 36 return c.data:sub(p + 1, p + 36) end
-- 2x1 centred on a 4x3 screen: middle row, columns 2 and 3
eq(frame(c, 0):sub(13, 24), " AB " .. "0000" .. "feef", "frame 1: text, foreground, background")
eq(frame(c, 1):sub(13, 24), " C  " .. "0100" .. "ffff", "frame 2: transparent becomes background")
eq(c.data:sub(14 * 3 + 1, 14 * 3 + 3), "\18\52\86", "palette from the file")

-- a broken .bimg (from another computer) does not reach the player: it opens as text
local bad_url, bad = F.open("disk%2Fmau.bimg")
eq(bad, nil, "broken bimg: no source")
eq(bad_url, "local/arquivo/disk%2Fmau.bimg", "broken bimg: opens the file")

-- file from another player: none of it runs and the size has a cap
local ran = false
_G.pwn = function() ran = true end
for i, evil in ipairs{"{{{'a','0','f'}}, x = pwn()}", "{(function() while true do end end)()}", "pwn()",
  "{{{'a','0','f'}}} while true do end", "{{{'a' .. 'b','0','f'}}}", "{{{string.rep,'0','f'}}}",
  "{{{'a','0','f'}, duration = 'x'}, {{'a','0','f'}}}", "{{{'a','0','f'}, duration = -1}, {{'a','0','f'}}}",
  string.rep("{", 100000), "{{{'a','0','f'}}, " .. string.rep("1,", 300000) .. "}", "{{{'" .. string.rep("a", 1100000) .. "','0','f'}}}",
  "{{{'sem fim", "{{{'a','0','f'}}", "{[{}] = 1}", ""} do
  disk.disk["mau.bimg"] = evil
  local u, src = F.open("disk%2Fmau.bimg")
  eq(src, nil, "hostile bimg " .. i .. " no source")
  eq(u, "local/arquivo/disk%2Fmau.bimg", "bimg hostil " .. i)
end
eq(ran, false, "nothing was run")

local _, still = F.open("disk%2Fdesenho.nfp")
ask(still, "/open?u=&s=4x4&t=0")
c = chunk(select(2, ask(still, "/c/0/0")))
eq(c.data:sub(49, 52), "    ", "empty text")
eq(c.data:sub(48 + 1 * 12 + 9, 48 + 2 * 12), "efef", "line 1 of the drawing")
eq(still.request ~= nil, true, "nfp")

-- disk video with relay: sent in chunks, then plays like a site's video
local asked = {}
nexus_relay = {request = function(path, body) asked[#asked + 1] = {path = path, body = body} return #asked end}
local movie = {}
for i = 1, 150000 do movie[i] = string.char(i % 251) end
disk.disk["filme.mp4"] = table.concat(movie)
local needed
local none, no_source, why = F.open("disk%2Ffilme.mp4", function(part) needed = part return "no network" end)
eq(needed, "video", "the player is a part: asked for before it opens")
eq(none == nil and no_source == nil and why, "no network", "says why the player did not come")
local url, video = F.open("disk%2Ffilme.mp4", function() end)
eq(url, nil, "video plays")
eq(#asked, 0, "nothing before the player asks")
local function reply(status, body) return video.read({"nexus_relay_response", #asked, status, body}) end
video.request("/open?u=&s=4x2&t=0")
eq(asked[1].path, "/up?size=150000", "asks for the upload")
eq(reply(200, "abcdef012345"), nil, "the upload is with the explorer")
eq(asked[2].path, "/up/abcdef012345?at=0", "first chunk")
eq(reply(200, "ok"), nil, "chunk 1")
eq(reply(200, "ok"), nil, "chunk 2")
eq(asked[4].path, "/up/abcdef012345?at=131072", "last chunk")
eq(asked[2].body .. asked[3].body .. asked[4].body, disk.disk["filme.mp4"], "all bytes arrived")
eq(#asked[2].body, 65536, "chunk size")
reply(200, "ok")
eq(asked[5].path, "/open?f=abcdef012345&s=4x2&t=0", "opens the upload")
local p, status, body = reply(200, "aaaa 2 2\nv\195\173deo")
eq(p, "/open?u=&s=4x2&t=0", "the player gets the answer to what it asked")
eq(body, "aaaa 2 2\nfilme.mp4", "title and the file name")
video.request("/c/aaaa/0")
eq(select(3, reply(200, "pedaco")), "pedaco", "the rest passes through")
-- seeking does not send again
video.request("/open?u=&s=4x2&t=1")
eq(asked[7].path, "/open?f=abcdef012345&s=4x2&t=1", "seek")
-- the relay already dropped it: sends again, once
eq(reply(404, "o envio do v\195\173deo venceu"), nil, "expired")
eq(asked[8].path, "/up?size=150000", "sends again")
video.request("/open?u=&s=4x2&t=2") -- another seek during the upload: the last one counts
eq(#asked, 8, "one upload only")
reply(200, "bbbbbbbbbbbb") reply(200, "ok") reply(200, "ok") reply(200, "ok")
eq(asked[#asked].path, "/open?f=bbbbbbbbbbbb&s=4x2&t=2", "opens at the last point asked")
p, status = reply(404, "venceu")
eq(status, 404, "expired again without opening: error, no loop")
eq(asked[#asked].path:sub(1, 6), "/open?", "did not send again")
-- old relay has no /up
local _, old = F.open("disk%2Ffilme.mp4")
old.request("/open?u=&s=4x2&t=0")
p, status, body = old.read({"nexus_relay_response", #asked, 404, "nada aqui"})
eq(p, "/open?u=&s=4x2&t=0", "error goes to the player")
eq(status, 404, "status")
has(body, "atualize o nexus-relay.jar", "old relay")
-- too big
local size = fs.getSize
fs.getSize = function(path) return path:find("filme") and 9 * 1048576 or size(path) end
eq((F.open("disk%2Ffilme.mp4")), "local/arquivo/disk%2Ffilme.mp4", "too big is not sent")
has(F.page("local/arquivo/disk%2Ffilme.mp4"), "8 MB", "says the cap")

print(fails == 0 and "FILES OK" or ("FILES " .. fails .. " failures"))
