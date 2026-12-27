// Serves this folder in the game network: node webgpu/server.js [port]
const http = require('http'), fs = require('fs'), path = require('path')
const { dns, os } = require('craftos')
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.png': 'image/png' }
const port = Number(process.argv[2]) || 80

const server = http.createServer((req, res) => {
  const name = req.url.split('?')[0].slice(1) || 'index.html'
  if (!fs.readdirSync(__dirname).includes(name) || !TYPES[path.extname(name)]) { res.writeHead(404); return res.end('Not found') }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(name)] })
  res.end(fs.readFileSync(path.join(__dirname, name)))
})
server.listen(port, () => {
  console.log(`Demos at http://pc${os.getComputerID()}:${port}`)
  if (port === 80) dns.register('gpu', port).then(name => console.log('Also at http://' + name), e => console.log('No gpu.local name: ' + e.message))
})
