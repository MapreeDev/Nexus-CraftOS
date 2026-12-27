const n = 5; console.log(`a ${n} b ${n * 2} ${[1,2]} ${{}} ${null} ${undefined}
second line \t tab \` bq \${no}`);
function tag(s, ...v) { return s.join("|") + " / " + v.join() + " / " + s.raw[0]; }
console.log(tag`x\n${1}y${2}z`);
const site = () => tag2`q`; function tag2(s) { return s; } console.log(site() === site());
console.log(`nested ${`inner ${n > 1 ? `deep ${n}` : ""}`}`);
console.log(String.raw`a\nb${1}`, "\x41\u0042\u{43}\103".length, "\x41\u0042\u{43}", 'é'.length, 'é'.charCodeAt(0), "a\
b");
