#!/usr/bin/env python3
"""Teste de fumaca do servidor da placa, de fora (so a biblioteca padrao).

    NEXUS_GPU_TOKEN=segredo python3 smoke.py http://maquina:8793 [quadros]

Abre uma sessao, desenha um triangulo vermelho sobre azul (e, se pedir quadros > 1, repete para medir) e
confere os pontos do quadro que voltou. Sai com 0 se tudo certo.
"""
import os
import struct
import sys
import time
import urllib.error
import urllib.request


class Ref(int):
    pass


def wire(v):
    """os valores de Wire.java"""
    if v is None:
        return b"n"
    if isinstance(v, bool):
        return b"t" if v else b"f"
    if isinstance(v, Ref):
        return b"r" + struct.pack("<I", v)
    if isinstance(v, (int, float)):
        return b"d" + repr(v).encode() + b"\0"
    if isinstance(v, str):
        return b"s" + struct.pack("<I", len(v.encode())) + v.encode()
    if isinstance(v, bytes):
        return b"b" + struct.pack("<I", len(v)) + v
    if isinstance(v, (list, tuple)):
        return b"a" + struct.pack("<I", len(v)) + b"".join(map(wire, v))
    return b"m" + struct.pack("<I", len(v)) + b"".join(bytes([len(k)]) + k.encode() + wire(x) for k, x in v.items())


def post(path, body=b""):
    req = urllib.request.Request(BASE + path + ("&" if "?" in path else "?") + "id=424242", data=body, method="POST")
    token = os.environ.get("NEXUS_GPU_TOKEN")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        sys.exit("FALHOU: %s -> %d %s" % (path.split("?")[0], e.code, e.read().decode("utf-8", "replace")))


def check(ok, what):
    if not ok:
        sys.exit("FALHOU: " + what)


def dots(frame, w, h):
    """a cor do ponto de cima a esquerda de cada letra"""
    check(frame[0] == 1, "o primeiro quadro traz a paleta")
    pal, rows, at = frame[1:49], frame[49], 50
    out = [[None] * w for _ in range(h)]
    for _ in range(rows):
        y, x, n = frame[at:at + 3]
        at += 3
        for i in range(n):
            fg, bg = int(chr(frame[at + n + i]), 16), int(chr(frame[at + 2 * n + i]), 16)
            c = fg if (frame[at + i] - 128) & 1 else bg
            out[y][x + i] = tuple(pal[c * 3:c * 3 + 3])
        at += 3 * n
    return out


SHADER = """
@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  var p = array<vec2f, 3>(vec2f(0, 0.9), vec2f(-0.9, -0.9), vec2f(0.9, -0.9));
  return vec4f(p[i], 0, 1);
}
@fragment fn fs() -> @location(0) vec4f { return vec4f(1, 0, 0, 1); }
"""


def batch(key, query, commands):
    raw = post("/gpu/b?k=" + key + "&c=1" + query, wire(commands))
    n = struct.unpack_from("<I", raw)[0]
    head, frame = raw[4:4 + n], raw[4 + n:]
    # cabecalho: {errors, reads}; sem erros, a lista de erros vem vazia
    check(b"errors" + b"a\0\0\0\0" in head, "erros da placa: " + head.decode("utf-8", "replace"))
    return frame


BASE = sys.argv[1].rstrip("/") if len(sys.argv) > 1 else "http://127.0.0.1:8793"
frames = int(sys.argv[2]) if len(sys.argv) > 2 else 1
key, name = post("/gpu/open").decode().split(" ", 1)
print("placa:", name)
draw = ["submit", [[["rp", {"colorAttachments": [{"view": Ref(4), "loadOp": "clear", "storeOp": "store",
                                                   "clearValue": [0, 0, 1, 1]}]},
                    [["pipeline", Ref(3)], ["draw", 3]]]]]]
start = time.time()
frame = batch(key, "&s=20x10&f=1", [
    ["canvas", 1, 640, 480, "bgra8unorm"],
    ["shader", 2, SHADER],
    ["rpipe", 3, {"layout": "auto", "vertex": {"module": Ref(2)},
                  "fragment": {"module": Ref(2), "targets": [{"format": "bgra8unorm"}]}}],
    ["view", 4, Ref(1), None],
    draw])
d = dots(frame, 20, 10)
middle, corner = d[6][10], d[0][0]
check(middle[0] > 200 and middle[2] < 60, "o meio devia ser vermelho: %s" % (middle,))
check(corner[2] > 200 and corner[0] < 60, "o canto devia ser azul: %s" % (corner,))
print("quadro certo em %.0f ms (meio %s, canto %s)" % ((time.time() - start) * 1000, middle, corner))
if frames > 1:
    start = time.time()
    for _ in range(frames):
        batch(key, "&s=104x52&f=1", [draw])
    print("%d quadros: %.1f ms cada" % (frames, (time.time() - start) / frames * 1000))
if os.environ.get("SMOKE_HOLD"):
    time.sleep(float(os.environ["SMOKE_HOLD"]))
post("/gpu/close?k=" + key)
print("OK")
