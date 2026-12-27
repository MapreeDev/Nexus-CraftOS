package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpServer;

import javax.crypto.Cipher;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.io.IOException;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

import static dev.mapree.nexusrelay.RelayTest.*;

/** Enderecos genericos: servidor local de midia + a guarda de rede (so os testes liberam o 127.0.0.1). */
final class WebTest {
    static final int W = RelayTest.W, H = RelayTest.H;

    /** servidor de midia: arquivos em memoria, com Range; redirecionamentos; o que foi pedido */
    static final class Site implements AutoCloseable {
        final Map<String, byte[]> files = new ConcurrentHashMap<>();
        final Map<String, String> moved = new ConcurrentHashMap<>();
        final List<String> log = Collections.synchronizedList(new ArrayList<>());
        boolean ranges = true;
        private final HttpServer server;

        Site() throws IOException {
            server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/", x -> {
                try (x) {
                    var path = x.getRequestURI().getPath();
                    var range = x.getRequestHeaders().getFirst("Range");
                    var referer = x.getRequestHeaders().getFirst("Referer");
                    log.add(path + (range == null ? "" : " " + range) + (referer == null ? "" : " ref=" + referer));
                    if (moved.containsKey(path)) {
                        x.getResponseHeaders().set("Location", moved.get(path));
                        x.sendResponseHeaders(302, -1);
                        return;
                    }
                    byte[] d = files.get(path);
                    if (d == null) {
                        x.sendResponseHeaders(path.equals("/proibido") ? 403 : 404, -1);
                        return;
                    }
                    int from = 0, to = d.length - 1, status = 200;
                    if (ranges && range != null) {
                        from = Integer.parseInt(range.substring(6, range.indexOf('-')));
                        var last = range.substring(range.indexOf('-') + 1);
                        if (!last.isEmpty()) to = Math.min(to, Integer.parseInt(last));
                        status = 206;
                        x.getResponseHeaders().set("Content-Range", "bytes " + from + "-" + to + "/" + d.length);
                    }
                    x.sendResponseHeaders(status, to + 1 - from);
                    x.getResponseBody().write(d, from, to + 1 - from);
                } catch (IOException e) {
                    // o leitor fechou no meio: faz parte
                }
            });
            server.setExecutor(java.util.concurrent.Executors.newFixedThreadPool(8, r -> {
                var t = new Thread(r);
                t.setDaemon(true);
                return t;
            }));
            server.start();
        }

        String url(String path) {
            return "http://media.test:" + server.getAddress().getPort() + path;
        }

        void put(String path, String text) {
            files.put(path, text.getBytes(StandardCharsets.UTF_8));
        }

        @Override
        public void close() {
            server.stop(0);
        }
    }

    // nomes de mentira; libera so o 127.0.0.1 alem dos publicos
    static Net net() {
        return new Net(host -> {
            var names = Map.of("media.test", "127.0.0.1", "interno.test", "10.0.0.1", "meta.test", "169.254.169.254");
            if (host.equals("duplo.test")) return new InetAddress[] {InetAddress.getByName("127.0.0.1"), InetAddress.getByName("192.168.0.1")};
            if (names.containsKey(host)) return new InetAddress[] {InetAddress.getByName(names.get(host))};
            return InetAddress.getAllByName(host);
        }, a -> a.getHostAddress().equals("127.0.0.1") || Net.isPublic(a));
    }

    static void all(Path fix) throws Exception {
        addresses();
        try (var site = new Site()) {
            guard(site);
            var web = fix.resolve("web");
            for (var f : List.of("ts0.ts", "ts1.ts", "init.mp4", "f0.m4s", "f1.m4s", "cenc.mp4")) {
                site.files.put("/" + f, Files.readAllBytes(web.resolve(f)));
            }
            site.files.put("/clip.mp4", Files.readAllBytes(fix.resolve("clip.mp4")));
            mp4(site);
            hls(site);
            live(site);
            dash(site);
            refused(site);
        }
    }

    static void addresses() throws Exception {
        for (var a : List.of("127.0.0.1", "127.8.8.8", "0.0.0.0", "10.1.2.3", "172.16.0.1", "172.31.255.255", "192.168.1.1",
                "169.254.169.254", "100.100.100.200", "100.64.0.1", "192.0.0.192", "198.18.0.1", "224.0.0.1", "255.255.255.255",
                "168.63.129.16", "::1", "::", "fe80::1", "fc00::1", "fd00:ec2::254", "ff02::1", "::ffff:127.0.0.1",
                "::ffff:10.0.0.1", "::127.0.0.1", "64:ff9b::a00:1", "2002:a00:1::", "2001::1", "2001:db8::1", "fec0::1")) {
            check(!Net.isPublic(InetAddress.getByName(a)), "deveria recusar " + a);
        }
        for (var a : List.of("1.1.1.1", "8.8.8.8", "93.184.215.14", "172.32.0.1", "100.128.0.1", "2606:4700::1111", "2a00:1450:4001::1")) {
            check(Net.isPublic(InetAddress.getByName(a)), "deveria aceitar " + a);
        }
    }

    static String refusal(Net net, String url) {
        try (var r = net.get(url, null, 0)) {
            return "status " + r.status();
        } catch (IOException e) {
            return e.getMessage();
        }
    }

    static void guard(Site site) throws Exception {
        var net = net();
        site.put("/oi", "oi");
        try (var r = net.get(site.url("/oi"), null, 0)) { // o nome nao existe de verdade: conectou no IP conferido
            check(r.status() == 200 && new String(r.body().readAllBytes()).equals("oi"), "GET pelo IP conferido");
        }
        check(refusal(new Net(), site.url("/oi").replace("media.test", "127.0.0.1")).contains("privado"), "producao recusa loopback");
        check(refusal(new Net(), "http://localhost/x").contains("privado"), "localhost");
        check(refusal(new Net(), "http://[::1]/x").contains("privado"), "::1");
        check(refusal(net, "http://duplo.test/x").contains("privado"), "um dos enderecos e privado");
        for (var url : List.of("file:///etc/passwd", "ftp://media.test/x", "gopher://media.test/", "http://u:p@media.test/x", "nada")) {
            check(refusal(net, url).contains("n\u00e3o aceito"), "esquema: " + url + " -> " + refusal(net, url));
        }
        site.moved.put("/fora", "http://interno.test/x");
        site.moved.put("/nuvem", "http://meta.test/latest/meta-data/");
        site.moved.put("/arquivo", "file:///etc/passwd");
        site.moved.put("/gira", "/gira");
        site.moved.put("/vai", "/oi");
        check(refusal(net, site.url("/fora")).contains("privado"), "redirecionamento para privado");
        check(refusal(net, site.url("/nuvem")).contains("privado"), "redirecionamento para metadados");
        check(refusal(net, site.url("/arquivo")).contains("n\u00e3o aceito"), "redirecionamento para file");
        check(refusal(net, site.url("/gira")).contains("redirecionamentos"), "laco");
        check(refusal(net, site.url("/vai")).equals("status 200"), "redirecionamento normal");
        check(Net.referer("http://a.com/p/q?x=1#y", URI.create("http://a.com/v.mp4")).equals("http://a.com/p/q?x=1"), "mesma origem");
        check(Net.referer("https://a.com/p/q", URI.create("https://cdn.b.com/v.mp4")).equals("https://a.com/"), "outra origem");
        check(Net.referer("https://a.com/p", URI.create("http://a.com/v.mp4")) == null, "https para http");
        check(Net.referer("", URI.create("http://a.com/v.mp4")) == null, "sem pagina");
    }

    // abre pelo pedido do relay e le todos os pedacos: {duracao, quadros}
    static int[] play(Relay relay, String url, int start) {
        var open = relay.handle("/open?u=" + URLEncoder.encode(url, StandardCharsets.UTF_8) + "&s=" + W + "x" + H + "&t=" + start
                + "&r=" + URLEncoder.encode("http://pagina.test/assistir", StandardCharsets.UTF_8));
        check(open.status() == 200, url + ": " + text(open));
        var head = text(open).split("[ \n]");
        int frames = 0, sound = 0;
        for (int k = 0; ; k++) {
            var r = relay.handle("/c/" + head[0] + "/" + k);
            if (r.status() == 410) break;
            check(r.status() == 200, url + " pedaco " + k + ": " + text(r));
            var h = new String(r.body(), 0, 40, StandardCharsets.UTF_8).split("\n")[0].split(" ");
            frames += Integer.parseInt(h[0]);
            sound += Integer.parseInt(h[3]);
        }
        relay.handle("/close/" + head[0]);
        int secs = Integer.parseInt(head[1]);
        check(Math.abs(sound - (secs - start) * 6000) < 1500, url + " som " + sound);
        return new int[] {secs, frames};
    }

    static void expect(int[] got, int secs, int frames, String what) {
        check(got[0] == secs && Math.abs(got[1] - frames) <= 2, what + ": dura " + got[0] + ", " + got[1] + " quadros");
    }

    static void mp4(Site site) throws Exception {
        var relay = new Relay(net());
        expect(play(relay, site.url("/clip.mp4"), 0), 2, 40, "mp4");
        check(site.log.stream().anyMatch(s -> s.startsWith("/clip.mp4") && s.contains("ref=http://pagina.test/")), "referer " + site.log);
        expect(play(relay, site.url("/clip.mp4"), 1), 2, 20, "mp4 a partir de 1 s");
        int whole = Web.piece;
        Web.piece = 5000;
        site.log.clear();
        expect(play(relay, site.url("/clip.mp4"), 0), 2, 40, "mp4 em pedacos");
        check(site.log.stream().anyMatch(s -> s.contains("bytes=0-4999")) && site.log.stream().anyMatch(s -> s.contains("bytes=5000-9999")), "pedacos " + site.log);
        site.ranges = false;
        expect(play(relay, site.url("/clip.mp4"), 0), 2, 40, "mp4 sem Range");
        Web.piece = whole;
        site.ranges = true;
    }

    static String list(String... lines) {
        return "#EXTM3U\n" + String.join("\n", lines) + "\n";
    }

    static byte[] aes(byte[] data, byte[] key, int sequence) throws Exception {
        var iv = new byte[16];
        iv[15] = (byte) sequence;
        var c = Cipher.getInstance("AES/CBC/PKCS5Padding");
        c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "AES"), new IvParameterSpec(iv));
        return c.doFinal(data);
    }

    static void hls(Site site) throws Exception {
        var relay = new Relay(net());
        var end = "#EXT-X-ENDLIST";
        site.put("/ts.m3u8", list("#EXT-X-TARGETDURATION:2", "#EXTINF:2.0,", "ts0.ts", "#EXTINF:2.0,", "ts1.ts", end));
        expect(play(relay, site.url("/ts.m3u8"), 0), 4, 80, "hls ts");
        site.log.clear();
        expect(play(relay, site.url("/ts.m3u8"), 3), 4, 20, "hls a partir de 3 s");
        // so a sondagem do /open olha o primeiro segmento; o player comeca no segundo
        check(site.log.stream().filter(s -> s.startsWith("/ts0.ts")).count() == 1, "baixou segmento que nao precisava: " + site.log);

        site.put("/f.m3u8", list("#EXT-X-MAP:URI=\"init.mp4\"", "#EXTINF:2.0,", "f0.m4s", "#EXTINF:2.0,", "f1.m4s", end));
        expect(play(relay, site.url("/f.m3u8"), 0), 4, 80, "hls fmp4");
        expect(play(relay, site.url("/f.m3u8"), 2), 4, 40, "hls fmp4 a partir de 2 s");

        site.put("/m/lista.m3u8", list("#EXT-X-STREAM-INF:BANDWIDTH=9000000,RESOLUTION=1920x1080,CODECS=\"avc1.640028,mp4a.40.2\"", "/grande.m3u8",
                "#EXT-X-STREAM-INF:BANDWIDTH=300000,RESOLUTION=426x240,CODECS=\"avc1.4d4015,mp4a.40.2\"", "../ts.m3u8"));
        site.log.clear();
        expect(play(relay, site.url("/m/lista.m3u8"), 0), 4, 80, "hls mestre");
        check(site.log.stream().noneMatch(s -> s.startsWith("/grande")), "escolheu a variante grande");

        var key = "0123456789abcdef".getBytes();
        site.files.put("/chave", key);
        site.files.put("/a0.ts", aes(site.files.get("/ts0.ts"), key, 7));
        site.files.put("/a1.ts", aes(site.files.get("/ts1.ts"), key, 8));
        site.put("/aes.m3u8", list("#EXT-X-MEDIA-SEQUENCE:7", "#EXT-X-KEY:METHOD=AES-128,URI=\"chave\"", "#EXTINF:2.0,", "a0.ts", "#EXTINF:2.0,", "a1.ts", end));
        expect(play(relay, site.url("/aes.m3u8"), 0), 4, 80, "hls aes-128");

        // som em lista propria (EXT-X-MEDIA), como nos sites que separam os idiomas
        site.put("/som.m3u8", list("#EXTINF:2.0,", "ts0.ts?som", "#EXTINF:2.0,", "ts1.ts?som", end));
        site.put("/dois.m3u8", list("#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"a\",NAME=\"pt\",DEFAULT=YES,URI=\"som.m3u8\"",
                "#EXT-X-STREAM-INF:BANDWIDTH=300000,RESOLUTION=426x240,AUDIO=\"a\"", "ts.m3u8"));
        site.log.clear();
        expect(play(relay, site.url("/dois.m3u8"), 0), 4, 80, "hls com som separado");
        check(site.log.stream().anyMatch(s -> s.startsWith("/som.m3u8")), "nao pediu o som: " + site.log);

        // teto de sessoes: a quinta derruba a mais antiga
        var opened = new ArrayList<String>();
        for (int i = 0; i < 5; i++) {
            var r = relay.handle("/open?u=" + URLEncoder.encode(site.url("/ts.m3u8"), StandardCharsets.UTF_8) + "&s=32x10");
            opened.add(text(r).split(" ")[0]);
            Thread.sleep(5);
        }
        check(relay.handle("/c/" + opened.get(0) + "/0").status() == 404, "quinta sessao nao derrubou a primeira");
        for (var sid : opened) relay.handle("/close/" + sid);

        // descontinuidade: o relogio do segundo trecho volta a zero
        site.put("/disc.m3u8", list("#EXTINF:2.0,", "ts0.ts", "#EXT-X-DISCONTINUITY", "#EXTINF:2.0,", "ts0.ts", end));
        expect(play(relay, site.url("/disc.m3u8"), 0), 4, 80, "hls com descontinuidade");
    }

    /** a lista muda enquanto toca: cada lista vem depois de um instante */
    static void publish(Site site, String path, long every, String... versions) {
        site.put(path, versions[0]);
        var t = new Thread(() -> {
            for (int i = 1; i < versions.length; i++) {
                try {
                    Thread.sleep(every);
                } catch (InterruptedException e) {
                    return;
                }
                site.put(path, versions[i]);
            }
        });
        t.setDaemon(true);
        t.start();
    }

    static String live(int sequence, String... more) {
        var lines = new ArrayList<>(List.of("#EXT-X-TARGETDURATION:1", "#EXT-X-MEDIA-SEQUENCE:" + sequence));
        lines.addAll(List.of(more));
        return list(lines.toArray(String[]::new));
    }

    /** abre uma transmissao e le ate o fim: quadros tocados */
    static int watch(Relay relay, String url) {
        var open = relay.handle("/open?u=" + URLEncoder.encode(url, StandardCharsets.UTF_8) + "&s=" + W + "x" + H + "&t=500");
        check(open.status() == 200, url + ": " + text(open));
        var head = text(open).split("\n")[0].split(" ");
        check(head.length == 4 && head[1].equals("0") && head[3].equals("vivo"), "nao marcou ao vivo: " + text(open));
        int frames = 0;
        for (int k = 0; k < 20; k++) {
            var r = relay.handle("/c/" + head[0] + "/" + k);
            if (r.status() == 410) break;
            check(r.status() == 200, url + " pedaco " + k + ": " + text(r));
            frames += Integer.parseInt(new String(r.body(), 0, 8, StandardCharsets.UTF_8).split(" ")[0]);
        }
        relay.handle("/close/" + head[0]);
        return frames;
    }

    static void live(Site site) throws Exception {
        var relay = new Relay(net());
        var seg = "#EXTINF:2.0,";
        var cut = "#EXT-X-DISCONTINUITY";
        var end = "#EXT-X-ENDLIST";
        // seis segmentos na lista: entra na borda (os tres ultimos), sem baixar os anteriores; "t" nao vale
        var six = new String[] {seg, "ts0.ts?0", cut, seg, "ts0.ts?1", cut, seg, "ts0.ts?2", cut, seg, "ts0.ts?3", cut,
                seg, "ts0.ts?4", cut, seg, "ts0.ts?5"};
        var done = Arrays.copyOf(six, six.length + 1);
        done[six.length] = end;
        publish(site, "/borda.m3u8", 2500, live(10, six), live(10, done));
        site.log.clear();
        var got = watch(relay, site.url("/borda.m3u8"));
        check(Math.abs(got - 120) <= 3, "borda: " + got + " quadros");
        // a sondagem le um ou dois; a reproducao, so os tres da borda (os seis seriam 7 ou mais)
        check(site.log.stream().filter(s -> s.startsWith("/ts0.ts")).count() <= 5, "baixou o passado: " + site.log);

        // segmentos novos aparecem enquanto toca; a lista anda (o segmento 0 some)
        publish(site, "/anda.m3u8", 2000, live(0, seg, "ts0.ts", seg, "ts1.ts"),
                live(1, seg, "ts1.ts", cut, seg, "ts0.ts?a"),
                live(2, seg, "ts0.ts?a", seg, "ts1.ts?a", end));
        got = watch(relay, site.url("/anda.m3u8"));
        check(Math.abs(got - 160) <= 4, "lista que anda: " + got + " quadros");

        // ficou para tras (pausa longa, site rapido): continua do que ainda existe
        publish(site, "/atraso.m3u8", 2500, live(5, seg, "ts0.ts", cut, seg, "ts0.ts", cut, seg, "ts0.ts"),
                live(90, cut, seg, "ts1.ts", end));
        got = watch(relay, site.url("/atraso.m3u8"));
        check(Math.abs(got - 160) <= 4, "atrasado: " + got + " quadros");

        // a transmissao parou sem avisar: termina em vez de prender a sessao
        Web.stallMillis = 1500;
        try {
            site.put("/parou.m3u8", live(0, seg, "ts0.ts"));
            long t = System.currentTimeMillis();
            got = watch(relay, site.url("/parou.m3u8"));
            check(Math.abs(got - 40) <= 3 && System.currentTimeMillis() - t < 20_000, "parada: " + got + " quadros");
        } finally {
            Web.stallMillis = 20_000;
        }
    }

    static String mpd(String attributes, String... sets) {
        return "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<!-- comment -->\n<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" " + attributes
                + "><Period>" + String.join("", sets) + "</Period></MPD>";
    }

    static String set(String type, String inside) {
        return "<AdaptationSet mimeType=\"" + type + "/mp4\">" + inside + "</AdaptationSet>";
    }

    static void dash(Site site) throws Exception {
        var relay = new Relay(net());
        var four = "type=\"static\" mediaPresentationDuration=\"PT4.0S\"";
        var template = "<SegmentTemplate initialization=\"init.mp4\" media=\"f$Number$.m4s\" startNumber=\"0\" timescale=\"1000\" duration=\"2000\"/>";
        site.put("/t.mpd", mpd(four, set("video", template + "<Representation id=\"v\" bandwidth=\"1\"/>")));
        expect(play(relay, site.url("/t.mpd"), 0), 4, 80, "dash template");
        site.log.clear();
        expect(play(relay, site.url("/t.mpd"), 2), 4, 40, "dash from 2 s");

        // nested BaseURL, $RepresentationID$, $Time$ with a timeline; picks the smallest that fills the screen; audio in another set
        for (var f : List.of("init.mp4", "f0.m4s", "f1.m4s")) site.files.put("/d/e/p-" + f, site.files.get("/" + f));
        site.files.put("/d/e/p-0.seg", site.files.get("/f0.m4s"));
        site.files.put("/d/e/p-2000.seg", site.files.get("/f1.m4s"));
        var timeline = "<SegmentTemplate initialization=\"$RepresentationID$-init.mp4\" media=\"$RepresentationID$-$Time$.seg\" timescale=\"1000\">"
                + "<SegmentTimeline><S t=\"0\" d=\"2000\" r=\"1\"/></SegmentTimeline></SegmentTemplate>";
        site.put("/base.mpd", "<MPD type=\"static\" mediaPresentationDuration=\"PT0H0M4S\"><BaseURL>d/</BaseURL><Period><BaseURL>e/</BaseURL>"
                + set("video", timeline + "<Representation id=\"big\" height=\"1080\" bandwidth=\"9\"/><Representation id=\"av1\" height=\"240\""
                        + " codecs=\"av01.0\" bandwidth=\"1\"/><Representation id=\"p\" height=\"360\" bandwidth=\"2\"/>")
                + set("audio", timeline + "<Representation id=\"p\" bandwidth=\"1\"/>") + "</Period></MPD>");
        site.log.clear();
        expect(play(relay, site.url("/base.mpd"), 0), 4, 80, "dash BaseURL and timeline");
        check(site.log.stream().noneMatch(s -> s.contains("big") || s.contains("av1")), "wrong pick: " + site.log);

        // SegmentList, then a zero-padded number in a template
        site.put("/l.mpd", mpd(four, set("video", "<Representation id=\"v\"><SegmentList duration=\"2\"><Initialization sourceURL=\"init.mp4\"/>"
                + "<SegmentURL media=\"f0.m4s\"/><SegmentURL media=\"f1.m4s\"/></SegmentList></Representation>")));
        expect(play(relay, site.url("/l.mpd"), 0), 4, 80, "dash list");
        site.files.put("/n00.m4s", site.files.get("/f0.m4s"));
        site.files.put("/n01.m4s", site.files.get("/f1.m4s"));
        site.put("/n.mpd", mpd(four, set("video", "<Representation id=\"v\">" + template.replace("f$Number$", "n$Number%02d$") + "</Representation>")));
        expect(play(relay, site.url("/n.mpd"), 0), 4, 80, "dash padded number");

        // a single file with byte ranges
        var all = new java.io.ByteArrayOutputStream();
        var at = new ArrayList<Integer>();
        for (var f : List.of("init.mp4", "f0.m4s", "f1.m4s")) {
            at.add(all.size());
            all.writeBytes(site.files.get("/" + f));
        }
        at.add(all.size());
        site.files.put("/all.mp4", all.toByteArray());
        java.util.function.IntFunction<String> range = i -> at.get(i) + "-" + (at.get(i + 1) - 1);
        site.put("/r.mpd", mpd(four, set("video", "<Representation id=\"v\"><BaseURL>all.mp4</BaseURL><SegmentList duration=\"2\">"
                + "<Initialization range=\"" + range.apply(0) + "\"/><SegmentURL mediaRange=\"" + range.apply(1) + "\"/><SegmentURL mediaRange=\""
                + range.apply(2) + "\"/></SegmentList></Representation>")));
        expect(play(relay, site.url("/r.mpd"), 0), 4, 80, "dash ranges");

        // BaseURL only: one whole file, read like any MP4 (with Range)
        site.put("/u.mpd", mpd("mediaPresentationDuration=\"PT2S\"", set("video", "<Representation id=\"v\"><BaseURL>clip.mp4</BaseURL></Representation>"),
                set("audio", "<Representation id=\"a\"><BaseURL>clip.mp4</BaseURL></Representation>")));
        expect(play(relay, site.url("/u.mpd"), 0), 2, 40, "dash single file");

        var plain = set("video", template + "<Representation id=\"v\"/>");
        site.put("/drm.mpd", mpd(four, set("video", "<ContentProtection schemeIdUri=\"urn:mpeg:dash:mp4protection:2011\"/>" + template
                + "<Representation id=\"v\"/>")));
        check(said(relay, site.url("/drm.mpd")).contains("DRM"), "ContentProtection");
        site.put("/vivo.mpd", mpd("type=\"dynamic\"", plain));
        check(said(relay, site.url("/vivo.mpd")).contains("ao vivo"), "live dash");
        site.put("/dois.mpd", mpd(four, plain).replace("</Period>", "</Period><Period></Period>"));
        check(said(relay, site.url("/dois.mpd")).contains("per\u00edodos"), "several periods");
        site.put("/fora.mpd", mpd(four, set("video", "<Representation id=\"v\"><BaseURL>http://interno.test/x.mp4</BaseURL></Representation>")));
        check(said(relay, site.url("/fora.mpd")).contains("privado"), "private BaseURL");
        site.put("/file.mpd", mpd(four, set("video", "<Representation id=\"v\"><BaseURL>file:///etc/passwd</BaseURL></Representation>")));
        check(said(relay, site.url("/file.mpd")).contains("n\u00e3o aceito"), "BaseURL file");
        // hostile XML: DTDs are not read (no external entities, no expansion bombs)
        site.put("/xxe.mpd", "<?xml version=\"1.0\"?><!DOCTYPE MPD [<!ENTITY x SYSTEM \"file:///etc/passwd\">]><MPD><Period>&x;</Period></MPD>");
        check(said(relay, site.url("/xxe.mpd")).contains("sem sentido"), "DTD");
        site.put("/muitos.mpd", mpd(four, set("video", "<Representation id=\"v\"><SegmentTemplate media=\"$Time$\"><SegmentTimeline>"
                + "<S d=\"1\" r=\"999999999\"/></SegmentTimeline></SegmentTemplate></Representation>")));
        check(said(relay, site.url("/muitos.mpd")).contains("longo"), "too many segments");
        for (var bad : new String[] {"<MPD>", "<MPD/>", mpd(four, set("audio", "<Representation id=\"a\"/>")),
                mpd("mediaPresentationDuration=\"xx\"", plain)}) {
            site.put("/mau.mpd", bad);
            said(relay, site.url("/mau.mpd"));
        }
    }

    static String said(Relay relay, String url) {
        var r = relay.handle("/open?u=" + URLEncoder.encode(url, StandardCharsets.UTF_8) + "&s=32x10");
        check(r.status() == 502, url + " deveria falhar: " + r.status() + " " + text(r));
        return text(r);
    }

    static void refused(Site site) throws Exception {
        var relay = new Relay(net());
        var seg = "#EXTINF:2.0,";
        var end = "#EXT-X-ENDLIST";
        site.put("/drm.m3u8", list("#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"skd://x\",KEYFORMAT=\"com.apple.streamingkeydelivery\"", seg, "ts0.ts", end));
        check(said(relay, site.url("/drm.m3u8")).contains("DRM"), "SAMPLE-AES");
        site.put("/wv.m3u8", list("#EXT-X-KEY:METHOD=AES-128,URI=\"data:x\",KEYFORMAT=\"urn:uuid:edef8ba9\"", seg, "ts0.ts", end));
        check(said(relay, site.url("/wv.m3u8")).contains("DRM"), "KEYFORMAT");
        check(said(relay, site.url("/cenc.mp4")).contains("DRM"), "mp4 cifrado: " + said(relay, site.url("/cenc.mp4")));
        site.put("/seg.m3u8", list(seg, "http://interno.test/x.ts", end));
        check(said(relay, site.url("/seg.m3u8")).contains("privado"), "segmento privado");
        site.put("/chave.m3u8", list("#EXT-X-KEY:METHOD=AES-128,URI=\"http://meta.test/k\"", seg, "ts0.ts", end));
        check(said(relay, site.url("/chave.m3u8")).contains("privado"), "chave privada");
        site.put("/mapa.m3u8", list("#EXT-X-MAP:URI=\"file:///etc/passwd\"", seg, "f0.m4s", end));
        check(said(relay, site.url("/mapa.m3u8")).contains("n\u00e3o aceito"), "init em file");
        site.put("/login.mp4", "<!doctype html><p>entre na sua conta");
        check(said(relay, site.url("/login.mp4")).contains("v\u00eddeo"), "html no lugar do video");
        check(said(relay, site.url("/proibido")).contains("403"), "403");
        // uma lista nao pode virar outra lista nem um arquivo local
        site.put("/concat.mp4", "ffconcat version 1.0\nfile '/etc/passwd'\n");
        said(relay, site.url("/concat.mp4"));
    }
}
