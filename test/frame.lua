-- every write makes the game send the whole screen again, so a repaint that changes nothing is dropped
unpack = table.unpack or unpack
local frame = assert(loadfile("src/nexus/frame.lua"))()

local fails = 0
local function eq(got, want, name)
  if got ~= want then fails = fails + 1 print("FALHOU " .. name .. ": " .. tostring(got) .. " ~= " .. tostring(want)) end
end

local sent = {}
local term = {getSize = function() return 51, 19 end}
for _, op in ipairs{"setCursorPos", "blit", "setCursorBlink", "setPaletteColour", "clear"} do
  term[op] = function(...)
    local args = {...}
    for i = 1, select("#", ...) do args[i] = tostring(args[i]) end
    sent[#sent + 1] = op .. "(" .. table.concat(args, ",") .. ")"
  end
end
local v = {t = frame.wrap(term)}
local function take() local s = table.concat(sent, " ") sent = {} return s end
local function paint(text) frame.still({v}, function() v.t.setPaletteColour(1, 240) v.t.setCursorPos(1, 2) v.t.blit(text, "0", "f") v.t.setCursorBlink(false) end) end
local function screen(text) return "setPaletteColour(1,240) setCursorPos(1,2) blit(" .. text .. ",0,f) setCursorBlink(false)" end

eq(v.t.getSize(), 51, "reads go to the terminal")
paint("a")
eq(take(), screen("a"), "first frame is written, each call with its own argument count")
paint("a")
eq(take(), "", "same frame is not written again")
paint("b")
eq(take(), screen("b"), "changed frame is written whole")
v.t.clear()
eq(take(), "clear()", "outside a frame writes go straight through")
paint("b")
eq(take(), screen("b"), "a direct write since the last frame forces the next one")

-- another coroutine writing while the frame is being drawn is not held back
local co = coroutine.create(function()
  frame.still({v}, function() v.t.setCursorPos(1, 1) coroutine.yield() v.t.blit("x", "0", "f") end)
end)
coroutine.resume(co)
v.t.clear()
eq(take(), "clear()", "another coroutine writes at once")
coroutine.resume(co)
eq(take(), "setCursorPos(1,1) blit(x,0,f)", "the held frame follows")

-- an error keeps what was drawn and does not leave the screen held
local ok = pcall(frame.still, {v}, function() v.t.setCursorPos(3, 3) error("boom") end)
eq(ok, false, "error is passed on")
eq(take(), "setCursorPos(3,3)", "drawn before the error")
v.t.clear()
eq(take(), "clear()", "not held after an error")

if fails > 0 then os.exit(1) end
print("frame OK")
