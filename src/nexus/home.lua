-- home page. new: published version newer than the installed one; zap: computer running a Zap server
local VERSION, new, zap, t = ...
local apps = {{t("home.video"), "browser:edit:play ", t("home.video_hint")}, {t("files.title"), "browser:arquivos", t("home.files_hint")},
  {t("peripherals.title"), "browser:peripherals", t("home.peripherals_hint")}, {t("sound.title"), "browser:sound", t("home.sound_hint")},
  {t("fleet.title"), "browser:fleet", t("home.fleet_hint")}, {"NexusNet", "browser:nexusnet", t("home.nexusnet_hint")}, {"Doom", "browser:doom", t("home.doom_hint")}, {t("home.lan"), "browser:rede", t("home.lan_hint")}}
if zap then apps[#apps + 1] = {"Zap", "http://pc" .. zap .. "/", t("home.zap_hint")} end
local function links(class, list)
  local out = {'<div class="' .. class .. '">'}
  for _, l in ipairs(list) do out[#out + 1] = '<a href="' .. l[2] .. '">' .. l[1] .. (l[3] and "<small>" .. l[3] .. "</small>" or "") .. "</a>" end
  return table.concat(out) .. "</div>"
end
return [[<title>Nexus</title><style>body{margin:0;background:#1c1917;color:#fafaf9}main{max-width:720px;margin:0 auto;padding:12px 16px 0}
h1{color:#ff9233;margin:0 0 12px;font-size:28px;line-height:36px;text-align:center}a{display:block;color:#fafaf9;text-decoration:none}small{display:none;color:#a8a29e}
.q{background:#fafaf9;color:#57534e;padding:0 16px;line-height:12px;margin-bottom:12px;border-radius:4px}.new{background:#4ade80;color:#1c1917;text-align:center;margin-bottom:12px}
.app{display:grid;grid-template-columns:repeat(3,1fr);gap:12px 16px;margin-bottom:12px}.app a{background:#44403c;border-left:8px solid #ff9233;padding:0 8px}
h2{color:#a8a29e;font-size:12px;line-height:12px;margin:0;font-weight:400}.web{display:grid;grid-template-columns:repeat(3,1fr);gap:0 16px}.web a{color:#ffb67a}
p{color:#78716c;margin:12px 0 0}@media(max-width:420px){.app{gap:0 16px}}@media(max-width:360px){.app{gap:0 8px}.app a{padding:0}}@media(min-width:900px){small{display:block}main{padding-top:72px}h1{font-size:48px;line-height:60px;margin-bottom:24px}.q{padding:12px 16px;margin-bottom:36px}
.app{margin-bottom:36px;grid-template-columns:repeat(]] .. #apps .. [[,1fr)}.app a{padding:12px 16px}h2{margin-bottom:12px}.web{gap:12px 16px}}</style><main>]]
  .. (new and '<a class=new href="browser:update">' .. t("home.update", {version = new}) .. "</a>" or "")
  .. '<h1>Nexus</h1><a class=q href="browser:edit:">' .. t("home.search") .. "</a>"
  .. links("app", apps)
  .. "<h2>" .. t("home.sites") .. "</h2>"
  .. links("web", {{"YouTube", "https://www.youtube.com/"}, {"SoundCloud", "https://soundcloud.com/"}, {t("home.wikipedia"), t("home.wikipedia_url")},
    {"Minecraft Wiki", "https://minecraft.wiki"}, {"CC: Tweaked", "https://tweaked.cc"}, {"Hacker News", "https://news.ycombinator.com"},
    {"DuckDuckGo", "https://html.duckduckgo.com/html/"}})
  -- bilingual on purpose: it must be found by someone who cannot read the language in use
  .. "<p>" .. t("home.version", {version = VERSION}) .. ' \183 <a style="display:inline;color:#ffb67a" href="browser:lang">Idioma/Language</a></main>'
