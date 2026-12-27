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
  let a = 10; let b = undefined; var c = -Infinity; var d = 10;
  const o = obj;
  function h(p, q) { return (('Z', (p >>> 4294967295)), side(b)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += -Infinity; } return n + j; }
  out(w(4294967295), w(c), h(a, d), o.g1, o.g0);
  b--;
  b %= '';
  try { out(--b); c = null; out(c.prop); } catch (e) { out(e.name); }
  for (let i0 = 0; i0 < 2; i0++) { for (let i1 = 0; i1 < 1; i1++) { c++; b = d; } try { obj.n = (Infinity >> vo('b', arr[1])); arr[3] = (Math.sqrt(vo('a', i0)) !== c); a = null; out(a.prop); } catch (e) { out(e.name); } }
  try { d--; a = undefined; out(a.prop); } catch (e) { out(e.name); }
  { const k0 = obj.g1; out(k0 + k0, k0 - 1, k0 < k0); }
  d = (+((d || obj.f)));
  obj.n = 's'.charCodeAt(Math.abs(obj.g1)); arr[3] = 's'.charCodeAt(o.f);
  out(--c);
  out(--c);
  for (let i0 = 0; i0 < 1; i0++) { out(b < NaN, Infinity - b); a ||= 's'.charCodeAt(h(a, o.n)); }
  try { { const k1 = side(obj.u); out(k1 + k1, k1 - 1, k1 < k1); } d = undefined; out(d.prop); } catch (e) { out(e.name); }
  { const k0 = h(h((a, b), c), c); out(k0 + k0, k0 - 1, k0 < k0); }
  b = vo('a', (-(-2147483648)));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run1() {
  let a = -Infinity; var b = NaN; var c = 1; let d = -Infinity;
  const o = obj;
  function h(p, q) { return ((obj.n ? (1 + b) : obj.g2) & (obj.g0 !== b)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 0; } return n + j; }
  out(w(' 12 '), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  obj.n = (vo('b', b) ? side('s'.charCodeAt(-2147483648)) : 4294967295); arr[1] = obj.nope;
  out(d * 'Z', -Infinity > d);
  out(a == 2, -7 > a);
  if ((0, d)) { out(((-(side(b))) ? (a - o.g1) : false)); } else { try { obj.n = arr[9]; arr[1] = null; a = null; out(a.prop); } catch (e) { out(e.name); } }
  if ((d, (b ? vo('a', a) : obj.g2))) { out(side(obj.g0)); } else { c = ('s'.charCodeAt((!(d))), side(arr[3])); }
  for (let i0 = 0; i0 < 3; i0++) { b |= (side((+(d))) ? d : o.s); out(Math.abs(obj.z)); }
  if (h((obj.g0 ? (!(b)) : (1 % c)), vo('b', h('Z', 2.5)))) { out(--c); } else { out(a > -Infinity, 'Z' + a); }
  out(--b);
  out(side('0'));
  a = (b % arr['length']);
  obj.n = a; arr[1] = vo('b', (o.f !== a));
  obj.n = vo('a', (c >>> o.n)); arr[3] = vo('a', (' 12 ' >= a));
  if (obj.g2) { try { out(b <= NaN, -0 < b); c = null; out(c.prop); } catch (e) { out(e.name); } } else { b ||= ((h(2.5, a) ? -0 : obj.g1) || arr[9]); }
  out(d * 2147483647, '0x1f' + d);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run2() {
  let a = -0; var b = 2147483647; var c = true; let d = true;
  const o = obj;
  function h(p, q) { return obj.g2; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += true; } return n + j; }
  out(w('Z'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  if ((arr[1] >= (d || d))) { try { obj.n = h(a, c); arr[3] = c; c = undefined; out(c.prop); } catch (e) { out(e.name); } } else { out(obj.g1); }
  { const k0 = a; out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = Math.floor(d); arr[3] = (((!(c)) ? 's'.charCodeAt(d) : ('0' * d)), (-((b << d))));
  obj.n = d; arr[3] = arr[2];
  { const k0 = o.g2; out(k0 + k0, k0 - 1, k0 < k0); }
  if (vo('a', b)) { b = b; } else { if (h(c, Math.floor(vo('a', -Infinity)))) { out(b - 2, 10 + b); } else { b -= 's'.charCodeAt(obj.g0); } }
  c ^= (b ?? (c << obj.g0));
  out((-(h(side(1), obj.u))));
  obj.n = (b, (obj.g1 << a)); arr[1] = (-Infinity + b);
  b = (c ? c : obj.g1);
  { const k0 = o.n; out(k0 + k0, k0 - 1, k0 < k0); }
  d >>>= c;
  for (var i0 = 0; i0 < 4; i0++) { out(++c); for (var i1 = 0; i1 < 2; i1++) { obj.n = i0; arr[3] = ('0x1f' > ' 12 '); out('s'.charCodeAt(10)); } }
  b = (obj.g2 ^ side('0'));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run3() {
  let a = ' 12 '; let b = Infinity; var c = 2.5; let d = false;
  const o = obj;
  function h(p, q) { return a; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= '3'; } return n + j; }
  out(w(4294967295), w(c), h(a, d), o.g1, o.g0);
  d = arr[9];
  out((b >= side((d, d))));
  d = d;
  out((1 ^ (Infinity | (b + d))));
  out(a <= 'abc', 'abc' + a);
  out(++b);
  b ||= ((arr[1] ? (d > d) : obj.z) || h(a, side(undefined)));
  out((obj.g1 - d));
  a = c;
  d /= d;
  out(d - 9007199254740991, '0x1f' + d);
  obj.n = (c <= a); arr[1] = 'abc';
  if ((((3 % d) ? arr[0] : obj.nope), vo('a', arr['1']))) { out((((c === d) >> Infinity) / 9007199254740991)); } else { if (o.g2) { out(obj.u); } else { out((obj.g0, (2.5 >>> a))); } }
  obj.n = 's'.charCodeAt(obj.nope); arr[2] = c;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run4() {
  let a = undefined; var b = -0; let c = false; var d = 2.5;
  const o = obj;
  function h(p, q) { return 'abc'; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= Infinity; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(a <= -Infinity, ' 12 ' - a);
  a = Math.ceil(obj.g2);
  obj.n = arr[3]; arr[1] = (a && vo('b', (d ? d : a)));
  obj.n = 's'.charCodeAt((b & -0)); arr[1] = c;
  out(c <= -2147483648, -2147483648 > c);
  if (a) { try { out(a >= null, ' 12 ' < a); a = null; out(a.prop); } catch (e) { out(e.name); } } else { obj.n = arr['length']; arr[2] = ((obj.u, '0x1f') ? 2.5 : (~((b / c)))); }
  try { try { b++; d = undefined; out(d.prop); } catch (e) { out(e.name); } a = null; out(a.prop); } catch (e) { out(e.name); }
  out(++d);
  out(obj.g2);
  obj.n = 2; arr[3] = (2 ? (1 ? d : h(' 12 ', true)) : 's'.charCodeAt(obj.n));
  a &= Math.abs(Math.sqrt(o.s));
  out(++d);
  { const k0 = side(obj.nope); out(k0 + k0, k0 - 1, k0 < k0); }
  b = (a, side('s'.charCodeAt(c)));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run5() {
  let a = -0; var b = -0; var c = ' 12 '; let d = NaN;
  const o = obj;
  function h(p, q) { return (-(arr[1])); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 0; } return n + j; }
  out(w(Infinity), w(c), h(a, d), o.g1, o.g0);
  if (h(d, (1 ^ 's'.charCodeAt(a)))) { try { obj.n = -Infinity; arr[3] = vo('a', side((!(a)))); c = undefined; out(c.prop); } catch (e) { out(e.name); } } else { d <<= a; }
  out(c <= 'abc', 0 + c);
  { const k0 = a; out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = obj.n; arr[2] = 'abc';
  out(a);
  { const k0 = Math.floor(2.5); out(k0 + k0, k0 - 1, k0 < k0); }
  for (let i0 = 0; i0 < 2; i0++) { for (let i1 = 0; i1 < 3; i1++) { obj.n = (((!(true)), o.f) != a); arr[0] = a; a *= b; } c ||= -0; }
  out(++d);
  out(--d);
  { const k0 = a; out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = a; arr[2] = (3 <= ((d ? d : c) && o.n));
  { const k0 = b; out(k0 + k0, k0 - 1, k0 < k0); }
  out(c - -Infinity, '0' > c);
  try { obj.n = (a >> obj.g0); arr[1] = (c == d); d = null; out(d.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run6() {
  var a = 2147483647; var b = 4294967295; var c = null; let d = NaN;
  const o = obj;
  function h(p, q) { return o.n; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= '0'; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  obj.n = (3 / '0'); arr[0] = d;
  b = ((undefined === c) ? (obj.f ? ('Z' ? b : true) : (-(2))) : d);
  for (var i0 = 0; i0 < 3; i0++) { out(h(c, -2147483648)); c = h(obj.n, vo('a', (3 == 2147483647))); }
  a ??= (((!(b)) !== a) / (Math.sqrt(b) % side(b)));
  for (let i0 = 0; i0 < 3; i0++) { { const k1 = (arr[1] | 's'.charCodeAt(c)); out(k1 + k1, k1 - 1, k1 < k1); } b *= (c > h(0, 's'.charCodeAt('abc'))); }
  out(b * ' 12 ', 9007199254740991 - b);
  a = d;
  if ((c ? (d !== Math.abs('0x1f')) : obj.g1)) { { const k1 = vo('a', ((-(0)) ? ' 12 ' : Math.floor(2147483647))); out(k1 + k1, k1 - 1, k1 < k1); } } else { for (let i1 = 0; i1 < 4; i1++) { out(arr[1]); out(a + '0', Infinity + a); } }
  try { a += (d, arr['1']); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(h(a, obj.g2));
  for (let i0 = 0; i0 < 4; i0++) { try { out(b == '0', -2147483648 < b); b = undefined; out(b.prop); } catch (e) { out(e.name); } for (let i1 = 0; i1 < 1; i1++) { out(a); obj.n = side(side(d)); arr[0] = b; } }
  try { if (Math.sqrt(b)) { out(Math.ceil((!((c >> a))))); } else { out(a); } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  c = Math.abs(arr[1]);
  a *= 10;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run7() {
  var a = NaN; let b = 2; let c = -0; let d = '0';
  const o = obj;
  function h(p, q) { return p; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= '0'; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  c &&= h(3, ((a < '0') / (d == b)));
  out(a - 'Z', '0' + a);
  a = side((Math.ceil(a) <= 's'.charCodeAt(10)));
  { const k0 = 1; out(k0 + k0, k0 - 1, k0 < k0); }
  a++;
  obj.n = -Infinity; arr[2] = b;
  for (var i0 = 0; i0 < 1; i0++) { a ^= 's'.charCodeAt(Math.floor(c)); out(++a); }
  out('s'.charCodeAt(a));
  { const k0 = (h((c >= '3'), vo('a', a)) <= c); out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = h(4294967295, (Math.abs('3'), c)); arr[3] = vo('b', (vo('a', a) & (b >> false)));
  obj.n = (-(d)); arr[0] = obj.f;
  try { if (d) { out(c - '0', null < c); } else { obj.n = h(o.f, side((d & b))); arr[0] = (+((arr['length'] | (b, 1)))); } d = null; out(d.prop); } catch (e) { out(e.name); }
  d = side(3);
  c >>>= (side(d), (Math.floor('Z') >>> '0x1f'));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run8() {
  let a = 4294967295; let b = 10; var c = '0x1f'; let d = -7;
  const o = obj;
  function h(p, q) { return vo('a', '0'); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 'abc'; } return n + j; }
  out(w('0x1f'), w(c), h(a, d), o.g1, o.g0);
  obj.n = 10; arr[0] = (side(Math.floor(d)), vo('b', (3 == c)));
  out((typeof ((10 != (c <= -0)))));
  { const k0 = a; out(k0 + k0, k0 - 1, k0 < k0); }
  if (obj.u) { out(--a); } else { if (obj.g2) { b = Math.sqrt(c); } else { out(c * -7, '0' - c); } }
  try { for (var i1 = 0; i1 < 4; i1++) { obj.n = (vo('a', vo('b', d)) | h(9007199254740991, NaN)); arr[2] = h((Math.ceil(3) ? (-7 === 2) : 'Z'), Math.ceil(arr['1'])); out(c * '0x1f', '0x1f' < c); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  obj.n = arr[2]; arr[2] = (obj.n & 9007199254740991);
  obj.n = (vo('b', Math.floor(c)) * 1); arr[0] = -Infinity;
  try { obj.n = b; arr[2] = vo('a', obj.z); b = null; out(b.prop); } catch (e) { out(e.name); }
  if (Math.abs(a)) { for (let i1 = 0; i1 < 4; i1++) { obj.n = vo('b', ('s'.charCodeAt(b) ? a : Math.abs(d))); arr[2] = o.g1; obj.n = (obj.g1 ? h((b <= d), obj.u) : (!(obj.z))); arr[3] = b; } } else { try { out(++d); c = undefined; out(c.prop); } catch (e) { out(e.name); } }
  obj.n = h(((b, b) & (!('3'))), b); arr[3] = 'abc';
  c--;
  { const k0 = c; out(k0 + k0, k0 - 1, k0 < k0); }
  out(b);
  out(--c);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run9() {
  let a = -2147483648; let b = null; var c = 3; let d = 1;
  const o = obj;
  function h(p, q) { return vo('a', (Math.ceil(b) ? (b, b) : a)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 0; } return n + j; }
  out(w(-7), w(c), h(a, d), o.g1, o.g0);
  d--;
  obj.n = o.g0; arr[0] = (2147483647 >> c);
  d++;
  b %= b;
  a /= ((!(a)) != c);
  obj.n = obj.g2; arr[2] = ('s'.charCodeAt(obj.u), c);
  try { { const k1 = (d | 's'.charCodeAt('s'.charCodeAt(d))); out(k1 + k1, k1 - 1, k1 < k1); } a = null; out(a.prop); } catch (e) { out(e.name); }
  if ((o.g1 - ('s'.charCodeAt(b) ? vo('b', a) : Math.ceil(false)))) { c = -2147483648; } else { obj.n = a; arr[2] = (Math.abs(2.5) ? 's'.charCodeAt(side(d)) : side(obj.g1)); }
  { const k0 = ((Math.ceil(b) <= (-(null))) ? (-((b / a))) : (b, d)); out(k0 + k0, k0 - 1, k0 < k0); }
  try { if ((c ? ((2.5 >= '0x1f'), o.g1) : b)) { out((2147483647 === ((b ? b : a) ^ h('Z', d)))); } else { c <<= d; } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  for (var i0 = 0; i0 < 4; i0++) { out(d); out(obj.g2); }
  c = c;
  out(b - 10, '0' > b);
  b = '3';
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run10() {
  let a = false; let b = undefined; let c = '0'; let d = 2.5;
  const o = obj;
  function h(p, q) { return Math.floor(vo('b', q)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= Infinity; } return n + j; }
  out(w('0'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out((Math.abs(b) - h(side(d), 0)));
  obj.n = obj.n; arr[2] = NaN;
  out(vo('a', ((d % 'Z') && o.g1)));
  out(b);
  c >>= Math.ceil((d || obj.n));
  out(++c);
  c = arr['1'];
  try { obj.n = obj.g0; arr[1] = (-(b)); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(d >= 'Z', 10 > d);
  a = d;
  c -= h(b, (vo('a', -Infinity), NaN));
  d--;
  for (let i0 = 0; i0 < 4; i0++) { for (let i1 = 0; i1 < 4; i1++) { d /= vo('b', 's'.charCodeAt(-0)); c &= h('s'.charCodeAt((d > d)), 'Z'); } a += (obj.g1 && obj.g2); }
  { const k0 = (((d && undefined) ? b : (9007199254740991 ? a : b)) / 2.5); out(k0 + k0, k0 - 1, k0 < k0); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run11() {
  let a = 'abc'; let b = 0; var c = 2; let d = -2147483648;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt(a); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= false; } return n + j; }
  out(w(3), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  d = 1;
  out(9007199254740991);
  try { out(a >= 1, Infinity + a); a = null; out(a.prop); } catch (e) { out(e.name); }
  try { out(a * ' 12 ', null > a); c = null; out(c.prop); } catch (e) { out(e.name); }
  out(--d);
  out(c + ' 12 ', 2147483647 + c);
  try { c >>= b; a = undefined; out(a.prop); } catch (e) { out(e.name); }
  a += 's'.charCodeAt(a);
  for (let i0 = 0; i0 < 2; i0++) { out(--b); out(o.g0); }
  try { c &&= ('s'.charCodeAt((b !== 2)) ? (+(NaN)) : Math.sqrt(vo('a', d))); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  obj.n = (h((c !== 2147483647), 1) ? side((undefined, b)) : d); arr[3] = h(('3' + c), obj.z);
  if ((~(-0))) { c--; } else { c++; }
  b %= (obj.s ? (-(('0' + b))) : o.g1);
  d /= vo('b', ((b >>> a) ? a : '3'));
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
