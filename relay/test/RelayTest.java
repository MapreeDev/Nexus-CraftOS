package dev.mapree.nexusrelay;

import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

/** relay/test.sh ; arguments: fixtures folder, built jar */
public final class RelayTest {
    static final int W = 32, H = 10, N = 10;

    public static void main(String[] args) throws Exception {
        Path fix = Path.of(args[0]), jar = Path.of(args[1]);
        dfpwm(fix);
        encoder(fix);
        media(fix);
        requests();
        lists();
        session(fix);
        child(jar);
        standalone(jar);
        UploadTest.all(fix, jar);
        WebTest.all(fix);
        SoundCloudTest.all(fix);
        E2E.run(fix);
        System.out.println("OK");
    }

    /** java -jar nexus-relay.jar port: the tunnel and Doom channels answer (here, switched off) */
    static void standalone(Path jar) throws Exception {
        int port;
        try (var free = new java.net.ServerSocket(0)) {
            port = free.getLocalPort();
        }
        var dir = Files.createTempDirectory("solto");
        var p = new ProcessBuilder(Path.of(System.getProperty("java.home"), "bin", "java").toString(), "-jar",
                jar.toAbsolutePath().toString(), "" + port).directory(dir.toFile()).redirectErrorStream(true)
                .redirectOutput(dir.resolve("log").toFile()).start();
        try {
            var http = java.net.http.HttpClient.newHttpClient();
            for (var path : new String[] {"/tunnel/open?p=1&id=1", "/doom/open?id=1"}) {
                var request = java.net.http.HttpRequest.newBuilder(java.net.URI.create("http://127.0.0.1:" + port + path))
                        .timeout(java.time.Duration.ofSeconds(5)).build();
                java.net.http.HttpResponse<String> response = null;
                for (int i = 0; response == null; i++) {
                    try {
                        response = http.send(request, java.net.http.HttpResponse.BodyHandlers.ofString());
                    } catch (java.io.IOException e) {
                        if (i == 100) throw e;
                        Thread.sleep(100);
                    }
                }
                Thread.sleep(300); // main finishes registering the channels
                response = http.send(request, java.net.http.HttpResponse.BodyHandlers.ofString());
                check(response.statusCode() == 403 && response.body().contains("off on the server"),
                        "standalone relay " + path + ": " + response.statusCode() + " " + response.body() + Files.readString(dir.resolve("log")));
            }
        } finally {
            p.destroy();
            p.waitFor();
        }
    }

