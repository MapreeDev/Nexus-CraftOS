package = package or {path = ""}
-- intl.js and compat.js compared with Node's output (.out), in Latin-1 with the Windows-1252 euro
package.path = "./?.lua;" .. package.path
local ok, bit = pcall(require, "bit")
if ok then
  bit32 = bit32 or {}
  for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = bit32[k] or function(...) return bit[k](...) % 4294967296 end end
end
table.unpack = table.unpack or unpack
if jit then jit.off() end
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local function cp(n) return n == 8364 and "\128" or n == 8239 and " " or "?" end
local lines = 0
for _, name in ipairs{"intl", "compat"} do
local want = read("test/js/" .. name .. ".out"):gsub("[\192-\255][\128-\191]*", function(u)
  local n = u:byte() % (#u == 2 and 32 or 16)
  for i = 2, #u do n = n * 64 + u:byte(i) % 64 end
  return n < 256 and string.char(n) or cp(n)
end)
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js", cp)
local out = {}
R.log = function(_, t) out[#out + 1] = t end
R.tz = -180
local ran, e = R.run(read("test/js/" .. name .. ".js"), name .. ".js")
if not ran then out[#out + 1] = "!! " .. tostring(e) end
local bad, i = 0, 0
for line in want:gmatch("([^\n]*)\n") do
  i = i + 1
  if out[i] ~= line then bad = bad + 1 print("failed line " .. i .. "\n  node  " .. line .. "\n  engine " .. tostring(out[i])) if bad > 12 then break end end
end
assert(bad == 0, name .. " differs from Node")
  lines = lines + i
end
print("INTL OK " .. lines .. " linhas")
