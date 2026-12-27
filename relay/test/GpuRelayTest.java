package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpServer;

import java.io.*;
import java.net.InetSocketAddress;
import java.net.URI;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.TimeUnit;

import static dev.mapree.nexusrelay.RelayTest.check;

/** Card sessions: no configuration, a machine that does not answer, a drop in the middle, owner, secret and time cap. */
final class GpuRelayTest {
    static String jar;

    public static void main(String[] args) throws Exception {
        jar = args[0];
        wire();
        off();
        sessions();
        failures();
        remote();
        lua();
        System.out.println("gpu OK");
        System.exit(0);
    }

    static void wire() {
        var value = new LinkedHashMap<String, Object>();
        value.put("a", Arrays.asList(1.5, "\u00e9", null, true, false, new Wire.Ref(7)));
        var back = (Map<?, ?>) Wire.decode(Wire.encode(value));
        check(back.equals(value), "wire: " + back);
        check(Arrays.equals((byte[]) Wire.decode(Wire.encode(new byte[] {0, -1})), new byte[] {0, -1}), "bytes");
        var deep = new ByteArrayOutputStream();
        for (int i = 0; i < 100; i++) deep.writeBytes(new byte[] {'a', 1, 0, 0, 0});
        deep.write('n');
        for (var bad : List.of(new byte[] {'a', -1, -1, -1, 127}, new byte[] {'s', 9, 0, 0, 0}, new byte[] {'n', 'n'}, new byte[] {'z'},
                deep.toByteArray(), new byte[0])) {
            try {
                Wire.decode(bad);
                check(false, "should refuse " + Arrays.toString(bad));
            } catch (IllegalArgumentException expected) {
            }
        }
    }

    static GpuConfig config(String... pairs) {
        var p = new Properties();
        for (var pair : pairs) p.setProperty(pair.substring(0, pair.indexOf('=')), pair.substring(pair.indexOf('=') + 1));
        return GpuConfig.of(p);
    }

    static Gpu local(String... extra) {
        var pairs = new ArrayList<>(List.of("gpu.enabled=true", "gpu.jar=" + jar));
        pairs.addAll(List.of(extra));
        return new Gpu(config(pairs.toArray(String[]::new)), System.out::println);
    }

    static Reply ask(Gpu gpu, long computer, String target, Object... commands) throws Exception {
        return gpu.handle(computer, target, commands.length == 0 ? new byte[0] : Wire.encode(List.of(commands)))
                .get(20, TimeUnit.SECONDS);
    }

    static String text(Reply r) {
        return new String(r.body(), StandardCharsets.UTF_8);
    }

    static String open(Gpu gpu, long computer) throws Exception {
        var r = ask(gpu, computer, "/gpu/open");
        check(r.status() == 200 && text(r).endsWith(" placa de mentira"), r.status() + " " + text(r));
        return "/gpu/b?k=" + text(r).split(" ")[0];
    }

    /** no configuration: refused at once and no process starts */
    static void off() throws Exception {
        try (var gpu = new Gpu(config(), System.out::println)) {
            long from = System.currentTimeMillis();
            var r = ask(gpu, 1, "/gpu/open");
            check(r.status() == 403 && System.currentTimeMillis() - from < 300 && gpu.processes().isEmpty(), "off: " + text(r));
        }
        try (var gpu = new Gpu(config("gpu.enabled=true", "gpu.jar=/no/such.jar"), System.out::println)) {
            check(ask(gpu, 1, "/gpu/open").status() == 502, "no jar");
        }
    }

    static void sessions() throws Exception {
        try (var gpu = local("gpu.sessions=2")) {
            var one = open(gpu, 1);
            var r = ask(gpu, 1, one + "&c=1&s=8x4&f=1", List.of("bad"),
                    List.of("buffer", 3, Map.of(), new byte[] {9}), List.of("read", new Wire.Ref(3), 0, 1, 5));
            check(r.status() == 200, text(r));
            var b = r.body();
            var head = (Map<?, ?>) Wire.decode(Arrays.copyOfRange(b, 4, 4 + b[0]));
            check(head.get("errors").equals(List.of("comando ruim")), "erros: " + head);
            check(((List<?>) head.get("reads")).size() == 1, "leituras");
            var frame = Arrays.copyOfRange(b, 4 + b[0], b.length);
            check(frame[0] == 1 && (frame[49] & 255) == 4 && frame.length == 50 + 4 * (3 + 3 * 8), "frame: " + frame.length);
            // another computer cannot reach the session
            check(ask(gpu, 2, one).status() == 404, "session of another computer");
            var two = open(gpu, 2);
            check(ask(gpu, 3, "/gpu/open").status() == 429, "limit");
            gpu.closeComputer(2);
            check(ask(gpu, 2, two).status() == 404, "closed");
            open(gpu, 3);
            check(ask(gpu, 1, "/gpu/b?k=../../etc").status() == 400, "invalid key");
            check(gpu.handle(1, one, new byte[Gpu.MAX_BODY + 1]).get().status() == 413, "too big");
        }
    }