    /** channel and playlist: only known forms become an address, always on youtube.com */
    static void lists() {
        String[][] good = {{"c", "channel/UCBR8-60-B28hp2BmDPdntcQ", "channel/UCBR8-60-B28hp2BmDPdntcQ"}, {"c", "@canal.x", "@canal.x"},
                {"c", "@jo\u00e3o", "@jo%C3%A3o"}, {"c", "user/nome", "user/nome"}, {"p", "PL123456789012", "playlist?list=PL123456789012"}};
        for (var g : good) check(("https://www.youtube.com/" + g[2]).equals(YouTube.listUrl(Map.of(g[0], g[1]))), "list " + g[1]);
        for (var bad : new String[] {"", "watch", "channel/x/../y", "@a/b", "@a?b=1", "c/a#b", "//evil.test", "@a@evil.test"})
            check(YouTube.listUrl(Map.of("c", bad)) == null, "channel refused " + bad);
        check(YouTube.listUrl(Map.of("p", "PL1&x=2")) == null && YouTube.listUrl(Map.of()) == null, "playlist refused");
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    static void dfpwm(Path fix) throws Exception {
        byte[] pcm = Files.readAllBytes(fix.resolve("sound.u8"));
        check(Arrays.equals(new Dfpwm().encode(pcm, pcm.length), Files.readAllBytes(fix.resolve("sound.dfpwm"))), "DFPWM differs from ffmpeg");
    }

    // mean error between what the cell draws and the original frame
    static double error(byte[] pal, byte[] cells, int off, byte[] rgb) {
        long sum = 0;
        for (int y = 0; y < H * 3; y++) {
            for (int x = 0; x < W * 2; x++) {
                int at = off + (y / 3) * W * 3 + x / 2, bit = y % 3 * 2 + x % 2;
                boolean on = bit < 5 && ((cells[at] - 128) >> bit & 1) != 0;
                int color = Character.digit(cells[at + (on ? W : 2 * W)], 16);
                for (int k = 0; k < 3; k++) sum += Math.abs((pal[color * 3 + k] & 255) - (rgb[(y * W * 2 + x) * 3 + k] & 255));
            }
        }
        return sum / (W * 2 * H * 3 * 3.0);
    }

    static void encoder(Path fix) throws Exception {
        byte[] raw = Files.readAllBytes(fix.resolve("frames.rgb")), py = Files.readAllBytes(fix.resolve("python.bin"));
        List<byte[]> frames = new ArrayList<>();
        for (int i = 0; i < N; i++) frames.add(Arrays.copyOfRange(raw, i * W * H * 18, (i + 1) * W * H * 18));
        // with the Python palette, the cells must come out equal (except for ties)
        byte[] pal = Arrays.copyOf(py, 48), mine = new byte[W * H * 3];
        int same = 0;
        for (int i = 0; i < N; i++) {
            Encoder.cells(frames.get(i), W, H, pal, mine, 0);
            double a = error(pal, mine, 0, frames.get(i)), b = error(pal, py, 48 + i * W * H * 3, frames.get(i));
            check(Math.abs(a - b) < 0.02, "cells differ from Python: " + a + " x " + b);
            for (int c = 0; c < mine.length; c++) same += mine[c] == py[48 + i * W * H * 3 + c] ? 1 : 0;
        }
        byte[] full = Encoder.encode(frames, W, H);
        double java = 0, python = 0;
        for (int i = 0; i < N; i++) {
            java += error(Arrays.copyOf(full, 48), full, 48 + i * W * H * 3, frames.get(i)) / N;
            python += error(pal, py, 48 + i * W * H * 3, frames.get(i)) / N;
        }
        System.out.printf("encoder: %.1f%% of bytes equal; mean error Java %.2f, Python %.2f%n", 100.0 * same / (N * W * H * 3), java, python);
        check(java < python * 1.1, "palette worse than Python's");
    }

    static void media(Path fix) throws Exception {
        try (var m = new Media(fix.resolve("clip.mp4").toString(), new int[][] {{W, H}, {8, 3}}, true, 0, null)) {
            while (!m.eof) m.pump();
            check(m.frames.size() >= 39 && m.frames.size() <= 41, "2 s at 20 frames/s: " + m.frames.size());
            check(m.frames.peek()[1].length == 8 * 3 * 18, "second size");
            check(Math.abs(m.audio.size() - 96000) < 4000, "2 s of sound: " + m.audio.size());
        }
        try (var m = new Media(fix.resolve("clip.mp4").toString(), new int[][] {{W, H}}, true, 1, null)) {
            while (!m.eof) m.pump();
            check(m.frames.size() >= 19 && m.frames.size() <= 21, "from 1 s: " + m.frames.size());
            check(Math.abs(m.audio.size() - 48000) < 4000, "sound from 1 s: " + m.audio.size());
        }
    }

    static String text(Reply r) {
        return new String(r.body(), StandardCharsets.UTF_8);
    }

    static void requests() {
        var relay = new Relay();
        check(text(relay.handle("/ok")).equals("ok"), "/ok");
        check(relay.handle("/open?v=abc&s=32x10").status() == 400, "short id");
        check(relay.handle("/open?v=aaaaaaaaaaa&s=999x999").status() == 400, "screen too big");
        check(relay.handle("/open?v=http://x/yz&s=32x10").status() == 400, "address is not an id");
        check(relay.handle("/c/000000000000/0").status() == 404, "no such session");
        check(relay.handle("/nada").status() == 404, "404");
        var page = text(Relay.page("<a>", Collections.singletonMap(null, List.of(new YouTube.Item("abcdefghijk", "1<2", "c", 75)))));
        check(page.contains("watch?v=abcdefghijk") && page.contains("1&lt;2") && page.contains("c 1:15") && !page.contains("<a>"), page);
    }

    static void session(Path fix) throws Exception {
        var s = new Session(new YouTube.Info("teste", 2, fix.resolve("clip.mp4").toString(), null, null), new int[][] {{W, H}}, 0, new Tone("normal"));
        var first = s.get(0);
        check(first.status() == 200, text(first));
        var head = new String(first.body(), 0, 40, StandardCharsets.UTF_8).split("\n")[0].split(" ");
        int frames = Integer.parseInt(head[0]), sound = Integer.parseInt(head[3]), block = Integer.parseInt(head[4]);
        check(frames == 40 && head[1].equals("20") && head[2].equals("10"), "header " + String.join(" ", head));
        check(sound > 11500 && sound <= 12000, "sound " + sound);
        check(block == 4 * 48 + 40 * W * H * 3, "bloco " + block);
        check(first.body().length == String.join(" ", head).length() + 1 + sound + block, "piece size");
        int k = 1;
        while (s.get(k).status() == 200) k++;
        check(s.get(k).status() == 410, "end");
        s.close();
    }

    static void child(Path jar) throws Exception {
        var cache = Files.createTempDirectory("relaytest");
        try (var c = new Child(jar, cache, 1000)) {
            check(text(c.request("/ok").get()).equals("ok"), "child /ok");
            check(c.request("/open?v=x&s=1x1").get().status() == 400, "child 400");
            check(c.running(), "child alive");
            for (int i = 0; i < 100 && c.running(); i++) Thread.sleep(100);
            check(!c.running(), "did not exit on inactivity");
            check(text(c.request("/ok").get()).equals("ok"), "child did not come back");
        }
    }
}
