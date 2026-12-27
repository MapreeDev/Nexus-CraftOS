# sites de mentira para test/login.lua: login por formulario, SPA por fetch, CORS. So em 127.0.0.1.
# uso: python3 -I server.py ARQUIVO_DA_PORTA   (sai sozinho depois de 30 s parado ou em /quit)
import json, os, re, sys, threading, time
from email import message_from_bytes
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl

SITE = "https://loja.test"
STYLE = "<style>body{margin:0;background:#fff;color:#000}form{margin:0}p{margin:0}</style>"
last = time.time()

def form(csrf):
    return (f'<title>Entrar</title>{STYLE}<form method=post action=/session><input type=hidden name=_csrf value={csrf}>'
            '<input name=user placeholder=Usuario><br><input type=password name=pass placeholder=Senha><br>'
            '<label><input type=checkbox name=lembrar> Lembrar</label><br><button>Entrar</button></form>')

SPA = STYLE + """<title>SPA</title><p id=o>esperando</p><p id=c>-</p><p id=x>-</p>
<form id=f><input type=hidden name=_csrf value=oculto><input type=button id=b value=EntrarSPA></form>
<script>
const $ = id => document.getElementById(id);
function eu(){ return fetch('/api/eu').then(r => r.ok ? r.json() : null).then(d => { $('o').textContent = d ? 'spa ' + d.nome + ' ' + localStorage.getItem('apelido') : 'spa fora' }) }
$('b').onclick = () => fetch('/api/login', {method: 'POST', headers: {'Content-Type': 'application/json', 'X-CSRF': document.cookie.match(/xsrf=([^;]+)/)[1]},
  body: JSON.stringify({u: 'ana', p: 'segr\\u00eado'})}).then(r => r.json()).then(d => { localStorage.setItem('apelido', d.apelido); return eu() }).then(() => {
    const x = new XMLHttpRequest();
    x.onload = () => { $('x').textContent = 'xhr ' + x.responseText };
    x.open('POST', '/api/form'); x.send(new FormData($('f')));
  });
$('o').onclick = () => localStorage.setItem('tema', 'escuro');
eu();
const out = [];
fetch('https://api.test/perfil', {credentials: 'include'}).then(() => fetch('https://api.test/perfil', {credentials: 'include'})).then(r => r.text()).then(t => { out.push(t);
  return fetch('https://api.test/perfil').then(r => r.text()) }).then(t => { out.push(t);
  return fetch('https://api.test/fechado', {credentials: 'include'}).then(() => 'VAZOU').catch(e => e.name) }).then(t => { out.push(t); $('c').textContent = out.join(' ') });
new WebSocket('wss://loja.test/ws');
</script>"""

JSFORM = STYLE + """<title>JS</title><form id=f method=post action=/eco><input type=hidden name=_csrf value=abc><input type=hidden name=extra value="">
<button name=botao value=1>Enviar</button></form><p><button onclick="document.getElementById('f').requestSubmit()">Pedir</button></p><p id=n>0</p>
<script>let n = 0; const f = document.getElementById('f');
f.addEventListener('submit', e => { e.preventDefault(); document.getElementById('n').textContent = ++n; f.elements.extra.value = 'ok' + n; setTimeout(() => f.submit(), 0) });
</script>"""

MULTI = STYLE + """<title>M</title><form method=post action=/multi enctype="multipart/form-data"><input type=hidden name=_csrf value=abc>
<input name=nome value="Jo&atilde;o"><button name=b value=ok>Mandar</button></form>"""

