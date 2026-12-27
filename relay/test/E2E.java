package dev.mapree.nexusrelay;

import java.io.File;
import java.net.InetSocketAddress;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.TimeUnit;

import static dev.mapree.nexusrelay.RelayTest.check;

/** O navegador (LuaJIT + simulador) tocando de um servidor local por um relay de verdade, em HTTP. */
final class E2E {
    static void run(Path fix) throws Exception {
        var root = Path.of("..");
        if (!new File("/usr/bin/luajit").canExecute()) {
            System.out.println("ponta a ponta: sem luajit, pulado");
            return;
        }
        try (var site = new WebTest.Site()) {
            site.files.put("/clip.mp4", Files.readAllBytes(fix.resolve("clip.mp4")));
            for (var f : new String[] {"ts0.ts", "ts1.ts"}) site.files.put("/" + f, Files.readAllBytes(fix.resolve("web").resolve(f)));
            site.put("/v.m3u8", "#EXTM3U\n#EXTINF:2.0,\nts0.ts\n#EXTINF:2.0,\nts1.ts\n#EXTINF:2.0,\nts0.ts\n#EXT-X-ENDLIST\n");
            site.put("/mp4", "<!doctype html><title>MP4</title><video src=\"clip.mp4\" width=200 height=96></video>");
            site.put("/hls", "<!doctype html><title>HLS</title><iframe src=\"player\" allowfullscreen width=200 height=96></iframe>");
            site.put("/player", "<!doctype html><video><source src=\"v.m3u8\"></video>");
            var server = new Relay(WebTest.net()).serve(new InetSocketAddress("127.0.0.1", 0));
            try {
                for (var page : List.of(List.of(site.url("/mp4")), List.of(site.url("/hls")),
                        List.of("disco", fix.resolve("clip.mp4").toAbsolutePath().toString()))) {
                    var command = new ArrayList<>(List.of("/usr/bin/luajit", "test/e2e.lua", "http://127.0.0.1:" + server.getAddress().getPort()));
                    command.addAll(page);
                    var p = new ProcessBuilder(command).directory(root.toFile()).inheritIO().start();
                    boolean done = p.waitFor(40, TimeUnit.SECONDS);
                    if (!done) p.destroyForcibly();
                    check(done && p.exitValue() == 0, "ponta a ponta " + page);
                }
            } finally {
                server.stop(0);
                ((java.util.concurrent.ExecutorService) server.getExecutor()).shutdown();
            }
        }
    }
}
