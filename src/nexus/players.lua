-- players: quem está no jogo, pelo nexus-relay rodando como mod no servidor; só leitura
--   list(), using() (quem está com a tela deste computador), near(r <= 32): lista, ou nil e o motivo
--   eventos: nexus_player_join, nexus_player_leave e nexus_player_using, com uuid e nome
local api = nexus_players
local function call(name, ...)
  if not api then return nil, "jogadores precisam do nexus-relay como mod no servidor" end
  return api[name](...)
end
if api then api.watch() end
return {
  list = function() return call("list") end,
  using = function() return call("using") end,
  near = function(r) return call("near", tonumber(r) or 0) end,
}
