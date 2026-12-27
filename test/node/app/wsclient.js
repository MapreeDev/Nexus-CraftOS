const http = require('http')
const WS = require('ws')
const wss = new WS.WebSocketServer({ port: 9000 })
wss.on('connection', (ws, req) => {
  ws.on('message', (data, isBinary) => ws.send(data, { binary: isBinary }))
  ws.on('close', (code, reason) => console.log('servidor viu fechar', code, String(reason)))
})
const next = (ws, name) => new Promise(ok => ws.addEventListener(name, ok, { once: true }))
async function main() {
  const ws = new WebSocket('ws://localhost:9000/x')
  console.log('estado', ws.readyState === WebSocket.CONNECTING)
  await next(ws, 'open')
  ws.send('ol\u00e1 mundo')
  console.log('texto', (await next(ws, 'message')).data, ws.readyState === WebSocket.OPEN)
  ws.binaryType = 'arraybuffer'
  ws.send(new Uint8Array([0, 255, 10, 13]))
  console.log('binario', Array.from(new Uint8Array((await next(ws, 'message')).data)))
  const big = 'z'.repeat(100000) + 'fim'
  ws.send(big)
  console.log('grande', (await next(ws, 'message')).data === big)
  ws.close(4001, 'tchau')
  const c = await next(ws, 'close')
  console.log('fechou', c.code, c.reason, c.wasClean, ws.readyState === WebSocket.CLOSED)

  const lib = new WS('ws://pc1:9000/')
  lib.on('open', () => lib.send(Buffer.from('bytes')))
  lib.on('message', (d, bin) => { console.log('ws', Buffer.isBuffer(d), String(d), bin); lib.close() })
  lib.on('close', code => { console.log('ws fechou', code); wss.close(); refused() })
}
function refused() {
  const ws = new WebSocket('ws://pc1:9000')
  ws.onerror = () => console.log('erro')
  ws.onclose = e => { console.log('recusado', e.code, e.wasClean); web() }
}
function web() {
  const ws = new WebSocket('wss://eco.test/s')
  ws.onopen = () => ws.send('fora')
  ws.onmessage = e => { console.log('internet', e.data); ws.close() }
  ws.onclose = e => { console.log('fim', e.code); plain() }
}
function plain() {
  const s = http.createServer((q, r) => r.end('ok')).listen(9001, () => {
    const ws = new WebSocket('ws://localhost:9001')
    ws.onclose = () => { console.log('sem websocket'); s.close() }
  })
}
main()
