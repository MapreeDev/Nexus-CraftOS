-- a click may run a function for the first time while the page is still compiling another one of the same script
_ENV = _ENV or _G
if jit then jit.off() end
bit32 = bit32 or bit
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
R.budget = 1e9
local EVENTS = 40 -- one at each pause: some fall while tokens are read, others while they become a tree
local lines, want = {}, 0
for i = 1, 3000 do lines[i] = "x = x + " .. i % 7 .. ";" want = want + i % 7 end
local src = {"/* " .. ("-"):rep(70000) .. " */ function load(){ var x = 0; " .. table.concat(lines) .. " return x }; globalThis.load = load"}
for i = 1, EVENTS do src[#src + 1] = "globalThis.on" .. i .. " = function(){ var y = " .. i .. "; " .. ("y = y + 1; "):rep(30) .. " return y }" end
assert(R.run(table.concat(src, "\n"), "page"))
local inside, times = false, 0
R.tick = function()
  if inside or times >= EVENTS then return end
  inside, times = true, times + 1
  local ok, v = R.run("on" .. times .. "()", "event" .. times)
  assert(ok and v == times + 30, "event: " .. tostring(v))
  inside = false
end
local ok, v = R.run("load()", "call")
assert(ok and v == want, "failed: " .. (ok and tostring(v) or R.errtext(v)))
assert(times == EVENTS, "the compilation yielded only " .. times .. " times")
print("REENTER OK")
