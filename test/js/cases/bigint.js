const a = 123456789012345678901234567890n, b = BigInt("987654321098765432109876543210");
console.log(typeof a, typeof BigInt(1), String(a + b), (b - a).toString(), `${a - b}`, (a * b).toString());
console.log(String(b / a), String(b % a), String(-b / a), String(-b % a), String(b / -a), String(b / 7n), String(b % 7n), String(2n ** 100n));
console.log(a < b, a > b, a <= a, a >= b, a === b, a === a + 0n, a == a, 10n == 10, 10n === 10, 10n == "10", 1n < 2, 2 > 1n, 1n < 1.5, 5n !== 5n, -1n < 0n);
console.log(!0n, !!1n, 0n ? "s" : "n", (a - a) ? "s" : "n", -a < 0n, String(-0n), BigInt(Number.MAX_SAFE_INTEGER) + 2n === 9007199254740993n);
console.log(String(0xffn), String(0b101n), String(0o17n), (255n).toString(16), (-255n).toString(2), String(BigInt("0x10")), String(BigInt(-42)), String(BigInt(true)), String(BigInt("  12 ")), String(BigInt("")));
console.log(Number(123456789012345n), (7n).valueOf() === 7n, "v" + 5n, 5n + "v", [3n, 4n].reduce((x, y) => x + y) === 7n);
let f = 1n;
for (let i = 1n; i <= 30n; i++) f *= i;
let g = 10n; g += 5n; g -= 1n; g /= 2n; g--; 
console.log(String(f), String(g), String(f / 1000000000000000000000000n), new Set([1n, 1n, BigInt(1)]).size);
const bad = [];
for (const fn of [() => 1n + 1, () => 1n / 0n, () => BigInt(1.5), () => BigInt("x"), () => BigInt("1.5"), () => 2n ** -1n]) {
  try { fn(); bad.push("passou") } catch (e) { bad.push(e.constructor.name) }
}
console.log(bad.join());
try { JSON.stringify({ a: 1n }) } catch (e) { console.log(e.constructor.name, /BigInt/.test(e.message)) }
const big = 10n ** 20000n - 7n;
console.log(big.toString(2).length, big.toString(16).slice(-8), (-big).toString(36).slice(0, 8), (123456789012345678n).toString(3), (0n).toString(2));
