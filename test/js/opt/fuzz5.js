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
  let a = 2; let b = -0; let c = false; var d = true;
  const o = obj;
  function h(p, q) { return arr[9]; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= -7; } return n + j; }
  out(w(9007199254740991), w(c), h(a, d), o.g1, o.g0);
  b *= d;
  d ^= obj.g1;
  a = (obj.g1 ? arr[9] : ((+(undefined)) <= h(b, c)));
  obj.n = a; arr[2] = obj.g2;
  if (b) { b >>= 's'.charCodeAt(vo('b', (c ? c : true))); } else { d += (b ? obj.g0 : o.f); }
  if (d) { out(a * 2, true < a); } else { if ((2147483647 * o.s)) { out(++b); } else { b++; } }
  c %= Math.sqrt(Math.sqrt((null < d)));
  try { c--; b = null; out(b.prop); } catch (e) { out(e.name); }
  if (arr[9]) { for (var i1 = 0; i1 < 1; i1++) { out((typeof ((d ? o.g2 : o.n)))); out(d < -Infinity, Infinity + d); } } else { out(c - '3', -2147483648 - c); }
  for (let i0 = 0; i0 < 4; i0++) { b = 's'.charCodeAt(vo('a', side(undefined))); out(h(d, (+((-2147483648, true))))); }
  if (obj.s) { obj.n = (typeof ('abc')); arr[1] = 'Z'; } else { b = Math.sqrt(d); }
  b = Math.abs((o.n >= o.n));
  out((+(c)));
  try { out(2147483647); c = undefined; out(c.prop); } catch (e) { out(e.name); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run1() {
  let a = 0; let b = 9007199254740991; let c = 3; let d = '0x1f';
  const o = obj;
  function h(p, q) { return false; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= 9007199254740991; } return n + j; }
  out(w(true), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(--d);
  out(Math.ceil(h(side(d), (c <= c))));
  obj.n = obj.g2; arr[0] = Math.floor(3);
  for (let i0 = 0; i0 < 1; i0++) { d <<= b; try { out(('abc', h(i0, (i0 << a)))); a = undefined; out(a.prop); } catch (e) { out(e.name); } }
  for (let i0 = 0; i0 < 3; i0++) { c--; { const k1 = -7; out(k1 + k1, k1 - 1, k1 < k1); } }
  c /= (-0 !== (c != obj.nope));
  out(b == -2147483648, 1 + b);
  out(b);
  obj.n = (~(d)); arr[3] = (2.5 << (-((c || d))));
  try { obj.n = c; arr[3] = obj.s; b = undefined; out(b.prop); } catch (e) { out(e.name); }
  out(a >= '0x1f', 1 < a);
  { const k0 = (~(arr['length'])); out(k0 + k0, k0 - 1, k0 < k0); }
  a = ((~(a)) != c);
  obj.n = -7; arr[0] = (b | (d ? (b == 10) : (b >>> a)));
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run2() {
  var a = true; var b = 3; let c = '0'; var d = '0x1f';
  const o = obj;
  function h(p, q) { return vo('b', '0x1f'); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += -2147483648; } return n + j; }
  out(w(2.5), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  for (let i0 = 0; i0 < 3; i0++) { for (var i1 = 0; i1 < 3; i1++) { out(d < '3', 'Z' > d); b = (h((b << 0), (4294967295 ^ c)) * i1); } out((!(o.g0))); }
  if (' 12 ') { { const k1 = d; out(k1 + k1, k1 - 1, k1 < k1); } } else { c |= null; }
  b = c;
  out(a > undefined, 2 > a);
  { const k0 = (0 + c); out(k0 + k0, k0 - 1, k0 < k0); }
  c = arr[3];
  if (c) { try { d ||= c; d = null; out(d.prop); } catch (e) { out(e.name); } } else { try { d |= o.g0; c = null; out(c.prop); } catch (e) { out(e.name); } }
  b *= b;
  out((typeof (vo('b', (d % d)))));
  out(d);
  if (h(vo('b', b), b)) { out(a >= 2147483647, 2 < a); } else { try { c >>= c; b = null; out(b.prop); } catch (e) { out(e.name); } }
  a = arr['length'];
  obj.n = (b % o.s); arr[1] = (((Infinity ? b : a) + side(a)) <= obj.g0);
  { const k0 = (('s'.charCodeAt(3) ? (c ^ b) : a), b); out(k0 + k0, k0 - 1, k0 < k0); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run3() {
  var a = -Infinity; let b = 2; let c = ''; var d = false;
  const o = obj;
  function h(p, q) { return Math.abs('0'); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= undefined; } return n + j; }
  out(w(NaN), w(c), h(a, d), o.g1, o.g0);
  for (let i0 = 0; i0 < 2; i0++) { obj.n = -0; arr[3] = vo('b', a); d ||= obj.s; }
  try { for (var i1 = 0; i1 < 4; i1++) { out('s'.charCodeAt(b)); a = a; } a = null; out(a.prop); } catch (e) { out(e.name); }
  out(b <= 2, ' 12 ' - b);
  if ((~(0))) { c = (Math.sqrt((d > 2147483647)) >= (arr[0], Math.floor(c))); } else { { const k1 = h(b, a); out(k1 + k1, k1 - 1, k1 < k1); } }
  out(c <= false, 'abc' < c);
  c = obj.z;
  d = (-(3));
  c *= ((('abc' < '0') % side('')) ? vo('a', c) : obj.g2);
  b = o.f;
  out(4294967295);
  for (let i0 = 0; i0 < 2; i0++) { { const k1 = obj.n; out(k1 + k1, k1 - 1, k1 < k1); } b &&= a; }
  out(b + '', -Infinity < b);
  for (let i0 = 0; i0 < 1; i0++) { try { out(d + -Infinity, 0 + d); a = null; out(a.prop); } catch (e) { out(e.name); } obj.n = vo('a', (vo('b', c) << obj.g1)); arr[0] = -2147483648; }
  obj.n = side(1); arr[3] = ((c && side(a)) >>> o.g2);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run4() {
  let a = 2.5; var b = 9007199254740991; let c = '3'; var d = 'Z';
  const o = obj;
  function h(p, q) { return o.s; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p -= 4294967295; } return n + j; }
  out(w('0'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(obj.z);
  a -= c;
  for (var i0 = 0; i0 < 2; i0++) { a >>>= ((-(d)) & 2147483647); try { obj.n = 's'.charCodeAt((obj.g2, (b + d))); arr[3] = (arr[1] && side((i0, c))); d = undefined; out(d.prop); } catch (e) { out(e.name); } }
  obj.n = h(h(obj.g2, (-2147483648 - Infinity)), (Math.abs('3') <= (~(2.5)))); arr[1] = arr['1'];
  if (side(b)) { out(arr[2]); } else { { const k1 = b; out(k1 + k1, k1 - 1, k1 < k1); } }
  obj.n = 0; arr[2] = (b - a);
  c &= (+(obj.nope));
  { const k0 = c; out(k0 + k0, k0 - 1, k0 < k0); }
  try { for (var i1 = 0; i1 < 1; i1++) { obj.n = d; arr[1] = arr[0]; obj.n = (((i1 >= Infinity), b), obj.g1); arr[3] = (!(Math.floor(arr[0]))); } c = undefined; out(c.prop); } catch (e) { out(e.name); }
  if (c) { out(d >= 'abc', -Infinity > d); } else { d++; }
  for (let i0 = 0; i0 < 4; i0++) { if (a) { out(Math.floor('s'.charCodeAt((undefined << d)))); } else { obj.n = o.g1; arr[2] = ('Z', ((i0, d) < vo('b', i0))); } c = (c >= vo('b', b)); }
  out((vo('a', (!(''))) ? Math.sqrt(b) : (a, d)));
  a++;
  if (arr[3]) { try { obj.n = a; arr[0] = obj.nope; c = null; out(c.prop); } catch (e) { out(e.name); } } else { { const k1 = c; out(k1 + k1, k1 - 1, k1 < k1); } }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run5() {
  var a = false; var b = '3'; var c = Infinity; var d = 2.5;
  const o = obj;
  function h(p, q) { return (((a < a) ? side(b) : (b || q)) - side(vo('b', q))); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += '0'; } return n + j; }
  out(w(-0), w(c), h(a, d), o.g1, o.g0);
  b ??= a;
  for (let i0 = 0; i0 < 4; i0++) { obj.n = (vo('a', -7) / b); arr[3] = (((Infinity | i0) ? a : 2147483647) << d); try { out(obj.u); b = null; out(b.prop); } catch (e) { out(e.name); } }
  obj.n = 'Z'; arr[0] = ((o.s, (d ? -Infinity : c)) ? ((~(false)) | obj.g2) : side(4294967295));
  { const k0 = Math.sqrt(d); out(k0 + k0, k0 - 1, k0 < k0); }
  obj.n = (obj.z - ((-Infinity ? b : c), side(NaN))); arr[1] = 's'.charCodeAt(h((Infinity, c), Math.sqrt(c)));
  if (side((false, side(b)))) { out(d == -2147483648, 2147483647 - d); } else { d &&= (~('0x1f')); }
  obj.n = obj.u; arr[0] = (vo('a', a), 's'.charCodeAt(-Infinity));
  { const k0 = d; out(k0 + k0, k0 - 1, k0 < k0); }
  d = vo('a', vo('a', Math.sqrt(a)));
  obj.n = 2147483647; arr[2] = 's'.charCodeAt((Math.abs(a), h(undefined, b)));
  a |= (a ? obj.n : ((1 === d) < o.g1));
  b >>= 3;
  out(++b);
  c++;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run6() {
  var a = -Infinity; var b = '0x1f'; let c = '0'; let d = 2147483647;
  const o = obj;
  function h(p, q) { return 2147483647; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= '0'; } return n + j; }
  out(w(Infinity), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  out(('s'.charCodeAt('s'.charCodeAt(2.5)) ?? obj.g0));
  obj.n = -2147483648; arr[0] = d;
  b += obj.z;
  obj.n = a; arr[1] = (h(Math.sqrt(b), arr['1']) !== side(obj.g0));
  { const k0 = d; out(k0 + k0, k0 - 1, k0 < k0); }
  d = Math.sqrt(Math.floor(side(undefined)));
  for (let i0 = 0; i0 < 4; i0++) { for (var i1 = 0; i1 < 3; i1++) { a--; out(--b); } for (let i1 = 0; i1 < 3; i1++) { obj.n = (b ? i1 : (+((c != 'abc')))); arr[1] = side((o.s, c)); out(vo('a', arr[9])); } }
  out(a);
  try { for (var i1 = 0; i1 < 1; i1++) { obj.n = d; arr[3] = 'Z'; obj.n = Math.floor(((1 != -Infinity) ? '3' : side(' 12 '))); arr[1] = (((d ? i1 : a), side(i1)), true); } d = null; out(d.prop); } catch (e) { out(e.name); }
  for (var i0 = 0; i0 < 2; i0++) { { const k1 = (((b, i0) ? a : (c > b)) % a); out(k1 + k1, k1 - 1, k1 < k1); } if (o.g2) { d %= -2147483648; } else { obj.n = arr[2]; arr[0] = -0; } }
  for (var i0 = 0; i0 < 1; i0++) { { const k1 = 's'.charCodeAt((2147483647 % (d !== ''))); out(k1 + k1, k1 - 1, k1 < k1); } { const k1 = Math.floor((-2147483648, 9007199254740991)); out(k1 + k1, k1 - 1, k1 < k1); } }
  if (o.g0) { obj.n = (obj.n, (b, b)); arr[0] = arr[9]; } else { out(++a); }
  out(a < undefined, 'abc' - a);
  c--;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run7() {
  let a = -7; var b = 4294967295; var c = '0x1f'; let d = 10;
  const o = obj;
  function h(p, q) { return vo('b', side((true && p), o.g0)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= Infinity; } return n + j; }
  out(w('3'), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  try { obj.n = b; arr[3] = (!(d)); b = null; out(b.prop); } catch (e) { out(e.name); }
  d++;
  d = (h(arr['1'], h('abc', c)), b);
  c++;
  try { try { d -= side((+((d ^ c)))); d = undefined; out(d.prop); } catch (e) { out(e.name); } a = undefined; out(a.prop); } catch (e) { out(e.name); }
  obj.n = b; arr[3] = 'abc';
  b++;
  a = (Math.ceil(Math.floor(b)), Math.ceil(undefined));
  obj.n = (((-Infinity, b) ? b : -7) ? '0' : b); arr[3] = 1;
  d *= (h((b * 'Z'), a) && obj.f);
  { const k0 = arr['1']; out(k0 + k0, k0 - 1, k0 < k0); }
  { const k0 = d; out(k0 + k0, k0 - 1, k0 < k0); }
  a &= null;
  { const k0 = (a ? ((c & c) ? o.f : Math.sqrt(d)) : obj.s); out(k0 + k0, k0 - 1, k0 < k0); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run8() {
  let a = 0; let b = 2.5; var c = 2147483647; var d = undefined;
  const o = obj;
  function h(p, q) { return obj.n; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= ' 12 '; } return n + j; }
  out(w(-2147483648), w(c), h(a, d), o.g1, o.g0);
  const peek = () => [a, b];
  out(peek()[0]);
  b ||= obj.nope;
  out(++c);
  obj.n = (o.s ?? 's'.charCodeAt(d)); arr[3] = (o.f || arr[2]);
  { const k0 = o.g1; out(k0 + k0, k0 - 1, k0 < k0); }
  out(b * null, false < b);
  out(a - -2147483648, 2147483647 - a);
  try { for (var i1 = 0; i1 < 3; i1++) { d = true; out(c > '', Infinity > c); } c = null; out(c.prop); } catch (e) { out(e.name); }
  out(b == NaN, 2.5 + b);
  { const k0 = b; out(k0 + k0, k0 - 1, k0 < k0); }
  out(++b);
  if (d) { for (var i1 = 0; i1 < 2; i1++) { b = obj.f; obj.n = arr[0]; arr[3] = (obj.nope | c); } } else { { const k1 = obj.z; out(k1 + k1, k1 - 1, k1 < k1); } }
  out(arr[0]);
  out(--c);
  out(b < undefined, NaN < b);
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run9() {
  let a = Infinity; let b = null; var c = NaN; var d = 4294967295;
  const o = obj;
  function h(p, q) { return b; }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= -7; } return n + j; }
  out(w(2.5), w(c), h(a, d), o.g1, o.g0);
  out(o.f);
  out(c < undefined, 1 > c);
  a++;
  d--;
  if ((~(Infinity))) { d ^= h(d, ((typeof (-2147483648)) >= (a >= a))); } else { try { out(--d); d = null; out(d.prop); } catch (e) { out(e.name); } }
  obj.n = b; arr[3] = vo('b', (c ? h(a, NaN) : b));
  out(++d);
  { const k0 = (o.s - arr[3]); out(k0 + k0, k0 - 1, k0 < k0); }
  d &&= o.g1;
  obj.n = b; arr[3] = 's'.charCodeAt(c);
  b -= true;
  d++;
  out(b * '0', 'Z' > b);
  a--;
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run10() {
  let a = 'Z'; let b = 9007199254740991; var c = 0; var d = '';
  const o = obj;
  function h(p, q) { return Math.abs('0x1f'); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p *= undefined; } return n + j; }
  out(w(''), w(c), h(a, d), o.g1, o.g0);
  out(((side(c) ? h(d, a) : false) ^ (-(c))));
  out(vo('a', vo('b', Math.sqrt(2147483647))));
  out(++d);
  for (var i0 = 0; i0 < 4; i0++) { out(a - undefined, -7 - a); if (((o.n >>> h('0', i0)) === 's'.charCodeAt(o.g1))) { c &= b; } else { out(b - undefined, -Infinity < b); } }
  b = (arr['1'] * (arr[0] === side(c)));
  for (let i0 = 0; i0 < 1; i0++) { b--; obj.n = obj.g1; arr[3] = c; }
  out(((!(arr[3])) < d));
  a = arr[2];
  a = (b + (obj.g2 || (a + b)));
  b--;
  try { out(++a); d = null; out(d.prop); } catch (e) { out(e.name); }
  out(d * NaN, '' - d);
  out(d <= '0', Infinity - d);
  if (b) { { const k1 = (+(side(-2147483648))); out(k1 + k1, k1 - 1, k1 < k1); } } else { out(--d); }
  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());
}
function run11() {
  var a = NaN; let b = ''; var c = '0'; let d = -2147483648;
  const o = obj;
  function h(p, q) { return 's'.charCodeAt(Math.ceil(q)); }
  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p += -2147483648; } return n + j; }
  out(w(-Infinity), w(c), h(a, d), o.g1, o.g0);
  out(a > 4294967295, -2147483648 > a);
  obj.n = undefined; arr[0] = (b & b);
  out(Math.ceil(obj.g2));
  out(a <= '3', 2.5 > a);
  d ^= a;
  for (var i0 = 0; i0 < 1; i0++) { d &= (((i0 & b) !== i0), side(obj.g0)); if ((arr['length'] ? Math.abs(vo('a', 'Z')) : b)) { b = (((NaN !== a), (true || 3)), arr['1']); } else { out(b == 4294967295, 'abc' > b); } }
  obj.n = 's'.charCodeAt(arr[2]); arr[0] = (((d, c) ? d : (b, 'abc')) ?? ((d ? c : a) ?? d));
  { const k0 = (b > arr['1']); out(k0 + k0, k0 - 1, k0 < k0); }
  out(++b);
  try { out(d - 2.5, false > d); d = null; out(d.prop); } catch (e) { out(e.name); }
  { const k0 = ((!((c, true))) ? o.g0 : c); out(k0 + k0, k0 - 1, k0 < k0); }
  out(d);
  c = o.g2;
  a++;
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
