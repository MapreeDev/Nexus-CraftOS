package dev.mapree.nexusrelay;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.*;
import java.util.Properties;

/** config/nexus-relay.properties: sem o arquivo, ou sem tunnel.enabled=true, nao ha tunel. */
public record TunnelConfig(boolean enabled, String cloudflared, String url, int port, int perComputer, int total, int maxBody, int rps) {
    public static final Path FILE = Path.of("config", "nexus-relay.properties");

    public static TunnelConfig load(Path file) {
        var p = new Properties();
        if (Files.exists(file)) {
            try (InputStream in = Files.newInputStream(file)) {
                p.load(in);
                return of(p);
            } catch (IOException | IllegalArgumentException e) {
                System.out.println("nexus-relay: " + file + " inv\u00e1lido, t\u00fanel desligado: " + e.getMessage());
                p.clear();
            }
        }
        return of(p);
    }

    private static TunnelConfig of(Properties p) {
        return new TunnelConfig(p.getProperty("tunnel.enabled", "").strip().equals("true"),
                p.getProperty("tunnel.cloudflared", "").strip(), p.getProperty("tunnel.url", "").strip(),
                number(p, "tunnel.port", 8792), number(p, "tunnel.per-computer", 2), number(p, "tunnel.total", 8),
                number(p, "tunnel.max-body", 256 * 1024), number(p, "tunnel.rps", 20));
    }

    private static int number(Properties p, String key, int fallback) {
        return Integer.parseInt(p.getProperty(key, "" + fallback).strip());
    }
}
