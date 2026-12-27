// leitura e escrita de propriedades em laco quente (corpos celestes em duas dimensoes)
function body(x, y, vx, vy, m) { return { x: x, y: y, vx: vx, vy: vy, mass: m }; }
var bodies = [body(0, 0, 0, 0, 39.5), body(4.8, -1.2, 0.6, 2.8, 0.037), body(8.3, 4.1, -1.0, 1.8, 0.011), body(12.9, -15.1, 1.0, 0.8, 0.0017), body(15.4, -25.9, 0.9, 0.6, 0.002)];
function advance(bs, dt) {
  var n = bs.length;
  for (var i = 0; i < n; i++) {
    var a = bs[i];
    for (var j = i + 1; j < n; j++) {
      var b = bs[j];
      var dx = a.x - b.x, dy = a.y - b.y;
      var d2 = dx * dx + dy * dy;
      var mag = dt / (d2 * Math.sqrt(d2));
      a.vx -= dx * b.mass * mag; a.vy -= dy * b.mass * mag;
      b.vx += dx * a.mass * mag; b.vy += dy * a.mass * mag;
    }
  }
  for (const b of bs) { b.x += dt * b.vx; b.y += dt * b.vy; }
}
for (let i = 0; i < 20000; i++) advance(bodies, 0.01);
var e = 0;
for (const b of bodies) e += 0.5 * b.mass * (b.vx * b.vx + b.vy * b.vy);
e.toFixed(9)
