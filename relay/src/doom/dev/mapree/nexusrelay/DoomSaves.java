package dev.mapree.nexusrelay;

import java.io.IOException;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.Arrays;

/**
 * Os jogos salvos entre a pasta da partida (que some) e a do computador no servidor (que fica). So os 6 do
 * menu do Doom, ate 1 MiB cada; os nomes sao fixos aqui, nenhum vem de fora. Cada um e gravado inteiro ou nada.
 */
final class DoomSaves {
    private static final int SLOTS = 6, LARGEST = 1 << 20;

    private final Path store, home;
    private final byte[][] known = new byte[SLOTS][]; // o que ja esta igual nos dois lados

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

    /** guarda o que o jogo gravou desde a ultima vez */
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
                System.err.println("[nexus-doom] jogo salvo n\u00e3o guardado: " + e);
            }
        }
    }

    private static String name(int slot) {
        return "doomsav" + slot + ".dsg";
    }

    // null: nao ha, nao e arquivo comum ou passa do teto
    private static byte[] read(Path file) throws IOException {
        try {
            var a = Files.readAttributes(file, BasicFileAttributes.class, LinkOption.NOFOLLOW_LINKS);
            return a.isRegularFile() && a.size() <= LARGEST ? Files.readAllBytes(file) : null;
        } catch (NoSuchFileException e) {
            return null;
        }
    }
}
