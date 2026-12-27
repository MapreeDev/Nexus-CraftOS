package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.file.*;
import java.util.Properties;
import java.util.concurrent.Executors;

/**
 * The board on a machine of its own, without Minecraft or the rest of the relay: {@code java -jar nexus-gpu.jar serve
 * [file.properties]}. The mod there points gpu.url and gpu.token here.
 * <pre>
 * gpu.address  (0.0.0.0)   gpu.port (8793)   gpu.token (or the NEXUS_GPU_TOKEN variable)
 * gpu.sessions (2)         gpu.memory (256 MB of board per session)   gpu.heap (64 MB)   gpu.timeout (10000 ms)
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
        p.remove("gpu.url"); // the board is here
        var config = GpuConfig.of(p);
        var address = new InetSocketAddress(p.getProperty("gpu.address", "0.0.0.0").strip(),
                Integer.parseInt(p.getProperty("gpu.port", "8793").strip()));
        if (config.token().isEmpty() && !address.getAddress().isLoopbackAddress()) {
            throw new IllegalStateException("no gpu.token (or NEXUS_GPU_TOKEN) unless bound to 127.0.0.1: set gpu.address or the secret");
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
        System.out.println("nexus-gpu at http://" + address.getHostString() + ":" + server.getAddress().getPort());
    }
}
