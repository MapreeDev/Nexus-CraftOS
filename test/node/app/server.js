// servidor no estilo Express, em JS puro
const http = require('http')

function express() {
  const routes = []
  const app = (req, res) => {
    const url = new URL(req.url, 'http://x')
    req.query = Object.fromEntries(url.searchParams)
    res.status = c => { res.statusCode = c; return res }
    res.send = body => { if (!res.getHeader('content-type')) res.setHeader('Content-Type', 'text/html; charset=utf-8'); res.end(body) }
    res.json = v => { res.setHeader('Content-Type', 'application/json'); res.end(JSON.stringify(v)) }
    const route = routes.find(r => r.method === req.method && r.path === url.pathname)
    if (!route) return res.status(404).send('nada em ' + url.pathname)
    let body = ''
    req.setEncoding('utf8')
    req.on('data', c => { body += c })
    req.on('end', () => {
      if (req.headers['content-type'] === 'application/json') req.body = JSON.parse(body)
      else req.body = body
      route.handler(req, res)
    })
  }
  for (const method of ['get', 'post']) app[method] = (path, handler) => routes.push({ method: method.toUpperCase(), path, handler })
  app.listen = (port, cb) => http.createServer(app).listen(port, cb)
  return app
}

const app = express()
app.get('/', (req, res) => res.send('<title>Loja</title><h1>Ol\u00e1 do pc1</h1><a href="/sobre">sobre</a><p>loja do pc1</p>'))
app.get('/comjs', (req, res) => res.send('<p id=a>esperando</p><script>fetch("/soma", {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify({a: 4, b: 5, nome: "tela"})}).then(r => r.json()).then(v => { document.getElementById("a").textContent = "script somou " + v.soma })</script>'))
app.get('/sobre', (req, res) => res.send('<h1>Sobre a loja</h1><p>desde 2026</p>'))
app.post('/soma', (req, res) => res.status(201).json({ soma: req.body.a + req.body.b, de: req.body.nome }))
app.get('/lento', (req, res) => setTimeout(() => res.send('devagar ' + req.query.n), 2000))
app.get('/grande', (req, res) => res.send('x'.repeat(40000) + 'fim'))
app.post('/eco', (req, res) => res.send(String(req.body.length)))
app.get('/muda', (req, res) => {})
app.get('/volta', (req, res) => { res.writeHead(302, { Location: '/sobre' }); res.end() })
const server = app.listen(8080, () => console.log('no ar na porta ' + server.address().port))
server.on('error', e => console.log('erro', e.code, e.message))
