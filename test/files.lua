-- explorador de arquivos (sem navegador): lista, abre, mostra e toca do disco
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
b\"c\\", -- comentario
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
    assert(m == "rb", "o explorador so le: " .. tostring(m))
    local s = node(p)
    return {readAll = function() return s end, close = function() end}
  end,
}
textutils = {unserialize = function() error("falhou: o arquivo nao pode passar por load") end}
local queued = {}
os.queueEvent = function(...) queued[#queued + 1] = {...} end
-- o relay (tv.lua) do video do disco: sem mod, sem nexus.tv e sem o endereco padrao, nao ha
local lang = "pt"
settings = {get = function(name) if name == "nexus.lang" then return lang end end}
http = {get = function() return nil end}
local lf = loadfile
loadfile = function(p, ...) return lf((p:gsub("^/nexus", "src/nexus")), ...) end
local I = assert(lf("src/nexus/i18n.lua"))("src/nexus")
local F = assert(lf("src/nexus/files.lua"))(W, I.t)
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local function has(s, x, m) eq(s:find(x, 1, true) ~= nil, true, m .. ": falta " .. x .. " em " .. s) end

local root = F.page("local/arquivos")
has(root, "<title>Arquivos</title>", "titulo")
has(root, 'href="browser:file:disk"', "pasta")
has(root, 'href="browser:file:a.txt"', "arquivo")
has(root, "10 B", "tamanho")
eq(root:find('file:disk"') < root:find('file:a.txt"'), true, "pastas primeiro")
local d = F.page("local/arquivos/disk")
lang = "en"
has(F.page("local/arquivos"), "<title>Files</title>", "title in English")
has(F.page("local/arquivos/disk"), "image</small>", "kind in English")
lang = "pt"
has(d, 'href="browser:file:">', "voltar para a raiz")
has(d, 'href="browser:file:disk%2Fa%20b%26c.lua">a b&amp;c.lua', "nome escapado")
has(d, "imagem", "tipo")
has(d, "14.6 KB", "tamanho em KB")

-- o que o toque faz
eq(F.open("disk"), "local/arquivos/disk", "pasta")
eq(F.open(""), "local/arquivos", "raiz")
eq(F.open("disk%2Fpag.html"), "local/arquivo/disk%2Fpag.html", "pagina")
eq(F.open("a.txt"), "local/arquivo/a.txt", "texto")
local url, play = F.open("disk%2Fsom.dfpwm")
eq(url, nil, "audio toca")
eq(type(play), "table", "fonte de audio")

has(F.page("local/arquivo/a.txt"), "<pre>linha &lt;1>", "texto")
eq(F.page("local/arquivo/disk%2Fpag.html"), "<title>Oi</title>", "html abre como pagina")
local html, images = F.page("local/arquivo/disk%2Ffoto.png")
local src = html:match('<img src="([^"]+)"')
eq(src and images[src], "\137PNG", "imagem vai junto")
has(F.page("local/arquivo/disk%2Ff.mp4"), "nexus-relay.jar", "video sem relay avisa")
eq(F.open("disk%2Ff.mp4"), "local/arquivo/disk%2Ff.mp4", "video sem relay abre a pagina")
has(F.page("local/arquivo/disk%2Fbin"), "bin\225rio", "binario")
has(F.page("local/arquivo/nada"), "n\227o existe", "sumiu")

-- tocar do disco: os mesmos pedidos do relay, sem rede
local function ask(source, path)
  source.request(path)
  local e = table.remove(queued, 1)
  local p, status, body = source.read(e)
  eq(p, path, "caminho da resposta")
  return status, body
end
local function chunk(body)
  local nl = body:find("\n")
  local n = {}
  for x in body:sub(1, nl - 1):gmatch("%d+") do n[#n + 1] = tonumber(x) end
  return {n = n[1], fps = n[2], grp = n[3], al = n[4], size = n[5], data = body:sub(nl + 1)}
end
local _, open = ask(play, "/open?u=&s=4x2&t=0")
eq(open:match("^(%x+) (%d+) (%d+)\n"), "0", "sessao")
eq(select(2, open:match("^(%x+) (%d+) (%d+)\n")), "3", "15000 bytes = 2,5 s")
local _, b = ask(play, "/c/0/0")
local c = chunk(b)
eq(c.al, 12000, "2 s de som")
eq(c.n, 2 * c.fps, "quadros")
eq(#c.data, c.al + c.size, "tamanho do pedaco")
eq(c.size, math.ceil(c.n / c.grp) * 48 + c.n * 4 * 2 * 3, "blocos")
local _, b2 = ask(play, "/c/0/1")
eq(chunk(b2).al, 3000, "resto do som")
eq(chunk(b2).n < 2 * chunk(b2).fps, true, "ultimo pedaco curto")
eq((ask(play, "/c/0/2")), 410, "fim")
ask(play, "/open?u=&s=4x2&t=2")
eq(chunk(select(2, ask(play, "/c/0/0"))).al, 3000, "a partir de 2 s")

local _, anim = F.open("disk%2Fani.bimg")
local _, o = ask(anim, "/open?u=&s=4x3&t=0")
eq(select(2, o:match("^(%x+) (%d+) (%d+)\n")), "1", "2 quadros de meio segundo")
c = chunk(select(2, ask(anim, "/c/0/0")))
eq(c.fps .. " " .. c.n .. " " .. c.al, "2 2 0", "animacao")
local function frame(c, j) local p = math.floor(j / c.grp) * (48 + c.grp * 36) + 48 + (j % c.grp) * 36 return c.data:sub(p + 1, p + 36) end
-- 2x1 centrado numa tela 4x3: linha do meio, colunas 2 e 3
eq(frame(c, 0):sub(13, 24), " AB " .. "0000" .. "feef", "quadro 1: texto, frente, fundo")
eq(frame(c, 1):sub(13, 24), " C  " .. "0100" .. "ffff", "quadro 2: transparente vira fundo")
eq(c.data:sub(14 * 3 + 1, 14 * 3 + 3), "\18\52\86", "paleta do arquivo")

-- .bimg quebrado (veio de outro computador) nao chega ao player: abre como texto
local bad_url, bad = F.open("disk%2Fmau.bimg")
eq(bad, nil, "bimg quebrado: sem fonte")
eq(bad_url, "local/arquivo/disk%2Fmau.bimg", "bimg quebrado: abre o arquivo")

-- arquivo de outro jogador: nada dele e executado e o tamanho tem teto
local ran = false
_G.pwn = function() ran = true end
for i, evil in ipairs{"{{{'a','0','f'}}, x = pwn()}", "{(function() while true do end end)()}", "pwn()",
  "{{{'a','0','f'}}} while true do end", "{{{'a' .. 'b','0','f'}}}", "{{{string.rep,'0','f'}}}",
  "{{{'a','0','f'}, duration = 'x'}, {{'a','0','f'}}}", "{{{'a','0','f'}, duration = -1}, {{'a','0','f'}}}",
  string.rep("{", 100000), "{{{'a','0','f'}}, " .. string.rep("1,", 300000) .. "}", "{{{'" .. string.rep("a", 1100000) .. "','0','f'}}}",
  "{{{'sem fim", "{{{'a','0','f'}}", "{[{}] = 1}", ""} do
  disk.disk["mau.bimg"] = evil
  local u, src = F.open("disk%2Fmau.bimg")
  eq(src, nil, "bimg hostil " .. i .. " sem fonte")
  eq(u, "local/arquivo/disk%2Fmau.bimg", "bimg hostil " .. i)
end
eq(ran, false, "nada foi executado")

local _, still = F.open("disk%2Fdesenho.nfp")
ask(still, "/open?u=&s=4x4&t=0")
c = chunk(select(2, ask(still, "/c/0/0")))
eq(c.data:sub(49, 52), "    ", "texto vazio")
eq(c.data:sub(48 + 1 * 12 + 9, 48 + 2 * 12), "efef", "linha 1 do desenho")
eq(still.request ~= nil, true, "nfp")

-- video do disco com relay: vai em pedacos e depois toca como o de um site
local asked = {}
nexus_relay = {request = function(path, body) asked[#asked + 1] = {path = path, body = body} return #asked end}
local movie = {}
for i = 1, 150000 do movie[i] = string.char(i % 251) end
disk.disk["filme.mp4"] = table.concat(movie)
local url, video = F.open("disk%2Ffilme.mp4")
eq(url, nil, "video toca")
eq(#asked, 0, "nada antes do player pedir")
local function reply(status, body) return video.read({"nexus_relay_response", #asked, status, body}) end
video.request("/open?u=&s=4x2&t=0")
eq(asked[1].path, "/up?size=150000", "pede o envio")
eq(reply(200, "abcdef012345"), nil, "o envio e com o explorador")
eq(asked[2].path, "/up/abcdef012345?at=0", "primeiro pedaco")
eq(reply(200, "ok"), nil, "pedaco 1")
eq(reply(200, "ok"), nil, "pedaco 2")
eq(asked[4].path, "/up/abcdef012345?at=131072", "ultimo pedaco")
eq(asked[2].body .. asked[3].body .. asked[4].body, disk.disk["filme.mp4"], "os bytes chegaram inteiros")
eq(#asked[2].body, 65536, "tamanho do pedaco")
reply(200, "ok")
eq(asked[5].path, "/open?f=abcdef012345&s=4x2&t=0", "abre o enviado")
local p, status, body = reply(200, "aaaa 2 2\nv\195\173deo")
eq(p, "/open?u=&s=4x2&t=0", "o player recebe a resposta do que pediu")
eq(body, "aaaa 2 2\nfilme.mp4", "titulo e o nome do arquivo")
video.request("/c/aaaa/0")
eq(select(3, reply(200, "pedaco")), "pedaco", "o resto passa direto")
-- avancar nao manda de novo
video.request("/open?u=&s=4x2&t=1")
eq(asked[7].path, "/open?f=abcdef012345&s=4x2&t=1", "avancar")
-- o relay ja tinha jogado fora: manda de novo, uma vez
eq(reply(404, "o envio do v\195\173deo venceu"), nil, "venceu")
eq(asked[8].path, "/up?size=150000", "manda de novo")
video.request("/open?u=&s=4x2&t=2") -- outro avanco no meio do envio: vale o ultimo
eq(#asked, 8, "um envio so")
reply(200, "bbbbbbbbbbbb") reply(200, "ok") reply(200, "ok") reply(200, "ok")
eq(asked[#asked].path, "/open?f=bbbbbbbbbbbb&s=4x2&t=2", "abre no ponto pedido por ultimo")
p, status = reply(404, "venceu")
eq(status, 404, "venceu de novo sem ter aberto: erro, sem laco")
eq(asked[#asked].path:sub(1, 6), "/open?", "nao mandou outra vez")
-- relay antigo nao tem /up
local _, old = F.open("disk%2Ffilme.mp4")
old.request("/open?u=&s=4x2&t=0")
p, status, body = old.read({"nexus_relay_response", #asked, 404, "nada aqui"})
eq(p, "/open?u=&s=4x2&t=0", "erro vai ao player")
eq(status, 404, "status")
has(body, "atualize o nexus-relay.jar", "relay antigo")
-- grande demais
local size = fs.getSize
fs.getSize = function(path) return path:find("filme") and 9 * 1048576 or size(path) end
eq((F.open("disk%2Ffilme.mp4")), "local/arquivo/disk%2Ffilme.mp4", "grande demais nao envia")
has(F.page("local/arquivo/disk%2Ffilme.mp4"), "8 MB", "diz o teto")

print(fails == 0 and "FILES OK" or ("FILES " .. fails .. " falhas"))
