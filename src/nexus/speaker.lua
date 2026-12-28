-- speaker: this computer plays what another one sends, and passes it on (see speakers.lua). nexus speaker
local DIR, t = ...
local S = assert(loadfile(DIR .. "/speakers.lua", nil, _ENV))(nil, t)
local PART = 6000 -- bytes of sound decoded at a time (1 s)
local floor, max, min = math.floor, math.max, math.min

if not S.role() then
  print(t("speaker.ask_name"))
  S.setRole(read())
end
local role = S.role()
local spk, modem
local stream, closed, dec = nil, 0, nil -- stream: {s=, k = last chunk}
local queue, first, last, volume = {}, 1, 0, 1
local heard = S.reader()

local function look()
  spk, modem = {}, S.open()
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "speaker") then spk[#spk + 1] = {p = peripheral.wrap(name), n = first} end
  end
end
local drawn
local function draw()
  local state = not modem and t("sound.needs_modem") or #spk == 0 and t("speaker.no_speaker") or stream and t("speaker.playing") or t("speaker.waiting")
  local lines = {t("sound.is_speaker", {name = role.name}), role.owner and t("speaker.owner", {pc = "pc" .. ("%.0f"):format(role.owner)}) or t("speaker.no_owner"),
    state, "", "1  " .. t("speaker.key_rename"), "2  " .. t("speaker.key_free"), "3  " .. t("sound.stop_speaker"), "4  " .. t("speaker.key_leave")}
  local all = table.concat(lines, "\n")
  if all == drawn then return end
  drawn = all
  term.clear()
  term.setCursorPos(1, 1)
  for _, l in ipairs(lines) do print(l) end
end
local function clear()
  queue, first, last = {}, 1, 0
  for _, s in ipairs(spk) do s.n, s.fin = 1, nil end
end
local function hush()
  if stream then closed = max(closed, stream.s) end
  stream = nil
  for _, s in ipairs(spk) do pcall(s.p.stop) end
  clear()
end
local function free()
  hush()
  role.owner = nil
  S.save(role)
end

-- each part says when it must sound: a late one loses its start, so every speaker is at the same point
local function feed()
  local low = last + 1
  for _, s in ipairs(spk) do
    while queue[s.n] do
      local p, now = queue[s.n], os.epoch("utc")
      local running, skip = s.fin and now <= s.fin + 50, 0
      if not running then
        if now < p.at then break end
        skip = floor((now - p.at) * 48)
      end
      if skip >= #p.raw * 8 then s.n = s.n + 1
      else
        p.pcm = p.pcm or dec(p.raw)
        local buf = p.pcm
        if skip > 0 then
          buf = {}
          for i = skip + 1, #p.pcm do buf[#buf + 1] = p.pcm[i] end
        end
        local ok, took = pcall(s.p.playAudio, buf, volume)
        if not (ok and took) then break end
        s.fin = (running and s.fin or now) + #buf / 48
        s.n = s.n + 1
      end
    end
    low = min(low, s.n)
  end
  while first < low do queue[first] = nil first = first + 1 end
  -- everything played and nothing new: the sender went away or the video ended
  if stream and first > last and os.epoch("utc") > stream.ends + 3000 then hush() end
end
local function play(m)
  local now = os.epoch("utc")
  if m.s <= closed or stream and m.s < stream.s or m.at < now - 10000 or m.at > now + 60000 then return end
  if not stream or m.s ~= stream.s then
    hush()
    stream, dec = {s = m.s, k = -1, ends = 0}, require("cc.audio.dfpwm").make_decoder()
  end
  if m.k <= stream.k or last - first > 60 then return end
  stream.k, volume = m.k, max(0, min(3, m.vol))
  for i = 0, #m.d - 1, PART do
    last = last + 1
    queue[last] = {at = m.at + i / 6, raw = m.d:sub(i + 1, i + PART)}
  end
  stream.ends = m.at + #m.d / 6
end
local function receive(m)
  if m.ttl > 1 and modem then
    local again = {}
    for k, v in pairs(m) do again[k] = v end
    again.ttl = m.ttl - 1
    rednet.broadcast(again, S.PROTO)
  end
  local me, mine = os.getComputerID(), role.owner == m.from
  if m.t == "pair" and m.to == me and not role.owner then
    role.owner = m.from
    S.save(role)
  elseif m.t == "free" and m.to == me and mine then free()
  elseif m.t == "stop" and mine then
    closed = max(closed, m.s)
    if stream and stream.s <= m.s then hush() end
  elseif m.t == "volume" and mine and stream and stream.s == m.s then volume = max(0, min(3, m.vol))
  elseif m.t == "play" and mine then
    for _, id in ipairs(m.to) do if id == me then play(m) break end end
  elseif m.t == "who" then S.send({t = "me", name = role.name, owner = role.owner}) end
end

look()
draw()
local shared = (_ENV or getfenv())._G or _G
local installed = shared.__nexus_updated
local timer
while true do
  local e = {os.pullEvent()}
  if e[1] == "timer" and e[2] == timer then timer = nil
  elseif e[1] == "peripheral" or e[1] == "peripheral_detach" then look()
  elseif e[1] == "term_resize" then drawn = nil
  elseif e[1] == "char" and e[2] == "1" then
    hush()
    print(t("speaker.ask_name"))
    local name = S.clean(read(nil, nil, nil, role.name))
    if name ~= "" then role.name = name S.save(role) end
    drawn = nil
  elseif e[1] == "char" and e[2] == "2" then free()
  elseif e[1] == "char" and (e[2] == "3" or e[2] == "4") then
    hush()
    if e[2] == "3" then S.setRole(nil) end
    term.clear()
    term.setCursorPos(1, 1)
    return
  else
    local m = heard(e)
    if m then receive(m) end
  end
  if not stream and shared.__nexus_updated ~= installed then return "reload" end
  if stream then
    feed()
    timer = timer or os.startTimer(0.05)
  end
  draw()
end
