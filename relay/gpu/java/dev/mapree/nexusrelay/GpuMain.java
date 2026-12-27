package dev.mapree.nexusrelay;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;

/**
 * nexus-gpu.jar (the wgpu-native and the headers go inside):
 * <pre>
 * java -jar nexus-gpu.jar serve [file.properties]   the card server ({@link GpuServer})
 * java -jar nexus-gpu.jar [MB]                         the process of one session, over the pipe
 * </pre>
 */
public final class GpuMain {
    public static void main(String[] args) throws Exception {
        if (args.length > 0 && args[0].equals("serve")) {
            var jar = Path.of(GpuMain.class.getProtectionDomain().getCodeSource().getLocation().toURI());
            GpuServer.serve(args.length > 1 ? args[1] : null, jar.toString());
            return;
        }
        var out = System.out;
        System.setOut(System.err); // only responses go out on the pipe
        GpuBackend gpu;
        try {
            gpu = open((args.length > 0 ? Long.parseLong(args[0]) : 256) << 20);
            System.err.println("[nexus-gpu] card: " + gpu.name());
        } catch (Exception | LinkageError e) {
            System.err.println("[nexus-gpu] " + e);
            gpu = broken(e.getMessage());
        }
        new GpuHost(gpu).pipe(System.in, new PrintStream(out, false));
        System.exit(0); // wgpu does not need to be torn down
    }

    private static GpuBackend open(long memory) throws IOException {
        var library = Files.createTempFile("nexus-wgpu", ".so");
        library.toFile().deleteOnExit();
        try (var in = resource("/native/libwgpu_native.so")) {
            Files.copy(in, library, StandardCopyOption.REPLACE_EXISTING);
        }
        try {
            return new WgpuDevice(library, new Abi(header("/include/webgpu.h"), header("/include/wgpu.h")), memory);
        } finally {
            Files.delete(library); // already mapped in memory
        }
    }

    /** no card: the reason goes up to the page */
    private static GpuBackend broken(String why) {
        return new GpuBackend() {
            @Override
            public String name() {
                throw new IllegalStateException(why);
            }

            @Override
            public java.util.List<String> run(java.util.List<?> commands, java.util.Map<Integer, byte[]> reads) {
                throw new IllegalStateException(why);
            }

            @Override
            public Frame frame(int canvas) {
                return null;
            }
        };
    }

    private static java.io.InputStream resource(String name) throws IOException {
        var in = GpuMain.class.getResourceAsStream(name);
        if (in == null) throw new IOException("missing " + name + " in the jar");
        return in;
    }

    private static String header(String name) throws IOException {
        try (var in = resource(name)) {
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
    }
}
