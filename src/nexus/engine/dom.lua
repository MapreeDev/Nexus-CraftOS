-- dom: HTML -> arvore de nos
local M = {}
local function set(s) local t = {} for w in s:gmatch("%S+") do t[w] = true end return t end
local VOID = set("area base br col embed hr img input link meta param source track wbr")
local BLOCK = set("address article aside blockquote details div dl fieldset figcaption figure footer form h1 h2 h3 h4 h5 h6 header hr main menu nav ol p pre section table ul")
local CLOSED_BY = {
  li = set("li"), dt = set("dt dd"), dd = set("dt dd"), option = set("option optgroup"),
  tr = set("tr tbody tfoot thead"), td = set("td th tr tbody tfoot"), th = set("td th tr tbody tfoot"),
  thead = set("tbody tfoot"), tbody = set("tbody tfoot"), p = BLOCK,
}
local SCOPE = {li = set("ul ol menu"), dt = set("dl"), dd = set("dl"), tr = set("table"), td = set("table"), th = set("table"),
  thead = set("table"), tbody = set("table"), p = set("div section article td th li button main body"), option = set("select")}

-- como no navegador, aspa so abre valor logo depois de "="
local function tagEnd(s, i)
  while true do
    local a = s:find("[=>]", i)
    if not a then return nil end
    if s:sub(a, a) == ">" then return a end
    local _, q, c = s:find("^%s*([\"']?)", a + 1)
    if c == "" then
      local _, z = s:find("^[^%s>]*", q + 1)
      i = z + 1
    else
      local b = s:find(c, q + 1, true)
      if not b then return s:find(">", a, true) end
      i = b + 1
    end
  end
end
local function attributes(s, ent, js)
  local t, i = {}, 1
  while true do
    local a, b, name = s:find("([^%s=/\"'<>]+)", i)
    if not a then break end
    name = name:lower()
    local _, eq = s:find("^%s*=%s*", b + 1)
    local v = ""
    if eq then
      local q = s:sub(eq + 1, eq + 1)
      if q == '"' or q == "'" then
        local z = s:find(q, eq + 2, true) or #s + 1
        v = s:sub(eq + 2, z - 1)
        b = z
      else
        local _, z = s:find("^[^%s>]+", eq + 1)
        z = z or eq
        v = s:sub(eq + 1, z)
        b = z
      end
    end
    if t[name] == nil and (js or name:sub(1, 2) ~= "on") and name ~= "srcset" then
      t[name] = v:find("&", 1, true) and ent(v) or v
    end
    -- do srcset so a primeira opcao: a lista inteira pesa muito na memoria
    if name == "srcset" then
      v = v:match("^[%s,]*(%S+)")
      v = v and v:gsub(",$", "")
      if v then t.srcset = v:find("&", 1, true) and ent(v) or v end
    end
    i = b + 1
  end
  return t
end

M.attributes = attributes

-- ===== SVG: com JavaScript o interior vira nos, so quando alguem olha os filhos =====
local CASE = {}
for w in ([[viewBox preserveAspectRatio gradientUnits gradientTransform patternUnits patternTransform patternContentUnits
clipPathUnits maskUnits maskContentUnits spreadMethod pathLength stdDeviation textLength lengthAdjust markerWidth markerHeight
markerUnits refX refY startOffset baseFrequency numOctaves linearGradient radialGradient clipPath foreignObject textPath]]):gmatch("%a+") do
  CASE[w:lower()] = w
