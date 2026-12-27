const http = require('http')
const { WebSocketServer } = require('ws')
const page = `<title>Sala</title><p id=log>vazio</p><script>
const log = document.getElementById('log'), seen = []
const ws = new WebSocket('/chat')
ws.addEventListener('open', () => ws.send('oi'))
ws.onmessage = e => { seen.push(e.data); log.textContent = seen.join(' ') }
ws.onclose = e => console.error('fechou', e.code)
</script>`
const server = http.createServer((req, res) => { res.setHeader('Content-Type', 'text/html'); res.end(page) })
const wss = new WebSocketServer({ server, path: '/chat' })
let hello = 0
const all = text => { for (const c of wss.clients) if (c.readyState === 1) c.send(text) }
wss.on('connection', (ws, req) => {
  const who = req.socket.remoteAddress
  console.log('entrou', who, req.url)
  ws.on('message', data => {
    console.log('recebeu', who, String(data))
    if (++hello === 2) for (let i = 1; i <= 12; i++) all('m' + i)
    if (String(data) !== 'oi') all(who + ':' + data)
  })
  ws.on('close', code => { console.log('saiu', who, code, wss.clients.size); all('foi-' + who) })
})
server.listen(80)
