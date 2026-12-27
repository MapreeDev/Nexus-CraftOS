-- o Lua do jogo (Cobalt) conta os locais com mais rigor que o luajit (teto de 200):
-- cada modulo tem de compilar mesmo com 50 locais a mais, ou seja, usar no maximo 150
local DUMMY = {}
for i = 1, 50 do DUMMY[i] = "folga" .. i end
DUMMY = "local " .. table.concat(DUMMY, ", ") .. "\n"
for _, f in ipairs{"core", "dom", "gen", "init", "lex", "lib", "lib2", "parse"} do
  local h = assert(io.open("src/nexus/js/" .. f .. ".lua"))
  local src = h:read("*a")
  h:close()
  -- os locais extras entram no corpo do modulo: depois de "return function(...)", se houver
  local out, n = src:gsub("(\nreturn function%b()[^\n]*\n)", "%1" .. DUMMY, 1)
  if n == 0 then out = DUMMY .. src end
  local ok, err = (loadstring or load)(out, f)
  assert(ok, "falhou: " .. f .. ".lua passa de 150 locais no modulo: " .. tostring(err))
end
print("LOCALS OK")
