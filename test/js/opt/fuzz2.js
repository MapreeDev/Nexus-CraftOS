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
  var a = 2147483647; let b = null; var c = '0x1f'; let d = false;
  const o = obj;
  function h(p, q) { return (+(obj.u)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += -Infinity; } return n + j; }
  out(w(0), w(c), h(a, d), o.g1, o.g0);
  out(a - undefined, -7 > a);
  a = b;
  b--;
  if ((Math.floor(('' != d)) ? c : b)) { if ((side(h('Z', a)), obj.g1)) { out(++b); } else { out(--d); } } else { if ('') { c ||= d; } else { out(4294967295); } }
  for (var i0 = 0; i0 < 3; i0++) { { const k1 = d; out(k1 + k1, k1 - 1, k1 < k1); } for (var i1 = 0; i1 < 2; i1++) { a = (+(10)); c ^= side(obj.z); } }
  b >>>= side(arr[0]);
  b = (Math.abs((-(b))), o.f);
  if ((side((typeof (c))) < false)) { out(++b); } else { c >>= o.g2; }
  for (let i0 = 0; i0 < 3; i0++) { for (var i1 = 0; i1 < 4; i1++) { obj.n = (c >>> true); arr[0] = Infinity; c -= i0; } if ((0, ((NaN, Infinity), 's'.charCodeAt(c)))) { out(vo('b', 10)); } else { d++; } }
  { const k0 = (!(d)); out(k0 + k0, k0 - 1, k0 < k0); }
  out(c < '', '0x1f' > c);
  for (var i0 = 0; i0 < 1; i0++) { try { out(d * '0x1f', true - d); c = null; out(c.prop); } catch (e) { out(e.name); } { const k1 = (3 - (!((b || a)))); out(k1 + k1, k1 - 1, k1 < k1); } }
  a *= obj.f;
  a = o.g2;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run1() {
  var a = -7; var b = 1; let c = 9007199254740991; let d = true;
  const o = obj;
  function h(p, q) { return q; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= -2147483648; } return n + j; }
  out(w(-Infinity), w(c), h(a, d), o.g1, o.g0);
  obj.n = obj.g1; arr[2] = (((-2147483648 <= d) ? (c / b) : Math.abs(d)), Infinity);
  a--;
  d -= obj.g0;
  d ||= vo('b', 's'.charCodeAt(('' ? '3' : c)));
  d--;
  d = 9007199254740991;
  out(((h(3, d) + 'Z') ? h((d == 1), 's'.charCodeAt(c)) : '3'));
  try { if (side((side(b) << (a << ' 12 ')))) { b--; } else { obj.n = ' 12 '; arr[3] = side(('s'.charCodeAt(-7) >>> d)); } b = undefined; out(b.prop); } catch (e) { out(e.name); }
  d /= (!(obj.s));
  c ^= h(c, c);
  d -= c;
  { const k0 = arr['1']; out(k0 + k0, k0 - 1, k0 < k0); }
  if ((arr[1] ? (d, (d ? '0x1f' : d)) : side((+(b))))) { out(c * '0x1f', 10 > c); } else { obj.n = (!(b)); arr[1] = ('s'.charCodeAt(a) <= 9007199254740991); }
  out(b * -0, undefined > b);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run2() {
  let a = 2147483647; let b = 3; var c = -7; var d = 0;
  const o = obj;
  function h(p, q) { return (side((null >> -Infinity), o.g1) ? a : (o.g0 / a)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= false; } return n + j; }
  out(w(-Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  c = o.s;
  { const k0 = Math.sqrt(Math.floor('s'.charCodeAt(9007199254740991))); out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = (b ? 's'.charCodeAt('s'.charCodeAt(1)) : o.f); arr[0] = 2.5;
  try { out(--b); c = null; out(c.prop); } catch (e) { out(e.name); }
  try { a ^= (c >= arr[1]); c = null; out(c.prop); } catch (e) { out(e.name); }
  out(++c);
  out(++a);
  try { { const k1 = d; out(k1 + k1, k1 - 1, k1 < k1); } c = null; out(c.prop); } catch (e) { out(e.name); }
  if ((h(c, (d, c)) ? h((c - a), (a + d)) : (d == (c * a)))) { if (((c <= arr[9]) + '3')) { out(a > NaN, 4294967295 - a); } else { out(b * Infinity, 10 > b); } } else { try { obj.n = vo('a', (o.f, (-(c)))); arr[1] = Math.ceil((arr[1] >> (c && d))); c = null; out(c.prop); } catch (e) { out(e.name); } }
  for (let i0 = 0; i0 < 4; i0++) { out(--a); try { c ??= Math.floor(((b || i0) / d)); d = null; out(d.prop); } catch (e) { out(e.name); } }
  obj.n = null; arr[1] = side((obj.z <= (+(d))));
  if (obj.g1) { out(++d); } else { obj.n = (h((c & c), obj.g1) ^ b); arr[3] = 1; }
  a -= d;
  out(a >= 2.5, 9007199254740991 + a);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run3() {
  var a = -7; var b = -0; let c = '3'; var d = -0;
  const o = obj;
  function h(p, q) { return arr[3]; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 'abc'; } return n + j; }
  out(w(null), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  try { out((typeof (obj.n))); c = null; out(c.prop); } catch (e) { out(e.name); }
  out(d);
  { const k0 = side((c !== (a === 2))); out(k0 + k0, k0 - 1, k0 < k0); }
  for (let i0 = 0; i0 < 1; i0++) { b |= 2; try { out(a + 4294967295, 'Z' > a); c = undefined; out(c.prop); } catch (e) { out(e.name); } }
  { const k0 = ('' + obj.g2); out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = c; arr[1] = h(h(a, side(b)), b);
  try { obj.n = o.g0; arr[1] = side(c); b = null; out(b.prop); } catch (e) { out(e.name); }
  d += c;
  try { out(a + 'abc', 'Z' > a); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  d = (c !== h(o.s, (c, b)));
  out(a);
  b--;
  b = arr[1];
  try { try { a ||= (b, null); d = null; out(d.prop); } catch (e) { out(e.name); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run4() {
  let a = -Infinity; var b = '0x1f'; var c = Infinity; let d = 1;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt(q); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= -7; } return n + j; }
  out(w(-Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  { const k0 = ('s'.charCodeAt(vo('a', b)) ? a : ''); out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = c; out(k0 + k0, k0 - 1, k0 < k0); }
  try { out(o.n); c = null; out(c.prop); } catch (e) { out(e.name); }
  out((Infinity, obj.g0));
  if (arr[0]) { out(++b); } else { { const k1 = d; out(k1 + k1, k1 - 1, k1 < k1); } }
  out(b <= -Infinity, ' 12 ' + b);
  a = a;
  out(++a);
  try { try { obj.n = (NaN, ((a % c) & (b >> -Infinity))); arr[3] = obj.s; b = null; out(b.prop); } catch (e) { out(e.name); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  obj.n = (side(null) ? Math.abs((c, d)) : (~(h(c, b)))); arr[1] = (obj.u > side(obj.f));
  if (b) { for (let i1 = 0; i1 < 1; i1++) { obj.n = Math.abs((vo('b', 2147483647) + i1)); arr[0] = arr[9]; out(vo('b', c)); } } else { out('s'.charCodeAt(((-(d)) >> Math.sqrt(c)))); }
  a ^= ((side(d), h(a, b)) >>> -Infinity);
  obj.n = (d / c); arr[0] = (o.g2 <= obj.u);
  for (let i0 = 0; i0 < 4; i0++) { { const k1 = vo('b', ('s'.charCodeAt(c) ?? i0)); out(k1 + k1, k1 - 1, k1 < k1); } for (var i1 = 0; i1 < 3; i1++) { c = (((10 > d), (a ? b : c)), (o.g1 ^ arr[0])); out(a); } }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run5() {
  let a = 9007199254740991; let b = '0'; let c = 4294967295; var d = 0;
  const o = obj;
  function h(p, q) { return '0'; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= ' 12 '; } return n + j; }
  out(w('Z'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  a = 0;
  b = (arr[3] < obj.s);
  c |= Math.ceil((d << a));
  out(a * 2147483647, '0x1f' > a);
  obj.n = 'abc'; arr[3] = c;
  for (var i0 = 0; i0 < 4; i0++) { out(Math.ceil((arr[3] >> (typeof (null))))); out(--c); }
  for (var i0 = 0; i0 < 2; i0++) { out(--b); for (let i1 = 0; i1 < 2; i1++) { out(a > 'abc', 'Z' > a); b ||= h((d, 's'.charCodeAt(a)), 's'.charCodeAt(obj.g2)); } }
  d /= (obj.g2 || Math.ceil((1 * a)));
  for (let i0 = 0; i0 < 4; i0++) { a *= i0; out(d >= 3, false + d); }
  out((-((-(d)))));
  try { out(('s'.charCodeAt(side(a)) === 's'.charCodeAt(vo('a', c)))); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  a -= c;
  try { obj.n = vo('a', (-(3))); arr[1] = (obj.g1 != obj.g1); d = null; out(d.prop); } catch (e) { out(e.name); }
  if ((((-Infinity != 2147483647) >= arr[1]) && (typeof (h(a, b))))) { out(--b); } else { { const k1 = Math.ceil(b); out(k1 + k1, k1 - 1, k1 < k1); } }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run6() {
  var a = -2147483648; let b = null; let c = 9007199254740991; var d = -2147483648;
  const o = obj;
  function h(p, q) { return q; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += 4294967295; } return n + j; }
  out(w(0), w(c), h(a, d), o.g1, o.g0);
  out(a == 1, 'abc' - a);
  out(a == 9007199254740991, '3' + a);
  c = ('Z' ? h(vo('b', 2), (c & d)) : arr[9]);
  try { b++; d = null; out(d.prop); } catch (e) { out(e.name); }
  for (let i0 = 0; i0 < 1; i0++) { if ((!((a / (a ? d : c))))) { out(--c); } else { out(--b); } for (var i1 = 0; i1 < 3; i1++) { out(++c); out(++c); } }
  out(vo('a', h(b, 10)));
  { const k0 = 10; out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = (h(arr['1'], (d ? b : 4294967295)) | '3'); out(k0 + k0, k0 - 1, k0 < k0); }
  try { for (let i1 = 0; i1 < 3; i1++) { obj.n = 's'.charCodeAt(false); arr[2] = h((2.5, 2.5), side('s'.charCodeAt(a))); b = (h(c, (-7 !== d)) | b); } b = null; out(b.prop); } catch (e) { out(e.name); }
  out(--b);
  for (var i0 = 0; i0 < 3; i0++) { obj.n = ('s'.charCodeAt((d - i0)) >> (obj.g2 >>> (2 >= i0))); arr[3] = c; { const k1 = side(c); out(k1 + k1, k1 - 1, k1 < k1); } }
  obj.n = side('s'.charCodeAt(side(c))); arr[0] = ('' * obj.g1);
  out(++c);
  d += ((o.n, (d === d)) >> side((~(c))));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run7() {
  var a = ''; let b = '3'; let c = -Infinity; let d = 2;
  const o = obj;
  function h(p, q) { return (vo('b', side(a, p)) === q); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= -2147483648; } return n + j; }
  out(w(-7), w(c), h(a, d), o.g1, o.g0);
  out(b - -Infinity, '3' - b);
  out(b > Infinity, '' < b);
  obj.n = (arr['length'] ? b : (obj.g1 >>> (b + ''))); arr[3] = (Math.ceil(Math.abs(4294967295)), h((b >> '0x1f'), d));
  for (let i0 = 0; i0 < 2; i0++) { out(c); out(arr[2]); }
  if (side(obj.s)) { out(obj.g1); } else { if (b) { out(b >= -Infinity, false - b); } else { out(++a); } }
  a >>>= h('s'.charCodeAt(true), d);
  out(c - ' 12 ', 0 > c);
  { const k0 = (o.g2 <= (side(a), (a ? '0x1f' : true))); out(k0 + k0, k0 - 1, k0 < k0); }
  try { out(++c); d = undefined; out(d.prop); } catch (e) { out(e.name); }
  a++;
  for (let i0 = 0; i0 < 1; i0++) { if (vo('b', i0)) { c = (b !== side(side(b))); } else { out(c < -Infinity, '0' < c); } obj.n = obj.z; arr[2] = o.s; }
  out(b <= '', 2.5 < b);
  if ((d >>> ((b, d) < obj.n))) { obj.n = vo('a', (obj.z / o.n)); arr[2] = '0x1f'; } else { if ('s'.charCodeAt(obj.g0)) { b |= (side((9007199254740991 >> c)) ?? (Math.floor(a) ^ Math.abs(-7))); } else { d--; } }
  for (let i0 = 0; i0 < 1; i0++) { a++; out(a - '0x1f', 9007199254740991 - a); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run8() {
  let a = 2; let b = -2147483648; var c = 2; var d = -2147483648;
  const o = obj;
  function h(p, q) { return (a ? q : false); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += false; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  obj.n = null; arr[2] = (Math.ceil(arr[3]) * 4294967295);
  d *= 9007199254740991;
  out((o.n / o.f));
  b = arr[3];
  out(c - -2147483648, 4294967295 + c);
  c = vo('b', arr[0]);
  c = 'abc';
  { const k0 = (typeof ('3')); out(k0 + k0, k0 - 1, k0 < k0); }
  b = (((b ? 10 : c) & obj.f) * -0);
  for (var i0 = 0; i0 < 1; i0++) { obj.n = '0'; arr[1] = (side('0'), h(b, side(a))); if ((+(vo('a', obj.nope)))) { c = Math.abs((~(Math.abs(c)))); } else { b = (obj.s, ('0' ? (c !== '0') : (i0 << true))); } }
  b ||= side((typeof ((9007199254740991 >> a))));
  d = ((~(c)) - (obj.s !== 's'.charCodeAt(Infinity)));
  { const k0 = obj.g0; out(k0 + k0, k0 - 1, k0 < k0); }
  out(c * 10, '' + c);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run9() {
  let a = null; var b = '0'; let c = 10; var d = 3;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt((q >> (a, b))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= -7; } return n + j; }
  out(w(9007199254740991), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  if (b) { a--; } else { d--; }
  try { c |= side(10); d = null; out(d.prop); } catch (e) { out(e.name); }
  out((h(side(a), b), d));
  for (let i0 = 0; i0 < 3; i0++) { if ((((a, 2) / h(b, d)) >> (d ? (1 ? b : d) : side(a)))) { out(i0); } else { obj.n = vo('a', h('s'.charCodeAt(a), 's'.charCodeAt(c))); arr[2] = o.f; } d = ('s'.charCodeAt(('Z' === a)) << (side(null) >>> ('3' ? a : d))); }
  if (side((vo('b', a) << o.n))) { try { out(((obj.g2 && (c ? a : 2.5)) % 's'.charCodeAt(c))); d = undefined; out(d.prop); } catch (e) { out(e.name); } } else { out(b + '0', NaN > b); }
  if (vo('a', c)) { for (var i1 = 0; i1 < 3; i1++) { b = (obj.g2 << (h('', a), (d * undefined))); out((side(obj.s) ?? 's'.charCodeAt((d >= NaN)))); } } else { b = (typeof (((undefined, NaN) < (0 ? b : c)))); }
  obj.n = h(arr[2], -7); arr[0] = (obj.f + 's'.charCodeAt(Infinity));
  obj.n = 2.5; arr[1] = obj.f;
  { const k0 = NaN; out(k0 + k0, k0 - 1, k0 < k0); }
  for (let i0 = 0; i0 < 4; i0++) { out((o.n >>> c)); for (let i1 = 0; i1 < 4; i1++) { obj.n = Math.sqrt(((a, i1) >> arr[1])); arr[3] = i1; d &&= b; } }
  try { if (side(obj.z)) { obj.n = ((c % (c >= c)) >> vo('b', (null == d))); arr[0] = Infinity; } else { c++; } c = null; out(c.prop); } catch (e) { out(e.name); }
  c += d;
  out((obj.z > 3));
  try { obj.n = (obj.z || obj.z); arr[3] = Math.ceil((h('0x1f', d) ?? (Infinity ? 'Z' : c))); d = undefined; out(d.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run10() {
  let a = false; var b = Infinity; let c = false; let d = 2;
  const o = obj;
  function h(p, q) { return vo('b', (+((b ? b : -0)))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += 2.5; } return n + j; }
  out(w(Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  obj.n = h(obj.s, o.g0); arr[0] = o.g1;
  b = obj.g1;
  c--;
  obj.n = ('' ^ arr['1']); arr[2] = (c, arr[3]);
  out(d);
  out(('abc' >> o.g2));
  c = 'Z';
  for (let i0 = 0; i0 < 2; i0++) { try { c = side(obj.g0); b = null; out(b.prop); } catch (e) { out(e.name); } out(b); }
  obj.n = obj.z; arr[1] = 3;
  out('0');
  obj.n = c; arr[1] = d;
  for (let i0 = 0; i0 < 2; i0++) { if (9007199254740991) { b &&= side(Math.sqrt(0)); } else { out(a < '0', 'Z' - a); } try { out(Math.ceil(o.g1)); d = undefined; out(d.prop); } catch (e) { out(e.name); } }
  out(c);
  out(b);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run11() {
  var a = 'Z'; var b = -2147483648; var c = -7; let d = true;
  const o = obj;
  function h(p, q) { return Math.abs('s'.charCodeAt(side(q))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += '0'; } return n + j; }
  out(w('Z'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  for (let i0 = 0; i0 < 3; i0++) { out((10 * arr['length'])); b = (a, c); }
  if (('s'.charCodeAt(a) % obj.f)) { out(++c); } else { if (c) { b = arr[2]; } else { d ^= '3'; } }
  { const k0 = (obj.z * obj.g0); out(k0 + k0, k0 - 1, k0 < k0); }
  a = vo('b', a);
  out(--a);
  if ((b > o.g2)) { c += (b, d); } else { a = (b, (obj.g2 ? Math.floor('0x1f') : side(d))); }
  d |= h('0', (!((c ? b : null))));
  for (var i0 = 0; i0 < 4; i0++) { out(--d); out(d + 2147483647, '0x1f' > d); }
  if (obj.g1) { { const k1 = (d === arr[9]); out(k1 + k1, k1 - 1, k1 < k1); } } else { out(a <= 2, NaN > a); }
  if ((Math.floor(d) ? 1 : false)) { out(--d); } else { out((a >>> o.n)); }
  { const k0 = 's'.charCodeAt(arr['1']); out(k0 + k0, k0 - 1, k0 < k0); }
  out(c - NaN, 4294967295 - c);
  b /= ((vo('a', 3) % b) >= (obj.g0 > o.n));
  c &= ((typeof (b)), obj.g0);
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
