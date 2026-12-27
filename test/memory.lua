-- memory budget of a built page: a computer of the game has little of it to spare
if jit then jit.off() end
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function used() collectgarbage() collectgarbage() return collectgarbage("count") end
local html = {"<style>li{display:flex;justify-content:space-between}</style><body><ul>"}
for i = 1, 500 do html[#html + 1] = "<li><a href=/x>link " .. i .. "</a> <span>text of row " .. i .. "</span></li>" end
local before = used()
local p = E.parse{html = table.concat(html) .. "</ul></body>", entities = function(s) return s end, load = function() return {} end}
local pg = E.render(p, {cols = 51, rows = 17})
local strip = E.strip(pg, 1, 25, function() end)
local kb = used() - before
assert(strip and kb < 6000, ("page of 500 rows takes %.0f KB"):format(kb))
print("MEMORY OK", math.floor(kb) .. " KB")
