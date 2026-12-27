setTimeout(() => console.log('timeout 10'), 10)
setTimeout((a, b) => {
  console.log('timeout 0', a, b)
  process.nextTick(() => console.log('tick em timer'))
  Promise.resolve().then(() => console.log('promise em timer'))
}, 0, 'x', 'y')
setImmediate(() => {
  console.log('immediate')
  setImmediate(() => console.log('immediate 2'))
  process.nextTick(() => console.log('tick em immediate'))
})
Promise.resolve().then(() => {
  console.log('promise 1')
  process.nextTick(() => console.log('tick em promise'))
}).then(() => console.log('promise 2'))
process.nextTick(a => console.log('tick 1', a), 'arg')
queueMicrotask(() => console.log('microtask'))
const gone = setImmediate(() => console.log('nunca'))
clearImmediate(gone)
clearTimeout(setTimeout(() => console.log('nunca'), 1))
let n = 0
const i = setInterval(() => { if (++n === 3) { clearInterval(i); console.log('intervalo', n) } }, 20)
process.on('exit', c => console.log('exit', c))
console.log('sync')
