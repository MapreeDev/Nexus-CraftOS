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
  let a = 2147483647; var b = 2; let c = 10; let d = -Infinity;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt(2); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += '3'; } return n + j; }
  out(w(undefined), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  obj.n = (+('3')); arr[3] = 1;
  for (let i0 = 0; i0 < 2; i0++) { out(c); out(++c); }
  out((o.f ? a : (d != h(10, c))));
  if (side(Math.ceil(vo('b', a)))) { a = ' 12 '; } else { for (var i1 = 0; i1 < 1; i1++) { out(d > 3, 0 + d); obj.n = (('0x1f' >> vo('b', d)) ? 'Z' : 10); arr[3] = a; } }
  out('s'.charCodeAt((c | (c >= 10))));
  if ('0') { c = arr[3]; } else { out(b); }
  { const k0 = (-((Math.sqrt(b), vo('a', 'Z')))); out(k0 + k0, k0 - 1, k0 < k0); }
  c ^= 'abc';
  c++;
  { const k0 = (a ? (obj.g2, side(-0)) : obj.g1); out(k0 + k0, k0 - 1, k0 < k0); }
  for (var i0 = 0; i0 < 2; i0++) { a = h((b ? obj.f : arr[1]), vo('a', d)); for (var i1 = 0; i1 < 1; i1++) { c = obj.g0; out(c > 2147483647, -0 < c); } }
  out(side(((d >= Infinity) ? (-(c)) : o.g0)));
  try { out(d + NaN, Infinity + d); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  d++;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run1() {
  let a = 'abc'; var b = '3'; var c = '0x1f'; var d = 4294967295;
  const o = obj;
  function h(p, q) { return (p < (!(o.g1))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += 3; } return n + j; }
  out(w('abc'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  obj.n = arr[3]; arr[3] = (c < obj.n);
  try { { const k1 = obj.f; out(k1 + k1, k1 - 1, k1 < k1); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  try { a = -2147483648; a = null; out(a.prop); } catch (e) { out(e.name); }
  out(a <= '0x1f', '' < a);
  obj.n = Math.ceil(obj.s); arr[1] = ((b / d) | obj.n);
  b %= side(o.g1);
  out(d - 4294967295, '3' > d);
  a = (b ? obj.n : ((d, c) / arr[3]));
  { const k0 = o.s; out(k0 + k0, k0 - 1, k0 < k0); }
  d >>= (((b ^ a) ^ 2.5) <= h((c === d), obj.g1));
  obj.n = (o.f <= ' 12 '); arr[2] = side((h(' 12 ', ' 12 ') != side(b)));
  out((-7, 2147483647));
  for (let i0 = 0; i0 < 1; i0++) { out(d < '', 'abc' + d); try { out(a >= NaN, 'abc' < a); b = null; out(b.prop); } catch (e) { out(e.name); } }
  for (var i0 = 0; i0 < 3; i0++) { b ??= c; out(b < -2147483648, true - b); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run2() {
  var a = false; var b = Infinity; var c = 'abc'; let d = 4294967295;
  const o = obj;
  function h(p, q) { return Math.ceil(side((p / q), a)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= NaN; } return n + j; }
  out(w(4294967295), w(c), h(a, d), o.g1, o.g0);
  obj.n = h('3', (!('s'.charCodeAt(a)))); arr[3] = ((o.s >>> (d ? false : d)) !== (-((a / a))));
  if (obj.g1) { if (obj.f) { obj.n = -Infinity; arr[3] = obj.n; } else { b--; } } else { { const k1 = obj.g2; out(k1 + k1, k1 - 1, k1 < k1); } }
  b %= 's'.charCodeAt((arr[2] ? side(d) : o.f));
  out(a > NaN, -Infinity - a);
  try { { const k1 = (-2147483648, ((d, '3'), b)); out(k1 + k1, k1 - 1, k1 < k1); } d = undefined; out(d.prop); } catch (e) { out(e.name); }
  out(b);
  b ^= 1;
  if (c) { b = a; } else { out(c * -0, -2147483648 < c); }
  try { { const k1 = arr['length']; out(k1 + k1, k1 - 1, k1 < k1); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  for (var i0 = 0; i0 < 3; i0++) { a &= ((-((c & d))) << c); b &= (i0 ^ (d | Math.floor(10))); }
  { const k0 = o.g2; out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = (-7 !== null); out(k0 + k0, k0 - 1, k0 < k0); }
  b %= (arr['1'] / (side(Infinity) - Math.ceil(a)));
  out(b);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run3() {
  let a = ''; var b = -Infinity; var c = undefined; let d = 0;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt((-((b >= q)))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 2; } return n + j; }
  out(w(null), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(++d);
  a--;
  b += obj.n;
  d--;
  { const k0 = side(o.g2); out(k0 + k0, k0 - 1, k0 < k0); }
  out(side(side('')));
  { const k0 = d; out(k0 + k0, k0 - 1, k0 < k0); }
  out(a + false, '0x1f' + a);
  try { { const k1 = 's'.charCodeAt(h(a, h(b, c))); out(k1 + k1, k1 - 1, k1 < k1); } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  a--;
  out(c == 9007199254740991, -2147483648 > c);
  try { b <<= (vo('b', o.g1) & 2); d = undefined; out(d.prop); } catch (e) { out(e.name); }
  out(a == -0, 2 - a);
  out(--d);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run4() {
  var a = false; var b = -Infinity; var c = -7; var d = -Infinity;
  const o = obj;
  function h(p, q) { return side((p ? 's'.charCodeAt(Infinity) : side(3)), p); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 1; } return n + j; }
  out(w(3), w(c), h(a, d), o.g1, o.g0);
  c = 's'.charCodeAt(obj.nope);
  try { if (o.g1) { obj.n = o.n; arr[0] = side(o.n); } else { out(arr['length']); } c = null; out(c.prop); } catch (e) { out(e.name); }
  obj.n = (c ? obj.u : (b * Math.floor('3'))); arr[0] = c;
  obj.n = side(((c ? a : c) ? 2147483647 : (c & c))); arr[2] = (2147483647 !== obj.g0);
  a--;
  d++;
  for (let i0 = 0; i0 < 1; i0++) { if (('s'.charCodeAt(obj.g0), 'Z')) { c ||= (((typeof (a)) & i0) < o.g2); } else { obj.n = obj.g1; arr[3] = 's'.charCodeAt(d); } a >>>= obj.g2; }
  if ((obj.g0 || obj.g0)) { if ((d + a)) { out(++a); } else { out(d); } } else { for (let i1 = 0; i1 < 2; i1++) { out(a + Infinity, NaN - a); a = vo('b', obj.z); } }
  a = ('s'.charCodeAt((b, d)) ?? ((b - 2.5) & side(-0)));
  { const k0 = ((d >= (c * NaN)) | obj.g0); out(k0 + k0, k0 - 1, k0 < k0); }
  out(c);
  out(b > NaN, -2147483648 > b);
  try { { const k1 = o.g2; out(k1 + k1, k1 - 1, k1 < k1); } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  for (var i0 = 0; i0 < 2; i0++) { d ||= b; try { d %= (~(c)); d = null; out(d.prop); } catch (e) { out(e.name); } }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run5() {
  let a = 2147483647; var b = 'abc'; var c = NaN; var d = 'abc';
  const o = obj;
  function h(p, q) { return 's'.charCodeAt(('abc' ? o.n : (a ? null : p))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= Infinity; } return n + j; }
  out(w(undefined), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  b = Math.sqrt(Math.floor(o.g2));
  obj.n = 's'.charCodeAt((obj.u !== Math.abs(a))); arr[2] = h(vo('b', 0), Math.sqrt(h(-0, -Infinity)));
  { const k0 = (arr[9], b); out(k0 + k0, k0 - 1, k0 < k0); }
  for (let i0 = 0; i0 < 2; i0++) { for (let i1 = 0; i1 < 4; i1++) { out(b < '', -0 - b); out(i1); } out(b > -2147483648, -7 < b); }
  { const k0 = (c >> ('s'.charCodeAt(b) >>> c)); out(k0 + k0, k0 - 1, k0 < k0); }
  out(o.g2);
  out(d == 'Z', ' 12 ' + d);
  if ('s'.charCodeAt(vo('b', 0))) { obj.n = a; arr[3] = a; } else { d = arr['1']; }
  a = arr[2];
  d >>>= side('0');
  out(c);
  { const k0 = vo('a', (b / obj.nope)); out(k0 + k0, k0 - 1, k0 < k0); }
  try { out(c + Infinity, 9007199254740991 + c); a = undefined; out(a.prop); } catch (e) { out(e.name); }
  try { b %= arr[2]; d = undefined; out(d.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run6() {
  var a = 9007199254740991; let b = 2.5; var c = 3; let d = -2147483648;
  const o = obj;
  function h(p, q) { return q; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += true; } return n + j; }
  out(w('abc'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  c ||= c;
  d ??= c;
  b = (obj.n <= (o.n === Math.abs(c)));
  try { out((vo('a', (d ? d : a)) + d)); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  c = d;
  for (let i0 = 0; i0 < 4; i0++) { try { d = '0'; a = null; out(a.prop); } catch (e) { out(e.name); } out(--b); }
  out(c - 9007199254740991, 10 - c);
  a--;
  b ||= c;
  { const k0 = b; out(k0 + k0, k0 - 1, k0 < k0); }
  for (var i0 = 0; i0 < 3; i0++) { if ((!('s'.charCodeAt(arr['1'])))) { out(a + null, 'abc' > a); } else { out(Math.floor(a)); } { const k1 = arr[3]; out(k1 + k1, k1 - 1, k1 < k1); } }
  a = Math.sqrt(vo('a', d));
  out((h(h(c, 10), h('Z', a)) - obj.g1));
  a = b;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run7() {
  var a = 1; var b = 2.5; var c = true; let d = 2147483647;
  const o = obj;
  function h(p, q) { return (side(Math.abs(q)) >> arr['length']); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 4294967295; } return n + j; }
  out(w(-Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  c = obj.g1;
  c = b;
  d >>>= side((obj.z || d));
  { const k0 = (c | a); out(k0 + k0, k0 - 1, k0 < k0); }
  b = (c, b);
  try { d /= a; c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(c + -7, 10 < c);
  try { obj.n = vo('a', side(arr[3])); arr[0] = (c == (-(vo('a', -7)))); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  { const k0 = true; out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = c; arr[1] = vo('a', obj.g1);
  out(d == 'Z', null + d);
  out(a);
  out(--c);
  d ||= h(h(a, (NaN & ' 12 ')), side(9007199254740991));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run8() {
  var a = ' 12 '; let b = true; var c = -7; var d = 2.5;
  const o = obj;
  function h(p, q) { return (((a !== b) ? q : Math.sqrt(a)) ^ side(false)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 'Z'; } return n + j; }
  out(w(false), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  a = (((a, 3) & c), b);
  b += d;
  out(d);
  b = (' 12 ', (o.g2 << obj.g2));
  a = (d, (~((d, c))));
  out(a < 2.5, 0 + a);
  b *= (o.g2 + o.g1);
  for (var i0 = 0; i0 < 4; i0++) { b++; { const k1 = (o.f >> (a + d)); out(k1 + k1, k1 - 1, k1 < k1); } }
  out((vo('b', c) ? ('Z' && (c >> 10)) : o.s));
  if ((typeof (c))) { { const k1 = a; out(k1 + k1, k1 - 1, k1 < k1); } } else { out((-((arr[1] ? a : d)))); }
  out(Math.ceil(obj.nope));
  obj.n = obj.f; arr[1] = (c ? b : (Math.ceil(c), h('0x1f', c)));
  a ??= h(a, -7);
  out(--d);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run9() {
  var a = 1; let b = 4294967295; let c = undefined; let d = true;
  const o = obj;
  function h(p, q) { return (vo('a', (Infinity < b)) === -Infinity); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= '0'; } return n + j; }
  out(w(4294967295), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  if ((arr[1] << h((a === b), (c, b)))) { c = obj.s; } else { out(--d); }
  if (('' ? (vo('a', b) >= d) : (Math.floor(10), Math.abs(d)))) { try { out(10); a = undefined; out(a.prop); } catch (e) { out(e.name); } } else { d = h(a, (a * obj.g1)); }
  out(a == 10, -7 > a);
  b ??= (obj.g1 != (b >> (!(b))));
  d ^= (obj.n ? c : ((Infinity ? ' 12 ' : a) & (c === Infinity)));
  try { { const k1 = '0'; out(k1 + k1, k1 - 1, k1 < k1); } a = null; out(a.prop); } catch (e) { out(e.name); }
  d |= Math.abs(arr[9]);
  out(((obj.g0 * (b == d)) * c));
  try { out(--c); a = null; out(a.prop); } catch (e) { out(e.name); }
  { const k0 = vo('b', vo('b', -0)); out(k0 + k0, k0 - 1, k0 < k0); }
  for (var i0 = 0; i0 < 3; i0++) { a = a; { const k1 = (i0 >>> false); out(k1 + k1, k1 - 1, k1 < k1); } }
  out(--d);
  out(c);
  out((obj.u != ((NaN ?? 1) >>> arr['1'])));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run10() {
  let a = null; var b = -7; var c = 3; var d = -Infinity;
  const o = obj;
  function h(p, q) { return ' 12 '; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= NaN; } return n + j; }
  out(w(false), w(c), h(a, d), o.g1, o.g0);
  if (9007199254740991) { c = side(h(d, c)); } else { a = (side(vo('b', b)) >>> obj.g2); }
  try { obj.n = arr[1]; arr[3] = side('s'.charCodeAt((b >>> 3))); b = undefined; out(b.prop); } catch (e) { out(e.name); }
  { const k0 = ' 12 '; out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = h((h(b, d) ^ (b, d)), ((NaN, a) - (a ? Infinity : d))); arr[3] = o.g1;
  a >>>= '';
  out(a >= 2, -2147483648 < a);
  out(d * '0x1f', Infinity < d);
  out(a + 0, null - a);
  d = 'Z';
  out(a + 3, '3' < a);
  try { out(b + 0, Infinity - b); b = null; out(b.prop); } catch (e) { out(e.name); }
  out(b >= Infinity, NaN - b);
  for (let i0 = 0; i0 < 4; i0++) { if (c) { obj.n = o.g1; arr[1] = obj.g1; } else { d--; } { const k1 = (0 !== obj.n); out(k1 + k1, k1 - 1, k1 < k1); } }
  try { b = obj.g0; c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run11() {
  var a = '3'; let b = 2147483647; let c = Infinity; let d = undefined;
  const o = obj;
  function h(p, q) { return obj.n; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 1; } return n + j; }
  out(w(false), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  b = (d >= (side(d) ? (a << c) : vo('a', '3')));
  out((+('s'.charCodeAt(o.g2))));
  obj.n = d; arr[1] = (a << obj.g2);
  out(vo('a', o.g1));
  out(b == NaN, true < b);
  a = vo('b', obj.g0);
  out(--a);
  d -= ' 12 ';
  obj.n = Math.ceil(c); arr[1] = side(d);
  try { out(arr[3]); a = null; out(a.prop); } catch (e) { out(e.name); }
  obj.n = d; arr[1] = obj.u;
  try { out(--c); d = undefined; out(d.prop); } catch (e) { out(e.name); }
  a++;
  try { out(d * 'abc', '' + d); d = null; out(d.prop); } catch (e) { out(e.name); }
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