end
M.CASE = CASE
local function inXml(p, n) n.parent = p p.children[#p.children + 1] = n end
-- XML: "<x/>" fecha sozinho e nada e omitido
local function xml(s, ent, top)
  local cur, i = top, 1
  local function str(t) return t:find("&", 1, true) and ent(t) or t end
  while true do
    local a = s:find("<", i, true)
    if (a or #s + 1) > i then inXml(cur, {text = str(s:sub(i, (a or 0) - 1))}) end
    if not a then break end
    if s:sub(a + 1, a + 3) == "!--" then
      local z = s:find("-->", a + 4, true)
      if not z then break end
      inXml(cur, {comment = s:sub(a + 4, z - 1)}) i = z + 3
    else
      local close, name, p = s:match("^<(/?)([%a][%w:%-]*)()", a)
      local e = name and tagEnd(s, p) or s:find(">", a, true)
      if not e then break end
      i = e + 1
      if close == "/" then
        local n = cur
        while n ~= top and n.tag ~= name:lower() do n = n.parent end
        if n ~= top then cur = n.parent end
      elseif name then
        local raw = s:sub(p, e - 1)
        local at = attributes(raw, ent, true)
        local n = {tag = name:lower(), attrs = at, children = {}, ns = "svg"}
        if at.class then
          n.cls = {}
          for w in at.class:gmatch("%S+") do n.cls[w] = true end
        end
        inXml(cur, n)
        if raw:sub(-1) ~= "/" then cur = n end
      end
    end
  end
  return top
end
M.xml = xml
local function lazy(node, body, ent)
  node.ns, node.children = "svg", nil
  return setmetatable(node, {__index = function(n, k)
    if k ~= "children" then return nil end
    rawset(n, "children", {})
    xml(body, ent, n)
    return rawget(n, "children")
  end})
end

-- ===== de volta para HTML =====
local function esc(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
local function serialize(n, out)
  if n.text then out[#out + 1] = esc(n.text) return end
  if n.comment then out[#out + 1] = "<!--" .. n.comment .. "-->" return end
  if n.svg and not n.stale then out[#out + 1] = n.svg return end
  local svg = n.ns == "svg"
  local tag = svg and CASE[n.tag] or n.tag
  out[#out + 1] = "<" .. tag
  for k, v in pairs(n.attrs) do out[#out + 1] = " " .. (svg and CASE[k] or k) .. '="' .. esc(v):gsub('"', "&quot;") .. '"' end
  out[#out + 1] = ">"
  if VOID[n.tag] then return end
  if n.code then out[#out + 1] = n.code end
  for _, c in ipairs(n.children) do serialize(c, out) end
  out[#out + 1] = "</" .. tag .. ">"
end
M.serialize = serialize
-- o script mexeu dentro do <svg>: refaz o texto que o desenho usa
function M.redraw(n)
  local out = {}
  n.stale, n.svg = true, nil
  serialize(n, out)
  n.stale, n.svg = nil, table.concat(out)
end
-- devolve raiz, lista de folhas de estilo {css=..}|{href=..}, titulo, classes usadas, ids usados
-- js: guarda os scripts e os atributos on*
function M.parse(html, ent, tick, js)
  local root = {tag = "#root", attrs = {}, children = {}}
  local cur, sheets, title = root, {}, nil
  local classes, ids, count = {}, {}, 0
  -- <template shadowrootmode>: o conteudo vira a arvore de sombra do pai
  local function shadow(host, body, mode)
    local inner, _, _, cls, is = M.parse(body, ent, tick, true)
    local s = {tag = "#fragment", attrs = {}, children = {}, host = host, mode = mode, declared = true}
    local function take(n)
      for _, c in ipairs(n.children) do
        if c.tag == "html" or c.tag == "head" or c.tag == "body" then take(c)
        else c.parent = s s.children[#s.children + 1] = c end
      end
    end
    take(inner)
    for k in pairs(cls) do classes[k] = true end
    for k in pairs(is) do ids[k] = true end
    host.shadow, root.scoped = s, true
  end
  local function add(n)
    local last = js and n.text and cur.children[#cur.children]
    if last and last.text then last.text = last.text .. n.text return end
    n.parent = cur cur.children[#cur.children + 1] = n
  end
  if js and html:find("\r", 1, true) then html = html:gsub("\r\n?", "\n") end
  local i, lower = 1, nil
  while true do
    local a = html:find("<", i, true)
    if (a or #html + 1) > i then
      local t = html:sub(i, (a or 0) - 1)
      add({text = t:find("&", 1, true) and ent(t) or t})
    end
    if not a then break end
    count = count + 1
    if tick and count % 400 == 0 then tick() end
    if html:sub(a + 1, a + 3) == "!--" then
      local _, e = html:find("-->", a + 4, true)
      if not e then break end
      if js then add({comment = html:sub(a + 4, e - 3)}) end
      i = e + 1
    else
      local close, name, p = html:match("^<(/?)([%a][%w:%-]*)()", a)
      if not name then
        local e = html:find("^<[!?/]", a) and html:find(">", a, true)
        if e then i = e + 1 else add({text = "<"}) i = a + 1 end
      else
        name = name:lower()
        local e = tagEnd(html, p)
        if not e then break end
        i = e + 1
        if close == "/" then
          local n = cur
          while n and n.tag ~= name do n = n.parent end
          if n and n.parent then cur = n.parent
          elseif name == "p" or name == "br" then add({tag = name, attrs = {}, children = {}}) end
        else
          local raw = html:sub(p, e - 1)
          local at = attributes(raw, ent, js)
          while CLOSED_BY[cur.tag] or cur.tag == "span" do
            -- fecha <p>, <li>, <td>... que ficaram abertos
            local n, hit = cur, nil
            while n and n.parent do
              if CLOSED_BY[n.tag] and CLOSED_BY[n.tag][name] then hit = n break end
              if BLOCK[n.tag] or n.tag == "td" or n.tag == "th" then break end
              n = n.parent
            end
            if not hit then break end
            cur = hit.parent
          end
          local node = {tag = name, attrs = at, children = {}}
          if at.class then
            local c = {}
            for w in at.class:gmatch("%S+") do c[w] = true classes[w] = true end
            node.cls = c
          end
          if at.id then ids[at.id] = true end
          if name == "script" or name == "style" or name == "template" or name == "svg" or name == "title" or name == "textarea" or name == "iframe" or name == "math" or name == "noscript" and js then
            local z, z2
            if raw:sub(-1) ~= "/" then
              local q, depth = i, 0
              while true do
                local c1, c2, nm = html:find("</([%a]+)[^>]*>", q)
                if not c1 then z, z2 = #html + 1, #html break end
                if name == "template" then -- um template pode conter outros
                  for _ in html:sub(q, c1 - 1):gmatch("<[tT][eE][mM][pP][lL][aA][tT][eE][%s/>]") do depth = depth + 1 end
                end
                if nm:lower() == name then
                  if depth == 0 then z, z2 = c1, c2 break end
                  depth = depth - 1
                end
                q = c2 + 1
              end
              local body = html:sub(i, z - 1)
              if js and (name == "style" or name == "title" or name == "noscript") then node.body = body end
              i = z2 + 1
              if name == "svg" then
                node.svg = html:sub(a, z2)
                if js then lazy(node, body, ent) end
              end
              if name == "style" then
                if not at.media or at.media ~= "print" then sheets[#sheets + 1] = {css = body, media = at.media} end
              elseif name == "title" and not title then title = ent(body):gsub("%s+", " ")
              elseif name == "textarea" then node.children[1] = {text = ent(body), parent = node}
              elseif name == "script" and js then node.code = body
              elseif name == "template" and at.shadowrootmode and cur.parent then shadow(cur, body, at.shadowrootmode)
              elseif name == "template" and js then node.tpl = body end
            end
            if name == "template" and at.shadowrootmode then
            elseif name == "svg" or name == "textarea" or name == "script" and js then add(node)
            elseif js or name == "iframe" then -- o iframe de um player ocupa lugar (media.lua)
              -- o React conta estes nos ao hidratar; o desenho os ignora
              node.ghost = true
              local body = node.body
              if name == "style" then node.code = body
              elseif (name == "title" or name == "noscript") and body then node.children[1] = {text = ent(body), parent = node} end
              node.body = nil
              add(node)
            end
          elseif name == "link" then
            if js then node.ghost = true add(node) end
            if at.rel and at.rel:lower():find("stylesheet") and at.href and not at.rel:find("alternate") and at.media ~= "print" then
              sheets[#sheets + 1] = {href = at.href, media = at.media}
            end
          elseif name == "base" or name == "meta" then
            if js then node.ghost = true add(node) end
          else
            add(node)
            if not VOID[name] then cur = node end
          end
        end
      end
    end
  end
  -- garante <html><body> mesmo quando o site nao escreve as tags
  local function child(n, tag) for _, c in ipairs(n.children) do if c.tag == tag then return c end end end
  local function wrap(p, tag, keep)
    local n = {tag = tag, attrs = {}, children = {}, parent = p}
    local left = {}
    for _, c in ipairs(p.children) do
      if c.tag and keep == c.tag then left[#left + 1] = c else n.children[#n.children + 1] = c c.parent = n end
    end
    left[#left + 1] = n
    p.children = left
    return n
  end
  local h = child(root, "html") or wrap(root, "html")
  if not child(h, "body") and not child(h, "frameset") then wrap(h, "body", "head") end
  if js and not child(h, "head") then
    -- como no navegador, <title> e <meta> soltos no comeco vao para o <head>
    local head, b = {tag = "head", attrs = {}, children = {}, parent = h}, child(h, "body")
    local from = b and b.children or {}
    while from[1] and (from[1].ghost and from[1].tag ~= "iframe" and from[1].tag ~= "noscript" or from[1].tag == "title") do
      local c = table.remove(from, 1)
      c.parent = head
      head.children[#head.children + 1] = c
    end
    table.insert(h.children, 1, head)
  end
  return root, sheets, title, classes, ids
end

return M
