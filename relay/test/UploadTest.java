package dev.mapree.nexusrelay;

import java.net.InetSocketAddress;
import java.net.URI;
import java.net.http.*;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;

import static dev.mapree.nexusrelay.RelayTest.*;

/** Video on the computer's disk: it arrives in pieces, with a cap, and plays like any other. */
final class UploadTest {
    static void all(Path fix, Path jar) throws Exception {
        var clip = Files.readAllBytes(fix.resolve("clip.mp4"));
        plays(clip);
        limits(clip);
        mod(jar, clip);
        http(clip);
    }

    static Reply ask(Relay relay, String target) {
        return relay.handle(target);
    }

    /** sends in pieces of size bytes and returns the id */
    static String send(Relay relay, byte[] data, int size) {
        var open = ask(relay, "/up?size=" + data.length);
        check(open.status() == 200 && text(open).matches("[0-9a-f]{12}"), "/up: " + text(open));
        for (int at = 0; at < data.length; at += size) {
            var r = relay.handle("/up/" + text(open) + "?at=" + at, Arrays.copyOfRange(data, at, Math.min(data.length, at + size)));
            check(r.status() == 200, "piece " + at + ": " + text(r));
        }
        return text(open);
    }

    static int frames(Relay relay, String open) {
        var r = ask(relay, open);
        check(r.status() == 200, open + ": " + text(r));
        var head = text(r).split("[ \n]");
        check(head[1].equals("2"), "duration " + head[1]);
        int frames = 0;
        for (int k = 0; ; k++) {
            var c = ask(relay, "/c/" + head[0] + "/" + k);
            if (c.status() == 410) break;
            check(c.status() == 200, "piece " + k + ": " + text(c));
            frames += Integer.parseInt(new String(c.body(), 0, 8, StandardCharsets.UTF_8).split(" ")[0]);
        }
        ask(relay, "/close/" + head[0]);
        return frames;
    }

    static void plays(byte[] clip) {
        var relay = new Relay(WebTest.net());
        var id = send(relay, clip, 1000);
        check(Math.abs(frames(relay, "/open?f=" + id + "&s=32x10") - 40) <= 2, "frames of the upload");
        check(Math.abs(frames(relay, "/open?f=" + id + "&s=32x10&t=1") - 20) <= 2, "advance without sending again");
    }

    static void limits(byte[] clip) {
        var relay = new Relay(WebTest.net());
        for (var bad : new String[] {"/up", "/up?size=0", "/up?size=-1", "/up?size=8388609", "/up?size=1x", "/up?size=99999999999999999999"}) {
            check(ask(relay, bad).status() == 400, "aceitou " + bad);
        }
        var id = text(ask(relay, "/up?size=10"));
        var five = new byte[5];
        check(ask(relay, "/open?f=" + id + "&s=32x10").status() == 409, "opened half-sent");
        check(relay.handle("/up/" + id + "?at=1", five).status() == 400, "out of order");
        check(relay.handle("/up/" + id + "?at=0", new byte[11]).status() == 400, "larger than declared");
        check(relay.handle("/up/" + id + "?at=0", five).status() == 200, "first");
        check(relay.handle("/up/" + id + "?at=0", five).status() == 200, "repeated (the reply was lost)");
        check(relay.handle("/up/" + id + "?at=5", null).status() == 400, "no body");
        check(relay.handle("/up/" + id + "?at=x", five).status() == 400, "at");
        check(relay.handle("/up/000000000000?at=0", five).status() == 404, "upload that does not exist");
        check(ask(relay, "/open?f=000000000000&s=32x10").status() == 404, "open what does not exist");
        check(ask(relay, "/open?f=../../etc&s=32x10").status() == 400, "id with a path");
        var big = text(ask(relay, "/up?size=200000"));
        check(relay.handle("/up/" + big + "?at=0", new byte[131073]).status() == 400, "piece too big");

        // only what FFmpeg recognizes as a file counts as video: no list pointing outside, no page
        for (var text : new String[] {"#EXTM3U\n#EXTINF:2,\nfile:///etc/passwd\n#EXT-X-ENDLIST\n",
                "ffconcat version 1.0\nfile '/etc/passwd'\n", "<!doctype html>"}) {
            var r = ask(relay, "/open?f=" + send(relay, text.getBytes(), 1000) + "&s=32x10");
            check(r.status() == 502, "opened " + text + ": " + text(r));
        }

        // 16 MiB in all and 4 uploads: the oldest leaves for the new one to come in
        var old = new Relay(WebTest.net());
        var first = text(ask(old, "/up?size=8388608"));
        var second = text(ask(old, "/up?size=8388608"));
        ask(old, "/up?size=10");
        check(old.handle("/up/" + first + "?at=0", five).status() == 404, "went over 16 MiB");
        check(old.handle("/up/" + second + "?at=0", five).status() == 200, "removed more than needed");
        for (int i = 0; i < 4; i++) ask(old, "/up?size=10");
        check(old.handle("/up/" + second + "?at=5", five).status() == 404, "more than 4 uploads");
    }

