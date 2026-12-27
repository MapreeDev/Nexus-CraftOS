-- o quadro que o relay manda em letras (Screen.java: Doom e WebGPU). Por tamanho: 1 byte (1: vem a paleta),
-- 48 bytes de paleta, 1 byte de linhas e por linha: y, x, n, texto, frente, fundo.
-- sizes: {{w=, h=}, ...}; palette(i, 48 bytes); row(i, x, y, texto, frente, fundo), com x e y a partir de 0.
-- Confere tudo (erra com bad) e devolve a posição depois do quadro
local BAD = "resposta inválida do relay"
return function(body, p, sizes, palette, row)
  for i, size in ipairs(sizes) do
    local flag = body:byte(p)
    assert(flag == 0 or flag == 1, BAD)
    p = p + 1
    if flag == 1 then
      assert(#body >= p + 47, BAD)
      palette(i, body:sub(p, p + 47))
      p = p + 48
    end
    local rows = body:byte(p)
    assert(rows, BAD)
    p = p + 1
    for _ = 1, rows do
      local y, x, n = body:byte(p, p + 2)
      assert(n and n > 0 and y < size.h and x + n <= size.w and #body >= p + 2 + 3 * n, BAD)
      local text = body:sub(p + 3, p + 2 + n)
      local fg, bg = body:sub(p + 3 + n, p + 2 + 2 * n), body:sub(p + 3 + 2 * n, p + 2 + 3 * n)
      assert(not fg:find("[^0-9a-f]") and not bg:find("[^0-9a-f]"), BAD)
      row(i, x, y, text, fg, bg)
      p = p + 3 + 3 * n
    end
  end
  return p
end
