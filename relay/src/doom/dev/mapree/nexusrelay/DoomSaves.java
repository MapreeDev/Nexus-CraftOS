package dev.mapree.nexusrelay;

import java.io.IOException;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.Arrays;

/**
 * Saved games between the game's folder (which vanishes) and the computer's folder on the server (which stays). Only the 6 of
 * Doom's menu, up to 1 MiB each; the names are fixed here, none comes from outside. Each one is written whole or not at all.
 */
final class DoomSaves {
    private static final int SLOTS = 6, LARGEST = 1 << 20;

    private final Path store, home;
    private final byte[][] known = new byte[SLOTS][]; // what is already equal on both sides

    DoomSaves(Path store, Path home) {
        this.store = store;
        this.home = home.resolve(".savegame");
    }

    synchronized void restore() throws IOException {
        Files.createDirectories(home);
        for (int i = 0; i < SLOTS; i++) {
            known[i] = read(store.resolve(name(i)));
            if (known[i] != null) Files.write(home.resolve(name(i)), known[i]);
        }
    }

    /** stores what the game wrote since last time */
    synchronized void sync() {
        for (int i = 0; i < SLOTS; i++) {
            try {
                var now = read(home.resolve(name(i)));
                if (now == null || Arrays.equals(now, known[i])) continue;
                var part = Files.createTempFile(Files.createDirectories(store), "x", ".tmp");
                try {
                    Files.write(part, now);
                    Files.move(part, store.resolve(name(i)), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
                } finally {
                    Files.deleteIfExists(part);
                }
                known[i] = now;
            } catch (IOException e) {
                System.err.println("[nexus-doom] saved game not stored: " + e);
            }
        }
    }

    private static String name(int slot) {
        return "doomsav" + slot + ".dsg";
    }

    // null: missing, not a regular file, or over the cap
    private static byte[] read(Path file) throws IOException {
        try {
            var a = Files.readAttributes(file, BasicFileAttributes.class, LinkOption.NOFOLLOW_LINKS);
            return a.isRegularFile() && a.size() <= LARGEST ? Files.readAllBytes(file) : null;
        } catch (NoSuchFileException e) {
            return null;
        }
    }
}
