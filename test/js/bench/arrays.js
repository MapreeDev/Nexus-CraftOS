// indices, push, metodos de array e ordenacao
function sieve(n) {
  var flags = new Array(n + 1).fill(true), primes = [];
  for (let i = 2; i <= n; i++) {
    if (!flags[i]) continue;
    primes.push(i);
    for (var j = i * i; j <= n; j += i) flags[j] = false;
  }
  return primes;
}
var out = 0;
for (let r = 0; r < 24; r++) {
  var p = sieve(20000);
  var sq = p.map(function (x) { return x * x % 1000; });
  var even = sq.filter(x => x % 2 == 0);
  var sum = even.reduce((a, b) => a + b, 0);
  var sorted = sq.slice(0, 600).sort((a, b) => a - b);
  var m = [];
  for (let i = 0; i < 40; i++) { m.push([]); for (let j = 0; j < 40; j++) m[i].push(i * j % 7); }
  var t = 0;
  for (let i = 0; i < 40; i++) for (let j = 0; j < 40; j++) t += m[i][j] * m[j][i];
  out += p.length + sum + sorted[300] + t + sq.indexOf(1) + (sq.includes(41) ? 1 : 0);
}
out
