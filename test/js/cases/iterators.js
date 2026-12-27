function* gen(a) { const x = yield a; console.log("got", x); try { yield* [2, 3]; const r = yield* sub(); yield r; } finally { console.log("cleanup"); } return "end"; }
function* sub() { yield "s"; return "subret"; }
const g = gen(1); console.log(JSON.stringify(g.next("ignored")), JSON.stringify(g.next("hello")));
let st; while (!(st = g.next()).done) console.log(st.value); console.log(st.value, JSON.stringify(g.next()));
const g2 = gen(5); g2.next(); console.log(JSON.stringify(g2.return(9)), JSON.stringify(g2.next()));
function* inf() { let i = 0; while (true) yield i++; }
for (const v of inf()) { if (v > 3) break; console.log(v); }
const [p, q] = inf(); console.log(p, q);
const it = { from: 1, to: 4, [Symbol.iterator]() { let c = this.from, t = this.to; return { next: () => c <= t ? {value: c++, done: false} : {done: true}, [Symbol.iterator]() { return this; } }; } };
console.log([...it].join(), Array.from(it, x => x * 10).join(), Math.max(...it));
class T { constructor() { this.items = [1,2]; } *[Symbol.iterator]() { yield* this.items; } } console.log([...new T()].join());
const g3 = (function*() { try { yield 1; } catch (e) { console.log("threw in", e); yield 2; } })(); g3.next(); console.log(g3.throw("x").value);
const ai = [1,2][Symbol.iterator](); console.log(ai.next().value, [...ai].join());
