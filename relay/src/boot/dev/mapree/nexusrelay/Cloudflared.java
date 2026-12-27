package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

/** A quick tunnel: the cloudflared the owner installed, pointed at one of our ports on 127.0.0.1. */
final class Cloudflared {
    // the address comes out in a box: "... INF |  https://name.trycloudflare.com   |"
    private static final Pattern URL = Pattern.compile("\\|\\s+(https://[a-z0-9-]+\\.trycloudflare\\.com)\\s+\\|");

    /** Completes with the public address, or fails if the process exits first */
    final CompletableFuture<String> url = new CompletableFuture<>();
    private final Process process;

    Cloudflared(String program, int port, Runnable exited) throws IOException {
        if (program.isEmpty() || !Files.isRegularFile(Path.of(program)) || !Files.isExecutable(Path.of(program))) {
            throw new IOException(Msg.of("cloudflared_missing", "cloudflared not found; set tunnel.cloudflared"));
        }
        // own config: with the owner's config.yml, its routes would replace --url
        Path config = Files.createTempFile("nexus-relay-cloudflared", ".yml");
        config.toFile().deleteOnExit();
        Files.writeString(config, "no-autoupdate: true\n");
        var builder = new ProcessBuilder(List.of(program, "tunnel", "--config", config.toString(), "--no-autoupdate",
                "--url", "http://127.0.0.1:" + port)).redirectErrorStream(true);
        builder.environment().keySet().removeIf(k -> k.startsWith("TUNNEL_"));
        process = builder.start();
        Thread.ofVirtual().start(() -> {
            String last = "";
            try (var out = new BufferedReader(new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                for (String line; (line = out.readLine()) != null; ) {
                    last = line;
                    var m = URL.matcher(line);
                    if (m.find()) url.complete(m.group(1));
                }
            } catch (IOException ignored) {
                // the process was stopped
            }
            url.completeExceptionally(new IOException("exited without giving an address: " + last));
            exited.run();
        });
    }

    /** Does not block; the result completes once the process has exited */
    CompletableFuture<?> stop() {
        process.destroy();
        return process.onExit().orTimeout(2, TimeUnit.SECONDS).exceptionally(e -> process.destroyForcibly());
    }
}
