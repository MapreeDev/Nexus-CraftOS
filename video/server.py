"""craft-tv: YouTube -> quadros de blit (16 cores) + DFPWM para o CC: Tweaked.
Aceita apenas IDs do YouTube; nunca baixa endereco escolhido pelo jogador."""
import html, json, os, re, secrets, shutil, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image

FPS, SECS, GROUP = 20, 2, 10          # quadros/s, segundos por pedaco, quadros por paleta
AUDIO = 6000 * SECS                   # DFPWM a 48 kHz = 6000 bytes/s
AHEAD, MAX_SESSIONS, IDLE = 5, 4, 60
ID = re.compile(r"^[\w-]{11}$")
def ffmpeg():
    if shutil.which("ffmpeg"): return "ffmpeg"
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()
FF = ffmpeg()
YTDLP = [sys.executable, "-m", "yt_dlp", "--no-warnings", "--js-runtimes", "deno", "--js-runtimes", "node", "--no-playlist"]
BLOQUEIO = "O YouTube pediu confirmação de que não é um robô. Tente de novo mais tarde."
def ytdlp(*a, timeout=40):
    for resta in (1, 0):          # no máximo uma nova tentativa simples
        r = subprocess.run([*YTDLP, *a], capture_output=True, text=True, timeout=timeout)
        if not (r.returncode and r.stdout.strip() in ("", "null")): return r.stdout
        erro = (r.stderr.strip().splitlines() or ["falha no yt-dlp"])[-1]
        if "not a bot" in erro: raise RuntimeError(BLOQUEIO)
        if not resta: raise RuntimeError("O YouTube falhou: " + erro[:180])
        time.sleep(1)

# filmes abertos da Blender (CC BY), direto do site oficial: tocam mesmo com o YouTube recusando
B = "https://download.blender.org/"
LIVRES = {
    "R6MlUcmOul8": ("Tears of Steel", 734, B + "demo/movies/ToS/tears_of_steel_720p.mov"),
    "TLkA0RELQ1g": ("Elephants Dream", 654, B + "ED/ED_1024.avi"),
    "eRsGyueVLvQ": ("Sintel (trailer)", 52, B + "durian/trailer/sintel_trailer-480p.mp4"),
}
videos = {}                       # id -> (vale até, info); avançar/voltar não repete a extração
def extract(vid):
    if vid in LIVRES: return dict(zip(("title", "duration", "url"), LIVRES[vid]))
    if vid in videos and time.time() < videos[vid][0]: return videos[vid][1]
    info = json.loads(ytdlp("-J", "-f", "bv*[height<=360]+ba/b[height<=360]/wv*+ba/w", "https://www.youtube.com/watch?v=" + vid))
    fim = [int(m[1]) for x in info.get("requested_formats") or [info] if (m := re.search(r"[?&/]expire[=/](\d+)", x.get("url", "")))]
    if len(videos) > 50: videos.clear()
    videos[vid] = (min(fim, default=time.time() + 600) - 300, info)
    return info

