// enumeration order and mutation during for-in: must match Node on every object layout
const keys = o => { const r = []; for (const k in o) r.push(k); return r.join() }
console.log(keys({}), '|', keys({ b: 1, a: 2, c: 3 }))
console.log(keys({ x: 1, 10: 'b', 2: 'a' }))
const many = {}
for (let i = 0; i < 30; i++) many['k' + i] = i
console.log(keys(many))
const s = Symbol('s')
console.log(keys({ [s]: 1, a: 2 }))
const hidden = { a: 1 }
Object.defineProperty(hidden, 'h', { value: 1, enumerable: false })
console.log(keys(hidden))
console.log(keys({ get g() { return 1 }, a: 1 }))
const parent = { p: 1, q: 2 }
const child = Object.create(parent)
child.c = 3
child.p = 4
console.log(keys(child))
class A { constructor() { this.x = 1 } m() {} }
console.log(keys(new A()))
function F() {}
F.stat = 1
console.log(keys(F), '|', keys([7, 8]), '|', keys('hi'), '|', keys(null), '|', keys(5))
// deleted keys are skipped, added keys are not visited
const d = { a: 1, b: 2, c: 3 }
const seen = []
for (const k in d) { seen.push(k); delete d.b; d.z = 1 }
console.log(seen.join(), '|', keys(d))
// a user property on Object.prototype shows up
Object.prototype.extra = 1
console.log(keys({ a: 1 }))
delete Object.prototype.extra
console.log(keys({ a: 1 }))
const has = Object.prototype.hasOwnProperty
const o = { a: undefined, b: null }
console.log(has.call(o, 'a'), has.call(o, 'b'), has.call(o, 'c'), has.call(o, 'toString'), has.call([1], '0'), has.call([1], 'length'), has.call('ab', '1'))
console.log(o.hasOwnProperty(s), ({ [s]: 1 }).hasOwnProperty(s), Object.hasOwn(o, 'a'), has.call(F, 'name'), has.call(F, 'stat'))
