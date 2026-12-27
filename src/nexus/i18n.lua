-- texts on screen, in the language of the setting nexus.lang
local DIR = ... -- the Nexus folder; the installer has none and only uses format()
local env = _ENV or getfenv()
local I = {}
local lang, texts, english

local function load_(name)
  local f = loadfile(DIR .. "/lang/" .. name .. ".lua", nil, env)
  return f and f() or {}
end

function I.lang() return settings.get("nexus.lang") == "pt" and "pt" or "en" end

function I.format(text, args)
  return (text:gsub("{(%w+)}", function(name) return tostring(args[name]) end))
end

function I.t(key, args)
  if lang ~= I.lang() then lang, texts, english = I.lang(), load_(I.lang()), nil end
  local text = texts[key]
  if not text then -- only the language in use stays in memory until a key is missing from it
    english = english or lang == "en" and texts or load_("en")
    text = english[key] or key
  end
  return args and I.format(text, args) or text
end

-- the relay sends "[code name=value] English text": the text of relay.<code> when there is one, else the English
function I.relay(message)
  local code, args, text = message:match("^%[([%w_]+)([^%]]*)%] (.*)$")
  if not code then return message end
  local key, values = "relay." .. code, {}
  for name, value in args:gmatch(" (%w+)=(%S*)") do
    value = value:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
    values[name] = I.relay(value) -- a message inside another
  end
  local found = I.t(key, values)
  return found == key and text or found
end

-- the text nodes of a page the relay built; only known codes, so a title such as "[MV] Song" stays
function I.page(html)
  return (html:gsub(">(%[([%l%d_]+)[^%]<]*%] [^<]*)", function(message, code)
    if I.t("relay." .. code) == "relay." .. code then return nil end
    return ">" .. I.relay(message):gsub("<", "&lt;")
  end))
end

return I