    /** the mod's global: the piece goes as the second argument, through the pipe to the conversion process */
    static void mod(Path jar, byte[] clip) throws Exception {
        var events = new LinkedBlockingQueue<Object[]>();
        try (var child = new Child(jar, Files.createTempDirectory("uptest"), 60_000)) {
            var api = new RelayApi((name, args) -> events.add(args), child);
            api.send("/up?size=" + clip.length, null);
            var id = StandardCharsets.UTF_8.decode((ByteBuffer) events.poll(30, TimeUnit.SECONDS)[2]).toString();
            for (int at = 0; at < clip.length; at += 65536) {
                api.send("/up/" + id + "?at=" + at, ByteBuffer.wrap(clip, at, Math.min(65536, clip.length - at)).slice());
                var e = events.poll(10, TimeUnit.SECONDS);
                check(e[1].equals(200), "piece through the pipe " + at + ": " + e[1]);
            }
            api.send("/open?f=" + id + "&s=32x10", null);
            var e = events.poll(30, TimeUnit.SECONDS);
            check(e[1].equals(200), "open through the pipe: " + e[1]);
            for (var bad : new Object[][] {{"/up/" + id + "?at=0", ByteBuffer.allocate(131073)}, {"sem barra", null}, {"/a b", null}}) {
                try {
                    api.send((String) bad[0], (ByteBuffer) bad[1]);
                    check(false, "aceitou " + bad[0]);
                } catch (dan200.computercraft.api.lua.LuaException expected) {
                    // refused before reaching the process
                }
            }
        }
    }

    static void http(byte[] clip) throws Exception {
        var server = new Relay(WebTest.net()).serve(new InetSocketAddress("127.0.0.1", 0));
        var client = HttpClient.newHttpClient();
        var base = "http://127.0.0.1:" + server.getAddress().getPort();
        try {
            var id = client.send(HttpRequest.newBuilder(URI.create(base + "/up?size=" + clip.length)).build(), HttpResponse.BodyHandlers.ofString()).body();
            var put = client.send(HttpRequest.newBuilder(URI.create(base + "/up/" + id + "?at=0"))
                    .POST(HttpRequest.BodyPublishers.ofByteArray(clip)).build(), HttpResponse.BodyHandlers.ofString());
            check(put.statusCode() == 200, "POST: " + put.statusCode() + " " + put.body());
            try { // too big: refused without reading it all (the server may close before the client reads the reply)
                var huge = client.send(HttpRequest.newBuilder(URI.create(base + "/up/" + id + "?at=0"))
                        .POST(HttpRequest.BodyPublishers.ofByteArray(new byte[1 << 20])).build(), HttpResponse.BodyHandlers.ofString());
                check(huge.statusCode() == 400, "huge POST: " + huge.statusCode());
            } catch (java.io.IOException refused) {
                // cut off in the middle
            }
        } finally {
            server.stop(0);
            ((ExecutorService) server.getExecutor()).shutdown();
        }
    }
}
