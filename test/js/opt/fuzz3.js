// gerado por test/js/fuzz.js
var line = [], trace = [];
function show(v) { if (v === 0) return 1 / v < 0 ? "-0" : "0"; if (typeof v === "string") return "'" + v + "'"; if (v === null) return "null"; if (typeof v === "object" || typeof v === "function") return "obj"; return String(v); }
function out() { line = []; for (var i = 0; i < arguments.length; i++) line.push(show(arguments[i])); console.log(line.join(" ")); }
function side(v) { trace.push("s"); return v; }
function vo(tag, v) { return { valueOf() { trace.push("v" + tag); return v; }, toString() { trace.push("t" + tag); return "" + v; } }; }
var obj = { n: 1, s: "4", f: false, u: undefined, z: 0,
  get g0() { trace.push("g0"); return false; }, get g1() { trace.push("g1"); return undefined; }, get g2() { trace.push("g2"); return 5; } };
var arr = [1, false, "7", undefined];
function run0() {
  let a = '0x1f'; let b = 0; var c = -7; var d = 9007199254740991;
  const o = obj;
  function h(p, q) { return obj.s; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 0; } return n + j; }
  out(w(2.5), w(c), h(a, d), o.g1, o.g0);
  try { try { b -= side(obj.g1); d = null; out(d.prop); } catch (e) { out(e.name); } d = undefined; out(d.prop); } catch (e) { out(e.name); }
  for (let i0 = 0; i0 < 1; i0++) { out(arr[2]); for (var i1 = 0; i1 < 2; i1++) { d &= vo('b', vo('a', Infinity)); obj.n = h(((-Infinity + b) || (-(d))), 'abc'); arr[3] = Math.floor('s'.charCodeAt(b)); } }
  a--;
  c++;
  try { out(c); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(c * 0, 9007199254740991 + c);
  if (b) { c /= a; } else { { const k1 = o.g2; out(k1 + k1, k1 - 1, k1 < k1); } }
  d ^= (2.5 ? ((+(b)) ^ o.g0) : d);
  try { out(b < '0x1f', -0 < b); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  out(d * 3, 2 - d);
  a++;
  if (null) { { const k1 = side(h((typeof (c)), (0 << a))); out(k1 + k1, k1 - 1, k1 < k1); } } else { out(o.g0); }
  out(o.g1);
  c = obj.z;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run1() {
  let a = '0'; let b = 4294967295; var c = '0'; let d = true;
  const o = obj;
  function h(p, q) { return q; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= null; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  try { if (d) { out(--c); } else { a = obj.g0; } d = null; out(d.prop); } catch (e) { out(e.name); }
  { const k0 = arr[2]; out(k0 + k0, k0 - 1, k0 < k0); }
  out(c == NaN, 1 < c);
  if (obj.f) { try { out(c - -0, 3 + c); b = null; out(b.prop); } catch (e) { out(e.name); } } else { out('s'.charCodeAt((h(-7, a) ^ -7))); }
  { const k0 = ((+('s'.charCodeAt(4294967295))) >>> 's'.charCodeAt((a ? 1 : a))); out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = 's'.charCodeAt(b); out(k0 + k0, k0 - 1, k0 < k0); }
  d >>= d;
  obj.n = 's'.charCodeAt(o.g2); arr[3] = obj.g0;
  { const k0 = (('3' === arr[2]), arr[3]); out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = Math.sqrt(obj.z); arr[2] = vo('a', 0);
  out(a - null, ' 12 ' < a);
  out(c >= 4294967295, ' 12 ' - c);
  a--;
  if (obj.nope) { out(++c); } else { out(c >= 2, 'Z' > c); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run2() {
  var a = 4294967295; var b = '0'; let c = -7; let d = 2.5;
  const o = obj;
  function h(p, q) { return 'abc'; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= ''; } return n + j; }
  out(w(NaN), w(c), h(a, d), o.g1, o.g0);
  out(--c);
  out(a);
  if (a) { for (var i1 = 0; i1 < 1; i1++) { out(--b); d++; } } else { obj.n = Math.ceil(o.s); arr[1] = (side(obj.g0) << d); }
  obj.n = arr[0]; arr[1] = c;
  try { try { out(a * -2147483648, 0 < a); b = undefined; out(b.prop); } catch (e) { out(e.name); } c = null; out(c.prop); } catch (e) { out(e.name); }
  c = arr[9];
  out((('Z' >= (a > c)) & '0'));
  out(d <= 2147483647, 10 < d);
  out(b <= -0, -0 > b);
  obj.n = a; arr[3] = (h('', 's'.charCodeAt(a)), 4294967295);
  for (var i0 = 0; i0 < 3; i0++) { for (var i1 = 0; i1 < 2; i1++) { obj.n = obj.g2; arr[0] = vo('a', c); out(a >= -7, '3' > a); } d--; }
  b -= ' 12 ';
  try { a ??= c; b = undefined; out(b.prop); } catch (e) { out(e.name); }
  obj.n = vo('b', b); arr[0] = (-(a));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run3() {
  let a = null; let b = '0x1f'; let c = null; var d = undefined;
  const o = obj;
  function h(p, q) { return obj.z; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 10; } return n + j; }
  out(w('abc'), w(c), h(a, d), o.g1, o.g0);
  c -= arr['1'];
  try { out(b); c = null; out(c.prop); } catch (e) { out(e.name); }
  if (vo('a', d)) { d ^= (arr[3] >> o.g2); } else { d = d; }
  out(d);
  if (h(((-7 / a) != obj.g1), (a + ('0x1f' >> c)))) { if (((d ? (10, b) : Math.ceil(a)) ? (obj.g1 & (-(' 12 '))) : arr[1])) { out(c); } else { c = obj.g0; } } else { { const k1 = obj.nope; out(k1 + k1, k1 - 1, k1 < k1); } }
  out(++a);
  obj.n = (+((!(3)))); arr[1] = b;
  out(++d);
  a ??= a;
  out(side(vo('a', a)));
  out(--c);
  obj.n = (((d == b) ? vo('a', c) : '0') > arr[0]); arr[3] = b;
  a--;
  obj.n = d; arr[1] = obj.z;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run4() {
  var a = -0; let b = ''; var c = '3'; let d = 1;
  const o = obj;
  function h(p, q) { return (-Infinity >>> 2); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 'abc'; } return n + j; }
  out(w(true), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(b <= 1, 1 - b);
  try { d ??= vo('a', h((b << a), 10)); d = null; out(d.prop); } catch (e) { out(e.name); }
  try { for (let i1 = 0; i1 < 1; i1++) { a += 's'.charCodeAt(Math.abs(i1)); out(++c); } b = null; out(b.prop); } catch (e) { out(e.name); }
  out(c - 1, 4294967295 - c);
  out(obj.s);
  for (var i0 = 0; i0 < 2; i0++) { if (Math.abs((+(a)))) { out(c + false, 'Z' < c); } else { d |= b; } d--; }
  obj.n = (((d >> d) * 's'.charCodeAt(9007199254740991)), (a ? (a, d) : (d + 3))); arr[1] = d;
  { const k0 = (((0 ? b : c) ? (a, '3') : (d < d)) << c); out(k0 + k0, k0 - 1, k0 < k0); }
  out(a == 2, 3 - a);
  out(--d);
  out(b);
  out((!('s'.charCodeAt(obj.g2))));
  if (obj.z) { out((obj.g0, c)); } else { b %= c; }
  c = (c, Math.abs(obj.n));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run5() {
  var a = '0x1f'; var b = '3'; var c = 2; var d = NaN;
  const o = obj;
  function h(p, q) { return (9007199254740991, q); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += Infinity; } return n + j; }
  out(w(2147483647), w(c), h(a, d), o.g1, o.g0);
  a++;
  try { try { out(d * -0, 9007199254740991 < d); d = undefined; out(d.prop); } catch (e) { out(e.name); } a = null; out(a.prop); } catch (e) { out(e.name); }
  obj.n = 's'.charCodeAt(((!(c)) !== -0)); arr[3] = side(vo('a', (a >= d)));
  { const k0 = o.s; out(k0 + k0, k0 - 1, k0 < k0); }
  if (h((1 && '3'), ((c, c) % obj.g2))) { out(-2147483648); } else { out(obj.g0); }
  d++;
  out(c >= 2147483647, 10 > c);
  for (var i0 = 0; i0 < 4; i0++) { out(c >= true, -Infinity > c); { const k1 = 'Z'; out(k1 + k1, k1 - 1, k1 < k1); } }
  out(d >= -2147483648, 2.5 > d);
  try { { const k1 = (((a || b) !== side(1)) !== a); out(k1 + k1, k1 - 1, k1 < k1); } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  if (a) { obj.n = obj.g2; arr[3] = d; } else { c >>>= 10; }
  try { if (h(a, (h(2147483647, d) ^ Math.floor(9007199254740991)))) { c -= (side(a) ? obj.g1 : ((b >> d) ? arr['length'] : (c, a))); } else { a++; } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  out(b < false, 'abc' - b);
  obj.n = NaN; arr[1] = Math.abs('3');
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run6() {
  let a = null; var b = 'abc'; let c = 2; let d = 2147483647;
  const o = obj;
  function h(p, q) { return (side((b ? null : b), vo('a', q)), obj.nope); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += 2.5; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  a ||= o.f;
  if (Math.floor((h(true, a) ? o.f : c))) { try { out(--d); b = null; out(b.prop); } catch (e) { out(e.name); } } else { { const k1 = d; out(k1 + k1, k1 - 1, k1 < k1); } }
  out(d);
  obj.n = h(d, obj.u); arr[0] = Math.abs(b);
  if (Math.ceil('3')) { if ((a >= Math.floor((-Infinity >= a)))) { out('s'.charCodeAt(((d ? d : -2147483648) ? 's'.charCodeAt(c) : ('', 1)))); } else { out((obj.g0, b)); } } else { out(--c); }
  a = (('s'.charCodeAt(d) >>> a) - ((d ? '0x1f' : c) % (c <= a)));
  { const k0 = h((obj.n & (a !== b)), (c >> d)); out(k0 + k0, k0 - 1, k0 < k0); }
  a = vo('b', ((c == null) || -0));
  { const k0 = 2; out(k0 + k0, k0 - 1, k0 < k0); }
  if ('s'.charCodeAt(vo('b', (d != '3')))) { out(b >= -0, 0 + b); } else { c--; }
  for (let i0 = 0; i0 < 2; i0++) { obj.n = Math.floor(((-2147483648 | a) / (c ? 0 : a))); arr[0] = (side(vo('a', -Infinity)) && side(o.g2)); out(--d); }
  c -= (null, vo('b', ('0x1f' * 10)));
  for (let i0 = 0; i0 < 3; i0++) { try { out(--d); c = null; out(c.prop); } catch (e) { out(e.name); } out(a <= 4294967295, undefined > a); }
  obj.n = a; arr[0] = '0x1f';
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run7() {
  let a = undefined; var b = -2147483648; var c = -2147483648; var d = '3';
  const o = obj;
  function h(p, q) { return (~(b)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 1; } return n + j; }
  out(w(10), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(Math.abs('s'.charCodeAt(obj.n)));
  b--;
  try { for (var i1 = 0; i1 < 3; i1++) { out(++c); obj.n = ((9007199254740991, i1), (o.g1 + obj.g0)); arr[3] = i1; } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  d = (~(o.s));
  out(c <= -2147483648, true > c);
  b /= ('s'.charCodeAt(c), side(a));
  out(d);
  try { for (var i1 = 0; i1 < 3; i1++) { b = Math.sqrt((b ^ h(2, b))); d = 'abc'; } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  for (var i0 = 0; i0 < 1; i0++) { if (d) { b = (obj.g2, b); } else { obj.n = c; arr[3] = obj.g2; } { const k1 = a; out(k1 + k1, k1 - 1, k1 < k1); } }
  a *= (b, side(o.g2));
  out(a + 2147483647, ' 12 ' < a);
  out(c > 0, true + c);
  d = obj.z;
  b ??= Math.abs(vo('b', obj.g2));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run8() {
  var a = 2147483647; let b = 'abc'; var c = -0; let d = 9007199254740991;
  const o = obj;
  function h(p, q) { return side(vo('b', o.s), p); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += '0x1f'; } return n + j; }
  out(w('3'), w(c), h(a, d), o.g1, o.g0);
  out(d >= 4294967295, '' < d);
  for (let i0 = 0; i0 < 1; i0++) { out((~(b))); obj.n = obj.s; arr[3] = d; }
  { const k0 = d; out(k0 + k0, k0 - 1, k0 < k0); }
  out((!(obj.g0)));
  c++;
  { const k0 = (((d || a) ?? side(d)) && 10); out(k0 + k0, k0 - 1, k0 < k0); }
  try { obj.n = (vo('b', (d ? 1 : d)), vo('a', d)); arr[0] = obj.g1; b = null; out(b.prop); } catch (e) { out(e.name); }
  for (let i0 = 0; i0 < 4; i0++) { try { c = obj.g1; d = null; out(d.prop); } catch (e) { out(e.name); } out(--a); }
  try { b ^= (b >= h((~(false)), vo('b', 2))); a = null; out(a.prop); } catch (e) { out(e.name); }
  a = b;
  { const k0 = b; out(k0 + k0, k0 - 1, k0 < k0); }
  out(--b);
  obj.n = (a - arr[2]); arr[1] = obj.g1;
  try { { const k1 = d; out(k1 + k1, k1 - 1, k1 < k1); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run9() {
  let a = 2147483647; var b = 0; let c = 3; let d = -2147483648;
  const o = obj;
  function h(p, q) { return '3'; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 10; } return n + j; }
  out(w(Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  if (o.g2) { { const k1 = vo('b', (Infinity ? a : (b ^ 9007199254740991))); out(k1 + k1, k1 - 1, k1 < k1); } } else { out((~((side(d) ? arr['length'] : 2147483647)))); }
  { const k0 = ((a == d) < h((c ? d : b), ('' <= 2147483647))); out(k0 + k0, k0 - 1, k0 < k0); }
  try { if (a) { c = a; } else { b >>>= h('abc', 's'.charCodeAt(side(false))); } d = undefined; out(d.prop); } catch (e) { out(e.name); }
  d++;
  if (((h(d, c) === vo('a', '3')) > NaN)) { out(a <= 3, NaN - a); } else { out(d + -0, ' 12 ' > d); }
  for (let i0 = 0; i0 < 3; i0++) { { const k1 = arr[3]; out(k1 + k1, k1 - 1, k1 < k1); } { const k1 = arr[2]; out(k1 + k1, k1 - 1, k1 < k1); } }
  for (var i0 = 0; i0 < 4; i0++) { out(b); try { out(a <= 2147483647, Infinity < a); d = undefined; out(d.prop); } catch (e) { out(e.name); } }
  c = d;
  if (' 12 ') { obj.n = c; arr[2] = side((d ? c : (a || a))); } else { d >>>= (a < obj.z); }
  try { for (let i1 = 0; i1 < 1; i1++) { c <<= vo('b', 0); b ||= side(3); } b = null; out(b.prop); } catch (e) { out(e.name); }
  { const k0 = (h(Math.sqrt(a), side(c)) ? Math.ceil('s'.charCodeAt(Infinity)) : obj.g1); out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = b; out(k0 + k0, k0 - 1, k0 < k0); }
  out(d);
  try { for (let i1 = 0; i1 < 1; i1++) { obj.n = h(arr['1'], h(c, o.g0)); arr[2] = (NaN <= o.g1); d |= c; } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run10() {
  var a = -2147483648; var b = null; let c = undefined; let d = NaN;
  const o = obj;
  function h(p, q) { return b; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += 10; } return n + j; }
  out(w(1), w(c), h(a, d), o.g1, o.g0);
  try { if (arr['1']) { obj.n = a; arr[1] = b; } else { a ^= arr['1']; } a = null; out(a.prop); } catch (e) { out(e.name); }
  for (var i0 = 0; i0 < 2; i0++) { out(d * 'abc', -7 + d); if (vo('a', c)) { out(vo('a', (o.s & h(i0, d)))); } else { out(b + true, 2.5 > b); } }
  if ((obj.g0 ? obj.g0 : (4294967295 ^ -2147483648))) { out(a); } else { d = obj.f; }
  a *= (-2147483648 - ('s'.charCodeAt('0x1f') != side(c)));
  out(((obj.g2, h(d, NaN)) >>> (+((d * a)))));
  try { a = '3'; c = null; out(c.prop); } catch (e) { out(e.name); }
  obj.n = (h((d ^ c), o.n) >> obj.n); arr[2] = c;
  if ((+('s'.charCodeAt(obj.g0)))) { for (let i1 = 0; i1 < 4; i1++) { c = '0x1f'; out(b + true, '' < b); } } else { a = (~(b)); }
  if ((obj.g0, arr[2])) { obj.n = ''; arr[3] = (!((-(c)))); } else { a = (((true < a) + h(d, b)), side(o.s)); }
  for (let i0 = 0; i0 < 3; i0++) { { const k1 = (b, c); out(k1 + k1, k1 - 1, k1 < k1); } out(i0); }
  if (o.g2) { { const k1 = b; out(k1 + k1, k1 - 1, k1 < k1); } } else { { const k1 = (+(c)); out(k1 + k1, k1 - 1, k1 < k1); } }
  obj.n = d; arr[3] = o.s;
  out(b >= ' 12 ', 3 - b);
  for (let i0 = 0; i0 < 4; i0++) { try { obj.n = ((+(Math.floor(i0))) & (obj.g1 - obj.z)); arr[3] = undefined; a = undefined; out(a.prop); } catch (e) { out(e.name); } c--; }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run11() {
  var a = 2.5; var b = false; let c = 2; let d = false;
  const o = obj;
  function h(p, q) { return a; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 2; } return n + j; }
  out(w(9007199254740991), w(c), h(a, d), o.g1, o.g0);
  for (let i0 = 0; i0 < 1; i0++) { obj.n = (Math.floor(c) ?? (vo('a', i0) ? b : (i0 || ' 12 '))); arr[3] = o.g0; out(b - -Infinity, 'Z' < b); }
  if ('') { obj.n = d; arr[0] = o.s; } else { out(a < -Infinity, 1 > a); }
  out(c >= 10, true - c);
  out('abc');
  d >>= o.f;
  d++;
  out(d);
  c--;
  d++;
  { const k0 = d; out(k0 + k0, k0 - 1, k0 < k0); }
  out(o.n);
  if ((((a || 10) === c) ? ('0' % a) : (c > (c != d)))) { out(b >= 2.5, '0x1f' - b); } else { if ('') { out(d - null, 10 < d); } else { c = vo('b', (c <= vo('b', b))); } }
  try { out(b); b = null; out(b.prop); } catch (e) { out(e.name); }
  { const k0 = (b ^ 's'.charCodeAt(o.n)); out(k0 + k0, k0 - 1, k0 < k0); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
out("run0"); try { run0(); } catch (e) { out(e.name); }
out("run1"); try { run1(); } catch (e) { out(e.name); }
out("run2"); try { run2(); } catch (e) { out(e.name); }
out("run3"); try { run3(); } catch (e) { out(e.name); }
out("run4"); try { run4(); } catch (e) { out(e.name); }
out("run5"); try { run5(); } catch (e) { out(e.name); }
out("run6"); try { run6(); } catch (e) { out(e.name); }
out("run7"); try { run7(); } catch (e) { out(e.name); }
out("run8"); try { run8(); } catch (e) { out(e.name); }
out("run9"); try { run9(); } catch (e) { out(e.name); }
out("run10"); try { run10(); } catch (e) { out(e.name); }
out("run11"); try { run11(); } catch (e) { out(e.name); }
