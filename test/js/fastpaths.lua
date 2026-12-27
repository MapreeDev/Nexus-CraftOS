-- the differential cases that guard the engine fast paths, as part of test/run.sh
local lines, real = {}, print
print = function(s) lines[#lines + 1] = tostring(s) end
assert(loadfile("test/js/run.lua"))("forin", "await", "regex", "typed", "inference", "stack")
print = real
local out = table.concat(lines, "\n")
if not out:find("6 ok, 0 failures", 1, true) then error(out, 0) end
print("FASTPATHS OK")
