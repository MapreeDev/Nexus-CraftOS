const s = JSON.stringify({a:1,b:[true,null,"s\n\"é\u0001"],c:{d:undefined,e:()=>1},f:-0,g:NaN,h:1e100}); console.log(s);
console.log(JSON.stringify([1,{a:[]},{}], null, 2)); console.log(JSON.stringify({a:{b:1}}, null, "\t"));
const p = JSON.parse(' {"x":[1,2.5,-3e2,"a\\u0041\\n"],"y":{"z":null},"t":true} '); console.log(p.x.join("|"), p.y.z, p.t, Object.keys(p).join());
console.log(JSON.parse("[1,2]", (k, v) => typeof v === "number" ? v * 10 : v).join(), JSON.stringify({a:1,b:2}, ["b"]), JSON.stringify({a:1}, (k, v) => typeof v === "number" ? v + 1 : v));
console.log(JSON.stringify({toJSON() { return {j: 1}; }}), JSON.stringify(new Date(0)), JSON.stringify(undefined), JSON.stringify("a"), JSON.stringify(null));
try { JSON.parse("{bad"); } catch (e) { console.log(e.name); }
const cyc = {}; cyc.self = cyc; try { JSON.stringify(cyc); } catch (e) { console.log(e.name); }
