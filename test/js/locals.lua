-- the game's Lua (Cobalt) counts locals more strictly than luajit (limit of 200):
-- each module must compile even with 50 more locals, that is, use at most 150
local DUMMY = {}
for i = 1, 50 do DUMMY[i] = "spare" .. i end
DUMMY = "local " .. table.concat(DUMMY, ", ") .. "\n"
for _, f in ipairs{"core", "dom", "gen", "init", "lex", "lib", "lib2", "parse"} do
  local h = assert(io.open("src/nexus/js/" .. f .. ".lua"))
  local src = h:read("*a")
  h:close()
  -- the extra locals go into the module body: after "return function(...)", if there is one
  local out, n = src:gsub("(\nreturn function%b()[^\n]*\n)", "%1" .. DUMMY, 1)
  if n == 0 then out = DUMMY .. src end
  local ok, err = (loadstring or load)(out, f)
  assert(ok, "failed: " .. f .. ".lua has more than 150 locals in the module: " .. tostring(err))
end
print("LOCALS OK")
