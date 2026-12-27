// hierarquia, super, getters, campos privados e estaticos
class Shape {
  #id;
  static count = 0;
  constructor() { this.#id = ++Shape.count; }
  get id() { return this.#id; }
  area() { return 0; }
  describe() { return this.area() + this.id % 5; }
}
class Rect extends Shape {
  constructor(w, h) { super(); this.w = w; this.h = h; }
  area() { return this.w * this.h; }
}
class Square extends Rect {
  constructor(s) { super(s, s); }
  describe() { return super.describe() + 1; }
}
class Circle extends Shape {
  constructor(r) { super(); this.r = r; }
  area() { return 3 * this.r * this.r; }
}
var acc = 0;
for (let r = 0; r < 250; r++) {
  var list = [];
  for (let i = 0; i < 300; i++) list.push(i % 3 == 0 ? new Rect(i % 11, i % 7) : i % 3 == 1 ? new Square(i % 9) : new Circle(i % 4));
  for (const s of list) acc += s.describe() + (s instanceof Rect ? 1 : 0);
}
acc + Shape.count
