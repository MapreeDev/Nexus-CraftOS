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
-- devolve raiz, lista de folhas de estilo {css=..}|{href=..}, titulo, classes usadas, ids usados
-- js: guarda os scripts e os atributos on*
function M.parse(html, ent, tick, js)
  local root = {tag = "#root", attrs = {}, children = {}}
  local cur, sheets, title = root, {}, nil
  local classes, ids, count = {}, {}, 0
  local function add(n) n.parent = cur cur.children[#cur.children + 1] = n end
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
          if name == "script" or name == "style" or name == "template" or name == "svg" or name == "title" or name == "textarea" or name == "iframe" or name == "math" then
            local z, z2
            if raw:sub(-1) ~= "/" then
              local q = i
              while true do
                local c1, c2, nm = html:find("</([%a]+)[^>]*>", q)
                if not c1 then z, z2 = #html + 1, #html break end
                if nm:lower() == name then z, z2 = c1, c2 break end
                q = c2 + 1
              end
              local body = html:sub(i, z - 1)
              i = z2 + 1
              if name == "svg" then node.svg = html:sub(a, z2) end
              if name == "style" then
                if not at.media or at.media ~= "print" then sheets[#sheets + 1] = {css = body, media = at.media} end
              elseif name == "title" and not title then title = ent(body):gsub("%s+", " ")
              elseif name == "textarea" then node.children[1] = {text = ent(body), parent = node}
              elseif name == "script" and js then node.code = body end
            end
            if name == "svg" or name == "textarea" or name == "script" and js then add(node) end
          elseif name == "link" then
            if at.rel and at.rel:lower():find("stylesheet") and at.href and not at.rel:find("alternate") and at.media ~= "print" then
              sheets[#sheets + 1] = {href = at.href, media = at.media}
            end
          elseif name == "base" or name == "meta" then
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
  return root, sheets, title, classes, ids
end

return M
