-- icones pequenos: conhecidos saem desenhados ponto a ponto, traco fino sai com um ponto, <use> funciona
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
-- desenho em linhas de "#" e ".", cortado na tinta
local function ink(body, n, vb)
  local im = E.decode(('<svg viewBox="%s">%s</svg>'):format(vb or "0 0 24 24", body), 24, 24, n, n, {0, 0, 0, 1})
  if not im then return "nada" end
  local rows = {}
  for y = 0, (im.h or n) - 1 do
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
-- icones que viravam um bloco: cada um tem de ter miolo, e o menu tres riscos
is(ink(line("M7 7h10v10M7 17 17 7"), 4), "####/..##/.#.#/#...", "seta diagonal")
is(ink(line("M3 6h18M3 12h18M3 18h18"), 4), "####/..../####/..../####", "menu de tres riscos em caixa de 4")
is(ink(line("M3 6h18M3 12h18M3 18h18"), 3), "###/.../###", "menu em 3")
is(ink(line("m6 9 6 6 6-6"), 10), "#.....#/.#...#./..#.#../...#...", "seta de lista grande")
is(ink(line("m9 18 6-6-6-6"), 10), "#.../.#../..#./...#/..#./.#../#...", "seta para o lado grande")
local insta = line("M7 2h10a5 5 0 0 1 5 5v10a5 5 0 0 1-5 5H7a5 5 0 0 1-5-5V7a5 5 0 0 1 5-5z") .. line("M16 11.37A4 4 0 1 1 12.63 8 4 4 0 0 1 16 11.37z") .. line("M17.5 6.5h.01")
is(ink(insta, 5), "#####/#..##/#.#.#/#...#/#####", "instagram")
is(ink(insta, 8), ".######./#....#.#/#..##..#/#.#..#.#/#.#..#.#/#..##..#/#......#/.######.", "instagram 8")
is(ink(line("M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"), 5), ".##../##.../##.../###.#/.###.", "lua")
is(ink(line("M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"), 5), ".##../##.../##.../###.#/.###.", "lua do feather")
local gear = line("M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z") .. '<circle cx="12" cy="12" r="3" fill="none" stroke="#000" stroke-width="2"/>'
is(ink(gear, 5), "#.#.#/.###./##.##/.###./#.#.#", "engrenagem")
local atom = '<circle r="2.05" fill="#000"/><g stroke="#000" stroke-width="1" fill="none"><ellipse rx="11" ry="4.2"/><ellipse rx="11" ry="4.2" transform="rotate(60)"/><ellipse rx="11" ry="4.2" transform="rotate(120)"/></g>'
is(ink(atom, 6, "-11.5 -10.23 23 20.46"), ".#..#./..##../##..##/##..##/..##../.#..#.", "atomo do React")
-- formas parecidas nao viram esses desenhos
assert(ink(line("M2 2h20v20H2z") .. '<circle cx="12" cy="12" r="5"/>', 5) ~= "#####/#..##/#.#.#/#...#/#####", "quadrado com bola nao e instagram")
print("ICONS OK")
