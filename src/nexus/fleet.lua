-- fleet: one computer (the central) tells the others to update Nexus, over rednet.
-- A device joins once (nexus join); from then on a service runs beside its programs since it is turned on.
-- The order only says "update": the files always come from the published installer, never from the message
local _, t = ...
local env = _ENV or getfenv()
local G = env._G or _G
local DIR = env.NEXUS_DIR or "/nexus"
local S = assert(loadfile(DIR .. "/speakers.lua", nil, env))(nil, t) -- modems and names
local M = {PROTO = "nexus-fleet"}
local function remote() return assert(loadfile(DIR .. "/remote.lua", nil, env))(nil, t) end
local INSTALL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua"
local OWN, MARK = "nexus-fleet.lua", "-- nexus-fleet"
local AT_ONCE, PATIENCE, TICK, ALIVE, MOST = 3, 180000, 5, 300, 200 -- devices updating together; ms; s; s; devices listed

local function number(v) return type(v) == "number" and v == v and v >= 0 and v < 1e16 end
local function pc(id) return "pc" .. ("%.0f"):format(id) end
local function now() return os.epoch("utc") end

-- ===== who this computer obeys =====
function M.central()
  local f = settings.get("nexus.fleet")
  return type(f) == "table" and number(f.central) and f.central or nil
end
-- the player's own startup file, when there is one: it runs before the /startup folder, and may never end
local function startup()
  if fs.exists("/startup") and not fs.isDir("/startup") then return "/startup" end
  return fs.exists("/startup.lua") and "/startup.lua" or nil
end
local function read(path)
  local f = fs.open(path, "rb")
  if not f then return "" end
  local s = f.readAll() or ""
  f.close()
  return s
end
local function write(path, data)
  local f = assert(fs.open(path, "wb"))
  f.write(data)
  f.close()
end
local function unhook()
  local path = startup()
  local text = path and read(path)
  if text and text:find(MARK, 1, true) then
    write(path, (("\n" .. text):gsub("\n[^\n]*" .. MARK:gsub("%-", "%%-") .. "[^\n]*", ""):gsub("^\n", "")))
  end
  if fs.isDir("/startup") then
    fs.delete("/startup/" .. OWN)
    if #fs.list("/startup") == 0 then fs.delete("/startup") end
  end
end
function M.obey(central, key)
  unhook()
  local program = ("%q"):format((DIR:gsub("/nexus$", "")) .. "/nexus.lua")
  local path = startup()
  local text = path and read(path)
  -- NexusNet's own startup already opens the folder beside itself
  if text and not text:find("NEXUSNET-AUTO", 1, true) then
    write(path, "if fs.exists(" .. program .. ") then shell.run(" .. program .. ', "fleet", "first") end ' .. MARK .. "\n" .. text)
  end
  if not fs.exists("/startup") then fs.makeDir("/startup") end
  if fs.isDir("/startup") then write("/startup/" .. OWN, "shell.run(" .. program .. ', "fleet")\n') end
  settings.set("nexus.fleet", {central = central, key = key})
  settings.save()
end
function M.leave()
  unhook()
  settings.unset("nexus.fleet")
  pcall(settings.save)
end

