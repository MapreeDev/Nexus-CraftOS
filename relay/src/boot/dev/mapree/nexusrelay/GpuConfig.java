package dev.mapree.nexusrelay;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.*;
import java.util.Properties;

/**
 * config/nexus-relay.properties. Sem gpu.url nem gpu.enabled=true nao ha placa.
 * url: outro relay, na maquina da placa; token: o segredo dos dois (nunca vai ao computador nem ao log);
 * jar: o nexus-gpu.jar; memory: MB de memoria de placa por sessao; heap: MB de heap do processo;
 * timeout: ms por pedido antes de matar o processo.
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
            System.out.println("nexus-relay: " + file + " inv\u00e1lido, placa desligada: " + e.getMessage());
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
