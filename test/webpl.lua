-- webpl: VP8L identical to Pillow, pixel by pixel (hash of all pixels)
local dec = assert(loadfile("src/nexus/engine/webpl.lua"))()
local DIR = arg[1] or "test/webpl/"
local cases = {
  {"logo", 64, 40, 3644193004},
  {"pal2", 37, 23, 3408354582},
  {"pal4", 37, 23, 3617404999},
  {"pal16", 37, 23, 3802010288},
  {"pal256", 37, 23, 160193945},
  {"foto", 48, 32, 4020971638},
  {"grad", 80, 50, 3140667552},
}
if arg[2] then cases = assert(loadstring("return {" .. io.open(arg[2]):read("*a") .. "}"))() end
for _, c in ipairs(cases) do
  local name, W, H, want = c[1], c[2], c[3], c[4]
  local f = assert(io.open(DIR .. name .. ".webp", "rb"))
  local s = f:read("*a")
  f:close()
  local p = s:find("VP8L", 13, true)
  local a, b, x, y = s:byte(p + 4, p + 7)
  local len = a + b * 256 + x * 65536 + y * 16777216
  local ticks = 0
  -- with the header, and as in the ALPH channel, without its 5 bytes
  for _, raw in ipairs{false, true} do
    local w, h, px = dec(s, p + 8 + (raw and 5 or 0), len - (raw and 5 or 0), function() ticks = ticks + 1 end, raw, raw and W, raw and H)
    assert(w == W and h == H, name .. ": " .. tostring(w) .. " " .. tostring(h))
    assert(#px == W * H, name .. ": size")
    local hs = 0
    for i = 1, W * H do hs = (hs * 31 + px[i]) % 4294967296 end
    assert(hs == want, name .. (raw and " (no header)" or "") .. ": pixels differ")
  end
  assert(ticks > 0, name .. ": no tick")
  local w, e = dec(s, p + 8, 9, nil, false)
  assert(w == nil and type(e) == "string", name .. ": truncated gave no error")
end
local w, e = dec("xxxxxxxxxx", 1, 10)
assert(w == nil and type(e) == "string", "garbage gave no error")
-- corrupt data must not ask for 65536 code groups (it would overflow memory)
local acc, nb, out = 0, 0, {"/"}
local function put(v, k)
  acc = acc + v * 2 ^ nb
  nb = nb + k
  while nb >= 8 do out[#out + 1] = string.char(acc % 256) acc = math.floor(acc / 256) nb = nb - 8 end
end
put(3, 14) put(3, 14) put(0, 4) put(0, 1) put(0, 1) put(1, 1) put(0, 3) -- 4x4, meta-Huffman
put(0, 1) -- no cache; 5 one-symbol codes: the group comes out 65535
for _, v in ipairs{255, 255, 0, 0, 0} do put(1, 1) put(0, 1) put(1, 1) put(v, 8) end
put(0, 8)
local bomb = table.concat(out)
collectgarbage()
collectgarbage("stop")
local before = collectgarbage("count")
local w, e = dec(bomb, 1, #bomb)
assert(w == nil and type(e) == "string")
assert(collectgarbage("count") - before < 20000, "too much memory")
collectgarbage("restart")
-- alpha of a large VP8 (up to 2.5 million points, the VP8 limit) also decodes
acc, nb, out = 0, 0, {}
put(0, 3) -- no transform, no cache, no meta-Huffman
for _, v in ipairs{7, 0, 0, 0, 0} do put(1, 1) put(0, 1) put(1, 1) put(v, 8) end
put(0, 8)
local flat = table.concat(out)
local w, h, px = dec(flat, 1, #flat, nil, true, 1100, 1000)
assert(w == 1100 and #px == 1100000 and px[1100000] == 7 * 256, tostring(h))
print("WEBPL OK", #cases)
