-- roda test/node/cases/*.js (e *.mjs) num computador simulado; os .out foram gerados pelo Node 22
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local function latin1(s) return (s:gsub("[\192-\255][\128-\191]*", function(u) local a, b = u:byte(1, 2) if (a == 194 or a == 195) and b and #u == 2 then return string.char((a - 192) * 64 + b - 128) end return "?" end)) end
local files, names = {}, {}
for p in io.popen("cd test/node/cases && find . -type f | sed 's|^\\./||' | LC_ALL=C sort"):lines() do
  files["/case/" .. p] = read("test/node/cases/" .. p)
  local n = p:match("^([^/]+)%.m?js$")
  if n then names[#names + 1] = {n, p} end
end
local only = arg[1]
for _, c in ipairs(names) do
  if not only or c[1] == only then
    local copy = {}
    for k, v in pairs(files) do copy[k] = v end
    local W = S.world()
    local C = W.computer(1, {files = copy})
    C.node("/case/" .. c[2])
    local ok, err = pcall(W.run)
    local got = C.text() .. (ok and "" or "!! " .. tostring(err))
    S.eq(got, latin1(read("test/node/cases/" .. c[1] .. ".out")), c[1])
    S.eq(C.alive(), false, c[1] .. " terminou")
  end
end
S.done("BUILTINS")
