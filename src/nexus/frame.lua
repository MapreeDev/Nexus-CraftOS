-- Every write makes the game send the whole screen to the players again, even when nothing changed:
-- a repaint made under still() is dropped when it repeats the last one and nothing else wrote in between.
local unpack = table.unpack or unpack
local M = {}
local WRITES = {"setCursorPos", "blit", "write", "clear", "setCursorBlink", "setTextColor", "setBackgroundColor", "setPaletteColour", "setTextScale"}

local function equal(a, b)
  if not b or #a ~= #b then return false end
  for i = 1, #a do
    local x, y = a[i], b[i]
    if x.n ~= y.n then return false end
    for j = 0, x.n do if x[j] ~= y[j] then return false end end
  end
  return true
end

function M.wrap(term)
  local proxy = setmetatable({}, {__index = term})
  local log, holder, last
  for _, name in ipairs(WRITES) do
    local real = term[name]
    if real then
      proxy[name] = function(...)
        -- only the coroutine drawing the frame is held: a frame may yield while others keep writing
        if log and coroutine.running() == holder then
          log[#log + 1] = {n = select("#", ...), [0] = real, ...}
        else
          last = nil
          return real(...)
        end
      end
    end
  end
  function proxy.hold() log, holder = {}, coroutine.running() end
  function proxy.flush()
    local ops = log
    log = nil
    if not ops or equal(ops, last) then return end
    last = nil -- a replay cut short leaves the screen unknown
    for _, op in ipairs(ops) do op[0](unpack(op, 1, op.n)) end
    last = ops
  end
  return proxy
end

function M.still(views, draw)
  for _, v in ipairs(views) do v.t.hold() end
  local ok, err = pcall(draw)
  -- a monitor may be gone by now
  for _, v in ipairs(views) do pcall(v.t.flush) end
  if not ok then error(err, 0) end
end

return M
