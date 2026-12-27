package dev.mapree.nexusrelay;

import java.io.*;
import java.net.*;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.BiConsumer;
import java.util.function.BooleanSupplier;

/** relay/test.sh ; so loopback e um cloudflared falso, nada vai para a internet */
public final class TunnelTest {
    static final List<String> LOG = new CopyOnWriteArrayList<>();
    static Path dir;

    public static void main(String[] args) throws Exception {
        dir = Files.createTempDirectory("tunneltest");
        config();
        refusals();
        quick();
        limits();
        ceilings();
        disappear();
        fixed();
        mod();
        lua();
        System.out.println("tunel OK");
        System.exit(0); // o Relay.serve do teste da ponta a ponta usa threads que nao sao daemon
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    static void await(BooleanSupplier ok, String what) throws Exception {
        for (int i = 0; i < 200 && !ok.getAsBoolean(); i++) Thread.sleep(25);
        check(ok.getAsBoolean(), what);
    }

    // imprime a saida no formato real do cloudflared e anota argumentos e ambiente
    static Path fake(String name, String after) throws IOException {
        Path f = dir.resolve(name);
        Files.writeString(f, """
                #!/bin/sh
                printf '%%s\\n' "$@" > '%1$s.args'
                env > '%1$s.env'
                echo $$ > '%1$s.pid'
                echo '2026-01-01T00:00:00Z INF Thank you for trying Cloudflare Tunnel (https://www.cloudflare.com/website-terms/)' >&2
                echo '2026-01-01T00:00:00Z INF Requesting new quick Tunnel on trycloudflare.com...' >&2
                echo '2026-01-01T00:00:01Z INF +--------------------------------------------------------------------------------------------+' >&2
                echo '2026-01-01T00:00:01Z INF |  Your quick Tunnel has been created! Visit it at (it may take some time to be reachable):  |' >&2
                echo '2026-01-01T00:00:01Z INF |  https://falso-nome-%2$s.trycloudflare.com                                                    |' >&2
                echo '2026-01-01T00:00:01Z INF +--------------------------------------------------------------------------------------------+' >&2
                %3$s
                """.formatted(f, name, after));
        f.toFile().setExecutable(true);
        return f;
    }

    static TunnelConfig config(Path cloudflared, String url) {
        return new TunnelConfig(true, cloudflared == null ? "" : cloudflared.toString(), url, 0, 2, 3, 1000, 1000);
    }

    static Tunnels tunnels(TunnelConfig c, long request, long idle, long poll) {
        return new Tunnels(c, LOG::add, request, idle, poll);
    }

    static String text(Reply r) {
        return new String(r.body(), StandardCharsets.UTF_8);
    }

    static Reply call(Tunnels t, long computer, String target, String body) throws Exception {
        return t.handle(computer, target, body.getBytes(StandardCharsets.UTF_8)).get(10, TimeUnit.SECONDS);
    }

    /** abre e devolve {chave, url} */
    static String[] open(Tunnels t, long computer) throws Exception {
        var r = call(t, computer, "/tunnel/open?p=3000", "");
        check(r.status() == 200, "open " + r.status() + " " + text(r));
        return text(r).split(" ");
    }

    static int port(Path fake) throws IOException {
        var args = Files.readAllLines(Path.of(fake + ".args"));
        var url = args.get(args.indexOf("--url") + 1);
        check(url.startsWith("http://127.0.0.1:"), "destino " + url);
        return Integer.parseInt(url.substring(url.lastIndexOf(':') + 1));
    }

    static boolean alive(Path fake) {
        try {
            long pid = Long.parseLong(Files.readString(Path.of(fake + ".pid")).strip());
            return ProcessHandle.of(pid).map(ProcessHandle::isAlive).orElse(false);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    static String http(int port, String raw) throws IOException {
        try (var s = new Socket("127.0.0.1", port)) {
            s.setSoTimeout(10_000);
            s.getOutputStream().write(raw.getBytes(StandardCharsets.ISO_8859_1));
            s.getOutputStream().flush();
            return new String(s.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1);
        }
    }

    static CompletableFuture<String> send(int port, String raw) {
        var f = new CompletableFuture<String>();
        Thread.ofVirtual().start(() -> {
            try {
                f.complete(http(port, raw));
            } catch (IOException e) {
                f.completeExceptionally(e);
            }
        });
        return f;
    }

    static String get(String path, String... headers) {
        var b = new StringBuilder("GET " + path + " HTTP/1.1\r\nHost: x.test\r\nConnection: close\r\n");
        for (var h : headers) b.append(h).append("\r\n");
        return b.append("\r\n").toString();
    }

    static int status(String response) {
        return Integer.parseInt(response.substring(9, 12));
    }

    record Asked(String rid, String method, String path, Map<String, String> headers, String body) {}

    static Asked next(Tunnels t, long computer, String key) throws Exception {
        var r = call(t, computer, "/tunnel/next?k=" + key, "");
        check(r.status() == 200, "next " + r.status() + " " + text(r));
        var s = new String(r.body(), StandardCharsets.ISO_8859_1);
        int end = s.indexOf("\n\n");
        var lines = s.substring(0, end).split("\n");
        Map<String, String> headers = new HashMap<>();
        for (int i = 3; i < lines.length; i++) {
            int c = lines[i].indexOf(": ");
            headers.put(lines[i].substring(0, c), lines[i].substring(c + 2));
        }
        return new Asked(lines[0], lines[1], lines[2], headers, s.substring(end + 2));
    }

    static int reply(Tunnels t, long computer, String key, String rid, int status, String headers, String body) throws Exception {
        return call(t, computer, "/tunnel/reply?k=" + key + "&r=" + rid + "&s=" + status, headers + "\n" + body).status();
    }

    static void config() throws IOException {
        var off = TunnelConfig.load(dir.resolve("nao-existe.properties"));
        check(!off.enabled(), "sem arquivo tem de vir desligado");
        var f = dir.resolve("c.properties");
        Files.writeString(f, "tunnel.enabled=true\ntunnel.cloudflared=/opt/cf\ntunnel.total=3\ntunnel.max-body=10\n");
        var c = TunnelConfig.load(f);
        check(c.enabled() && c.cloudflared().equals("/opt/cf") && c.total() == 3 && c.maxBody() == 10 && c.url().isEmpty()
                && c.perComputer() == 2 && c.rps() == 20 && c.port() == 8792, c.toString());
        Files.writeString(f, "tunnel.enabled=sim\n");
        check(!TunnelConfig.load(f).enabled(), "so 'true' liga");
    }

    static void refusals() throws Exception {
        try (var t = new Tunnels(TunnelConfig.load(dir.resolve("nao-existe")), LOG::add)) {
            var r = call(t, 1, "/tunnel/open?p=3000", "");
            check(r.status() == 403 && text(r).contains("off on the server"), text(r));
        }
        for (var path : new Path[] {null, dir.resolve("sumiu")}) {
            try (var t = tunnels(config(path, ""), 2000, 60_000, 200)) {
                var r = call(t, 1, "/tunnel/open?p=3000", "");
                check(r.status() == 502 && text(r).contains("cloudflared") && !text(r).contains("\n"), r.status() + " " + text(r));
            }
        }
        try (var t = tunnels(config(fake("mudo", "echo 'falhou' >&2; exit 1"), ""), 2000, 60_000, 200)) {
            check(call(t, 1, "/tunnel/open?p=0", "").status() == 400, "porta 0");
            check(call(t, 1, "/tunnel/open?p=1;rm", "").status() == 400, "porta que nao e numero");
            check(call(t, 1, "/nada", "").status() == 404, "404");
        }
        var quebrado = dir.resolve("quebrado");
        Files.writeString(quebrado, "#!/bin/sh\necho 'failed to request quick Tunnel: Post \"https://api.trycloudflare.com/tunnel\"' >&2\nexit 1\n");
        quebrado.toFile().setExecutable(true);
        try (var t = tunnels(config(quebrado, ""), 2000, 60_000, 200)) {
            var r = call(t, 1, "/tunnel/open?p=3000", "");
            check(r.status() == 502 && text(r).contains("cloudflared"), "cloudflared que falha: " + text(r));
            check(LOG.stream().anyMatch(l -> l.contains("failed to request quick Tunnel")), "o motivo do cloudflared nao foi para o log");
        }
    }

    static void quick() throws Exception {
        var cf = fake("um", "exec sleep 60");
        try (var t = tunnels(config(cf, ""), 3000, 60_000, 200)) {
            var tun = open(t, 7);
            check(tun[1].equals("https://falso-nome-um.trycloudflare.com"), tun[1]);
            check(tun[0].matches("[0-9a-f]{32}"), "chave " + tun[0]);
            int port = port(cf);
            var args = Files.readAllLines(Path.of(cf + ".args"));
            check(args.size() == 6 && args.get(0).equals("tunnel") && args.get(1).equals("--config")
                    && args.get(3).equals("--no-autoupdate") && args.get(4).equals("--url")
                    && args.get(5).equals("http://127.0.0.1:" + port) && port != 3000, "argumentos " + args);
            // o config.yml do dono (com outras rotas) nao pode valer aqui
            check(Files.readString(Path.of(args.get(2))).equals("no-autoupdate: true\n"), "config proprio");
            check(!Files.readString(Path.of(cf + ".env")).contains("\nTUNNEL_"), "variaveis TUNNEL_ vazaram");

            check(call(t, 7, "/tunnel/next?k=" + tun[0], "").status() == 204, "sem pedido: 204");
            var out = send(port, get("/a%20b?x=1&y=2", "X-Um: 1", "Cookie: a=1", "Cookie: b=2", "Keep-Alive: 5", "X-Some: s",
                    "Connection: X-Some", "Proxy-Authorization: z", "TE: trailers", "Upgrade: websocket"));
            var a = next(t, 7, tun[0]);
            check(a.method().equals("GET") && a.path().equals("/a%20b?x=1&y=2"), a.toString());
            check(a.headers().get("x-um").equals("1") && a.headers().get("cookie").equals("a=1; b=2") && a.headers().get("host").equals("x.test"), a.toString());
            for (var h : List.of("connection", "keep-alive", "x-some", "proxy-authorization", "te", "upgrade")) {
                check(!a.headers().containsKey(h), "passou cabecalho " + h);
            }
            check(reply(t, 7, tun[0], a.rid(), 201, "content-type: text/x\nset-cookie: a=1\nset-cookie: b=2\ntransfer-encoding: gzip\ncontent-length: 1\nconnection: upgrade\n", "ol\u00e1") == 200, "reply");
            var res = out.get(5, TimeUnit.SECONDS);
            var low = res.toLowerCase();
            check(status(res) == 201 && low.contains("content-type: text/x\r\n") && low.contains("set-cookie: a=1") && low.contains("set-cookie: b=2"), res);
            check(!low.contains("transfer-encoding") && !low.contains("upgrade") && low.contains("content-length: 4\r\n") && res.endsWith("ol\u00c3\u00a1"), res);
            check(reply(t, 7, tun[0], a.rid(), 200, "", "de novo") == 404, "so uma resposta por pedido");

            // injecao de CR/LF e status invalido: nada do computador chega a quem pediu
            for (var bad : new String[] {"x: a\rSet-Cookie: roubo\n", "x y: 1\n", "sem-dois-pontos\n"}) {
                var f = send(port, get("/"));
                check(reply(t, 7, tun[0], next(t, 7, tun[0]).rid(), 200, bad, "segredo") == 400, "recusa " + bad);
                var r = f.get(5, TimeUnit.SECONDS);
                check(status(r) == 502 && !r.contains("roubo") && !r.contains("segredo"), r);
            }
            var f = send(port, get("/"));
            check(reply(t, 7, tun[0], next(t, 7, tun[0]).rid(), 101, "", "") == 400, "101");
            check(status(f.get(5, TimeUnit.SECONDS)) == 502, "status 101 vira 502");

            // muitos ao mesmo tempo, respondidos fora de ordem
            Map<Integer, CompletableFuture<String>> many = new HashMap<>();
            for (int i = 0; i < 10; i++) many.put(i, send(port, get("/n" + i)));
            List<Asked> asked = new ArrayList<>();
            for (int i = 0; i < 10; i++) asked.add(next(t, 7, tun[0]));
            Collections.reverse(asked);
            for (var q : asked) reply(t, 7, tun[0], q.rid(), 200, "", "eco " + q.path());
            for (var e : many.entrySet()) check(e.getValue().get(5, TimeUnit.SECONDS).endsWith("eco /n" + e.getKey()), "trocou resposta " + e.getKey());

            // corpo em pedacos
            var up = send(port, "POST /up HTTP/1.1\r\nHost: x\r\nConnection: close\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n4\r\ndefg\r\n0\r\n\r\n");
            var q = next(t, 7, tun[0]);
            check(q.method().equals("POST") && q.body().equals("abcdefg") && !q.headers().containsKey("transfer-encoding"), q.toString());
            reply(t, 7, tun[0], q.rid(), 204, "", "");
            check(status(up.get(5, TimeUnit.SECONDS)) == 204, "204 sem corpo");

            // outro computador, mesmo com a chave, nao recebe nem responde
            var priv = send(port, get("/privado"));
            check(call(t, 8, "/tunnel/next?k=" + tun[0], "").status() == 404, "next de outro computador");
            check(call(t, 8, "/tunnel/close?k=" + tun[0], "").status() == 404, "close de outro computador");
            var p = next(t, 7, tun[0]);
            check(reply(t, 8, tun[0], p.rid(), 200, "", "intruso") == 404, "reply de outro computador");
            reply(t, 7, tun[0], p.rid(), 200, "", "meu");
            check(priv.get(5, TimeUnit.SECONDS).endsWith("meu"), "resposta do dono");

            check(LOG.stream().anyMatch(l -> l.contains("computer 7") && l.contains("opened tunnel") && l.contains(tun[1])), "log de abertura " + LOG);
            check(call(t, 7, "/tunnel/close?k=" + tun[0], "").status() == 200, "close");
            check(LOG.stream().anyMatch(l -> l.contains("computer 7") && l.contains("closed tunnel")), "log de fechamento " + LOG);
            check(LOG.stream().noneMatch(l -> l.contains(tun[0])), "a chave nao vai para o log");
            await(() -> !alive(cf), "cloudflared continuou depois do close");
            check(call(t, 7, "/tunnel/next?k=" + tun[0], "").status() == 404, "tunel fechado");
            try {
                http(port, get("/"));
                check(false, "porta continuou aberta");
            } catch (ConnectException esperado) {
                // porta fechada
            }
        }
    }

    static void limits() throws Exception {
        var cf = fake("dois", "exec sleep 60");
        try (var t = tunnels(config(cf, ""), 700, 60_000, 200)) {
            var tun = open(t, 1);
            int port = port(cf);
            check(status(http(port, "POST / HTTP/1.1\r\nHost: x\r\nConnection: close\r\nContent-Length: 1001\r\n\r\n" + "a".repeat(1001))) == 413, "413 com tamanho");
            check(status(http(port, "POST / HTTP/1.1\r\nHost: x\r\nConnection: close\r\nTransfer-Encoding: chunked\r\n\r\n3e9\r\n" + "a".repeat(1001) + "\r\n0\r\n\r\n")) == 413, "413 em pedacos");
            check(status(http(port, get("/", "X-Big: " + "a".repeat(17_000)))) == 431, "431 tamanho");
            check(status(http(port, get("/", Collections.nCopies(101, "X-N: 1").toArray(String[]::new)))) == 431, "431 quantidade");
            check(call(t, 1, "/tunnel/next?k=" + tun[0], "").status() == 204, "pedido recusado chegou ao computador");

            // resposta grande demais
            var big = send(port, get("/"));
            check(reply(t, 1, tun[0], next(t, 1, tun[0]).rid(), 200, "", "a".repeat(1001)) == 413, "reply grande");
            check(status(big.get(5, TimeUnit.SECONDS)) == 502, "resposta grande vira 502");

            // ninguem responde
            var slow = send(port, get("/"));
            var lost = next(t, 1, tun[0]);
            check(status(slow.get(5, TimeUnit.SECONDS)) == 504, "504");
            check(reply(t, 1, tun[0], lost.rid(), 200, "", "tarde") == 404, "resposta atrasada");
            check(status(http(port, get("/"))) == 504, "504 sem next");
            check(call(t, 1, "/tunnel/next?k=" + tun[0], "").status() == 204, "pedido vencido saiu da fila");

            // pedidos simultaneos
            List<CompletableFuture<String>> all = new ArrayList<>();
            for (int i = 0; i < 20; i++) all.add(send(port, get("/")));
            int busy = 0;
            for (var f : all) if (status(f.get(5, TimeUnit.SECONDS)) == 429) busy++;
            check(busy == 4, "16 simultaneos, o resto 429: " + busy);
        }
        var rate = fake("tres", "exec sleep 60");
        try (var t = tunnels(new TunnelConfig(true, rate.toString(), "", 0, 2, 3, 1000, 3), 100, 60_000, 200)) {
            open(t, 1);
            int port = port(rate), limited = 0;
            for (int i = 0; i < 6; i++) if (status(http(port, get("/"))) == 429) limited++;
            check(limited >= 2 && limited <= 3, "3 por segundo: " + limited);
        }
    }

    static void ceilings() throws Exception {
        var cf = fake("teto", "exec sleep 60");
        try (var t = tunnels(config(cf, ""), 1000, 60_000, 200)) {
            var a = open(t, 1);
            open(t, 1);
            var r = call(t, 1, "/tunnel/open?p=3", "");
            check(r.status() == 429 && text(r).contains("computer"), "teto por computador: " + r.status() + text(r));
            open(t, 2);
            r = call(t, 3, "/tunnel/open?p=3", "");
            check(r.status() == 429 && text(r).contains("server"), "teto total: " + text(r));
            call(t, 1, "/tunnel/close?k=" + a[0], "");
            open(t, 3);
        }
    }

    static void disappear() throws Exception {
        var cf = fake("some", "exec sleep 60");
        var t = tunnels(config(cf, ""), 5000, 60_000, 5000);
        try {
            var tun = open(t, 4);
            int port = port(cf);
            var pending = send(port, get("/"));
            next(t, 4, tun[0]);
            var poll = t.handle(4, "/tunnel/next?k=" + tun[0], new byte[0]);
            t.closeComputer(4); // computador desligado
            check(status(pending.get(3, TimeUnit.SECONDS)) == 502, "pendente vira 502");
            check(poll.get(3, TimeUnit.SECONDS).status() == 410, "next pendente avisa que fechou");
            await(() -> !alive(cf), "cloudflared continuou");
            // desligar enquanto ainda abre tambem encerra
            var opening = t.handle(4, "/tunnel/open?p=1", new byte[0]);
            t.closeComputer(4);
            check(opening.get(5, TimeUnit.SECONDS).status() != 200 || text(opening.get()).isEmpty(), "abriu depois de desligar");
            open(t, 4);
            t.close();
            await(() -> !alive(cf), "cloudflared continuou depois de parar o relay");
        } finally {
            t.close();
        }
        // parou de perguntar: fecha sozinho
        var idle = fake("parado", "exec sleep 60");
        try (var u = tunnels(config(idle, ""), 1000, 400, 100)) {
            var tun = open(u, 5);
            check(call(u, 5, "/tunnel/next?k=" + tun[0], "").status() == 204, "vivo");
            await(() -> !alive(idle), "tunel abandonado continuou");
            check(call(u, 5, "/tunnel/next?k=" + tun[0], "").status() == 404, "fechado");
        }
        // cloudflared morreu: o tunel cai
        var dies = fake("morre", "sleep 1");
        try (var u = tunnels(config(dies, ""), 1000, 60_000, 3000)) {
            var tun = open(u, 6);
            check(call(u, 6, "/tunnel/next?k=" + tun[0], "").status() == 410, "cloudflared morto");
        }
    }

    static void fixed() throws Exception {
        try (var t = tunnels(config(null, "https://tun.example.com/base/"), 2000, 60_000, 200)) {
            check(t.fixedPort() > 0 && t.fixedAddress().getAddress().isLoopbackAddress(), "so loopback");
            // dentro do servidor do jogo, nada nosso pode impedir o processo de sair
            check(Thread.getAllStackTraces().keySet().stream().noneMatch(x -> x.getName().startsWith("HTTP-Dispatcher") && !x.isDaemon()),
                    "a porta do tunel segura o processo");
            var a = open(t, 1);
            var b = open(t, 2);
            check(a[1].matches("https://tun\\.example\\.com/base/[0-9a-f]{12}") && !a[1].equals(b[1]), a[1] + " " + b[1]);
            var name = a[1].substring(a[1].lastIndexOf('/') + 1);
            check(!a[0].contains(name), "chave diferente do nome publico");
            var out = send(t.fixedPort(), get("/base/" + name + "/x/y?z=1"));
            var q = next(t, 1, a[0]);
            check(q.path().equals("/x/y?z=1"), q.path());
            check(call(t, 2, "/tunnel/next?k=" + b[0], "").status() == 204, "o pedido foi para o outro");
            reply(t, 1, a[0], q.rid(), 200, "", "a");
            check(out.get(5, TimeUnit.SECONDS).endsWith("a"), "resposta");
            var root = send(t.fixedPort(), get("/base/" + name + "?k=1"));
            q = next(t, 1, a[0]);
            check(q.path().equals("/?k=1"), q.path());
            reply(t, 1, a[0], q.rid(), 200, "", "");
            root.get(5, TimeUnit.SECONDS);
            // nada do relay nem de nome errado: so o computador dono do nome
            for (var p : new String[] {"/", "/ok", "/tunnel/open?p=1", "/base/000000000000/", "/base/" + name + "x"}) {
                check(status(http(t.fixedPort(), get(p))) == 502, "esperava 502 em " + p);
            }
            call(t, 1, "/tunnel/close?k=" + a[0], "");
            check(status(http(t.fixedPort(), get("/base/" + name + "/"))) == 502, "computador desligado: 502");
        }
        try (var t = tunnels(config(null, "https://*.example.com"), 2000, 60_000, 200)) {
            var a = open(t, 1);
            var host = a[1].substring("https://".length());
            check(host.matches("[0-9a-f]{12}\\.example\\.com"), host);
            var out = send(t.fixedPort(), "GET /p HTTP/1.1\r\nHost: " + host.toUpperCase() + ":443\r\nConnection: close\r\n\r\n");
            var q = next(t, 1, a[0]);
            check(q.path().equals("/p"), q.path());
            reply(t, 1, a[0], q.rid(), 200, "", "sub");
            check(out.get(5, TimeUnit.SECONDS).endsWith("sub"), "subdominio");
            check(status(http(t.fixedPort(), get("/p"))) == 502, "outro host");
        }
    }

    /** o global nexus_tunnel do mod: mesmo protocolo, computador identificado pelo CC */
    static void mod() throws Exception {
        List<Object[]> events = new CopyOnWriteArrayList<>();
        BiConsumer<String, Object[]> queue = (name, args) -> {
            check(name.equals("nexus_tunnel_response"), "evento " + name);
            events.add(args);
        };
        var cf = fake("mod", "exec sleep 60");
        try (var t = tunnels(config(cf, ""), 2000, 60_000, 200)) {
            var api = ChannelApi.tunnel(() -> 9, queue, t);
            check(api.getNames()[0].equals("nexus_tunnel"), "nome do global");
            long id = api.send("/tunnel/open?p=80&id=1", null);
            await(() -> !events.isEmpty(), "sem evento");
            var e = events.get(0);
            check((long) e[0] == id && (int) e[1] == 200, "evento " + Arrays.toString(e));
            var tun = StandardCharsets.UTF_8.decode((ByteBuffer) e[2]).toString().split(" ");
            check(LOG.stream().anyMatch(l -> l.contains("computer 9") && l.contains("opened tunnel")), "id vem do CC, nao do pedido");
            var out = send(port(cf), get("/m"));
            api.send("/tunnel/next?k=" + tun[0], null);
            await(() -> events.size() == 2, "sem pedido");
            var s = StandardCharsets.UTF_8.decode((ByteBuffer) events.get(1)[2]).toString();
            var rid = s.substring(0, s.indexOf('\n'));
            api.send("/tunnel/reply?k=" + tun[0] + "&r=" + rid + "&s=200", ByteBuffer.wrap("\nvia mod".getBytes(StandardCharsets.UTF_8)));
            check(out.get(5, TimeUnit.SECONDS).endsWith("via mod"), "resposta pelo mod");
            api.shutdown();
            await(() -> !alive(cf), "desligar o computador nao encerrou o cloudflared");
        }
    }

    /** ponta a ponta: src/nexus/tunnel.lua no simulador <-> relay por HTTP <-> este cliente */
    static void lua() throws Exception {
        try (var t = tunnels(config(null, "https://tun.example.com"), 5000, 60_000, 1000)) {
            var relay = new Relay().serve(new InetSocketAddress("127.0.0.1", 0));
            relay.createContext("/tunnel/", t::control);
            var p = new ProcessBuilder("luajit", "test/tunnel_e2e.lua", "http://127.0.0.1:" + relay.getAddress().getPort())
                    .directory(new File("..")).redirectError(ProcessBuilder.Redirect.INHERIT).start();
            try (var lines = p.inputReader(StandardCharsets.ISO_8859_1)) {
                var line = lines.readLine();
                check(line != null && line.startsWith("URL https://tun.example.com/"), "lua: " + line);
                var base = "/" + line.substring(line.lastIndexOf('/') + 1);
                var a = send(t.fixedPort(), get(base + "/eco?n=1", "X-Nome: ze"));
                var b = send(t.fixedPort(), "POST " + base + "/eco HTTP/1.1\r\nHost: x\r\nConnection: close\r\nContent-Length: 6\r\n\r\n\0\n\n\u00ff\r\n");
                var one = a.get(10, TimeUnit.SECONDS);
                check(status(one) == 201 && one.contains("GET /eco?n=1 ze ") && one.toLowerCase().contains("x-lua: sim"), one);
                var two = b.get(10, TimeUnit.SECONDS);
                check(status(two) == 201 && two.endsWith("POST /eco nil \0\n\n\u00ff\r\n"), "binario: " + two);
                check(status(http(t.fixedPort(), get(base + "/erro"))) == 500, "erro no onRequest vira 500");
                var fim = http(t.fixedPort(), get(base + "/fim"));
                check(fim.endsWith("tchau"), "close depois de responder: " + fim);
                check("OK".equals(lines.readLine()), "o simulador nao terminou bem");
            } finally {
                check(p.waitFor(10, TimeUnit.SECONDS), "lua nao saiu");
                p.destroy();
                relay.stop(0);
            }
            check(status(http(t.fixedPort(), get("/qualquer"))) == 502, "fechado");
        }
    }
}
