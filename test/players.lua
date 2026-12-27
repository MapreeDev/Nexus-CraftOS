-- src/nexus/players.lua: the nexus_players global of the mod
dofile("test/env.lua")
local say = print
local function check(ok, what) if not ok then error("failed: " .. tostring(what), 2) end end
local function load() return assert(loadfile("src/nexus/players.lua"))() end

-- without the mod (loose or missing relay)
local p = load()
for _, f in ipairs{p.list, p.using, function() return p.near(8) end} do
  local r, why = f()
  check(r == nil and why:find("nexus%-relay") and not why:find("\n"), why)
end

local calls = {}
nexus_players = {
  watch = function() calls[#calls + 1] = "watch" end,
  list = function() return {{uuid = "u", name = "ana"}} end,
  using = function() return nil, "desligado" end,
  near = function(r) calls[#calls + 1] = "near " .. r return {} end,
}
nexus_players.ticket = function(id, challenge)
  calls[#calls + 1] = ("ticket %s %s %s"):format(type(id), id, challenge)
  return "abc"
end
nexus_players.redeem = function(t)
  if t == "abc" then return {uuid = "u", name = "ana", from = 10, challenge = "d"} end
  return nil, "bilhete inv\225lido ou vencido"
end
p = load()
check(calls[1] == "watch", "loading must ask for the events")
check(p.list()[1].name == "ana", "list")
local r, why = p.using()
check(r == nil and why == "desligado", "server reason")
check(#p.near(8) == 0 and calls[2] == "near 8", "near")
p.near()
check(calls[3] == "near 0", "near without radius: the server refuses")
check(p.ticket(20, "d") == "abc" and calls[4] == "ticket number 20 d", calls[4])
p.ticket()
check(calls[5] == "ticket number -1 ", "without arguments the server refuses: " .. calls[5])
check(p.redeem("abc").from == 10, "redeem")
r, why = p.redeem()
check(r == nil and why:find("bilhete"), why)
nexus_players = nil
r, why = load().ticket(1, "d")
check(r == nil and why:find("nexus%-relay"), why)
say("OK")
