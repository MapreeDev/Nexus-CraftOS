// expected output: node compat.js > compat.out
const p = (...x) => console.log(x.map(String).join("|"));
const err = f => { try { return f() } catch (e) { return e.constructor.name } };
let a = 5n, b = -8n, big = 123456789012345678901234567890n;
p(a & 3n, a | 2n, a ^ 1n, ~a, 1n << 70n, b >> 1n, b >> 100n, b & 255n, b | 3n, b ^ -1n, big & -1n, big & 0xffffffffn, -big | 1n, big << 3n, big >> 5n, 7n << -1n, typeof (a & 1n));
p(err(() => +a), err(() => a & 1), err(() => a >>> 1n), -a, {1n: "x", 2n: 3}[1], Object.keys({10n: 1}).join());
function F() { return new.target === F }
function G() { return new.target }
function H() { this.v = new.target === H; this.arrow = (() => new.target === H)() }
class K { constructor() { this.t = new.target.name } } class L extends K {}
p(new F() instanceof F, G(), new H().v, new H().arrow, H.call({}), new K().t, new L().t);
const r = Promise.withResolvers();
r.promise.then(v => p("resolved", v)); r.resolve(1);
const g = Object.groupBy([1, 2, 3, 4], x => x % 2 ? "odd" : "even");
p(Object.keys(g).join(), g.odd.join(), g.even.join(), [...Map.groupBy([1, 2, 3], x => x > 1)].join(";"));
const s = new Set([1, 2, 3]), t = new Set([3, 4]);
p([...s.union(t)].join(), [...s.intersection(t)].join(), [...s.difference(t)].join(), [...s.symmetricDifference(t)].join(), s.isSubsetOf(t), t.isSubsetOf(new Set([3, 4, 5])), s.isSupersetOf(new Set([1])), s.isDisjointFrom(t), [...s.union(new Map([[9, 1]]))].join());
Promise.any([Promise.reject(1), Promise.reject(2)]).catch(e => p(e.constructor.name, e instanceof AggregateError, e.errors.join()));
function Self() { var a, b, c, d, e, f, g; this.ok = Self === this.constructor; Self.n = (Self.n || 0) + 1; return this }
function nested() { function inner() { var a, b, c, d, e, f, g; return inner } return inner() === inner }
p(new Self().ok, Self.n, nested());
p(err(() => new Set().union({keys: () => [], size: 0})), err(() => new Set().isSubsetOf({has: () => 1, size: 0})));
p(Date.parse("Thu, 01 Jan 2026 00:00:00 GMT"), Date.parse("01 Jan 2026 12:30:00 +0300"), Date.parse("January 1, 2026 00:00:00 UTC"), Date.parse("Jan 1 2026 10:00 GMT-0200"), Date.parse("Thu Jan 01 2026 00:00:00 GMT+0000 (UTC)"), Date.parse("not a date"), Date.parse("1 Foo 2026"));
p(eval("1e1_0") === 1e10, eval("\f1\v+\f1"), [Array, Map, Set, RegExp, Promise].every(C => C[Symbol.species] === C));
