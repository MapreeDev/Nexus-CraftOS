package dev.mapree.nexusrelay;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.*;
import java.util.Properties;

/** config/nexus-relay.properties: without the file, or without doom.enabled=true, there is no Doom. memory: MB of heap per game. */
public record DoomConfig(boolean enabled, String jar, String wad, int sessions, int memory) {
    public static DoomConfig load(Path file) {
        var p = new Properties();
        try (InputStream in = Files.newInputStream(file)) {
            p.load(in);
            return of(p);
        } catch (NoSuchFileException e) {
            return of(p);
        } catch (IOException | IllegalArgumentException e) {
            System.out.println("nexus-relay: " + file + " is invalid, Doom off: " + e.getMessage());
            return of(new Properties());
        }
    }

    private static DoomConfig of(Properties p) {
        return new DoomConfig(p.getProperty("doom.enabled", "").strip().equals("true"), p.getProperty("doom.jar", "").strip(),
                p.getProperty("doom.wad", "").strip(), Integer.parseInt(p.getProperty("doom.sessions", "2").strip()),
                Integer.parseInt(p.getProperty("doom.memory", "96").strip()));
    }
}
