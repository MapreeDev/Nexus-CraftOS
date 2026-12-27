// funcoes de ordem superior, contadores capturados e composicao
function counter(step) { var n = 0; return function () { n += step; return n; }; }
const compose = (...fs) => x => fs.reduceRight((a, f) => f(a), x);
const add = a => b => a + b;
var f = compose(add(1), x => x * 2, add(3));
var cs = [counter(1), counter(2), counter(3)];
var acc = 0;
function fib(n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }
function clamp(v, lo, hi) { return v < lo ? lo : v > hi ? hi : v; }
for (let i = 0; i < 150000; i++) {
  acc += cs[i % 3]() % 7;
  acc += clamp(f(i % 50), 10, 90);
}
acc + fib(20)
