-- media: finds the video of a page (and of players in iframes) and puts the play button in its place
local W, t = ...
local floor, max, min = math.floor, math.max, math.min
local M = {}

local function attrs(s)
  local out = {}
  s = s:gsub("([%w%-:_]+)%s*=%s*([\"'])(.-)%2", function(k, _, v) out[k:lower()] = v return " " end)
  for k, v in s:gmatch("([%w%-:_]+)%s*=%s*([^%s\"'>]+)") do out[k:lower()] = v end
  for k in s:gsub("=%s*[^%s>]+", ""):gmatch("[%w%-]+") do out[k:lower()] = out[k:lower()] or "" end
  return out
end
-- blob: and data: are not addresses the relay can download
local function link(base, href)
  if not href or href == "" or href:find("^%s*blob:") or href:find("^%s*data:") then return end
  return W.resolve(base, href)
end
-- each <name ...>: its attributes and, if asked, the body up to the closing tag
local function tags(html, low, name, inner, fn)
  local i = 1
  while true do
    local a, b = low:find("<" .. name .. "[%s/>]", i)
    if not a then return end
    local e = low:find(">", b, true)
    if not e then return end
    local z = inner and low:find("</" .. name, e, true)
    fn(attrs(html:sub(b, e - 1)), z and html:sub(e + 1, z - 1))
    i = e + 1
  end
end
-- the best <source>: mp4, HLS and DASH before the rest
local function source(base, list)
  local best, score
  for _, a in ipairs(list) do
    local u = link(base, a.src)
    local t = (a.type or ""):lower()
    if u and not t:find("^audio/") then
      local s = (t:find("mp4") or t:find("mpegurl") or t:find("dash") or u:find("%.mp4") or u:find("%.m3u8") or u:find("%.mpd")) and 2 or 1
      if not score or s > score then best, score = u, s end
    end
  end
  return best
end
-- iframe that looks like a player: ad and map frames are left out
local function player(a, u)
  if (tonumber(a.width) or 100) < 60 or (tonumber(a.height) or 100) < 60 or u:find("maps") then return false end
  local allow = a.allow or ""
  local low = u:lower()
  return a.allowfullscreen ~= nil or allow:find("autoplay") ~= nil or allow:find("fullscreen") ~= nil or allow:find("encrypted") ~= nil
    or low:find("player") ~= nil or low:find("embed") ~= nil or low:find("video") ~= nil
end

