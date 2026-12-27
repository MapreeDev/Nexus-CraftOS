-- src/nexus/players.lua: o global nexus_players do mod
local say = print
local function check(ok, what) if not ok then error("falhou: " .. tostring(what), 2) end end
local function load() return assert(loadfile("src/nexus/players.lua"))() end

-- sem o mod (relay solto ou ausente)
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
p = load()
check(calls[1] == "watch", "carregar tem de pedir os eventos")
check(p.list()[1].name == "ana", "list")
local r, why = p.using()
check(r == nil and why == "desligado", "motivo do servidor")
check(#p.near(8) == 0 and calls[2] == "near 8", "near")
p.near()
check(calls[3] == "near 0", "near sem raio: o servidor recusa")
say("OK")
