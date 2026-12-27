package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

/** Um tunel rapido: o cloudflared que o dono instalou, apontado para uma porta nossa em 127.0.0.1. */
final class Cloudflared {
    // o endereco sai numa caixa: "... INF |  https://nome.trycloudflare.com   |"
    private static final Pattern URL = Pattern.compile("\\|\\s+(https://[a-z0-9-]+\\.trycloudflare\\.com)\\s+\\|");

    /** completa com o endereco publico, ou falha se o processo acabar antes dele */
    final CompletableFuture<String> url = new CompletableFuture<>();
    private final Process process;

    Cloudflared(String program, int port, Runnable exited) throws IOException {
        if (program.isEmpty() || !Files.isRegularFile(Path.of(program)) || !Files.isExecutable(Path.of(program))) {
            throw new IOException("cloudflared n\u00e3o encontrado; configure tunnel.cloudflared");
        }
        // config proprio: com o config.yml do dono, as rotas dele valeriam no lugar de --url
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
                // o processo foi encerrado
            }
            url.completeExceptionally(new IOException("saiu sem dar um endere\u00e7o: " + last));
            exited.run();
        });
    }

    /** nao bloqueia; o resultado completa quando o processo tiver saido */
    CompletableFuture<?> stop() {
        process.destroy();
        return process.onExit().orTimeout(2, TimeUnit.SECONDS).exceptionally(e -> process.destroyForcibly());
    }
}
