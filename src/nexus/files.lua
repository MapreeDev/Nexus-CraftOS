-- files: file explorer (read only) and what touches the disk (MP4 and WebM go through the relay)
local W, t = ...
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local F = {}
local ROOT, VIEW = "local/arquivos", "local/arquivo/"
local BIG = 100000 -- text longer than this is shown cut off
-- kind of a file by extension: the key of its name on screen
local KINDS = {png = "files.image", jpg = "files.image", jpeg = "files.image", webp = "files.image", svg = "files.image",
  nfp = "files.drawing", bimg = "files.video", dfpwm = "files.audio", html = "files.page", htm = "files.page", txt = "files.text",
  md = "files.text", lua = "files.text", json = "files.text", cfg = "files.text", log = "files.text", mp4 = "files.mp4",
  webm = "files.mp4", mov = "files.mp4", mkv = "files.mp4", m4v = "files.mp4"}
local PLAYS = {dfpwm = true, bimg = true, nfp = true}
local LARGEST = 8 * 1048576 -- the relay's limit for a video on disk

local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub('"', "&quot;")) end
-- the file name is bytes: each one becomes %XX in the address
local function enc(s) return (s:gsub("[^%w%._%-]", function(c) return ("%%%02X"):format(c:byte()) end)) end
local function ext(path) return (path:match("%.(%w+)$") or ""):lower() end
local function name(path) return path:match("([^/]*)$") end
local function join(dir, n) return dir == "" and n or dir .. "/" .. n end
local function read(path)
  local f = assert(fs.open(path, "rb"))
  local s = f.readAll() or ""
  f.close()
  return s
end
local function size(n)
  if n < 1024 then return n .. " B" end
  if n < 1048576 then return ("%.1f KB"):format(n / 1024) end
  return ("%.1f MB"):format(n / 1048576)
end
local function frame(title, body)
  return "<title>" .. esc(title) .. "</title><style>body{margin:0;background:#1c1917;color:#fafaf9}h3{color:#ff9233;margin:8px 16px}" ..
    "p,pre{margin:8px 16px}a{color:#fafaf9;display:block;padding:0 16px}.d{color:#60a5fa}small{color:#a8a29e}img{display:block;max-width:100%;margin:0 auto}</style>" .. body
end
local function back(path)
  return '<a class=d href="browser:file:' .. enc(path:match("^(.*)/") or "") .. '">\27 ' .. t("files.back") .. "</a>"
end

