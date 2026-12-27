function add(a, b = a * 2, ...rest) { return [a, b, rest.length, arguments.length].join(); }
console.log(add(1), add(1, 1), add(1, undefined, 3, 4), add.length, add.name);
const sq = x => x * x, id = (x) => ({ v: x }); console.log(sq(4), id(1).v);
function counter() { let c = 0; return { inc: () => ++c, get: function() { return c; } }; }
const c = counter(); c.inc(); c.inc(); console.log(c.get());
const obj = { v: 7, m() { return this.v; }, a() { return [1].map(() => this.v); } };
console.log(obj.m(), obj.a()[0]);
const unbound = obj.m; const bound = unbound.bind({v: 9}); console.log(bound(), unbound.call({v: 1}), unbound.apply({v: 2}, []));
function sum(...n) { return n.reduce((a, b) => a + b, 0); } console.log(sum(...[1,2,3]), sum(0, ...[4], 5, ...[]), Math.max(...[1,9,2]));
(function iife() { console.log("iife", typeof iife); })();
console.log(hoisted(), typeof later); function hoisted() { return "h"; } var later = 1;
function Point(x, y) { this.x = x; this.y = y; }
Point.prototype.len = function() { return Math.sqrt(this.x*this.x + this.y*this.y); };
const p = new Point(3, 4); console.log(p.len(), p instanceof Point, p.constructor === Point, Object.keys(p).join());
const fact = function f(n) { return n <= 1 ? 1 : n * f(n - 1); }; console.log(fact(5));
function def({a, b: {c} = {c: 3}}, [d, , e = 5] = []) { return `${a} ${c} ${d} ${e}`; }
console.log(def({a: 1}), def({a: 2, b: {c: 4}}, [6,7,8]));
const compose = (...f) => x => f.reduceRight((a, g) => g(a), x); console.log(compose(sq, x => x + 1)(2));
console.log(new Function("a", "b", "return a + b")(2, 3));
var self = (function(){ return this; })(); console.log(self === globalThis);
function strictThis() { "use strict"; return this; } console.log(strictThis());
function big(a) { var x = 0; if (a > 0) { x = a + 1; x = x * 2; x = x - 1; x = x + a; x = x * 3; x = x % 1000; for (var i = 0; i < 10; i++) { x += i; } } var inner = function() { return x + a + i; }; return inner(); }
console.log(big(5), big(0));
function mk(start) { let total = start; const bump = n => { total += n; total = total * 1; total = total + 0; total = total - 0; total = total / 1; total = total + 1 - 1; return total; }; bump(1); bump(2); return total; }
console.log(mk(10), mk(20));
