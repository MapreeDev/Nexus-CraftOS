// aritmetica pura em lacos: norma espectral e operacoes de bit
function A(i, j) { return 1 / ((i + j) * (i + j + 1) / 2 + i + 1); }
function mul(v, t) {
  var n = v.length, out = new Array(n);
  for (let i = 0; i < n; i++) {
    let s = 0;
    for (let j = 0; j < n; j++) s += (t ? A(j, i) : A(i, j)) * v[j];
    out[i] = s;
  }
  return out;
}
var u = new Array(60).fill(1), v;
for (let k = 0; k < 20; k++) { v = mul(mul(u, false), true); u = mul(mul(v, false), true); }
var vBv = 0, vv = 0;
for (let i = 0; i < 60; i++) { vBv += u[i] * v[i]; vv += v[i] * v[i]; }
let x = 12345, ones = 0;
for (let i = 0; i < 250000; i++) {
  x = (x ^ (x << 13)) | 0;
  x = (x ^ (x >>> 17)) | 0;
  x = (x ^ (x << 5)) | 0;
  ones += x & 1;
}
Math.sqrt(vBv / vv).toFixed(9) + ":" + ones