local function listing(dir)
  if not fs.isDir(dir) then return frame(t("files.title"), "<p>" .. t("files.no_folder")) end
  local dirs, files = {}, {}
  for _, n in ipairs(fs.list(dir)) do
    local t = fs.isDir(join(dir, n)) and dirs or files
    t[#t + 1] = n
  end
  table.sort(dirs)
  table.sort(files)
  local out = {"<h3>/" .. esc(dir) .. "</h3>"}
  if dir ~= "" then out[#out + 1] = back(dir) end
  local function add(n, tail, class)
    out[#out + 1] = "<a" .. class .. ' href="browser:file:' .. enc(join(dir, n)) .. '">' .. esc(n) .. tail .. "</a>"
  end
  for _, n in ipairs(dirs) do add(n, "/", " class=d") end
  for _, n in ipairs(files) do add(n, " <small>" .. size(fs.getSize(join(dir, n))) .. " " .. t(KINDS[ext(n)] or "files.file") .. "</small>", "") end
  if #dirs + #files == 0 then out[#out + 1] = "<p>" .. t("files.empty") end
  return frame(dir == "" and t("files.title") or name(dir), table.concat(out))
end
local function view(path)
  local n = name(path)
  if not fs.exists(path) or fs.isDir(path) then return frame(n, back(path) .. "<p>" .. t("files.no_file")) end
  local e, images = ext(path), nil
  if KINDS[e] == "files.image" then
    local src = "http://nexus.disk/" .. enc(path)
    return frame(n, back(path) .. '<img src="' .. src .. '">'), {[src] = read(path)}
  end
  if KINDS[e] == "files.mp4" then
    -- only reached when F.open cannot send it to the relay
    return frame(n, back(path) .. "<p>" .. t(fs.getSize(path) > LARGEST and "files.too_big" or "files.needs_relay"))
  end
  local s = read(path)
  if e == "html" or e == "htm" then return W.decode(s), nil, false end
  if s:sub(1, 4096):find("%z") then return frame(n, back(path) .. "<p>" .. t("files.binary", {size = size(#s)})) end
  local cut = #s > BIG and "<p>" .. t("files.truncated") or ""
  return frame(n, back(path) .. "<pre>" .. W.decode(s:sub(1, BIG)):gsub("&", "&amp;"):gsub("<", "&lt;") .. "</pre>" .. cut)
end
-- page at local/arquivos... or local/arquivo/...; then its images and whether it is the explorer
-- own page (a .html on disk gets no file links)
function F.page(url)
  if url:find(VIEW, 1, true) ~= 1 then return listing(W.urldecode(url:sub(#ROOT + 2))), nil, true end
  local html, images, own = view(W.urldecode(url:sub(#VIEW + 1)))
  return html, images, own ~= false
end

-- ===== playing from disk =====
-- images in cells: {w=, h=, lines = {{text, front, back}}, secs=, pal=}
local DEFAULT = {0xF0F0F0, 0xF2B233, 0xE57FD8, 0x99B2F2, 0xDEDE6C, 0x7FCC19, 0xF2B2CC, 0x4C4C4C,
  0x999999, 0x4C99B2, 0xB266E5, 0x3366CC, 0x7F664C, 0x57A64E, 0xCC4C4C, 0x111111}
local function palette(...)
  local p = {}
  for i = 1, 16 do p[i] = DEFAULT[i] end
  for _, t in ipairs{...} do
    for i, c in pairs(t) do
      p[i + 1] = c[2] and floor(c[1] * 255) * 65536 + floor(c[2] * 255) * 256 + floor(c[3] * 255) or c[1]
    end
  end
  local out = {}
  for i = 1, 16 do out[i] = string.char(floor(p[i] / 65536) % 256, floor(p[i] / 256) % 256, p[i] % 256) end
  return table.concat(out)
end
-- .bimg may come from another player: it is read as data (the textutils.serialize format), without load,
-- because textutils.unserialize runs the text. Limits on size, values and nesting
local MAXDATA, MAXVALUES, MAXDEPTH = 1048576, 100000, 16
local ESCAPES = {a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v", ["\\"] = "\\",
  ['"'] = '"', ["'"] = "'", ["\n"] = "\n"}
local function data(s)
  assert(#s <= MAXDATA, "too big")
  local pos, count = 1, 0
  local function take(pattern)
    local a, b, c = s:find("^" .. pattern, pos)
    if not a then return nil end
    pos = b + 1
    return c or s:sub(a, b)
  end
  local function skip()
    repeat take("%s*") until not take("%-%-[^\n]*")
  end
  local function quoted(q)
    local out = {}
    while true do
      local a = assert(s:find(q == '"' and '[\\"]' or "[\\']", pos), "unfinished text")
      out[#out + 1] = s:sub(pos, a - 1)
      pos = a + 1
      if s:sub(a, a) == q then return table.concat(out) end
      local code = take("%d%d?%d?")
      if code then out[#out + 1] = string.char(tonumber(code))
      elseif take("x") then out[#out + 1] = string.char(tonumber(assert(take("%x%x")), 16))
      elseif take("z") then take("%s*")
      else
        out[#out + 1] = assert(ESCAPES[s:sub(pos, pos)], "escape")
        pos = pos + 1
      end
    end
  end
  local value
  local function fields(depth)
    local t, n = {}, 0
    while true do
      skip()
      if take("}") then return t end
      local key
      if s:find("^%[[^%[=]", pos) then
        pos = pos + 1
        key = value(depth)
        skip() assert(take("%]"))
        skip() assert(take("="))
      else key = take("([%a_][%w_]*)%s*=") end
      local v = value(depth)
      if key == nil then n = n + 1 key = n end
      assert(type(key) == "string" or type(key) == "number", "chave")
      t[key] = v
      skip()
      if not take("[,;]") then assert(take("}"), "missing }") return t end
    end
  end
  function value(depth)
    skip()
    count = count + 1
    assert(count <= MAXVALUES, "too many values")
    if take("{") then
      assert(depth < MAXDEPTH, "nested too deeply")
      return fields(depth + 1)
    end
    local q = take("[\"']")
    if q then return quoted(q) end
    local eq = take("%[(=*)%[")
    if eq then
      take("\n")
      local a, b = s:find("]" .. eq .. "]", pos, true)
      local out = s:sub(pos, assert(a, "unfinished text") - 1)
      pos = b + 1
      return out
    end
    local minus = take("%-")
    local num = take("0[xX]%x+") or take("%d+%.?%d*[eE][%+%-]?%d+") or take("%d+%.?%d*") or take("%.%d+")
    if num then return (minus and -1 or 1) * assert(tonumber(num)) end
    local word = not minus and take("[%a_]+")
    if word == "true" then return true end
    if word == "false" then return false end
    assert(word == "nil", "not a value")
  end
  local out = value(0)
  skip()
  assert(pos > #s, "text left over")
  return out
end
local function seconds(v)
  assert(type(v) == "number" and v >= 0 and v <= 3600, "duracao")
  return v
end
local function bimg(s)
  local t = data(s)
  assert(type(t) == "table" and type(t[1]) == "table", "bimg without frames")
  local out = {}
  for i, f in ipairs(t) do
    for _, l in ipairs(f) do assert(type(l) == "table" and type(l[1]) == "string" and type(l[2]) == "string" and type(l[3]) == "string") end
    out[i] = {lines = f, pal = palette(t.palette or {}, f.palette or {}), secs = #t > 1 and seconds(f.duration or t.secondsPerFrame or 0.05) or 1}
  end
  return out
end
local function nfp(s)
  local lines = {}
  for l in (s:gsub("\r", "") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = {(" "):rep(#l), ("0"):rep(#l), l} end
  while lines[1] and lines[#lines][3] == "" do lines[#lines] = nil end
  return {{lines = lines, pal = palette(), secs = 1}}
end
-- one frame the size of the screen, centered; transparent becomes white text on a black background
local function cells(lines, w, h)
  local width = 0
  for _, l in ipairs(lines) do width = max(width, #l[1]) end
  local x, y = max(0, floor((w - width) / 2)), max(0, floor((h - #lines) / 2))
  local out = {}
  for r = 1, h do
    local l = lines[r - y]
    for i, blank in ipairs{" ", "0", "f"} do
      local s = l and l[i] or ""
      if i > 1 then s = s:gsub(" ", blank) end
      s = blank:rep(x) .. s
      out[#out + 1] = (s .. blank:rep(w)):sub(1, w)
    end
  end
  return table.concat(out)
end

-- the same conversation as the relay (tv.lua does not know the difference): /open, /c/sid/n, /close
local function source(path)
  local e, title = ext(path), name(path)
  local data = read(path)
  local frames, sound, secs, fps
  if e == "dfpwm" then
    local label = title:sub(1, 40)
    sound, secs, fps = data, #data / 6000, 1
    frames = {{lines = {{label, ("0"):rep(#label), ("f"):rep(#label)}}, pal = palette(), secs = secs}}
  else
    frames = e == "nfp" and nfp(data) or bimg(data)
    secs = 0
    for _, f in ipairs(frames) do secs = secs + f.secs end
    fps = #frames > 1 and max(1, min(20, floor(1 / frames[1].secs + 0.5))) or 1
  end
  local sizes, base = {}, 0
  local function at(t)
    for _, f in ipairs(frames) do
      if t < f.secs then return f end
      t = t - f.secs
    end
    return frames[#frames]
  end
  local function chunk(k)
    local start = base + k * 2
    local n = min(2 * fps, ceil((secs - start) * fps - 0.001))
    if n <= 0 then return 410, "end" end
    local al = sound and sound:sub(start * 6000 + 1, start * 6000 + 12000) or ""
    local grp = #frames > 1 and 1 or n
    local head, body = {n, fps, grp, #al}, {al}
    for _, s in ipairs(sizes) do
      local out, made = {}, {}
      for j = 0, n - 1 do
        local f = at(start + j / fps)
        made[f] = made[f] or cells(f.lines, s[1], s[2])
        if j % grp == 0 then out[#out + 1] = f.pal end
        out[#out + 1] = made[f]
      end
      body[#body + 1] = table.concat(out)
      head[#head + 1] = #body[#body]
    end
    return 200, table.concat(head, " ") .. "\n" .. table.concat(body)
  end
  local asked = {}
  return {
    request = function(p)
      asked[#asked + 1] = p
      os.queueEvent("nexus_disk", #asked)
    end,
    read = function(ev)
      local p = ev[1] == "nexus_disk" and asked[ev[2]]
      if not p then return end
      local list = p:match("^/open%?.-&s=([%dx,]+)")
      if list then
        sizes, base = {}, floor(tonumber(p:match("&t=(%d+)")) or 0)
        for w, h in list:gmatch("(%d+)x(%d+)") do sizes[#sizes + 1] = {tonumber(w), tonumber(h)} end
        return p, 200, "0 " .. ceil(secs) .. " 2\n" .. title
      end
      local k = p:match("^/c/0/(%d+)")
      if k then return p, chunk(tonumber(k)) end
      return p, 200, "ok"
    end,
  }
end

-- video that CraftOS cannot decode: goes to the relay, if there is one
local function movie(path)
  if fs.getSize(path) > LARGEST then return end
  local tv = assert(loadfile((NEXUS_DIR or "/nexus") .. "/tv.lua", nil, _ENV))()
  local relay = tv.find()
  if relay then return tv.upload(relay, read(path), name(path)) end
end
-- touch on an item: address to open, or nil and the source for the player, or nil, nil and why not.
-- need downloads the part it is given, if missing
function F.open(encoded, need)
  local path = W.urldecode(encoded)
  if fs.isDir(path) then return path == "" and ROOT or ROOT .. "/" .. enc(path) end
  if KINDS[ext(path)] == "files.mp4" and fs.exists(path) then
    local why = need and need("video")
    if why then return nil, nil, why end
    local ok, s = pcall(movie, path)
    if ok and s then return nil, s end
  end
  if PLAYS[ext(path)] and fs.exists(path) then
    local ok, s = pcall(source, path)
    if ok then return nil, s end
  end
  return VIEW .. enc(path)
end

return F
