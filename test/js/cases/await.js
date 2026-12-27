// microtask order of await on primitives, promises and thenables
const out = []
async function f(tag, v) { out.push(tag + ' in'); out.push(tag + ' ' + await v); out.push(tag + ' ' + await undefined) }
const p = Promise.resolve('p')
const th = { then(r) { r('thenable') } }
f('a', 1); f('b', p); f('c', null); f('d', th); f('e', 'text')
p.then(() => out.push('then1')).then(() => out.push('then2')).then(() => out.push('then3'))
setTimeout(() => console.log(out.join('\n')), 0)
