for (let i = 0; i < 3; i++) { if (i === 1) continue; console.log("i", i); }
let fs = []; for (let i = 0; i < 3; i++) fs.push(() => i); console.log(fs.map(f => f()).join());
var gs = []; for (var j = 0; j < 3; j++) gs.push(() => j); console.log(gs.map(f => f()).join());
let hs = []; for (let i = 0; i < 6; i++) { hs.push(() => i); i++; } console.log(hs.map(f => f()).join());
let k = 0; while (k < 5) { k++; if (k == 3) break; } console.log(k);
do { k--; } while (k > 0); console.log(k);
outer: for (const a of [1,2,3]) { for (const b of [1,2,3]) { if (b === 2) continue outer; if (a === 3) break outer; console.log(a, b); } }
block: { if (k === 0) break block; console.log("no"); }
function sw(v) { let r = []; switch (v) { case 1: r.push("one"); case 2: r.push("two"); break; default: r.push("def"); case 3: r.push("three"); return r.join("+"); case 4: { let q = "q"; r.push(q); break; } } return r.join(); }
console.log(sw(1), sw(2), sw(3), sw(4), sw(9));
for (let i = 0; i < 4; i++) { switch (i) { case 0: continue; case 2: break; default: console.log("d", i); } console.log("after", i); }
const o = {a:1, b:2, 2:"x", 1:"y"}; for (const key in o) console.log(key, o[key]);
for (const ch of "hi") console.log(ch);
if (k) console.log("t"); else if (!k) console.log("e");
for (;;) { if (++k > 3) break; } console.log(k);
for (let i = 0, j = 10; i < j; i += 2, j -= 2) console.log(i, j);
for (let i = 0; i < 2.5; i++) console.log("f", i);
for (let i = 10; i > 7; i--) console.log("down", i);
