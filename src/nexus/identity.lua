-- window.nexus.ticket: o bilhete de identidade que uma página da rede do jogo pede (players.ticket).
-- A página nunca escolhe o servidor: vale o computador do endereço aberto. A pessoa aprova uma vez
-- por site, num aviso que só o navegador desenha, só na tela do computador e só aceita clique
-- (teclado e monitor não: um Enter distraído ou um toque de quem passa não valem).
local DIR, views, net = ...
local SOON = 500 -- ms: clique que já vinha a caminho quando o aviso apareceu não vale
local M = {}
local allowed, queue, unverified = {}, {}, {} -- allowed["pc uuid"], até fechar o navegador
local open, players

local function redraw() for _, v in ipairs(views()) do pcall(M.body, v) end end -- body chama M.draw
function M.draw(v)
  if not open or v.touch then return end
  local top = math.max(2, math.floor(v.h / 2) - 2)
  local function line(dy, text, fg, bg)
    local pad = math.max(0, math.floor((v.w - #text) / 2))
    local s = ((" "):rep(pad) .. text .. (" "):rep(v.w)):sub(1, v.w)
    v.t.setCursorPos(1, top + dy)
    v.t.blit(s, (fg or "0"):rep(v.w), (bg or "f"):rep(v.w))
    return pad
  end
  v.t.setCursorBlink(false)
  line(0, "")
  local one = "Entrar em " .. (open.host and open.host .. " (" .. open.pc .. ")" or open.pc) .. " como " .. open.name .. "?"
  local long = #one > v.w -- nome comprido: o numero do computador e a pessoa nunca sao cortados
  line(1, long and "Entrar em " .. open.pc .. " como " .. open.name .. "?" or one)
  line(2, long and open.host or "O site vai saber quem voc\234 \233.")
  line(3, long and "O site vai saber quem voc\234 \233." or "")
  local pad = line(4, "[ Sim ]      [ N\227o ]")
  open.row, open.yes, open.no = top + 4, pad + 1, pad + 14
  line(5, "")
end

-- verdadeiro: o aviso usou o evento, e a página não o vê
local INPUT = {char = true, key = true, paste = true, mouse_click = true, mouse_up = true, mouse_drag = true, mouse_scroll = true, monitor_touch = true}
function M.event(e)
  if not (open and INPUT[e[1]]) then return false end
  if e[1] == "mouse_click" and e[4] == open.row and os.epoch("utc") - open.at >= SOON then
    local x = e[3]
    if x >= open.yes and x < open.yes + 7 then os.queueEvent("nexus_answer", true)
    elseif x >= open.no and x < open.no + 7 then os.queueEvent("nexus_answer", false) end
  end
  return true
end
-- a página saiu: o aviso dela morre junto
function M.cancel() if open then os.queueEvent("nexus_answer", false) end end

-- done(bilhete) ou done(nil, motivo)
function M.request(page, server, challenge, done)
  -- "nx1" e o desafio das chaves de conexao (net.lua): pagina nenhuma pede um
  if challenge:find("^nx1") then return done(nil, "desafio reservado") end
  if page.asking then return done(nil, "j\225 h\225 um pedido esperando") end
  page.asking = true
  queue[#queue + 1] = {page = page, server = server, challenge = challenge, done = done}
  os.queueEvent("nexus_identity")
end

local function only()
  local here, why = players.using()
  if not here then return nil, why end
  if #here ~= 1 then return nil, "deixe so uma pessoa com a tela deste computador aberta" end
  return here[1]
end
local function issue(q, current)
  players = players or assert(loadfile(DIR .. "/players.lua", nil, _ENV))()
  local who, why = only()
  if not who then return nil, why end
  local k = q.server .. " " .. who.uuid
  if not allowed[k] then
    q.page.refused = q.page.refused or {}
    if q.page.refused[k] then return nil, "recusado" end
    -- pelo nome: os dois, porque o que se aprova e o computador
    local host = q.page.url:lower():match("^%a+://([^/:?#]+)")
    open = {host = host:sub(-6) == ".local" and host or nil, pc = "pc" .. q.server, server = q.server, name = who.name, at = os.epoch("utc")}
    redraw()
    local _, yes = os.pullEvent("nexus_answer")
    open = nil
    redraw()
    if current() ~= q.page then return end
    if not yes then q.page.refused[k] = true return nil, "recusado" end
    allowed[k] = true
  end
  local ticket
  ticket, why = players.ticket(q.server, q.challenge)
  if not ticket then return nil, why end
  -- aprovado: dali em diante as conexoes com esse computador sao conferidas (net.verify)
  if not unverified[k] and not net.verify(q.server, players) then unverified[k] = true end
  -- a tela pode ter mudado de mão enquanto isso: o bilhete seria de quem não aprovou
  local now = only()
  if not (now and now.uuid == who.uuid) then
    net.forget(q.server)
    return nil, "a pessoa na tela mudou"
  end
  return ticket
end
-- corrotina própria: players.lua e o aviso esperam eventos sem roubar os dos scripts
function M.run(current, body)
  M.body = body
  while true do
    while not queue[1] do os.pullEvent("nexus_identity") end
    local q = table.remove(queue, 1)
    if current() == q.page then
      local ok, ticket, why = pcall(issue, q, current)
      if not ok then ticket, why = nil, tostring(ticket) end
      q.page.asking = false
      if current() == q.page then q.done(ticket, why) end
    end
  end
end
return M
