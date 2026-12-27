# um pedido para o servidor de test/login.lua, como o http do CC faria (a imagem do CI nao tem curl)
# uso: python3 -I client.py PORTA ARQUIVO   (ARQUIVO: metodo, url, segue redirect, cabecalhos, linha vazia, corpo)
# a resposta (codigo, cabecalhos, linha vazia, corpo) volta no mesmo arquivo
import sys
from http.client import HTTPConnection
from urllib.parse import urljoin, urlsplit

port, path = int(sys.argv[1]), sys.argv[2]
head, body = open(path, "rb").read().split(b"\n\n", 1)
method, url, follow, *lines = head.decode("latin-1").split("\n")
headers = dict(x.split(": ", 1) for x in lines)
for _ in range(16):
    u = urlsplit(url)
    c = HTTPConnection("127.0.0.1", port, timeout=5)
    c.request(method, u.path + ("?" + u.query if u.query else ""), body or None, {**headers, "Host": u.netloc})
    r = c.getresponse()
    data = r.read()
    if follow != "1" or r.status not in (301, 302, 303, 307, 308):
        break
    url = urljoin(url, r.getheader("Location"))
    if r.status == 303:
        method, body = "GET", b""
out = "".join([f"{r.status}\n", *(f"{k}: {v}\n" for k, v in r.getheaders()), "\n"])
open(path, "wb").write(out.encode("latin-1") + data)
