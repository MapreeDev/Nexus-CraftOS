-- lossy WebP: compares with the Pillow decode (.ppm) by mean error
dofile("test/env.lua")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function diff(im, name)
  local w, h, data = read("test/webp/" .. name .. ".ppm"):match("^P6%s+(%d+)%s+(%d+)%s+255%s(.*)$")
  assert(im.w == tonumber(w) and im.h == tonumber(h), im.w .. "x" .. im.h)
  local sum = 0
  for q = 1, im.w * im.h do
    local r, g, b = data:byte(q * 3 - 2, q * 3)
    local v = im.px[q]
    sum = sum + math.abs(math.floor(v / 65536) - r) + math.abs(math.floor(v / 256) % 256 - g) + math.abs(v % 256 - b)
  end
  return sum / (im.w * im.h * 3)
end
local a, q = read("test/webp/a.webp"), read("test/webp/q.webp")
assert(E.I.kind(a) == "webp")
local im = assert(E.decode(a, 0, 0, 50, 37))
assert(im.nw == 100 and im.nh == 75 and im.w == 50 and not im.a)
local d = diff(im, "a") assert(d < 6, "a " .. d)
local ticks = 0
im = assert(E.decode(q, 0, 0, 16, 12, 0, function() ticks = ticks + 1 end))
assert(im.nw == 64 and ticks > 0)
d = diff(im, "q") assert(d < 6, "q " .. d)

local function le(n, k) local t = {} for i = 1, k do t[i] = string.char(n % 256) n = math.floor(n / 256) end return table.concat(t) end
local function chunk(id, s) return id .. le(#s, 4) .. s .. (#s % 2 == 1 and "\0" or "") end
local function riff(s) return chunk("RIFF", "WEBP" .. s) end
-- ALPH without compression, horizontal filter: the 1st column adds the one above
local al = {}
for y = 0, 47 do al[#al + 1] = string.char(y == 0 and 0 or 4) .. string.rep("\0", 31) .. "\255" .. string.rep("\0", 31) end
al[1] = "\0" .. al[1]:sub(2)
local x = chunk("VP8X", string.rep("\0", 10)) .. chunk("ALPH", "\4" .. table.concat(al)) .. q:sub(13)
im = assert(E.decode(riff(x)))
assert(im.a, "no alpha")
assert(im.a[1] == 0 and math.abs(im.a[64] - 255 / 255) < 0.02 and math.abs(im.a[47 * 64 + 1] - 188 / 255) < 0.001, im.a[47 * 64 + 1])
-- animated: first frame
local anim = riff(chunk("VP8X", string.rep("\0", 10)) .. chunk("ANIM", string.rep("\0", 6)) .. chunk("ANMF", string.rep("\0", 16) .. q:sub(13)) .. chunk("ANMF", string.rep("\0", 16) .. a:sub(13)))
assert(assert(E.decode(anim)).nw == 64)
-- broken does not crash
assert(not E.decode(riff("")))
assert(not E.decode(q:sub(1, 24)))
-- any damaged byte becomes an error or an image, never an exception
for _, f in ipairs{q, a} do
  for p = 21, #f, 3 do
    local ok, e = pcall(E.decode, f:sub(1, p - 1) .. "\255\255\255" .. f:sub(p + 3))
    assert(ok, "byte " .. p .. ": " .. tostring(e))
  end
end
print("WEBP OK")
