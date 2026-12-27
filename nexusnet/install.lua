-- NexusNet installer: downloads the program and installs it, without questions.
-- Argument: lab (central computer) or pc (the others; the default).
local URL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/nexusnet.lua"
local PATH = "/server/nexusnet.lua"

-- Texts shown on screen: Portuguese, unless the setting nexus.lang is "en"
local TEXTS = {
    no_http = { en = "The HTTP API is disabled on this server.", pt = "A API HTTP est\225 desativada neste servidor." },
    download_failed = { en = "Could not download: {err}", pt = "N\227o consegui baixar: {err}" },
    incomplete_download = { en = "The download came incomplete. Try again.", pt = "O download veio incompleto. Tente de novo." },
    no_space = { en = "Could not write: out of disk space.", pt = "N\227o consegui gravar: sem espa\231o em disco." },
    not_finished = { en = "The installation did not finish.", pt = "A instala\231\227o n\227o terminou." },
}

-- The language is read when the text is shown
local function t(key, args)
    local lang = settings.get("nexus.lang") == "en" and "en" or "pt"
    return (TEXTS[key][lang]:gsub("{(%w+)}", function(name) return tostring(args[name]) end))
end

if not http then error(t("no_http"), 0) end
local res, err = http.get(URL)
if not res then error(t("download_failed", { err = tostring(err) }), 0) end
local text = res.readAll()
res.close()
if not load(text) then error(t("incomplete_download"), 0) end

fs.makeDir("/server")
local f = assert(fs.open(PATH .. ".part", "w"))
if not pcall(function() f.write(text) f.close() end) then
    fs.delete(PATH .. ".part")
    error(t("no_space"), 0)
end
if fs.exists(PATH) then fs.delete(PATH) end
fs.move(PATH .. ".part", PATH)
if not shell.run(PATH, "install", ...) then error(t("not_finished"), 0) end
