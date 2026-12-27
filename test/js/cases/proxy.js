const t = {a: 1}; const log = [];
const p = new Proxy(t, { get(o, k, r) { log.push("get " + String(k)); return Reflect.get(o, k, r); }, set(o, k, v) { o[k] = v * 2; return true; }, has(o, k) { return k === "magic" || k in o; }, deleteProperty(o, k) { log.push("del " + k); delete o[k]; return true; } });
console.log(p.a, "magic" in p, "a" in p); p.b = 5; console.log(t.b); delete p.a; console.log(log.join(), "a" in t);
console.log(Object.keys(p).join(), JSON.stringify(p));
const fnp = new Proxy(function(x) { return x; }, { apply(f, th, args) { return f(...args) + 1; }, construct(f, args) { return {made: args[0]}; } });
console.log(fnp(1), new fnp(2).made, typeof fnp);
const arrp = new Proxy([1,2], {}); arrp.push(3); console.log(arrp.length, Array.isArray(arrp), arrp.map(x => x).join());
const deep = o => new Proxy(o, { get(t, k) { const v = t[k]; return typeof v === "object" && v ? deep(v) : v; } }); console.log(deep({x:{y:{z:1}}}).x.y.z);
console.log(Reflect.has({q:1}, "q"), Reflect.ownKeys({a:1,[Symbol("s")]:2}).length, Reflect.apply(Math.max, null, [1,2]), Reflect.construct(Date, [0]).getTime(), Reflect.getPrototypeOf([]) === Array.prototype, Reflect.defineProperty({}, "z", {value: 1}), Reflect.set({}, "a", 1), Reflect.deleteProperty({a:1}, "a"));
