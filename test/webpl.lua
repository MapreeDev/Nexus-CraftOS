-- webpl: VP8L igual ao Pillow, pixel a pixel (hash de todos os pixels)
local dec = assert(loadfile("src/nexus/engine/webpl.lua"))()
local DIR = arg[1] or "test/webpl/"
local casos = {
  {"logo", 64, 40, 3644193004},
  {"pal2", 37, 23, 3408354582},
  {"pal4", 37, 23, 3617404999},
  {"pal16", 37, 23, 3802010288},
  {"pal256", 37, 23, 160193945},
  {"foto", 48, 32, 4020971638},
  {"grad", 80, 50, 3140667552},
}
if arg[2] then casos = assert(loadstring("return {" .. io.open(arg[2]):read("*a") .. "}"))() end
for _, c in ipairs(casos) do
  local name, W, H, want = c[1], c[2], c[3], c[4]
  local f = assert(io.open(DIR .. name .. ".webp", "rb"))
  local s = f:read("*a")
  f:close()
  local p = s:find("VP8L", 13, true)
  local a, b, x, y = s:byte(p + 4, p + 7)
  local len = a + b * 256 + x * 65536 + y * 16777216
  local ticks = 0
  -- com cabecalho e, como no canal ALPH, sem os 5 bytes dele
  for _, raw in ipairs{false, true} do
    local w, h, px = dec(s, p + 8 + (raw and 5 or 0), len - (raw and 5 or 0), function() ticks = ticks + 1 end, raw, raw and W, raw and H)
    assert(w == W and h == H, name .. ": " .. tostring(w) .. " " .. tostring(h))
    assert(#px == W * H, name .. ": tamanho")
    local hs = 0
    for i = 1, W * H do hs = (hs * 31 + px[i]) % 4294967296 end
    assert(hs == want, name .. (raw and " (sem cabecalho)" or "") .. ": pixels diferentes")
  end
  assert(ticks > 0, name .. ": sem tick")
  local w, e = dec(s, p + 8, 9, nil, false)
  assert(w == nil and type(e) == "string", name .. ": cortado nao deu erro")
end
local w, e = dec("xxxxxxxxxx", 1, 10)
assert(w == nil and type(e) == "string", "lixo nao deu erro")
-- corrompido nao pode pedir 65536 grupos de codigos (estouraria a memoria)
local acc, nb, out = 0, 0, {"/"}
local function put(v, k)
  acc = acc + v * 2 ^ nb
  nb = nb + k
  while nb >= 8 do out[#out + 1] = string.char(acc % 256) acc = math.floor(acc / 256) nb = nb - 8 end
end
put(3, 14) put(3, 14) put(0, 4) put(0, 1) put(0, 1) put(1, 1) put(0, 3) -- 4x4, meta-Huffman
put(0, 1) -- sem cache; 5 codigos de um simbolo: o grupo sai 65535
for _, v in ipairs{255, 255, 0, 0, 0} do put(1, 1) put(0, 1) put(1, 1) put(v, 8) end
put(0, 8)
local bomb = table.concat(out)
collectgarbage()
collectgarbage("stop")
local antes = collectgarbage("count")
local w, e = dec(bomb, 1, #bomb)
assert(w == nil and type(e) == "string")
assert(collectgarbage("count") - antes < 20000, "memoria demais")
collectgarbage("restart")
-- alfa de um VP8 grande (ate 2,5 milhoes de pontos, o limite do VP8) tambem decodifica
acc, nb, out = 0, 0, {}
put(0, 3) -- sem transformada, sem cache, sem meta-Huffman
for _, v in ipairs{7, 0, 0, 0, 0} do put(1, 1) put(0, 1) put(1, 1) put(v, 8) end
put(0, 8)
local liso = table.concat(out)
local w, h, px = dec(liso, 1, #liso, nil, true, 1100, 1000)
assert(w == 1100 and #px == 1100000 and px[1100000] == 7 * 256, tostring(h))
print("WEBPL OK", #casos)
