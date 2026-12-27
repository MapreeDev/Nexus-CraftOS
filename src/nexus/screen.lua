-- the frame the relay sends in letters (Screen.java: Doom and WebGPU). Per size: 1 byte (1: the palette follows),
-- 48 bytes of palette, 1 byte of rows, and per row: y, x, n, text, front, back.
-- sizes: {{w=, h=}, ...}; palette(i, 48 bytes); row(i, x, y, text, front, back), with x and y from 0.
-- checks everything (fails with the bad-reply text) and returns the position after the frame
local DIR = NEXUS_DIR or "/nexus"
local t = assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR).t
return function(body, p, sizes, palette, row)
  for i, size in ipairs(sizes) do
    local flag = body:byte(p)
    assert(flag == 0 or flag == 1, t("net.bad_relay_reply"))
    p = p + 1
    if flag == 1 then
      assert(#body >= p + 47, t("net.bad_relay_reply"))
      palette(i, body:sub(p, p + 47))
      p = p + 48
    end
    local rows = body:byte(p)
    assert(rows, t("net.bad_relay_reply"))
    p = p + 1
    for _ = 1, rows do
      local y, x, n = body:byte(p, p + 2)
      assert(n and n > 0 and y < size.h and x + n <= size.w and #body >= p + 2 + 3 * n, t("net.bad_relay_reply"))
      local text = body:sub(p + 3, p + 2 + n)
      local fg, bg = body:sub(p + 3 + n, p + 2 + 2 * n), body:sub(p + 3 + 2 * n, p + 2 + 3 * n)
      assert(not fg:find("[^0-9a-f]") and not bg:find("[^0-9a-f]"), t("net.bad_relay_reply"))
      row(i, x, y, text, fg, bg)
      p = p + 3 + 3 * n
    end
  end
  return p
end
