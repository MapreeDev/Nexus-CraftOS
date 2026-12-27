class A {
  static count = 0; static { this.ready = true; }
  #secret = 1; x = 10; ["comp" + "uted"] = 2;
  constructor(n) { this.n = n; A.count++; }
  get dbl() { return this.n * 2; } set dbl(v) { this.n = v / 2; }
  #hidden() { return this.#secret + 1; }
  peek() { return this.#hidden(); }
  bump() { this.#secret += 5; return this.#secret++ + this.#secret; }
  hello() { return "A" + this.n; }
  static make(n) { return new this(n); }
  static has(o) { return #secret in o; }
  toString() { return "A(" + this.n + ")"; }
}
class B extends A {
  y = this.x + 1;
  constructor(n) { super(n + 1); this.z = 3; }
  hello() { return "B>" + super.hello(); }
  get dbl() { return super.dbl + 1; }
  static make(n) { return super.make(n); }
}
const a = new A(5), b = B.make(1);
console.log(a.dbl, b.dbl, a.hello(), b.hello(), A.count, A.ready, a.peek(), a.bump(), A.has(a), A.has({}));
a.dbl = 100; console.log(a.n, a.computed, b.y, b.z, b.x, `${a}`, a + "");
console.log(b instanceof A, b instanceof B, Object.getPrototypeOf(B) === A, B.name, B.__proto__ === A, B.count);
console.log(Object.keys(b).join(), JSON.stringify(b), Object.getOwnPropertyNames(B.prototype).sort().join());
try { A(); } catch (e) { console.log(e.name); }
class Arr extends Array { sum() { return this.reduce((s, v) => s + v, 0); } }
const ar = new Arr(); ar.push(1, 2, 3); console.log(ar.length, ar.sum(), ar instanceof Array, ar instanceof Arr, Array.isArray(ar));
class M extends Map { inc(k) { this.set(k, (this.get(k) || 0) + 1); return this; } }
console.log(new M().inc("a").inc("a").get("a"), new M([[1,2]]).size);
const Mixin = S => class extends S { mix() { return "mixed " + super.hello(); } };
console.log(new (Mixin(A))(2).mix());
class C { static x = 1; static y = C.x + 1; m = () => this; }
const c = new C(); console.log(C.y, c.m() === c, typeof C);
function F() { return new.target ? "new" : "call"; } console.log(F());
const lit = { __proto__: { inherited: 1 }, own: 2, get g() { return this.own * 2; }, set g(v) { this.own = v; }, [Symbol.iterator]: null, "quoted key": 3, 5: 4 };
lit.g = 10; console.log(lit.inherited, lit.g, JSON.stringify(lit), Object.keys(lit).join("|"));
const sup = { __proto__: { greet() { return "hi"; } }, greet() { return super.greet() + "!"; } }; console.log(sup.greet());
