-- the same sound on many speakers: a small world with the ticks of the game and speakers as in CC: Tweaked.
-- What the player hears must be the same sample everywhere, even after lag
_ENV = _ENV or _G
local unpack = table.unpack or unpack
local MS, TICK, LAG = 5000000, 0, 0 -- ms; ticks since the start
local floor, max = math.floor, math.max
local PCS = {}
local seed = 7
local function random(n) seed = (seed * 1103 + 12345) % 65536 return seed % n end
os.epoch = function() return MS end

-- one sample in a hundred is enough to know where the sound is: a part is {from = first sample, n = samples}
local function decoder() return function(raw) local at = tonumber(raw:match("^(%d+)")) return setmetatable({from = at * 48}, {__len = function() return #raw * 8 end}) end end
local function speaker()
  local s = {stops = 0}
  -- what the peripheral does with a part (SpeakerPeripheral, DfpwmState)
  s.playAudio = function(part)
    if s.pending then return false end
    s.pending = {from = part.from, n = s.size}
    return true
  end
  s.stop = function() s.stopping, s.stops = true, s.stops + 1 end
  s.tick = function()
    if s.stopping then s.pending, s.fin, s.heard, s.stopping = nil, nil, nil, nil return end
    if s.pending and MS >= (s.fin or 0) - 500 then
      local p = s.pending
      s.pending, s.fin = nil, max(MS, s.fin or 0) + p.n / 48
      -- the game of the player: a part goes after the last one, or sounds at once when nothing is left
      local h = s.heard
      if h and h.fin >= MS then h.fin = h.fin + p.n / 48 else s.heard = {from = p.from / 48, at = MS, fin = MS + p.n / 48} end
      s.gaps = (s.gaps or 0) + (h and h.fin < MS and 1 or 0)
    end
  end
  -- ms of the music that sounds now
  s.now = function() local h = s.heard return h and MS < h.fin and h.from + MS - h.at or nil end
  return s
end

local Sync = assert(loadfile("src/nexus/sync.lua"))()
local PART = Sync.PART
local function part(ms) local s = tostring(ms) return s .. (" "):rep(PART - #s) end
local function computer(n, delay)
  local pc = {spk = {}, delay = delay}
  for i = 1, n do pc.spk[i] = speaker() pc.spk[i].size = PART * 8 end
  pc.player = Sync.new(pc.spk, decoder)
  PCS[#PCS + 1] = pc
  return pc
end
-- a tick of the server: the speakers, then the computers, each a little later than the last
local function tick(work)
  local start = MS
  for _, pc in ipairs(PCS) do for _, s in ipairs(pc.spk) do s.tick() end end
  for i, pc in ipairs(PCS) do
    MS = start + random(20)
    if not pc.frozen then pc.player.feed(1) end
    if work and i == 1 then work() end
  end
  TICK, MS = TICK + 1, start + 50 + LAG
  LAG = 0
end
local function run(ticks) for _ = 1, ticks do tick() end end
local function together(what, list)
  local want
  for i, pc in ipairs(list or PCS) do
    for j, s in ipairs(pc.spk) do
      local at = assert(s.now(), "failed: " .. what .. ": silent: " .. i .. "." .. j)
      want = want or at
      assert(at == want, "failed: " .. what .. ": " .. i .. "." .. j .. " is " .. (at - want) .. " ms off")
    end
  end
  return want
end

local main, near, far = computer(2), computer(1), computer(3)
run(5)
-- the music from the instant ms, for whoever hears the message
local t0
local function send(pc, from, to)
  for ms = from, to - 1, 500 * 4 do
    local d = ""
    for i = 0, 3 do d = d .. part(ms + i * 500) end
    pc.player.push(t0 + ms, d)
  end
end
tick(function() t0 = Sync.start(MS, 500) end)
send(main, 0, 60000)
run(2) send(near, 0, 60000)
run(3) send(far, 0, 60000)
run(4)
for _, pc in ipairs(PCS) do for _, s in ipairs(pc.spk) do assert(not s.now(), "failed: started before the time agreed") end end
run(6) assert(together("start") < 500, "failed: did not start at the beginning")
for _ = 1, 100 do run(3) together("playing") end
for _, pc in ipairs(PCS) do for _, s in ipairs(pc.spk) do assert(s.stops == 0 and s.gaps == 0, "failed: the sound was cut without need") end end

-- a speaker that joins late starts with a part, in step
local late = computer(1)
send(late, 0, 60000)
run(12) together("joined late")
-- a computer that stops for a while (another program, a slow server thread) runs dry and comes back in step
near.frozen = true run(40) near.frozen = nil
run(14) together("after a computer froze")
-- the whole server stops for 1.3 s
LAG = 1300
run(1) run(14) together("after the server froze")
-- a part lost on the way
local lost = computer(1)
local from = floor((MS - t0) / 2000) * 2000
send(lost, from, from + 2000) send(lost, from + 4000, from + 12000)
run(100) together("after a lost part")

-- stopped and started again at once: nothing of the old sound comes back
local old = main.spk[1].now()
for _, pc in ipairs(PCS) do pc.player.stop() end
run(1) for _, pc in ipairs(PCS) do for _, s in ipairs(pc.spk) do assert(not s.now(), "failed: did not stop") end end
tick(function() t0 = Sync.start(MS, 150) - 20000 end)
for _, pc in ipairs(PCS) do send(pc, 20000, 30000) end
run(8)
local at = together("started again")
assert(at >= 20000 and at < 20600, "failed: started at " .. at .. " and not at 20000 (was at " .. old .. ")")
-- the end: nothing left to play
run(260)
for _, pc in ipairs(PCS) do assert(pc.player.empty(), "failed: parts left") for _, s in ipairs(pc.spk) do assert(not s.now(), "failed: plays after the end") end end
-- no speaker: parts do not pile up
local none = computer(0)
send(none, 20000, 30000) run(2)
assert(none.player.empty(), "failed: parts pile up without a speaker")
-- a slow server (10 ticks a second) still starts, all together
local slow = {computer(1), computer(2)}
t0 = Sync.start(MS, 500)
for _, pc in ipairs(slow) do send(pc, 0, 8000) end
for _ = 1, 30 do LAG = 50 tick() end
together("slow server", slow)
print("SYNC OK")
