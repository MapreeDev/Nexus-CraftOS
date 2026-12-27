-- the speaker as the output of the pages' AudioContext (js/webapi.lua). Notes only, through playNote.
-- As in browsers, only after a gesture on the page; and each gesture releases some notes,
-- so that a page does not keep playing forever.
local PER_GESTURE, PER_SECOND = 60, 8
local INSTRUMENT = {sine = "harp", square = "bit", sawtooth = "banjo", triangle = "pling"}
local M = {}
function M.gesture(page) page.notes = PER_GESTURE end
function M.active(page) return page.notes ~= nil end
function M.play(page, frequency, kind)
  if not (page.notes and page.notes > 0 and frequency > 0 and frequency < math.huge) then return end
  local now, recent = os.epoch("utc"), page.played or {}
  if #recent >= PER_SECOND and now - recent[1] < 1000 then return end
  local speaker
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "speaker") then speaker = peripheral.wrap(name) break end
  end
  if not speaker then return end
  -- the note block goes from F#3 (185 Hz) two octaves up; outside that, it changes octave
  local pitch = math.floor(12 * math.log(frequency / 185) / math.log(2) + 0.5)
  if pitch < 0 then pitch = pitch % 12 elseif pitch > 24 then pitch = 13 + (pitch - 13) % 12 end
  if #recent >= PER_SECOND then table.remove(recent, 1) end
  recent[#recent + 1], page.played = now, recent
  page.notes = page.notes - 1
  pcall(speaker.playNote, INSTRUMENT[kind] or "harp", 1, pitch)
end
return M
