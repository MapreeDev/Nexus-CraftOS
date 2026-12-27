-- players: quem está no jogo, pelo nexus-relay rodando como mod no servidor; só leitura
--   list(), using() (quem está com a tela deste computador), near(r <= 32): lista, ou nil e o motivo
--   ticket(idServidor, desafio) no cliente e redeem(bilhete) no computador servidor: quem é, sem senha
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
  ticket = function(server, challenge) return call("ticket", tonumber(server) or -1, tostring(challenge or "")) end,
  redeem = function(ticket) return call("redeem", tostring(ticket)) end,
}
