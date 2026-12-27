console.log(new Intl.NumberFormat("en-US").format(1234567.5), (1234567).toLocaleString("en-US"));
label: console.log([1,2,3]); console.log({a:1,b:"x",c:[1,{d:2}],e:null,f:undefined}); console.log([], {}, [undefined, null], -0, [-0], "s", ["s"]);
console.log(globalThis === this || typeof window, Symbol.iterator.toString(), Function.prototype.toString.call(Math.max).includes("native"));
console.log("%s and %d", "a", 5, "extra"); console.log("100%", "%o".length);
const keys = []; for (const k in [9,8]) keys.push(typeof k + k); console.log(keys.join());
var v1 = 1; console.log(globalThis.v1, window === globalThis);
console.log(structuredClone({a:[1,{b:2}]}).a[1].b, Number.parseFloat === parseFloat, Number.EPSILON > 0, (0.000001234).toString(), 123e-20, -1.5e300, 100000000000000000000);
console.log(Math.floor(-3.5), Math.ceil(-3.5), Math.abs(-2), Math.pow(2, -1), Math.PI.toFixed(4), Math.random() < 1, Math.atan2(1, 1).toFixed(3));
console.log((-1234.5).toFixed(0), (0.5).toFixed(0), (1.005).toFixed(2), (1e-10).toFixed(2), Number(1234.5678).toExponential(2), (10).toString(2), (-255).toString(36), (3.5).toString(2));
