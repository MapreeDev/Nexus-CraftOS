-- peripherals: page with everything attached to this computer, by side or by cable
local _, t = ...
local P = {}
-- types with a name on screen; any other (from other mods) shows its own type
local KNOWN = {computer = "peripherals.computer", drive = "peripherals.drive", energy_storage = "peripherals.energy_storage",
  fluid_storage = "peripherals.fluid_storage", inventory = "peripherals.inventory", modem = "peripherals.modem",
  monitor = "peripherals.monitor", printer = "peripherals.printer", redstone_relay = "peripherals.redstone_relay",
  speaker = "peripherals.speaker", turtle = "peripherals.turtle"}

local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;")) end

function P.page()
  local names = peripheral.getNames()
  table.sort(names)
  local out = {"<title>" .. t("peripherals.title") .. "</title><style>body{margin:0;background:#1c1917;color:#fafaf9}h3{color:#ff9233;margin:8px 16px}" ..
    "p{margin:0 16px}small{color:#a8a29e}</style><h3>" .. t("peripherals.title") .. " (" .. #names .. ")</h3>"}
  for _, name in ipairs(names) do
    local kinds = {peripheral.getType(name)}
    for i, kind in ipairs(kinds) do kinds[i] = esc(KNOWN[kind] and t(KNOWN[kind]) or kind) end
    out[#out + 1] = "<p>" .. esc(name) .. " <small>" .. table.concat(kinds, ", ") .. "</small></p>"
  end
  if #names == 0 then out[#out + 1] = "<p>" .. t("peripherals.none") .. "</p>" end
  return table.concat(out)
end

return P
