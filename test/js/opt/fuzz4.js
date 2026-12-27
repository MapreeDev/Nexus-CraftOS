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
  var a = null; let b = 1; var c = 9007199254740991; let d = -7;
  const o = obj;
  function h(p, q) { return side(Math.sqrt(a), (-((b, p)))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 'abc'; } return n + j; }
  out(w(2147483647), w(c), h(a, d), o.g1, o.g0);
  c += (((b, 3) ? (c / 2) : side(a)) <= 's'.charCodeAt('0'));
  for (var i0 = 0; i0 < 1; i0++) { if (((h(b, true) ?? i0) ? false : '3')) { b = b; } else { c--; } try { d %= obj.nope; d = null; out(d.prop); } catch (e) { out(e.name); } }
  for (let i0 = 0; i0 < 4; i0++) { for (let i1 = 0; i1 < 1; i1++) { out(++c); a = arr['length']; } out(b <= '0x1f', 2147483647 > b); }
  try { obj.n = 'Z'; arr[1] = c; a = null; out(a.prop); } catch (e) { out(e.name); }
  d >>= vo('a', arr[3]);
  a--;
  out(c < 2, null + c);
  { const k0 = a; out(k0 + k0, k0 - 1, k0 < k0); }
  out(--d);
  if (c) { if (arr[0]) { out(c - 10, '0x1f' - c); } else { obj.n = ((+(h('3', d))) ?? Math.ceil((a && b))); arr[0] = d; } } else { out(a); }
  for (var i0 = 0; i0 < 4; i0++) { try { out(c + '0x1f', 3 - c); b = null; out(b.prop); } catch (e) { out(e.name); } out(a >= 2, Infinity < a); }
  for (let i0 = 0; i0 < 4; i0++) { for (let i1 = 0; i1 < 4; i1++) { obj.n = i0; arr[3] = side(i0); out(d + 'abc', 2.5 - d); } if (i0) { d = obj.g2; } else { a >>>= (((c != '3') == d) * (obj.s == arr[3])); } }
  { const k0 = (b | side(h(b, d))); out(k0 + k0, k0 - 1, k0 < k0); }
  a = (('s'.charCodeAt(b) || side(a)) ? -0 : b);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run1() {
  var a = '0'; let b = -Infinity; let c = Infinity; let d = -2147483648;
  const o = obj;
  function h(p, q) { return (side((a == q)) >>> (vo('b', b) && b)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 1; } return n + j; }
  out(w(-Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(((~(Math.ceil(c))) ? '0' : c));
  obj.n = vo('b', obj.g0); arr[0] = h(c, ((a, b) >>> a));
  try { out(vo('b', (a !== (c ? ' 12 ' : NaN)))); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  out(c);
  d++;
  for (let i0 = 0; i0 < 2; i0++) { out(b <= 2, false + b); for (let i1 = 0; i1 < 4; i1++) { out(b - '0', true - b); obj.n = Math.abs(((b < b) - a)); arr[1] = b; } }
  d++;
  { const k0 = h((Math.sqrt(b) >>> (d, d)), (vo('b', a) ? b : o.g0)); out(k0 + k0, k0 - 1, k0 < k0); }
  try { { const k1 = Infinity; out(k1 + k1, k1 - 1, k1 < k1); } b = undefined; out(b.prop); } catch (e) { out(e.name); }
  if ((o.g1 ? h((10 + b), (typeof (d))) : 's'.charCodeAt(side(b)))) { out(--a); } else { if (Infinity) { out(a); } else { out(--b); } }
  c = a;
  if (d) { if (d) { out(b < '0', NaN - b); } else { out(--d); } } else { out(b - -2147483648, undefined + b); }
  { const k0 = h((b ^ obj.g1), 1); out(k0 + k0, k0 - 1, k0 < k0); }
  try { b--; b = undefined; out(b.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run2() {
  var a = -7; var b = 1; var c = 9007199254740991; var d = 0;
  const o = obj;
  function h(p, q) { return '0x1f'; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += -7; } return n + j; }
  out(w(' 12 '), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  b ^= ((+(c)) <= (~(obj.g1)));
  b = (obj.u < h((b <= '3'), (-Infinity / c)));
  obj.n = obj.u; arr[2] = (vo('b', b), (9007199254740991 == obj.n));
  if (((Math.sqrt('Z') > obj.f) && ((+(d)) >> c))) { for (let i1 = 0; i1 < 1; i1++) { out(a + '3', -Infinity < a); b *= b; } } else { if (a) { obj.n = (h(arr[9], d) >> d); arr[1] = obj.g1; } else { a %= vo('a', b); } }
  a = o.g0;
  b = d;
  b = arr['1'];
  try { obj.n = obj.g1; arr[0] = d; c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(Math.ceil(('s'.charCodeAt(b) > (+(undefined)))));
  for (var i0 = 0; i0 < 4; i0++) { out(c >= 3, -2147483648 + c); try { out((((a !== 'abc') !== c) ^ c)); d = undefined; out(d.prop); } catch (e) { out(e.name); } }
  if (h(vo('a', obj.z), (Infinity ? a : 9007199254740991))) { if (obj.f) { out((a, d)); } else { out(((9007199254740991 - h(-7, a)) <= ((undefined > d) == o.s))); } } else { out(arr[0]); }
  out(b - 3, false > b);
  d--;
  b >>= a;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run3() {
  var a = '0x1f'; var b = NaN; var c = 2147483647; var d = 4294967295;
  const o = obj;
  function h(p, q) { return o.g0; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= undefined; } return n + j; }
  out(w(10), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  try { if (a) { out(0); } else { a = c; } a = null; out(a.prop); } catch (e) { out(e.name); }
  obj.n = 's'.charCodeAt(('s'.charCodeAt(a) < (-Infinity ?? a))); arr[2] = undefined;
  try { try { out(c < 10, true > c); c = null; out(c.prop); } catch (e) { out(e.name); } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  b >>>= c;
  if (b) { for (let i1 = 0; i1 < 2; i1++) { d += (side(h('3', c)) ? vo('b', a) : obj.g0); obj.n = arr[2]; arr[3] = a; } } else { d /= (o.s >> b); }
  obj.n = (!(((-Infinity, a), d))); arr[2] = obj.g1;
  d = arr['length'];
  try { obj.n = h(h(a, (3, a)), a); arr[2] = a; b = null; out(b.prop); } catch (e) { out(e.name); }
  out(d == 'Z', false + d);
  d++;
  b = c;
  obj.n = h('s'.charCodeAt('0x1f'), (-7 ? (d >= a) : obj.u)); arr[0] = ('s'.charCodeAt((c % -0)) / side(obj.nope));
  for (var i0 = 0; i0 < 4; i0++) { try { b ^= b; a = null; out(a.prop); } catch (e) { out(e.name); } { const k1 = 's'.charCodeAt(arr[0]); out(k1 + k1, k1 - 1, k1 < k1); } }
  d |= (!(Math.abs(side(c))));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run4() {
  var a = 1; var b = -2147483648; var c = true; var d = null;
  const o = obj;
  function h(p, q) { return o.g1; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += ' 12 '; } return n + j; }
  out(w(undefined), w(c), h(a, d), o.g1, o.g0);
  if (b) { { const k1 = h(vo('a', 'Z'), Math.sqrt((c % d))); out(k1 + k1, k1 - 1, k1 < k1); } } else { d >>= 9007199254740991; }
  try { out(a + 0, 2.5 - a); d = null; out(d.prop); } catch (e) { out(e.name); }
  out(2147483647);
  d += (~(obj.g2));
  if (a) { out(d > 'Z', '' + d); } else { a *= 's'.charCodeAt(((~(c)), side(a))); }
  if (side(b)) { obj.n = (c ? (Math.sqrt(c) >= (c ? b : c)) : o.f); arr[2] = h(c, ('s'.charCodeAt(c) << (typeof (b)))); } else { for (var i1 = 0; i1 < 2; i1++) { out(0); obj.n = obj.g1; arr[2] = 'Z'; } }
  out(Math.floor(c));
  obj.n = (((3 ? d : -2147483648) ? (c + a) : Infinity) != arr[1]); arr[0] = d;
  a &&= vo('a', d);
  b--;
  { const k0 = 's'.charCodeAt((side(3), (c < a))); out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = 'abc'; arr[0] = ((arr[3] ? (c ^ '') : o.n) <= o.g1);
  out((c ? Math.sqrt(a) : obj.g0));
  for (var i0 = 0; i0 < 4; i0++) { d = ((obj.u != o.g1), h(Infinity, side(2.5))); if (((!((d ? i0 : d))) < h((b >> i0), d))) { out(++d); } else { out(b <= NaN, 0 < b); } }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run5() {
  var a = 1; let b = 3; let c = null; let d = Infinity;
  const o = obj;
  function h(p, q) { return obj.g0; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 2; } return n + j; }
  out(w(undefined), w(c), h(a, d), o.g1, o.g0);
  b++;
  try { c = ((h(b, -7) != 0) && 3); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  if (arr['1']) { a *= (('s'.charCodeAt(-2147483648) ? 9007199254740991 : (b !== -0)) >>> (vo('a', c) <= -0)); } else { d++; }
  obj.n = (b ? obj.g0 : d); arr[3] = Math.abs(c);
  obj.n = (+(0)); arr[3] = b;
  out(obj.g2);
  out(--c);
  out(d + -7, 3 - d);
  a = (arr['1'] / 2);
  for (let i0 = 0; i0 < 1; i0++) { out(c + 1, 'Z' - c); if (((+((typeof (b)))) % side(a))) { out(--d); } else { out(obj.g0); } }
  a = obj.u;
  out(o.g2);
  c &&= obj.s;
  try { try { out(o.g1); a = null; out(a.prop); } catch (e) { out(e.name); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run6() {
  let a = 'abc'; var b = 1; let c = ' 12 '; var d = 1;
  const o = obj;
  function h(p, q) { return obj.g0; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += false; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  if (h(o.s, arr[3])) { obj.n = b; arr[0] = (obj.f, arr[1]); } else { obj.n = '0x1f'; arr[2] = (obj.g0 ? obj.nope : Math.sqrt(vo('a', d))); }
  out(--b);
  obj.n = d; arr[2] = b;
  for (var i0 = 0; i0 < 1; i0++) { try { out(obj.u); d = null; out(d.prop); } catch (e) { out(e.name); } try { a %= c; d = undefined; out(d.prop); } catch (e) { out(e.name); } }
  out(a);
  { const k0 = vo('a', b); out(k0 + k0, k0 - 1, k0 < k0); }
  out(++d);
  obj.n = obj.n; arr[3] = (typeof ((b ? obj.g2 : (c & b))));
  out(--c);
  out(o.g1);
  out(c < -Infinity, -Infinity - c);
  if (obj.s) { b--; } else { out(obj.u); }
  for (let i0 = 0; i0 < 1; i0++) { try { a = arr[2]; d = undefined; out(d.prop); } catch (e) { out(e.name); } obj.n = ((h(9007199254740991, null), h(a, undefined)), b); arr[3] = (b ? b : h((i0 > d), 's'.charCodeAt(b))); }
  c %= (((d << b) >>> (typeof (a))) != a);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run7() {
  var a = 1; let b = ' 12 '; var c = 0; let d = '';
  const o = obj;
  function h(p, q) { return ('abc' | (~((2, 1)))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= '3'; } return n + j; }
  out(w(2147483647), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  for (let i0 = 0; i0 < 4; i0++) { if (true) { a /= i0; } else { out(++d); } for (let i1 = 0; i1 < 2; i1++) { obj.n = i0; arr[0] = (('s'.charCodeAt(d) | (' 12 ' >>> d)) <= h((d >= null), o.g1)); out(++a); } }
  b++;
  b /= h((h(d, b) == arr[1]), 2147483647);
  a = -Infinity;
  if ('s'.charCodeAt((('abc' & b) & (a % 1)))) { { const k1 = (b | (+(d))); out(k1 + k1, k1 - 1, k1 < k1); } } else { for (let i1 = 0; i1 < 3; i1++) { out(c < -0, 2 + c); b >>= a; } }
  d = side((arr['1'] & obj.nope));
  obj.n = b; arr[2] = c;
  { const k0 = a; out(k0 + k0, k0 - 1, k0 < k0); }
  b++;
  c = -2147483648;
  out(d >= -7, null - d);
  if (b) { out(a * undefined, '3' + a); } else { try { out(++d); c = null; out(c.prop); } catch (e) { out(e.name); } }
  { const k0 = c; out(k0 + k0, k0 - 1, k0 < k0); }
  c %= b;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run8() {
  let a = 1; let b = NaN; var c = -Infinity; var d = 3;
  const o = obj;
  function h(p, q) { return (p, side(2)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += true; } return n + j; }
  out(w(Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  for (var i0 = 0; i0 < 3; i0++) { b--; if (c) { a ||= Math.sqrt(a); } else { out(b < 9007199254740991, '3' + b); } }
  out(a <= 10, 9007199254740991 > a);
  out(o.n);
  out(b * '3', 2.5 + b);
  obj.n = obj.z; arr[2] = (!(Math.floor((-(a)))));
  a--;
  if (h(Math.sqrt(obj.g2), (2 ? (a, a) : a))) { obj.n = (obj.g0, obj.g1); arr[3] = b; } else { out(a < 4294967295, '0x1f' > a); }
  d = c;
  { const k0 = (arr[2] <= (typeof ('s'.charCodeAt(null)))); out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = -7; out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = obj.g2; out(k0 + k0, k0 - 1, k0 < k0); }
  d = b;
  out(c + ' 12 ', -2147483648 < c);
  d = ((a != 's'.charCodeAt(a)) === side(obj.s));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run9() {
  var a = -2147483648; let b = 'Z'; let c = 'Z'; let d = 2;
  const o = obj;
  function h(p, q) { return (q >= arr['1']); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 10; } return n + j; }
  out(w(1), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(--b);
  obj.n = Math.ceil(d); arr[0] = (typeof (-2147483648));
  out((h(arr[0], (-2147483648 * c)) * (4294967295 + (b !== a))));
  out(d < undefined, NaN + d);
  try { if (b) { d >>>= (c, b); } else { out(++d); } d = null; out(d.prop); } catch (e) { out(e.name); }
  out(arr[2]);
  try { for (let i1 = 0; i1 < 1; i1++) { d = i1; out((b != 's'.charCodeAt((typeof (b))))); } a = null; out(a.prop); } catch (e) { out(e.name); }
  obj.n = (arr['1'], (arr[2] & Math.floor(false))); arr[3] = d;
  b = 10;
  for (let i0 = 0; i0 < 2; i0++) { out(++b); if (obj.z) { out(b < -7, 3 + b); } else { b ^= '0'; } }
  c++;
  { const k0 = (obj.s < (o.g0 << (a + ''))); out(k0 + k0, k0 - 1, k0 < k0); }
  if (10) { b = arr[9]; } else { a = (obj.g0, 's'.charCodeAt('s'.charCodeAt(1))); }
  if (a) { if (h(d, (h(' 12 ', true) >>> side(d)))) { out(--b); } else { out(10); } } else { if (c) { b = Infinity; } else { d = 's'.charCodeAt((typeof (-7))); } }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run10() {
  var a = NaN; var b = Infinity; var c = 9007199254740991; let d = -2147483648;
  const o = obj;
  function h(p, q) { return (!(((0 >> q) != p))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 'abc'; } return n + j; }
  out(w(-2147483648), w(c), h(a, d), o.g1, o.g0);
  out('s'.charCodeAt('s'.charCodeAt('s'.charCodeAt(c))));
  if ('s'.charCodeAt(obj.g0)) { out(d > true, -0 - d); } else { out((~(side(arr['length'])))); }
  b ^= d;
  d = c;
  out(d);
  out(--b);
  try { try { out(d * '', 2 > d); a = undefined; out(a.prop); } catch (e) { out(e.name); } d = null; out(d.prop); } catch (e) { out(e.name); }
  try { a <<= (false, (arr[9] > h(a, '3'))); b = undefined; out(b.prop); } catch (e) { out(e.name); }
  b %= arr[3];
  out((a < (Math.sqrt(b) && obj.z)));
  d >>>= 's'.charCodeAt(((c ? 'Z' : -7), Math.sqrt(c)));
  d = o.g1;
  c++;
  out((((c, c) / d) == (a != true)));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run11() {
  var a = 2147483647; let b = NaN; var c = -7; var d = -2147483648;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt(-0); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += null; } return n + j; }
  out(w(10), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  { const k0 = (a ? obj.g1 : (('0' & NaN) > (d < b))); out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = ''; out(k0 + k0, k0 - 1, k0 < k0); }
  for (var i0 = 0; i0 < 1; i0++) { obj.n = b; arr[3] = obj.s; if (b) { out(i0); } else { c = b; } }
  a = 2147483647;
  out(a + 'Z', 10 > a);
  try { obj.n = (-((false ^ (a - b)))); arr[2] = obj.z; c = null; out(c.prop); } catch (e) { out(e.name); }
  out(a - ' 12 ', 2147483647 < a);
  if (((arr['length'] ^ obj.z) <= (~(a)))) { for (var i1 = 0; i1 < 3; i1++) { out(a == -0, -Infinity - a); obj.n = (b >> o.g0); arr[0] = (-(i1)); } } else { try { a ??= obj.f; b = undefined; out(b.prop); } catch (e) { out(e.name); } }
  out(h(c, b));
  out(d == 9007199254740991, true < d);
  if (d) { if (a) { out(arr[1]); } else { out(++b); } } else { if (a) { out(a >= 10, 2147483647 > a); } else { obj.n = Math.sqrt(vo('b', o.f)); arr[3] = side(b); } }
  if (arr[2]) { c -= (h(d, undefined) | b); } else { if (c) { out(c == 9007199254740991, 1 < c); } else { d = c; } }
  c = (c >>> ('abc', arr['1']));
  for (var i0 = 0; i0 < 1; i0++) { out((a >>> (2147483647, (+(a))))); out(b * 2, 'Z' + b); }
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
