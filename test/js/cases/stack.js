// push and pop: the direct path for plain arrays must agree with the generic one
const a = [1, 2]
console.log(a.push(3), a.pop(), a.push(undefined), a.pop(), a.length, a.join())
console.log([].pop(), [].push(), a.push(4, 5), a.join())
const holes = [1, , ]
console.log(holes.pop(), holes.length, holes.pop())
class Stack extends Array {}
const s = new Stack(); s.push("x"); console.log(s.pop(), s.length, s instanceof Stack)
for (const lock of [Object.freeze, Object.seal, Object.preventExtensions]) {
  const b = lock([1, 2])
  for (const op of [() => b.push(3), () => b.pop()]) {
    try { console.log(op()) } catch (e) { console.log(e.name) }
  }
  console.log(b.join())
}
const like = {length: 1, 0: "z"}
Array.prototype.push.call(like, "w")
console.log(like.length, Array.prototype.pop.call(like), like.length)
const p = new Proxy([1], {set(t, k, v) { console.log("set", k); t[k] = v; return true }})
p.push(2); console.log(p.pop())
