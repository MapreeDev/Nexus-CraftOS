package dev.mapree.nexusrelay;

import java.io.File;
import java.io.InputStream;
import java.net.URL;
import java.net.URLClassLoader;
import java.nio.file.*;
import java.util.*;
import java.util.jar.JarFile;

/**
 * The dependencies live in libs/*.jar inside the jar: NeoForge does not see them (no
 * package clash with other mods), and only this Java process loads them.
 */
public final class Boot {
    public static void main(String[] args) throws Exception {
        Path jar = Path.of(Boot.class.getProtectionDomain().getCodeSource().getLocation().toURI());
        Path cache = Path.of(System.getProperty("nexusrelay.cache", "nexus-relay-cache")).toAbsolutePath();
        System.setProperty("org.bytedeco.javacpp.cachedir", cache.resolve("native").toString());
        System.setProperty("org.bytedeco.javacpp.maxphysicalbytes", "0");
        URL[] libs = extract(jar, cache);
        var loader = new URLClassLoader(libs, Boot.class.getClassLoader());
        Thread.currentThread().setContextClassLoader(loader);
        loader.loadClass("dev.mapree.nexusrelay.Relay").getMethod("main", String[].class).invoke(null, (Object) args);
    }

    static URL[] extract(Path jar, Path cache) throws Exception {
        String stamp = Files.size(jar) + "-" + Files.getLastModifiedTime(jar).toMillis();
        Path dir = Files.createDirectories(cache.resolve("libs").resolve(stamp));
        List<URL> urls = new ArrayList<>();
        try (var zip = new JarFile(jar.toFile())) {
            for (var e : Collections.list(zip.entries())) {
                if (!e.getName().startsWith("libs/") || e.isDirectory()) continue;
                Path out = dir.resolve(new File(e.getName()).getName());
                if (!Files.exists(out) || Files.size(out) != e.getSize()) {
                    Path tmp = Files.createTempFile(dir, "x", ".tmp");
                    try (InputStream in = zip.getInputStream(e)) {
                        Files.copy(in, tmp, StandardCopyOption.REPLACE_EXISTING);
                    }
                    Files.move(tmp, out, StandardCopyOption.REPLACE_EXISTING);
                }
                urls.add(out.toUri().toURL());
            }
        }
        return urls.toArray(URL[]::new);
    }
}
