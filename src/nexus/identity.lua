-- window.nexus.ticket: the identity ticket that a page of the game network asks for (players.ticket).
-- The page never chooses the server: the computer at the open address counts. The person approves once
-- per site, in a notice only the browser draws, only on this computer's screen, and only to a click
-- (not the keyboard or the monitor: a stray Enter or a passer-by's touch does not count).
local DIR, views, net = ...
local t = assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR).t
local SOON = 500 -- ms: a click already on its way when the notice showed up does not count
local M = {}
local allowed, queue, unverified = {}, {}, {} -- allowed["pc uuid"], until the browser closes
local open, players

local function redraw() for _, v in ipairs(views()) do pcall(M.body, v) end end -- body calls M.draw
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
  local pc_as = t("identity.sign_in_pc_as", {pc = open.pc, name = open.name})
  local one = open.host and t("identity.sign_in_at_as", {host = open.host, pc = open.pc, name = open.name}) or pc_as
  local long = #one > v.w -- long name: the computer number and the person are never cut
  local site = t("identity.site_will_know")
  line(1, long and pc_as or one)
  line(2, long and open.host or site)
  line(3, long and site or "")
  local pad = line(4, t("identity.yes_no_buttons"))
  open.row, open.yes, open.no = top + 4, pad + 1, pad + 14
  line(5, "")
end

-- true: the notice used the event, and the page does not see it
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
-- the page left: its notice dies with it
function M.cancel() if open then os.queueEvent("nexus_answer", false) end end

-- done(ticket) or done(nil, reason)
function M.request(page, server, challenge, done)
  -- "nx1" is the challenge of the connection keys (net.lua): no page asks for one
  if challenge:find("^nx1") then return done(nil, t("identity.reserved_challenge")) end
  if page.asking then return done(nil, t("identity.request_pending")) end
  page.asking = true
  queue[#queue + 1] = {page = page, server = server, challenge = challenge, done = done}
  os.queueEvent("nexus_identity")
end

local function only()
  local here, why = players.using()
  if not here then return nil, why end
  if #here ~= 1 then return nil, t("identity.one_person_only") end
  return here[1]
end
local function issue(q, current)
  players = players or assert(loadfile(DIR .. "/players.lua", nil, _ENV))()
  local who, why = only()
  if not who then return nil, why end
  local k = q.server .. " " .. who.uuid
  if not allowed[k] then
    q.page.refused = q.page.refused or {}
    if q.page.refused[k] then return nil, t("identity.refused") end
    -- by name: both, because what is approved is the computer
    local host = q.page.url:lower():match("^%a+://([^/:?#]+)")
    open = {host = host:sub(-6) == ".local" and host or nil, pc = "pc" .. q.server, server = q.server, name = who.name, at = os.epoch("utc")}
    redraw()
    local _, yes = os.pullEvent("nexus_answer")
    open = nil
    redraw()
    if current() ~= q.page then return end
    if not yes then q.page.refused[k] = true return nil, t("identity.refused") end
    allowed[k] = true
  end
  local ticket
  ticket, why = players.ticket(q.server, q.challenge)
  if not ticket then return nil, why end
  -- approved: from now on the connections to that computer are checked (net.verify)
  if not unverified[k] and not net.verify(q.server, players) then unverified[k] = true end
  -- the screen may have changed hands meanwhile: the ticket would belong to someone who did not approve
  local now = only()
  if not (now and now.uuid == who.uuid) then
    net.forget(q.server)
    return nil, t("identity.person_changed")
  end
  return ticket
end
-- own coroutine: players.lua and the notice wait for events without stealing the scripts' events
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
