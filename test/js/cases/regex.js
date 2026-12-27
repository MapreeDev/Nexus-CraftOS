const r = /(\d{4})-(\d\d)-(\d\d)/; const m = "date: 2024-03-09!".match(r); console.log(m[0], m[1], m[2], m[3], m.index, m.length);
console.log("a1b2c3".replace(/\d/g, d => d * 2), "a1b2".replace(/([a-z])(\d)/g, "$2$1"), "aaa".replace(/a/, "$&$&"), "x".replace(/x/, "$$"));
const g = /o/g; let x; while ((x = g.exec("foo boo"))) console.log(x.index, g.lastIndex);
console.log("Hello World".match(/o/g).join(), "abc".match(/z/g), "abc".search(/c/), /ABC/i.test("xabcx"), /^b$/m.test("a\nb\nc"), /a.b/.test("a\nb"), /a.b/s.test("a\nb"));
console.log("2024-01".match(/(?<y>\d+)-(?<m>\d+)/).groups.y, "ab".replace(/(?<l>a)/, "[$<l>]"));
console.log("price: $42".match(/(?<=\$)\d+/)[0], "foobar".match(/foo(?=bar)/)[0], /foo(?!bar)/.test("foobar"), /(?<!\$)\b\d+/.exec("$4 5")[0]);
console.log("a, b,c ,d".split(/\s*,\s*/).join("|"), "abc".split(/(b)/).join("|"), "aaa".split(/a*?/).length);
console.log([..."a1b22".matchAll(/\d+/g)].map(m => m[0] + "@" + m.index).join(), /(a|ab)(c|bcd)(d*)/.exec("abcd").join("/"));
console.log(/(a+)+b/.test("aaac"), /^(?:(\w)\1)+$/.test("aabb"), /[^\s,]+/.exec("  hi, there")[0], /[\w-]+@[\w.]+/.exec("me: a-b@c.de.")[0]);
console.log(/a{2,3}/.exec("aaaaa")[0], /a{2,3}?/.exec("aaaaa")[0], /<.+?>/.exec("<a><b>")[0], /x*$/.exec("abc").index);
const re = new RegExp("a.c", "gi"); console.log(re.source, re.flags, String(re), re.global, re.test("ABC"), re.lastIndex);
console.log(/\//.source, /[/]/.test("/"), /\u0041/.test("A"), /[\x41-\x43]+/.exec("zABCz")[0], /é+/.exec("ééx")[0].length, /\p{L}+/u.exec("12abc3")[0]);
const y = /b/y; y.lastIndex = 1; console.log(y.test("abc"), y.lastIndex, y.test("abc"));
console.log("aBc".replace(/b/i, (m, off, str) => `${m}:${off}:${str}`), "%s|%d".replace(/%([sd])/g, (_, t) => t));
console.log("x".repeat(20000).match(/^.*$/)[0].length, "ab".repeat(3000).match(/^(?:ab)*$/)[0].length);
// anchors and the required first character must not change which positions match
{
  const all = (re, s) => { const r = []; let m; re.lastIndex = 0; while ((m = re.exec(s))) { r.push(m.index + ':' + m[0]); if (!re.global || m[0] === '') break } return r.join() || '-' }
  console.log(all(/^ab/, 'ab ab'), all(/^ab/, 'x ab'), all(/^ab/g, 'abab'), all(/^ab/gm, 'ab\nab'), all(/a|^b/, 'xxa'), all(/^a|b/g, 'abab'), all(/(^a)b/, 'ab'))
  console.log(all(/key=(\w)/g, 'a key=1 key=2'), all(/abc/gi, 'xxABCabc'), all(/a*b/g, 'aab b'), all(/ab?c/g, 'ac abc'), all(/a{0}b/g, 'ab'), all(/x|y/g, 'axby'), all(/q/g, 'zzz'), all(/\.js/g, 'a.js b.js'))
  console.log(all(/(a)b/g, 'ab cab'), all(/(?=a)a/g, 'baa'), all(/(?<=x)a/g, 'xa a'), all(/\ba/g, 'a ba a'), all(/[0-9]+/g, 'v1.22'), all(/z(?:a|b)/g, 'za zb zc'))
  const s = /b/y; s.lastIndex = 1; console.log(s.test('ab'), s.lastIndex, s.test('ab'))
  console.log('a,b;c'.split(/;|,/).join('|'), 'aXaX'.split(/x/i).join('|'), 'abab'.replace(/^ab/g, '_'), 'abab'.search(/b/))
}
// a group holding only an assertion is still a group: it may be quantified
console.log('ab'.replace(/(?:^)?b/g, '_'), /a(?:$)*/.test('a'), 'xaa'.match(/(?:a)+/)[0], /(?:ab)c/.exec('zabc').index)
// empty alternatives and groups
console.log(/x(?:|y)z/.test('xz'), 'abc'.replace(/()b/, '_'), new RegExp('').test('a'), 'ab'.split(/(?:)/).join('|'), /^(a|)$/.test(''))
