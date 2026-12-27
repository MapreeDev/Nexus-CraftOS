// propagacao de restricoes no estilo DeltaBlue: heranca, chamadas virtuais e listas
class Variable { constructor(name, v) { this.name = name; this.value = v; this.mark = 0; this.stay = true; this.used = []; } }
class Constraint {
  constructor(strength) { this.strength = strength; this.ok = false; }
  add() { this.addToGraph(); this.ok = true; return this; }
  stronger(o) { return this.strength < o.strength; }
}
class Scale extends Constraint {
  constructor(src, k, off, dst) { super(2); this.src = src; this.k = k; this.off = off; this.dst = dst; }
  addToGraph() { this.src.used.push(this); }
  execute() { this.dst.value = this.src.value * this.k + this.off; }
  output() { return this.dst; }
}
class Equal extends Constraint {
  constructor(a, b) { super(1); this.a = a; this.b = b; }
  addToGraph() { this.a.used.push(this); }
  execute() { this.b.value = this.a.value; }
  output() { return this.b; }
}
function plan(start, mark) {
  var todo = [start], out = [];
  while (todo.length > 0) {
    var v = todo.pop();
    for (var i = 0; i < v.used.length; i++) {
      var c = v.used[i], o = c.output();
      if (o.mark !== mark && c.ok) { o.mark = mark; out.push(c); todo.push(o); }
    }
  }
  return out;
}
function chain(n) {
  var first = new Variable("v0", 0), prev = first;
  for (let i = 1; i < n; i++) {
    var v = new Variable("v" + i, 0);
    if (i % 3 == 0) new Scale(prev, 1, 1, v).add(); else new Equal(prev, v).add();
    prev = v;
  }
  return { first: first, last: prev };
}
var c = chain(200), acc = 0;
for (let round = 1; round <= 1500; round++) {
  c.first.value = round;
  var p = plan(c.first, round);
  for (const k of p) k.execute();
  acc += c.last.value + p.length;
}
acc
