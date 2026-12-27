-- roda test/js/cases/*.js e compara com o .out gerado pelo Node: luajit test/js/run.lua [nomes]
package.path = "./?.lua;" .. package.path
local ok, bit = pcall(require, "bit")
if ok and not bit32 then
  bit32 = {band = bit.band, bor = bit.bor, bxor = bit.bxor, bnot = bit.bnot, lshift = bit.lshift, rshift = bit.rshift, arshift = bit.arshift}
  for k, f in pairs(bit32) do bit32[k] = function(...) return f(...) % 4294967296 end end
end
table.unpack = table.unpack or unpack
if jit then jit.off() end
local DIR = "src/nexus/js"
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local names = {...}
if #names == 0 then
  for l in io.popen("ls test/js/cases/*.js"):lines() do names[#names + 1] = l:match("([^/]+)%.js$") end
end
local pass, fail = 0, 0
local function R_latin1(s) return (s:gsub("[\192-\255][\128-\191]*", function(u) local a, b = u:byte(1, 2) if (a == 194 or a == 195) and b and #u == 2 then return string.char((a - 192) * 64 + b - 128) end return "?" end)) end
for _, n in ipairs(names) do
  local out = {}
  local okk, err = pcall(function()
    local R = assert(loadfile(DIR .. "/init.lua"))(DIR)
    R.log = function(_, text) out[#out + 1] = text end
    R.tz = 0
    local clock = os.time() * 1000
    R.now = function() return clock end
    local okr, e = R.run(read("test/js/cases/" .. n .. ".js"), n .. ".js")
    if not okr then out[#out + 1] = "!! " .. tostring(e) end
    for _ = 1, 10000 do
      R.jobs()
      local w = R.nextTimer and R.nextTimer()
      if not w then break end
      clock = clock + w
      if R.runTimers then R.runTimers() end
    end
  end)
  if not okk then out[#out + 1] = "!! " .. tostring(err) end
  local got, want = table.concat(out, "\n") .. "\n", R_latin1(read("test/js/cases/" .. n .. ".out"))
  if got == want then pass = pass + 1 print("ok    " .. n)
  else
    fail = fail + 1
    local a, b = {}, {}
    for l in got:gmatch("([^\n]*)\n") do a[#a + 1] = l end
    for l in want:gmatch("([^\n]*)\n") do b[#b + 1] = l end
    for i = 1, math.max(#a, #b) do
      if a[i] ~= b[i] then print(("FALHA %s linha %d\n   got  %s\n   want %s"):format(n, i, tostring(a[i]):sub(1, 300), tostring(b[i]):sub(1, 200))) break end
    end
  end
end
print(("%d ok, %d falhas"):format(pass, fail))
