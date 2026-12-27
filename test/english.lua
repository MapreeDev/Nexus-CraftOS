-- no Portuguese left in texts or comments outside the pt tables; accented letters and a few unmistakable words.
-- src/nexus/js is not scanned yet.
local WORDS = {"nao", "voce", "tambem", "entao", "porque", "quando", "uma", "nenhum", "sem", "arquivo", "arquivos", "pasta", "senha", "rede",
  "computador", "servidor", "pagina", "endereco", "mensagem", "tela", "jogo", "para", "pedido", "resposta", "falta", "placa", "botao", "baixar", "agora"}
-- names and values that code and saved data use, not text
local ALLOW = {"browser:arquivos", "browser:rede", "local/arquivos", "local/arquivo", "local/rede", "Idioma/Language", "Portugu\\234s"}
local function plain(s, what) return (s:gsub(what:gsub("%p", "%%%0"), "")) end
local found, files = {}, 0
for path in io.popen("find src apps nexusnet relay/src install.lua -type f \\( -name '*.lua' -o -name '*.js' -o -name '*.html' -o -name '*.java' \\) | LC_ALL=C sort"):lines() do
  if not path:find("^src/nexus/js/") and path ~= "src/nexus/lang/pt.lua" then
    local f = assert(io.open(path, "rb"))
    local code = f:read("*a")
    f:close()
    files = files + 1
    code = code:gsub("(\n( +)pt: {.-\n%2},)", function(block) return (block:gsub("[^\n]", "")) end) -- the Zap dictionaries
    code = code:gsub('%f[%w]pt = "[^\n]-" }', ""):gsub('%f[%w]pt = "[^\n]-"', "") -- NexusNet
    local line = 0
    for text in (code .. "\n"):gmatch("([^\n]*)\n") do
      line = line + 1
      for _, a in ipairs(ALLOW) do text = plain(text, a) end
      -- .lua is Latin-1, the others UTF-8; either may write an accent as an escape
      local accent = path:find("%.lua$") and text:find("[\224-\227\231\233\234\237\243-\245\250]%a") or
        not path:find("%.lua$") and text:find("\195[\160-\163\167\169\170\173\179-\181\186]") or
        text:find("%a\\2[2-5]%d%a") or text:find("%a\\u00[eEfF]%x")
      local word
      local low = text:lower()
      for _, w in ipairs(WORDS) do
        if low:find("%f[%a]" .. w .. "%f[%A]") then word = w break end
      end
      if accent or word then found[#found + 1] = path .. ":" .. line .. ": " .. text:match("^%s*(.-)%s*$"):sub(1, 100) end
    end
  end
end
assert(files > 100, "failed: scanned only " .. files .. " files")
assert(#found == 0, "failed: " .. #found .. " lines in Portuguese\n" .. table.concat(found, "\n"))
print("ENGLISH OK")
