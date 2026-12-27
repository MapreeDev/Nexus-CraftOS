package dev.mapree.nexusrelay;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.*;
import java.util.Properties;

/**
 * config/nexus-relay.properties. Without gpu.url or gpu.enabled=true there is no card.
 * url: another relay, on the card's machine; token: the secret of both (never sent to the computer or the log);
 * jar: the nexus-gpu.jar; memory: MB of card memory per session; heap: MB of heap of the process;
 * timeout: ms per request before the process is killed.
 */
public record GpuConfig(boolean enabled, String url, String token, String jar, int sessions, int memory, int heap, int timeout) {
    public static GpuConfig load(Path file) {
        var p = new Properties();
        try (InputStream in = Files.newInputStream(file)) {
            p.load(in);
            return of(p);
        } catch (NoSuchFileException e) {
            return of(p);
        } catch (IOException | IllegalArgumentException e) {
            System.out.println("nexus-relay: " + file + " is invalid, card off: " + e.getMessage());
            return of(new Properties());
        }
    }

    static GpuConfig of(Properties p) {
        return new GpuConfig(text(p, "gpu.enabled").equals("true"), text(p, "gpu.url").replaceAll("/+$", ""), text(p, "gpu.token"),
                text(p, "gpu.jar"), number(p, "gpu.sessions", 2), number(p, "gpu.memory", 256), number(p, "gpu.heap", 64),
                number(p, "gpu.timeout", 10_000));
    }

    private static String text(Properties p, String key) {
        return p.getProperty(key, "").strip();
    }

    private static int number(Properties p, String key, int fallback) {
        return Integer.parseInt(p.getProperty(key, "" + fallback).strip());
    }
}
