const http = require('http')
const base = 'http://pc1:8080'
async function main() {
  const order = []
  const slow = fetch(base + '/lento?n=1').then(r => r.text()).then(t => order.push(t))
  const quick = fetch(base + '/sobre').then(r => r.text()).then(t => order.push(t))
  const page = await fetch(base + '/')
  console.log(page.status, page.ok, page.headers.get('content-type'))
  console.log(await page.text())
  const r = await fetch(base + '/soma', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ a: 2, b: 3, nome: 'Jo\u00e3o' }) })
  console.log(r.status, await r.json())
  await Promise.all([slow, quick])
  console.log('ordem', order)
  const big = await (await fetch(base + '/grande')).text()
  console.log('grande', big.length, big.slice(-3))
  console.log('eco', await (await fetch(base + '/eco', { method: 'POST', body: 'y'.repeat(20000) })).text())
  console.log('redirecionado', await (await fetch(base + '/volta')).text())
  console.log((await fetch(base + '/nao')).status)
  try { await fetch('http://pc1:9999/') } catch (e) { console.log(e.name, e.message, e.cause.code) }
  try { await fetch('http://pc7:8080/') } catch (e) { console.log(e.cause.code) }
  http.get(base + '/sobre', res => {
    let s = ''
    res.on('data', c => { s += c })
    res.on('end', () => console.log('get', res.statusCode, s))
  })
  const req = http.request({ hostname: 'pc1', port: 8080, path: '/soma', method: 'POST', headers: { 'content-type': 'application/json' } }, res => {
    res.setEncoding('utf8')
    res.on('data', d => console.log('request', res.statusCode, d))
    res.on('end', mute)
  })
  req.write('{"a":1,"b":1,')
  req.end('"nome":"eu"}')
}
function mute() {
  const m = http.get({ host: 'pc1', port: 8080, path: '/muda', timeout: 500 })
  m.on('timeout', () => { console.log('timeout'); m.destroy() })
  m.on('error', e => console.log('erro', e.code))
}
main()
