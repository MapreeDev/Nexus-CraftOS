-- speakers: the sound of the video player on speakers of other computers, over rednet.
-- A computer takes the role of speaker (speaker.lua); another ticks it on the page local/sound and sends to it.
-- Every message carries who made it, and speakers repeat it once, so the far ones hear it through the near ones
local W, t = ...
local M = {PROTO = "nexus-sound"}
local env = _ENV or getfenv()
local TTL, LONGEST = 8, 20000
local STARTUP = "/startup/nexus-speaker.lua"
-- sound modes of the relay (Tone.java there)
local MODES = {{"normal", "sound.mode_normal"}, {"bass", "sound.mode_bass"}, {"voice", "sound.mode_voice"}, {"night", "sound.mode_night"}, {"original", "sound.mode_off"}}
local count = 0

local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub('"', "&quot;")) end
local function number(v) return type(v) == "number" and v == v and v > -1e16 and v < 1e16 end
function M.clean(name)
  return type(name) == "string" and name:gsub("[%c\127-\159]", " "):gsub("^%s+", ""):sub(1, 20):gsub("%s+$", "") or ""
end
function M.has(kind)
  for _, name in ipairs(peripheral.getNames()) do if peripheral.hasType(name, kind) then return true end end
  return false
end
-- opens every modem; false without one
function M.open()
  local any = false
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "modem") then
      if not rednet.isOpen(name) then rednet.open(name) end
      any = true
    end
  end
  return any
end

-- ===== messages =====
function M.send(msg)
  if not M.open() then return end
  count = count + 1
  msg.v, msg.from, msg.ttl = 1, os.getComputerID(), TTL
  msg.n = msg.from .. ":" .. ("%.0f"):format(os.epoch("utc")) .. ":" .. count
  rednet.broadcast(msg, M.PROTO)
end
local function valid(m)
  if type(m) ~= "table" or m.v ~= 1 or not number(m.from) or type(m.n) ~= "string" or #m.n > 64 then return false end
  if not number(m.ttl) or m.ttl < 1 or m.ttl > TTL then return false end
  if m.t == "who" then return true end
  if m.t == "me" then return type(m.name) == "string" and #m.name <= 20 and (m.owner == nil or number(m.owner)) end
  if m.t == "pair" or m.t == "free" then return number(m.to) end
  if m.t == "stop" then return number(m.s) end
  if m.t == "volume" then return number(m.s) and number(m.vol) end
  return m.t == "play" and type(m.to) == "table" and number(m.s) and number(m.k) and number(m.at) and number(m.vol)
    and type(m.d) == "string" and #m.d <= LONGEST
end
-- event -> new message, or nil. Each one counts once, whatever way it came
function M.reader()
  local seen, order, at = {}, {}, 0
  return function(e)
    if e[1] ~= "rednet_message" or e[4] ~= M.PROTO or not valid(e[3]) then return end
    local m = e[3]
    if m.from == os.getComputerID() or seen[m.n] then return end
    at = at % 400 + 1
    if order[at] then seen[order[at]] = nil end
    order[at], seen[m.n] = m.n, true
    return m
  end
end

-- ===== role of this computer =====
function M.role()
  local r = settings.get("nexus.speaker")
  return type(r) == "table" and M.clean(r.name) ~= "" and {name = M.clean(r.name), owner = number(r.owner) and r.owner or nil} or nil
end
function M.save(role)
  if role then settings.set("nexus.speaker", role) else settings.unset("nexus.speaker") end
  pcall(settings.save)
end
-- name nil: ordinary computer again. The program starts with the computer from the /startup folder, beside
-- the player's own startup.lua
function M.setRole(name)
  if not name then
    M.save(nil)
    if fs.exists(STARTUP) then fs.delete(STARTUP) end
    if fs.isDir("/startup") and #fs.list("/startup") == 0 then fs.delete("/startup") end
    return
  end
  name = M.clean(name)
  if name == "" then name = "pc" .. os.getComputerID() end
  local old = M.role()
  M.save({name = name, owner = old and old.owner})
  if not fs.exists("/startup") then fs.makeDir("/startup") end
  if fs.isDir("/startup") then
    local f = fs.open(STARTUP, "w")
    if f then
      local root = (env.NEXUS_DIR or "/nexus"):gsub("/nexus$", "")
      f.write(("shell.run(%q, \"speaker\")\n"):format(root .. "/nexus.lua"))
      f.close()
    end
  end
end

