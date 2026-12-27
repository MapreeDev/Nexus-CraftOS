-- players: who is in the game, through the nexus-relay running as a mod on the server; read only
--   list(), using() (who is at this computer's screen), near(r <= 32): list, or nil and the reason
--   ticket(serverId, challenge) on the client and redeem(ticket) on the server computer: who it is, no password
--   events: nexus_player_join, nexus_player_leave and nexus_player_using, with uuid and name
local api = nexus_players
local i18n = assert(loadfile((NEXUS_DIR or "/nexus") .. "/i18n.lua", nil, _ENV))((NEXUS_DIR or "/nexus"))
local function call(name, ...)
  if not api then return nil, i18n.t("players.need_relay_mod") end
  local r, why = api[name](...)
  return r, why and i18n.relay(why)
end
if api then api.watch() end
return {
  list = function() return call("list") end,
  using = function() return call("using") end,
  near = function(r) return call("near", tonumber(r) or 0) end,
  ticket = function(server, challenge) return call("ticket", tonumber(server) or -1, tostring(challenge or "")) end,
  redeem = function(ticket) return call("redeem", tostring(ticket)) end,
}
