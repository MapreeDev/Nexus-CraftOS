-- web: a browser with real HTML and CSS, on the computer and on the monitors
local DIR = NEXUS_DIR or "/nexus"
-- game network (ws/http on pcN): replaces CraftOS's http, which cannot see other computers
local net = assert(loadfile(DIR .. "/net.lua", nil, _ENV))()
local http = net.wrap(http)
local os = setmetatable({pullEvent = net.pull}, {__index = os})
-- a single jar of cookies and localStorage for navigation, forms and scripts; what expires stays on disk
local data = assert(loadfile(DIR .. "/sitedata.lua", nil, _ENV))("/.nexus-dados")
local W = assert(loadfile(DIR .. "/webnet.lua", nil, _ENV))(http, data)
local E = assert(loadfile(DIR .. "/engine/init.lua", nil, _ENV))(DIR .. "/engine")
local sound = assert(loadfile(DIR .. "/sound.lua", nil, _ENV))()
local i18n = assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR)
local native = term.current()
local floor, max, min = math.floor, math.max, math.min

-- version: the published one is read as text, never run
local VERSION = dofile(DIR .. "/version.lua")
local VERSION_URL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/nexus/version.lua"
local newer -- published version, when newer than the installed one
local function home(zap)
  os.queueEvent("web_scout") -- look again for a Zap (scout)
  return assert(loadfile(DIR .. "/home.lua", nil, _ENV))(VERSION, newer, zap, i18n.t)
end
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub('"', "&quot;")) end
local function errorHtml(url, msg)
  return '<title>' .. i18n.t("web.error_title") .. '</title><style>body{margin:16px;background:#1c1917;color:#fafaf9}h3{color:#f87171}a{background:#ff9233;color:#1c1917;padding:8px;display:inline-block}</style><h3>' .. i18n.t("web.open_failed") .. '</h3><p>'
    .. esc(url) .. "<p>" .. esc(msg) .. '<p><a href="' .. esc(url) .. '">' .. i18n.t("web.try_again") .. '</a>'
end

-- ===== NexusNet: /shared folder across computers =====
local NET_INSTALL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/install.lua"
local netRole -- "lab" or "pc": what to install when the browser closes
local function readTable(path)
  local ok, t = pcall(function()
    local f = fs.open(path, "r")
    local s = f.readAll()
    f.close()
    return textutils.unserialize(s)
  end)
  return ok and type(t) == "table" and t or nil
