-- icones pequenos: conhecidos saem desenhados ponto a ponto, traco fino sai com um ponto, <use> funciona
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
-- desenho em linhas de "#" e ".", cortado na tinta
local function ink(body, n, vb)
  local im = E.decode(('<svg viewBox="%s">%s</svg>'):format(vb or "0 0 24 24", body), 24, 24, n, n, {0, 0, 0, 1})
  if not im then return "nada" end
  local rows = {}
  for y = 0, n - 1 do
    local r = ""
    for x = 1, n do r = r .. (im.a[y * n + x] > 0.4 and "#" or ".") end
    rows[#rows + 1] = r
  end
  while rows[1] and not rows[1]:find("#") do table.remove(rows, 1) end
  while rows[#rows] and not rows[#rows]:find("#") do rows[#rows] = nil end
  local a, b = n, 1
  for _, r in ipairs(rows) do a, b = math.min(a, r:find("#") or n), math.max(b, n + 1 - (r:reverse():find("#") or n)) end
  for i = 1, #rows do rows[i] = rows[i]:sub(a, b) end
  return table.concat(rows, "/")
end
local function line(d, w) return ('<path d="%s" fill="none" stroke="#000" stroke-width="%s"/>'):format(d, w or 2) end
local function is(got, want, name) assert(got == want, name .. ": " .. got .. " em vez de " .. want) end
is(ink(line("M18 6 6 18M6 6l12 12"), 4), "#.#/.#./#.#", "x de traco")
is(ink('<path d="M5 6l1-1 6 6 6-6 1 1-6 6 6 6-1 1-6-6-6 6-1-1 6-6z"/>', 4), "#.#/.#./#.#", "x preenchido")
is(ink(line("M4 6h16M4 12h16M4 18h16"), 5), "#####/...../#####/...../#####", "menu")
is(ink(line("M20 6 9 17l-5-5", 1.5), 5), "....#/...#./#.#../.#...", "certo")
is(ink(line("m6 9 6 6 6-6"), 6), "#...#/.#.#./..#..", "seta de lista")
is(ink(line("M5 12h14M12 5l7 7-7 7"), 5), "..#../...#./#####/...#./..#..", "seta")
is(ink(line("M12 5v14M5 12h14"), 6), "..#../..#../#####/..#../..#..", "mais em grade par")
-- traco fino que nao e icone conhecido: retas com um ponto so, espelhadas
is(ink(line("M4 4h16v16H4z", 1.5), 6), "######/#....#/#....#/#....#/#....#/######", "quadrado")
is(ink(line("M2 12h20M2 4h20", 1.5), 6):gsub("%.", ""), "######//######", "duas retas")
-- cheio e detalhado nao vira icone conhecido
is(ink('<path d="M4 4h16v16H4z"/>', 6), "####/####/####/####", "quadrado cheio")
assert(ink('<circle cx="12" cy="12" r="10"/>', 6):find("####"), "bolinha")
-- sprite: symbol com viewBox e <use>
is(ink('<defs><symbol id="i" viewBox="0 0 10 10"><rect width="10" height="5"/></symbol></defs><use href="#i"/>', 4), "####/####", "use de symbol")
is(ink('<defs><path id="p" d="M0 0h12v24H0z"/></defs><use xlink:href="#p" x="12"/>', 4), "##/##/##/##", "use com x")
print("ICONS OK")
