const [a, b = 2, ...r] = [1, undefined, 3, 4]; console.log(a, b, r.join());
const {x, y: yy = 5, ...others} = {x: 1, z: 2, w: 3}; console.log(x, yy, JSON.stringify(others));
let p = 1, q = 2; [p, q] = [q, p]; console.log(p, q);
const o = {}; [o.a, o["b"]] = [1, 2]; ({c: o.c, ["d" + 1]: o.d} = {c: 3, d1: 4}); console.log(JSON.stringify(o));
const s = [...[1,2], ...new Set([2,3]), ..."ab"]; console.log(s.join());
console.log(JSON.stringify({...{a:1}, b:2, ...{a:3}, ...null, ...undefined}));
for (const [k, v] of Object.entries({m: 1, n: 2})) console.log(k, v);
const [c0, c1] = "xy"; console.log(c0, c1);
const arr = [1,,3]; console.log(arr.length, 1 in arr, 0 in arr, JSON.stringify(arr));
let m, n; const res = ([m, n] = [5, 6]); console.log(m, n, res.length);
try { const {z} = null; } catch (e) { console.log(e.name); }
