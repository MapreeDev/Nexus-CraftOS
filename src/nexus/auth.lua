-- HMAC-SHA256 em Lua (bit32), para conferir as mensagens da rede do jogo (net.lua)
local band, bxor, bnot, shr, ror = bit32.band, bit32.bxor, bit32.bnot, bit32.rshift, bit32.rrotate
local byte, char, floor = string.byte, string.char, math.floor
local K = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2}
local M = {}

local function word(n) return char(floor(n / 16777216) % 256, floor(n / 65536) % 256, floor(n / 256) % 256, n % 256) end

-- resumo em 32 bytes; tick() a cada bloco de 4 KB deixa quem chama ceder
function M.sha256(s)
  local h1, h2, h3, h4, h5, h6, h7, h8 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  local len = #s
  s = s .. "\128" .. ("\0"):rep((55 - len) % 64) .. word(floor(len / 536870912)) .. word(len * 8 % 4294967296)
  local w = {}
  for at = 1, #s, 64 do
    for i = 1, 16 do
      local a, b, c, d = byte(s, at + i * 4 - 4, at + i * 4 - 1)
      w[i] = a * 16777216 + b * 65536 + c * 256 + d
    end
    for i = 17, 64 do
      local x, y = w[i - 15], w[i - 2]
      w[i] = (w[i - 16] + w[i - 7] + bxor(ror(x, 7), ror(x, 18), shr(x, 3)) + bxor(ror(y, 17), ror(y, 19), shr(y, 10))) % 4294967296
    end
    local a, b, c, d, e, f, g, h = h1, h2, h3, h4, h5, h6, h7, h8
    for i = 1, 64 do
      local t1 = h + bxor(ror(e, 6), ror(e, 11), ror(e, 25)) + bxor(band(e, f), band(bnot(e), g)) + K[i] + w[i]
      local t2 = bxor(ror(a, 2), ror(a, 13), ror(a, 22)) + bxor(band(a, b), band(a, c), band(b, c))
      h, g, f, e, d, c, b, a = g, f, e, (d + t1) % 4294967296, c, b, a, (t1 + t2) % 4294967296
    end
    h1, h2, h3, h4 = (h1 + a) % 4294967296, (h2 + b) % 4294967296, (h3 + c) % 4294967296, (h4 + d) % 4294967296
    h5, h6, h7, h8 = (h5 + e) % 4294967296, (h6 + f) % 4294967296, (h7 + g) % 4294967296, (h8 + h) % 4294967296
  end
  return word(h1) .. word(h2) .. word(h3) .. word(h4) .. word(h5) .. word(h6) .. word(h7) .. word(h8)
end

function M.hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end

local function pad(key, v) return (key:gsub(".", function(c) return char(bxor(c:byte(), v)) end)) end
-- HMAC-SHA256 em hex (RFC 2104)
function M.hmac(key, data)
  if #key > 64 then key = M.sha256(key) end
  key = key .. ("\0"):rep(64 - #key)
  return M.hex(M.sha256(pad(key, 0x5c) .. M.sha256(pad(key, 0x36) .. data)))
end

-- a mensagem em um texto sem ambiguidade (tipo, tamanho, valor); nil se nao for dado simples ou for grande
local function canon(v, depth, out, size)
  local t = type(v)
  if t == "table" then
    if depth > 2 then return nil end
    local keys = {}
    for k in pairs(v) do
      if type(k) ~= "string" then return nil end
      if not (depth == 0 and k == "mac") then keys[#keys + 1] = k end
    end
    table.sort(keys)
    out[#out + 1] = "{"
    for _, k in ipairs(keys) do
      size = canon(k, depth + 1, out, size)
      size = size and canon(v[k], depth + 1, out, size)
      if not size then return nil end
    end
    out[#out + 1] = "}"
    return size
  end
  if not (t == "string" or t == "number" or t == "boolean") then return nil end
  local s = tostring(v)
  size = size + #s
  if size > 65536 or #out > 400 then return nil end
  out[#out + 1] = t:sub(1, 1) .. #s .. ":" .. s
  return size
end
-- MAC de msg (sem o campo mac), presa a quem manda e a quem recebe
function M.seal(key, from, to, msg)
  local out = {from .. ">" .. to}
  return canon(msg, 0, out, 0) and M.hmac(key, table.concat(out)) or nil
end

return M
