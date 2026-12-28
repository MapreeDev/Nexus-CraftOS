-- sync: the same sound on many speakers, of this computer or of others, at the same instant (tv.lua, speaker.lua).
-- What speakers get in the same tick of the server sounds together. So a speaker starts only with a whole part,
-- in the tick that part names, and one that ran dry stops and starts again with a later part.
-- Call feed once per tick, from a timer, and never on other events: they come between ticks
local M = {PART = 3000} -- bytes of sound in a part (0.5 s)
local SPARE = 100 -- ms: with less than this left to play, the next part may not arrive in time
local LATE = 150 -- ms between two feeds: more than this and the tick of a part was lost

local function now() return os.epoch("utc") end

-- the instant to start at, in ms: lead (a multiple of 50) after the tick that was at beat. Half a tick early:
-- computers run a little after the tick, each with its own delay, and all of them must see the same one
function M.start(beat, lead) return beat + lead - 25 end

-- list: speakers; decoder: makes a DFPWM decoder
function M.new(list, decoder)
  local P = {}
  local spk, queue, first, last, dec, before = {}, {}, 1, 0, nil, 0
  -- fin: when what it has ends, nil while silent; rest: a start before this would be lost in the stop
  local function silence(s)
    pcall(s.p.stop)
    s.fin, s.rest = nil, now() + 75
  end
  function P.use(speakers)
    spk = {}
    for _, p in ipairs(speakers) do spk[#spk + 1] = {p = p, n = first, rest = 0} end
  end
  function P.stop()
    for _, s in ipairs(spk) do silence(s) s.n = 1 end
    queue, first, last, dec = {}, 1, 0, nil
  end
  -- sound that must be heard from the instant at (ms) on, in order
  function P.push(at, data)
    for i = 0, #data - 1, M.PART do
      last = last + 1
      queue[last] = {at = at + i / 6, raw = data:sub(i + 1, i + M.PART)}
    end
  end
  function P.empty() return first > last end
  local function play(s, part, volume)
    if not part.pcm then
      dec = dec or decoder()
      part.pcm = dec(part.raw)
    end
    local ok, took = pcall(s.p.playAudio, part.pcm, volume)
    if ok and took then s.n, s.fin = s.n + 1, part.at + #part.raw / 6 end
    return ok and took
  end
  function P.feed(volume)
    local at = now()
    local steady = at - before < LATE
    local low = last + 1
    for _, s in ipairs(spk) do
      while queue[s.n] do
        local part = queue[s.n]
        if s.fin and (at > s.fin - SPARE or math.abs(part.at - s.fin) > 1) then silence(s) end
        if s.fin then
          if not play(s, part, volume) then break end
        elseif at < part.at then break
        elseif steady and part.at > before and part.at >= s.rest then
          if not play(s, part, volume) then break end
        else s.n = s.n + 1 end
      end
      low = math.min(low, s.n)
    end
    while first < low do queue[first] = nil first = first + 1 end
    before = at
  end
  P.use(list)
  return P
end

return M
