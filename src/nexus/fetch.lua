-- fetch: um pedido de script (fetch, XHR, <script>) com cookies, redirecionamentos e CORS
-- data = sitedata; resolve(base, href); HEAD = cabecalhos do proprio navegador
local data, resolve, HEAD = ...
local MAX_HOPS = 20
local SAFE = {["cache-control"] = true, ["content-language"] = true, ["content-length"] = true, ["content-type"] = true,
  expires = true, ["last-modified"] = true, pragma = true}
local FORM = {["application/x-www-form-urlencoded"] = true, ["multipart/form-data"] = true, ["text/plain"] = true}
local function words(s, pattern)
  local out = {}
  for w in (s or ""):lower():gmatch(pattern or "[^,%s]+") do out[w] = true end
  return out
end

-- req = {url, method, body, headers, cred}; sem cred e um <script>: sem CORS, com os cookies do destino
-- send(url, method, headers, body, on(code, texto, tipo, cabecalhos, computer), prepare(computer, headers)); done(code, texto, tipo, url final, cabecalhos)
return function(page, req, send, done)
  local url, method, body, user = req.url, req.method or "GET", req.body, {}
  for k, v in pairs(req.headers or {}) do user[k] = v end
  local cred, origin = req.cred, data.origin(page) or "null"
  local hops, tainted = 0, false
  local function fail() done(0, "", "", url) end
  local function headers(more)
    local h = {}
    for k, v in pairs(HEAD) do h[k] = v end
    for k, v in pairs(more) do h[k] = v end
    h.Referer = data.referer(page, url)
    return h
  end
  local function hop()
    local cross = cred ~= nil and data.origin(url) ~= origin
    local with = cred ~= "omit" and not (cred == "same-origin" and cross)
    local me = tainted and "null" or origin
    local function allowed(h)
      local who = h["access-control-allow-origin"]
      if cred == "include" then return who == me and h["access-control-allow-credentials"] == "true" end
      return who == me or who == "*"
    end
    local function go()
      local h = headers(user)
      h.Cookie = with and data.header(url, {from = page, method = method}) or nil
      if cross or cred and method ~= "GET" and method ~= "HEAD" then h.Origin = me end
      -- a .local name keeps its cookies under the computer that answers for it
      local function prepare(computer, headers_) headers_.Cookie = data.header(data.scope(url, computer), {from = page, method = method}) end
      send(url, method, h, body, function(code, text, kind, got, computer)
        if code == 0 then return fail() end
        got = data.lower(got)
        if with and got["set-cookie"] then data.set(data.scope(url, computer), got["set-cookie"], page) end
        got["set-cookie"] = nil
        if cross and not allowed(got) then return fail() end
        local to = (code == 301 or code == 302 or code == 303 or code == 307 or code == 308) and got.location and resolve(url, got.location)
        if to then
          hops = hops + 1
          if hops > MAX_HOPS then return fail() end
          if cross and data.origin(to) ~= data.origin(url) then tainted = true end
          if code == 303 and method ~= "HEAD" or (code == 301 or code == 302) and method == "POST" then
            method, body = "GET", nil
            for k in pairs(user) do if k:lower() == "content-type" then user[k] = nil end end
          end
          url = to
          return hop()
        end
        if cross then
          local show = words(got["access-control-expose-headers"])
          for k in pairs(got) do
            if not (SAFE[k] or show[k] or show["*"] and cred ~= "include") then got[k] = nil end
          end
        end
        done(code, text, kind, url, got)
      end, with and prepare or nil)
    end
    if not cross then return go() end
    -- preflight: so o que um formulario ja faria vai sem o servidor de la aceitar antes
    local custom = {}
    for k, v in pairs(user) do
      local n = k:lower()
      if not (n == "accept" or n == "accept-language" or n == "content-language"
        or n == "content-type" and FORM[v:lower():match("^[^;%s]*")]) then custom[#custom + 1] = n end
    end
    table.sort(custom)
    if (method == "GET" or method == "HEAD" or method == "POST") and not custom[1] then return go() end
    local ask = headers({Origin = me, ["Access-Control-Request-Method"] = method,
      ["Access-Control-Request-Headers"] = custom[1] and table.concat(custom, ",") or nil})
    send(url, "OPTIONS", ask, nil, function(code, _, _, got)
      got = data.lower(got)
      if code < 200 or code > 299 or not allowed(got) then return fail() end
      local star = cred ~= "include"
      local methods, names = words(got["access-control-allow-methods"]), words(got["access-control-allow-headers"])
      if not (method == "GET" or method == "HEAD" or method == "POST" or methods[method:lower()] or star and methods["*"]) then return fail() end
      for _, n in ipairs(custom) do
        if not (names[n] or star and names["*"] and n ~= "authorization") then return fail() end
      end
      go()
    end)
  end
  hop()
end
