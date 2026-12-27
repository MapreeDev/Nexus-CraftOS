package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.file.*;
import java.util.Properties;
import java.util.concurrent.Executors;

/**
 * A placa numa maquina so dela, sem Minecraft nem o resto do relay: {@code java -jar nexus-gpu.jar serve
 * [arquivo.properties]}. O mod de la aponta gpu.url e gpu.token para ca.
 * <pre>
 * gpu.address  (0.0.0.0)   gpu.port (8793)   gpu.token (ou a variavel NEXUS_GPU_TOKEN)
 * gpu.sessions (2)         gpu.memory (256 MB de placa por sessao)   gpu.heap (64 MB)   gpu.timeout (10000 ms)
 * </pre>
 */
final class GpuServer {
    static void serve(String file, String jar) throws IOException {
        var p = new Properties();
        if (file != null) {
            try (var in = Files.newInputStream(Path.of(file))) {
                p.load(in);
            }
        }
        var env = System.getenv("NEXUS_GPU_TOKEN");
        if (env != null) p.setProperty("gpu.token", env);
        p.setProperty("gpu.enabled", "true");
        p.setProperty("gpu.jar", jar);
        p.remove("gpu.url"); // aqui e onde a placa esta
        var config = GpuConfig.of(p);
        var address = new InetSocketAddress(p.getProperty("gpu.address", "0.0.0.0").strip(),
                Integer.parseInt(p.getProperty("gpu.port", "8793").strip()));
        if (config.token().isEmpty() && !address.getAddress().isLoopbackAddress()) {
            throw new IllegalStateException("sem gpu.token (ou NEXUS_GPU_TOKEN) so em 127.0.0.1: defina gpu.address ou o segredo");
        }
        var gpu = new Gpu(config, System.out::println);
        var server = HttpServer.create(address, 0);
        server.createContext("/gpu/", gpu::control);
        server.createContext("/ok", x -> {
            try (x) {
                x.sendResponseHeaders(200, 2);
                x.getResponseBody().write(new byte[] {'o', 'k'});
            }
        });
        server.setExecutor(Executors.newFixedThreadPool(4));
        server.start();
        Runtime.getRuntime().addShutdownHook(new Thread(gpu::close));
        System.out.println("nexus-gpu em http://" + address.getHostString() + ":" + server.getAddress().getPort());
    }
}
