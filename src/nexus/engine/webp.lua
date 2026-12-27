-- webp: RIFF (VP8, VP8L, VP8X, ALPH; animated = its first frame) -> image.lua format
-- VP8 key frame (RFC 6386). The loop filter is always left out: it only smooths the output
-- (prediction uses the points before it) and the screen has few points.
local dir = ...
local floor, byte, max = math.floor, string.byte, math.max
local lf = dir and loadfile(dir .. "/webpl.lua", nil, _ENV or getfenv())
local vp8l = lf and lf()

local P2 = {} for i = 0, 48 do P2[i] = 2 ^ i end
local NORM = {} for i = 1, 255 do local n, v = 0, i while v < 128 do v, n = v * 2, n + 1 end NORM[i] = n end
local CLIP = {} for i = -1024, 1279 do CLIP[i] = i < 0 and 0 or i > 255 and 255 or i end

local function nums(s) local t = {} for v in s:gmatch("%d+") do t[#t + 1] = tonumber(v) end return t end
local UPD = nums"255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 176 246 255 255 255 255 255 255 255 255 255 223 241 252 255 255 255 255 255 255 255 255 249 253 253 255 255 255 255 255 255 255 255 255 244 252 255 255 255 255 255 255 255 255 234 254 254 255 255 255 255 255 255 255 255 253 255 255 255 255 255 255 255 255 255 255 255 246 254 255 255 255 255 255 255 255 255 239 253 254 255 255 255 255 255 255 255 255 254 255 254 255 255 255 255 255 255 255 255 255 248 254 255 255 255 255 255 255 255 255 251 255 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 253 254 255 255 255 255 255 255 255 255 251 254 254 255 255 255 255 255 255 255 255 254 255 254 255 255 255 255 255 255 255 255 255 254 253 255 254 255 255 255 255 255 255 250 255 254 255 254 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 217 255 255 255 255 255 255 255 255 255 255 225 252 241 253 255 255 254 255 255 255 255 234 250 241 250 253 255 253 254 255 255 255 255 254 255 255 255 255 255 255 255 255 255 223 254 254 255 255 255 255 255 255 255 255 238 253 254 254 255 255 255 255 255 255 255 255 248 254 255 255 255 255 255 255 255 255 249 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 253 255 255 255 255 255 255 255 255 255 247 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 253 254 255 255 255 255 255 255 255 255 252 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 254 254 255 255 255 255 255 255 255 255 253 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 254 253 255 255 255 255 255 255 255 255 250 255 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 186 251 250 255 255 255 255 255 255 255 255 234 251 244 254 255 255 255 255 255 255 255 251 251 243 253 254 255 254 255 255 255 255 255 253 254 255 255 255 255 255 255 255 255 236 253 254 255 255 255 255 255 255 255 255 251 253 253 254 254 255 255 255 255 255 255 255 254 254 255 255 255 255 255 255 255 255 254 254 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 254 254 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 248 255 255 255 255 255 255 255 255 255 255 250 254 252 254 255 255 255 255 255 255 255 248 254 249 253 255 255 255 255 255 255 255 255 253 253 255 255 255 255 255 255 255 255 246 253 253 255 255 255 255 255 255 255 255 252 254 251 254 254 255 255 255 255 255 255 255 254 252 255 255 255 255 255 255 255 255 248 254 253 255 255 255 255 255 255 255 255 253 255 254 254 255 255 255 255 255 255 255 255 251 254 255 255 255 255 255 255 255 255 245 251 254 255 255 255 255 255 255 255 255 253 253 254 255 255 255 255 255 255 255 255 255 251 253 255 255 255 255 255 255 255 255 252 253 254 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 252 255 255 255 255 255 255 255 255 255 249 255 254 255 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 253 255 255 255 255 255 255 255 255 250 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 254 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255 255"
local DEF = nums"128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 253 136 254 255 228 219 128 128 128 128 128 189 129 242 255 227 213 255 219 128 128 128 106 126 227 252 214 209 255 255 128 128 128 1 98 248 255 236 226 255 255 128 128 128 181 133 238 254 221 234 255 154 128 128 128 78 134 202 247 198 180 255 219 128 128 128 1 185 249 255 243 255 128 128 128 128 128 184 150 247 255 236 224 128 128 128 128 128 77 110 216 255 236 230 128 128 128 128 128 1 101 251 255 241 255 128 128 128 128 128 170 139 241 252 236 209 255 255 128 128 128 37 116 196 243 228 255 255 255 128 128 128 1 204 254 255 245 255 128 128 128 128 128 207 160 250 255 238 128 128 128 128 128 128 102 103 231 255 211 171 128 128 128 128 128 1 152 252 255 240 255 128 128 128 128 128 177 135 243 255 234 225 128 128 128 128 128 80 129 211 255 194 224 128 128 128 128 128 1 1 255 128 128 128 128 128 128 128 128 246 1 255 128 128 128 128 128 128 128 128 255 128 128 128 128 128 128 128 128 128 128 198 35 237 223 193 187 162 160 145 155 62 131 45 198 221 172 176 220 157 252 221 1 68 47 146 208 149 167 221 162 255 223 128 1 149 241 255 221 224 255 255 128 128 128 184 141 234 253 222 220 255 199 128 128 128 81 99 181 242 176 190 249 202 255 255 128 1 129 232 253 214 197 242 196 255 255 128 99 121 210 250 201 198 255 202 128 128 128 23 91 163 242 170 187 247 210 255 255 128 1 200 246 255 234 255 128 128 128 128 128 109 178 241 255 231 245 255 255 128 128 128 44 130 201 253 205 192 255 255 128 128 128 1 132 239 251 219 209 255 165 128 128 128 94 136 225 251 218 190 255 255 128 128 128 22 100 174 245 186 161 255 199 128 128 128 1 182 249 255 232 235 128 128 128 128 128 124 143 241 255 227 234 128 128 128 128 128 35 77 181 251 193 211 255 205 128 128 128 1 157 247 255 236 231 255 255 128 128 128 121 141 235 255 225 227 255 255 128 128 128 45 99 188 251 195 217 255 224 128 128 128 1 1 251 255 213 255 128 128 128 128 128 203 1 248 255 255 128 128 128 128 128 128 137 1 177 255 224 255 128 128 128 128 128 253 9 248 251 207 208 255 192 128 128 128 175 13 224 243 193 185 249 198 255 255 128 73 17 171 221 161 179 236 167 255 234 128 1 95 247 253 212 183 255 255 128 128 128 239 90 244 250 211 209 255 255 128 128 128 155 77 195 248 188 195 255 255 128 128 128 1 24 239 251 218 219 255 205 128 128 128 201 51 219 255 196 186 128 128 128 128 128 69 46 190 239 201 218 255 228 128 128 128 1 191 251 255 255 128 128 128 128 128 128 223 165 249 255 213 255 128 128 128 128 128 141 124 248 255 255 128 128 128 128 128 128 1 16 248 255 255 128 128 128 128 128 128 190 36 230 255 236 255 128 128 128 128 128 149 1 255 128 128 128 128 128 128 128 128 1 226 255 128 128 128 128 128 128 128 128 247 192 255 128 128 128 128 128 128 128 128 240 128 255 128 128 128 128 128 128 128 128 1 134 252 255 255 128 128 128 128 128 128 213 62 250 255 255 128 128 128 128 128 128 55 93 255 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 202 24 213 235 186 191 220 160 240 175 255 126 38 182 232 169 184 228 174 255 187 128 61 46 138 219 151 178 240 170 255 216 128 1 112 230 250 199 191 247 159 255 255 128 166 109 228 252 211 215 255 174 128 128 128 39 77 162 232 172 180 245 178 255 255 128 1 52 220 246 198 199 249 220 255 255 128 124 74 191 243 183 193 250 221 255 255 128 24 71 130 219 154 170 243 182 255 255 128 1 182 225 249 219 240 255 224 128 128 128 149 150 226 252 216 205 255 171 128 128 128 28 108 170 242 183 194 254 223 255 255 128 1 81 230 252 204 203 255 192 128 128 128 123 102 209 247 188 196 255 233 128 128 128 20 95 153 243 164 173 255 203 128 128 128 1 222 248 255 216 213 128 128 128 128 128 168 175 246 252 235 205 255 255 128 128 128 47 116 215 255 211 212 255 255 128 128 128 1 121 236 253 212 214 255 255 128 128 128 141 84 213 252 201 202 255 219 128 128 128 42 80 160 240 162 185 255 205 128 128 128 1 1 255 128 128 128 128 128 128 128 128 244 1 255 128 128 128 128 128 128 128 128 238 1 255 128 128 128 128 128 128 128 128"
local BMP = nums"231 120 48 89 115 113 120 152 112 152 179 64 126 170 118 46 70 95 175 69 143 80 85 82 72 155 103 56 58 10 171 218 189 17 13 152 144 71 10 38 171 213 144 34 26 114 26 17 163 44 195 21 10 173 121 24 80 195 26 62 44 64 85 170 46 55 19 136 160 33 206 71 63 20 8 114 114 208 12 9 226 81 40 11 96 182 84 29 16 36 134 183 89 137 98 101 106 165 148 72 187 100 130 157 111 32 75 80 66 102 167 99 74 62 40 234 128 41 53 9 178 241 141 26 8 107 104 79 12 27 217 255 87 17 7 74 43 26 146 73 166 49 23 157 65 38 105 160 51 52 31 115 128 87 68 71 44 114 51 15 186 23 47 41 14 110 182 183 21 17 194 66 45 25 102 197 189 23 18 22 88 88 147 150 42 46 45 196 205 43 97 183 117 85 38 35 179 61 39 53 200 87 26 21 43 232 171 56 34 51 104 114 102 29 93 77 107 54 32 26 51 1 81 43 31 39 28 85 171 58 165 90 98 64 34 22 116 206 23 34 43 166 73 68 25 106 22 64 171 36 225 114 34 19 21 102 132 188 16 76 124 62 18 78 95 85 57 50 48 51 193 101 35 159 215 111 89 46 111 60 148 31 172 219 228 21 18 111 112 113 77 85 179 255 38 120 114 40 42 1 196 245 209 10 25 109 100 80 8 43 154 1 51 26 71 88 43 29 140 166 213 37 43 154 61 63 30 155 67 45 68 1 209 142 78 78 16 255 128 34 197 171 41 40 5 102 211 183 4 1 221 51 50 17 168 209 192 23 25 82 125 98 42 88 104 85 117 175 82 95 84 53 89 128 100 113 101 45 75 79 123 47 51 128 81 171 1 57 17 5 71 102 57 53 41 49 115 21 2 10 102 255 166 23 6 38 33 13 121 57 73 26 1 85 41 10 67 138 77 110 90 47 114 101 29 16 10 85 128 101 196 26 57 18 10 102 102 213 34 20 43 117 20 15 36 163 128 68 1 26 138 31 36 171 27 166 38 44 229 67 87 58 169 82 115 26 59 179 63 59 90 180 59 166 93 73 154 40 40 21 116 143 209 34 39 175 57 46 22 24 128 1 54 17 37 47 15 16 183 34 223 49 45 183 46 17 33 183 6 98 15 32 183 65 32 73 115 28 128 23 128 205 40 3 9 115 51 192 18 6 223 87 37 9 115 59 77 64 21 47 104 55 44 218 9 54 53 130 226 64 90 70 205 40 41 23 26 57 54 57 112 184 5 41 38 166 213 30 34 26 133 152 116 10 32 134 75 32 12 51 192 255 160 43 51 39 19 53 221 26 114 32 73 255 31 9 65 234 2 15 1 118 73 88 31 35 67 102 85 55 186 85 56 21 23 111 59 205 45 37 192 55 38 70 124 73 102 1 34 98 102 61 71 37 34 53 31 243 192 69 60 71 38 73 119 28 222 37 68 45 128 34 1 47 11 245 171 62 17 19 70 146 85 55 62 70 75 15 9 9 64 255 184 119 16 37 43 37 154 100 163 85 160 1 63 9 92 136 28 64 32 201 85 86 6 28 5 64 255 25 248 1 56 8 17 132 137 255 55 116 128 58 15 20 82 135 57 26 121 40 164 50 31 137 154 133 25 35 218 51 103 44 131 131 123 31 6 158 86 40 64 135 148 224 45 183 128 22 26 17 131 240 154 14 1 209 83 12 13 54 192 255 68 47 28 45 16 21 91 64 222 7 1 197 56 21 39 155 60 138 23 102 213 85 26 85 85 128 128 32 146 171 18 11 7 63 144 171 4 4 246 35 27 10 146 174 171 12 26 128 190 80 35 99 180 80 126 54 45 85 126 47 87 176 51 41 20 32 101 75 128 139 118 146 116 128 85 56 41 15 176 236 85 37 9 62 146 36 19 30 171 255 97 27 20 71 30 17 119 118 255 17 18 138 101 38 60 138 55 70 43 26 142 138 45 61 62 219 1 81 188 64 32 41 20 117 151 142 20 21 163 112 19 12 61 195 128 48 4 24"
local DCQ = nums"4 5 6 7 8 9 10 10 11 12 13 14 15 16 17 17 18 19 20 20 21 21 22 22 23 23 24 25 25 26 27 28 29 30 31 32 33 34 35 36 37 37 38 39 40 41 42 43 44 45 46 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 70 71 72 73 74 75 76 76 77 78 79 80 81 82 83 84 85 86 87 88 89 91 93 95 96 98 100 101 102 104 106 108 110 112 114 116 118 122 124 126 128 130 132 134 136 138 140 143 145 148 151 154 157"
local ACQ = nums"4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 60 62 64 66 68 70 72 74 76 78 80 82 84 86 88 90 92 94 96 98 100 102 104 106 108 110 112 114 116 119 122 125 128 131 134 137 140 143 146 149 152 155 158 161 164 167 170 173 177 181 185 189 193 197 201 205 209 213 217 221 225 229 234 239 245 249 254 259 264 269 274 279 284"
local BAND = {0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7}
local ZZ = {0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15}
local CAT = {{173, 148, 140}, {176, 155, 140, 135}, {180, 157, 141, 134, 130}, {254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129}}

-- arithmetic decoder: rd(p) -> 0|1 ; lit(n) -> number of n bits
local function booler(s, pos)
  local v, cnt, rng = 0, -8, 255
  local function rd(p)
    if cnt < 0 then
      local a, b, c = byte(s, pos, pos + 2)
      v = v * 16777216 + (a or 0) * 65536 + (b or 0) * 256 + (c or 0)
      pos, cnt = pos + 3, cnt + 24
    end
    local split = 1 + floor((rng - 1) * p / 256)
    local big = split * P2[cnt]
    local bit = 0
    if v >= big then v, rng, bit = v - big, rng - split, 1 else rng = split end
    local n = NORM[rng]
    if n > 0 then rng, cnt = rng * P2[n], cnt - n end
    return bit
  end
  local function lit(n) local x = 0 for _ = 1, n do x = x * 2 + rd(128) end return x end
  local function opt(n) -- flag, value, sign
    if rd(128) == 0 then return 0 end
    local x = lit(n)
    return rd(128) == 1 and -x or x
  end
  return rd, lit, opt
end

local function avg2(a, b) return floor((a + b + 1) / 2) end
local function avg3(a, b, c) return floor((a + b + b + c + 2) / 4) end

-- 4x4 prediction (modes 0..9) into o..; E = L3,L2,L1,L0,P,A0..A7
local T, E = {}, {}
local function pred4(Y, o, S, mode, tr)
  local P, A0, A1, A2, A3 = Y[o - S - 1], Y[o - S], Y[o - S + 1], Y[o - S + 2], Y[o - S + 3]
  local L0, L1, L2, L3 = Y[o - 1], Y[o + S - 1], Y[o + 2 * S - 1], Y[o + 3 * S - 1]
  if mode == 0 then
    local d = floor((A0 + A1 + A2 + A3 + L0 + L1 + L2 + L3 + 4) / 8)
    for i = 1, 16 do T[i] = d end
  elseif mode == 1 then
    for y = 0, 3 do
      local d = Y[o + y * S - 1] - P
      T[y * 4 + 1], T[y * 4 + 2], T[y * 4 + 3], T[y * 4 + 4] = CLIP[A0 + d], CLIP[A1 + d], CLIP[A2 + d], CLIP[A3 + d]
    end
  elseif mode == 2 then
    local a, b, c, d = avg3(P, A0, A1), avg3(A0, A1, A2), avg3(A1, A2, A3), avg3(A2, A3, Y[tr])
    for y = 0, 12, 4 do T[y + 1], T[y + 2], T[y + 3], T[y + 4] = a, b, c, d end
  elseif mode == 3 then
    local r = {avg3(P, L0, L1), avg3(L0, L1, L2), avg3(L1, L2, L3), avg3(L2, L3, L3)}
    for i = 0, 15 do T[i + 1] = r[floor(i / 4) + 1] end
  elseif mode == 9 then
    local a, b, c, d, e = avg2(L0, L1), avg3(L0, L1, L2), avg2(L1, L2), avg3(L1, L2, L3), avg2(L2, L3)
    local f = avg3(L2, L3, L3)
    T[1], T[2], T[3], T[4], T[5], T[6], T[7], T[8] = a, b, c, d, c, d, e, f
    T[9], T[10], T[11], T[12], T[13], T[14], T[15], T[16] = e, f, L3, L3, L3, L3, L3, L3
  else
    E[0], E[1], E[2], E[3], E[4], E[5], E[6], E[7], E[8] = L3, L2, L1, L0, P, A0, A1, A2, A3
    local A4, A5, A6, A7 = Y[tr], Y[tr + 1], Y[tr + 2], Y[tr + 3]
    if mode == 4 then
      local A = {[0] = A0, A1, A2, A3, A4, A5, A6, A7, A7}
      for y = 0, 3 do for x = 0, 3 do local i = x + y T[y * 4 + x + 1] = avg3(A[i], A[i + 1], A[i + 2]) end end
    elseif mode == 5 then
      for y = 0, 3 do for x = 0, 3 do local i = 4 - y + x T[y * 4 + x + 1] = avg3(E[i - 1], E[i], E[i + 1]) end end
    elseif mode == 6 then
      local a, b, c, d = avg2(E[4], E[5]), avg2(E[5], E[6]), avg2(E[6], E[7]), avg2(E[7], E[8])
      local e, f, g = avg3(E[3], E[4], E[5]), avg3(E[4], E[5], E[6]), avg3(E[5], E[6], E[7])
      T[1], T[2], T[3], T[4], T[5], T[6], T[7], T[8] = a, b, c, d, e, f, g, avg3(E[6], E[7], E[8])
      T[9], T[10], T[11], T[12], T[13], T[14], T[15], T[16] = avg3(E[2], E[3], E[4]), a, b, c, avg3(E[1], E[2], E[3]), e, f, g
    elseif mode == 7 then
      local a, b, c, d = avg2(A0, A1), avg2(A1, A2), avg2(A2, A3), avg2(A3, A4)
      local e, f, g, h = avg3(A0, A1, A2), avg3(A1, A2, A3), avg3(A2, A3, A4), avg3(A3, A4, A5)
      T[1], T[2], T[3], T[4], T[5], T[6], T[7], T[8] = a, b, c, d, e, f, g, h
      T[9], T[10], T[11], T[12], T[13], T[14], T[15], T[16] = b, c, d, avg3(A4, A5, A6), f, g, h, avg3(A5, A6, A7)
    else
      local a, b, c, d = avg2(E[3], E[4]), avg2(E[2], E[3]), avg2(E[1], E[2]), avg2(E[0], E[1])
      local e, f, g = avg3(E[3], E[4], E[5]), avg3(E[2], E[3], E[4]), avg3(E[1], E[2], E[3])
      T[1], T[2], T[3], T[4] = a, e, avg3(E[4], E[5], E[6]), avg3(E[5], E[6], E[7])
      T[5], T[6], T[7], T[8] = b, f, a, e
      T[9], T[10], T[11], T[12], T[13], T[14], T[15], T[16] = c, g, b, f, d, avg3(E[0], E[1], E[2]), c, g
    end
  end
  for y = 0, 3 do
    local p = o + y * S
    Y[p], Y[p + 1], Y[p + 2], Y[p + 3] = T[y * 4 + 1], T[y * 4 + 2], T[y * 4 + 3], T[y * 4 + 4]
  end
end

-- whole-block n x n prediction (0 DC, 1 V, 2 H, 3 TM)
local function predN(Y, o, S, n, mode, up, left)
  if mode == 0 then
    local sum, k = 0, 0
    if up then for x = 0, n - 1 do sum = sum + Y[o - S + x] end k = n end
    if left then for y = 0, n - 1 do sum = sum + Y[o + y * S - 1] end k = k + n end
    local d = k > 0 and floor((sum + k / 2) / k) or 128
    for y = 0, n - 1 do for p = o + y * S, o + y * S + n - 1 do Y[p] = d end end
  elseif mode == 1 then
    for x = 0, n - 1 do local d = Y[o - S + x] for y = 0, n - 1 do Y[o + y * S + x] = d end end
  elseif mode == 2 then
    for y = 0, n - 1 do local p = o + y * S local d = Y[p - 1] for x = 0, n - 1 do Y[p + x] = d end end
  else
    local P = Y[o - S - 1]
    for y = 0, n - 1 do
      local p = o + y * S
      local d = Y[p - 1] - P
      for x = 0, n - 1 do Y[p + x] = CLIP[Y[o - S + x] + d] end
    end
  end
end

-- adds the inverse transform of c[0..15] to the block in o
local W4 = {}
local function idct(c, Y, o, S)
  for i = 0, 3 do
    local i0, i4, i8, i12 = c[i], c[i + 4], c[i + 8], c[i + 12]
    local a, b = i0 + i8, i0 - i8
    local x = floor(i4 * 35468 / 65536) - (i12 + floor(i12 * 20091 / 65536))
    local d = i4 + floor(i4 * 20091 / 65536) + floor(i12 * 35468 / 65536)
    W4[i], W4[i + 4], W4[i + 8], W4[i + 12] = a + d, b + x, b - x, a - d
  end
  for y = 0, 3 do
    local j = y * 4
    local i0, i1, i2, i3 = W4[j], W4[j + 1], W4[j + 2], W4[j + 3]
    local a, b = i0 + i2 + 4, i0 - i2 + 4
    local x = floor(i1 * 35468 / 65536) - (i3 + floor(i3 * 20091 / 65536))
    local d = i1 + floor(i1 * 20091 / 65536) + floor(i3 * 35468 / 65536)
    local p = o + y * S
    Y[p] = CLIP[Y[p] + floor((a + d) / 8)]
    Y[p + 1] = CLIP[Y[p + 1] + floor((b + x) / 8)]
    Y[p + 2] = CLIP[Y[p + 2] + floor((b - x) / 8)]
    Y[p + 3] = CLIP[Y[p + 3] + floor((a - d) / 8)]
  end
end

local function plane(S, w, h)
  local t = {}
  for i = 0, S * (h + 1) - 1 do t[i] = 129 end
  for i = 0, S - 1 do t[i] = 127 end
  return t
end

local function vp8(s, pos, tick)
  local a, b, c = byte(s, pos, pos + 2)
  local tag = a + b * 256 + c * 65536
  if tag % 2 ~= 0 or s:sub(pos + 3, pos + 5) ~= "\157\1\42" then return nil, "WebP without key frame" end
  local W = (byte(s, pos + 6) + byte(s, pos + 7) * 256) % 16384
  local H = (byte(s, pos + 8) + byte(s, pos + 9) * 256) % 16384
  if W < 1 or H < 1 or W * H > 2500000 then return nil, "WebP too big" end
  local first = floor(tag / 32)
  local rd, lit, opt = booler(s, pos + 10)
  lit(2) -- colour space, clamp
  local segon, segmap, segabs, segq, sp = lit(1) == 1, false, false, {0, 0, 0, 0}, {255, 255, 255}
  if segon then
    segmap = lit(1) == 1
    if lit(1) == 1 then
      segabs = lit(1) == 1
      for i = 1, 4 do segq[i] = opt(7) end
      for _ = 1, 4 do opt(6) end
    end
    if segmap then for i = 1, 3 do if lit(1) == 1 then sp[i] = lit(8) end end end
  end
  lit(10) -- filter: type, level, sharpness
  if lit(1) == 1 and lit(1) == 1 then for _ = 1, 8 do opt(6) end end
  local np = P2[lit(2)]
  local q = lit(7)
  local ydc, y2dc, y2ac, uvdc, uvac = opt(4), opt(4), opt(4), opt(4), opt(4)
  lit(1)
  local prob = {}
  for i = 1, 1056 do prob[i] = rd(UPD[i]) == 1 and lit(8) or DEF[i] end
  local skipp = lit(1) == 1 and lit(8)
  local function quant(i) return i < 0 and 1 or i > 127 and 128 or i + 1 end
  local Q = {}
  for i = 1, 4 do
    local v = not segon and q or segabs and segq[i] or q + segq[i]
    local u = DCQ[quant(v + uvdc)]
    Q[i] = {DCQ[quant(v + ydc)], ACQ[quant(v)], DCQ[quant(v + y2dc)] * 2, max(8, floor(ACQ[quant(v + y2ac)] * 155 / 100)),
      u > 132 and 132 or u, ACQ[quant(v + uvac)]}
  end
  local parts = {}
  do
    local p = pos + 10 + first
    local data = p + 3 * (np - 1)
    for i = 0, np - 1 do
      parts[i] = booler(s, data)
      if i < np - 1 then
        local x, y, z = byte(s, p + i * 3, p + i * 3 + 2)
        data = data + x + y * 256 + z * 65536
      end
    end
  end

  local mw, mh = floor((W + 15) / 16), floor((H + 15) / 16)
  local S, CS = mw * 16 + 5, mw * 8 + 1
  local Y, U, V = plane(S, mw * 16, mh * 16), plane(CS, mw * 8, mh * 8), plane(CS, mw * 8, mh * 8)

  -- reads the coefficients of a block; returns 0 (empty), 1 (DC only) or 2
  local C, tr = {}, nil
  for i = 0, 15 do C[i] = 0 end
  local function coeffs(ty, ctx, first_, dq, aq)
    local base = ty * 264
    local n = first_
    local p = base + BAND[n + 1] * 33 + ctx * 11
    if tr(prob[p + 1]) == 0 then return 0 end
    local kind = 1
    while true do
      local v
      if tr(prob[p + 2]) == 0 then
        n = n + 1
        if n == 16 then return kind end
        p = base + BAND[n + 1] * 33
      else
        local c2
        if tr(prob[p + 3]) == 0 then v, c2 = 1, 11
        else
          c2 = 22
          if tr(prob[p + 4]) == 0 then
            if tr(prob[p + 5]) == 0 then v = 2 else v = 3 + tr(prob[p + 6]) end
          elseif tr(prob[p + 7]) == 0 then
            if tr(prob[p + 8]) == 0 then v = 5 + tr(159) else v = 7 + 2 * tr(165) v = v + tr(145) end
          else
            local b1 = tr(prob[p + 9])
            local cat = 2 * b1 + tr(prob[p + 10 + b1])
            local t, x = CAT[cat + 1], 0
            for i = 1, #t do x = x * 2 + tr(t[i]) end
            v = 3 + 8 * P2[cat] + x
          end
        end
        if tr(128) == 1 then v = -v end
        if n > 0 then C[ZZ[n + 1]] = v * aq kind = 2 else C[0] = v * dq end
        n = n + 1
        if n == 16 then return kind end
        p = base + BAND[n + 1] * 33 + c2
        if tr(prob[p + 1]) == 0 then return kind end
      end
    end
  end
  local function add(kind, P, o, st)
    if kind == 2 then
      idct(C, P, o, st)
      for i = 0, 15 do C[i] = 0 end
    else
      local d = floor((C[0] + 4) / 8)
      C[0] = 0
      if d ~= 0 then
        for y = o, o + 3 * st, st do
          P[y], P[y + 1], P[y + 2], P[y + 3] = CLIP[P[y] + d], CLIP[P[y + 1] + d], CLIP[P[y + 2] + d], CLIP[P[y + 3] + d]
        end
      end
    end
  end

  local topm, leftm = {}, {} -- neighbouring 4x4 modes
  local topnz, leftnz = {}, {} -- 1..4 Y, 5..6 U, 7..8 V, 9 Y2
  for x = 0, mw * 4 - 1 do topm[x] = 0 end
  for x = 0, mw - 1 do topnz[x] = {0, 0, 0, 0, 0, 0, 0, 0, 0} end
  local modes, dc, w2 = {}, {}, {}
  for my = 0, mh - 1 do
    if tick then tick() end
    tr = parts[my % np]
    for i = 1, 9 do leftnz[i] = 0 end
    for i = 0, 3 do leftm[i] = 0 end
    for mx = 0, mw - 1 do
      local seg = 0
      if segmap then
        if rd(sp[1]) == 0 then seg = rd(sp[2]) else seg = 2 + rd(sp[3]) end
      end
      local skip = skipp and rd(skipp) == 1
      local ym
      if rd(145) == 0 then
        for i = 0, 15 do
          local x, y = mx * 4 + i % 4, floor(i / 4)
          local p = topm[x] * 90 + leftm[y] * 9
          local m
          if rd(BMP[p + 1]) == 0 then m = 0
          elseif rd(BMP[p + 2]) == 0 then m = 1
          elseif rd(BMP[p + 3]) == 0 then m = 2
          elseif rd(BMP[p + 4]) == 0 then
            if rd(BMP[p + 5]) == 0 then m = 3 elseif rd(BMP[p + 6]) == 0 then m = 5 else m = 6 end
          elseif rd(BMP[p + 7]) == 0 then m = 4
          elseif rd(BMP[p + 8]) == 0 then m = 7
          elseif rd(BMP[p + 9]) == 0 then m = 8
          else m = 9 end
          modes[i], topm[x], leftm[y] = m, m, m
        end
      else
        if rd(156) == 0 then ym = rd(163) == 0 and 0 or 1
        else ym = rd(128) == 0 and 2 or 3 end
        local m = ym == 1 and 2 or ym == 2 and 3 or ym == 3 and 1 or 0
        for i = 0, 3 do topm[mx * 4 + i], leftm[i] = m, m end
      end
      local cm = 0
      if rd(142) == 1 then cm = 1 if rd(114) == 1 then cm = rd(183) == 0 and 2 or 3 end end

      local dq = Q[seg + 1]
      local tn = topnz[mx]
      local o = (my * 16 + 1) * S + mx * 16 + 1
      local up, left = my > 0, mx > 0
      if ym then
        predN(Y, o, S, 16, ym, up, left)
        if not skip then
          local nz = coeffs(1, tn[9] + leftnz[9], 0, dq[3], dq[4])
          local f = nz > 0 and 1 or 0
          tn[9], leftnz[9] = f, f
          -- WHT: one DC for each of the 16 blocks
          for i = 0, 3 do
            local a1, b1, c1, d1 = C[i] + C[i + 12], C[i + 4] + C[i + 8], C[i + 4] - C[i + 8], C[i] - C[i + 12]
            w2[i], w2[i + 4], w2[i + 8], w2[i + 12] = a1 + b1, c1 + d1, a1 - b1, d1 - c1
          end
          for j = 0, 12, 4 do
            local a1, b1, c1, d1 = w2[j] + w2[j + 3], w2[j + 1] + w2[j + 2], w2[j + 1] - w2[j + 2], w2[j] - w2[j + 3]
            dc[j], dc[j + 1] = floor((a1 + b1 + 3) / 8), floor((c1 + d1 + 3) / 8)
            dc[j + 2], dc[j + 3] = floor((a1 - b1 + 3) / 8), floor((d1 - c1 + 3) / 8)
          end
          for i = 0, 15 do C[i] = 0 end
        end
      end
      for i = 0, 15 do
        local bx, by = i % 4, floor(i / 4)
        local bo = o + by * 4 * S + bx * 4
        if not ym then
          -- above-right: column 3 always uses the row above the macroblock
          pred4(Y, bo, S, modes[i], bx == 3 and o - S + 16 or bo - S + 4)
        end
        local nz = 0
        if not skip then
          nz = coeffs(ym and 0 or 3, tn[bx + 1] + leftnz[by + 1], ym and 1 or 0, dq[1], dq[2])
          local f = nz > 0 and 1 or 0
          tn[bx + 1], leftnz[by + 1] = f, f
          if ym then
            C[0] = dc[i]
            if nz < 2 and dc[i] ~= 0 then nz = 1 end
          end
          if nz > 0 then add(nz, Y, bo, S) end
        end
      end
      local co = (my * 8 + 1) * CS + mx * 8 + 1
      for k = 0, 1 do
        local P = k == 0 and U or V
        predN(P, co, CS, 8, cm, up, left)
        if not skip then
          for i = 0, 3 do
            local x, y = 5 + 2 * k + i % 2, 5 + 2 * k + floor(i / 2)
            local nz = coeffs(2, tn[x] + leftnz[y], 0, dq[5], dq[6])
            local f = nz > 0 and 1 or 0
            tn[x], leftnz[y] = f, f
            if nz > 0 then add(nz, P, co + floor(i / 2) * 4 * CS + i % 2 * 4, CS) end
          end
        end
      end
      if skip then
        for i = 1, 8 do tn[i], leftnz[i] = 0, 0 end
        if ym then tn[9], leftnz[9] = 0, 0 end
      end
    end
    -- repeats the last point 4 times past the right edge (above-right of the next row)
    local last = (my * 16 + 16) * S
    local v = Y[last + mw * 16]
    for i = 1, 4 do Y[last + mw * 16 + i] = v end
  end
  return W, H, Y, S, U, V, CS
end

-- alpha of the ALPH block: table 1..w*h of 0..255
local function alpha(s, pos, len, w, h, tick)
  local info = byte(s, pos)
  local comp, filt = info % 4, floor(info / 4) % 4
  local src = {}
  if comp == 0 then
    for i = 1, w * h do src[i] = byte(s, pos + i) or 255 end
  else
    if not vp8l then return nil end
    local _, _, argb = vp8l(s, pos + 1, len - 1, tick, true, w, h)
    if not argb then return nil end
    for i = 1, w * h do src[i] = floor(argb[i] / 256) % 256 end
  end
  if filt > 0 then
    for i = 1, w * h do
      local x, y, p = (i - 1) % w, i > w, 0
      if x == 0 then p = y and src[i - w] or 0
      elseif not y then p = src[i - 1]
      elseif filt == 1 then p = src[i - 1]
      elseif filt == 2 then p = src[i - w]
      else p = CLIP[src[i - 1] + src[i - w] - src[i - w - 1]] end
      src[i] = (src[i] + p) % 256
    end
  end
  return src
end

-- average of k x k squares, as in PNG
local function shrink(W, H, maxw, tick, get)
  local k = max(1, floor(W / (maxw or W)))
  local w, h = max(1, floor(W / k)), max(1, floor(H / k))
  local kh = H < k and H or k
  local px, al, any = {}, {}, false
  for y = 0, h - 1 do
    if tick and y % 8 == 0 then tick() end
    for x = 0, w - 1 do
      local r, g, b, a = get(x * k, y * k, k, kh)
      local q = y * w + x + 1
      px[q] = floor(r) * 65536 + floor(g) * 256 + floor(b)
      al[q] = a
      if a < 0.99 then any = true end
    end
  end
  return {w = w, h = h, px = px, a = any and al or nil, nw = W, nh = H}
end

local function decode(s, tick, maxw)
  local img, alph
  local i, n = 13, #s
  while i + 7 <= n do
    local id = s:sub(i, i + 3)
    local a, b, c, d = byte(s, i + 4, i + 7)
    local len = a + b * 256 + c * 65536 + d * 16777216
    if id == "ANMF" then i = i + 24 -- goes into the first frame
    else
      if id == "ALPH" then alph = {i + 8, len}
      elseif id == "VP8 " or id == "VP8L" then img = {id, i + 8, len} break end
      i = i + 8 + len + len % 2
    end
  end
  if not img or img[2] + 9 > n then return nil, "broken WebP" end
  if img[1] == "VP8L" then
    if not vp8l then return nil, "lossless WebP not supported" end
    local W, H, argb = vp8l(s, img[2], img[3], tick, false)
    if not W then return nil, H or "broken WebP" end
    return shrink(W, H, maxw, tick, function(x0, y0, k, kh)
      local r, g, b, a = 0, 0, 0, 0
      for y = y0, y0 + kh - 1 do
        for p = y * W + x0 + 1, y * W + x0 + k do
          local v = argb[p] or 0
          local va = floor(v / 16777216)
          r = r + floor(v / 65536) % 256 * va
          g = g + floor(v / 256) % 256 * va
          b = b + v % 256 * va
          a = a + va
        end
      end
      if a == 0 then return 0, 0, 0, 0 end
      return r / a, g / a, b / a, a / 255 / k / kh
    end)
  end
  local W, H, Y, S, U, V, CS = vp8(s, img[2], tick)
  if not W then return nil, H end
  local A = alph and alpha(s, alph[1], alph[2], W, H, tick)
  return shrink(W, H, maxw, tick, function(x0, y0, k, kh)
    local l = 0
    for y = y0, y0 + kh - 1 do
      local row = (y + 1) * S + 1
      for p = row + x0, row + x0 + k - 1 do l = l + Y[p] end
    end
    l = 1.164 * (l / (k * kh) - 16)
    local u, v, m = 0, 0, 0
    for y = floor(y0 / 2), floor((y0 + kh - 1) / 2) do
      local row = (y + 1) * CS + 1
      for p = row + floor(x0 / 2), row + floor((x0 + k - 1) / 2) do u, v, m = u + U[p], v + V[p], m + 1 end
    end
    u, v = u / m - 128, v / m - 128
    local al = 1
    if A then
      al = 0
      for y = y0, y0 + kh - 1 do for p = y * W + x0 + 1, y * W + x0 + k do al = al + (A[p] or 255) end end
      al = al / 255 / k / kh
    end
    local r, g, b = l + 1.596 * v, l - 0.391 * u - 0.813 * v, l + 2.018 * u
    return r < 0 and 0 or r > 255 and 255 or r, g < 0 and 0 or g > 255 and 255 or g, b < 0 and 0 or b > 255 and 255 or b, al
  end)
end

-- a damaged file overflows indices in the middle of the maths: it becomes an error, as in webpl
return function(s, tick, maxw)
  local ok, im, e = pcall(decode, s, tick, maxw)
  if ok then return im, e end
  return nil, "broken WebP"
end