-- nexus join [number]: looks for the central; true when this device joined
function M.join(id)
  if not S.open() then return nil, t("fleet.needs_modem") end
  local found, ids = {}, {}
  rednet.broadcast({v = 1, t = "find"}, M.PROTO)
  local timer = os.startTimer(2)
  while true do
    local e = {os.pullEvent()}
    if e[1] == "timer" and e[2] == timer then break end
    local m = e[1] == "rednet_message" and e[4] == M.PROTO and e[3]
    if type(m) == "table" and m.t == "central" and not found[e[2]] then
      found[e[2]], ids[#ids + 1] = S.clean(m.name), e[2]
    end
  end
  table.sort(ids)
  if not id and #ids > 1 then
    print(t("fleet.which"))
    for _, each in ipairs(ids) do print(("%.0f  %s"):format(each, found[each])) end
    id = tonumber(env.read())
  end
  id = id or ids[1]
  if not id or not found[id] then return nil, t("fleet.not_found") end
  -- the code of the central lets it open this terminal (remote.lua); without one, it only updates
  local key, why
  repeat
    print(t("remote.ask_code"))
    local code = env.read()
    if not code or not code:find("%w") then break end
    key, why = remote().pair(id, code)
    if not key then print(why) end
  until key
  M.obey(id, key)
  print(t("fleet.joined", {name = found[id] .. " (" .. pc(id) .. ")"}))
  return true
end

-- ===== update =====
-- the installer beside another program: it may not draw on the screen
function M.update()
  return pcall(function()
    local r, err = http.get(INSTALL)
    if not r then error(t("launcher.no_installer", {err = tostring(err)}), 0) end
    local src = r.readAll()
    r.close()
    local function nothing() end
    local screen = setmetatable({getSize = function() return 51, 19 end, getCursorPos = function() return 1, 3 end},
      {__index = function() return nothing end})
    local quiet = setmetatable({print = nothing, write = nothing, printError = nothing, term = screen,
      shell = {getRunningProgram = function() return "nexus.lua" end}}, {__index = env})
    quiet._ENV = quiet
    assert(load(src, "@install.lua", "t", quiet))()
  end)
end

-- ===== the service =====
local function kind() return env.pocket and "pocket" or env.turtle and "turtle" or "computer" end
local function card(state, why)
  local at = settings.get("nexus.updated")
  return {v = 1, t = "me", name = S.clean(os.getComputerLabel() or ""), kind = kind(), at = number(at) and at or 0, r = type((settings.get("nexus.fleet") or {}).key) == "string" or nil, s = state, why = why and tostring(why):sub(1, 120)}
end
local function valid(m)
  return type(m) == "table" and m.v == 1 and type(m.name) == "string" and number(m.at) and type(m.kind) == "string"
    and (m.r == nil or m.r == true) and (m.why == nil or type(m.why) == "string" and #m.why <= 120)
end

-- what only the central does. live: {order=, pcs = {[id] = {name=, kind=, at=, seen=, failed = order, why=}}, running = {[id] = since}}
local function leader(live)
  local me = os.getComputerID()
  live.running, live.pcs, live.order = {}, {}, settings.get("nexus.fleet_order")
  live.order = number(live.order) and live.order or 0
  local saved = settings.get("nexus.fleet_pcs")
  for _, p in ipairs(type(saved) == "table" and saved or {}) do
    if type(p) == "table" and number(p.id) then live.pcs[p.id] = {name = S.clean(p.name), kind = tostring(p.kind), at = number(p.at) and p.at or 0, seen = number(p.seen) and p.seen or 0,
      r = p.r == true or nil, failed = number(p.failed) and p.failed or nil, why = p.why and tostring(p.why)} end
  end
  local L = {}
  function L.save()
    local list = {}
    for id, p in pairs(live.pcs) do list[#list + 1] = {id = id, name = p.name, kind = p.kind, at = p.at, seen = p.seen, r = p.r, failed = p.failed, why = p.why} end
    settings.set("nexus.fleet_pcs", list)
    settings.set("nexus.fleet_order", live.order)
    pcall(settings.save)
    os.queueEvent("nexus_fleet_news")
  end
  -- true: everyone in reach is done and it is this computer's turn
  function L.next()
    local busy, ids = 0, {}
    for id, since in pairs(live.running) do
      if now() - since > PATIENCE then
        live.running[id] = nil
        if live.pcs[id] then live.pcs[id].failed, live.pcs[id].why = live.order, t("fleet.silent") end
        L.save()
      else busy = busy + 1 end
    end
    for id, p in pairs(live.pcs) do
      if id ~= me and p.at < live.order and p.seen >= live.order and p.failed ~= live.order and not live.running[id] then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
      if busy == AT_ONCE then break end
      busy, live.running[id] = busy + 1, now()
      rednet.send(id, {v = 1, t = "update", order = live.order}, M.PROTO)
      os.queueEvent("nexus_fleet_news")
    end
    local own = live.pcs[me]
    return busy == 0 and own and own.at < live.order and own.failed ~= live.order and now() > live.order + TICK * 1000
  end
  function L.heard(id, m)
    local p = live.pcs[id]
    if not p then
      local n = 0
      for _ in pairs(live.pcs) do n = n + 1 end
      if n >= MOST then return end
      p = {}
      live.pcs[id] = p
    end
    p.name, p.kind, p.at, p.seen, p.r = S.clean(m.name), m.kind:sub(1, 20), m.at, now(), m.r
    if m.boot or p.at >= live.order then p.failed, p.why, live.running[id] = nil, nil, nil end
    if m.s == "failed" then p.failed, p.why, live.running[id] = live.order, m.why or "?", nil end
    L.save()
  end
  function L.look()
    if S.open() then rednet.broadcast({v = 1, t = "who"}, M.PROTO) end
    L.heard(me, card())
  end
  function L.order()
    live.order, live.running = now(), {}
    L.look()
  end
  function L.forget(id)
    live.pcs[id], live.running[id] = nil, nil
    L.save()
  end
  return L
end

-- runs until this Nexus was updated ("reload") or the device left
function M.service(live)
  local me, central = os.getComputerID(), M.central()
  local lead = central == me and leader(live) or nil
  local function tell(m)
    if lead then lead.heard(me, m) elseif S.open() then rednet.send(central, m, M.PROTO) end
  end
  local function update()
    local ok, why = M.update()
    if not ok then return tell(card("failed", why)) end
    G.__nexus_updated = now() -- an open Nexus reopens itself (web.lua, speaker.lua)
    os.queueEvent("nexus_updated")
    tell(card())
    return "reload"
  end
  S.open()
  local first = card()
  first.boot = true
  tell(first)
  local timer = os.startTimer(lead and TICK or ALIVE)
  while M.central() == central do
    local e = {os.pullEventRaw()}
    local m = e[1] == "rednet_message" and e[4] == M.PROTO and type(e[3]) == "table" and e[3] or nil
    if e[1] == "peripheral" then S.open()
    elseif e[1] == "nexus_named" then tell(card())
    elseif e[1] == "timer" and e[2] == timer then
      timer = os.startTimer(lead and TICK or ALIVE)
      if not lead then tell(card()) elseif lead.next() and update() then return "reload" end
    elseif lead then
      if m and m.t == "find" then rednet.send(e[2], {v = 1, t = "central", name = card().name}, M.PROTO)
      elseif m and m.t == "me" and valid(m) then
        lead.heard(e[2], m)
        lead.next()
      elseif e[1] == "nexus_fleet" and (e[2] == "order" or e[2] == "look") then lead[e[2]]()
      elseif e[1] == "nexus_fleet" and e[2] == "forget" and number(e[3]) then lead.forget(e[3]) end
    elseif m and e[2] == central then
      if m.t == "who" then tell(card())
      elseif m.t == "update" and number(m.order) then
        if m.order <= card().at then tell(card()) elseif update() then return "reload" end
      end
    end
  end
end

-- nexus fleet [first]: the service beside everything the computer runs, since it is turned on.
-- first: called from the top of the player's startup file, which then runs in here
function M.run(first)
  if G.__nexus_fleet or not M.central() then return end
  local live = {}
  G.__nexus_fleet = live
  parallel.waitForAny(function()
    local list = {}
    if first then list[1] = startup() end
    local names = fs.isDir("/startup") and fs.list("/startup") or {}
    table.sort(names)
    for _, name in ipairs(names) do
      if name ~= OWN and (first or name > OWN) and not fs.isDir("/startup/" .. name) then list[#list + 1] = "/startup/" .. name end
    end
    for _, path in ipairs(list) do shell.run(path) end
    shell.run("shell")
  end, function()
    while M.central() do
      -- read again each time: after an update, the new one takes over
      local ok = pcall(function() assert(loadfile(DIR .. "/fleet.lua", nil, env))(nil, t).service(live) end)
      if not ok then pcall(sleep, 5) end
    end
    while true do os.pullEventRaw("nexus_never") end
  end, function()
    while M.central() do
      local ok, why = pcall(function() return remote().serve(shell) end)
      if not ok then pcall(sleep, 5) elseif why ~= "reload" then os.pullEventRaw("nexus_updated") end
    end
    while true do os.pullEventRaw("nexus_never") end
  end)
  os.shutdown() -- the shell was closed: as CraftOS does
end

-- ===== page local/fleet =====
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub('"', "&quot;")) end
local KINDS = {pocket = "fleet.pocket", turtle = "fleet.turtle", computer = "fleet.computer"}
local function ago(ms)
  local min = math.floor(math.max(0, now() - ms) / 60000)
  if min < 1 then return t("fleet.now") end
  if min < 60 then return t("fleet.minutes", {n = min}) end
  if min < 2880 then return t("fleet.hours", {n = math.floor(min / 60)}) end
  return t("fleet.days", {n = math.floor(min / 1440)})
end
local function link(what, id, text)
  return ' <a style="display:inline;margin:0" href="browser:fleet:' .. what .. ":" .. ("%.0f"):format(id) .. '">[' .. text .. "]</a>"
end
function M.page()
  local me, central, live = os.getComputerID(), M.central(), G.__nexus_fleet
  local out = {"<title>" .. t("fleet.title") .. "</title><style>body{margin:0;background:#1c1917;color:#fafaf9}h3{color:#ff9233;margin:8px 16px}" ..
    "p{margin:0 16px}a{color:#ffb67a;display:block;margin:0 16px}small{color:#a8a29e}.k{background:#4ade80;color:#1c1917;text-align:center;margin:0 16px 12px}</style><h3>" .. t("fleet.title") .. "</h3>"}
  local function add(s) out[#out + 1] = s end
  if not S.has("modem") then add("<p>" .. t("fleet.needs_modem") .. "</p>") end
  if not central then
    add("<p>" .. t("fleet.intro") .. '</p><p></p><a class=k href="browser:fleet:central:">' .. t("fleet.make_central") .. "</a><p>" .. t("fleet.how_member") .. "</p>")
  elseif central ~= me then
    add("<p>" .. t("fleet.is_member", {pc = pc(central)}) .. '</p><a href="browser:fleet:leave:">' .. t("fleet.leave") .. "</a>")
  elseif not (live and live.pcs) then add("<p>" .. t("fleet.reboot") .. "</p>")
  else
    add('<a class=k href="browser:fleet:order:">' .. t("fleet.update_all") .. "</a>")
    local code = settings.get("nexus.fleet_code")
    add("<p>" .. (type(code) == "string" and t("remote.code", {code = esc(code)}) or t("remote.restart")) .. "</p>")
    local ids = {}
    for id in pairs(live.pcs) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local p, state = live.pcs[id], nil
      if live.running[id] then state = t("fleet.updating")
      elseif p.failed == live.order and p.why then state = t("fleet.failed", {why = p.why})
      elseif p.at < live.order then state = t("fleet.waiting")
      else state = p.at > 0 and t("fleet.updated", {ago = ago(p.at)}) or t("fleet.never") end
      add("<p>" .. esc(p.name ~= "" and p.name or pc(id)) .. " <small>" .. pc(id) .. " " .. esc(KINDS[p.kind] and t(KINDS[p.kind]) or p.kind) .. "</small> " .. esc(state)
        .. ((p.r or id == me) and link("name", id, t("remote.name")) or "") .. (p.r and link("open", id, t("remote.open")) or "")
        .. (id ~= me and ' <a style="display:inline;margin:0" href="browser:fleet:forget:' .. ("%.0f"):format(id) .. '">[x]</a>' or "") .. "</p>")
    end
    add("<p></p><p><small>" .. t("fleet.how_member") .. '</small></p><a href="browser:fleet:leave:">' .. t("fleet.stop_central") .. "</a>")
  end
  return table.concat(out)
end
-- true: the computer has to restart for it to take effect; text: what the launcher does with the screen (nexus.lua)
function M.tap(what, id)
  if (what == "open" or what == "name") and id then return what .. ":" .. ("%.0f"):format(id)
  elseif what == "central" and not M.central() then
    M.obey(os.getComputerID())
    return true
  elseif what == "leave" then
    M.leave()
    return true
  elseif what == "order" or what == "forget" then os.queueEvent("nexus_fleet", what, id) end
end

return M
