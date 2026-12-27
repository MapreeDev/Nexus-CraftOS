-- function with a name that calls itself, with another variable of the same name outside (minified react.dev code)
_ENV = _ENV or _G
if not bit32 then local b = require("bit") bit32 = {} for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = function(...) return b[k](...) % 4294967296 end end end
local R = assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js")
R.tick = function() end
local big = ("t+1;"):rep(200) -- big body: compiled only on the first call
for _, outer in ipairs{"", big} do for _, inner in ipairs{"", big} do
  for name, src in pairs{
    expr = "(function(e,t){" .. outer .. "let r=function e(t,r){" .. inner .. "for(let l of [1]){let s=t<=0?r:e(t-1,r+1);return s}}(e,t);return r+(()=>e)()*0})(3,4)",
    decl = "(function(){" .. outer:gsub("t", "1") .. "function e(t,r){" .. inner .. "return t<=0?r:e(t-1,r+1)}return e(3,4)})()",
    swap = "(function(){" .. outer:gsub("t", "1") .. "function e(t){" .. inner .. "e=()=>7;return t}return e(1)&&e()})()",
  } do
    local ok, v = R.run(src, name)
    assert(ok and v == 7, name .. " " .. #outer .. "/" .. #inner .. ": " .. tostring(v))
  end
end end
print("NAMED OK")