# ---------- quadros ----------
BAYER = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) - 7.5) * .56
HEX = np.frombuffer(b"0123456789abcdef", np.uint8)
W3 = np.array([3, 6, 1], np.float32)
PAIRS = np.array([(i, j) for i in range(4) for j in range(i + 1, 4)])
def encode(frames, w, h):
    """frames: (n, h*3, w*2, 3) uint8 -> paleta + n x h x (texto, frente, fundo)"""
    sample = frames[:: max(1, len(frames) // 3), ::2, ::2].reshape(-1, 3)
    sample = sample[:: max(1, len(sample) // 16000)][None]   # telas grandes: a paleta não precisa de tudo
    pal = np.array(Image.fromarray(sample).quantize(16, kmeans=3).getpalette()[:48], np.float32)
    pal = np.pad(pal, (0, 48 - len(pal))).reshape(16, 3)
    pal = pal[np.argsort(-(pal @ np.array([.3, .59, .11])))]      # 0 = mais clara, f = mais escura
    n = len(frames)
    f = np.clip(frames + np.tile(BAYER, (h * 3 // 4 + 1, w * 2 // 4 + 1))[: h * 3, : w * 2, None], 0, 255).astype(np.float32)
    cell = f.reshape(n, h, 3, w, 2, 3).swapaxes(2, 3).reshape(-1, 6, 3)
    # distância de cada um dos 6 pontos da célula às 16 cores
    d = ((cell * cell * W3).sum(-1, keepdims=True) - 2 * (cell * W3) @ pal.T + (pal * pal * W3).sum(-1)).astype(np.float32)
    # as 4 cores mais promissoras da célula, e delas o par com menor erro
    votes = (d.argmin(-1)[..., None] == np.arange(16)).sum(1) * 1e6 - d.sum(1) / 6
    best = np.argpartition(-votes, 4, -1)[:, :4]
    db = np.take_along_axis(d, best[:, None], 2)
    pair = PAIRS[np.stack([np.minimum(db[..., i], db[..., j]).sum(1) for i, j in PAIRS], -1).argmin(-1)]
    a, b = np.take_along_axis(best, pair, 1).T
    r = np.arange(len(cell))
    on = d[r, :, b] < d[r, :, a]
    flip = on[:, 5]                                                # o 6o ponto só existe invertendo
    text = 128 + ((on ^ flip[:, None])[:, :5] * np.array([1, 2, 4, 8, 16])).sum(-1)
    out = np.stack([text.astype(np.uint8), HEX[np.where(flip, a, b)], HEX[np.where(flip, b, a)]], 1)
    return pal.astype(np.uint8).tobytes() + out.reshape(n, h, w, 3).swapaxes(2, 3).tobytes()

# ---------- sessoes ----------
sessions, lock = {}, threading.Lock()
class Session:
    def __init__(self, vid, sizes, start):
        self.vid, self.sizes, self.used, self.dead, self.end, self.err = vid, sizes, time.time(), False, None, None
        info = extract(vid)
        self.title, self.duration = info.get("title") or vid, int(info.get("duration") or 0)
        fm = info.get("requested_formats") or [info]
        self.chunks, self.cv, self.wanted = {}, threading.Condition(), 0
        args = [FF, "-v", "error", "-nostdin"]
        for x in fm:
            args += ["-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"]
            ua = (x.get("http_headers") or {}).get("User-Agent")
            if ua: args += ["-user_agent", ua]
            args += ["-ss", str(start), "-i", x["url"]]
        n = len(sizes)
        graph = f"[0:v]fps={FPS},split={n}" + "".join(f"[a{i}]" for i in range(n))
        for i, (w, h) in enumerate(sizes):
            graph += f";[a{i}]scale={w*2}:{h*3}:force_original_aspect_ratio=decrease:flags=area,pad={w*2}:{h*3}:(ow-iw)/2:(oh-ih)/2,setsar=1[v{i}]"
        args += ["-filter_complex", graph]
        self.pipes, wr = [], []
        for i in range(n):
            r, w_ = os.pipe(); self.pipes.append(os.fdopen(r, "rb")); wr.append(w_)
            args += ["-map", f"[v{i}]", "-f", "rawvideo", "-pix_fmt", "rgb24", f"pipe:{w_}"]
        r, w_ = os.pipe(); self.apipe = os.fdopen(r, "rb"); wr.append(w_)
        args += ["-map", f"{len(fm)-1}:a:0?", "-ac", "1", "-ar", "48000", "-c:a", "dfpwm", "-f", "dfpwm", f"pipe:{w_}"]
        self.p = subprocess.Popen(args, pass_fds=wr, stderr=subprocess.PIPE)
        for x in wr: os.close(x)
        # um leitor por cano, senao o ffmpeg trava esperando
        self.raw = [[] for _ in range(n + 1)]
        self.done = [False] * (n + 1)
        for i in range(n): threading.Thread(target=self.read, args=(i, self.pipes[i], sizes[i][0] * 2 * sizes[i][1] * 3 * 3 * FPS * SECS), daemon=True).start()
        threading.Thread(target=self.read, args=(n, self.apipe, AUDIO), daemon=True).start()
        threading.Thread(target=self.work, daemon=True).start()
    def read(self, i, pipe, size):
        while not self.dead:
            with self.cv:
                while len(self.raw[i]) >= 3 and not self.dead: self.cv.wait(1)
            d = pipe.read(size)
            with self.cv:
                if d: self.raw[i].append(d)
                if len(d) < size: self.done[i] = True
                self.cv.notify_all()
                if len(d) < size: return
    def work(self):
        k, n = 0, len(self.sizes)
        while not self.dead:
            with self.cv:
                while not self.dead and not (k < self.wanted + AHEAD and all(self.raw[i] or self.done[i] for i in range(n + 1))): self.cv.wait(1)
                if self.dead: return
                if not self.raw[0]:
                    self.end = k
                    if k == 0:
                        videos.pop(self.vid, None)          # URL pode ter morrido: extrai de novo na próxima
                        self.err = (self.p.stderr.read() or b"").decode(errors="replace").strip()[-200:] or "vídeo sem dados"
                    self.cv.notify_all(); return
                got = [r.pop(0) if r else b"" for r in self.raw]
                self.cv.notify_all()
            blocks, count = [], None
            for (w, h), d in zip(self.sizes, got):
                fb = w * 2 * h * 3 * 3
                m = len(d) // fb if count is None else min(count, len(d) // fb)
                count = m
                fr = np.frombuffer(d[: m * fb], np.uint8).reshape(m, h * 3, w * 2, 3)
                blocks.append(b"".join(encode(fr[g:g + GROUP], w, h) for g in range(0, m, GROUP)))
            head = f"{count} {FPS} {GROUP} {len(got[-1])} {' '.join(str(len(b)) for b in blocks)}\n".encode()
            with self.cv:
                self.chunks[k] = head + got[-1] + b"".join(blocks)
                for o in [o for o in self.chunks if o < self.wanted - AHEAD]: del self.chunks[o]
                self.cv.notify_all()
            k += 1
    def get(self, k):
        self.used = time.time()
        with self.cv:
            self.wanted = max(self.wanted, k)
            self.cv.notify_all()
            t = time.time() + 20
            while k not in self.chunks and self.end is None and not self.dead and time.time() < t: self.cv.wait(1)
            return self.chunks.get(k)
    def close(self):
        self.dead = True
        try: self.p.kill(); self.p.wait(5)
        except Exception: pass
        with self.cv: self.cv.notify_all()
def reap():
    while True:
        time.sleep(10)
        with lock: old = [k for k, s in sessions.items() if time.time() - s.used > IDLE]; dead = [sessions.pop(k) for k in old]
        for s in dead: s.close()

# ---------- paginas ----------
CSS = """body{margin:0;background:#0f0f0f;color:#f1f1f1}a{color:#f1f1f1;display:block}.t{background:#212121;padding:8px 16px;display:flex;gap:16px;align-items:center}
.t b{color:#ff0033}.t .s{background:#3d3d3d;padding:0 16px;flex:1}.g{display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:16px;padding:16px}
img{width:100%;aspect-ratio:4/3;object-fit:cover}.c{color:#aaaaaa}h3{margin:16px 16px 0;color:#ff0033}"""
cache = {}
def search(q, n=12):
    if q in cache and time.time() - cache[q][0] < 900: return cache[q][1]
    out = []
    for line in ytdlp("--flat-playlist", "-O", "%(.{id,title,duration_string,channel})j", f"ytsearch{n}:{q}").splitlines():
        try: x = json.loads(line)
        except ValueError: continue
        if ID.match(x.get("id") or ""): out.append(x)
    if len(cache) > 100: cache.clear()
    cache[q] = (time.time(), out)
    return out
def page(title, sections):
    e = lambda s: html.escape(str(s or ""))
    b = f'<!doctype html><title>{e(title)}</title><style>{CSS}</style><div class=t><a href="https://www.youtube.com/"><b>YouTube</b></a><a class=s href="browser:edit:yt ">Buscar vídeo...</a></div>'
    for name, items in sections:
        if name: b += f"<h3>{e(name)}</h3>"
        b += "<div class=g>" + "".join(
            f'<a href="https://www.youtube.com/watch?v={x["id"]}"><img src="https://i.ytimg.com/vi/{x["id"]}/mqdefault.jpg" alt="">'
            f'<div>{e(x.get("title"))}</div><div class=c>{e(x.get("channel"))} {e(x.get("duration_string"))}</div></a>' for x in items) + "</div>"
        if not items: b += "<p>Nada encontrado</p>"
    return b.encode()

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def send(self, code, body, kind="text/plain; charset=utf-8"):
        self.send_response(code); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        u = urlparse(self.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}
        try:
            if u.path == "/ok": return self.send(200, b"ok")
            if u.path == "/home":
                names = [("Minecraft", "minecraft brasil"), ("Música", "musicas mais tocadas clipe oficial"), ("Games", "gameplay brasil")]
                livres = [{"id": k, "title": t, "duration_string": f"{d // 60}:{d % 60:02}", "channel": "Blender"} for k, (t, d, _) in LIVRES.items()]
                return self.send(200, page("YouTube", [("Filmes livres", livres)] + list(zip([n for n, _ in names], ThreadPoolExecutor(3).map(lambda x: search(x[1], 6), names)))), "text/html; charset=utf-8")
            if u.path == "/search":
                s = q.get("q", "")[:100].strip()
                return self.send(200, page(s + " - YouTube", [(None, search(s) if s else [])]), "text/html; charset=utf-8")
            if u.path == "/open":
                vid = q.get("v", "")
                sizes = [tuple(map(int, s.split("x"))) for s in q.get("s", "").split(",") if re.fullmatch(r"\d{1,3}x\d{1,3}", s)][:3]
                if not ID.match(vid) or not sizes or any(not (8 <= w <= 164 and 3 <= h <= 81) for w, h in sizes): return self.send(400, "pedido inválido".encode())
                s = Session(vid, sizes, max(0, min(86400, int(float(q.get("t", 0))))))
                sid = secrets.token_hex(6)
                with lock:
                    sessions[sid] = s
                    drop = [sessions.pop(k) for k in sorted(sessions, key=lambda k: sessions[k].used)[: max(0, len(sessions) - MAX_SESSIONS)]]
                for x in drop: x.close()
                return self.send(200, f"{sid} {s.duration} {SECS}\n{s.title}".encode())
            m = re.fullmatch(r"/(c|close)/([0-9a-f]{12})(?:/(\d{1,6}))?", u.path)
            if m and m[2] in sessions:
                s = sessions[m[2]]
                if m[1] == "close":
                    with lock: sessions.pop(m[2], None)
                    s.close(); return self.send(200, b"ok")
                d = s.get(int(m[3] or 0))
                if d: return self.send(200, d, "application/octet-stream")
                return self.send(410 if s.end is not None and not s.err else 502, (s.err or "fim").encode())
            self.send(404, b"nada aqui")
        except (BrokenPipeError, ConnectionResetError): pass
        except Exception as ex: self.send(502, str(ex)[:200].encode())
if __name__ == "__main__":
    threading.Thread(target=reap, daemon=True).start()
    ThreadingHTTPServer(("0.0.0.0", int(os.environ.get("PORT", 8791))), H).serve_forever()
