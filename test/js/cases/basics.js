let a = 1, b = "2";
console.log(a + b, a + 1, b * 3, a - b, "x" + 1 + 2, 1 + 2 + "x");
console.log(typeof undefined, typeof null, typeof 1, typeof "s", typeof {}, typeof [], typeof function(){}, typeof Symbol(), typeof true);
console.log(undefined, null, -0, 0, NaN, 1/0, -1/0, 1e21, 1.5e-7, 0.1+0.2, 100, 123456789012, 1/3);
console.log(String(-0), `${-0}`, Object.is(-0, 0), Object.is(NaN, NaN), 1/(-0));
console.log(1 == "1", null == undefined, 0 === -0, NaN === NaN, null == 0, "" == 0, "a" < "b", "10" < "9", 10 < 9);
console.log(7 % 3, -7 % 3, 2 ** 10, 7 / 2, 5 & 3, 5 | 3, 5 ^ 3, ~5, -5 >> 1, -5 >>> 28, 1 << 31);
console.log(true ? "y" : "n", 0 || "d", 1 && 2, null ?? 3, 0 ?? 3, "" || null);
let x = null; x ??= 5; let y = 1; y ||= 9; let z = 1; z &&= 7; console.log(x, y, z);
let n = 10; n += 5; n -= 1; n *= 2; n /= 4; n %= 4; n **= 3; console.log(n);
let i = 0; console.log(i++, i, ++i, i--, --i);
console.log(!0, !"", !"a", !!NaN, -"3", +"  4 ", +"", +"x", +null, +undefined, +true, +[], +"0x10");
console.log(void 0, (1, 2), "abc"[1], "abc".length);
const obj = {p: 1}; console.log(delete obj.p, "p" in obj, obj.p);
console.log(parseInt("42px"), parseFloat("3.5e1"), parseInt("ff", 16), Number("12.50"), (255).toString(16), (3.14159).toFixed(2), (1234.5678).toPrecision(6));
console.log(Number.isInteger(5), isNaN("a"), Number.MAX_SAFE_INTEGER, isFinite("5"), Math.round(-2.5), Math.round(2.5), Math.trunc(-1.7), Math.sign(-3), Math.max(1,5,3), Math.min(), Math.hypot(3,4), Math.cbrt(27), Math.clz32(1), Math.imul(3, 4), Math.fround(1.5), Math.log2(8));
const o = { x: 1 }, f = v => v
for (var aa = f?.('x' in o), bb = new Array('x' in o); false;) {}
console.log(aa, bb[0])