class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def cookies(self):
        return dict(p.split("=", 1) for p in re.split(r";\s*", self.headers.get("Cookie", "")) if "=" in p)

    def send(self, body="", code=200, cookies=(), headers=(), kind="text/html; charset=utf-8"):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        for c in cookies:
            self.send_header("Set-Cookie", c)
        for k, v in headers:
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def fail(self, why):
        self.send(f"{STYLE}<p>ERRO {why}", 403)

    def user(self):
        c = self.cookies()
        if c.get("__Host-sid") == "s-ana":
            return "ana", "sessao"
        if c.get("lembrar") == "l-ana":
            return "ana", "lembrado"
        return None, None

    def cors(self, extra=()):
        return [("Access-Control-Allow-Origin", SITE), ("Access-Control-Allow-Credentials", "true"), *extra]

    def do_GET(self):
        global last
        last = time.time()
        p = self.path
        if p == "/quit":
            self.send("tchau")
            threading.Thread(target=self.server.shutdown).start()
        elif p == "/login":
            self.send(form("tk9"), cookies=["csrf=tk9; Path=/; HttpOnly; Secure; SameSite=Lax"])
        elif p == "/painel":
            who, how = self.user()
            if not who:
                return self.send("", 302, headers=[("Location", "/login")])
            self.send(f"{STYLE}<title>Painel</title><p>Ola {who} ({how})<form method=post action=/sair><input type=hidden name=_csrf value=tk9><button>Sair</button></form>",
                      cookies=["csrf=tk9; Path=/; HttpOnly; Secure"])
        elif p == "/spa":
            self.send(SPA, cookies=["xsrf=x7; Path=/; Secure"])
        elif p == "/api/eu":
            ok = self.cookies().get("token") == "t-ana"
            self.send(json.dumps({"nome": "ana"}), 200 if ok else 401, kind="application/json")
        elif self.headers.get("Host") == "api.test" and p == "/perfil":
            seen = self.cookies().get("api", "novo")
            if self.headers.get("Origin") != SITE:
                return self.fail("origem")
            self.send(seen, cookies=["api=visto; SameSite=None; Secure; Path=/"], headers=self.cors())
        elif self.headers.get("Host") == "api.test" and p == "/fechado":
            self.send("segredo")
        elif p == "/jsform":
            self.send(JSFORM)
        elif p == "/multi":
            self.send(MULTI)
        elif p == "/base/":
            self.send(f'<base href="/outra/">{STYLE}<title>B</title><p><a href="alvo">SegueBase</a>')
        elif p == "/outra/alvo":
            self.send(f"{STYLE}<p>alvo certo")
        else:
            self.send(f"{STYLE}<p>nada em {p}", 404)

    def do_POST(self):
        global last
        last = time.time()
        p, c = self.path, self.cookies()
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        kind = self.headers.get("Content-Type", "")
        if self.headers.get("Origin") != SITE:
            return self.fail("origem " + str(self.headers.get("Origin")))
        if not self.headers.get("Referer", "").startswith(SITE + "/"):
            return self.fail("referer")
        if kind.startswith("multipart/form-data"):
            m = message_from_bytes(b"Content-Type: " + kind.encode() + b"\r\n\r\n" + body)
            fields = {x.get_param("name", header="content-disposition"): x.get_payload(decode=True).decode() for x in m.get_payload()}
        elif kind.startswith("application/json"):
            fields = json.loads(body.decode("utf-8"))
        else:
            fields = dict(parse_qsl(body.decode(), keep_blank_values=True))
        if p == "/session":
            if fields.get("_csrf") != c.get("csrf") or not c.get("csrf"):
                return self.fail("csrf")
            if (fields.get("user"), fields.get("pass")) != ("ana", "1234"):
                return self.fail("senha")
            cookies = ["__Host-sid=s-ana; Path=/; Secure; HttpOnly; SameSite=Lax", "csrf=; Path=/; Max-Age=0"]
            if fields.get("lembrar"):
                cookies.append("lembrar=l-ana; Path=/; Max-Age=86400; Secure; HttpOnly")
            self.send("", 302, cookies, [("Location", "/painel")])
        elif p == "/sair":
            if fields.get("_csrf") != c.get("csrf"):
                return self.fail("csrf")
            self.send("", 303, ["__Host-sid=; Path=/; Secure; Max-Age=0", "lembrar=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT"], [("Location", "/login")])
        elif p == "/api/login":
            if self.headers.get("X-CSRF") != c.get("xsrf") or fields != {"u": "ana", "p": "segr\u00eado"}:
                return self.fail("spa")
            self.send(json.dumps({"apelido": "aninha"}), cookies=["token=t-ana; Path=/; HttpOnly; Secure; Max-Age=3600"], kind="application/json")
        elif p == "/api/form":
            self.send(("multipart " if kind.startswith("multipart") else "outro ") + fields.get("_csrf", "?"), kind="text/plain")
        elif p in ("/eco", "/multi"):
            self.send(STYLE + "<p>recebi " + ("multipart " if kind.startswith("multipart") else "") + " ".join(f"{k}={v}" for k, v in fields.items()))
        else:
            self.send("?", 404)

srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
def watch():
    while time.time() - last < 30:
        time.sleep(1)
    os._exit(0)
threading.Thread(target=watch, daemon=True).start()
with open(sys.argv[1] + ".new", "w") as f:
    f.write(str(srv.server_port))
os.rename(sys.argv[1] + ".new", sys.argv[1])
srv.serve_forever()