-- ===== the computer that sends =====
-- speakers ticked: {{id=, name=}}
function M.chosen()
  local out, list = {}, settings.get("nexus.speakers")
  for _, s in ipairs(type(list) == "table" and list or {}) do
    if type(s) == "table" and number(s.id) then out[#out + 1] = {id = s.id, name = M.clean(s.name)} end
  end
  return out
end
local function choose(id, name)
  local list = {}
  for _, s in ipairs(M.chosen()) do if s.id ~= id then list[#list + 1] = s end end
  if name then list[#list + 1] = {id = id, name = name} end
  settings.set("nexus.speakers", list)
  pcall(settings.save)
end
local found = {}
-- waits a second for the speakers in reach to say who they are
local function scan()
  found = {}
  if not M.open() then return end
  local read = M.reader()
  M.send({t = "who"})
  local timer = os.startTimer(1)
  while true do
    local e = {os.pullEvent()}
    if e[1] == "timer" and e[2] == timer then return end
    local m = read(e)
    if m and m.t == "me" then found[m.from] = {name = M.clean(m.name), owner = m.owner} end
  end
end
function M.tap(what, id)
  if what == "none" then return M.setRole(nil) end
  for _, m in ipairs(MODES) do
    if m[1] == what then settings.set("nexus.sound", what) pcall(settings.save) return end
  end
  if what == "on" then
    choose(id, found[id] and found[id].name or "pc" .. id)
    M.send({t = "pair", to = id})
  elseif what == "off" then
    choose(id)
    M.send({t = "free", to = id})
  end
end
function M.page()
  scan()
  local me = os.getComputerID()
  local out = {"<title>" .. t("sound.title") .. "</title><style>body{margin:0;background:#1c1917;color:#fafaf9}h3{color:#ff9233;margin:8px 16px}" ..
    "p,form{margin:0 16px}a{color:#ffb67a;display:block;margin:0 16px}small{color:#a8a29e}</style><h3>" .. t("sound.send_to") .. "</h3>"}
  local function add(s) out[#out + 1] = s end
  local ticked, ids = {}, {}
  for _, s in ipairs(M.chosen()) do ticked[s.id] = s.name end
  for id in pairs(found) do ids[#ids + 1] = id end
  for id in pairs(ticked) do if not found[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local s = found[id]
    local label = esc(s and s.name or ticked[id]) .. " <small>pc" .. ("%.0f"):format(id)
    if s and s.owner ~= me and ticked[id] ~= nil then choose(id) ticked[id] = nil end -- freed on the speaker
    if s and s.owner and s.owner ~= me then add("<p>[-] " .. label .. " " .. t("sound.in_use", {pc = "pc" .. ("%.0f"):format(s.owner)}) .. "</small></p>")
    else
      local on = ticked[id] ~= nil
      add(('<a href="browser:speaker:%s:%.0f">[%s] '):format(on and "off" or "on", id, on and "x" or " ") .. label
        .. (s and "" or " " .. t("sound.no_answer")) .. "</small></a>")
    end
  end
  if not M.has("modem") then add("<p>" .. t("sound.needs_modem") .. "</p>")
  elseif #ids == 0 then add("<p>" .. t("sound.none_found") .. "</p>") end
  add("<h3>" .. t("sound.mode") .. "</h3>")
  local mode = settings.get("nexus.sound", "normal")
  for _, m in ipairs(MODES) do
    add('<a href="browser:speaker:' .. m[1] .. ':">' .. (m[1] == mode and "(x) " or "( ) ") .. t(m[2]) .. "</a>")
  end
  add("<h3>" .. t("sound.this_pc") .. "</h3>")
  local role = M.role()
  if role then add("<p>" .. t("sound.is_speaker", {name = esc(role.name)}) .. "</p>") end
  if role or M.has("modem") and M.has("speaker") then
    add('<form action="http://nexus.sound/"><input name=name placeholder="' .. t("sound.name") .. '" value="' .. esc(role and role.name or "") .. '"> <button>'
      .. t(role and "sound.start_speaker" or "sound.make_speaker") .. "</button></form>")
  else add("<p>" .. t("sound.needs_both") .. "</p>") end
  if role then add('<a href="browser:speaker:none:">' .. t("sound.stop_speaker") .. "</a>") end
  return table.concat(out)
end
-- name written on the form of the page
function M.submitted(address)
  local name = (address:match("[?&]name=([^&]*)") or ""):gsub("+", " ")
  M.setRole(W.decode(W.urldecode(name)))
end

-- what the player uses; nil when no speaker is ticked
function M.mirror()
  local to = {}
  for _, s in ipairs(M.chosen()) do to[#to + 1] = s.id end
  if #to == 0 then return end
  local far, id, anchor, next_, volume = {}, 0, nil, 0, nil
  function far.stop()
    if anchor then M.send({t = "stop", s = id}) end
    anchor = nil
  end
  -- chunks: {data=, a = where the sound starts, al = its length}; t0: ms when the video's second 0 played.
  -- A clock that moved is another stream
  function far.feed(chunks, secs, t0, now, vol)
    if anchor ~= t0 then
      anchor, id, next_, volume = t0, math.max(id + 1, os.epoch("utc")), math.floor(now / secs), vol
    end
    if volume ~= vol then
      volume = vol
      M.send({t = "volume", s = id, vol = vol})
    end
    while chunks[next_] do
      local c = chunks[next_]
      if c.al > 0 then M.send({t = "play", to = to, s = id, k = next_, at = t0 + next_ * secs * 1000, vol = vol, d = c.data:sub(c.a, c.a + c.al - 1)}) end
      next_ = next_ + 1
    end
  end
  return far
end

return M
