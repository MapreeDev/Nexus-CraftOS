// saida esperada em compat.out: node compat.js > compat.out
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
r.promise.then(v => p("resolvido", v)); r.resolve(1);
const g = Object.groupBy([1, 2, 3, 4], x => x % 2 ? "impar" : "par");
p(Object.keys(g).join(), g.impar.join(), g.par.join(), [...Map.groupBy([1, 2, 3], x => x > 1)].join(";"));
const s = new Set([1, 2, 3]), t = new Set([3, 4]);
p([...s.union(t)].join(), [...s.intersection(t)].join(), [...s.difference(t)].join(), [...s.symmetricDifference(t)].join(), s.isSubsetOf(t), t.isSubsetOf(new Set([3, 4, 5])), s.isSupersetOf(new Set([1])), s.isDisjointFrom(t), [...s.union(new Map([[9, 1]]))].join());
Promise.any([Promise.reject(1), Promise.reject(2)]).catch(e => p(e.constructor.name, e instanceof AggregateError, e.errors.join()));
function Eu() { var a, b, c, d, e, f, g; this.sou = Eu === this.constructor; Eu.n = (Eu.n || 0) + 1; return this }
function outra() { function dentro() { var a, b, c, d, e, f, g; return dentro } return dentro() === dentro }
p(new Eu().sou, Eu.n, outra());