end
local function netPage()
  local cfg, st = readTable("/nexusnet.cfg"), readTable("/nexusnet.status")
  local role = cfg and (cfg.role == "server" and "lab" or "pc")
  local out = {[[<style>body{margin:0;background:#1c1917;color:#fafaf9}h1{color:#ff9233;text-align:center;margin:16px}p{margin:0 16px 16px}
.k{background:#4ade80;color:#1c1917;padding:8px;text-align:center;display:block;margin:0 16px 16px}.o{background:#60a5fa}.s{color:#a8a29e}</style>
<title>NexusNet</title><h1>NexusNet</h1>]]}
  local function add(s) out[#out + 1] = s end
  if not role then add("<p>" .. i18n.t("web.net_intro"))
  else
    add("<p>" .. i18n.t(role == "lab" and "web.net_this_is_lab" or "web.net_uses_lab"))
    add("<p>" .. esc(st and st.text or i18n.t("web.net_reboot_to_start")))
    local ok, names = pcall(fs.list, "/shared")
    if ok then
      local list = {}
      for i = 1, min(#names, 12) do list[i] = esc(names[i]) end
      if #names > 12 then list[13] = i18n.t("web.net_and_more", {n = #names - 12}) end
      add("<p>" .. i18n.t("web.net_in_shared", {list = #names == 0 and i18n.t("web.net_shared_empty") or table.concat(list, ", ")}))
    end
  end
  if role ~= "pc" then add("<a class=k href=\"browser:net:" .. (role and "pc" or "lab") .. "\">" .. i18n.t(role and "web.net_stop_being_lab" or "web.net_make_lab") .. "</a>") end
  if role ~= "lab" then add("<a class=\"k o\" href=\"browser:net:" .. (role and "lab" or "pc") .. "\">" .. i18n.t(role and "web.net_switch_to_lab" or "web.net_create_shared") .. "</a>") end
  add("<p class=s>" .. i18n.t("web.net_modem_note"))
  return table.concat(out)
end

-- ===== YouTube and SoundCloud =====
-- SoundCloud: first parts of an address that are not an artist, and second parts that are not a track
local NOT_ARTIST, NOT_TRACK = {}, {}
for w in ("charts discover download imprint jobs login logout messages mobile notifications pages people popular search settings signin signup stations stream tags terms-of-use upload you"):gmatch("%S+") do NOT_ARTIST[w] = true end
for w in ("albums comments followers following likes popular-tracks reposts sets tracks"):gmatch("%S+") do NOT_TRACK[w] = true end
local function soundcloud(path)
  local q = path:match("^/search[^?]*%?.-q=([^&#]*)")
  if q then return "page", "/sc/search?q=" .. q end
  path = path:gsub("[?#].*", ""):gsub("/+$", ""):lower()
  if path == "" or path == "/discover" then return "page", "/sc/home" end
  local artist, rest = path:match("^/([%w_%-]+)(.*)$")
  if not artist or NOT_ARTIST[artist] then return end
  local track = rest:match("^/([%w_%-]+)$")
  if track and not NOT_TRACK[track] then return "video", "sc=" .. artist .. "/" .. track end
  if rest:match("^/sets/[%w_%-]+$") then return "page", "/sc/list?p=" .. artist .. rest end
  if rest == "" or rest == "/tracks" or rest == "/popular-tracks" then return "page", "/sc/list?p=" .. artist end
end
-- returns "video", what the relay opens  or  "page", path on the relay  or  nothing
local function streaming(u)
  local host, path = u:match("^https?://([^/?]+)(.*)$")
  if not host then return end
  host = host:lower():gsub("^www%.", ""):gsub("^m%.", "")
  local id
  if host == "soundcloud.com" then return soundcloud(path) end
  if host == "youtu.be" then id = path:match("^/([%w_%-]+)")
  elseif host ~= "youtube.com" then return
  elseif path:match("^/watch%?") then id = path:match("[?&]v=([%w_%-]+)")
  else id = path:match("^/shorts/([%w_%-]+)") or path:match("^/embed/([%w_%-]+)") end
  if id and #id == 11 then return "video", "v=" .. id end
  if path == "" or path == "/" then return "page", "/home" end
  local q = path:match("^/results%?.-search_query=([^&]*)")
  if q then return "page", "/search?q=" .. q end
  local list = path:match("^/playlist%?.-list=([%w_%-]+)")
  if list then return "page", "/list?p=" .. list end
  local channel = path:match("^/(@[^/?#]+)") or path:match("^/(channel/[^/?#]+)") or path:match("^/(c/[^/?#]+)") or path:match("^/(user/[^/?#]+)")
  if channel then return "page", "/list?c=" .. channel end
end
local nav = {doc = {}, mods = {}}
nav.frame = assert(loadfile(DIR .. "/frame.lua", nil, _ENV))()
-- parts loaded only when used (media, files)
function nav.mod(name)
  nav.mods[name] = nav.mods[name] or assert(loadfile(DIR .. "/" .. name .. ".lua", nil, _ENV))(W, i18n.t)
  return nav.mods[name]
end
local function address(s)
  -- "play X": opens the video at address X, or searches X on YouTube
  local p = s:match("^%s*[pP][lL][aA][yY] +(.-)%s*$")
  if p and p ~= "" then
    if not p:find("^https?://") and (p:find(" ") or not p:match("^[%w%-]+%.[%w%.%-]+")) then
      return "https://www.youtube.com/results?search_query=" .. W.urlencode(p)
    end
    nav.auto = W.normalize(p)
    return nav.auto
  end
  if s:lower():match("^%s*nexusnet%s*$") then return "local/nexusnet" end
  local q = s:match("^%s*[yY][tT] +(.-)%s*$")
  if q and q ~= "" then return "https://www.youtube.com/results?search_query=" .. W.urlencode(q) end
  q = s:match("^%s*[sS][cC] +(.-)%s*$")
  if q and q ~= "" then return "https://soundcloud.com/search?q=" .. W.urlencode(q) end
  if not s:find("://") and net.parse("http://" .. s) then return "http://" .. s end
  -- ws://zap.local in the bar opens the site: the page makes the connection itself
  local ws = s:match("^%s*wss?(://.*)$")
  if ws and net.parse("http" .. ws) then return "http" .. ws end
  return W.normalize(s)
end

-- ===== state =====
local views = {}                       -- screens: {t=, w=, h=, touch=name}
local identity = assert(loadfile(DIR .. "/identity.lua", nil, _ENV))(DIR, function() return views end, net)
local url, status = "local/home", ""
local key = url                        -- key of the current page in "saved"
local parsed                           -- page read (used to redraw at another size)
local back, fwd = {}, {}
-- navigation inside the same page (#anchor, pushState): nav.doc identifies the open document
local gen, job, alive = 0, nil, true
local running                          -- job the worker is running (to cancel)
local video                            -- {query, relay, leave} of the video in the player: the page is not drawn meanwhile
local js                               -- page with an active script: {p, R, D, wait, tasks, dirty}
local F                                -- forms (engine/forms.lua), created with the controls
local cssCache, cssOrder = {}, {}

-- zoom per screen, like Chrome's Ctrl+; kept in settings
local ZOOMS = {75, 100, 125, 150, 200}
local function savedZoom(name)
  local t = settings.get("nexus.zoom")
  return type(t) == "table" and t[name or "pc"] or 100
end
local function detect()
  local old = {}
  for _, v in ipairs(views) do old[v.touch or "pc"] = v end
  local new = {}
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "monitor") then
      local m = peripheral.wrap(name)
      local ok, w, h = pcall(function() m.setTextScale(0.5) return m.getSize() end)
      if ok and w >= 15 and h >= 5 then new[#new + 1] = {t = nav.frame.wrap(m), w = w, h = h, touch = name} end
    end
  end
  table.sort(new, function(a, b) return a.w > b.w end)
  local w, h = native.getSize()
  new[#new + 1] = {t = nav.frame.wrap(native), w = w, h = h}
  local same = #new == #views
  for _, v in ipairs(new) do
    local o = old[v.touch or "pc"]
    if o then v.page, v.scroll = o.page, o.scroll end
    if not (o and o.w == v.w and o.h == v.h) then same = false end
    v.scroll, v.zoom = v.scroll or 0, savedZoom(v.touch)
  end
  views = new
  return not same
end

-- ===== drawing =====
local HEX = "0123456789abcdef"
local DEF = {0xF0F0F0, 0x111111, 0xFF9233, 0x78716C}
local function lum(c) return 0.3 * floor(c / 65536) + 0.59 * (floor(c / 256) % 256) + 0.11 * (c % 256) end
local function pad(s, n) s = s:sub(1, max(0, n)) return s .. (" "):rep(n - #s) end
local function line(v, y, s, f, b)
  v.t.setCursorPos(1, y)
  s = pad(s, v.w)
  v.t.blit(s, f:rep(v.w), b:rep(v.w))
end
local function chrome(v)
  if video then return end
  local dark, light = v.dark or "f", v.light or "0"
  local shown = url:gsub("^local/%w+$", ""):gsub("^https?://", ""):gsub("^([^/]+)/$", "%1")
  local room = v.w - 9
  if shown == "" then shown = i18n.t("web.address_placeholder") end
  line(v, 1, " < > R " .. pad(shown, room), light, dark)
  F.drawBar(v, 8, room, light, dark)
  local pg = v.page
  local pos = pg and pg.h > v.h - 2 and floor(100 * v.scroll / max(1, pg.h - v.h + 2)) .. "%" or ""
  local st = status ~= "" and status or (pg and pg.title or "")
  if status == "" and pg and pg.verified ~= nil then st = (pg.verified and i18n.t("web.verified_tag") or i18n.t("web.unverified_tag")) .. " " .. st end
  local zoom = v.w >= 26 and " -  " .. pad(v.zoom .. "%", 4) .. "  + " or ""
  local mid = pad(" ^  v  " .. E.show(st), v.w - #pos - 1 - #zoom)
  line(v, v.h, mid .. pos .. " " .. zoom, light, dark)
  -- may be private: never on a monitor
  if nav.note and not v.touch then line(v, v.h, " " .. E.show(nav.note), light, dark) end
  F.caret(v)
end
local function setPalette(v, st)
  local pal = st and st.pal or DEF
  local di, li
  for i = 1, #pal do
    if not di or lum(pal[i]) < lum(pal[di]) then di = i end
    if not li or lum(pal[i]) > lum(pal[li]) then li = i end
  end
  for i = 1, 16 do pcall(v.t.setPaletteColour, 2 ^ (i - 1), pal[i] or 0) end
  -- page without contrast (only light or only dark): use the spare palette colors on the bar
  if lum(pal[li]) - lum(pal[di]) < 90 and #pal <= 14 then
    di, li = 15, 16
    pcall(v.t.setPaletteColour, 2 ^ 14, 0x1C1917)
    pcall(v.t.setPaletteColour, 2 ^ 15, 0xFAFAF9)
  end
  v.dark, v.light = HEX:sub(di, di), HEX:sub(li, li)
end
-- ready strip covering what is on screen now (half a screen of margin on each side)
local wantImg
local function strip(pg, top, rows)
  local a, b = top + 1, min(pg.h, top + rows)
  local st = pg.strip
  if st and st.a <= a and st.b >= b and st.fr == pg.fr then return st end
  local m = floor(rows / 2)
  st = E.strip(pg, max(1, a - m), max(a, min(pg.h, b + m)), wantImg, a, b)
  pg.strip = st
  return st
end
local function body(v)
  if video then return end
  local pg = v.page
  local rows = v.h - 2
  local st = pg and strip(pg, v.scroll, rows)
  local fresh = pg and v.strip ~= st
  if fresh then setPalette(v, st) v.strip = st end
  local map = js and js.gpu and pg and js.gpu.palette(v, pg, st) -- with a <canvas> drawn by the GPU on screen
  if fresh or v.repaint then v.repaint = nil chrome(v) end
  if not pg then
    for y = 2, v.h - 1 do line(v, y, "", v.light or "0", v.dark or "f") end
    F.draw(v)
    identity.draw(v)
    return
  end
  local side = max(0, floor((v.w - pg.w) / 2))
  local rest = max(0, v.w - side - pg.w)
  local d = v.dark
  for r = 1, rows do
    local y = r + v.scroll
    v.t.setCursorPos(1, r + 1)
    if st.text[y] then
      local a, z = (" "):rep(side), (" "):rep(rest)
      local da, dz = d:rep(side), d:rep(rest)
      local fg, bg = st.fg[y], st.bg[y]
      if map then fg, bg = fg:gsub(".", map), bg:gsub(".", map) end
      v.t.blit(a .. st.text[y] .. z, da .. fg .. dz, da .. bg .. dz)
    else
      local l = st.bg[st.b]:sub(-1)
      l = map and map[l] or l
      v.t.blit((" "):rep(v.w), d:rep(v.w), d:rep(side) .. l:rep(v.w - side - rest) .. d:rep(rest))
    end
  end
  F.draw(v)
  if pg.media then pg.media:draw(v, pg, nav.boxes(pg)) end
  if js and js.gpu then js.gpu.draw(v, pg) end
  identity.draw(v)
end
local function onAll(fn) for _, v in ipairs(views) do pcall(fn, v) end end
local function drawAll() if video then return end onAll(function(v) v.t.setCursorBlink(false) v.strip = nil if not v.page then setPalette(v) end body(v) chrome(v) end) end
local function drawBars() onAll(chrome) end
local function setStatus(s) status = s drawBars() end
-- parts not in the install (get.lua): downloaded the first time; returns the reason if it fails.
-- if the published version changed, the whole Nexus was updated and the browser reopens
function nav.part(key)
  local ok, why = assert(loadfile(DIR .. "/get.lua", nil, _ENV))().need(key, setStatus)
  if ok == "updated" then nav.reopen, alive, why = true, false, i18n.t("web.nexus_updated") os.queueEvent("web_part") end
  if ok ~= true then return why end
end
E.need = nav.part

-- ===== loading =====
local last, light = 0, 0
local CANCEL = {}
local scripting    -- scripts coroutine: only it can yield in the middle of JS
local reply
local INPUT = {char = true, key = true, key_up = true, paste = true, mouse_click = true, mouse_up = true, mouse_drag = true, mouse_scroll = true, monitor_touch = true, web_scroll = true}
local function tick(k)
  if k then light = light + 1 if light < 60 then return end light = 0 end
  local now = os.epoch("utc")
  if now - last > 40 then
    if running and running.gen ~= gen then error(CANCEL, 0) end
    os.queueEvent("web_tick")
    -- in the scripts coroutine (it also redraws the screen) filtering the event would drop the replies
    -- in the input coroutine (focus redraws the page), typed events go back to the queue
    local typed = {}
    repeat
      local e = {os.pullEvent()}
      if coroutine.running() == scripting then reply(e)
      elseif coroutine.running() == nav.ui and INPUT[e[1]] then typed[#typed + 1] = e end
    until e[1] == "web_tick"
    for _, e in ipairs(typed) do os.queueEvent(table.unpack(e)) end
    last = os.epoch("utc")
  end
end
local HEAD = {["User-Agent"] = "Mozilla/5.0 (compatible; CCTextBrowser/2.0)", ["Accept-Language"] = "pt-BR,pt;q=0.9,en;q=0.8"}
local function ask(u) return pcall(http.request, {url = u, headers = HEAD, binary = true, timeout = 8}) end
local function loadCss(base, hrefs)
  local out, wait, left = {}, {}, 0
  for _, href in ipairs(hrefs) do
    local u = W.resolve(base, href)
    if u and cssCache[u] then out[href] = cssCache[u]
    elseif u and not wait[u] then wait[u] = {href} left = left + 1 ask(u)
    elseif u then table.insert(wait[u], href) end
  end
  local tm = os.startTimer(18)
  while left > 0 do
    local e, u, r = os.pullEvent()
    if e == "timer" and u == tm then break end
    if wait[u] and (e == "http_success" or e == "http_failure") then
      local s = ""
      if e == "http_success" then s = W.decode(r.readAll() or "") r.close() end
      -- url() is relative to the stylesheet, not the page
      s = s:gsub("url%(%s*([\"']?)([^\"'%)]+)%1%s*%)", function(q, p)
        local full = p:sub(1, 5) ~= "data:" and W.resolve(u, p)
        return full and "url(" .. q .. full .. q .. ")"
      end)
      if s ~= "" then
        cssCache[u] = s
        cssOrder[#cssOrder + 1] = u
        if #cssOrder > 10 then cssCache[table.remove(cssOrder, 1)] = nil end
      end
      for _, href in ipairs(wait[u]) do out[href] = s end
      wait[u] = nil
      left = left - 1
    end
  end
  return out
end

-- ===== images: only the ones on screen, several at once =====
local start
local ready = {}      -- decoded photos (shared by both screens)
local born, notes = 0, {}
local function note(s) if #notes < 80 then notes[#notes + 1] = ("%.2f "):format((os.epoch("utc") - born) / 1000) .. s end end
local pics, bytes, byteSize, queue, flying, nfly = {}, {}, 0, {}, {}, 0
local STEPS = {128, 256, 384, 640, 750, 828, 1080, 1200, 1920}
function wantImg(b, w, h, tw, th)
  local id = b.svg and tostring(b.n) or b.src
  local key = id .. "|" .. tw .. "x" .. th
  local p = pics[key]
  if not p then
    local src = b.src or b.svg and E.S.external(b.svg) -- a <use> from another file also has to be downloaded
    p = {b = b, w = w, h = h, tw = tw, th = th, url = src and W.resolve(url, src)}
    pics[key] = p
    if p.url then
      -- Next.js serves the size we ask for
      local a, name, z = p.url:match("^(.*/_next/image%?url=([^&]+)&w=)%d+(.*)$")
      if a then
        local need = 0.8 * E.V.zoom * max(w, b.aw and b.ah and b.s.fit == "cover" and h * b.aw / b.ah or 0)
        if name:lower():find("png") then need = 1.25 * tw * need / w end
        local pick = STEPS[#STEPS]
        for i = #STEPS, 1, -1 do if STEPS[i] >= need * 0.95 then pick = STEPS[i] end end
        -- another screen already asked for a bigger copy: the same copy serves both
        pick = max(pick, pics[a .. z] or 0)
        pics[a .. z] = pick
        p.alt = p.url
        p.url = a .. pick .. z
      end
    end
    if p.url or b.svg then queue[#queue + 1] = p os.queueEvent("web_img") end
  end
  return p.img
end
local function imager()
  local n0, again = 0, false
  local function take(e)
    local u = e[2]
    if (e[1] == "http_success" or e[1] == "http_failure") and flying[u] then
      flying[u] = nil
      nfly = nfly - 1
      local s = ""
      if e[1] == "http_success" then s = e[3].readAll() or "" e[3].close() end
      if byteSize > 3000000 then bytes, byteSize = {}, 0 end
      note(e[1] .. " " .. u:sub(-50) .. " " .. #s)
      bytes[u] = s
      byteSize = byteSize + #s
      again = true -- may have arrived during a decode: the queue must be checked again
    end
  end
  local function itick()
    local now = os.epoch("utc")
    if now - n0 < 40 then return end
    os.queueEvent("img_tick")
    while true do
      local e = {os.pullEvent()}
      if e[1] == "img_tick" then break end
      if e[1] == "web_img" then again = true end
      take(e)
    end
    n0 = os.epoch("utc")
  end
  -- relay: a photo brought its own size; waits for the ones still pending before the remount
  local shown, dirty, relay = 0, false, false
  while true do
    local rest, did = {}, false
    local q = queue
    queue = {}
    for _, p in ipairs(q) do
      if p.url and not bytes[p.url] then
        if not flying[p.url] and nfly < 10 then
          note("request " .. p.url:sub(-50))
          if ask(p.url) then flying[p.url] = true nfly = nfly + 1 else bytes[p.url] = "" end
        end
        rest[#rest + 1] = p
      else
        local s = p.b.svg or bytes[p.url]
        if p.url and p.b.svg then s = E.S.sprite(s, bytes[p.url]) end
        if s == "" and p.alt then p.url, p.alt = p.alt, nil rest[#rest + 1] = p
        elseif s ~= "" then
          local t0 = os.epoch("utc")
          local raw = p.url and ready[p.url]
          -- a saved copy is only used if it was made for an equal or bigger size
          if raw and raw.w < raw.nw and (raw.tw < p.tw or raw.th < p.th) then raw = nil end
          local ok, im = true, raw
          if not raw then ok, im = pcall(E.decode, s, p.w, p.h, p.tw, p.th, p.b.s.color, itick) end
          if ok and im and not im.exact then
            if p.url and not raw then ready[p.url], im.tw, im.th = im, p.tw, p.th end
            local nw, nh = im.nw, im.nh
            im = E.resample(im, p.tw, p.th, p.b.s.fit, itick)
            im.nw, im.nh = nw, nh
          end
          note(("%s %s %d ms"):format(ok and im and "ok" or "no support", tostring(p.url or "svg"):sub(-50), os.epoch("utc") - t0))
          if ok and im then
            p.img = im
            did = true
            local at = p.b.n.attrs
            if im.nw and not (p.b.aw or p.b.ah) and type(p.b.s.w) == "nil" and type(p.b.s.h) == "nil" and not at.width then
              at.width, at.height, relay = tostring(im.nw), tostring(im.nh), true
            elseif im.nw and im.nh > 0 and not at.nxratio and not ((p.b.aw or p.b.s.w) and (p.b.ah or p.b.s.h)) then -- one side missing: the other follows the photo's ratio
              at.nxratio, relay = im.nw / im.nh, true
            end
          end
        end
      end
    end
    for _, p in ipairs(queue) do rest[#rest + 1] = p end
    queue = rest
    if relay and #rest == 0 then relay = false start({redraw = true})
    elseif did then
      dirty = true
      -- group several photos into one redraw
      if #queue == 0 or os.epoch("utc") - shown > 1200 then
        for _, v in ipairs(views) do if v.page then v.page.strip = nil end end
        onAll(body)
        shown, dirty = os.epoch("utc"), false
      end
    end
    if #queue == 0 then
      if dirty then for _, v in ipairs(views) do if v.page then v.page.strip = nil end end onAll(body) dirty = false end
      if did then
        note("done")
        pcall(function() local f = fs.open(DIR .. "/tempos.log", "w") f.write(table.concat(notes, "\n")) f.close() end) -- a full disk does not crash it
      end
      os.queueEvent("web_pics")
    end
    -- new request that arrived during the decode: serve it without waiting for another signal
    if again then again = false os.queueEvent("web_img") end
    local e = {os.pullEvent()}
    take(e)
    while e[1] ~= "web_img" and not (e[1] == "http_success" or e[1] == "http_failure") do e = {os.pullEvent()} take(e) end
  end
end
-- point of the page at the top: the HTML node, its letters before it, and its distance to the top
local function spots(pg, visit)
  local ch, seen = 12 / pg.zoom, {}
  local function walk(fr, y, n)
    n = fr.b.n or n
    if n and fr.b.repl and visit(n, 0, 1, y) then return true end
    for _, r in ipairs(fr.runs) do
      if n then
        local at = seen[n] or 0
        seen[n] = at + #r.t
        if visit(n, at, #r.t, y + r.y) then return true end
      end
    end
    for _, k in ipairs(fr.kids) do if walk(k.f, y + k.y, n) then return true end end
  end
  walk(pg.fr, 0)
  return ch
end
local function anchor(v)
  local pg = v.page
  if not pg or v.scroll == 0 then return end
  local top, best = v.scroll * 12 / pg.zoom, nil
  spots(pg, function(n, at, len, y)
    if y >= top - 1 and (not best or y < best.y) then best = {n = n, at = at, y = y} end
  end)
  if best then best.d = (best.y - top) * pg.zoom end -- distance on screen
  return best
end
local function restore(v, pg)
  local a, y = v.anchor, nil
  v.anchor = nil
  if not a then return end
  local ch = spots(pg, function(n, at, len, at_y)
    if n == a.n and a.at < at + len then y = at_y return true end
  end)
  if y then v.scroll = floor((y - a.d / pg.zoom) / ch + 0.5) end
end
-- a script locked the page scroll (modal dialog, drawer)
local function locked(n)
  for _, c in ipairs(n.children) do
    if (c.tag == "html" or c.tag == "body") and ((c.attrs.style or ""):find("overflow:%s*hidden") or locked(c)) then return true end
  end
end
-- measure: only lays out the main screen, for a script; the next call takes that layout (laid) and draws it
local function render(p, ready_, quiet, measure, laid)
  -- each width has its own drawing; the computer uses the monitor's when it fits
  -- the monitor comes first: ready_() tells that the page is ready before drawing the computer's
  local made, told = laid and {[laid.key] = laid.pg} or {}, quiet or false
  if not measure then
    F.page(p.root, quiet)
    if p.media then p.media:update(p.root) end
  end
  p.fragment = url:match("#(.+)$")
  for i, v in ipairs(views) do
    local cols = v.w
    -- what is fixed stays where the screen was when the lock came: the wheel then moves over it
    v.pin = locked(p.root) and (v.pin or v.scroll) or nil
    if not v.touch and views[1].touch and views[1].w <= v.w then cols = views[1].w end
    local key = cols .. "|" .. v.zoom
    local pg = made[key]
    if not pg then
      if ready_ and not told and not v.touch and i > 1 then
        v.page = nil
        ready_()
        told = true
      end
      local o = {cols = cols, top = (v.pin or 0) * 1200 / v.zoom, zoom = v.zoom / 100, rows = max(3, v.h - 2), tick = not quiet and tick or nil, status = told and function() end or setStatus}
      local ok, r = pcall(E.render, p, o)
      if not ok then
        if r == CANCEL then error(CANCEL, 0) end
        -- CSS the engine could not handle: show without style instead of failing
        local plain = {}
        for k, x in pairs(p) do plain[k] = x end
        plain.sheets = {}
        local ok2, r2 = pcall(E.render, plain, o)
        if r2 == CANCEL then error(CANCEL, 0) end
        if not ok2 then error(r, 0) end
        r = r2
        r.title = i18n.t("web.unstyled_tag") .. " " .. (r.title or "")
      end
      pg = r
      pg.home, pg.net, pg.files, pg.data, pg.sound, pg.fleet, pg.media, pg.verified = p.home, p.net, p.files, p.data, p.sound, p.fleet, p.media, p.verified
      made[key] = pg
    end
    v.page = pg
    if measure then return {key = key, pg = pg} end
    restore(v, pg)
    v.scroll = max(0, min(v.scroll, pg.h - v.h + 2))
    pcall(body, v)
    if told then pcall(chrome, v) end
  end
  -- the script's matchMedia uses the main screen
  E.viewport(views[1].w, max(3, views[1].h - 2), views[1].zoom / 100)
end
local function parse(html, u)
  return E.parse({js = settings.get("nexus.js", true), html = html, entities = W.entities, tick = tick, status = setStatus, load = function(h) return loadCss(u, h) end})
end
local saved, savedOrder = {}, {}
-- a saved page is only used for the same widths and zooms
local function sizes()
  local t = {}
  for i, v in ipairs(views) do t[i] = v.w .. "@" .. v.zoom end
  return table.concat(t, ",")
end

-- ===== JavaScript =====
-- the engine loads only when the page has a script; any failure leaves the browser as before
local go          -- defined below
local restate      -- same, for the CSS states
local fetch = assert(loadfile(DIR .. "/fetch.lua", nil, _ENV))(data, W.resolve, HEAD)
local LIMIT = 4000
local JSTYPE = {[""] = true, ["text/javascript"] = true, ["application/javascript"] = true, module = true}
local jslines = {}
local function jslog(level, text)
  if js and level == "error" then js.failed = true end
  note("js " .. level .. ": " .. tostring(text))
  jslines[#jslines + 1] = level .. ": " .. tostring(text):sub(1, 1000)
  if #jslines > 50 then table.remove(jslines, 1) end
  pcall(function() local file = fs.open(DIR .. "/js.log", "w") file.write(table.concat(jslines, "\n")) file.close() end)
end
-- letters of text on the page
local function letters(n)
  local t = n.text and #n.text:gsub("%s+", "") or 0
  if n.tag == "script" or n.tag == "style" or n.tag == "svg" or n.tag == "head" or n.tag == "noscript" then return 0 end
  for _, c in ipairs(n.children or {}) do t = t + letters(c) end
  return t
end
-- errors never leave here; the time limit is the engine's R.budget
local function guard(fn, ...)
  local ok, a = pcall(fn, ...)
  if not ok then jslog("error", a) end
  return ok, a
end
local function emit(n, type_, init)
  if not (js and js.D) then return true end
  local function fire(t, i)
    if not (js and js.D) then return true end
    local ok, r = guard(js.D.fire, n, t, i)
    return not ok or r ~= false
  end
  if type_ ~= "keydown" then return fire(type_, init) end
  local function k() return {key = init.key, keyCode = init.keyCode, which = init.keyCode} end
  local go_on = fire(type_, k())
  -- as in browsers: Enter in a changed field fires "change", and every key release fires "keyup"
  if go_on and init.keyCode == 13 and n.dirty and n.tag == "input" then n.dirty = nil fire("change") end
  fire("keyup", k())
  return go_on
end
-- <base href> sets where relative addresses of the page start
function nav.base()
  local p = js and js.p or parsed
  local function find(n)
    for _, c in ipairs(n.children or {}) do
      if c.tag == "base" and c.attrs.href then return c.attrs.href end
      local h = (c.tag == "html" or c.tag == "head") and find(c)
      if h then return h end
    end
  end
  local href = p and find(p.root)
  return href and W.resolve(url, href) or url
end
-- request made by the page (link, form, script): it goes with Referer and counts for SameSite
function nav.follow(u, post)
  -- the form of our own sound page: this computer becomes a speaker, and nexus.lua runs speaker.lua
  if url == "local/sound" and parsed and parsed.sound and u:find("http://nexus.sound/", 1, true) == 1 then
    nav.mod("speakers").submitted(u)
    nav.speaker, alive = true, false
    return
  end
  nav.from = url:find("^https?://") and url or nil
  go(u, false, false, post)
end
-- full address, with the #fragment
function nav.resolve(u)
  local base, frag = u:match("^([^#]*)(#.*)$")
  if base == "" then return (url:gsub("#.*", "")) .. frag end
  local t = W.resolve(nav.base(), base or u)
  return t and t:gsub("#.*", "") .. (frag or "")
end
-- only the fragment changed: the page stays and the script gets "hashchange"
local function hashOnly(u)
  if not u or url:find("^local/") then return false end
  u = nav.resolve(u) or u
  if not (u:find("#", 1, true) and u:gsub("#.*", "") == url:gsub("#.*", "")) then return false end
  if u ~= url then nav.push(u) end
  if js then
    local s = js
    s.tasks[#s.tasks + 1] = function() if s.D then guard(s.D.pop, u, nil, true) end end
    os.queueEvent("web_js")
  end
  nav.toHash()
  drawBars()
  return true
end
local function hasScript(n)
  for _, c in ipairs(n.children) do
    if c.tag then
      if c.tag == "script" then if JSTYPE[(c.attrs.type or ""):lower()] then return true end end
      for k in pairs(c.attrs) do if k:sub(1, 2) == "on" then return true end end
      if c.tag ~= "svg" and hasScript(c) then return true end
    end
  end
  return false
end
-- lays out and draws what a script changed
local function repaint(s)
  local laid = s.laid
  s.laid = nil
  if not laid then E.rescan(s.p) end
  -- player created by a script on a page that declared none
  if not s.p.media and (s.p.tags.video or s.p.tags.iframe) then s.p.media = nav.mod("media").page("", s.url) end
  -- most script changes are not visible here: an identical repaint is not sent again
  nav.frame.still(views, function()
    for _, v in ipairs(views) do v.strip = nil end
    render(s.p, nil, true, false, laid)
    drawBars()
  end)
end
-- node box in the last layout (pixels)
-- node -> {x, y, width, height} in px, once per page layout
local function boxes(pg)
  if pg.at then return pg.at end
  local at = {}
  local scrollers = {}
  at.scrollers = scrollers
  local function walk(fr, x, y, fixed)
    for _, q in ipairs(fr.runs or {}) do -- inline element: only its text has a box
      local n = q.b.by
      if n and n.tag and not at[n] then at[n] = {x + q.x, y + q.y, #q.t * 8, 12} end
    end
    for _, k in ipairs(fr.kids) do
      local n = k.f.b.n
      local over = fixed or k.f.b.s.pos == "fixed"
      if n and not at[n] then at[n] = {x + k.x, y + k.y, k.f.w or 0, k.f.h or 0, f = k.f} end
      if k.f.sh then scrollers[#scrollers + 1] = {n = n, f = k.f, x = x + k.x, y = y + k.y, fixed = over} end
      walk(k.f, x + k.x, y + k.y, over)
    end
  end
  walk(pg.fr, 0, 0)
  pg.at = at
  return at
end
nav.boxes = boxes
local function boxOf(at, n)
  if at[n] then return at[n] end
  for _, c in ipairs(n.children or {}) do local b = c.tag and boxOf(at, c) if b then return b end end
end
local function rect(n)
  local pg = views[1] and views[1].page
  local b = pg and boxOf(boxes(pg), n)
  -- just inserted and not drawn yet: as in a browser, it is measured laid out
  if not b and pg and js and js.dirty and not js.laid and not video and js.D.connected(n) then
    E.rescan(js.p)
    local ok, r = pcall(render, js.p, nil, true, true)
    if ok then js.laid = r else jslog("error", r) end
    pg = views[1].page
    b = pg and boxOf(boxes(pg), n)
  end
  if b then return b[1], b[2], b[3], b[4] end
  return 0, 0, 0, 0
end
-- how much of the node shows on some screen, 0 to 1 (nil = none); up and down: margin in px
local function sight(n, up, down)
  local best
  for _, v in ipairs(views) do
    local b = v.page and boxOf(boxes(v.page), n)
    if b then
      local top, high = v.scroll * 12 / v.page.zoom, (v.h - 2) * 12 / v.page.zoom
      local a, z = max(b[2], top - up), min(b[2] + b[4], top + high + down)
      if z >= a then best = max(best or 0, b[4] > 0 and (z - a) / b[4] or 1) end
    end
  end
  return best
end
-- scrolls the box of node n to y px on every screen
function nav.scrollBox(n, y)
  n.scrolly = y
  nav.due = nav.due or {v = views[1], to = views[1].scroll}
  nav.due.box = true -- drawn with the next move, once per burst
  os.queueEvent("web_scroll")
  for _, v in ipairs(views) do
    local pg = v.page
    local b = pg and boxes(pg)[n]
    if b and b.f.sh and E.scroll(b.f, n.scrolly) then pg.at, pg.strip = nil, nil end
  end
  if js then js.look = true os.queueEvent("web_js") end -- visibility observers
end
-- height and offset of the content of the box of n, when it scrolls
function nav.scrolled(n)
  local pg = views[1] and views[1].page
  local b = pg and boxes(pg)[n]
  if b and b.f.sh then return b.f.sh, b.f.sy or 0 end
end
-- the box that d rows move: the innermost under the point (x, y) of the screen;
-- without a point, only while the page is locked, the one in the overlay
function nav.inner(v, d, x, y)
  local pg, found = v.page, nil
  if not x and not v.pin then return end
  local X, Y = x and (x - max(0, floor((v.w - pg.w) / 2)) - 0.5) * 8 / pg.zoom, y and (y - 1.5 + v.scroll) * 12 / pg.zoom
  for _, q in ipairs(boxes(pg).scrollers) do
    local f = q.f
    if (q.fixed or not v.pin) and (not x or X >= q.x and X < q.x + f.w and Y >= q.y and Y < q.y + f.h)
      and (d < 0 and (f.sy or 0) > 0 or d > 0 and (f.sy or 0) < f.sh - f.h - 0.5) then found = q end
  end
  return found
end
-- how far the screen goes, in rows: a script that locked the page under an overlay
-- only lets it move as far as an overlay too tall for the screen reaches
function nav.limits(v)
  local pg = v.page
  local top = max(0, pg.h - v.h + 2)
  if not v.pin then return 0, top end
  local cw, ch, rows = 8 / pg.zoom, 12 / pg.zoom, v.h - 2
  local covered, bottom = false, v.pin
  for _, k in ipairs(pg.fr.kids) do
    local f = k.f
    if f.b.s.pos == "fixed" then
      covered = covered or f.w >= 0.9 * pg.w * cw and f.h >= 0.9 * rows * ch
      bottom = max(bottom, math.ceil((k.y + f.e1) / ch - 0.01) - 1 - rows)
    end
  end
  if not covered then return 0, top end
  return min(v.pin, top), min(bottom, top)
end
-- element drawn at point (px, py) in page letters
local function nodeAt(pg, px, py)
  local cw, ch = 8 / pg.zoom, 12 / pg.zoom
  local X, Y, hit = (px - 0.5) * cw, (py - 0.5) * ch, nil
  local function inside(x, y, w, h) return X >= x and X < x + w and Y >= y and Y < y + h end
  -- a modal's fixed box over the point hides what is under it
  local modal, z = nil, nil
  if (js or parsed) and locked((js and js.p or parsed).root) then
    for _, k in ipairs(pg.fr.kids) do
      local kz = k.z or k.f.b.s.z or 0
      if k.f.b.s.pos == "fixed" and (not z or kz >= z) and inside(k.x, k.y, k.f.w or 0, k.f.h or 0) then modal, z = k, kz end
    end
  end
  local function reachable(n)
    while modal and n and n ~= modal.f.b.n do n = n.parent end
    return n ~= nil
  end
  for _, c in ipairs(pg.strip and pg.strip.ctls or {}) do
    if px >= c.a and px <= c.c and py >= c.b and py <= c.d and reachable(c.n) then return c.n end
  end
  -- running text has no box of its own: the drawn link points to the <a> by its address
  local href
  for _, l in ipairs(pg.strip and pg.strip.links[py] or {}) do if px >= l[1] and px <= l[2] then href = l[3] end end
  if modal and not (type(href) == "table" and reachable(href)) then href = nil end
  if type(href) == "table" then return href end
  local function walk(fr, x, y, n)
    for _, q in ipairs(fr.runs or {}) do
      if inside(x + q.x, y + q.y - ch / 6, #q.t * cw, ch * 7 / 6) then hit = q.b and (q.b.by or q.b.n) or n end
    end
    for _, k in ipairs(fr.kids or {}) do
      local own = k.f.b.n or n
      local over = inside(x + k.x, y + k.y, k.f.w or 0, k.f.h or 0)
      if own and over then hit = own end
      if over or not k.f.sh then walk(k.f, x + k.x, y + k.y, own) end -- scrolled away
    end
  end
  if modal then
    hit = modal.f.b.n
    walk(modal.f, modal.x, modal.y, hit)
  else walk(pg.fr, 0, 0) end
  while hit and not (hit.tag and hit.parent) do hit = hit.parent end
  if href then
    -- the touched point may fall outside the drawn link's box: the first one with that address counts
    local a = hit
    while a and not (a.tag == "a" and a.attrs.href == href) do a = a.parent end
    local function find(n)
      for _, c in ipairs(n.children) do
        if c.tag == "a" and c.attrs.href == href then return c end
        local r = c.tag and find(c)
        if r then return r end
      end
    end
    if not a and (js or parsed) then return find((js and js.p or parsed).root) or hit end
  end
  return hit
end
-- one request to the server, without letting CC follow the redirect (it would lose Set-Cookie and send Cookie along)
local function send(u, method, headers, body, on, prepare)
  local s = js
  -- a page talks to its own .local name only on the computer it came from
  local own = s.server and data.host(u) == data.host(s.url) and s.server
  local named = data.host(u):find("%.local$") and function(computer, h)
    if own and computer ~= own then return false end
    if prepare then prepare(computer, h) end
  end or nil
  local sends = method == "POST" or method == "PUT" or method == "PATCH" or method == "DELETE"
  local ok = (sends or method == "GET" or method == "HEAD" or method == "OPTIONS") and u:match("^https?://")
    and pcall(http.request, {url = u, headers = headers, body = sends and (body or "") or nil, method = method, binary = true, timeout = 8, redirect = false, prepare = named})
  if not ok then return on(0, "", "") end
  s.wait[u] = s.wait[u] or {}
  table.insert(s.wait[u], on)
end
local function request(u, method, body, headers, cb, cred)
  local s = js
  u = u:gsub("#.*", "")
  if W.isMedia(u) and nav.mod("media").saw(s.p, u, s.url) and not s.dirty then s.dirty, s.laid = true, nil os.queueEvent("web_js") end
  fetch(s.url, {url = u, method = method, body = body, headers = headers, cred = cred}, send, function(...)
    local args = {...}
    local task = function() cb(table.unpack(args, 1, 5)) end
    s.answers[task] = u
    s.tasks[#s.tasks + 1] = task
    os.queueEvent("web_js")
  end)
end
function reply(e)
  local s = js
  if s and s.gpu and s.gpu.event(e) then return end
  local list = s and s.wait[e[2]]
  if not list or (e[1] ~= "http_success" and e[1] ~= "http_failure") then return end
  -- one request, one reply: two POSTs to the same address do not share the first
  local first = table.remove(list, 1)
  if not list[1] then s.wait[e[2]] = nil end
  local r = e[1] == "http_success" and e[3] or e[4]
  local code, text, kind, got, computer = 0, "", "", nil, nil
  if r then
    pcall(function()
      code = r.getResponseCode()
      local raw = r.readAll() or ""
      text = W.decode(raw)
      got = r.getResponseHeaders()
      kind = got["Content-Type"] or got["content-type"] or ""
      computer = r.getComputer and r.getComputer()
      -- the card opens the image: it needs the bytes as they came, not the text
      if s.gpu and kind:find("^image/") then s.raw = s.raw or {} s.raw[s.R.bytes.utf8(text)] = raw end
      r.close()
    end)
  end
  first(code, text, kind, got, computer)
end
-- limits on a page's scripts, in bytes
local SCRIPT_MAX, SCRIPTS_MAX = 400000, 1500000
local function fits(s, code, u, quiet)
  if #code > SCRIPT_MAX or s.total + #code > SCRIPTS_MAX then
    jslog("warn", "script too big: " .. tostring(u))
    if not quiet then setStatus(i18n.t("web.js_too_big")) end
    return false
  end
  s.total = s.total + #code
  return true
end
-- import: downloads now, yielding until the reply arrives
local function loadModule(s, spec, from)
  if not spec:find("^%.?%.?/") and not spec:find("^https?://") then return nil end
  local u = W.resolve(from:find("^https?://") and from or s.url, spec)
  if not (u and u:find("^https?://")) then return nil end
  local src = s.mods[u]
  if src == nil then
    s.deadline = s.deadline or os.epoch("utc") + 20000
    local got
    if os.epoch("utc") < s.deadline and s.total < SCRIPTS_MAX then
      request(u, "GET", nil, nil, function(code, text) got = code >= 200 and code < 300 and text or false end)
      while got == nil do
        -- the reply becomes a task: run only the ones for this address (a redirect is not the reply yet)
        for i = #s.tasks, 1, -1 do if s.answers[s.tasks[i]] == u then table.remove(s.tasks, i)() end end
        if got == nil then
          reply({os.pullEvent()})
          if s ~= js then return nil end
        end
      end
    end
    src = got and fits(s, got, u) and got or false
    s.mods[u] = src
  end
  if src then return src, u end
end
-- navigator.gpu: webgpu.lua is downloaded and loaded only when the page touches it
function nav.webgpu(s)
  if s.gpu then return s.gpu end
  if nav.part("gpu") or s ~= js then return {} end
  nav.G = nav.G or assert(loadfile(DIR .. "/gpu.lua", nil, _ENV))()
  s.gpu = assert(loadfile(DIR .. "/webgpu.lua", nil, _ENV))()(s.R, s.D, {G = nav.G, api = nexus_gpu, log = jslog, boxes = nav.boxes,
    post = function(f) s.tasks[#s.tasks + 1] = f os.queueEvent("web_js") end,
    views = function() return s == js and views or {} end, page = function() return views[1] and views[1].page end,
    target = function() return F.active() end, colors = setPalette, redraw = function() onAll(body) end,
    raw = function(t) return s.raw and s.raw[t] end})
  return s.gpu
end
local function run(s, D, n, code, u, module)
  guard(function()
    D.current = not module and n or nil
    local good, err = s.R.run(code, u, module)
    D.current = nil
    if not good then jslog("error", err) end
    s.R.jobs()
  end)
end
-- <script src> and <link rel=stylesheet> inserted by a script: fetched, then "load" or "error"
local function insertedResource(s, D, n)
  local a, sheet = n.attrs, n.tag == "link"
  if sheet and (a.rel or ""):lower() ~= "stylesheet" or not sheet and not JSTYPE[(a.type or ""):lower()] then return end
  local ref = sheet and a.href or not sheet and a.src
  local u = ref and W.resolve(s.url, ref)
  if not u then return end
  request(u, "GET", nil, nil, function(code, text)
    local ok = code >= 200 and code < 300
    if ok and sheet then
      table.insert(s.p.sheets, {css = text, href = u, media = a.media})
      D.restyle()
    elseif ok then
      -- too big to run: the load stays pending, since "error" makes frameworks give up on the page
      if not fits(s, text, u, data.host(u) ~= data.host(s.url)) then return end
      run(s, D, n, text, u, (a.type or ""):lower() == "module")
    end
    guard(D.fire, n, ok and "load" or "error", {bubbles = false})
  end)
end
local function boot(s)
  -- not in the install: the first page with scripts downloads it
  local why = nav.part("js")
  if why then return setStatus(why) end
  if s ~= js then return end
  local ok, R = pcall(function() return assert(loadfile(DIR .. "/js/init.lua", nil, _ENV))(DIR .. "/js", W.cp) end)
  if not ok then return jslog("error", R) end
  s.R, R.log, R.budget = R, jslog, LIMIT
  nav.codes = nav.codes or R.cache -- scripts already compiled are reused on the next pages
  R.cache = nav.codes
  s.total, s.mods = 0, {}
  R.loadModule = function(spec, from) return loadModule(s, spec, from) end
  local ceded = os.epoch("utc")
  R.tick = function()
    if coroutine.running() ~= scripting or os.epoch("utc") - ceded < 100 then return end
    os.queueEvent("js_tick")
    repeat local e = {os.pullEvent()} reply(e) until e[1] == "js_tick"
    ceded = os.epoch("utc")
    if s ~= js then error(setmetatable({m = "page changed"}, R.FATAL), 0) end
  end
  local origin = s.url:match("^https?://[^/]+") or s.url
  local ok2, D = guard(function()
    return assert(loadfile(DIR .. "/js/dom.lua", nil, _ENV))()(R, {
      root = s.p.root, title = s.p.title, url = s.url, css = E.C, dom = E.D, entities = W.entities, sheets = s.p.sheets, storage = data.store(data.scope(origin, s.server)), jar = {
        script = function(u) return data.script(data.scope(u, s.server)) end,
        write = function(u, line) data.write(data.scope(u, s.server), line) end}, stored = function() data.changed() end,
      parse = function(h) return E.fragment(h, W.entities) end,
      changed = function() s.moves, s.laid = (s.moves or 0) + 1, nil if not s.dirty then s.dirty = true os.queueEvent("web_js") end end,
      resolve = function(u, from)
        local base, frag = u:match("^([^#]*)(#.*)$")
        local t
        from = from or s.url
        if base == "" then t = from:gsub("#.*", "") else t = W.resolve(from, base or u) end
        return t and t:match("^https?://") and t .. (frag or "")
      end,
      navigate = function(u) if hashOnly(u) then return end s.tasks[#s.tasks + 1] = function() nav.follow(u) end os.queueEvent("web_js") end,
      -- old: state left behind by history.pushState
      address = function(u, push, old)
        if s ~= js or u:sub(1, #origin) ~= origin then return end
        if push then nav.push(u, old) else url, s.url = u, u end
        drawBars()
      end,
      history = function(d) s.tasks[#s.tasks + 1] = function() nav.go(d) end os.queueEvent("web_js") end,
      scroll = function(n, y) nav.jump(n, y) end,
      scrollPos = function() local v = views[1] return v.page and floor(v.scroll * 12 / v.page.zoom) or 0 end,
      http = request, status = setStatus, rect = rect, sight = sight, scrolled = nav.scrolled, scrollBox = nav.scrollBox,
      load = function(n) if s == js and s.D then insertedResource(s, s.D, n) end end,
      size = function()
        local v = views[1]
        E.viewport(v.w, max(3, v.h - 2), v.zoom / 100)
        return E.V.vw, E.V.vh, E.V.zoom
      end,
      focus = function(n, stay) F.focus(n, false, stay) end, active = F.active,
      submit = function(form) s.tasks[#s.tasks + 1] = function() F.page(s.p.root, true) F.send({tag = "input", attrs = {type = "hidden"}, ff = form}, true) end os.queueEvent("web_js") end,
    })
  end)
  if not ok2 then return end
  s.D = D
  D.flatten = E.S.flatten
  guard(function() assert(loadfile(DIR .. "/js/webapi.lua", nil, _ENV))()(R, D) end)
  guard(function()
    R.define(R.G(R.global, "navigator"), "gpu", {get = R.FN(function() return nav.webgpu(s).gpu end, "gpu", 0), configurable = true})
  end)
  R.hidden(R.global, "__audible", R.FN(function() return sound.active(s) end, "__audible", 0))
  -- window.nexus.ticket exists only on pages of the game network, and the ticket server is the computer
  -- the document came from (not what its name says now)
  local server = s.server
  if server then
    R.hidden(R.global, "__ticket", R.FN(function(_, challenge, done)
      local function finish(ticket, why)
        s.tasks[#s.tasks + 1] = function() R.call(done, nil, why or R.NULL, ticket) R.jobs() end
        os.queueEvent("web_js")
      end
      if type(challenge) ~= "string" or #challenge > 64 then return finish(nil, "invalid challenge") end
      identity.request(s, server, challenge, finish)
    end, "__ticket", 2))
  end
  R.hidden(R.global, "__tone", R.FN(function(_, f, kind) sound.play(s, R.TN(f), R.TOS(kind)) end, "__tone", 2))
  s.sockets = {}
  guard(function()
    assert(loadfile(DIR .. "/websocket.lua", nil, _ENV))()(R, function(u, protocols, on)
      local queued = {}
      for name, f in pairs(on) do
        -- the notices run as page tasks, in the scripts tab
        queued[name] = function(...)
          if s ~= js then return end
          local args = {...}
          s.tasks[#s.tasks + 1] = function() f(table.unpack(args, 1, 3)) end
          os.queueEvent("web_js")
        end
      end
      u = W.resolve(s.url, u) or u
      local same = u:gsub("^ws", "http")
      local conn = net.connect((u:gsub("^http", "ws")), protocols, queued,
        {Cookie = data.header(same, {from = s.url}), Origin = data.origin(s.url)},
        data.host(u) == data.host(s.url) and s.server or nil)
      s.sockets[#s.sockets + 1] = conn
      return conn
    end)
  end)
  -- scripts in order; defer, async and module go last
  local now, late = {}, {}
  local function walk(n)
    for _, c in ipairs(n.children) do
      local type_ = c.tag == "script" and (c.attrs.type or ""):lower()
      if type_ and JSTYPE[type_] and not c.attrs.nomodule then
        local a = c.attrs
        local l = (a.defer or a.async or type_ == "module") and late or now
        local u = a.src and W.resolve(s.url, a.src)
        l[#l + 1] = {n = c, url = u, code = not a.src and c.code or nil, module = type_ == "module"}
      elseif c.tag and c.tag ~= "svg" then walk(c) end
    end
  end
  walk(s.p.root)
  for _, q in ipairs(late) do now[#now + 1] = q end
  for _, q in ipairs(now) do
    if q.url then
      request(q.url, "GET", nil, nil, function(code, text) q.code = code >= 200 and code < 300 and text or "" end)
    end
  end
  local i = 1
  local function nextScript()
    local q = now[i]
    if not q then
      guard(D.loaded)
      note("scripts ready")
      s.loaded = true
      return
    end
    if q.url and not q.code then
      -- still downloading: try again when the reply arrives
      if s.wait[q.url] or #s.tasks > 0 then s.tasks[#s.tasks + 1] = nextScript return true end
      q.code = ""
    end
    i = i + 1
    local code = q.code or ""
    if code ~= "" and fits(s, code, q.url) then
      run(s, D, q.n, code, q.url or s.url, q.module)
    end
    s.tasks[#s.tasks + 1] = nextScript
  end
  s.tasks[#s.tasks + 1] = nextScript
  os.queueEvent("web_js")
end
local function scripter()
  scripting = coroutine.running()
  -- rest: ms without redrawing after a drawing, longer on pages that are slow to draw; an animation
  -- must not take the whole computer. Not right after a touch or key: what it opens comes in several drawings
  local drawn, rest, touched, timer = 0, 200, -1e9, nil
  while true do
    local e = {os.pullEvent()}
    reply(e)
    if INPUT[e[1]] then rest, touched = 200, os.epoch("utc") end
    local s = js
    if s and not s.R and not s.booted then s.booted = true boot(s) end
    if s and s == js and s.R then
      -- one task at a time, yielding between them
      local n, waiting = #s.tasks, false
      for _ = 1, n do
        if s ~= js then break end
        local t = table.remove(s.tasks, 1)
        local ok, w = guard(t)
        waiting = ok and w == true
        if waiting then break end
      end
      if s == js and s.D then
        local nt = s.R.nextTimer()
        if nt and nt <= 0 then guard(function() s.R.runTimers() s.R.jobs() end) end
        if s == js and s.gpu then guard(s.gpu.pump) end
        if s == js and s.dirty and os.epoch("utc") - drawn >= rest and not video then
          s.dirty = false
          local began = os.epoch("utc")
          -- an error made the script swap the page for a notice: keep the one the server sent
          local broken = s.failed and s.size > 200 and letters(s.p.root) < s.size * 0.2
          if not broken then
            local ok, err = pcall(repaint, s)
            if not ok then jslog("error", err) end
            s.look = true
            -- the DOM has text but the screen is empty (all hidden, or the paint was lost)
            broken = s.failed and s.size > 200 and nav.blank(views[1])
          end
          drawn = os.epoch("utc")
          rest = drawn - touched < 4000 and 200 or max(200, min(1500, 3 * (drawn - began)))
          if broken and s == js then
            js = nil
            start{url = url, key = key, html = s.html, nojs = true}
          end
        end
      end
      -- the screen scrolled or was redrawn: scroll event and visibility observers
      if s == js and s.D and s.D.view and (s.look or s.scrolled) then
        local moved = s.scrolled
        s.look, s.scrolled = false, false
        guard(function() s.D.view(moved) s.R.jobs() end)
      end
      if s == js then
        if #s.tasks > 0 and not waiting then os.queueEvent("web_js")
        else
          local nt = s.D and s.R.nextTimer()
          local wait = nt and max(0.05, nt / 1000)
          if s.dirty then wait = min(wait or 0.2, 0.2) end
          -- the signal of an expired timer may have been consumed while the script yielded
          if timer and os.epoch("utc") >= timer[2] then timer = nil end
          if wait and not (e[1] ~= "timer" and timer and timer[2] <= os.epoch("utc") + wait * 1000) then
            timer = {os.startTimer(wait), os.epoch("utc") + wait * 1000}
          elseif e[1] == "timer" and timer and e[2] == timer[1] then timer = nil end
        end
      end
    end
  end
end

-- without scripts, what the site puts in <noscript> counts: some pages switch with a meta refresh
function nav.refresh(html, base)
  for ns in html:gmatch("<noscript[^>]*>(.-)</noscript>") do
    local c = ns:match("http%-equiv=[\"']?[rR]efresh[\"']?[^>]-content=[\"']([^>]-)[\"']%s*/?>")
    local u = c and W.entities(c):match("^%s*0%s*;%s*[uU][rR][lL]%s*=%s*[\"']?([^\"']+)")
    u = u and W.resolve(base, u)
    if u and u ~= base then return u end
  end
end
-- nothing written or drawn on the first screen
function nav.blank(v)
  if not v.page or v.scroll > 0 then return false end
  for _, t in pairs(v.strip and v.strip.text or {}) do if t:find("[^ ]") then return false end end
  return true
end
local function work(j)
  local told = false
  local function done()
    if told then return end
    told, j.finished = true, true
    setStatus(net.warning(url) or "") -- .local name in dispute (without the mod)
    drawAll()
    note("page on screen")
    os.queueEvent("web_done", url)
  end
  if j.redraw then
    if parsed then render(parsed) end
    if js then js.dirty, js.laid = true, nil os.queueEvent("web_js") end
  else
    local old = j.cached and saved[j.key .. "|" .. sizes()]
    if old and (j.url ~= "local/home" or old.newer == newer) then
      j.finished = true
      parsed = old.parsed
      F.page(parsed.root)
      for i, v in ipairs(views) do v.page = old[i] v.scroll = old.s[i] or 0 end
      status = ""
      restate() -- what was touched when we left
      drawAll()
      os.queueEvent("web_done", url)
      return
    end
    local yt, id = streaming(j.url)
    local tv = yt and not nav.part("video") and nav.mod("tv")
    local via = tv and tv.find()
    if yt == "video" and via then -- the player runs in the ui tab
      if j.gen ~= gen then error(CANCEL, 0) end
      queue, nav.auto = {}, nil
      nav.watch(id, via, true)
      return
    end
    pics, queue, ready, notes, born = {}, {}, {}, {}, os.epoch("utc")
    local html, own, served, verified
    local disk = j.url:find("^local/arquivo") ~= nil
    if disk then
      local why, images = nav.part("files")
      if why then html = errorHtml(j.url, why)
      else html, images, own = nav.mod("files").page(j.url) end
      for u, d in pairs(images or {}) do bytes[u] = d end
    elseif j.url == "local/home" then html = home(nav.zap) elseif j.html then html = j.html elseif j.url == "local/nexusnet" then html = netPage() elseif j.url == "local/dados" then html = data.page() elseif j.url == "local/rede" then html = net.sites() elseif j.url == "local/peripherals" then html = nav.mod("peripherals").page() elseif j.url == "local/sound" then html = nav.mod("speakers").page() elseif j.url == "local/fleet" then html = nav.mod("fleet").page() else
      setStatus(i18n.t("web.opening"))
      -- page of the game network: says whether it came verified (net.verify)
      local b, kind, code, final
      if not yt then b, kind, code, final, served, verified = W.get(j.url, j.post, nav.refs and nav.refs[j.url] or j.from)
      elseif via then code, b = tv.get(via, id)
      elseif tv then b, kind, code = tv.missing(yt == "video" and id, W.get), "text/html", 200
      else kind = i18n.t("web.no_video_player") end
      if j.gen ~= gen then error(CANCEL, 0) end
      -- the computer that answered, not what the name says now
      if served and served ~= os.getComputerID() then j.verified = verified == true end
      if b and not yt and final ~= j.url then
        url, j.url = final, final
        if not j.post then key, j.key = final, final end
      end
      if via and not code then html = errorHtml(j.url, i18n.t("web.video_service_down", {err = tostring(b)}))
      elseif via and code == 404 and id:find("^/sc/") then html = errorHtml(j.url, i18n.t("tv.relay_no_soundcloud"))
      elseif via then html = code < 400 and i18n.page(b) or errorHtml(j.url, i18n.relay(tostring(b)))
      elseif not b then html = errorHtml(j.url, kind)
      elseif not b:find("%S") then html = errorHtml(j.url, i18n.t("web.empty_page", {code = code}))
      elseif kind:find("plain") or kind:find("json") then html = "<pre>" .. b:gsub("&", "&amp;"):gsub("<", "&lt;") .. "</pre>"
      else html = b end
    end
    local skip = not disk and (j.nojs or not settings.get("nexus.js", true)) and nav.refresh(html, j.url)
    nav.hops = skip and (nav.hops or 0) + 1 or 0
    if skip and nav.hops < 3 then nav.from = j.url return go(skip, true) end -- at most two redirects in a row
    local p = parse(html, j.url)
    p.title = p.title or j.url
    p.verified = j.verified
    p.sound = j.url == "local/sound"
    p.fleet = j.url == "local/fleet"
    p.home, p.net, p.files, p.data = j.url == "local/home", j.url == "local/nexusnet", own, j.url == "local/dados"
    if not disk and (html:find("<[vViI][iIfF]") or html:find("og:video", 1, true) or html:find("VideoObject", 1, true)) then
      p.media = nav.mod("media").page(html, j.url)
    end
    parsed = p
    for _, v in ipairs(views) do v.scroll = 0 end
    render(p, done)
    if nav.auto == j.url then -- "play address": opens the player now
      nav.auto = nil
      os.queueEvent("web_play")
    end
    if url:find("#", 1, true) then nav.toHash() end
    if settings.get("nexus.js", true) and not p.home and not disk and not j.nojs and hasScript(p.root) then
      -- a page with a script is not saved: going back runs everything again
      js = {p = p, html = html, size = letters(p.root), url = j.url, server = served, wait = {}, tasks = {}, answers = setmetatable({}, {__mode = "k"})}
      os.queueEvent("web_js")
      saved[j.key .. "|" .. sizes()] = nil
      if told then drawBars() else done() end
      return
    end
    if p.net or p.data or disk or j.url == "local/rede" or j.url == "local/peripherals" or p.sound then if told then drawBars() else done() end return end -- shows the current state: not saved
    local keep = {parsed = p, s = {}, newer = newer}
    for i, v in ipairs(views) do keep[i] = v.page end
    local k = j.key .. "|" .. sizes()
    if not saved[k] then savedOrder[#savedOrder + 1] = k end
    saved[k] = keep
    if #savedOrder > 5 then saved[table.remove(savedOrder, 1)] = nil end
  end
  if told then drawBars() else done() end
  if j.nojs then setStatus(i18n.t("web.script_failed")) end
end
function start(j)
  gen = gen + 1
  j.gen = gen
  job = j
  os.queueEvent("web_job")
end
-- post: form body; k: key of the saved page (back and forward)
function go(u, keep, cached, post, k)
  if not keep and (u ~= url or post) then back[#back + 1] = nav.here() fwd = {} end
  nav.doc, nav.state = {}, nil
  local old = saved[key .. "|" .. sizes()]
  if old then for i, v in ipairs(views) do old.s[i] = v.scroll end end
  -- the result of a POST has its own key: going back and reloading never resend it
  url, key = u, k or post and u .. "\1" .. gen or u
  hover, active = nil, nil
  identity.cancel()
  for _, c in ipairs(js and js.sockets or {}) do c:close(1001) end
  if js and js.gpu then js.gpu.stop() end
  js = nil -- scripts, timers and requests of the previous page end here
  assert(loadfile(DIR .. "/get.lua", nil, _ENV))().release() -- and its parts may leave a full disk
  start({url = u, key = key, cached = cached, post = post, from = nav.from})
  nav.from = nil
  if u == "local/home" then pcall(http.request, {url = VERSION_URL, timeout = 5}) end
end
local function worker()
  while true do
    local j = job
    if j and not j.done then
      j.done = true
      running = j
      local ok, err = pcall(work, j)
      if not ok and err == "Terminated" then error(err, 0) end
      if not ok and err ~= CANCEL then
        local ok2 = pcall(function() parsed = parse(errorHtml(url, err), url) render(parsed) end)
        setStatus(ok2 and "" or i18n.t("web.generic_error", {err = tostring(err)}))
        drawAll()
      end
    end
    if not (job and not job.done) then os.pullEvent("web_job") end
  end
end

-- ===== controls =====
local function scrollTo(v, to)
  local pg = v.page
  if not pg then return end
  local top = max(1, pg.h - v.h + 2)
  to = max(0, min(pg.h - v.h + 2, to))
  local frac = to / top
  for _, o in ipairs(views) do
    if o.page then
      local n = o.page == pg and to or floor(frac * max(0, o.page.h - o.h + 2) + 0.5)
      n = max(0, min(n, o.page.h - o.h + 2))
      if n ~= o.scroll then
        o.scroll = n pcall(body, o) pcall(chrome, o)
        if js and not js.scrolled then js.scrolled = true os.queueEvent("web_js") end
      end
    end
  end
end
-- wheel turns and held keys arrive faster than the screen draws: the ones already in the queue become one move
local function scroll(v, d, x, y)
  local pg, due = v.page, nav.due
  if not pg then return end
  if due and due.v ~= v then due = nil end
  local q = nav.inner(v, d, x, y)
  if q then
    nav.due = {v = v, to = due and due.to or v.scroll}
    nav.scrollBox(q.n, (q.f.sy or 0) + d * 12 / pg.zoom)
  else
    local lo, hi = nav.limits(v)
    nav.due = {v = v, to = max(lo, min(hi, (due and due.to or v.scroll) + d)), box = due and due.box}
    os.queueEvent("web_scroll")
  end
end
local function redraw()
  if not (job and job.url and not job.finished) then start({redraw = true})
  elseif not job.post then start({url = job.url, key = job.key}) end -- a POST in progress is not sent again
end
-- d: -1 zooms out, 1 zooms in, 0 back to 100%
local function zoom(v, d)
  local to = 100
  if d < 0 then for _, z in ipairs(ZOOMS) do if z < v.zoom then to = z end end if to >= v.zoom then to = v.zoom end
  elseif d > 0 then to = v.zoom for i = #ZOOMS, 1, -1 do if ZOOMS[i] > v.zoom then to = ZOOMS[i] end end end
  if to == v.zoom or video then return end
  v.anchor = v.anchor or anchor(v) -- repeated taps: the point from before the first one counts
  v.zoom = to
  local t = {}
  for k, z in pairs(settings.get("nexus.zoom") or {}) do t[k] = z end
  t[v.touch or "pc"] = to
  if settings.set then settings.set("nexus.zoom", t) pcall(settings.save) end -- full disk: the zoom lasts until closing
  F.close()
  pcall(chrome, v)
  redraw()
end
local function step(from, to)
  if #from == 0 then return end
  to[#to + 1] = nav.here()
  local e = table.remove(from)
  if e.doc == nav.doc then -- same page: only the address and the scroll change
    local hash = e[1]:gsub("#.*", "") == url:gsub("#.*", "")
    url, nav.state = e[1], e.state
    for i, v in ipairs(views) do v.scroll = e.s[i] or v.scroll end
    onAll(body)
    drawBars()
    local s = js
    if s then
      s.url = url
      s.tasks[#s.tasks + 1] = function() if s.D then guard(s.D.pop, url, e.state, hash) end end
      os.queueEvent("web_js")
    end
    return
  end
  go(e[1], true, true, nil, e[2])
end
local function goBack() step(back, fwd) end
local function goFwd() step(fwd, back) end
function nav.go(d) if d < 0 then goBack() elseif d > 0 then goFwd() else go(url, true) end end
function nav.here()
  local s = {}
  for i, v in ipairs(views) do s[i] = v.scroll end
  return {url, key, doc = nav.doc, state = nav.state, s = s}
end
function nav.push(u, state)
  if state ~= nil then nav.state = state end
  back[#back + 1], fwd = nav.here(), {}
  url, nav.state = u, nil
  if js then js.url = u end
end
-- node height on the page, in px; an empty anchor counts what comes after it, or its box
function nav.top(pg, n)
  local at = {}
  local function walk(fr, y)
    local b = fr.b.n
    if b and (not at[b] or y < at[b]) then at[b] = y end
    for _, k in ipairs(fr.kids) do walk(k.f, y + k.y) end
  end
  walk(pg.fr, 0)
  local function inside(m)
    if at[m] then return at[m] end
    for _, c in ipairs(m.children or {}) do local y = inside(c) if y then return y end end
  end
  local y = inside(n)
  while not y and n.parent do
    local past = false
    for _, c in ipairs(n.parent.children) do
      if past and c.tag then y = inside(c) if y then break end end
      if c == n then past = true end
    end
    n = n.parent
    y = y or at[n]
  end
  return y
end
-- moves the screens to the node, or to y px
function nav.jump(n, y)
  for _, v in ipairs(views) do
    local pg = v.page
    if pg and n and select(3, E.into(pg.fr, n)) then pg.at, pg.strip, v.strip = nil, nil, nil end
    local to = pg and (y or nav.top(pg, n))
    if to then
      local lo, hi = nav.limits(v)
      v.scroll = max(lo, min(hi, floor(to * pg.zoom / 12 + 0.01)))
      pcall(body, v) pcall(chrome, v)
      if js and not js.scrolled then js.scrolled = true os.queueEvent("web_js") end
    end
  end
end
function nav.toHash()
  local frag = url:match("#(.*)$")
  if not frag or not parsed then return end
  local plain = W.decode(W.urldecode(frag))
  local function find(m)
    for _, c in ipairs(m.children) do
      if c.tag then
        local a = c.attrs
        if a.id and (a.id == frag or a.id == plain) or c.tag == "a" and a.name and (a.name == frag or a.name == plain) then return c end
        local r = find(c)
        if r then return r end
      end
    end
  end
  local n = frag ~= "" and find(parsed.root)
  if n then nav.jump(n) elseif frag == "" or frag == "top" then nav.jump(nil, 0) end
end
-- the script held a link click (router): if nothing changes in 3 s, the browser follows the link
function nav.guard(n, moves)
  while n and not (n.tag == "a" and n.attrs.href) do n = n.parent end
  local u = n and nav.resolve(n.attrs.href)
  if u and u:find("^https?://") and u ~= url and not n.attrs.href:find("^#") then
    nav.held = {timer = os.startTimer(3), u = u, url = url, js = js, moves = moves, tries = 0}
  end
end
function nav.timer(id)
  local h = nav.held
  if not h or id ~= h.timer then return false end
  nav.held = nil
  if h.js ~= js or h.url ~= url or h.moves ~= js.moves then return true end
  if next(js.wait) and h.tries < 3 then h.tries, h.timer, nav.held = h.tries + 1, os.startTimer(3), h return true end
  nav.follow(h.u)
  return true
end
F = assert(loadfile(DIR .. "/engine/forms.lua", nil, _ENV))(W, {
  show = E.show, into = E.into, limits = nav.limits, views = function() return views end, redraw = function(v) body(v) chrome(v) end, status = setStatus,
  url = function() return url end, go = nav.follow, base = nav.base, emit = emit, scripted = function() return js and js.D end,
  bars = drawBars, enter = function(t) go(address(t)) end,
  state = function() return restate() end, follow = function(h) local u = W.resolve(nav.base(), h) if u then nav.follow(u) end end})
-- reply to the version check; without network or with garbage, nothing happens
local function versionReply(e)
  if e[2] ~= VERSION_URL or (e[1] ~= "http_success" and e[1] ~= "http_failure") then return false end
  local r = e[1] == "http_success" and e[3] or e[4]
  if not r then return true end
  local v = e[1] == "http_success" and tonumber((r.readAll() or ""):match("^%s*return%s+(%d+)%s*$"))
  r.close()
  if not v then return true end
  v = v > VERSION and v or nil
  if v ~= newer then
    newer = v
    if url == "local/home" then start({url = url, key = url}) end
  end
  return true
end
-- ===== CSS states (:hover, :active, :focus...) =====
local hover, active
-- applies the states to the layouts on screen; the caller draws
function restate()
  local p = js and js.p or parsed
  if not p then return false end
  local pgs, seen = {}, {}
  for _, v in ipairs(views) do
    local pg = v.page
    if pg and pg.bk and pg.p == p and not seen[pg] then seen[pg] = true pgs[#pgs + 1] = pg end
  end
  if #pgs == 0 then return false end
  local ok, dirty, revealed, styled = pcall(E.state, p, pgs,
    {hover = hover, active = active, focus = F.active(), visible = F.visible(), target = p.target})
  if not ok then note("state: " .. tostring(dirty)) return false end
  return #dirty > 0, revealed, styled
end
local function show() for _, v in ipairs(views) do pcall(body, v) pcall(chrome, v) end end
local function release()
  if not active then return end
  active = nil
  if restate() then show() end
end
function nav.language()
  local old = i18n.lang()
  local new = old == "pt" and "en" or "pt"
  settings.set("nexus.lang", new) -- before the download: an update along the way installs the new one
  local why = new ~= "en" and nav.part("lang_" .. new)
  if why and not nav.reopen then
    settings.set("nexus.lang", old)
    return setStatus(why)
  end
  pcall(settings.save)
  saved, savedOrder = {}, {} -- pages drawn in the old language
  go("local/home", true)
end
local function click(v, x, y)
  if y == 1 then
    F.blur()
    if x <= 7 then F.close() end
    if x <= 3 then goBack() elseif x <= 5 then goFwd() elseif x <= 7 then go(url, true)
    else F.clickBar(v, x, (url:gsub("^local/%w+$", ""):gsub("^https://", ""))) end
    return
  end
  F.close()
  if y == v.h then
    if x <= 3 then scroll(v, -(v.h - 5)) elseif x <= 6 then scroll(v, v.h - 5)
    elseif v.w >= 26 and x > v.w - 12 then zoom(v, x <= v.w - 8 and -1 or x > v.w - 4 and 1 or 0) end
    return
  end
  local pg = v.page
  if not pg then return end
  if pg.media then
    local watch = not v.pop and pg.media:hit(v, x, y)
    if pg.media.note then pg.media.note = nil pcall(body, v) end
    if watch then nav.play(watch) return end
  end
  if js and js.gpu and not v.pop and js.gpu.click(v, x, y) then return end -- tap on the GPU <canvas>
  local px, py = x - max(0, floor((v.w - pg.w) / 2)), y - 1 + v.scroll
  -- the drawing touched counts for this tap, even if the new state changes the page
  local st = v.strip
  local n = (pg.bk or js and js.D) and not v.pop and nodeAt(pg, px, py) or nil
  local opened = false
  if pg.bk and not v.pop then
    hover, active = n, n
    local changed, revealed = restate()
    opened = revealed
    if changed then show() end
  end
  if js and js.D and not v.pop then
    if n then
      local moves = js.moves
      local ok, go_on = guard(js.D.click, n)
      if ok and go_on == false then nav.guard(n, moves) return end
    end
  end
  if F.click(v, x, y, st) then return end
  -- an element with tabindex gets focus on tap (menus with :focus-within)
  local t = n
  while t and t.attrs and not t.attrs.tabindex do t = t.parent end
  if t and t.attrs then F.focus(t) end
  local hit
  for _, l in ipairs(st and st.links[py] or {}) do if px >= l[1] and px <= l[2] then hit = l[3] end end
  -- only the home page drawn on screen may ask for the update
  if hit == "browser:update" and pg.home then alive = false return end
  if type(hit) ~= "string" then return end
  if hit == "browser:nexusnet" and pg.home then go("local/nexusnet") return end
  if hit == "browser:doom" and pg.home then video = {doom = true} os.queueEvent("web_tv") return end
  if hit == "browser:arquivos" and pg.home then go("local/arquivos") return end
  if hit == "browser:peripherals" and pg.home then go("local/peripherals") return end
  if hit == "browser:sound" and pg.home then go("local/sound") return end
  if hit == "browser:fleet" and pg.home then os.queueEvent("nexus_fleet", "look") go("local/fleet") return end
  if hit == "browser:rede" and pg.home then go("local/rede") return end
  if hit == "browser:lang" and pg.home then nav.language() return end
  -- only the explorer's own pages reach the disk
  local file = pg.files and hit:match("^browser:file:(.*)$")
  if file then
    local u, source, why = nav.mod("files").open(file, nav.part)
    if u then go(u) elseif source then nav.watch("u=", source) else setStatus(why) end
    return
  end
  local site = pg.data and hit:match("^browser:dados:(.+)$")
  if site then data.clear(site ~= "*" and site or nil) go("local/dados", true) return end
  local what, who = hit:match("^browser:speaker:(%a+):(%d*)$")
  if what and pg.sound then nav.mod("speakers").tap(what, tonumber(who)) go("local/sound", true) return end
  what, who = hit:match("^browser:fleet:(%a+):(%d*)$")
  if what and pg.fleet then
    local after = nav.mod("fleet").tap(what, tonumber(who))
    if after then nav.restart, alive = after == true and "restart" or after, false end
    return
  end
  local role = pg.net and hit:match("^browser:net:(%a+)$")
  if role then netRole, alive = role, false return end
  -- the tap opened a menu shown only by :hover: the next tap follows the link
  if opened then return end
  local typed = hit:match("^browser:edit:(.-)%s*$")
  if typed then F.open(typed .. " ")
  elseif hit then
    if hashOnly(hit) then return end
    local u = nav.resolve(hit)
    if u then nav.follow(u) end
  end
end
-- leave: the page is the video itself (YouTube, SoundCloud); on leaving, go back to the previous one
function nav.watch(query, relay, leave)
  video, status = {query = query, relay = relay, leave = leave}, ""
  os.queueEvent("web_tv")
end
function nav.play(target)
  if not target then return end
  setStatus(i18n.t("web.searching_video"))
  local function say(why) -- one line on the page itself; the next tap clears it
    local m = parsed and parsed.media
    if not m then return setStatus(why) end
    m.note, status = why, ""
    drawAll()
  end
  local found, why = nav.mod("media").resolve(target, url, function(u)
    local kind, id = streaming(u)
    return kind == "video" and id or nil
  end)
  if not found then return say(why) end
  if found.open then nav.refs = {[found.open] = found.ref} return go(found.open) end
  local why_tv = nav.part("video")
  if why_tv then return say(why_tv) end
  local via = nav.mod("tv").find()
  if not via then return say(i18n.t("web.no_relay_jar")) end
  setStatus("")
  nav.watch(found.id or "u=" .. W.urlencode(found.url) .. "&r=" .. W.urlencode(found.ref), via)
end
local function ui()
  nav.ui = coroutine.running()
  local shared = (_ENV or _G)._G or _G
  local installed = shared.__nexus_updated -- fleet.lua changes it after an update made beside the browser
  local timer, ctrl
  local ZKEY = {}
  for d, names in pairs{[1] = {"equals", "numPadAdd"}, [-1] = {"minus", "numPadSubtract"}, [0] = {"zero", "numPad0"}} do
    for _, n in ipairs(names) do if keys[n] then ZKEY[keys[n]] = d end end
  end
  while alive do
    local e = {os.pullEvent()}
    local k, main = e[1], views[#views]
    if shared.__nexus_updated ~= installed then nav.reopen, alive = true, false break end
    if (k == "key" or k == "key_up") and (e[2] == keys.leftCtrl or e[2] == keys.rightCtrl) then ctrl = k == "key" end
    local asked = identity.event(e) -- the identity notice uses the input before the page
    -- gesture on the page (not on the browser bars): unlocks its sound
    if not asked and js and (k == "char" or k == "key" or (k == "mouse_click" or k == "monitor_touch") and e[4] > 1) then sound.gesture(js) end
    if asked then
    elseif k == "nexus_fleet_news" then nav.news = nav.news or os.startTimer(0.5) -- many devices answer at once: one reload
    elseif k == "timer" and e[2] == nav.news then
      nav.news = nil
      if url == "local/fleet" and not F.active() then go(url, true) end
    elseif k == "web_save" then nav.saving = os.startTimer(2)
    elseif k == "timer" and e[2] == nav.saving then nav.saving, nav.unsaved = nil, nil data.save()
    elseif versionReply(e) or k == "timer" and nav.timer(e[2]) then -- new version notice; link held by the script
    elseif ctrl and k == "key" and ZKEY[e[2]] then zoom(views[1], ZKEY[e[2]])
    elseif F.event(e) then -- the focused field or the bar used it
    elseif js and js.gpu and js.gpu.input(e) then -- game keys on the page
    elseif k == "char" or k == "paste" then F.open(e[2])
    elseif k == "key" then
      local c = e[2]
      if c == keys.up then scroll(views[1], -2) elseif c == keys.down then scroll(views[1], 2)
      elseif c == keys.pageUp then scroll(views[1], -(views[1].h - 5)) elseif c == keys.pageDown then scroll(views[1], views[1].h - 5)
      elseif c == keys.home then scroll(views[1], -1e6) elseif c == keys["end"] then scroll(views[1], 1e6)
      elseif c == keys.f5 then go(url, true) elseif c == keys.backspace or c == keys.left then goBack() elseif c == keys.right then goFwd() end
    elseif k == "web_scroll" then
      local due = nav.due
      nav.due = nil
      if due then
        if due.box then onAll(function(v) v.strip = nil body(v) chrome(v) end) end
        scrollTo(due.v, due.to)
      end
    elseif k == "web_play" then nav.play(parsed and parsed.media and parsed.media:first())
    elseif k == "web_tv" and video then
      local playing = video
      local why, tap
      if playing.doom then
        why = nav.part("doom")
        if not why then repeat why, tap = nav.mod("doom").run(true) until tap ~= "reload" end
      else why = nav.part("video") or nav.mod("tv").play({relay = playing.relay, query = playing.query, views = function() return views end, detect = detect, decode = W.decode}) end
      video = nil
      if not playing.leave then -- the page stays there, at the same scroll
        if parsed and parsed.media then parsed.media.note = why end
        drawAll()
        if not (views[1].page and views[#views].page) then redraw() end
        if playing.doom and why then setStatus(why) end
        if tap == "address" then F.open("") end
      elseif #back > 0 then goBack() else go("local/home", true) end
    elseif k == "mouse_click" then click(main, e[3], e[4])
    elseif k == "mouse_up" then release()
    elseif k == "mouse_drag" then
      local pg = main.page
      if pg and pg.bk and e[4] > 1 and e[4] < main.h then
        hover = nodeAt(pg, e[3] - max(0, floor((main.w - pg.w) / 2)), e[4] - 1 + main.scroll)
        active = active and hover
        if restate() then show() end
      end
    elseif k == "mouse_scroll" then scroll(main, e[2] * 3, e[3], e[4])
    elseif k == "monitor_touch" then for _, v in ipairs(views) do if v.touch == e[2] then click(v, e[3], e[4]) release() break end end
    elseif k == "monitor_resize" or k == "peripheral" or k == "peripheral_detach" or k == "term_resize" then
      -- attaching a monitor fires several events in a row: wait until they stop, then redraw once
      if timer then os.cancelTimer(timer) end
      timer = os.startTimer(0.6)
    elseif k == "timer" and e[2] == timer then
      timer = nil
      local changed = detect()
      drawAll()
      if url == "local/peripherals" then go(url, true) elseif changed then redraw() end
    end
  end
end

data.changed = function() if not nav.unsaved then nav.unsaved = true os.queueEvent("web_save") end end
detect()
drawAll()
local arg1 = table.concat({...}, " ")
url = arg1 ~= "" and address(arg1) or "local/home"
go(url, true)
-- Zap shows on the home page only when a server is on the network; the search takes 2 s, outside the load
local function scout()
  while true do
    local zap = net.find("nexus-zap")
    if zap ~= nav.zap then
      nav.zap = zap
      if url == "local/home" and not F.active() then go(url, true) end
    end
    os.pullEvent("web_scout")
  end
end
local function asker() identity.run(function() return js end, body) end
-- services of config.json run beside the browser (node/services.lua); without the file, nothing is loaded
local G = (_ENV or _G)._G or _G
G.__nexus_services = {queue = {}, states = {}} -- there while Nexus is open: commands wait in the queue
function nav.serve()
  while not fs.exists(DIR .. "/config.json") do os.pullEvent("nexus_services") end
  local why = nav.part("node")
  if not why then
    -- a fault here costs the services, never the browser
    why = select(2, pcall(function()
      nav.services = assert(loadfile(DIR .. "/node/services.lua", nil, _ENV))(DIR)
      nav.services.run(setStatus, function(text)
        nav.note = text
        drawBars()
      end)
    end))
  end
  setStatus(tostring(why))
  os.pullEvent("nexus_never")
end
local ok, err = pcall(parallel.waitForAny, ui, worker, imager, scripter, net.run, asker, scout, nav.serve)
if nav.services then pcall(nav.services.halt) end
G.__nexus_services = nil
if js and js.gpu then pcall(js.gpu.stop) end
pcall(data.save) -- what changed since the last write
for _, v in ipairs(views) do
  pcall(function()
    for i = 0, 15 do v.t.setPaletteColour(2 ^ i, term.nativePaletteColour(2 ^ i)) end
    v.t.setBackgroundColor(colors.black) v.t.setTextColor(colors.white) v.t.clear() v.t.setCursorPos(1, 1)
    if not alive and v.touch and not nav.speaker and not nav.restart then v.t.write(i18n.t(netRole and "web.installing_nexusnet" or "launcher.updating")) end
  end)
end
if not ok then error(err, 0) end
if netRole then -- the installer restarts the PC; if it comes back, something went wrong
  print(i18n.t("web.installing_nexusnet"))
  local done, why = pcall(function()
    local r, e = http.get(NET_INSTALL)
    if not r then error(i18n.t("launcher.no_installer", {err = tostring(e)}), 0) end
    local src = r.readAll()
    r.close()
    assert(load(src, "@install.lua", "t", _ENV))(netRole)
  end)
  if not done then printError(why) end
  return
end
if nav.speaker then return "speaker" end
if nav.reopen then return "reopen" end
if nav.restart then return nav.restart end
if not alive then return "update" end -- nexus.lua updates and reopens
