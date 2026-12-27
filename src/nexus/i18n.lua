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

return I
