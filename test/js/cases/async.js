console.log("start");
setTimeout(() => console.log("timeout 10"), 10); setTimeout(() => console.log("timeout 0"), 0);
let n = 0; const iv = setInterval(() => { console.log("iv", ++n); if (n === 3) clearInterval(iv); }, 3);
const t = setTimeout(() => console.log("never"), 1); clearTimeout(t);
queueMicrotask(() => console.log("micro"));
Promise.resolve(1).then(v => { console.log("then", v); return v + 1; }).then(v => console.log("then", v)).finally(() => console.log("fin"));
new Promise((res, rej) => rej(new Error("no"))).catch(e => console.log("catch", e.message));
async function f() { console.log("f in"); const a = await 1; console.log("a", a); try { await Promise.reject("bad"); } catch (e) { console.log("e", e); } return "ret"; }
f().then(v => console.log(v));
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => { await sleep(20); const all = await Promise.all([1, sleep(1).then(() => 2), f()]); console.log(all.join()); const race = await Promise.race([sleep(5).then(() => "slow"), sleep(1).then(() => "fast")]); console.log(race);
const st = await Promise.allSettled([1, Promise.reject(2)]); console.log(JSON.stringify(st)); console.log(await Promise.any([Promise.reject(1), 3]));
for await (const v of [sleep(1).then(() => "x"), "y"]) console.log(v);
async function* ag() { yield 1; await sleep(1); yield 2; } for await (const v of ag()) console.log("ag", v); })();
const thenable = {then(r) { r("thenable"); }}; Promise.resolve(thenable).then(console.log.bind(console));
class X { async m() { return await this.v; } constructor() { this.v = 5; } } new X().m().then(v => console.log("m", v));
console.log("end");