-- addresses written in the player's own scripts (player setup calls); relative ones count too
local function written(html, base)
  local seen = {}
  for s in html:gsub("\\/", "/"):gmatch("[\"']([^\"'<>%s]+)[\"']") do
    if s:find("/", 1, true) or s:find("^[%w_%-]+%.%w+") then
      local u = link(base, s)
      if u and W.isMedia(u) then seen[#seen + 1] = u end
    end
  end
  return seen
end
-- playlists before plain files
local function best(seen)
  for _, u in ipairs(seen) do if u:find("%.m3u8") or u:find("%.mpd") then return u end end
  return seen[1]
end

-- what the HTML declares: {media = {{url=, poster=}}, frames = {url}, poster=}
function M.scan(html, base)
  local found = {media = {}, frames = {}}
  local seen = {}
  local function add(u, poster) if u and not seen[u] then seen[u] = true found.media[#found.media + 1] = {url = u, poster = poster} end end
  local function frame(u) if u and not seen[u] then seen[u] = true found.frames[#found.frames + 1] = u end end
  html = html:gsub("<!%-%-.-%-%->", "")
  local ld = {}
  html = html:gsub("<([sS][cCtT][rRyY][iIlL][pPeE][tT]?)([^>]*)>(.-)</%1%s*>", function(_, a, body)
    if a:find("ld+json", 1, true) then ld[#ld + 1] = body:gsub("\\/", "/"):gsub("\\u0026", "&") end
    return " "
  end)
  local low = html:lower()
  local og, image = {}, nil
  tags(html, low, "meta", false, function(a)
    local k = (a.property or a.name or ""):lower()
    if k == "og:video" or k == "og:video:url" or k == "og:video:secure_url" then og[#og + 1] = link(base, a.content)
    elseif k == "og:video:type" then og.type = a.content
    elseif k == "og:image" then image = link(base, a.content) end
  end)
  local thumb, content, embed
  for _, body in ipairs(ld) do
    if body:find("VideoObject", 1, true) then
      content = content or link(base, body:match('"contentUrl"%s*:%s*"([^"]+)"'))
      embed = embed or link(base, body:match('"embedUrl"%s*:%s*"([^"]+)"'))
      thumb = thumb or link(base, body:match('"thumbnailUrl"%s*:%s*%[?%s*"([^"]+)"'))
    end
  end
  found.poster = image or thumb
  tags(html, low, "video", true, function(a, body)
    local sources = {a}
    if body and not link(base, a.src) then
      sources = {}
      tags(body, body:lower(), "source", false, function(s) sources[#sources + 1] = s end)
    end
    add(source(base, sources), link(base, a.poster) or found.poster)
  end)
  for _, u in ipairs(og) do if W.isMedia(u) or (og.type or ""):find("^video/") then add(u, found.poster) end end
  add(content, thumb or image)
  tags(html, low, "iframe", false, function(a)
    local u = link(base, a.src or a["data-src"])
    if u and player(a, u) then frame(u) end
  end)
  frame(embed)
  for _, u in ipairs(og) do frame(u) end
  return found
end

-- Blogger player (many sites use it): its page only has a script, which asks the server for the address with the iframe's token
local function blogger(u)
  local token = u:match("^https://www%.blogger%.com/video%.g%?.-token=([%w_%-]+)")
  if not token then return end
  local body = W.get("https://www.blogger.com/_/BloggerVideoPlayerUi/data/batchexecute?rpcids=WcwnYd&rt=c",
    "f.req=" .. W.urlencode('[[["WcwnYd","[\\"' .. token .. '\\",\\"\\",0]",null,"generic"]]]'), u)
  local found = (body or ""):match('(https://[%w%-%.]+%.googlevideo%.com/videoplayback[^"]*)')
  if not found then return nil, t("media.blogger_unavailable") end
  found = found:gsub("\\+u(%x%x%x%x)", function(h) return string.char(tonumber(h, 16) % 256) end):gsub("\\+$", "")
  return {url = found, ref = u}
end
-- target {url=} or {frame=} -> {url=, ref=} or {id=} (YouTube, SoundCloud), or nil and the reason in one line
function M.resolve(target, page, streaming)
  local first = target.url or target.frame
  local id = streaming(first)
  if id then return {id = id} end
  if target.url then return {url = target.url, ref = target.ref or page} end
  local queue, asked, why, scripted = {{target.frame, page, 1}}, 0, nil, nil
  while queue[1] and asked < 5 do
    local u, ref, depth = unpack(table.remove(queue, 1))
    id = streaming(u)
    if id then return {id = id} end
    if W.isMedia(u) then return {url = u, ref = ref} end
    local clip, refused = blogger(u)
    if clip or refused then return clip, refused end
    asked = asked + 1
    local html, kind, code, final = W.get(u, nil, ref)
    if not html then why = t("media.player_open_failed", {kind = tostring(kind)})
    elseif code >= 400 then why = t("media.player_denied", {code = code})
    else
      local found = M.scan(html, final)
      local clip = found.media[1] and found.media[1].url or best(written(html, final))
      if clip then return {url = clip, ref = final} end
      if not scripted and html:find("<[sS][cC][rR][iI][pP][tT]") then scripted = {open = u, ref = ref} end
      if depth < 2 then for _, f in ipairs(found.frames) do queue[#queue + 1] = {f, final, depth + 1} end end
    end
  end
  -- nothing written down: the browser opens the player page, runs it and watches what it asks for
  if scripted then return scripted end
  return nil, why or t("media.video_not_found")
end

local Page = {}
Page.__index = Page
function M.page(html, url)
  return setmetatable({static = M.scan(html, url), url = url, items = {}, seen = {}}, Page)
end
-- the page p asked for the media address u by itself (fetch/XHR); true when new
function M.saw(p, u, url)
  p.media = p.media or M.page("", url)
  local seen = p.media.seen
  for _, s in ipairs(seen) do if s == u then return end end
  if #seen >= 8 then return end
  seen[#seen + 1] = u
  return true
end
-- the players in the tree now (those in the HTML and those the script created)
function Page:update(root)
  local items, static, base, asked = {}, self.static, self.url, best(self.seen)
  local function item(n, t)
    if t and #items < 8 then t.node = n items[#items + 1] = t end
  end
  local function walk(n)
    for _, c in ipairs(n.children) do
      local a = c.attrs
      if c.tag == "video" then
        if not (a.autoplay and a.loop and a.muted) then -- an animated background is not a player
          local sources = {a}
          if not link(base, a.src) then
            sources = {}
            for _, s in ipairs(c.children) do if s.tag == "source" then sources[#sources + 1] = s.attrs end end
          end
          local u, m = source(base, sources), static.media[1]
          item(c, u and {url = u, poster = a.poster} or asked and {url = asked, poster = a.poster} or m and {url = m.url, poster = a.poster or m.poster}
            or static.frames[1] and {frame = static.frames[1], poster = a.poster})
        end
      elseif c.tag == "iframe" then
        local u = link(base, a.src or a["data-src"])
        if u and player(a, u) then
          c.ghost = nil -- takes its place on the page
          item(c, {frame = u})
        end
      elseif c.tag and c.tag ~= "svg" then walk(c) end
    end
  end
  walk(root)
  -- only declared (og:video, JSON-LD), no element: a loose button
  if not items[1] then
    local m = static.media[1]
    item(nil, asked and {url = asked} or m and {url = m.url, poster = m.poster} or static.frames[1] and {frame = static.frames[1]})
  end
  self.items = items
end
function Page:first() return self.items[1] end

-- at: node -> {x, y, width, height} in px on the pg layout
function Page:draw(v, pg, at)
  local LABEL = " " .. t("media.play_video") .. " "
  local side = max(0, floor((v.w - pg.w) / 2))
  local plays = {}
  v.plays = plays
  local fg, bg = v.dark or "f", v.light or "0"
  local function put(x, y, s, f, b)
    v.t.setCursorPos(x, y)
    v.t.blit(s, f:rep(#s), b:rep(#s))
  end
  local placed = false
  for _, it in ipairs(self.items) do
    local box = it.node and at[it.node]
    if box then
      placed = true
      local x = side + floor(box[1] * pg.zoom / 8) + 1
      local w = min(v.w - x + 1, max(4, floor(box[3] * pg.zoom / 8 + 0.5)))
      local top = floor(box[2] * pg.zoom / 12) - v.scroll + 2
      local bottom = top + max(1, floor(box[4] * pg.zoom / 12 + 0.5)) - 1
      local a, z = max(2, top), min(v.h - 1, bottom)
      if w >= 3 and a <= z then
        if not it.poster then for y = a, z do put(x, y, (" "):rep(w), bg, fg) end end
        local label = w >= #LABEL and LABEL or " \16 "
        local mid = max(a, min(z, floor((top + bottom) / 2)))
        put(x + floor((w - #label) / 2), mid, label, fg, bg)
        plays[#plays + 1] = {x, a, x + w - 1, z, it}
      end
    end
  end
  if not placed and self.items[1] then
    local x = max(1, v.w - #LABEL + 1)
    put(x, 2, LABEL:sub(1, v.w), fg, bg)
    plays[1] = {x, 2, v.w, 2, self.items[1]}
  end
  -- why it did not play: at the top of the page, over as many lines as needed
  local note = self.note or ""
  for i = 0, (#note - 1) / v.w do
    local s = note:sub(i * v.w + 1, (i + 1) * v.w)
    put(1, 2 + i, s .. (" "):rep(v.w - #s), fg, bg)
  end
end
function Page:hit(v, x, y)
  for _, r in ipairs(v.plays or {}) do
    if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then return r[5] end
  end
end

return M
