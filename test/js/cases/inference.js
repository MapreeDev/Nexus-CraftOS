// let/const inferred as numbers must not change what "+" does when a name is not always a number
let n = 1
function add(x) { let n = 2; return n + x }
console.log(add(3), add("3"), n + 1)
let s = 1
const bump = () => { s = "a" }
console.log(s + 1); bump(); console.log(s + 1)
function loops() {
  let t = 0, u = 0, v = 0
  for (let i = 0; i < 4; i++) t += i
  for (const k of ["a", "b"]) u += k
  for (let i = 0; i < 2; i++) { let j = i * 2; v = v + j + 1 }
  switch (t) { case 6: { let w = t; console.log(w + 1) } break }
  return [t, u, v]
}
console.log(loops().join())
function late() { if (true) { let a = 1; { let b = a + 1; console.log(a + b, "" + a + b) } } }
late()
class K { m() { let c = 3; c = c * 2; return c + 1 } static s = (() => { let z = "z"; return z + 1 })() }
console.log(new K().m(), K.s)
try { throw "e" } catch (err) { let q = 5; console.log(q + err) }