    /** drop in the middle and hang: the session ends, the rest carries on */
    static void failures() throws Exception {
        try (var gpu = local("gpu.timeout=700")) {
            for (var what : List.of("crash", "lost", "hang")) {
                var one = open(gpu, 1);
                long from = System.currentTimeMillis();
                var r = ask(gpu, 1, one, List.of(what));
                check(r.status() == 410 || r.status() == 502, what + ": " + r.status() + " " + text(r));
                check(System.currentTimeMillis() - from < 3000, what + " took too long");
                check(ask(gpu, 1, one).status() == 404, what + ": session gone");
            }
            // the caller is not stuck even when the process stops reading
            var one = open(gpu, 1);
            gpu.handle(1, one, Wire.encode(List.of(List.of("hang"))));
            long from = System.currentTimeMillis();
            var big = gpu.handle(1, one, Wire.encode(List.of(List.of("x", new byte[4 << 20]))));
            check(System.currentTimeMillis() - from < 300, "handle blocked the computer thread");
            check(big.get(5, TimeUnit.SECONDS).status() != 200, "hung");
            open(gpu, 1);
        }
    }

    static HttpServer serve(Gpu gpu) throws IOException {
        var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/gpu/", gpu::control);
        server.start();
        return server;
    }

    /** gpu.url: a server's mod using a card on another machine, with a secret */
    static void remote() throws Exception {
        try (var there = local("gpu.token=segredo")) {
            var server = serve(there);
            var url = "http://127.0.0.1:" + server.getAddress().getPort();
            var http = HttpClient.newHttpClient();
            for (var header : List.of("", "Bearer errado")) {
                var request = HttpRequest.newBuilder(URI.create(url + "/gpu/open?id=1")).POST(HttpRequest.BodyPublishers.noBody());
                if (!header.isEmpty()) request.header("Authorization", header);
                var r = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
                check(r.statusCode() == 403 && !r.body().contains("segredo"), "without the secret: " + r.statusCode());
            }
            try (var here = new Gpu(config("gpu.url=" + url + "/", "gpu.token=segredo"), System.out::println)) {
                var one = open(here, 7);
                check(ask(here, 7, one, List.of("x")).status() == 200, "through the other relay");
                check(ask(here, 8, one).status() == 404, "the id goes along");
                here.closeComputer(7);
                long until = System.currentTimeMillis() + 5000;
                while (!there.processes().isEmpty() && System.currentTimeMillis() < until) Thread.sleep(50);
                check(there.processes().isEmpty(), "powering off the computer closes its session there");
                one = open(here, 7);
                server.stop(0); // the card machine dropped in the middle
                var r = ask(here, 7, one);
                check(r.status() == 502 && !text(r).contains("127.0.0.1") && !text(r).contains("segredo"), "drop: " + text(r));
            }
        }
        for (var url : List.of("http://127.0.0.1:1", "http://10.255.255.1:9")) {
            try (var here = new Gpu(config("gpu.url=" + url, "gpu.token=segredo"), System.out::println)) {
                long from = System.currentTimeMillis();
                var r = ask(here, 1, "/gpu/open");
                long took = System.currentTimeMillis() - from;
                check(r.status() == 502 && took < 1200, "no answer: " + r.status() + " in " + took + " ms");
                check(!text(r).contains("segredo"), "the secret does not leak");
            }
        }
    }

    /** the real nexus-gpu.lua against the relay, if luajit is present */
    static void lua() throws Exception {
        var script = Path.of("../test/gpu_e2e.lua");
        if (!Files.exists(script) || !Files.isExecutable(Path.of("/usr/bin/luajit"))) return;
        try (var gpu = local()) {
            var server = serve(gpu);
            var p = new ProcessBuilder("luajit", "test/gpu_e2e.lua", "http://127.0.0.1:" + server.getAddress().getPort())
                    .directory(new File("..")).inheritIO().start();
            check(p.waitFor(30, TimeUnit.SECONDS) && p.exitValue() == 0, "gpu_e2e.lua failed");
            server.stop(0);
        }
    }
}
